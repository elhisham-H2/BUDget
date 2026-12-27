package ca.sheridancollege.budget.core

/** Types and form fields for shared/SPEC.md section 4. Keep them the same as web/src/model.ts. */
typealias Values = Map<String, Any?>

/** One stored record. Timestamps are ISO text, and whole numbers are always Long. */
data class Rec(val v: Values) {
    val id: String get() = v["id"] as String
    val live: Boolean get() = v["deletedAt"] == null
    fun s(key: String): String? = v[key] as? String
    fun n(key: String): Long = (v[key] as? Number)?.toLong() ?: 0L
    fun b(key: String): Boolean = v[key] == true
}

enum class Kind(val key: String) {
    CATEGORIES("categories"), TRANSACTIONS("transactions"), BILLS("bills"), INCOME("incomeSources"),
    DEBTS("debts"), GOALS("savingsGoals"), CARDS("cards"),
    JOBS("jobs"), PAY("payEntries"), TAX("taxCosts"), TRIALS("freeTrials"), RECEIPTS("receipts"), FILLS("fillUps"), SERVICES("carServices"), HANGOUTS("hangouts"),
}

data class Data(val lists: Map<Kind, List<Rec>> = emptyMap()) {
    operator fun get(kind: Kind): List<Rec> = lists[kind] ?: emptyList()
    fun live(kind: Kind): List<Rec> = get(kind).filter { it.live }
    fun with(kind: Kind, list: List<Rec>) = Data(lists + (kind to list))
}

val TIMESTAMPS = setOf("createdAt", "updatedAt", "deletedAt", "occurredAt", "anchorAt")
val CURRENCIES = linkedMapOf("CAD" to 2, "USD" to 2, "OMR" to 3, "EUR" to 2, "GBP" to 2, "AED" to 2, "SAR" to 2, "KWD" to 3, "BHD" to 3, "JPY" to 0)
val COLORS = listOf("7C3AED", "DB2777", "DC2626", "EA580C", "CA8A04", "16A34A", "0D9488", "2563EB", "64748B")

enum class FieldKind { TEXT, LONG, MONEY, PERCENT, DAY, DATE, SELECT, BOOL, CATEGORY, CARD, COLOR, LAST4, HOURS, KM, LITRES, JOB, TIME, EMOJI, PLACE, SPOT }

class Field(
    val key: String, val kind: FieldKind, val label: String, val initial: Any?, val required: Boolean = false,
    val min: Long = 0, val max: Long = MAX_MINOR, val options: List<String> = emptyList(), val hint: String? = null,
    val show: (Map<String, String>) -> Boolean = { true },
)

private fun name() = Field("name", FieldKind.TEXT, "name", "", required = true, max = 80)
private fun color() = Field("color", FieldKind.COLOR, "color", "7C3AED")
private fun notes() = Field("notes", FieldKind.LONG, "notes", null, max = 1000)
private fun money(key: String, label: String, initial: Long?, min: Long = 0, hint: String? = null, show: (Map<String, String>) -> Boolean = { true }) =
    Field(key, FieldKind.MONEY, label, initial, required = true, min = min, hint = hint, show = show)
private fun date(key: String = "localDate", label: String = "date") = Field(key, FieldKind.DATE, label, "", required = true)
private val notTransfer = { d: Map<String, String> -> d["type"] != "transfer" }
private val credit = { d: Map<String, String> -> d["isCredit"] == "true" }

val FIELDS: Map<Kind, List<Field>> = mapOf(
    Kind.TRANSACTIONS to listOf(
        Field("type", FieldKind.SELECT, "type", "expense", options = listOf("expense", "income", "transfer")),
        money("amountMinor", "amount", null, min = 1),
        Field("title", FieldKind.TEXT, "title", "", required = true, max = 120),
        Field("localDate", FieldKind.DATE, "date", "", required = true),
        Field("categoryId", FieldKind.CATEGORY, "category", null, show = notTransfer),
        Field("cardId", FieldKind.CARD, "card", null),
        Field("toCardId", FieldKind.CARD, "toCard", null, show = { it["type"] == "transfer" }),
        Field("paymentMethod", FieldKind.SELECT, "paymentMethod", "card", show = notTransfer, options = listOf("card", "debit", "cash", "eTransfer", "applePay", "googlePay")),
        notes(),
    ),
    Kind.CATEGORIES to listOf(name(), money("limitMinor", "limit", 0), color(), Field("isEssential", FieldKind.BOOL, "essential", false)),
    Kind.BILLS to listOf(
        name(), money("amountMinor", "amount", null), money("reimbursementMinor", "reimbursement", 0),
        Field("dueDay", FieldKind.DAY, "dueDay", 1L, required = true, min = 1, max = 31),
        Field("group", FieldKind.SELECT, "group", "other", options = listOf("shelter", "utility", "subscription", "other")),
    ),
    Kind.INCOME to listOf(name(), money("amountMinor", "amount", null), notes()),
    Kind.DEBTS to listOf(
        name(), money("balanceMinor", "balanceOwed", null), money("paymentMinor", "payment", 0),
        Field("aprBps", FieldKind.PERCENT, "apr", 0L, required = true, max = 100_000),
    ),
    Kind.GOALS to listOf(
        name(), money("targetMinor", "target", null), money("currentMinor", "saved", 0),
        Field("deadline", FieldKind.DATE, "deadline", null), color(), notes(),
    ),
    Kind.CARDS to listOf(
        Field("nickname", FieldKind.TEXT, "nickname", "", required = true, max = 80),
        Field("issuer", FieldKind.TEXT, "issuer", "", required = true, max = 80),
        Field("isCredit", FieldKind.BOOL, "isCredit", false),
        Field("network", FieldKind.SELECT, "network", "visa", options = listOf("visa", "mastercard", "amex", "interac", "cash", "other")),
        Field("last4", FieldKind.LAST4, "last4", null, hint = "last4Hint"),
        money("anchorBalanceMinor", "balanceNow", 0, min = -MAX_MINOR, hint = "balanceHint"),
        money("limitMinor", "creditLimit", 0, show = credit),
        Field("aprBps", FieldKind.PERCENT, "apr", 0L, required = true, max = 100_000, show = credit),
        Field("dueDay", FieldKind.DAY, "dueDay", null, min = 1, max = 31, show = credit),
        Field("cashbackBps", FieldKind.PERCENT, "cashback", 0L, required = true, max = 10_000),
    ),
    Kind.JOBS to listOf(name(), Field("isSelfEmployed", FieldKind.BOOL, "isSelfEmployed", false), money("hourlyRateMinor", "hourlyRate", 0)),
    Kind.PAY to listOf(
        Field("jobId", FieldKind.JOB, "job", "", required = true), date(), money("earnedMinor", "earned", null, hint = "earnedHint"), money("takenOffMinor", "takenOff", 0),
        Field("minutes", FieldKind.HOURS, "hours", 0L, required = true, max = 60_000), Field("metres", FieldKind.KM, "workKm", 0L, required = true, max = 100_000_000), notes(),
    ),
    Kind.TAX to listOf(
        Field("kind", FieldKind.SELECT, "type", "gas", options = TAX_KINDS), money("amountMinor", "amount", null), date(),
        Field("workBps", FieldKind.PERCENT, "workShare", 10_000L, required = true, max = 10_000, show = { taxGroup(it["kind"]) == "work" }),
        money("paidBackMinor", "paidBack", 0) { taxGroup(it["kind"]) == "health" },
        Field("isOfficial", FieldKind.BOOL, "isOfficial", false, show = { it["kind"] == "donation" }), notes(),
    ),
    Kind.TRIALS to listOf(name(), date("endsOn", "endsOn"), money("priceMinor", "priceAfter", 0)),
    Kind.RECEIPTS to listOf(
        Field("store", FieldKind.TEXT, "store", "", required = true, max = 80), Field("item", FieldKind.TEXT, "item", null, max = 200), money("amountMinor", "amount", null), date(),
        Field("returnBy", FieldKind.DATE, "returnBy", null), Field("warrantyUntil", FieldKind.DATE, "warrantyUntil", null),
        Field("taxKind", FieldKind.SELECT, "countForTaxes", null, options = listOf("") + TAX_KINDS),
    ),
    Kind.FILLS to listOf(
        money("totalMinor", "totalPaid", null, min = 1), Field("millilitres", FieldKind.LITRES, "litres", null, required = true, min = 1, max = 1_000_000),
        Field("odometerMetres", FieldKind.KM, "dashboardKm", null, required = true, min = 1, max = 5_000_000_000), date(),
        Field("isFull", FieldKind.BOOL, "isFull", true), Field("missedOne", FieldKind.BOOL, "missedOne", false),
    ),
    Kind.SERVICES to listOf(
        name(), Field("everyMonths", FieldKind.DAY, "everyMonths", null, min = 1, max = 120), Field("everyMetres", FieldKind.KM, "everyKm", null, min = 1, max = 1_000_000_000),
        money("costMinor", "aboutCost", 0), date("lastDate", "lastDone"), Field("lastOdometerMetres", FieldKind.KM, "kmThen", null, min = 1, max = 5_000_000_000, hint = "kmThenHint"),
    ),
    Kind.HANGOUTS to listOf(
        Field("title", FieldKind.TEXT, "whatsThePlan", "", required = true, max = 120), Field("emoji", FieldKind.EMOJI, "pictureLabel", "🎉", required = true), date(),
        Field("localTime", FieldKind.TIME, "time", "19:00", required = true), Field("place", FieldKind.PLACE, "where", null, max = 120),
        Field("latE2", FieldKind.SPOT, "where", null, min = -9_000, max = 9_000), Field("lonE2", FieldKind.SPOT, "where", null, min = -18_000, max = 18_000),
        money("budgetMinor", "yourBudget", 0, hint = "budgetPrivate"), notes(),
    ),
)

/** Fields the form doesn't show but the spec requires. */
val HIDDEN: Map<Kind, Values> = mapOf(
    Kind.TRANSACTIONS to mapOf("source" to "manual", "importRef" to null), Kind.CATEGORIES to mapOf("icon" to "tag"),
    Kind.GOALS to mapOf("icon" to "star"), Kind.BILLS to mapOf("lastPaidCycle" to null), Kind.DEBTS to mapOf("lastPaidCycle" to null),
)
