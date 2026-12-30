import Combine
import AVFoundation
import SwiftUI

// MARK: - Where the words come from

struct Verse: Codable, Hashable, Identifiable, Sendable {
    var number: Int
    var text: String
    var meaning: String?
    var id: Int { number }
}

struct QuranSurah: Decodable, Identifiable, Sendable {
    var n: Int, a: String, t: String, e: String, p: String, v: [String]
    var id: Int { n }
    /// The whole Quran in Arabic is inside the app, so it opens with no internet.
    static let all: [QuranSurah] = Bundle.main.url(forResource: "quran", withExtension: "json").flatMap { try? JSONDecoder().decode([QuranSurah].self, from: Data(contentsOf: $0)) } ?? []
    /// Counted from the first verse of the Quran, the way recitations are numbered.
    static func position(_ surah: Int, _ verse: Int) -> Int { all.prefix(surah - 1).reduce(0) { $0 + $1.v.count } + verse }
}

struct BibleTranslation: Codable, Identifiable, Hashable, Sendable {
    var id: String, name: String, language: String
    var textDirection: String?
    var languageEnglishName: String?
}
struct BibleBook: Codable, Identifiable, Hashable, Sendable {
    var id: String, name: String
    var order: Int
    var numberOfChapters: Int
}
struct BibleChapter: Codable, Sendable { var verses: [Verse]; var readers: [String: String] }

enum Scripture {
    static let reciters: [(id: String, name: String, rate: Int)] = [
        ("ar.alafasy", "Mishary Alafasy", 128), ("ar.husary", "Mahmoud Al-Husary", 128), ("ar.minshawi", "Al-Minshawi", 128), ("ar.minshawimujawwad", "Al-Minshawi (Mujawwad)", 64),
        ("ar.abdulbasit", "Abdul Basit", 192), ("ar.abdulbasitmujawwad", "Abdul Basit (Mujawwad)", 192), ("ar.sudais", "Abdurrahman As-Sudais", 192), ("ar.shuraim", "Saud Ash-Shuraim", 128),
        ("ar.ajamy", "Ahmed Al-Ajamy", 128), ("ar.muhammadayoub", "Muhammad Ayyub", 128), ("ar.hudhaify", "Ali Al-Hudhaify", 128), ("ar.muhammadjibreel", "Muhammad Jibreel", 128)
    ]
    static let meanings: [(id: String, name: String)] = [
        ("", "Arabic only"), ("en.sahih", "English, Saheeh International"), ("en.yusufali", "English, Yusuf Ali"), ("fr.hamidullah", "Français"), ("es.cortes", "Español"), ("ur.jalandhry", "اردو"), ("tr.diyanet", "Türkçe"),
        ("id.indonesian", "Bahasa Indonesia"), ("ms.basmeih", "Bahasa Melayu"), ("hi.hindi", "हिन्दी"), ("bn.bengali", "বাংলা"), ("fa.makarem", "فارسی"), ("ru.kuliev", "Русский"), ("de.khoury", "Deutsch"), ("so.abduh", "Soomaali"), ("zh.jian", "中文")
    ]
    static let tanakhBooks: Set<String> = ["GEN", "EXO", "LEV", "NUM", "DEU", "JOS", "JDG", "RUT", "1SA", "2SA", "1KI", "2KI", "1CH", "2CH", "EZR", "NEH", "EST", "JOB", "PSA", "PRO", "ECC", "SNG", "ISA", "JER", "LAM", "EZK", "DAN", "HOS", "JOL", "AMO", "OBA", "JON", "MIC", "NAM", "HAB", "ZEP", "HAG", "ZEC", "MAL"]

    static func recitation(surah: Int, verse: Int, reciter: String) -> URL? {
        guard let found = reciters.first(where: { $0.id == reciter }) else { return nil }
        return URL(string: "https://cdn.islamic.network/quran/audio/\(found.rate)/\(found.id)/\(QuranSurah.position(surah, verse)).mp3")
    }

    /// Everything that's opened once is kept, so it can be read again with no internet.
    static func load(_ address: String) async throws -> Data {
        guard let url = URL(string: address) else { throw URLError(.badURL) }
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("H2Books", isDirectory: true)
        let file = folder.appendingPathComponent(address.replacingOccurrences(of: "https://", with: "").replacingOccurrences(of: "/", with: "_"))
        if let saved = try? Data(contentsOf: file) { return saved }
        let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 20))
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
        var place = folder, values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? place.setResourceValues(values)
        return data
    }

    static func meaning(surah: Int, edition: String) async throws -> [String] {
        struct Reply: Decodable { struct Surah: Decodable { var ayahs: [Ayah] }; struct Ayah: Decodable { var text: String }; var data: Surah }
        return try JSONDecoder().decode(Reply.self, from: await load("https://api.alquran.cloud/v1/surah/\(surah)/\(edition)")).data.ayahs.map(\.text)
    }

    static func translations() async throws -> [BibleTranslation] {
        struct Reply: Decodable { var translations: [BibleTranslation] }
        return try JSONDecoder().decode(Reply.self, from: await load("https://bible.helloao.org/api/available_translations.json")).translations
    }
    static func books(_ translation: String) async throws -> [BibleBook] {
        struct Reply: Decodable { var books: [BibleBook] }
        return try JSONDecoder().decode(Reply.self, from: await load("https://bible.helloao.org/api/\(translation)/books.json")).books.sorted { $0.order < $1.order }
    }
    static func chapter(_ translation: String, _ book: String, _ number: Int) async throws -> BibleChapter {
        try parse(await load("https://bible.helloao.org/api/\(translation)/\(book)/\(number).json"))
    }

    /// Keeps the verses & leaves out headings and footnote marks.
    static func parse(_ data: Data) throws -> BibleChapter {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any], let chapter = root["chapter"] as? [String: Any], let content = chapter["content"] as? [[String: Any]] else { throw CocoaError(.coderReadCorrupt) }
        let verses = content.compactMap { item -> Verse? in
            guard item["type"] as? String == "verse", let number = item["number"] as? Int, let parts = item["content"] as? [Any] else { return nil }
            let text = parts.compactMap { ($0 as? String) ?? ($0 as? [String: Any])?["text"] as? String }.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.joined(separator: " ")
            return text.isEmpty ? nil : Verse(number: number, text: text)
        }
        return BibleChapter(verses: verses, readers: root["thisChapterAudioLinks"] as? [String: String] ?? [:])
    }

    /// Jewish translations & the Hebrew text come first for the Tanakh.
    static func forFaith(_ all: [BibleTranslation], _ faith: Faith) -> [BibleTranslation] {
        guard faith == .jewish else { return all.sorted { ($0.languageEnglishName ?? $0.language, $0.name) < ($1.languageEnglishName ?? $1.language, $1.name) } }
        let words = ["jps", "jewish publication", "tanakh", "leeser", "masoret", "westminster leningrad", "aleppo"]
        return all.filter { item in ["heb", "hbo"].contains(item.language) || words.contains { item.name.lowercased().contains($0) } }
    }
}

// MARK: - Playing

/// Plays one verse after another. The Quran is only ever a real recitation, never a computer voice.
@MainActor
final class VersePlayer: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    @Published private(set) var current: Int?
    @Published private(set) var isPlaying = false
    @Published var problem = false
    var repeats = false
    private let player = AVPlayer()
    private let voice = AVSpeechSynthesizer()
    private var list: [(verse: Int, url: URL?, text: String)] = []
    private var index = 0, language = "en", rate = 1.0
    private var ended: (any NSObjectProtocol)?, failed: (any NSObjectProtocol)?

    override init() {
        super.init()
        voice.delegate = self
    }

    func play(_ list: [(verse: Int, url: URL?, text: String)], from verse: Int, language: String = "en", rate: Double = 1) {
        stop()
        guard let start = list.firstIndex(where: { $0.verse == verse }) ?? (list.isEmpty ? nil : 0) else { return }
        (self.list, index, self.language, self.rate) = (list, start, language, rate)
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
        ended = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: nil, queue: .main) { [weak self] note in
            let item = (note.object as? AVPlayerItem).map(ObjectIdentifier.init)
            MainActor.assumeIsolated { if let self, let item, self.player.currentItem.map(ObjectIdentifier.init) == item { self.next() } }
        }
        failed = NotificationCenter.default.addObserver(forName: AVPlayerItem.failedToPlayToEndTimeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.problem = true; self?.stop() }
        }
        step()
    }

    private func step() {
        guard list.indices.contains(index) else { stop(); return }
        let item = list[index]
        (current, isPlaying) = (item.verse, true)
        if let url = item.url {
            player.replaceCurrentItem(with: AVPlayerItem(url: url))
            player.playImmediately(atRate: Float(rate))
        } else {
            let words = AVSpeechUtterance(string: item.text)
            words.voice = AVSpeechSynthesisVoice(language: language)
            words.rate = AVSpeechUtteranceDefaultSpeechRate * Float(rate)
            voice.speak(words)
        }
    }

    private func next() {
        if !repeats { index += 1 }
        step()
    }

    func pauseOrResume() {
        let isRecording = list.indices.contains(index) && list[index].url != nil
        if isPlaying { if isRecording { player.pause() } else { voice.pauseSpeaking(at: .word) } } else if isRecording { player.playImmediately(atRate: Float(rate)) } else { voice.continueSpeaking() }
        isPlaying.toggle()
    }

    func stop() {
        [ended, failed].compactMap { $0 }.forEach(NotificationCenter.default.removeObserver)
        (ended, failed) = (nil, nil)
        player.replaceCurrentItem(with: nil)
        list = []
        voice.stopSpeaking(at: .immediate)
        (current, isPlaying) = (nil, false)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in if isPlaying, !list.isEmpty { next() } }
    }
}

// MARK: - Choosing a chapter

struct ScriptureView: View {
    @EnvironmentObject private var store: AppDataStore
    let faith: Faith
    @AppStorage("h2_bible_id_v1") private var bible = "BSB"
    @AppStorage("h2_tanakh_id_v1") private var tanakh = ""
    @AppStorage("h2_quran_place_v1") private var quranPlace = ""
    @State private var search = ""
    @State private var translations: [BibleTranslation] = []
    @State private var books: [BibleBook] = []
    @State private var problem = false
    @State private var isPicking = false
    @State private var reading: Reading?
    @State private var revFilter = "all"
    @State private var showBookmarks = false
    struct Reading: Identifiable { var surah: QuranSurah?; var book: BibleBook?; var translation: BibleTranslation?; var chapter = 1; var id: String { "\(surah?.n ?? 0)\(book?.id ?? "")\(chapter)" } }
    private var version: String { faith == .jewish ? tanakh : bible }

    var body: some View {
        ToolPage(title: faith == .islamic ? "Quran" : faith == .jewish ? "Tanakh" : "Bible") {
            HStack(spacing: 10) {
                TextField(store.l("Search"), text: $search).font(.headline).padding(.horizontal, 22).frame(minHeight: 56).background(H2Theme.obsidianElevated, in: .capsule)
                if faith == .islamic {
                    Button { showBookmarks = true } label: {
                        Image(systemName: "bookmark.fill").font(.headline).foregroundStyle(.yellow).frame(width: 56, height: 56).background(H2Theme.obsidianElevated, in: .circle)
                    }
                    .buttonStyle(.h2Press)
                    .accessibilityLabel(store.l("Bookmarks"))
                }
            }
            .padding(.horizontal)
            if faith == .islamic { quran } else { bookList }
        }
        .task(id: version) { await loadBooks() }
        .sheet(item: $reading) { ReaderView(faith: faith, surah: $0.surah, book: $0.book, translation: $0.translation, chapter: $0.chapter).h2Sheet(store) }
        .sheet(isPresented: $isPicking) { VersionPicker(options: Scripture.forFaith(translations, faith), chosen: version) { if faith == .jewish { tanakh = $0 } else { bible = $0 } }.h2Sheet(store) }
        .sheet(isPresented: $showBookmarks) {
            NavigationStack {
                QuranBookmarksSheet { surah, verse in reading = Reading(surah: surah, chapter: verse) }
            }
            .h2Sheet(store)
        }
    }

    @ViewBuilder private var quran: some View {
        let place = quranPlace.split(separator: ":").compactMap { Int($0) }
        let currentSurah = place.count == 2 ? place[0] : 1
        let currentVerse = place.count == 2 ? place[1] : 1
        if search.isEmpty, place.count == 2, let last = QuranSurah.all.first(where: { $0.n == place[0] }) {
            HalalCard {
                Button { reading = Reading(surah: last, chapter: place[1]) } label: {
                    HStack { VStack(alignment: .leading) { Text(store.l("Keep reading")).font(.caption.bold()).foregroundStyle(.secondary); Text("\(last.t) \(last.n):\(place[1])").font(.system(.title2, design: .rounded, weight: .heavy)) }; Spacer(); Image(systemName: "play.circle.fill").font(.largeTitle).foregroundStyle(.green) }.contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        if search.isEmpty {
            QuranKhatmahCard(surahNumber: currentSurah, verseNumber: currentVerse) { surahNum, verseNum in
                if let target = QuranSurah.all.first(where: { $0.n == surahNum }) {
                    reading = Reading(surah: target, chapter: verseNum)
                }
            }
            PillPicker(selection: $revFilter, options: [("all", store.l("All")), ("meccan", store.l("Makki")), ("medinan", store.l("Madani"))]).padding(.horizontal)
        }
        HalalCard {
            LazyVStack(spacing: 16) {
                ForEach(QuranSurah.all.filter {
                    (revFilter == "all" || $0.p == revFilter || !search.isEmpty) &&
                    (search.isEmpty || "\($0.n) \($0.t) \($0.e) \($0.a)".localizedCaseInsensitiveContains(search))
                }) { surah in
                    Button { reading = Reading(surah: surah, chapter: 1) } label: {
                        HStack(spacing: 14) {
                            Text("\(surah.n)").font(.system(.headline, design: .rounded, weight: .heavy)).frame(width: 44, height: 44).background(H2Theme.primaryText.opacity(0.1), in: .circle)
                            VStack(alignment: .leading, spacing: 2) { Text(surah.t).font(.headline); Text("\(surah.e) · \(surah.v.count) · \(store.l(surah.p == "meccan" ? "Makki" : "Madani"))").font(.caption).foregroundStyle(.secondary) }
                            Spacer()
                            Text(surah.a).font(.title3.bold())
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder private var bookList: some View {
        HalalCard {
            Button { isPicking = true } label: {
                HStack { VStack(alignment: .leading) { Text(store.l("Translation")).font(.caption.bold()).foregroundStyle(.secondary); Text(translations.first { $0.id == version }?.name ?? store.l("Choose one")).font(.headline).multilineTextAlignment(.leading) }; Spacer(); Image(systemName: "chevron.up.chevron.down") }.contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        if problem {
            HalalCard { Text(store.l("Connect to the internet to open this the first time. After that it's saved.")).font(.subheadline); Button(store.l("Try again")) { Task { await loadBooks() } }.font(.headline) }
        } else if books.isEmpty { ProgressView().padding(40) }
        ForEach(books.filter { (faith != .jewish || Scripture.tanakhBooks.contains($0.id)) && (search.isEmpty || $0.name.localizedCaseInsensitiveContains(search)) }) { book in
            HalalCard {
                DisclosureGroup {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 52), spacing: 8)], spacing: 8) {
                        ForEach(1...max(1, book.numberOfChapters), id: \.self) { number in
                            Button { reading = Reading(book: book, translation: translations.first { $0.id == version }, chapter: number) } label: { Text("\(number)").font(.system(.headline, design: .rounded, weight: .heavy)).frame(maxWidth: .infinity, minHeight: 48).background(H2Theme.primaryText.opacity(0.1), in: .rect(cornerRadius: 16)) }.buttonStyle(.plain)
                        }
                    }
                    .padding(.top, 10)
                } label: { Text(book.name).font(.system(.title3, design: .rounded, weight: .heavy)) }
                .tint(H2Theme.primaryText)
            }
        }
    }

    private func loadBooks() async {
        guard faith != .islamic else { return }
        problem = false
        do {
            if translations.isEmpty { translations = try await Scripture.translations() }
            if faith == .jewish, tanakh.isEmpty {
                let options = Scripture.forFaith(translations, .jewish)
                tanakh = (options.first { $0.language == "eng" } ?? options.first)?.id ?? ""
                return
            }
            guard !version.isEmpty else { problem = true; return }
            books = try await Scripture.books(version)
        } catch is CancellationError {} catch { problem = books.isEmpty }
    }
}

private struct VersionPicker: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    let options: [BibleTranslation], chosen: String
    let pick: (String) -> Void
    @State private var search = ""

    var body: some View {
        let found = options.filter { search.isEmpty || "\($0.name) \($0.languageEnglishName ?? "") \($0.id)".localizedCaseInsensitiveContains(search) }
        let groups = Dictionary(grouping: found) { $0.languageEnglishName ?? $0.language }
        NavigationStack {
            List {
                ForEach(groups.keys.sorted { ($0 != "English" ? 1 : 0, $0) < ($1 != "English" ? 1 : 0, $1) }, id: \.self) { language in
                    Section(language) {
                        ForEach(groups[language] ?? []) { item in
                            Button { pick(item.id); dismiss() } label: { HStack { Text(item.name); Spacer(); if item.id == chosen { Image(systemName: "checkmark") } }.contentShape(.rect) }.buttonStyle(.plain).listRowBackground(H2Theme.obsidianSurface)
                        }
                    }
                }
            }
            .searchable(text: $search)
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(store.l("Translation"))
            .h2InlineNavigationTitle()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(store.l("Done")) { dismiss() } } }
        }
    }
}

// MARK: - Reading

struct ReaderView: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    let faith: Faith
    let surah: QuranSurah?, book: BibleBook?, translation: BibleTranslation?
    /// For the Quran this is the verse to open at.
    @State var chapter: Int
    @AppStorage("h2_reader_size_v1") private var size = 28.0
    @AppStorage("h2_quran_meaning_v1") private var edition = "en.sahih"
    @AppStorage("h2_quran_reciter_v1") private var reciter = "ar.alafasy"
    @AppStorage("h2_bible_reader_v1") private var bibleReader = ""
    @AppStorage("h2_reader_speed_v1") private var speed = 1.0
    @AppStorage("h2_quran_place_v1") private var quranPlace = ""
    @AppStorage("h2_verse_marks_v1") private var marks = ""
    @State private var verses: [Verse] = []
    @State private var readers: [String: String] = [:]
    @State private var problem = false
    @StateObject private var player = VersePlayer()
    /// Made for the Quran, so every small mark sits where it should.
    static let quranFont = "AmiriQuran-Regular"
    private var isRTL: Bool { surah != nil || translation?.textDirection == "rtl" }
    private var title: String { surah.map { "\($0.n). \($0.t)" } ?? "\(book?.name ?? "") \(chapter)" }

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroll in
                ScrollView {
                    LazyVStack(spacing: 22) {
                        if let surah {
                            Text(surah.a).font(.system(size: 44, weight: .heavy)).padding(.top, 8)
                            // At-Tawbah has none, & in Al-Fatihah it's the first verse.
                            if surah.n != 1, surah.n != 9, let first = QuranSurah.all.first?.v.first { Text(first).font(.custom(Self.quranFont, size: size)) }
                        }
                        if problem { Text(store.l("Connect to the internet to open this the first time. After that it's saved.")).font(.subheadline).foregroundStyle(.secondary) }
                        ForEach(verses) { verse in row(verse).id(verse.number) }
                        if let book, !verses.isEmpty { HStack { turn(-1, chapter > 1); Spacer(); turn(1, chapter < book.numberOfChapters) }.font(.headline).padding(.vertical) }
                        Text(source).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.bottom, 110)
                    }
                    .padding(.horizontal, 22)
                }
                .onChange(of: player.current) { _, verse in
                    guard let verse else { return }
                    if let surah { quranPlace = "\(surah.n):\(verse)" }
                    withAnimation { scroll.scrollTo(verse, anchor: .center) }
                }
                .task(id: "\(chapter)\(edition)") {
                    let start = chapter
                    await load()
                    if surah != nil, start > 1 { scroll.scrollTo(start, anchor: .top) }
                }
            }
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .overlay(alignment: .bottom) { controls }
            .navigationTitle(title)
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(store.l("Done")) { dismiss() } }
                ToolbarItem(placement: .cancellationAction) { options }
            }
        }
        .onDisappear { player.stop() }
        .alert(store.l("That couldn't be played. Check your internet and try again."), isPresented: $player.problem) { Button(store.l("OK")) {} }
    }

    private var source: String {
        surah != nil ? store.l("Arabic text from the King Fahd Complex via QuranEnc. Meanings and recitations from alquran.cloud. A translation gives the meaning, not the Quran itself.") : "\(translation?.name ?? "") · bible.helloao.org"
    }

    private func key(_ verse: Int) -> String { surah.map { "Q\($0.n):\(verse)" } ?? "\(book?.id ?? "")\(chapter):\(verse)" }

    private func row(_ verse: Verse) -> some View {
        let saved = Set(marks.split(separator: ",").map(String.init)), isMarked = saved.contains(key(verse.number)), isPlaying = player.current == verse.number
        return VStack(alignment: isRTL ? .trailing : .leading, spacing: 10) {
            Text(isRTL ? "\(verse.text) \(surah == nil ? "" : "﴿\(verse.number.formatted(.number.locale(Locale(identifier: "ar_SA"))))﴾")" : "\(Text("\(verse.number) ").font(.caption.bold()).foregroundStyle(.secondary))\(verse.text)")
                .font(surah == nil ? .system(size: size * 0.72, design: isRTL ? .default : .serif) : .custom(Self.quranFont, size: size)).lineSpacing(surah == nil ? 7 : 16)
                .multilineTextAlignment(isRTL ? .trailing : .leading).frame(maxWidth: .infinity, alignment: isRTL ? .trailing : .leading)
            if let meaning = verse.meaning { Text("\(verse.number). \(meaning)").font(.system(size: max(15, size * 0.58))).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading) }
        }
        .environment(\.layoutDirection, .leftToRight)
        .padding(16)
        .background(isPlaying ? store.activeAccent.primary.opacity(0.2) : isMarked ? Color.yellow.opacity(0.14) : .clear, in: .rect(cornerRadius: 24))
        .contentShape(.rect)
        .contextMenu {
            Button { play(from: verse.number) } label: { Label(store.l("Play from here"), systemImage: "play.fill") }
            Button { marks = (isMarked ? saved.subtracting([key(verse.number)]) : saved.union([key(verse.number)])).sorted().joined(separator: ","); H2Haptic.success() } label: { Label(store.l(isMarked ? "Remove bookmark" : "Bookmark"), systemImage: "bookmark") }
            ShareLink(item: "\(verse.text)\n\(verse.meaning ?? "")\n\(title.replacingOccurrences(of: ". ", with: " ")):\(verse.number)") { Label(store.l("Share"), systemImage: "square.and.arrow.up") }
        }
    }

    private func turn(_ by: Int, _ isOn: Bool) -> some View {
        Button { player.stop(); verses = []; chapter += by } label: { Label(store.l(by < 0 ? "Previous" : "Next"), systemImage: by < 0 ? "chevron.backward" : "chevron.forward") }.disabled(!isOn).opacity(isOn ? 1 : 0.3)
    }

    private var controls: some View {
        HStack(spacing: 14) {
            Button { player.current == nil ? play(from: verses.first?.number ?? 1) : player.pauseOrResume() } label: { Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").font(.title2).foregroundStyle(.black).frame(width: 60, height: 60).background(store.activeAccent.primary, in: .circle) }
                .accessibilityLabel(store.l(player.isPlaying ? "Pause" : "Play"))
            VStack(alignment: .leading, spacing: 2) {
                Text(readerName).font(.headline).lineLimit(1)
                let verseInfo = player.current.map { "\(store.l("Verse")) \($0)" } ?? store.l("Tap to listen")
                if let surah {
                    let activeVerse = player.current ?? chapter
                    let juz = FaithProMath.juzNumber(surah: surah.n, verse: activeVerse)
                    Text("\(verseInfo) · \(store.l("Juz")) \(juz)").font(.caption).foregroundStyle(.secondary)
                } else {
                    Text(verseInfo).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if player.current != nil {
                RecitationWaveformView(isPlaying: player.isPlaying, tint: store.activeAccent.primary)
                Button { player.stop() } label: { Image(systemName: "stop.fill").frame(width: 48, height: 48).background(H2Theme.primaryText.opacity(0.1), in: .circle) }.accessibilityLabel(store.l("Stop"))
            }
        }
        .buttonStyle(.plain)
        .padding(10).background(H2Theme.obsidianElevated, in: .capsule).shadow(color: .black.opacity(0.35), radius: 18, y: 8).padding(.horizontal, 18).padding(.bottom, 8)
        .disabled(verses.isEmpty)
    }

    private var readerName: String {
        if surah != nil { return Scripture.reciters.first { $0.id == reciter }?.name ?? "" }
        return readers.isEmpty ? store.l("Read aloud") : (readers[bibleReader] == nil ? readers.keys.sorted().first ?? "" : bibleReader).capitalized
    }

    private var options: some View {
        Menu {
            if surah != nil {
                Picker(store.l("Reader"), selection: $reciter) { ForEach(Scripture.reciters, id: \.id) { Text($0.name).tag($0.id) } }.pickerStyle(.menu)
                Picker(store.l("Meaning"), selection: $edition) { ForEach(Scripture.meanings, id: \.id) { Text($0.id.isEmpty ? store.l($0.name) : $0.name).tag($0.id) } }.pickerStyle(.menu)
            } else if !readers.isEmpty {
                Picker(store.l("Reader"), selection: $bibleReader) { ForEach(readers.keys.sorted(), id: \.self) { Text($0.capitalized).tag($0) } }.pickerStyle(.menu)
            }
            Picker(store.l("Speed"), selection: $speed) { ForEach([0.75, 1, 1.25, 1.5], id: \.self) { Text("\($0.formatted())×").tag($0) } }.pickerStyle(.menu)
            Toggle(store.l("Repeat this verse"), isOn: $player.repeats)
            Button { size = min(46, size + 3) } label: { Label(store.l("Bigger text"), systemImage: "textformat.size.larger") }
            Button { size = max(19, size - 3) } label: { Label(store.l("Smaller text"), systemImage: "textformat.size.smaller") }
        } label: { Image(systemName: "textformat.size") }
        .accessibilityLabel(store.l("Reading options"))
        .onChange(of: reciter) { player.stop() }
        .onChange(of: bibleReader) { player.stop() }
        .onChange(of: speed) { player.stop() }
    }

    private func play(from verse: Int) {
        if let surah {
            player.play(verses.map { ($0.number, Scripture.recitation(surah: surah.n, verse: $0.number, reciter: reciter), $0.text) }, from: verse, rate: speed)
        } else if let link = readers[bibleReader] ?? readers.sorted(by: { $0.key < $1.key }).first?.value, let url = URL(string: link) {
            // These recordings are one file for the whole chapter.
            player.play([(verses.first?.number ?? 1, url, "")], from: verses.first?.number ?? 1, rate: speed)
        } else {
            let codes = ["eng": "en-US", "heb": "he-IL", "hbo": "he-IL", "fra": "fr-FR", "spa": "es-ES", "arb": "ar-SA", "por": "pt-BR", "deu": "de-DE", "ita": "it-IT", "rus": "ru-RU", "cmn": "zh-CN", "hin": "hi-IN", "kor": "ko-KR", "jpn": "ja-JP"]
            player.play(verses.map { ($0.number, nil, $0.text) }, from: verse, language: codes[translation?.language ?? "eng"] ?? "en-US", rate: speed)
        }
    }

    private func load() async {
        problem = false
        if let surah {
            verses = surah.v.enumerated().map { Verse(number: $0.offset + 1, text: $0.element) }
            guard !edition.isEmpty else { return }
            do {
                let meanings = try await Scripture.meaning(surah: surah.n, edition: edition)
                guard !Task.isCancelled, meanings.count == verses.count else { return }
                for index in verses.indices { verses[index].meaning = meanings[index] }
            } catch { problem = !Task.isCancelled }
        } else if let book, let translation {
            do {
                let found = try await Scripture.chapter(translation.id, book.id, chapter)
                (verses, readers) = (found.verses, found.readers)
            } catch { problem = !Task.isCancelled }
        } else { problem = true }
    }
}
