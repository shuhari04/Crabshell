import AVFoundation
import Combine
import Foundation
import SwiftUI
import UIKit

struct DiscoveredBridge: Identifiable, Equatable {
    let id: String
    let name: String
    let host: String
    let port: Int
    let tokenRequired: Bool
    let workspaceHint: String?

    var urlString: String {
        "http://\(host):\(port)"
    }
}

struct BridgePairingPayload: Codable {
    let name: String?
    let url: String
    let token: String?
    let workspace: String?
    let bonjourType: String?
}

@MainActor
final class BridgeDiscoveryStore: NSObject, ObservableObject, NetServiceBrowserDelegate, NetServiceDelegate {
    @Published private(set) var discovered: [DiscoveredBridge] = []
    @Published private(set) var isBrowsing = false
    @Published private(set) var errorText: String?

    private let browser = NetServiceBrowser()
    private var resolving: [String: NetService] = [:]

    override init() {
        super.init()
        browser.delegate = self
    }

    func start() {
        discovered = []
        errorText = nil
        isBrowsing = true
        browser.searchForServices(ofType: "_crabshellbridge._tcp.", inDomain: "local.")
    }

    func stop() {
        browser.stop()
        resolving.values.forEach { $0.stop() }
        resolving.removeAll()
        isBrowsing = false
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService, moreComing: Bool) {
        service.delegate = self
        resolving[service.name] = service
        service.resolve(withTimeout: 5)
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didNotSearch errorDict: [String : NSNumber]) {
        errorText = "Bonjour search failed: \(errorDict)"
        isBrowsing = false
    }

    func netServiceDidResolveAddress(_ sender: NetService) {
        defer { resolving.removeValue(forKey: sender.name) }

        let host = sender.hostName?.trimmingCharacters(in: CharacterSet(charactersIn: ".")) ?? resolveIPv4(from: sender.addresses) ?? "127.0.0.1"
        let txt = NetService.dictionary(fromTXTRecord: sender.txtRecordData() ?? Data())
        let workspaceHint = txt["workspace"].flatMap { String(data: $0, encoding: .utf8) }
        let tokenRequired = txt["token"].flatMap { String(data: $0, encoding: .utf8) } == "1"

        let item = DiscoveredBridge(
            id: sender.name,
            name: sender.name,
            host: host,
            port: sender.port,
            tokenRequired: tokenRequired,
            workspaceHint: workspaceHint
        )

        if let index = discovered.firstIndex(where: { $0.id == item.id }) {
            discovered[index] = item
        } else {
            discovered.append(item)
            discovered.sort { $0.name < $1.name }
        }
    }

    func netService(_ sender: NetService, didNotResolve errorDict: [String : NSNumber]) {
        resolving.removeValue(forKey: sender.name)
        errorText = "Resolve failed for \(sender.name)"
    }

    private func resolveIPv4(from addresses: [Data]?) -> String? {
        guard let addresses else { return nil }

        for data in addresses {
            let host = data.withUnsafeBytes { rawBuffer -> String? in
                guard let sockaddr = rawBuffer.baseAddress?.assumingMemoryBound(to: sockaddr.self) else { return nil }
                guard sockaddr.pointee.sa_family == sa_family_t(AF_INET) else { return nil }

                var name = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                let result = getnameinfo(
                    sockaddr,
                    socklen_t(sockaddr.pointee.sa_len),
                    &name,
                    socklen_t(name.count),
                    nil,
                    0,
                    NI_NUMERICHOST
                )
                return result == 0 ? String(cString: name) : nil
            }

            if let host {
                return host
            }
        }

        return nil
    }
}

struct QRCodeScannerSheet: UIViewControllerRepresentable {
    let onCode: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onCode: onCode)
    }

    func makeUIViewController(context: Context) -> ScannerViewController {
        let controller = ScannerViewController()
        controller.onCode = context.coordinator.handleCode
        return controller
    }

    func updateUIViewController(_ uiViewController: ScannerViewController, context: Context) {}

    final class Coordinator {
        private let onCode: (String) -> Void
        private var delivered = false

        init(onCode: @escaping (String) -> Void) {
            self.onCode = onCode
        }

        func handleCode(_ value: String) {
            guard delivered == false else { return }
            delivered = true
            onCode(value)
        }
    }
}

final class ScannerViewController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onCode: ((String) -> Void)?

    private let session = AVCaptureSession()
    private var previewLayer: AVCaptureVideoPreviewLayer?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        configureCamera()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if session.isRunning == false {
            session.startRunning()
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if session.isRunning {
            session.stopRunning()
        }
    }

    private func configureCamera() {
        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            return
        }

        session.addInput(input)

        let output = AVCaptureMetadataOutput()
        guard session.canAddOutput(output) else { return }
        session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        output.metadataObjectTypes = [.qr]

        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        view.layer.addSublayer(layer)
        previewLayer = layer
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard let object = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              let value = object.stringValue else { return }

        session.stopRunning()
        onCode?(value)
    }
}
