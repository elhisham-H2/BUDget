import SwiftUI

struct AICoachView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore

    @State private var report: FinancialCoachReport?
    @State private var isGeneratingReport = false
    @State private var questionText = ""
    @State private var chatHistory: [(id: UUID, question: String, reply: CoachChatReply)] = []
    @State private var isAsking = false

    private let quickPrompts = [
        "Can I afford CA$120 tonight?",
        "How do I pay off debt faster?",
        "What bills are due next?",
        "How is my savings pace?"
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 18) {
                        HStack(spacing: 10) {
                            Image(systemName: FinanceIntelligenceService.isAppleIntelligenceAvailable ? "apple.intelligence" : "sparkles")
                                .font(.title3)
                                .foregroundStyle(store.activeAccent.highlight)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("H² • Your Financial Buddy")
                                    .font(.system(.headline, design: .rounded, weight: .bold))
                                    .foregroundStyle(H2Theme.primaryText)
                                Text(FinanceIntelligenceService.availabilityLabel)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button {
                                Task { await loadReport() }
                            } label: {
                                Image(systemName: "arrow.clockwise")
                                    .font(.subheadline.bold())
                            }
                            .buttonStyle(.glass)
                            .tint(store.activeAccent.highlight)
                            .disabled(isGeneratingReport)
                        }
                        .padding(14)
                        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)

                        if isGeneratingReport {
                            VStack(spacing: 12) {
                                ProgressView()
                                    .controlSize(.large)
                                    .tint(store.activeAccent.highlight)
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
                                .foregroundStyle(store.activeAccent.highlight)
                                .kerning(1.1)

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(quickPrompts, id: \.self) { prompt in
                                        Button {
                                            questionText = prompt
                                            Task { await sendQuestion() }
                                        } label: {
                                            Text(prompt)
                                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 8)
                                                .background(store.activeAccent.primary.opacity(0.22))
                                                .foregroundStyle(store.activeAccent.highlight)
                                                .clipShape(Capsule())
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }

                            HStack(spacing: 8) {
                                TextField("Ask about affordability, bills, debt…", text: $questionText)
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

                            ForEach(chatHistory, id: \.id) { item in
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(item.question)
                                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                                        .foregroundStyle(store.activeAccent.highlight)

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
                .tint(report.healthScore >= 75 ? .green : (report.healthScore >= 50 ? .orange : .red))
                .scaleEffect(1.15)
                .frame(width: 62, height: 62)

                VStack(alignment: .leading, spacing: 4) {
                    Text("BUDGET HEALTH SCORE")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(store.activeAccent.highlight)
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
            bulletSection(title: "NEXT BEST MOVES", icon: "bolt.fill", color: store.activeAccent.highlight, items: report.actionSteps)
        }
        .padding(18)
        .h2ObsidianCard(cornerRadius: 22, accent: store.activeAccent, glow: 0.24)
    }

    private func bulletSection(title: String, icon: String, color: Color, items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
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
        let reply = await FinanceIntelligenceService.askCoach(question: q, store: store)
        chatHistory.insert((id: UUID(), question: q, reply: reply), at: 0)
        isAsking = false
    }
}
