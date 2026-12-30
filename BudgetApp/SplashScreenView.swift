import SwiftUI

/// Buddy pops up while the app opens.
struct SplashScreenView: View {
    @AppStorage(AppIconChoice.key) private var icon = AppIconChoice.classic
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var isUp = false
    @Binding var isPresented: Bool

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            Circle()
                .fill(H2Theme.globe(.travel))
                .frame(width: 290, height: 290)
                .scaleEffect(isUp || reducesMotion ? 1 : 0.01)
                .overlay(alignment: .bottom) {
                    LivingBuddy(picture: Image(SeasonLook.outfit(icon).buddy), mood: .happy, hasLightFace: SeasonLook.outfit(icon) == .white)
                        .frame(height: 330)
                        .offset(y: isUp || reducesMotion ? 0 : 420)
                        .mask(alignment: .bottom) {
                            UnevenRoundedRectangle(bottomLeadingRadius: 145, bottomTrailingRadius: 145).frame(width: 290, height: 420)
                        }
                }
                .offset(y: -40)
            VStack {
                Spacer()
                Text("BUDget")
                    .font(.system(size: 60, weight: .heavy, design: .rounded))
                    .tracking(-2)
                    .foregroundStyle(.white)
                    .opacity(isUp ? 1 : 0)
                    .padding(.bottom, 84)
            }
        }
        .onAppear {
            withAnimation(reducesMotion ? nil : .spring(response: 0.55, dampingFraction: 0.62)) { isUp = true }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1.2))
                withAnimation(.easeInOut(duration: 0.3)) { isPresented = false }
            }
        }
    }
}
