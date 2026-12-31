import SwiftUI

/// Short answers to "how do I…?". Settings lists them & Buddy H² uses them to answer.
struct HowTo: Identifiable {
    let icon: String
    let title: String
    let steps: [String]
    let words: [String]
    var tool: PowerTool?
    var id: String { title }

    static let all = [
        HowTo(icon: "plus.circle.fill", title: "Log what I spend", steps: ["Tap Log Entry on Home, or the + on other tabs.", "Type it the way you'd say it, like \"Lunch 12.50\", or fill in the boxes.", "Tap Save."], words: ["log", "add", "expense", "spend", "purchase", "transaction"]),
        HowTo(icon: "sparkles", title: "Let Buddy do it for me", steps: ["Open Buddy H² from Home.", "Say everything at once: \"Gas 40, lunch 12, got paid 500\". You can use the microphone on the keyboard.", "Check the list and tap to add it all."], words: ["buddy", "ai", "voice", "several", "many", "everything", "lazy", "tired", "help me"], tool: .coach),
        HowTo(icon: "applelogo", title: "Log Apple Pay by itself", steps: ["Open Plan, then Apple Pay Setup.", "In the Shortcuts app, make a Transaction automation.", "Add the Log Apple Pay Purchase action from BUDget and choose Run Immediately."], words: ["apple pay", "automatic", "automatically", "shortcut", "shortcuts", "tap"]),
        HowTo(icon: "bell.badge.fill", title: "Log my bank card by itself", steps: ["In your bank's app, turn on a notification for every card purchase.", "In the Shortcuts app, make a Notification automation, pick your bank's app and choose Run Immediately.", "Add the Log Bank Alert action from BUDget, put the notification's text in Alert, and type the card's name."], words: ["bank", "scotiabank", "koho", "physical card", "debit", "automatic", "automatically", "shortcut"]),
        HowTo(icon: "hands.sparkles.fill", title: "Read, pray & count", steps: ["Turn on your faith in Settings, then open Faith in Tools.", "Open the holy book, duas and prayers, beads, qibla or reminders.", "For alarms and your mosque's times, open Prayer & Qibla."], words: ["quran", "bible", "torah", "tanakh", "dua", "tasbih", "beads", "adhkar", "alarm", "fajr"], tool: .faith),
        HowTo(icon: "checklist", title: "Keep my lists & marks", steps: ["Open School & Lists in Tools.", "Add to-dos, tests with their weight, a shopping list or things that expire.", "In Shopping, type it like \"2 milk 4.50\". When you're done, log the total in one tap."], words: ["school", "todo", "to-do", "list", "shopping", "assignment", "test", "mark", "grade", "expiry", "expire"], tool: .lists),
        HowTo(icon: "envelope.fill", title: "Log an e-Transfer", steps: ["Open Friends & Going Out.", "Paste the message from your bank.", "BUDget reads the name and amount, and settles what your friend owed."], words: ["etransfer", "e-transfer", "transfer", "interac"], tool: .friends),
        HowTo(icon: "calendar.badge.checkmark", title: "Make a budget", steps: ["Open Plan and add your monthly income.", "Add your regular bills.", "Set a limit for each category, or ask Buddy to build a 50/30/20 budget."], words: ["budget", "plan", "limit", "category", "categories", "income", "bill", "bills"]),
        HowTo(icon: "doc.text.image.fill", title: "Keep a receipt", steps: ["Open Receipts in Tools and tap Add.", "Take a photo.", "Turn on a return date, a warranty or For taxes. BUDget reminds you in time."], words: ["receipt", "receipts", "warranty", "return", "photo"], tool: .receipts),
        HowTo(icon: "briefcase.fill", title: "Track my pay & taxes", steps: ["Open Work & Taxes and add your jobs.", "Log shifts, paycheques and delivery trips under Pay.", "Log gas, repairs, medicine and more under Receipts. The Taxes tab adds it up."], words: ["tax", "taxes", "job", "work", "shift", "paycheck", "paycheque", "doordash", "uber", "mileage", "km", "gas log"], tool: .work),
        HowTo(icon: "car.fill", title: "Track gas & car services", steps: ["Open My Car in Tools.", "Tap Add next to Gas each time you fill up. Enter the price, litres and km.", "Add an oil change or tires, and BUDget reminds you by date or km."], words: ["gas", "car", "fuel", "oil", "oil change", "tires", "maintenance", "mileage", "odometer", "km"], tool: .car),
        HowTo(icon: "heart.fill", title: "Track my health", steps: ["Open Health in Tools and pick what you want: food, gym, sleep, medicine or your cycle.", "Add a meal by typing it or with a photo. Change the calories to match your plate.", "It opens with Face ID, stays on this device and is never synced or backed up."], words: ["health", "food", "calories", "gym", "workout", "sleep", "steps", "medicine", "pills", "medication", "period", "cycle", "meal"], tool: .health),
        HowTo(icon: "map.fill", title: "Find a place or go back to one", steps: ["Open Places in Tools.", "Choose Go Back to see where you've been, or pick gas, food, groceries or fun.", "Tap a place for directions."], words: ["place", "places", "restaurant", "directions", "map", "maps", "gas station", "groceries", "fun", "nearby"], tool: .places),
        HowTo(icon: "lock.fill", title: "Lock BUDget with a PIN or Face ID", steps: ["Open Settings from the logo on Home.", "Tap App Lock.", "Choose Face ID or a 6-digit PIN."], words: ["pin", "lock", "face id", "touch id", "security"]),
        HowTo(icon: "key.fill", title: "Change or reset my password", steps: ["To change it, open Settings, then Change Password.", "If you forgot it, tap Forgot Password when you sign in.", "Use Face ID, a recovery code or your authenticator app."], words: ["password", "forgot", "reset", "recovery", "2fa"]),
        HowTo(icon: "link", title: "Switch between accounts", steps: ["Open Settings, then Connected Accounts.", "Connect your other account with its password, once.", "Switch from the menu beside the BUDget name on Home."], words: ["account", "accounts", "switch", "family", "business", "connect"]),
        HowTo(icon: "square.grid.2x2.fill", title: "Add a widget", steps: ["Hold an empty spot on your Home Screen, then tap Edit and Add Widget.", "Search for BUDget and choose a size.", "For the Lock Screen, hold it and tap Customize."], words: ["widget", "widgets", "home screen", "lock screen"]),
        HowTo(icon: "bell.fill", title: "Choose my reminders", steps: ["Open Settings and find Alerts.", "Turn on check-ins and choose how many a day.", "Calendar and the optional Faith sections are there too."], words: ["reminder", "reminders", "notification", "notifications", "check-in", "checkup", "calendar", "prayer", "qibla", "shabbat", "church", "faith"]),
        HowTo(icon: "calendar.badge.plus", title: "Plan a hangout", steps: ["Open Friends & Going Out and tap Plan a Hangout.", "Pick a time, a place and your budget. The weather shows up nine days before.", "Tap Send to invite your friends. Your budget is never in the message."], words: ["hangout", "plan", "weather", "friends", "invite"], tool: .friends),
        HowTo(icon: "person.2.wave.2.fill", title: "Split a bill", steps: ["Open Friends & Going Out.", "Choose who was there and add the bill.", "Send each person what they owe."], words: ["split", "friend", "friends", "owe"], tool: .friends),
        HowTo(icon: "square.and.arrow.up.fill", title: "Back up or start over", steps: ["Open Settings, then Advanced Tools.", "Make a backup file and keep it somewhere safe.", "Erase Everything, Keep Account clears it for a fresh start."], words: ["backup", "back up", "export", "erase", "delete", "start over", "fresh"])
    ]

    static let tips = [
        ("hand.tap.fill", "Hold the BUDget icon for shortcuts to add an expense or ask Buddy."),
        ("eye.slash.fill", "Tap the eye on Home to hide amounts when someone's beside you."),
        ("mic.fill", "Use the microphone on the keyboard to tell Buddy what you bought."),
        ("calendar", "On payday, open Payday Mode before you spend. Bills first, then savings."),
        ("bell.badge.fill", "Add free trials the day you start them, so you're never charged by surprise."),
        ("car.fill", "Driving for work? Take an odometer photo on January 1.")
    ]

    /// The best match for a "how do I…" question, or `nil` when it isn't one.
    static func answer(to text: String) -> HowTo? {
        let lower = " " + text.lowercased().replacingOccurrences(of: "?", with: " ") + " "
        guard ["how do i", "how to", "how can i", "where is", "where do i", "where can i", "show me how", "help me with", "كيف"].contains(where: lower.contains) else { return nil }
        let scored = all.map { guide in (guide, guide.words.filter { lower.contains(" \($0) ") }.reduce(0) { $0 + $1.count }) }
        return scored.max { $0.1 < $1.1 }.flatMap { $0.1 > 0 ? $0.0 : nil }
    }
}

struct HowToView: View {
    @EnvironmentObject private var store: AppDataStore
    @State private var search = ""
    @State private var open: String?
    @State private var tool: PowerTool?

    private var shown: [HowTo] {
        let text = search.trimmingCharacters(in: .whitespaces).lowercased()
        guard !text.isEmpty else { return HowTo.all }
        return HowTo.all.filter { guide in store.l(guide.title).lowercased().contains(text) || guide.words.contains { $0.contains(text) } }
    }

    var body: some View {
        ToolPage(title: "Tips & How-To") {
            TextField(store.l("What do you want to do?"), text: $search)
                .textFieldStyle(.roundedBorder)
                .padding(.horizontal)
            HalalCard {
                Label(store.l("How to"), systemImage: "book.fill").font(.system(.title3, design: .rounded, weight: .heavy))
                if shown.isEmpty { Text(store.l("Nothing found. Try asking Buddy H².")).font(.subheadline).foregroundStyle(.secondary) }
                ForEach(shown) { guide in
                    DisclosureGroup(isExpanded: Binding(get: { open == guide.id }, set: { open = $0 ? guide.id : nil })) {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(Array(guide.steps.enumerated()), id: \.offset) { index, step in
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text("\(index + 1).").bold().foregroundStyle(store.activeAccent.inkHighlight)
                                    Text(store.l(step))
                                }
                            }
                            if let opens = guide.tool { Button(store.l("Open it")) { tool = opens }.buttonStyle(.bordered) }
                        }
                        .font(.subheadline)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 6)
                    } label: {
                        Label(store.l(guide.title), systemImage: guide.icon).font(.subheadline.bold()).foregroundStyle(H2Theme.primaryText)
                    }
                }
            }
            if search.isEmpty {
                HalalCard {
                    Label(store.l("Tips"), systemImage: "lightbulb.max.fill").font(.system(.title3, design: .rounded, weight: .heavy))
                    ForEach(HowTo.tips, id: \.1) { icon, text in Label(store.l(text), systemImage: icon).font(.subheadline) }
                }
            }
        }
        .sheet(item: $tool) { PowerToolDestination(tool: $0).h2Sheet(store) }
    }
}
