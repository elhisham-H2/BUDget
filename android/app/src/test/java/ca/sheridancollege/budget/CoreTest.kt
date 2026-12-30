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

    @Test fun purchaseAlerts() {
        val wallet = walletAlert("Corner Bakery", "$12.34 with Visa •••• 1234", 0)!!
        assertEquals(listOf("Corner Bakery", 1234L, "1234"), listOf(wallet.store, wallet.amount, wallet.last4))
        assertEquals(null, walletAlert("Your pass is ready", "Gate 12", 0))
        assertEquals(null, walletAlert("Test Cafe", "$5.00 with Visa •••• 1234 declined", 0))
        val bank = bankAlert("Transaction made", "💳 You spent $12.34 at CORNER BAKERY. You have $50.00 left in your Spendable.", 60_000)!!
        assertEquals("Corner Bakery" to 1234L, bank.store to bank.amount)
        assertEquals("Pizza Place", bankAlert("Alert", "A purchase of $8.50 at PIZZA PLACE #0042 was made.", 0)?.store)
        assertEquals(null, bankAlert("Transaction declined", "A transaction from TEST SHOP for $30.00 was declined", 0))
        assertEquals(null, bankAlert("Deposit", "$20.00 was added to your account.", 0))
        assertTrue(isSamePurchase(wallet, bank))
        assertTrue(!isSamePurchase(bank, bank))
        assertTrue(!isSamePurchase(wallet, bank.copy(at = 3_600_000)))
        assertEquals(null, alertFrom("com.example.chat", "Sam", "I spent $5.00 at Test Cafe", 0))
        assertEquals(1234L, alertFrom("com.example.koho", "Transaction made", "You spent $12.34 at Test. Bye", 0)?.amount)
    }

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

    private val dead = "deletedAt" to null
    private fun x(date: String, amount: Long, type: String = "expense") = Rec(mapOf("id" to date, "localDate" to date, "amountMinor" to amount, "type" to type, "categoryId" to "food", dead))
    private fun data(vararg lists: Pair<Kind, List<Rec>>) = Data(lists.toMap())

    /** The same cases as web/src/logic.test.ts. */
    @Test fun tools() {
        val r = recap(listOf(x("2026-03-10", 500), x("2026-03-04", 700), x("2026-03-03", 900), x("2026-02-24", 99), x("2026-03-10", 5000, "transfer"), x("2026-03-09", 2000, "income"), x("2026-03-11", 1)), "2026-03-10")
        assertEquals(listOf(1200L, 900L, 2000L, 1200L, 700L), listOf(r.spent, r.before, r.earned, r.topAmount, r.biggest!!.n("amountMinor")))
        fun bill(id: String, day: Long, paid: String? = null) = Rec(mapOf("id" to id, "dueDay" to day, "lastPaidCycle" to paid, dead))
        assertEquals(listOf("a", "c", "e"), billsBefore(listOf(bill("a", 25), bill("b", 25, "2026-03-01"), bill("c", 3), bill("d", 10), bill("e", 5, "2026-03-01")), "2026-03-20", "2026-04-10", 1).map { it.id })
        assertEquals(PaySplit(40000, 12000, 48001, 0), splitPay(100001, 40000, 20))
        assertEquals(PaySplit(30000, 0, 0, 10000), splitPay(30000, 40000, 20))
        assertEquals(3500L, perWeek(10000, 3000, "2026-03-24", "2026-03-10"))
    }

    @Test fun workYearAddsUp() {
        fun pay(job: String, date: String, minutes: Long, earned: Long, off: Long, metres: Long) = Rec(mapOf("jobId" to job, "localDate" to date, "minutes" to minutes, "earnedMinor" to earned, "takenOffMinor" to off, "metres" to metres, dead))
        fun cost(kind: String, amount: Long, more: Values = emptyMap()) = Rec(mapOf("kind" to kind, "amountMinor" to amount, "localDate" to "2026-05-01", "workBps" to 10000L, "paidBackMinor" to 0L, "isOfficial" to false, dead) + more)
        val d = data(
            Kind.JOBS to listOf(Rec(mapOf("id" to "gig", "isSelfEmployed" to true, dead)), Rec(mapOf("id" to "job", "isSelfEmployed" to false, dead))),
            Kind.PAY to listOf(pay("gig", "2026-05-01", 600, 20000, 0, 100000), pay("job", "2026-05-01", 480, 15000, 2000, 0), pay("gig", "2025-12-31", 60, 999, 0, 1)),
            Kind.TAX to listOf(cost("gas", 8000), cost("phone", 5000, mapOf("workBps" to 4000L)), cost("medical", 9000, mapOf("paidBackMinor" to 7000L)), cost("donation", 100), cost("donation", 2500, mapOf("isOfficial" to true))),
        )
        assertEquals(WorkYear(15000, 2000, 20000, 0.25, 2000, 2000, 16000, 1600, 2000, 0, 0, 2500), workYear(d, "2026", 400000))
        assertEquals(0L, workYear(d, "2026", 0).carClaim)
    }

    private fun fill(date: String, km: Long, litres: Long, more: Values = emptyMap()) =
        Rec(mapOf("id" to date, "localDate" to date, "odometerMetres" to km * 1000, "millilitres" to litres * 1000, "totalMinor" to litres * 150, "isFull" to true, "missedOne" to false, dead) + more)
    @Test fun myCar() {
        val list = listOf(fill("2026-01-01", 10000, 40), fill("2026-01-08", 10200, 15, mapOf("isFull" to false)), fill("2026-01-15", 10500, 30))
        assertEquals(9.0, fuelUse(list)!!.per100, 0.0001)
        assertNull(fuelUse(list.take(2)))
        assertNull(fuelUse(list.take(2) + Rec(list[2].v + ("missedOne" to true))))
        val oil = mapOf("id" to "oil", "name" to "Oil", "lastDate" to "2026-01-01", "lastOdometerMetres" to 10_000_000L, "everyMonths" to 6L, "everyMetres" to 8_000_000L, "costMinor" to 8000L, dead)
        val d = data(Kind.FILLS to listOf(fill("2026-01-01", 10000, 40), fill("2026-01-31", 13000, 40)), Kind.SERVICES to listOf(Rec(oil)))
        assertEquals(ServiceDue(ServiceStatus.FINE, "2026-03-22", 5_000_000), serviceDue(Rec(oil), d, "2026-01-31"))
        fun at(km: Long) = serviceDue(Rec(oil), data(Kind.FILLS to listOf(fill("2026-01-31", km, 40)), Kind.SERVICES to listOf(Rec(oil))), "2026-01-31").status
        assertEquals(listOf(ServiceStatus.SOON, ServiceStatus.OVERDUE), listOf(at(17600), at(18100)))
        assertEquals("2027-02-28", serviceDue(Rec(oil + mapOf("lastDate" to "2026-08-31", "everyMetres" to null)), d, "2026-09-01").date)
        assertEquals(10000L, monthlySetAside(data(Kind.SERVICES to listOf(Rec(oil + mapOf("everyMonths" to 12L, "everyMetres" to null, "costMinor" to 120000L))))))
        val two = data(Kind.FILLS to listOf(fill("2026-01-01", 10000, 40), fill("2026-01-20", 11000, 40)))
        assertEquals(listOf(true, false, false), listOf(10_500_000L, 1_050_000L, 105_000_000L).map { readingFits(it, "2026-01-10", two) })
    }

    @Test fun carForms() {
        val typed = draftFor(Kind.FILLS, null, 2, today, null) + mapOf("totalMinor" to "60.10", "millilitres" to "40.25", "odometerMetres" to "152790.5")
        val saved = readForm(Kind.FILLS, typed, null, 2, today, null)
        assertEquals(listOf(6010L, 40250L, 152790500L, today, true), listOf("totalMinor", "millilitres", "odometerMetres", "localDate", "isFull").map { saved.values[it] })
        assertEquals("152790.5", draftFor(Kind.FILLS, Rec(saved.values), 2, today, null)["odometerMetres"])
        assertEquals("needEvery", readForm(Kind.SERVICES, draftFor(Kind.SERVICES, null, 2, today, null) + ("name" to "Oil"), null, 2, today, null).errors["everyMonths"])
    }

    @Test fun hangouts() {
        val zone = java.time.ZoneId.of("America/Toronto")
        val at = startsAt("2026-07-04", "19:00", zone)!!
        fun hour(gap: Long, symbol: String, rain: Double = 0.0, temperature: Double = 20.0) = Hour(at.plusSeconds(gap * 3600), temperature, 10.0, rain, symbol)
        assertEquals(at.plusSeconds(7200), weatherAt(at, listOf(hour(-1, "rain", 2.0), hour(0, "rain", 1.0), hour(2, "cloudy"), hour(12, "clearsky_day")), zone)!!.dry)
        assertNull(weatherAt(at, listOf(hour(-5, "cloudy")), zone))
        val advice = listOf(hour(0, "rain", 1.0, 9.0), hour(0, "snow", 1.0, -2.0), hour(0, "cloudy", 0.0, -20.0), hour(0, "cloudy", 0.0, 5.0), hour(0, "clearsky_day", 0.0, 31.0), hour(0, "clearsky_day")).map { weatherAt(at, listOf(it), zone)!!.advice }
        assertEquals(listOf("w_wet", "w_snow", "w_freezing", "w_cold", "w_hot", "w_good"), advice)
        val saved = readForm(Kind.HANGOUTS, draftFor(Kind.HANGOUTS, null, 2, today, null) + mapOf("title" to "Bowling", "latE2" to "4364", "lonE2" to "-7939", "budgetMinor" to "40"), null, 2, today, null)
        assertEquals(listOf("19:00", 4364L, -7939L, 4000L, "🎉"), listOf("localTime", "latE2", "lonE2", "budgetMinor", "emoji").map { saved.values[it] })
        assertEquals("🎉 Bowling\n🗓️ Saturday\nYou in?", invite(Rec(saved.values), "Saturday", "You in?"))
    }

    @Suppress("UNCHECKED_CAST")
    @Test fun coloursMatchTheOtherApps() {
        val file = listOf("../../shared/themes.json", "../shared/themes.json").map(::File).first { it.exists() }
        val shared = JsonParser.parseString(file.readText()).plain() as Map<String, List<Values>>
        assertEquals(shared["accents"]!!.map { a -> listOf("id", "name", "ar", "primary", "highlight", "deep", "only").map { a[it] } }, ACCENTS.map { listOf(it.id, it.name, it.ar, it.primary, it.highlight, it.deep, it.only) })
        assertEquals(shared["icons"]!!.map { i -> listOf("id", "name", "ar", "group").map { i[it] } }, ICON_CHOICES.map { listOf(it.id, it.name, it.ar, it.group) })
    }

    @Test fun faithMatchesTheOtherApps() {
        fun on(list: List<Holiday>, name: String) = list.first { it.name == name }.date
        val days = jewish("2027-01-01")
        assertEquals(listOf("2027-03-23", "2027-04-22", "2027-10-02"), listOf("Purim", "Passover", "Rosh Hashanah").map { on(days, it) })
        assertEquals(7, days.size)
        assertEquals("2027-03-28", on(christian("2027-01-01", false), "Easter"))
        assertEquals("2027-05-02", on(christian("2027-01-01", true), "Easter"))
        assertEquals("2028-12-25", on(christian("2027-12-26", false), "Christmas"))
        assertEquals(listOf("Ramadan", "Eid al-Fitr", "Hajj", "Eid al-Adha"), islamic("2027-01-01").map { it.name })
        assertEquals("2027-02-08", on(islamic("2027-01-01"), "Ramadan"))

        fun ms(text: String) = java.time.OffsetDateTime.parse(text).toInstant().toEpochMilli()
        val times = prayerTimes("2026-12-26", 43.65, -79.38)!!
        listOf("06:23", "12:18", "14:29", "16:47", "18:13").forEachIndexed { i, clock -> assertTrue(clock, kotlin.math.abs(times[i] - ms("2026-12-26T$clock:00-05:00")) <= 120_000) }
        assertEquals(5, prayerTimes("2026-06-21", 57.0, -2.0, "muslimWorldLeague")!!.size)
        assertNull(prayerTimes("2026-12-21", 80.0, 0.0))
        assertEquals(54.6, qibla(43.65, -79.38), .5)
        val (start, end) = shabbat("2026-12-28", ms("2026-12-28T12:00:00-05:00"), 43.65, -79.38)!!
        assertTrue(start in ms("2027-01-01T16:00:00-05:00")..ms("2027-01-01T17:00:00-05:00"))
        assertTrue(end in ms("2027-01-02T17:00:00-05:00")..ms("2027-01-02T18:30:00-05:00"))

        assertEquals(1_700_000L to 50_000L, zakat(2_000_000, 0, 20_000.0)!!.let { it.nisab to it.due })
        assertEquals(0L, zakat(2_000_000, 500_000, 20_000.0)!!.due)
        assertNull(zakat(1, 0, null))
        for (k in FAITHS.flatMap { listOf(it, "${it}Hint", "${it}Saving") } + PRAYERS + FAITHS.flatMap { f -> holidaysFor(f, "2027-01-01", false).map { it.name } }) assertTrue(k, k in WORDS)
    }
    @Test fun buddyMentionsPrayersAndTheCar() {
        assertEquals(listOf("prayer", "money", "slow", "car"), moments(12, "2027-01-05", emptyList(), emptyMap(), "2027-01-01", true, "Asr" to 20, "Oil change").map { it.id })
        val at = listOf(600_000L, 12_000_000L)
        assertEquals("Fajr" to 10, prayerSoon(PRAYERS, at, 0))
        assertNull(prayerSoon(PRAYERS, at, 1_200_000))
        assertNull(prayerSoon(PRAYERS, at, 12_060_000))
        assertNull(prayerSoon(PRAYERS, null, 0))
    }
    @Test fun storesAreGroupedByName() {
        fun buy(title: String, amount: Long, date: String, type: String = "expense") = Rec(mapOf("title" to title, "amountMinor" to amount, "localDate" to date, "type" to type))
        val list = visited(listOf(buy("Tims", 300, "2026-12-01"), buy("tims ", 500, "2026-12-03"), buy("Pay", 9000, "2026-12-03", "income"), buy("Gas", 4000, "2026-12-04")))
        assertEquals(listOf(Triple("tims", 2, 400L), Triple("Gas", 1, 4000L)), list.map { Triple(it.name, it.visits, it.average) })
    }
    @Test fun kidsViewPin() {
        assertEquals("1234", pinDigits("1a2\u0663 4"))
        assertEquals("12345678", pinDigits("123456789"))
        assertEquals(64, hashPin("1234", "salt").length)
        assertNotEquals(hashPin("1234", "salt"), hashPin("1234", "other"))
        assertEquals(listOf(0L, 30_000L, 60_000L, 960_000L), listOf(4, 5, 6, 50).map(::pinWait))
        assertEquals(listOf(false, false, true), listOf(canLeaveWithoutPin(null, 9), canLeaveWithoutPin(0, 86_400_000), canLeaveWithoutPin(0, 86_400_001)))
    }

    @Test fun payingAddsAPurchaseOnce() {
        val id = "11111111-1111-4111-8111-111111111111"
        assertEquals("7b062a38-82db-574c-8f85-0d5385a28722", paidId(id, "2027-01-01"))
        fun pay(kind: Kind, r: Rec, data: Data = Data()) = paidChange(kind, r, data, "2027-01-01", "2027-01-05", "2027-01-05T12:00:00.000Z")
        val rent = Rec(mapOf("id" to id, "name" to "Rent", "amountMinor" to 90_000L, "group" to "shelter", "lastPaidCycle" to null))
        val home = Data().with(Kind.CATEGORIES, listOf(Rec(mapOf("id" to "home", "name" to "Housing"))))
        val paid = pay(Kind.BILLS, rent, home)
        assertEquals("2027-01-01", paid.record["lastPaidCycle"])
        assertEquals(listOf("Rent", 90_000L, "home"), listOf("title", "amountMinor", "categoryId").map { paid.purchase!![it] })
        val loan = Rec(mapOf("id" to id, "name" to "Loan", "balanceMinor" to 3_000L, "paymentMinor" to 5_000L, "lastPaidCycle" to null))
        val first = pay(Kind.DEBTS, loan)
        assertEquals(listOf(0L, 3_000L), listOf(first.record["balanceMinor"], first.purchase!!["amountMinor"]))
        val logged = Data().with(Kind.TRANSACTIONS, listOf(Rec(first.purchase!! + ("id" to first.purchaseId))))
        val undone = pay(Kind.DEBTS, Rec(loan.v + first.record), logged)
        assertEquals(listOf(null, 3_000L, true), listOf(undone.record["lastPaidCycle"], undone.record["balanceMinor"], undone.removes))
        assertNull(pay(Kind.DEBTS, loan, logged).purchase)
    }
    @Test fun everyLabelIsTranslated() {
        for (f in FIELDS.values.flatten()) for (k in (listOf(f.label) + f.options + listOfNotNull(f.hint)).filter { it.isNotEmpty() }) assertTrue(k, WORDS[k]?.let { it.first.isNotBlank() && it.second.isNotBlank() } == true)
    }
}
