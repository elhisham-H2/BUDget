import SwiftUI

struct AICoachView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore

    @State private var report: FinancialCoachReport?
    @State private var isGeneratingReport = false
    @State private var questionText = ""
    @State private var chatHistory: [CoachTurn] = []
    @State private var isAsking = false
    /// Actions already executed, with the confirmation message shown in place of the button.
    @State private var completedActions: [UUID: String] = [:]

    @State private var openedTool: PowerTool?

    private let quickPrompts = [
        "Gas 40, lunch 12, got paid 500",
        "How do I keep a receipt?",
        "Show my subscriptions",
        "Build a 50/30/20 budget",
        "Log $18 Chipotle lunch",
        "Move $50 from Random to Food",
        "What if I get a $300 raise?",
        "Plan a $80 night out",
        "Can I afford $120 tonight?",
        "What bills are due next?"
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 18) {
                        HStack(spacing: 14) {
                            BuddyImage(height: 92)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(store.l("Buddy"))
                                    .font(.system(.title2, design: .rounded, weight: .heavy))
                                    .foregroundStyle(.white)
                                Text(store.l("Your financial buddy"))
                                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.85))
                                Text(FinanceIntelligenceService.availabilityLabel)
                                    .font(.caption)
                                    .foregroundStyle(.white.opacity(0.7))
                            }
                            Spacer()
                            Button {
                                Task { await loadReport() }
                            } label: {
                                Image(systemName: "arrow.clockwise")
                                    .font(.subheadline.bold())
                                    .foregroundStyle(.white)
                                    .frame(width: 44, height: 44)
                                    .background(.white.opacity(0.14), in: .circle)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(store.l("Refresh"))
                            .disabled(isGeneratingReport)
                        }
                        .padding(16)
                        .background(store.activeAccent.heroColor, in: .rect(cornerRadius: 28, style: .continuous))

                        if isGeneratingReport {
                            VStack(spacing: 12) {
                                ProgressView()
                                    .controlSize(.large)
                                    .tint(store.activeAccent.inkHighlight)
                                Text("Analyzing budgets, bills, cards & cashflow…")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(32)
                            .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
                        } else if let report {
                            reportCard(report)
                        }

                        VStack(alignment: .leading, spacing: 12) {
                            Text("ASK YOUR BUDDY H²")
                                .font(.system(size: 11, weight: .black, design: .rounded))
                                .foregroundStyle(store.activeAccent.inkHighlight)
                                .kerning(1.1)

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(quickPrompts, id: \.self) { prompt in
                                        Button {
                                            questionText = prompt
                                            Task { await sendQuestion() }
                                        } label: {
                                            Text(H2L10n.t(prompt))
                                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 8)
                                                .background(store.activeAccent.primary.opacity(0.22))
                                                .foregroundStyle(store.activeAccent.inkHighlight)
                                                .clipShape(Capsule())
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }

                            HStack(spacing: 8) {
                                TextField("Ask, or tell H² what to do…", text: $questionText)
                                    .submitLabel(.send)
                                    .onSubmit { if !isAsking { Task { await sendQuestion() } } }
                                    .textFieldStyle(.plain)
                                    .foregroundStyle(H2Theme.primaryText)
                                    .padding(12)
                                    .background(H2Theme.obsidianElevated)
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                                Button {
                                    Task { await sendQuestion() }
                                } label: {
                                    if isAsking {
                                        ProgressView()
                                            .frame(width: 22, height: 22)
                                    } else {
                                        Image(systemName: "arrow.up.circle.fill")
                                            .font(.system(size: 26))
                                    }
                                }
                                .buttonStyle(.glassProminent)
                                .tint(store.activeAccent.primary)
                                .disabled(questionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isAsking)
                            }

                            ForEach(chatHistory) { item in
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(item.question)
                                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                                        .foregroundStyle(store.activeAccent.inkHighlight)

                                    Text(item.reply.answer)
                                        .font(.subheadline)
                                        .foregroundStyle(H2Theme.primaryText)

                                    Label(item.reply.suggestedAction, systemImage: "lightbulb.fill")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.orange)
                                        .padding(8)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(Color.orange.opacity(0.14))
                                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                                    ForEach(item.actions) { action in
                                        actionButton(action)
                                    }
                                }
                                .padding(14)
                                .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
                            }
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle("Buddy H²")
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(item: $openedTool) { PowerToolDestination(tool: $0) }
            .task {
                if report == nil {
                    await loadReport()
                }
            }
        }
    }

    @ViewBuilder
    private func reportCard(_ report: FinancialCoachReport) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Gauge(value: Double(report.healthScore), in: 0...100) {
                    Text("Score")
                } currentValueLabel: {
                    Text("\(report.healthScore)")
                        .font(.system(size: 18, weight: .heavy, design: .rounded))
                        .foregroundStyle(H2Theme.primaryText)
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .tint(report.healthScore >= 75 ? .green : .orange)
                .scaleEffect(1.15)
                .frame(width: 62, height: 62)

                VStack(alignment: .leading, spacing: 4) {
                    Text("BUDGET HEALTH SCORE")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(store.activeAccent.inkHighlight)
                    Text(report.headline)
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(H2Theme.primaryText)
                }
            }

            Text(report.summary)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Divider().overlay(H2Theme.subtleStroke)

            bulletSection(title: "WHAT'S WORKING", icon: "checkmark.circle.fill", color: .green, items: report.wins)
            bulletSection(title: "WATCH OUTS", icon: "exclamationmark.triangle.fill", color: .orange, items: report.watchOuts)
            bulletSection(title: "NEXT BEST MOVES", icon: "bolt.fill", color: store.activeAccent.inkHighlight, items: report.actionSteps)
        }
        .padding(18)
        .h2ObsidianCard(cornerRadius: 22, accent: store.activeAccent, glow: 0.24)
    }

    @ViewBuilder
    private func actionButton(_ action: CoachAction) -> some View {
        if let done = completedActions[action.id] {
            Label(done, systemImage: "checkmark.seal.fill")
                .font(.caption.weight(.bold))
                .foregroundStyle(.green)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.green.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        } else {
            Button {
                if case .openTool(let tool) = action.kind { openedTool = tool; return }
                let message = store.perform(action)
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                    completedActions[action.id] = message
                }
            } label: {
                Label(action.title, systemImage: action.icon)
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.glassProminent)
            .tint(store.activeAccent.primary)
            .disabled(store.isKidRestrictedMode || store.isEmployeeRestrictedMode)
        }
    }

    private func bulletSection(title: String, icon: String, color: Color, items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(H2L10n.t(title))
                .font(.system(size: 10, weight: .black, design: .rounded))
                .foregroundStyle(color)
                .kerning(0.8)

            ForEach(items, id: \.self) { item in
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: icon)
                        .font(.caption)
                        .foregroundStyle(color)
                        .padding(.top, 2)
                    Text(item)
                        .font(.caption)
                        .foregroundStyle(H2Theme.primaryText.opacity(0.9))
                }
            }
        }
    }

    private func loadReport() async {
        isGeneratingReport = true
        let generated = await FinanceIntelligenceService.generateFinancialAudit(store: store)
        report = generated
        isGeneratingReport = false
    }

    private func sendQuestion() async {
        let q = questionText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        isAsking = true
        questionText = ""
        let turn = await CoachActionEngine.respond(to: q, store: store)
        chatHistory.insert(turn, at: 0)
        isAsking = false
    }
}
