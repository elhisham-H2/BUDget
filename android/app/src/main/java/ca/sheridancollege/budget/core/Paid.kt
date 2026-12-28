package ca.sheridancollege.budget.core

/** One ID for a bill or debt in a cycle, the same in every version of the app, so two devices can't add its purchase twice. */
fun paidId(id: String, cycleStart: String): String = importId("paid", "$id:$cycleStart")

private val GROUP_WORDS = mapOf(
    "shelter" to listOf("shelter", "housing", "السكن"), "utility" to listOf("utilit", "bills", "housing", "الفواتير"),
    "subscription" to listOf("subscription", "bills", "الفواتير"), "debt" to listOf("debt", "الديون"), "other" to listOf("bills", "الفواتير"),
)
fun paidCategory(group: String, categories: List<Rec>): String? =
    (GROUP_WORDS[group] ?: GROUP_WORDS.getValue("other")).firstNotNullOfOrNull { word -> categories.firstOrNull { it.live && it.s("name")!!.contains(word, ignoreCase = true) }?.id }

/** What changes when a bill or debt is marked paid or unpaid. `purchase` is only set when one has to be written. */
class PaidChange(val record: Values, val purchaseId: String, val purchase: Values?, val exists: Boolean, val removes: Boolean)

/** Paying adds a purchase & lowers a debt. Undoing it takes the purchase away & puts the debt back. */
fun paidChange(kind: Kind, r: Rec, data: Data, cycleStart: String, localDate: String, occurredAt: String): PaidChange {
    val isDebt = kind == Kind.DEBTS
    val id = paidId(r.id, cycleStart)
    val old = data[Kind.TRANSACTIONS].firstOrNull { it.id == id }
    val logged = old?.takeIf { it.live }
    fun mark(paid: Boolean, balance: Long? = null): Values = mapOf("lastPaidCycle" to if (paid) cycleStart else null) + if (balance != null) mapOf("balanceMinor" to balance) else emptyMap()
    if (r.s("lastPaidCycle") == cycleStart) {
        return PaidChange(mark(false, if (isDebt && logged != null) r.n("balanceMinor") + logged.n("amountMinor") else null), id, null, old != null, logged != null)
    }
    val amount = if (isDebt) minOf(r.n("paymentMinor"), r.n("balanceMinor")) else r.n("amountMinor")
    if (logged != null || amount <= 0) return PaidChange(mark(true), id, null, old != null, false)
    return PaidChange(mark(true, if (isDebt) r.n("balanceMinor") - amount else null), id, mapOf(
        "title" to r.s("name"), "amountMinor" to amount, "type" to "expense", "localDate" to localDate, "occurredAt" to occurredAt,
        "categoryId" to paidCategory(if (isDebt) "debt" else r.s("group") ?: "other", data[Kind.CATEGORIES]), "cardId" to null, "toCardId" to null,
        "paymentMethod" to if (isDebt) "eTransfer" else "card", "notes" to null,
    ), old != null, false)
}
