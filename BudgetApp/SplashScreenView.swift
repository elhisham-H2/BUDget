import SwiftUI

struct SplashScreenView: View {
    @State private var isAnimating = false
    @State private var pulseGlow = false
    @Binding var isPresented: Bool

    var body: some View {
        ZStack {
            H2Theme.obsidianBlack
                .ignoresSafeArea()

            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            H2Theme.royalPurple.opacity(0.45),
                            H2Theme.deepPlum.opacity(0.22),
                            Color.clear
                        ],
                        center: .center,
                        startRadius: 20,
                        endRadius: 210
                    )
                )
                .frame(width: 360, height: 360)
                .scaleEffect(pulseGlow ? 1.15 : 0.95)
                .animation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true), value: pulseGlow)

            VStack(spacing: 22) {
                Image(AppIconChoice.current.logo)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 132, height: 132)
                    .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 30, style: .continuous)
                            .stroke(H2Theme.borderGradient(accent: .royalPurple), lineWidth: 1.2)
                    )
                    .shadow(color: H2Theme.royalPurple.opacity(0.55), radius: 28, x: 0, y: 12)
                    .scaleEffect(isAnimating ? 1.0 : 0.72)
                    .opacity(isAnimating ? 1.0 : 0.0)

                VStack(spacing: 6) {
                    Text("BUDget")
                        .font(.system(size: 36, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .kerning(1.6)

                    Text("WITH H² • YOUR FINANCIAL BUDDY")
                        .font(.system(size: 11, weight: .black, design: .rounded))
                        .foregroundStyle(H2Theme.orchidGlow)
                        .kerning(2.6)
                }
                .opacity(isAnimating ? 1.0 : 0.0)
                .offset(y: isAnimating ? 0 : 14)
            }
        }
        .onAppear {
            withAnimation(.spring(response: 0.7, dampingFraction: 0.7)) {
                isAnimating = true
            }
            pulseGlow = true

            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1.5))
                withAnimation(.easeInOut(duration: 0.45)) {
                    isPresented = false
                }
            }
        }
    }
}
