package ca.sheridancollege.budget.ui

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.FilterChip
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import ca.sheridancollege.budget.core.Kind
import ca.sheridancollege.budget.core.visited

private fun Context.open(link: String): Boolean = try { startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(link))); true } catch (_: ActivityNotFoundException) { false }
/** Opens whichever map app the phone uses, or Google Maps in the browser. */
internal fun Context.openMap(search: String) { val q = Uri.encode(search); open("geo:0,0?q=$q") || open("https://www.google.com/maps/search/?api=1&query=$q") }

private val KINDS = linkedMapOf(
    "goBackTitle" to emptyList<String>(), "gasStop" to listOf("Gas station", "Costco gas", "EV charging"), "food" to listOf("Cheap eats", "Halal food", "Shawarma", "Pizza", "Cafe"),
    "groceries" to listOf("Grocery store", "No Frills", "FreshCo", "Food Basics", "Walmart"), "fun" to listOf("Park", "Movie theatre", "Bowling", "Museum", "Arcade", "Hiking trail"),
)
private val COMPARE = mapOf("gasStop" to ("gasBuddy" to "https://www.gasbuddy.com/home"), "groceries" to ("flipp" to "https://flipp.com"))

@Composable
fun Places(b: Budget) {
    val context = LocalContext.current
    var kind by rememberSaveable { mutableStateOf("goBackTitle") }
    var text by rememberSaveable { mutableStateOf("") }
    val stores = remember(b.data) { visited(b.data[Kind.TRANSACTIONS]).take(30) }
    fun search() { if (text.isNotBlank()) context.openMap(text.trim()) }
    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) { KINDS.keys.forEach { k -> FilterChip(k == kind, { kind = k }, { Text(b.t(k)) }) } }
    Panel(b.t(kind)) {
        if (b.summary.safeToSpendToday > 0) Line(b.t("safeShort"), b.money(b.summary.safeToSpendToday), good)
        if (kind == "goBackTitle") {
            if (stores.isEmpty()) Muted(b.t("backHint"))
            stores.forEach { p -> ItemRow(p.name, "↗", { context.openMap(p.name) }, "${p.visits}× · ${b.t("about")} ${b.money(p.average)} ${b.t("aVisit")}") }
        } else {
            OutlinedTextField(
                text, { text = it.take(80) }, Modifier.fillMaxWidth(), label = { Text(b.t("searchNearby")) }, singleLine = true, trailingIcon = { Quiet(b.t("search")) { search() } },
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search), keyboardActions = KeyboardActions(onSearch = { search() }),
            )
            KINDS.getValue(kind).forEach { q -> ItemRow(b.t(q), "↗", { context.openMap(q) }) }
            COMPARE[kind]?.let { (name, link) -> ItemRow(b.t(name), "↗", { context.open(link) }) }
        }
        Muted(b.t("placesNote"))
    }
}
