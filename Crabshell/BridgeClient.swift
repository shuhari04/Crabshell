import Combine
import Foundation
import SwiftUI

enum ExecutionMode: String, CaseIterable, Identifiable, Codable {
    case balanced
    case quick
    case deep

    var id: String { rawValue }

    var title: String {
        switch self {
        case .balanced: "Balanced"
        case .quick: "Quick"
        case .deep: "Deep"
        }
    }

    var subtitle: String {
        switch self {
        case .balanced: "Normal Codex turn with concise execution."
        case .quick: "Prefer short answers and lighter edits."
        case .deep: "Spend more effort on planning and verification."
        }
    }
}

enum BridgeRole: String, Codable {
    case user
    case assistant
    case status
}

struct BridgeChatMessage: Identifiable, Codable, Equatable {
    let id: String
    let role: BridgeRole
    let content: String
    let createdAt: String
    let metadata: String?
}

struct BridgeSession: Codable {
    let id: String
    let workingDirectory: String
    let executionMode: ExecutionMode
    let createdAt: String
    let updatedAt: String
    let isRunning: Bool
    let lastError: String?
    let messages: [BridgeChatMessage]
}

struct BridgeServerInfo: Codable {
    let name: String
    let codexAvailable: Bool
    let defaultWorkingDirectory: String
}

struct BridgeSnapshot: Codable {
    let session: BridgeSession
    let server: BridgeServerInfo
}

private struct CreateSessionRequest: Codable {
    let workingDirectory: String
    let executionMode: ExecutionMode
}

private struct SendMessageRequest: Codable {
    let content: String
}

enum BridgeClientError: LocalizedError {
    case invalidURL
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Bridge URL 无效。"
        case .invalidResponse:
            return "Bridge 返回了无效响应。"
        }
    }
}

struct BridgeClient {
    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()

    func createSession(baseURLString: String, workingDirectory: String, token: String, executionMode: ExecutionMode) async throws -> BridgeSnapshot {
        let request = CreateSessionRequest(workingDirectory: workingDirectory, executionMode: executionMode)
        return try await perform(
            baseURLString: baseURLString,
            path: "/api/sessions",
            method: "POST",
            token: token,
            body: request
        )
    }

    func fetchSession(baseURLString: String, sessionID: String, token: String) async throws -> BridgeSnapshot {
        try await perform(
            baseURLString: baseURLString,
            path: "/api/sessions/\(sessionID)",
            method: "GET",
            token: token,
            body: Optional<String>.none
        )
    }

    func sendMessage(baseURLString: String, sessionID: String, token: String, content: String) async throws -> BridgeSnapshot {
        let request = SendMessageRequest(content: content)
        return try await perform(
            baseURLString: baseURLString,
            path: "/api/sessions/\(sessionID)/messages",
            method: "POST",
            token: token,
            body: request
        )
    }

    private func perform<Request: Encodable>(
        baseURLString: String,
        path: String,
        method: String,
        token: String,
        body: Request?
    ) async throws -> BridgeSnapshot {
        guard let baseURL = URL(string: baseURLString) else {
            throw BridgeClientError.invalidURL
        }

        let url = baseURL.appending(path: path)
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 120
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        if token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try encoder.encode(body)
        }

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw BridgeClientError.invalidResponse
        }

        guard (200..<300).contains(httpResponse.statusCode) else {
            let message = String(data: data, encoding: .utf8) ?? "HTTP \(httpResponse.statusCode)"
            throw NSError(domain: "BridgeError", code: httpResponse.statusCode, userInfo: [NSLocalizedDescriptionKey: message])
        }

        return try decoder.decode(BridgeSnapshot.self, from: data)
    }
}

@MainActor
final class BridgeChatViewModel: ObservableObject {
    @Published var baseURLString = "http://127.0.0.1:8787"
    @Published var workingDirectory = "/Users/leitong/Downloads/Crabshell"
    @Published var token = ""
    @Published var executionMode: ExecutionMode = .balanced
    @Published private(set) var discoveredBridges: [DiscoveredBridge] = []
    @Published private(set) var isDiscovering = false
    @Published private(set) var discoveryError: String?
    @Published private(set) var messages: [BridgeChatMessage] = BridgeChatViewModel.placeholderMessages
    @Published private(set) var isRunning = false
    @Published private(set) var lastError: String?
    @Published private(set) var connectionLabel = "Disconnected"
    @Published private(set) var connectionColor = Color.orange
    @Published private(set) var bannerText: String?

    private let client = BridgeClient()
    private let discoveryStore = BridgeDiscoveryStore()
    private var sessionID: String?
    private var pollingTask: Task<Void, Never>?
    private var cancellables: Set<AnyCancellable> = []

    private static let baseURLKey = "bridge.baseURL"
    private static let workingDirectoryKey = "bridge.workingDirectory"
    private static let tokenKey = "bridge.token"
    private static let executionModeKey = "bridge.executionMode"
    private static let sessionIDKey = "bridge.sessionID"

    static let placeholderMessages: [BridgeChatMessage] = [
        BridgeChatMessage(
            id: UUID().uuidString,
            role: .assistant,
            content: "把侧边栏里的 Bridge URL 改成 Mac 的地址，然后点击 Connect To Mac。连接成功后，这个聊天窗口会把消息转发给桌面端 `codex exec`。",
            createdAt: ISO8601DateFormatter().string(from: .now),
            metadata: "Bridge project: /Users/leitong/Downloads/CrabshellBridge"
        )
    ]

    var composerPlaceholder: String {
        sessionID == nil ? "先连接到你的 Mac bridge" : "向 Mac 上的 Codex 发送任务"
    }

    var isComposerDisabled: Bool {
        sessionID == nil || isRunning
    }

    var connectionHint: String {
        sessionID == nil ? "Not connected" : "Session \(sessionID?.prefix(8) ?? "")"
    }

    init() {
        discoveryStore.$discovered
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.discoveredBridges = $0 }
            .store(in: &cancellables)

        discoveryStore.$isBrowsing
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.isDiscovering = $0 }
            .store(in: &cancellables)

        discoveryStore.$errorText
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.discoveryError = $0 }
            .store(in: &cancellables)
    }

    func canSend(draft: String) -> Bool {
        draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false && isComposerDisabled == false
    }

    func startDiscovery() {
        discoveryStore.start()
    }

    func stopDiscovery() {
        discoveryStore.stop()
    }

    func applyDiscoveredBridge(_ bridge: DiscoveredBridge) {
        baseURLString = bridge.urlString
        if let workspaceHint = bridge.workspaceHint, workingDirectory.isEmpty {
            workingDirectory = workspaceHint
        }
        bannerText = "已选择 \(bridge.name)。如启用了 token，请继续扫码或手动填入。"
    }

    func applyPairingCode(_ rawValue: String) {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false else { return }

        if let data = trimmed.data(using: .utf8),
           let payload = try? JSONDecoder().decode(BridgePairingPayload.self, from: data) {
            baseURLString = payload.url
            if let token = payload.token, token.isEmpty == false {
                self.token = token
            }
            if let workspace = payload.workspace, workspace.isEmpty == false {
                workingDirectory = workspace
            }
            bannerText = "已导入 \(payload.name ?? "Mac Bridge") 配对信息。"
            return
        }

        if trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") {
            baseURLString = trimmed
            bannerText = "已导入 bridge URL。"
            return
        }

        lastError = "二维码内容无法识别。"
    }

    func bootstrapIfNeeded() async {
        loadSavedState()
        await refreshSession(forceReconnect: false)
    }

    func saveAndReconnect() async {
        persistState()
        await refreshSession(forceReconnect: true)
    }

    func refreshSession(forceReconnect: Bool) async {
        if forceReconnect {
            sessionID = nil
        }

        do {
            if let sessionID {
                let snapshot = try await client.fetchSession(baseURLString: baseURLString, sessionID: sessionID, token: token)
                apply(snapshot: snapshot)
            } else {
                let snapshot = try await client.createSession(
                    baseURLString: baseURLString,
                    workingDirectory: workingDirectory,
                    token: token,
                    executionMode: executionMode
                )
                apply(snapshot: snapshot)
            }

            startPolling()
        } catch {
            connectionLabel = "Offline"
            connectionColor = .orange
            lastError = error.localizedDescription
            bannerText = "无法连接到 Mac bridge。先在 Mac 上启动 `/Users/leitong/Downloads/CrabshellBridge`。"
            pollingTask?.cancel()
            pollingTask = nil
        }
    }

    func sendMessage(_ text: String) async {
        guard let sessionID else { return }

        do {
            let snapshot = try await client.sendMessage(
                baseURLString: baseURLString,
                sessionID: sessionID,
                token: token,
                content: text
            )
            apply(snapshot: snapshot)
        } catch {
            lastError = error.localizedDescription
            bannerText = "消息已送出失败，请检查 bridge 服务和本机 Codex 登录状态。"
        }
    }

    private func apply(snapshot: BridgeSnapshot) {
        sessionID = snapshot.session.id
        messages = snapshot.session.messages
        isRunning = snapshot.session.isRunning
        executionMode = snapshot.session.executionMode
        workingDirectory = snapshot.session.workingDirectory
        lastError = snapshot.session.lastError
        connectionLabel = snapshot.session.isRunning ? "Running" : "Connected"
        connectionColor = snapshot.session.isRunning ? .yellow : .green
        bannerText = snapshot.server.codexAvailable
            ? "Connected to \(snapshot.server.name) · workspace \(snapshot.session.workingDirectory)"
            : "Bridge 已启动，但未检测到可用的 codex CLI。"
        persistState()
    }

    private func startPolling() {
        pollingTask?.cancel()
        guard let sessionID else { return }

        pollingTask = Task { [weak self] in
            guard let self else { return }

            while Task.isCancelled == false {
                try? await Task.sleep(for: .seconds(2))
                if Task.isCancelled { break }

                do {
                    let snapshot = try await client.fetchSession(baseURLString: baseURLString, sessionID: sessionID, token: token)
                    await MainActor.run {
                        self.apply(snapshot: snapshot)
                    }
                } catch {
                    await MainActor.run {
                        self.connectionLabel = "Retrying"
                        self.connectionColor = .orange
                        self.lastError = error.localizedDescription
                    }
                }
            }
        }
    }

    private func loadSavedState() {
        let defaults = UserDefaults.standard
        baseURLString = defaults.string(forKey: Self.baseURLKey) ?? baseURLString
        workingDirectory = defaults.string(forKey: Self.workingDirectoryKey) ?? workingDirectory
        token = defaults.string(forKey: Self.tokenKey) ?? token

        if let rawMode = defaults.string(forKey: Self.executionModeKey),
           let mode = ExecutionMode(rawValue: rawMode) {
            executionMode = mode
        }

        sessionID = defaults.string(forKey: Self.sessionIDKey)
    }

    private func persistState() {
        let defaults = UserDefaults.standard
        defaults.set(baseURLString, forKey: Self.baseURLKey)
        defaults.set(workingDirectory, forKey: Self.workingDirectoryKey)
        defaults.set(token, forKey: Self.tokenKey)
        defaults.set(executionMode.rawValue, forKey: Self.executionModeKey)
        defaults.set(sessionID, forKey: Self.sessionIDKey)
    }
}
