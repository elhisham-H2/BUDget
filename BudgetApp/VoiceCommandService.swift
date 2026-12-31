import SwiftUI
import Combine
#if os(iOS)
import Speech
import AVFoundation
#endif

// MARK: - On-Device Hold-to-Speak Speech Recognizer

#if os(iOS)
nonisolated private final class SpeechRequestBox: @unchecked Sendable {
    let request: SFSpeechAudioBufferRecognitionRequest
    init(_ request: SFSpeechAudioBufferRecognitionRequest) {
        self.request = request
    }
}
#endif

@MainActor
final class VoiceCommandRecognizer: ObservableObject {
    static let shared = VoiceCommandRecognizer()

    @Published var transcript: String = ""
    @Published var isRecording: Bool = false
    @Published var errorMessage: String? = nil
    @Published var statusLabel: String = "Hold or tap mic to speak"

    #if os(iOS)
    private var audioEngine: AVAudioEngine?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    #endif

    private init() {}

    func startRecording() async {
        guard !isRecording else { return }
        errorMessage = nil

        #if os(iOS)
        guard Bundle.main.object(forInfoDictionaryKey: "NSMicrophoneUsageDescription") != nil,
              Bundle.main.object(forInfoDictionaryKey: "NSSpeechRecognitionUsageDescription") != nil else {
            errorMessage = "Microphone and Speech Recognition usage descriptions are missing."
            return
        }

        let speechAuth = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
        guard speechAuth == .authorized else {
            errorMessage = "Speech recognition permission was denied. Enable it in Settings."
            return
        }

        let micAllowed = await AVAudioApplication.requestRecordPermission()
        guard micAllowed else {
            errorMessage = "Microphone permission was denied. Enable it in Settings."
            return
        }

        guard let recognizer = SFSpeechRecognizer(locale: Locale.current) ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US")),
              recognizer.isAvailable else {
            errorMessage = "On-device speech recognizer is currently unavailable."
            return
        }

        stopRecording(silent: true)

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: [.duckOthers])
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            if recognizer.supportsOnDeviceRecognition {
                request.requiresOnDeviceRecognition = true
            }

            let engine = AVAudioEngine()
            let inputNode = engine.inputNode
            let recordingFormat = inputNode.outputFormat(forBus: 0)
            let box = SpeechRequestBox(request)
            inputNode.removeTap(onBus: 0)
            try inputNode.installAudioTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { readOnlyBuffer, _ in
                let frameCount = AVAudioFrameCount(readOnlyBuffer.frameLength)
                guard frameCount > 0,
                      let pcmBuffer = AVAudioPCMBuffer(pcmFormat: readOnlyBuffer.format, frameCapacity: frameCount) else {
                    return
                }
                pcmBuffer.frameLength = frameCount
                readOnlyBuffer.withUnsafeAudioBufferList { srcPtr in
                    let srcList = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: srcPtr))
                    let dstList = UnsafeMutableAudioBufferListPointer(pcmBuffer.mutableAudioBufferList)
                    for index in 0..<min(srcList.count, dstList.count) {
                        guard let srcData = srcList[index].mData, let dstData = dstList[index].mData else { continue }
                        let byteCount = min(Int(srcList[index].mDataByteSize), Int(dstList[index].mDataByteSize))
                        memcpy(dstData, srcData, byteCount)
                        dstList[index].mDataByteSize = UInt32(byteCount)
                    }
                }
                box.request.append(pcmBuffer)
            }

            engine.prepare()
            try engine.start()

            audioEngine = engine
            recognitionRequest = request
            isRecording = true
            statusLabel = recognizer.supportsOnDeviceRecognition ? "Listening on-device…" : "Listening…"

            recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
                Task { @MainActor in
                    guard let self else { return }
                    if let result {
                        self.transcript = result.bestTranscription.formattedString
                    }
                    if error != nil || (result?.isFinal ?? false) {
                        self.stopRecording(silent: true)
                    }
                }
            }
        } catch {
            stopRecording(silent: true)
            errorMessage = error.localizedDescription
        }
        #else
        errorMessage = "Voice capture is only supported on iOS."
        #endif
    }

    func stopRecording(silent: Bool = false) {
        #if os(iOS)
        if let engine = audioEngine {
            if engine.isRunning { engine.stop() }
            engine.inputNode.removeTap(onBus: 0)
        }
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        audioEngine = nil
        recognitionRequest = nil
        recognitionTask = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
        isRecording = false
        if !silent {
            statusLabel = transcript.isEmpty ? "Tap mic to speak" : "Ready to route"
        }
    }
}

// MARK: - Voice Command Sheet & Mic Button

enum VoicePreferredDestination: String, Sendable {
    case auto = "Smart Route"
    case transaction = "Transaction"
    case coach = "Buddy Chat"
    case planner = "Planner"
    case note = "Quick Note"
}

struct VoiceMicButton: View {
    @EnvironmentObject var store: AppDataStore
    var destination: VoicePreferredDestination = .auto
    var onInsert: ((String) -> Void)? = nil

    @State private var showingSheet = false

    var body: some View {
        Button {
            showingSheet = true
            H2Haptic.tap()
        } label: {
            Image(systemName: "mic.fill")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(store.activeAccent.inkHighlight)
                .frame(width: 36, height: 36)
                .background(store.activeAccent.primary.opacity(0.18), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(store.l("Voice Entry"))
        .sheet(isPresented: $showingSheet) {
            VoiceCommandSheet(preferredDestination: destination, onInsert: onInsert)
                .environmentObject(store)
        }
    }
}

struct VoiceCommandSheet: View {
    @EnvironmentObject var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var recognizer = VoiceCommandRecognizer.shared

    var preferredDestination: VoicePreferredDestination = .auto
    var onInsert: ((String) -> Void)? = nil

    @State private var outcomeMessage: String? = nil
    @State private var isRouting = false

    private var cleanedText: String {
        recognizer.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)
                ScrollView {
                    VStack(spacing: 18) {
                        VStack(spacing: 10) {
                            ZStack {
                                Circle()
                                    .fill(recognizer.isRecording ? Color.red.opacity(0.22) : store.activeAccent.primary.opacity(0.18))
                                    .frame(width: 96, height: 96)
                                Image(systemName: recognizer.isRecording ? "waveform.circle.fill" : "mic.circle.fill")
                                    .font(.system(size: 56))
                                    .foregroundStyle(recognizer.isRecording ? Color.red : store.activeAccent.inkHighlight)
                            }

                            Text(store.l(recognizer.isRecording ? "Listening…" : "Hold to Speak or Tap Mic"))
                                .font(.headline.bold())

                            Text(store.l("On-device speech stays private. Edit the text or pick where to send it."))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)

                            HStack(spacing: 12) {
                                Button {
                                    Task {
                                        if recognizer.isRecording {
                                            recognizer.stopRecording()
                                        } else {
                                            await recognizer.startRecording()
                                        }
                                    }
                                } label: {
                                    Label(
                                        recognizer.isRecording ? store.l("Stop") : store.l("Start Listening"),
                                        systemImage: recognizer.isRecording ? "stop.fill" : "mic.fill"
                                    )
                                    .font(.subheadline.bold())
                                    .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(recognizer.isRecording ? .red : store.activeAccent.primary)

                                if !cleanedText.isEmpty {
                                    Button(store.l("Clear")) {
                                        recognizer.transcript = ""
                                        outcomeMessage = nil
                                    }
                                    .buttonStyle(.bordered)
                                }
                            }
                            .gesture(
                                DragGesture(minimumDistance: 0)
                                    .onChanged { _ in
                                        if !recognizer.isRecording {
                                            Task { await recognizer.startRecording() }
                                        }
                                    }
                                    .onEnded { _ in
                                        if recognizer.isRecording {
                                            recognizer.stopRecording()
                                        }
                                    }
                            )
                        }
                        .padding(16)
                        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)

                        VStack(alignment: .leading, spacing: 8) {
                            Text(store.l("Transcript"))
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)
                            TextEditor(text: $recognizer.transcript)
                                .scrollContentBackground(.hidden)
                                .frame(minHeight: 110)
                                .padding(10)
                                .background(H2Theme.obsidianSurface, in: .rect(cornerRadius: 14))
                        }

                        if let error = recognizer.errorMessage {
                            Text(error)
                                .font(.caption)
                                .foregroundStyle(.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        if let outcomeMessage {
                            HStack(spacing: 8) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.green)
                                Text(outcomeMessage)
                                    .font(.subheadline.bold())
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.green.opacity(0.16), in: .rect(cornerRadius: 12))
                        }

                        if !cleanedText.isEmpty {
                            VStack(spacing: 10) {
                                if let onInsert {
                                    Button {
                                        recognizer.stopRecording(silent: true)
                                        onInsert(cleanedText)
                                        recognizer.transcript = ""
                                        dismiss()
                                    } label: {
                                        Label(store.l("Use in \(preferredDestination.rawValue)"), systemImage: "arrow.down.circle.fill")
                                            .font(.subheadline.bold())
                                            .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(store.activeAccent.primary)
                                }

                                Button {
                                    Task { await routeAsExpense() }
                                } label: {
                                    Label(store.l("Log as Transaction"), systemImage: "dollarsign.circle.fill")
                                        .font(.subheadline.bold())
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.bordered)
                                .disabled(isRouting)

                                Button {
                                    Task { await askBuddyAndExecute() }
                                } label: {
                                    Label(store.l("Run with Buddy H²"), systemImage: "sparkles")
                                        .font(.subheadline.bold())
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.bordered)
                                .disabled(isRouting)

                                HStack(spacing: 10) {
                                    Button {
                                        addPlannerTask()
                                    } label: {
                                        Label(store.l("Planner Task"), systemImage: "calendar.badge.plus")
                                            .font(.caption.bold())
                                            .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(.bordered)

                                    Button {
                                        saveQuickNote()
                                    } label: {
                                        Label(store.l("Quick Note"), systemImage: "note.text.badge.plus")
                                            .font(.caption.bold())
                                            .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(.bordered)
                                }
                            }
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle(store.l("Voice Command"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.l("Done")) {
                        recognizer.stopRecording(silent: true)
                        dismiss()
                    }
                }
            }
            .onDisappear {
                recognizer.stopRecording(silent: true)
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }

    private func routeAsExpense() async {
        guard !cleanedText.isEmpty else { return }
        isRouting = true
        defer { isRouting = false }
        let draft = await FinanceIntelligenceService.parseNaturalLanguageTransaction(cleanedText, categories: store.categories)
        let amt = max(0, draft.amount)
        guard amt > 0 else {
            outcomeMessage = store.l("No dollar amount detected. Try saying 'Coffee 6.50' or save as a Note/Task.")
            return
        }
        let cat = store.categories.first { $0.name.localizedCaseInsensitiveContains(draft.categoryHint) }
            ?? store.categories.first
        guard let categoryId = cat?.id else { return }
        let tx = store.applyingMerchantRules(to: AppTransaction(
            title: draft.title.isEmpty ? "Voice Entry" : draft.title,
            amount: amt,
            type: draft.isIncome ? .income : .expense,
            categoryId: categoryId,
            date: Date(),
            notes: cleanedText,
            isRecurring: draft.isRecurring,
            paymentMethod: .applePay
        ))
        store.addTransactionApplyingRuleSplits(tx)
        H2Haptic.success()
        outcomeMessage = "\(store.l("Logged")): \(tx.title) (\(amt.formattedCurrency(localeIdentifier: store.activeLocaleIdentifier)))"
    }

    private func askBuddyAndExecute() async {
        guard !cleanedText.isEmpty else { return }
        isRouting = true
        defer { isRouting = false }
        let turn = await CoachActionEngine.respond(to: cleanedText, store: store)
        if let firstAction = turn.actions.first {
            let msg = store.perform(firstAction)
            H2Haptic.success()
            outcomeMessage = msg
        } else {
            outcomeMessage = turn.reply.answer
        }
    }

    private func addPlannerTask() {
        guard !cleanedText.isEmpty else { return }
        PlannerStore.shared.addQuick(cleanedText)
        H2Haptic.success()
        outcomeMessage = store.l("Added to Planner & Reminders.")
    }

    private func saveQuickNote() {
        guard !cleanedText.isEmpty else { return }
        let titleGuess = cleanedText.split(separator: " ").prefix(5).joined(separator: " ")
        NotesStudioStore.shared.upsert(NoteEntry(title: titleGuess, body: cleanedText, folder: .personal))
        H2Haptic.success()
        outcomeMessage = store.l("Saved to Notes Studio.")
    }
}
