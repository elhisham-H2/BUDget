import CoreImage.CIFilterBuiltins
import SwiftUI

/// The person who made BUDget. All of it is already public on Instagram.
enum AskH2 {
    static let handle = "h2.buddy"
    static let hiddenKey = "h2_ask_hidden_v1"
}

enum QRCode {
    static func image(_ text: String) -> Image? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 12, y: 12)), let picture = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return Image(decorative: picture, scale: 1)
    }
}

/// Your own requests once My Business is set up. Everyone else can ask a real person for help.
struct HelpCard: View {
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var keeper = BusinessKeeper.shared
    @Environment(\.openURL) private var openURL
    @AppStorage(AskH2.hiddenKey) private var isHidden = false
    @State private var isOpen = false
    @State private var showingFeedback = false
    /// In the chat it can't be hidden, because it only shows on an empty one.
    var isPlain = false

    var body: some View {
        Group {
            if store.isKidRestrictedMode || store.isEmployeeRestrictedMode {
                EmptyView()
            } else if !keeper.data.handle.isEmpty || !keeper.data.requests.isEmpty {
                let waiting = keeper.data.open.filter { $0.stage != .done }.count
                card(icon: "storefront.fill", title: keeper.data.name.isEmpty ? store.l("My Business") : keeper.data.name, note: waiting == 0 ? store.l("Nobody's waiting. Nice.") : "\(waiting) \(store.l("open requests"))", button: "Open", showFeedbackButton: false) { isOpen = true }
            } else if isPlain || !isHidden {
                card(icon: "bubble.left.and.bubble.right.fill", title: store.l("Need a real person?"), note: store.l("DM @h2.buddy on Instagram or send feedback anytime. The first chat is free."), button: "Message @h2.buddy", showFeedbackButton: true) {
                    if let url = BusinessData.message(AskH2.handle) { openURL(url) }
                }
            }
        }
        .sheet(isPresented: $isOpen) { PowerToolDestination(tool: .business).h2Sheet(store) }
        .sheet(isPresented: $showingFeedback) { FeedbackCenterSheet().h2Sheet(store) }
    }

    private func card(icon: String, title: String, note: String, button: String, showFeedbackButton: Bool, action: @escaping () -> Void) -> some View {
        HalalCard {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: icon).font(.system(size: 22, weight: .bold)).foregroundStyle(.black).frame(width: 54, height: 54).background(H2Theme.pop(BuddyPlace.money.tint), in: .circle)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 20, weight: .heavy, design: .rounded))
                    Text(note).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if !isPlain, button != "Open" { Button { withAnimation { isHidden = true } } label: { Image(systemName: "xmark").font(.system(size: 13, weight: .heavy)).foregroundStyle(.secondary).frame(width: 44, height: 44) }.buttonStyle(.plain).accessibilityLabel(store.l("Hide")) }
            }
            if showFeedbackButton {
                HStack(spacing: 10) {
                    Button(action: action) {
                        Label(store.l(button), systemImage: "paperplane.fill")
                            .font(.subheadline.weight(.bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(store.activeAccent.primary)

                    Button {
                        showingFeedback = true
                    } label: {
                        Label(store.l("Feedback"), systemImage: "sparkles")
                            .font(.subheadline.weight(.bold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.bordered)
                }
            } else {
                Button(action: action) { Text(store.l(button)).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 8) }.buttonStyle(.borderedProminent).tint(store.activeAccent.primary)
            }
        }
    }
}
