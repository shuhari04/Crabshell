import SwiftUI

struct RootView: View {
    @AppStorage("crabshell.userAppActivated") private var userAppActivated = false
    @State private var isShellPresented = false

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            if userAppActivated {
                UserAppHomeView()
            } else {
                ShellLandingView {
                    userAppActivated = true
                    isShellPresented = true
                }
            }

            if userAppActivated {
                FloatingAssistantButton {
                    isShellPresented = true
                }
                .padding(.trailing, 20)
                .padding(.bottom, 28)
            }
        }
        .sheet(isPresented: $isShellPresented) {
            NavigationStack {
                ShellChatView()
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Done") {
                                isShellPresented = false
                            }
                        }
                    }
            }
        }
    }
}

private struct ShellLandingView: View {
    let startBuilding: () -> Void

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.05, green: 0.05, blue: 0.06),
                    Color(red: 0.10, green: 0.10, blue: 0.12),
                    Color(red: 0.18, green: 0.20, blue: 0.25)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 24) {
                Spacer()

                VStack(spacing: 14) {
                    Text("Create your own app just with a click")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)

                    Text("Crabshell keeps a protected shell on device and lets your Mac agent build the first version of your app inside the UserApp layer.")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.72))
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                        .padding(.horizontal, 28)
                }

                Button(action: startBuilding) {
                    Text("Start Building")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 18)
                        .background(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .fill(.white)
                        )
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 28)

                VStack(alignment: .leading, spacing: 10) {
                    LandingStep(text: "1. Pair with your Mac bridge by QR, local network, or manual URL.")
                    LandingStep(text: "2. Chat with your local agent from your phone.")
                    LandingStep(text: "3. Let the agent edit UserApp, fix red errors, and build back to this device.")
                }
                .padding(22)
                .background(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .fill(Color.white.opacity(0.08))
                )
                .padding(.horizontal, 20)

                Spacer()
            }
        }
        .preferredColorScheme(.dark)
    }
}

private struct LandingStep: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Circle()
                .fill(.white)
                .frame(width: 7, height: 7)
                .padding(.top, 6)

            Text(text)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.84))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct FloatingAssistantButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(Color.white)
                    .frame(width: 62, height: 62)
                Image(systemName: "bubble.left.and.bubble.right.fill")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(.black)
            }
            .shadow(color: .black.opacity(0.24), radius: 18, x: 0, y: 10)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Open assistant")
    }
}

#Preview {
    RootView()
}
