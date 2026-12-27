package ca.sheridancollege.budget.core

import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.temporal.ChronoUnit

fun nowIso(): String = Instant.now().truncatedTo(ChronoUnit.MILLIS).toString()

/** When a transaction happened: now for today, otherwise noon that day. */
fun occurredAt(date: String, today: String, zone: ZoneId = ZoneId.systemDefault()): String =
    if (date == today) nowIso() else LocalDate.parse(date).atTime(12, 0).atZone(zone).toInstant().toString()

/** Text for each box in the form. `balance` is a card's current balance. */
fun draftFor(kind: Kind, old: Rec?, exponent: Int, today: String, balance: Long?): Map<String, String> = FIELDS.getValue(kind).associate { f ->
    val value: Any? = when {
        f.key == "anchorBalanceMinor" && balance != null -> balance
        f.key == "localDate" && old == null -> today
        old != null -> old.v[f.key]
        else -> f.initial
    }
    f.key to when {
        value == null -> ""
        f.kind == FieldKind.MONEY -> if (old == null && value == 0L) "" else moneyInput((value as Number).toLong(), exponent)
        f.kind == FieldKind.PERCENT -> (value as Number).toLong().let { if (it == 0L) "" else percentText(it) }
        else -> value.toString()
    }
}

/** Either `errors` (field to message key) or the `values` to save. For an edit, `values` holds only what changed. */
class FormResult(val values: Values, val errors: Map<String, String>)

fun readForm(kind: Kind, draft: Map<String, String>, old: Rec?, exponent: Int, today: String, balance: Long?): FormResult {
    val values = mutableMapOf<String, Any?>()
    val errors = mutableMapOf<String, String>()
    for (f in FIELDS.getValue(kind)) {
        if (!f.show(draft)) { values[f.key] = f.initial; continue }
        val s = draft[f.key].orEmpty().trim()
        when {
            f.kind == FieldKind.BOOL -> values[f.key] = s == "true"
            f.kind == FieldKind.MONEY || f.kind == FieldKind.PERCENT -> {
                val n = if (s.isEmpty() && f.initial == 0L) 0L else parseMoney(s, if (f.kind == FieldKind.MONEY) exponent else 2)
                if (n == null) errors[f.key] = "badMoney" else if (n < f.min || n > f.max) errors[f.key] = "badRange" else values[f.key] = n
            }
            s.isEmpty() -> if (f.required) errors[f.key] = "needText" else values[f.key] = null
            f.kind == FieldKind.DAY -> s.toLongOrNull().let { if (it == null || it < f.min || it > f.max) errors[f.key] = "badRange" else values[f.key] = it }
            f.kind == FieldKind.LAST4 -> if (s.length == 4 && s.all { it in '0'..'9' }) values[f.key] = s else errors[f.key] = "badDigits"
            else -> values[f.key] = s
        }
    }
    if (kind == Kind.BILLS && errors.isEmpty() && (values["reimbursementMinor"] as Long) > (values["amountMinor"] as Long)) errors["reimbursementMinor"] = "badReimburse"
    if (values["type"] == "transfer" && values["cardId"] == values["toCardId"]) errors["toCardId"] = "badTransfer"
    if (errors.isNotEmpty()) return FormResult(emptyMap(), errors)

    if (kind == Kind.TRANSACTIONS && values["localDate"] != old?.s("localDate")) values["occurredAt"] = occurredAt(values["localDate"] as String, today)
    if (kind == Kind.CARDS) {
        // A corrected balance and its time are always saved together.
        if (balance != null && values["anchorBalanceMinor"] == balance) values.remove("anchorBalanceMinor") else values["anchorAt"] = nowIso()
    }
    if (old == null) return FormResult(HIDDEN[kind].orEmpty() + values, errors)
    return FormResult(values.filter { (k, v) -> k == "anchorBalanceMinor" || v != old.v[k] }, errors)
}
