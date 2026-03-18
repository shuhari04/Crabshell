import SwiftUI

struct UserAppHomeView: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.96, green: 0.94, blue: 0.89),
                    Color(red: 0.86, green: 0.91, blue: 0.93)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 18) {
                Text("Your App")
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(red: 0.08, green: 0.12, blue: 0.18))

                Text("This surface is the editable UserApp layer. Your Mac agent should build the first real version of the product here while Crabshell Core keeps the bridge, shell, and recovery entry intact.")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Color(red: 0.20, green: 0.25, blue: 0.30))
                    .lineSpacing(4)

                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(Color.white.opacity(0.8))
                    .frame(height: 240)
                    .overlay {
                        VStack(spacing: 12) {
                            Image(systemName: "hammer.circle.fill")
                                .font(.system(size: 44, weight: .regular))
                                .foregroundStyle(Color(red: 0.10, green: 0.35, blue: 0.58))
                            Text("Waiting for your first generated screen")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(Color(red: 0.10, green: 0.14, blue: 0.18))
                            Text("Open the assistant bubble and ask the Mac agent to build your first feature in UserApp.")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(Color(red: 0.30, green: 0.34, blue: 0.38))
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 24)
                        }
                    }
            }
            .padding(28)
        }
    }
}

#Preview {
    UserAppHomeView()
}
