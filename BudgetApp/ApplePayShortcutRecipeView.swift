import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Shared Apple Pay → Shortcuts recipe: per-card link picker, copy button, and the steps for inserting
/// the "Numbers" (Get Numbers from Input) and "URL Encoded Text" (URL Encode) variables.
struct ApplePayShortcutRecipeView: View {
    @EnvironmentObject var store: AppDataStore

    /// When false, only the link + copy button are shown (compact card layout).
    var showsSteps: Bool = true

    @State private var selectedCardId: UUID?
    @State private var copiedCardId: UUID??

    private var walletPassService: WalletPassService { .shared }

    private var selectedCard: WalletCard? {
        guard let selectedCardId else { return nil }
        return store.cards.first(where: { $0.id == selectedCardId })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !store.cards.isEmpty {
                Picker("Card", selection: $selectedCardId) {
                    Text("Any card").tag(UUID?.none)
                    ForEach(store.cards) { card in
                        Text("\(card.nickname) ••\(card.last4)").tag(UUID?.some(card.id))
                    }
                }
                .pickerStyle(.menu)
                .tint(store.activeAccent.inkHighlight)
            }

            if showsSteps {
                steps(walletPassService.automaticRecipeSteps(for: selectedCard))
            } else {
                Text("In Shortcuts, make a Transaction automation and add BUDget's \"Log Apple Pay Purchase\" action. Purchases are then logged by themselves. Full steps: Plan → Apple Pay Setup.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            DisclosureGroup("Use a link instead (opens BUDget to confirm)") {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("LINK TO PASTE IN \"OPEN URLS\"")
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .foregroundStyle(store.activeAccent.inkHighlight)
                        Text(walletPassService.shortcutsBaseURL(for: selectedCard))
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(H2Theme.primaryText)
                            .textSelection(.enabled)
                        Text("Then insert variables so it reads:")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text(walletPassService.shortcutsURLPreview(for: selectedCard))
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(H2Theme.obsidianElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                    Button {
                        copy(walletPassService.shortcutsBaseURL(for: selectedCard))
                        copiedCardId = .some(selectedCardId)
                    } label: {
                        Label(
                            copiedCardId == .some(selectedCardId) ? "Copied" : "Copy Link",
                            systemImage: copiedCardId == .some(selectedCardId) ? "checkmark" : "doc.on.doc"
                        )
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(store.activeAccent.primary)

                    if showsSteps {
                        VStack(alignment: .leading, spacing: 14) {
                            ForEach(walletPassService.shortcutsRecipeSteps(for: selectedCard)) { step in
                                StepRow(number: "\(step.id)", title: step.title, description: step.detail, accent: store.activeAccent)
                            }
                        }
                        .padding(.top, 4)
                    } else {
                        Text("In Shortcuts, insert the \"\(WalletPassService.amountVariableName)\" variable (from Get Numbers from Input → Amount) after amount= and \"\(WalletPassService.merchantVariableName)\" (from URL Encode → Merchant) after title=. Typed placeholder text is never filled in.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.top, 8)
            }
            .font(.caption)
            .tint(store.activeAccent.inkHighlight)
        }
        .onChange(of: selectedCardId) { _, _ in
            copiedCardId = nil
        }
        .onAppear {
            if selectedCardId == nil {
                selectedCardId = store.cards.first(where: { $0.isApplePayLinked })?.id
            }
        }
    }

    private func steps(_ list: [WalletPassService.ShortcutRecipeStep]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(list) { step in
                StepRow(number: "\(step.id)", title: step.title, description: step.detail, accent: store.activeAccent)
            }
        }
    }

    private func copy(_ text: String) {
        #if canImport(UIKit) && !os(tvOS)
        UIPasteboard.general.string = text
        #elseif canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
    }
}
