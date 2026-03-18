import SwiftUI

struct ShellChatView: View {
    @StateObject private var viewModel = BridgeChatViewModel()
    @State private var draft = ""
    @State private var isSidebarVisible = false
    @State private var isModelMenuVisible = false
    @State private var isScannerPresented = false
    @FocusState private var isComposerFocused: Bool

    var body: some View {
        ZStack(alignment: .leading) {
            chatScreen
                .overlay {
                    if isModelMenuVisible {
                        Color.black.opacity(0.001)
                            .ignoresSafeArea()
                            .onTapGesture {
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.9)) {
                                    isModelMenuVisible = false
                                }
                            }
                    }
                }

            if isSidebarVisible {
                sidebarBackdrop
                sidebarPanel
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }
        }
        .background(CrabshellTheme.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .animation(.spring(response: 0.32, dampingFraction: 0.88), value: isSidebarVisible)
        .animation(.spring(response: 0.3, dampingFraction: 0.9), value: isModelMenuVisible)
        .task {
            await viewModel.bootstrapIfNeeded()
        }
        .sheet(isPresented: $isScannerPresented) {
            QRCodeScannerSheet { code in
                viewModel.applyPairingCode(code)
                isScannerPresented = false
            }
            .ignoresSafeArea()
        }
    }

    private var chatScreen: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                CrabshellTheme.background.ignoresSafeArea()

                VStack(spacing: 0) {
                    header
                    messagesArea
                }
            }
            .safeAreaInset(edge: .bottom) {
                composerArea
            }
        }
    }

    private var header: some View {
        VStack(spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                iconButton(systemName: "line.3.horizontal", action: {
                    isComposerFocused = false
                    withAnimation {
                        isSidebarVisible = true
                    }
                })

                Button {
                    withAnimation {
                        isModelMenuVisible.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text("Codex")
                            .font(.system(size: 21, weight: .medium))
                            .foregroundStyle(.white)
                        Text(viewModel.executionMode.title)
                            .font(.system(size: 20, weight: .regular))
                            .foregroundStyle(CrabshellTheme.subtleText)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(CrabshellTheme.subtleText)
                    }
                }
                .buttonStyle(.plain)

                Spacer(minLength: 0)

                statusBadge
                iconButton(systemName: "arrow.clockwise", action: {
                    Task { await viewModel.refreshSession(forceReconnect: true) }
                })
            }

            if let banner = viewModel.bannerText {
                Text(banner)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(CrabshellTheme.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(CrabshellTheme.card)
                    )
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 6)
        .overlay(alignment: .topLeading) {
            if isModelMenuVisible {
                ModelMenuCard(selectedMode: $viewModel.executionMode)
                    .padding(.leading, 76)
                    .padding(.top, 38)
                    .transition(.scale(scale: 0.96, anchor: .topLeading).combined(with: .opacity))
            }
        }
    }

    private var statusBadge: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(viewModel.connectionColor)
                .frame(width: 8, height: 8)
            Text(viewModel.connectionLabel)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            Capsule(style: .continuous)
                .fill(CrabshellTheme.card)
        )
    }

    private var messagesArea: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    Color.clear.frame(height: 10)

                    ForEach(viewModel.messages) { message in
                        messageRow(message)
                            .id(message.id)
                    }

                    if viewModel.isRunning {
                        typingIndicator
                    }

                    Color.clear.frame(height: 28)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 6)
            }
            .onChange(of: viewModel.messages.count) { _, _ in
                guard let lastID = viewModel.messages.last?.id else { return }
                withAnimation(.easeOut(duration: 0.22)) {
                    proxy.scrollTo(lastID, anchor: .bottom)
                }
            }
        }
    }

    @ViewBuilder
    private func messageRow(_ message: BridgeChatMessage) -> some View {
        switch message.role {
        case .user:
            HStack {
                Spacer(minLength: 42)
                Text(message.content)
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(.white)
                    .lineSpacing(3)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 14)
                    .background(
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .fill(CrabshellTheme.userBubble)
                    )
            }
        case .assistant:
            VStack(alignment: .leading, spacing: 10) {
                Text(message.content)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineSpacing(4)
                    .textSelection(.enabled)

                if let meta = message.metadata, meta.isEmpty == false {
                    Text(meta)
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(CrabshellTheme.secondaryText)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 4)
        case .status:
            Text(message.content)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(CrabshellTheme.secondaryText)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    Capsule(style: .continuous)
                        .fill(CrabshellTheme.panel)
                )
                .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    private var typingIndicator: some View {
        HStack(spacing: 6) {
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .fill(CrabshellTheme.secondaryText.opacity(0.55))
                    .frame(width: 6, height: 6)
                    .scaleEffect(index == 1 ? 1 : 0.82)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            Capsule(style: .continuous)
                .fill(CrabshellTheme.panel)
        )
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var composerArea: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Color.clear)
                .frame(height: 6)

            HStack(alignment: .bottom, spacing: 12) {
                Button {
                    isComposerFocused = false
                    withAnimation {
                        isSidebarVisible = true
                    }
                } label: {
                    Circle()
                        .fill(CrabshellTheme.floatingControl)
                        .frame(width: 58, height: 58)
                        .overlay {
                            Image(systemName: "server.rack")
                                .font(.system(size: 22, weight: .regular))
                                .foregroundStyle(.white)
                        }
                }
                .buttonStyle(.plain)

                HStack(spacing: 10) {
                    TextField("", text: $draft, prompt: Text(viewModel.composerPlaceholder).foregroundStyle(CrabshellTheme.placeholder))
                        .font(.system(size: 17, weight: .regular))
                        .foregroundStyle(.white)
                        .tint(CrabshellTheme.cursor)
                        .focused($isComposerFocused)
                        .submitLabel(.send)
                        .disabled(viewModel.isComposerDisabled)
                        .onSubmit(sendMessage)

                    Spacer(minLength: 0)

                    if viewModel.isRunning {
                        ProgressView()
                            .tint(.white)
                    }

                    Button(action: sendMessage) {
                        Circle()
                            .fill(viewModel.canSend(draft: draft) ? .white : CrabshellTheme.card)
                            .frame(width: 50, height: 50)
                            .overlay {
                                Image(systemName: "arrow.up")
                                    .font(.system(size: 19, weight: .bold))
                                    .foregroundStyle(viewModel.canSend(draft: draft) ? .black : CrabshellTheme.secondaryText)
                            }
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.canSend(draft: draft) == false)
                }
                .padding(.leading, 18)
                .padding(.trailing, 8)
                .frame(height: 58)
                .background(
                    RoundedRectangle(cornerRadius: 29, style: .continuous)
                        .fill(CrabshellTheme.composer)
                )
            }
            .padding(.horizontal, 20)
            .padding(.top, 6)
            .padding(.bottom, 12)
            .background(.black.opacity(0.96))
        }
    }

    private var sidebarBackdrop: some View {
        Color.black.opacity(0.58)
            .ignoresSafeArea()
            .onTapGesture {
                withAnimation {
                    isSidebarVisible = false
                }
            }
    }

    private var sidebarPanel: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "bolt.horizontal.circle")
                        .font(.system(size: 18, weight: .regular))
                        .foregroundStyle(.white)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Mac Bridge")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(.white)
                        Text(viewModel.connectionHint)
                            .font(.system(size: 12, weight: .regular))
                            .foregroundStyle(CrabshellTheme.subtleText)
                    }
                }
                .padding(.horizontal, 16)
                .frame(height: 50)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 25, style: .continuous)
                        .fill(CrabshellTheme.card)
                )

                Button {
                    Task { await viewModel.refreshSession(forceReconnect: true) }
                } label: {
                    Circle()
                        .fill(CrabshellTheme.floatingControl)
                        .frame(width: 50, height: 50)
                        .overlay {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.system(size: 20, weight: .medium))
                                .foregroundStyle(.white)
                        }
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 10)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    settingsField(title: "Bridge URL", text: $viewModel.baseURLString, placeholder: "http://192.168.1.10:8787")
                    settingsField(title: "Workspace", text: $viewModel.workingDirectory, placeholder: "/Users/you/project")
                    settingsField(title: "Token", text: $viewModel.token, placeholder: "Optional bearer token")

                    HStack(spacing: 12) {
                        sidebarActionButton(title: viewModel.isDiscovering ? "Searching..." : "Find Nearby Mac", systemName: "dot.radiowaves.left.and.right") {
                            viewModel.startDiscovery()
                        }

                        sidebarActionButton(title: "Scan QR", systemName: "qrcode.viewfinder") {
                            isScannerPresented = true
                        }
                    }

                    if viewModel.discoveredBridges.isEmpty == false {
                        Text("Nearby Bridges")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(CrabshellTheme.secondaryText)
                            .padding(.top, 4)

                        ForEach(viewModel.discoveredBridges) { bridge in
                            Button {
                                viewModel.applyDiscoveredBridge(bridge)
                            } label: {
                                HStack(alignment: .top, spacing: 10) {
                                    Image(systemName: "desktopcomputer")
                                        .foregroundStyle(.white)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(bridge.name)
                                            .font(.system(size: 15, weight: .semibold))
                                            .foregroundStyle(.white)
                                        Text(bridge.urlString)
                                            .font(.system(size: 12, weight: .regular, design: .monospaced))
                                            .foregroundStyle(CrabshellTheme.subtleText)
                                        if let workspaceHint = bridge.workspaceHint {
                                            Text(workspaceHint)
                                                .font(.system(size: 12, weight: .regular))
                                                .foregroundStyle(CrabshellTheme.subtleText)
                                        }
                                    }
                                    Spacer()
                                    if bridge.tokenRequired {
                                        Text("token")
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundStyle(.black)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 4)
                                            .background(Capsule().fill(Color.white))
                                    }
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                                .background(
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .fill(CrabshellTheme.card)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if let discoveryError = viewModel.discoveryError, discoveryError.isEmpty == false {
                        Text(discoveryError)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color(red: 0.99, green: 0.72, blue: 0.58))
                    }

                    Text("Execution Mode")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(CrabshellTheme.secondaryText)
                        .padding(.top, 6)

                    ForEach(ExecutionMode.allCases) { mode in
                        Button {
                            viewModel.executionMode = mode
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: viewModel.executionMode == mode ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(viewModel.executionMode == mode ? .white : CrabshellTheme.subtleText)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(mode.title)
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundStyle(.white)
                                    Text(mode.subtitle)
                                        .font(.system(size: 12, weight: .regular))
                                        .foregroundStyle(CrabshellTheme.subtleText)
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .background(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .fill(viewModel.executionMode == mode ? CrabshellTheme.userBubble : CrabshellTheme.card)
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        isComposerFocused = false
                        Task { await viewModel.saveAndReconnect() }
                    } label: {
                        Text("Connect To Mac")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .fill(.white)
                            )
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 4)

                    if let lastError = viewModel.lastError, lastError.isEmpty == false {
                        Text(lastError)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Color(red: 0.99, green: 0.63, blue: 0.63))
                            .padding(.top, 6)
                    }
                }
            }

            Spacer(minLength: 0)

            VStack(alignment: .leading, spacing: 10) {
                Text("Remote Codex")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
                Text("iPhone sends tasks to your Mac bridge. The bridge replays the transcript into `codex exec` and returns the latest answer.")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(CrabshellTheme.subtleText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.bottom, 14)
        }
        .padding(.horizontal, 18)
        .frame(width: 310)
        .background(
            Rectangle()
                .fill(.black.opacity(0.94))
        )
    }

    private func settingsField(title: String, text: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(CrabshellTheme.secondaryText)

            TextField(placeholder, text: text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.system(size: 14, weight: .regular, design: .monospaced))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(CrabshellTheme.card)
                )
        }
    }

    private func sidebarActionButton(title: String, systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: systemName)
                Text(title)
            }
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(.black)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(.white)
            )
        }
        .buttonStyle(.plain)
    }

    private func iconButton(systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 23, weight: .regular))
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
        }
        .buttonStyle(.plain)
    }

    private func sendMessage() {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false else { return }
        draft = ""

        Task {
            await viewModel.sendMessage(trimmed)
        }
    }
}

private struct ModelMenuCard: View {
    @Binding var selectedMode: ExecutionMode

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Codex Bridge Mode")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(CrabshellTheme.subtleText)
                .padding(.bottom, 18)

            VStack(spacing: 18) {
                ForEach(ExecutionMode.allCases) { mode in
                    Button {
                        selectedMode = mode
                    } label: {
                        HStack(alignment: .top, spacing: 14) {
                            Image(systemName: selectedMode == mode ? "checkmark" : "")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 16, height: 22)

                            VStack(alignment: .leading, spacing: 4) {
                                Text(mode.title)
                                    .font(.system(size: 19, weight: .medium))
                                    .foregroundStyle(.white)
                                Text(mode.subtitle)
                                    .font(.system(size: 14, weight: .regular))
                                    .foregroundStyle(CrabshellTheme.subtleText)
                                    .multilineTextAlignment(.leading)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 22)
        .frame(width: 260, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(CrabshellTheme.menu)
                .overlay {
                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                }
        )
        .shadow(color: .black.opacity(0.32), radius: 28, x: 0, y: 24)
    }
}

private struct CrabshellTheme {
    static let background = Color.black
    static let panel = Color(red: 0.07, green: 0.07, blue: 0.09)
    static let card = Color(red: 0.12, green: 0.12, blue: 0.14)
    static let menu = Color(red: 0.04, green: 0.04, blue: 0.05)
    static let composer = Color(red: 0.14, green: 0.14, blue: 0.16)
    static let userBubble = Color(red: 0.15, green: 0.15, blue: 0.17)
    static let floatingControl = Color(red: 0.12, green: 0.12, blue: 0.14)
    static let subtleText = Color(red: 0.56, green: 0.56, blue: 0.60)
    static let secondaryText = Color(red: 0.70, green: 0.70, blue: 0.73)
    static let placeholder = Color(red: 0.48, green: 0.48, blue: 0.50)
    static let cursor = Color(red: 0.30, green: 0.68, blue: 1.00)
}

#Preview {
    ShellChatView()
}
