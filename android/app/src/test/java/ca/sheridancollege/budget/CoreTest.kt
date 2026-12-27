package ca.sheridancollege.budget

import ca.sheridancollege.budget.core.*
import com.google.gson.JsonElement
import com.google.gson.JsonParser
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

private fun JsonElement.plain(): Any? = when {
    isJsonNull -> null
    isJsonObject -> asJsonObject.entrySet().associate { it.key to it.value.plain() }
    isJsonArray -> asJsonArray.map { it.plain() }
    asJsonPrimitive.isNumber -> asLong
    asJsonPrimitive.isBoolean -> asBoolean
    else -> asString
}

@Suppress("UNCHECKED_CAST")
class CoreTest {
    @Test fun sharedCases() {
        val file = listOf("../../shared/test-cases.json", "../shared/test-cases.json").map(::File).first { it.exists() }
        val cases = (JsonParser.parseString(file.readText()).plain() as Values)["cases"] as List<Values>
        assertTrue(cases.size >= 5)
        for (c in cases) {
            val d = c["data"] as Values
            val data = Data(Kind.entries.associateWith { k -> (d[k.key] as List<Values>? ?: emptyList()).map(::Rec) })
            val s = summarize(Rec(d["profile"] as Values), data, c["today"] as String)
            val actual = mapOf(
                "cycle" to mapOf("start" to s.cycle.start, "end" to s.cycle.end, "daysLeft" to s.cycle.daysLeft),
                "income" to s.income, "expense" to s.expense, "net" to s.net, "budget" to s.budget, "remaining" to s.remaining,
                "safeToSpendToday" to s.safeToSpendToday, "savingsRateBps" to s.savingsRateBps, "cashback" to s.cashback,
                "spentByCategory" to s.spentByCategory, "uncategorized" to s.uncategorized, "unpaidBills" to s.unpaidBills,
                "billDueDates" to s.billDueDates, "cardBalances" to s.cardBalances,
                "assets" to s.assets, "liabilities" to s.liabilities, "netWorth" to s.netWorth,
            )
            assertEquals(c["name"] as String, c["expected"], actual)
        }
    }

    @Test fun money() {
        for ((s, e, n) in listOf(Triple("12.50", 2, 1250L), Triple("$1,234.50", 2, 123450L), Triple("CA$1,234.50", 2, 123450L), Triple("-5", 2, -500L),
            Triple("-$5.10", 2, -510L), Triple("(12.00)", 2, -1200L), Triple(".5", 2, 50L), Triple("18.450", 3, 18450L), Triple("OMR 5.2", 3, 5200L),
            Triple("100", 0, 100L), Triple("12.500", 2, 1250L), Triple("١٢٫٥", 2, 1250L), Triple("0", 2, 0L))) assertEquals(s, n, parseMoney(s, e))
        for (s in listOf("", "abc", "1.2.3", "12.345", "1,23", "12,50", "--5", "99999999999999")) assertNull(s, parseMoney(s, 2))
        for (n in listOf(0L, 5, -5, 99, 123456, -100)) for (e in listOf(0, 2, 3)) assertEquals(n, parseMoney(moneyInput(n, e), e))
        assertEquals("$1,234.50", formatMoney(123450, "CAD", 2))
        assertEquals("-$0.05", formatMoney(-5, "CAD", 2))
        assertEquals("OMR\u00A01,234.567", formatMoney(1234567, "OMR", 3))
        assertEquals(listOf("20.99", "2", "10", "0.5"), listOf(2099L, 200, 1000, 50).map(::percentText))
    }

    private fun load(s: String): Pair<Mapping, Pair<List<ImportRow>, List<Int>>> { val r = parseCsv(s); val m = guessMapping(r); return m to readRows(r, m, 2) }

    @Test fun csv() {
        assertEquals(listOf(listOf("a", "b"), listOf("x, \"y\"", "1\n2")), parseCsv("\uFEFFa,b\r\n\"x, \"\"y\"\"\",\"1\n2\"\r\n\r\n"))
        assertEquals(listOf(-450L, 100000L), load("Date,Description,Amount\n2026-03-01,Cafe,-4.50\n2026-03-02,Pay,1000").second.first.map { it.amount })
        assertEquals(listOf("2026-03-14" to -450L, "2026-03-15" to 100000L),
            load("Transaction Date,Details,Debit,Credit\n03/14/2026,Cafe,4.50,\n03/15/2026,Pay,,1000").second.first.map { it.date to it.amount })
        load("25/03/2026,Cafe,4.50").first.let { assertEquals(listOf(false, 0, true), listOf(it.header, it.date, it.dayFirst)) }
        assertEquals(listOf(2, 3), load("Date,Description,Amount\nbad,x,1\n2026-02-30,x,1\n2026-02-28,x,1").second.second)
        assertNull(parseDate("02/30/2026", false))
        assertEquals(0, load("").second.first.size)
    }

    @Test fun importIds() {
        assertEquals("92e4140e-cf86-503a-96c4-3951ceb1ad7b", importId("uid", "ref"))
        val rows = listOf(1, 2).map { ImportRow(it, "2026-03-01", "Cafe", -450) }
        val a = identify("u", null, rows)
        assertEquals(a, identify("u", null, rows))
        assertNotEquals(a[0].id, a[1].id)
        assertNotEquals(a[0].id, identify("someone else", null, rows)[0].id)
    }

    private val today = "2026-03-15"
    @Test fun newTransaction() {
        val empty = draftFor(Kind.TRANSACTIONS, null, 2, today, null)
        assertEquals(mapOf("amountMinor" to "badMoney", "title" to "needText"), readForm(Kind.TRANSACTIONS, empty, null, 2, today, null).errors)
        val r = readForm(Kind.TRANSACTIONS, empty + mapOf("amountMinor" to "4.50", "title" to " Cafe "), null, 2, today, null)
        assertEquals(setOf("type", "amountMinor", "title", "localDate", "categoryId", "cardId", "toCardId", "paymentMethod", "notes", "occurredAt", "source", "importRef"), r.values.keys)
        assertEquals(listOf(450L, "Cafe", today, null), listOf("amountMinor", "title", "localDate", "toCardId").map { r.values[it] })
        val transfer = readForm(Kind.TRANSACTIONS, empty + mapOf("type" to "transfer", "amountMinor" to "1", "title" to "x", "cardId" to "a", "toCardId" to "a", "categoryId" to "c"), null, 2, today, null)
        assertEquals(mapOf("toCardId" to "badTransfer"), transfer.errors)
    }

    @Test fun editsSendOnlyChanges() {
        val bill = Rec(mapOf("id" to "b", "name" to "Rent", "amountMinor" to 100L, "reimbursementMinor" to 0L, "dueDay" to 1L, "group" to "other", "lastPaidCycle" to null, "deletedAt" to null))
        val draft = draftFor(Kind.BILLS, bill, 2, today, null)
        assertTrue(readForm(Kind.BILLS, draft, bill, 2, today, null).values.isEmpty())
        assertEquals(mapOf<String, Any?>("dueDay" to 5L), readForm(Kind.BILLS, draft + ("dueDay" to "5"), bill, 2, today, null).values)
        assertEquals("badReimburse", readForm(Kind.BILLS, draft + ("reimbursementMinor" to "2"), bill, 2, today, null).errors["reimbursementMinor"])
    }

    @Test fun cardBalancesMoveTheAnchorOnlyWhenCorrected() {
        val card = Rec(mapOf("id" to "c", "nickname" to "Visa", "issuer" to "Bank", "network" to "visa", "last4" to null, "isCredit" to true, "anchorBalanceMinor" to 0L,
            "anchorAt" to "2026-03-01T00:00:00Z", "limitMinor" to 0L, "aprBps" to 0L, "cashbackBps" to 0L, "dueDay" to null, "deletedAt" to null))
        val draft = draftFor(Kind.CARDS, card, 2, today, 1234)
        assertEquals("12.34", draft["anchorBalanceMinor"])
        assertEquals(setOf("nickname"), readForm(Kind.CARDS, draft + ("nickname" to "Main"), card, 2, today, 1234).values.keys)
        // Setting it back to the old anchor still has to be saved, with a new time.
        assertEquals(setOf("anchorBalanceMinor", "anchorAt"), readForm(Kind.CARDS, draft + ("anchorBalanceMinor" to "0"), card, 2, today, 1234).values.keys)
    }

    @Test fun everyLabelIsTranslated() {
        for (f in FIELDS.values.flatten()) for (k in listOf(f.label) + f.options + listOfNotNull(f.hint)) assertTrue(k, WORDS[k]?.let { it.first.isNotBlank() && it.second.isNotBlank() } == true)
    }
}
