package ca.sheridancollege.budget

import ca.sheridancollege.budget.store.NewRecord
import ca.sheridancollege.budget.core.Kind
import androidx.compose.ui.test.assertIsDisplayed
import android.graphics.Bitmap
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.ComposeTimeoutException
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.test.platform.app.InstrumentationRegistry
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assume.assumeTrue
import org.junit.FixMethodOrder
import org.junit.Rule
import org.junit.Test
import org.junit.runners.MethodSorters
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.time.LocalDate
import java.util.UUID

/** Runs on an Android emulator against the Firebase emulators. All accounts and amounts are made up. */
@FixMethodOrder(MethodSorters.NAME_ASCENDING)
class AppTest {
    @get:Rule val ui = createAndroidComposeRule<MainActivity>()

    private fun waitFor(text: String) = try {
        ui.waitUntil(30_000) { ui.onAllNodesWithText(text, substring = true).fetchSemanticsNodes().isNotEmpty() }
    } catch (e: ComposeTimeoutException) {
        val seen = ui.onAllNodes(SemanticsMatcher("anything") { true }).fetchSemanticsNodes().flatMap { n ->
            n.config.getOrNull(SemanticsProperties.Text).orEmpty().map { it.text } + listOfNotNull(n.config.getOrNull(SemanticsProperties.EditableText)?.let { "[${it.text}]" })
        }
        throw AssertionError("Waited for \"$text\" but the screen had: ${seen.joinToString(" | ")}", e)
    }
    private fun tap(text: String) { waitFor(text); ui.onAllNodesWithText(text).onFirst().performClick() }
    private fun type(label: String, text: String) { waitFor(label); ui.onNode(hasText(label) and androidx.compose.ui.test.hasSetTextAction()).performScrollTo().performTextInput(text) }
    private fun picture(name: String) {
        val folder = InstrumentationRegistry.getArguments().getString("additionalTestOutputDir") ?: return
        ui.waitForIdle()
        File(folder, "$name.png").outputStream().use { ui.onRoot().captureToImage().asAndroidBitmap().compress(Bitmap.CompressFormat.PNG, 100, it) }
    }
    private fun press(text: String) { waitFor(text); ui.onAllNodesWithText(text).onFirst().performScrollTo().performClick() }
    /** The tools sit in their own sideways row, so the page has to be scrolled down to them first. */
    private fun openTool(name: String) {
        waitFor("Recent"); ui.onAllNodesWithText("Recent").onFirst().performScrollTo()
        ui.onAllNodesWithText(name).onFirst().performScrollTo().performClick()
    }
    private fun setUp(name: String) { type("Your name", name); ui.onNodeWithText("Start budgeting").performScrollTo().performClick(); waitFor("Your money") }
    private fun add(title: String, amount: String) {
        // Late at night Buddy says good night first, & the next prompt has the button.
        waitFor("Your money")
        if (ui.onAllNodesWithText("I spent it").fetchSemanticsNodes().isEmpty()) press("Sleep well")
        press("I spent it")
        type("Amount", amount); type("Description", title); tap("Save"); waitFor(title)
    }

    @Test fun a_accountSyncsBothWays() {
        assumeTrue(BuildConfig.USE_EMULATORS)
        waitFor("Create a new account")
        picture("1-sign-in")
        tap("Create a new account")
        type("Email", "tester-${UUID.randomUUID()}@example.test")
        type("Password", "emulator-only-${UUID.randomUUID()}")
        ui.onNodeWithText("Create account").performScrollTo().performClick()
        setUp("Tester")
        add("From the phone", "42.50")
        waitFor("Synced")

        // The phone's record reached the server in the shared format, and passed the security rules.
        val user = rest("GET", "users").getJSONArray("documents").let { it.getJSONObject(it.length() - 1) }.getString("name").substringAfterLast('/')
        val saved = rest("GET", "users/$user/transactions").getJSONArray("documents").getJSONObject(0).getJSONObject("fields")
        assertEquals("4250", saved.getJSONObject("amountMinor").getString("integerValue"))
        assertEquals("expense", saved.getJSONObject("type").getString("stringValue"))

        // A record added by another device appears here without a refresh.
        fun s(x: String) = JSONObject().put("stringValue", x)
        fun n(x: Long) = JSONObject().put("integerValue", x.toString())
        val now = JSONObject().put("timestampValue", java.time.Instant.now().toString())
        val none = JSONObject().put("nullValue", JSONObject.NULL)
        val fields = mapOf(
            "title" to s("From the web"), "amountMinor" to n(10_000), "type" to s("income"), "localDate" to s(LocalDate.now().toString()), "occurredAt" to now,
            "categoryId" to none, "cardId" to none, "toCardId" to none, "paymentMethod" to s("card"), "source" to s("manual"), "importRef" to none, "notes" to none,
            "schemaVersion" to n(1), "createdAt" to now, "updatedAt" to now, "deletedAt" to none,
        )
        rest("POST", "users/$user/transactions?documentId=${UUID.randomUUID()}", JSONObject().put("fields", JSONObject(fields)))
        waitFor("From the web")
        picture("2-home")
        for (tool in listOf("Places", "Receipts", "Work & Taxes", "My Car", "Payday Mode", "Can I Afford It?", "Weekly Recap", "Save for a Date", "Free Trials", "Friends & Going Out")) {
            openTool(tool)
            waitFor(tool); picture("2-${tool.filter { it.isLetter() }.lowercase()}")
            ui.onNodeWithContentDescription("Close").performClick()
        }
        // A hangout passes the security rules & keeps its shape on the server.
        openTool("Friends & Going Out")
        waitFor("Plans"); ui.onNodeWithContentDescription("Add hangout").performClick()
        type("What's the plan?", "Bowling"); picture("2-hangout"); tap("Save"); waitFor("Bowling")
        ui.onNodeWithContentDescription("Close").performClick(); waitFor("Synced")
        val plan = rest("GET", "users/$user/hangouts").getJSONArray("documents").getJSONObject(0).getJSONObject("fields")
        assertEquals("19:00", plan.getJSONObject("localTime").getString("stringValue"))
        for (tab in listOf("Plan", "Activity", "Wallet", "Invest")) { tap(tab); picture("3-${tab.lowercase()}") }

        tap("Settings"); waitFor("Currency: "); picture("4-settings")
        ui.runOnUiThread { (ui.activity.application as BudgetApplication).model.own["faith.islamic"] = "1" }
        ui.onNodeWithText("Sign out").performScrollTo().performClick()
        waitFor("Create a new account")
        assertEquals("", (ui.activity.application as BudgetApplication).model.own["faith.islamic"])
        assertEquals(0, ui.onAllNodesWithText("From the web").fetchSemanticsNodes().size)
    }

    @Test fun b_worksOnThisDeviceOnly() {
        waitFor("Use on this device only")
        ui.onNodeWithText("Use on this device only").performScrollTo().performClick()
        setUp("Tester")
        add("Cafe", "4.50")
        waitFor("This device only")
        ui.activityRule.scenario.recreate()
        waitFor("Cafe")
        cardLayouts()
        faithAndCalmViews()
        ui.onNodeWithContentDescription("Settings").performClick(); waitFor("Currency: ")
        ui.runOnUiThread { (ui.activity.application as BudgetApplication).model.store!!.updateProfile(mapOf("language" to "ar")) }
        waitFor("الإعدادات")
        ui.onNodeWithContentDescription("أسود سادة").performScrollTo().performClick()
        picture("5-plain-black")
        ui.onNodeWithContentDescription("بنفسجي ملكي").performScrollTo().performClick()
        ui.onNodeWithContentDescription("إغلاق").performClick()
        waitFor("أموالك الآن")
        picture("5-arabic")
    }

    private fun cardLayouts() {
        val names = listOf("Everyday", "Travel", "Savings")
        ui.runOnUiThread {
            (ui.activity.application as BudgetApplication).model.store!!.create(Kind.CARDS, names.mapIndexed { i, name ->
                NewRecord(UUID.randomUUID().toString(), mapOf("nickname" to name, "issuer" to null, "last4" to "000$i", "isCredit" to (i == 1), "anchorBalanceMinor" to 12_345L * (i + 1), "anchorAt" to "2026-01-01T00:00:00.000Z", "limitMinor" to 0L, "cashbackBps" to 0L))
            })
        }
        tap("Wallet"); waitFor("Everyday")
        for (look in listOf("Swipe", "Grid", "List", "Stack")) {
            tap(look)
            ui.onAllNodesWithText("Everyday").onFirst().assertIsDisplayed()
            // The other cards are off to the side in Swipe.
            if (look != "Swipe") names.forEach { ui.onNodeWithText(it).performScrollTo().assertIsDisplayed() }
            picture("3-wallet-${look.lowercase()}")
        }
        tap("Home")
    }

    private fun faithAndCalmViews() {
        val own = (ui.activity.application as BudgetApplication).model.own
        fun settings() { ui.onNodeWithContentDescription("Settings").performClick(); waitFor("Currency: ") }
        assertEquals(0, ui.onAllNodesWithText("Faith").fetchSemanticsNodes().size)
        settings(); press("Christian"); press("Islamic"); press("Jewish"); picture("6-settings"); ui.onNodeWithContentDescription("Close").performClick()
        openTool("Faith"); waitFor("Tithes & offerings"); waitFor("Easter"); picture("6-christian")
        ui.runOnUiThread { own["area"] = "43.65,-79.38" }
        press("Islamic"); waitFor("Fajr"); waitFor("Ramadan"); waitFor("55°"); picture("6-islamic")
        press("Jewish"); waitFor("Candle lighting"); waitFor("Passover"); picture("6-jewish")
        ui.onNodeWithContentDescription("Close").performClick()

        settings(); press("Simple View"); ui.onNodeWithContentDescription("Close").performClick()
        waitFor("You can spend today"); picture("7-simple")
        press("My bills"); waitFor("No bills yet."); ui.onNodeWithContentDescription("Close").performClick()
        press("My cards"); ui.onNodeWithContentDescription("Close").performClick()
        press("Settings"); waitFor("Currency: ")

        // A child can't spend past the allowance or leave without the PIN.
        press("Kids View"); type("Allowance each budget", "20"); type("Grown-up PIN", "4321"); tap("Turn on")
        waitFor("You have left"); waitFor("15.50"); picture("8-kids")
        press("I bought something"); type("Ice cream", "Cone"); type("How much?", "99"); waitFor("That's more than you have left")
        ui.onNodeWithText("Done").assertIsNotEnabled(); tap("Cancel")
        press("I bought something"); type("Ice cream", "Cone"); type("How much?", "3"); tap("Done"); waitFor("12.50")
        ui.activityRule.scenario.recreate(); waitFor("You have left")
        val out = ui.onNodeWithContentDescription("For grown-ups")
        out.performScrollTo().performClick(); type("Grown-up PIN", "1111"); tap("Leave Kids View"); waitFor("That's not the PIN.")
        type("Grown-up PIN", "4321"); tap("Leave Kids View"); waitFor("Your money")
    }

    private fun rest(method: String, path: String, body: JSONObject? = null): JSONObject {
        val c = URL("http://10.0.2.2:8080/v1/projects/demo-budget/databases/(default)/documents/$path").openConnection() as HttpURLConnection
        c.requestMethod = method
        c.setRequestProperty("Authorization", "Bearer owner") // The emulator's built-in admin.
        c.setRequestProperty("Content-Type", "application/json")
        if (body != null) { c.doOutput = true; c.outputStream.use { it.write(body.toString().toByteArray()) } }
        check(c.responseCode == 200) { "HTTP ${c.responseCode}: ${c.errorStream?.reader()?.readText()}" }
        return JSONObject(c.inputStream.reader().readText())
    }
}
