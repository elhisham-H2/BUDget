package ca.sheridancollege.budget.ui

import android.content.Context
import android.content.Intent
import android.location.Address
import android.location.Geocoder
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import ca.sheridancollege.budget.core.Kind
import ca.sheridancollege.budget.core.Rec
import ca.sheridancollege.budget.core.Weather
import ca.sheridancollege.budget.core.addDays
import ca.sheridancollege.budget.core.forecast
import ca.sheridancollege.budget.core.invite
import ca.sheridancollege.budget.core.startsAt
import ca.sheridancollege.budget.core.tooFar
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.roundToInt
import kotlin.math.roundToLong

private fun Budget.locale() = if (model.arabic) Locale("ar") else Locale.CANADA
private fun Budget.time(at: Instant, pattern: String) = at.atZone(ZoneId.systemDefault()).format(DateTimeFormatter.ofPattern(pattern, locale()))

@Composable
fun Friends(b: Budget) {
    val context = LocalContext.current
    fun at(h: Rec) = startsAt(h.s("localDate")!!, h.s("localTime")!!)
    val plans = b.data.live(Kind.HANGOUTS).filter { it.s("localDate")!! >= addDays(b.today, -1) }.sortedBy { it.s("localDate") + it.s("localTime") }
    Section(b, Kind.HANGOUTS, plans.isEmpty(), b.t("plans"), b.t("plansHint")) {
        plans.forEach { h ->
            val start = at(h)
            ItemRow(
                "${h.s("emoji")} ${h.s("title")}", if (h.n("budgetMinor") > 0) b.money(h.n("budgetMinor")) else "", { b.edit(Kind.HANGOUTS, h) },
                listOfNotNull(start?.let { b.time(it, "EEE d MMM, h:mm a") }, h.s("place")).joinToString(" · "),
                action = {
                    Quiet(b.t("send"), "${b.t("send")}: ${h.s("title")}") {
                        val text = invite(h, start?.let { b.time(it, "EEEE d MMMM, h:mm a") }.orEmpty(), b.t("youIn"))
                        context.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text), null))
                    }
                },
                below = { WeatherLine(b, h.v["latE2"] as Long?, h.v["lonE2"] as Long?, start) },
            )
        }
    }
}

private class Found(val weather: Weather?)
@Composable
fun WeatherLine(b: Budget, latE2: Long?, lonE2: Long?, at: Instant?, pickTime: ((String) -> Unit)? = null) {
    if (latE2 == null || lonE2 == null || at == null) return Muted(b.t("pickPlace"))
    if (tooFar(at)) return Muted(b.t("forecastLater"))
    val found by produceState<Found?>(null, latE2, lonE2, at) { value = null; value = Found(withContext(Dispatchers.IO) { forecast(latE2, lonE2, at) }) }
    val w = (found ?: return Muted("…")).weather ?: return Muted(b.t("noForecast"))
    Row(Modifier.padding(vertical = 6.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
        Text(w.picture, Modifier.clearAndSetSemantics {}, style = MaterialTheme.typography.headlineMedium)
        Column {
            Text("\u2066${w.hour.temperature.roundToInt()}°C\u2069", fontWeight = FontWeight.Bold)
            Muted(b.t(w.advice))
            w.dry?.let { dry ->
                val words = "${b.t("drierAt")} ${b.time(dry, "h:mm a")}"
                if (pickTime == null) Muted(words) else Quiet(words) { pickTime(dry.atZone(ZoneId.systemDefault()).format(DateTimeFormatter.ofPattern("HH:mm", Locale.US))) }
            }
            Muted(b.t("fromMet"))
        }
    }
}

@Suppress("DEPRECATION")
private fun findPlaces(context: Context, query: String, locale: Locale): List<Address>? =
    runCatching { Geocoder(context, locale).getFromLocationName(query, 5).orEmpty() }.getOrNull()

/** Looks a place up with the phone's own map service, only when Find is pressed. */
@Composable
fun PlaceSearch(b: Budget, query: String, onPick: (latE2: Long, lonE2: Long) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var list by remember { mutableStateOf<List<Address>>(emptyList()) }
    var note by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }
    OutlinedButton({
        busy = true; note = null
        scope.launch {
            val found = withContext(Dispatchers.IO) { findPlaces(context, query.trim(), b.locale()) }
            list = found.orEmpty()
            note = if (found == null) "network_" else if (found.isEmpty()) "noMatch" else null
            busy = false
        }
    }, Modifier.fillMaxWidth().heightIn(min = 48.dp), enabled = query.isNotBlank() && !busy) { Text(b.t("findPlace")) }
    note?.let { Muted(b.t(it)) }
    list.forEach { place ->
        Text(place.getAddressLine(0) ?: query, Modifier.fillMaxWidth().clickable { onPick((place.latitude * 100).roundToLong(), (place.longitude * 100).roundToLong()); list = emptyList() }.heightIn(min = 48.dp).padding(vertical = 12.dp))
    }
}
