package ca.sheridancollege.budget.core

import kotlin.math.abs

/** One purchase read from a phone notification. `last4` picks the card when the notification has it. */
data class Alert(val store: String, val amount: Long, val last4: String?, val at: Long, val app: String = "", val wallet: Boolean = false)

private val MONEY = Regex("""(?:CA|US)?\$\s?([0-9][0-9,]*(?:\.[0-9]{2})?)""")
private val SKIP = listOf("declined", "refund", "verification", "passcode", "one-time", "security code", "payment received", "payment of", "is due", "balance for", "statement", "was added", "deposited", "sent you", "failed", "couldn't")
private val AFTER = Regex("""(?:spent|purchase of|purchase for|transaction of|charged|charge of|used for|authorized for)\s+(?:CA|US)?\$\s?[0-9][0-9,.]*[0-9][^$]*?\s(?:at|from|to)\s+(.+?)(?=\.\s|\.?$|\s+on\s|\s+was\s|\s+using\s|\s+with your\s|,\s)""", RegexOption.IGNORE_CASE)
private val BEFORE = Regex("""(?:used|purchase|charge)\s+at\s+(.+?)\s+for\s+(?:CA|US)?\$""", RegexOption.IGNORE_CASE)
private val LAST4 = Regex("""(?:•+|\*+|x{2,}|ending in|ending with)\s?(\d{4})""", RegexOption.IGNORE_CASE)

/** Google Wallet puts the store in the title & "$12.34 with Visa ••1234" in the text. */
fun walletAlert(title: String, text: String, at: Long, app: String = "wallet"): Alert? {
    val words = "$title $text".lowercase()
    if (title.isBlank() || MONEY.containsMatchIn(title) || SKIP.any { it in words }) return null
    if (LAST4.find(text) == null && " with " !in text.lowercase()) return null
    val amount = MONEY.find(text)?.groupValues?.get(1)?.let { parseMoney(it, 2) }?.takeIf { it > 0 } ?: return null
    return Alert(tidyStore(title), amount, LAST4.find(text)?.groupValues?.get(1), at, app, true)
}

fun bankAlert(title: String, text: String, at: Long, app: String = "bank"): Alert? {
    val all = "$title. $text".replace('\u00A0', ' ').replace('’', '\'').replace('\n', ' ')
    if (SKIP.any { it in all.lowercase() }) return null
    val store = (AFTER.find(all) ?: BEFORE.find(all))?.groupValues?.get(1) ?: return null
    val amount = MONEY.find(all)?.groupValues?.get(1)?.let { parseMoney(it, 2) }?.takeIf { it > 0 } ?: return null
    return Alert(tidyStore(store), amount, LAST4.find(all)?.groupValues?.get(1), at, app)
}

/** "PIZZA PLACE #0042" reads better as "Pizza Place". */
fun tidyStore(name: String): String {
    val text = name.replace(Regex("""\s*#?\d{3,}.*$"""), "").trim(' ', '.', '*', '-').ifEmpty { return "Purchase" }
    return (if (text == text.uppercase()) text.lowercase().split(' ').joinToString(" ") { it.replaceFirstChar(Char::uppercase) } else text).take(120)
}

/** The bank & Google Wallet both report one tap. The same app twice is two purchases. */
fun isSamePurchase(a: Alert, b: Alert) = a.amount == b.amount && a.wallet != b.wallet && abs(a.at - b.at) < 15 * 60_000

/** Apps whose purchase alerts are read. Everything else on the phone is ignored. */
private val BANKS = listOf("koho", "scotia", "rbc", "royalbank", "td.", ".td", "bmo", "cibc", "simplii", "tangerine", "nbc", "bnc", "desjardins", "eqbank", "wealthsimple", "neofinancial", "triangle", "americanexpress", "amex", "capitalone", "revolut")
fun alertFrom(app: String, title: String, text: String, at: Long): Alert? = when {
    app == "com.google.android.apps.walletnfcrel" || app == "com.google.android.gms" -> walletAlert(title, text, at, app)
    BANKS.any { it in app.lowercase() } -> bankAlert(title, text, at, app)
    else -> null
}
