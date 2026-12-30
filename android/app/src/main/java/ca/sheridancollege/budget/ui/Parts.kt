package ca.sheridancollege.budget.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.addPathNodes
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import ca.sheridancollege.budget.core.Place

fun hex(color: String?) = Color(0xFF000000 or (color?.toLongOrNull(16) ?: 0x64748B))

/** Shapes from Material Symbols (Apache 2.0), picked to match the iPhone app. */
private val ICONS = mapOf(
    "home" to "M10 20v-6h4v6h5v-8h3L12 3 2 12h3v8z",
    "plan" to "M16.53 11.06 15.47 10l-4.88 4.88-2.12-2.12-1.06 1.06L10.59 17l5.94-5.94zM19 3h-1V1h-2v2H8V1H6v2H5c-1.11 0-1.99.9-1.99 2L3 19a2 2 0 0 0 2 2h14c1.1 0 2-.9 2-2V5c0-1.1-.9-2-2-2zm0 16H5V8h14v11z",
    "activity" to "M19 5v14H5V5h14m1.1-2H3.9c-.5 0-.9.4-.9.9v16.2c0 .4.4.9.9.9h16.2c.4 0 .9-.5.9-.9V3.9c0-.5-.5-.9-.9-.9zM11 7h6v2h-6V7zm0 4h6v2h-6v-2zm0 4h6v2h-6zM7 7h2v2H7zm0 4h2v2H7zm0 4h2v2H7z",
    "wallet" to "M21 18v1c0 1.1-.9 2-2 2H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h14c1.1 0 2 .9 2 2v1h-9a2 2 0 0 0-2 2v8a2 2 0 0 0 2 2h9zm-9-2h10V8H12v8zm4-2.5c-.83 0-1.5-.67-1.5-1.5s.67-1.5 1.5-1.5 1.5.67 1.5 1.5-.67 1.5-1.5 1.5z",
    "wealth" to "M6.05 8.05c-2.73 2.73-2.73 7.15-.02 9.88 1.47-3.4 4.09-6.24 7.36-7.93-2.77 2.34-4.71 5.61-5.39 9.32 2.6 1.23 5.8.78 7.95-1.37C19.43 14.47 20 4 20 4S9.53 4.57 6.05 8.05z",
    "arrow" to "M6 6v2h8.59L5 17.59 6.41 19 16 9.41V18h2V6z",
    "add" to "M19 13h-6v6h-2v-6H5v-2h6V5h2v6h6v2z",
    "tool_receipts" to "M19.5 3.5 18 2l-1.5 1.5L15 2l-1.5 1.5L12 2l-1.5 1.5L9 2 7.5 3.5 6 2v14H3v3c0 1.66 1.34 3 3 3h12c1.66 0 3-1.34 3-3V2l-1.5 1.5zM19 19c0 .55-.45 1-1 1s-1-.45-1-1v-3H8V5h11v14zM9 7h6v2H9zm7 0h2v2h-2zm-7 3h6v2H9zm7 0h2v2h-2z",
    "tool_work" to "M20 6h-4V4c0-1.11-.89-2-2-2h-4c-1.11 0-2 .89-2 2v2H4c-1.11 0-1.99.89-1.99 2L2 19c0 1.11.89 2 2 2h16c1.11 0 2-.89 2-2V8c0-1.11-.89-2-2-2zm-6 0h-4V4h4v2z",
    "tool_car" to "M18.92 6.01C18.72 5.42 18.16 5 17.5 5h-11c-.66 0-1.21.42-1.42 1.01L3 12v8c0 .55.45 1 1 1h1c.55 0 1-.45 1-1v-1h12v1c0 .55.45 1 1 1h1c.55 0 1-.45 1-1v-8l-2.08-5.99zM6.5 16c-.83 0-1.5-.67-1.5-1.5S5.67 13 6.5 13s1.5.67 1.5 1.5S7.33 16 6.5 16zm11 0c-.83 0-1.5-.67-1.5-1.5s.67-1.5 1.5-1.5 1.5.67 1.5 1.5-.67 1.5-1.5 1.5zM5 11l1.5-4.5h11L19 11H5z",
    "tool_payday" to "M19 14V6c0-1.1-.9-2-2-2H3c-1.1 0-2 .9-2 2v8c0 1.1.9 2 2 2h14c1.1 0 2-.9 2-2zm-9-1c-1.66 0-3-1.34-3-3s1.34-3 3-3 3 1.34 3 3-1.34 3-3 3zm13-6v11c0 1.1-.9 2-2 2H4v-2h17V7h2z",
    "tool_afford" to "M12 2C6.48 2 2 6.48 2 12s4.48 10 10 10 10-4.48 10-10S17.52 2 12 2zm1 17h-2v-2h2v2zm2.07-7.75-.9.92C13.45 12.9 13 13.5 13 15h-2v-.5c0-1.1.45-2.1 1.17-2.83l1.24-1.26c.37-.36.59-.86.59-1.41 0-1.1-.9-2-2-2s-2 .9-2 2H8c0-2.21 1.79-4 4-4s4 1.79 4 4c0 .88-.36 1.68-.93 2.25z",
    "tool_recap" to "M4 9h4v11H4zm12 4h4v7h-4zm-6-9h4v16h-4z",
    "tool_dates" to "M17 12h-5v5h5v-5zM16 1v2H8V1H6v2H5c-1.11 0-1.99.9-1.99 2L3 19a2 2 0 0 0 2 2h14c1.1 0 2-.9 2-2V5c0-1.1-.9-2-2-2h-1V1h-2zm3 18H5V8h14v11z",
    "tool_trials" to "M7.58 4.08 6.15 2.65C3.75 4.48 2.17 7.3 2.03 10.5h2a8.445 8.445 0 0 1 3.55-6.42zm12.39 6.42h2c-.15-3.2-1.73-6.02-4.12-7.85l-1.42 1.43a8.495 8.495 0 0 1 3.54 6.42zM18 11c0-3.07-1.64-5.64-4.5-6.32V4c0-.83-.67-1.5-1.5-1.5s-1.5.67-1.5 1.5v.68C7.63 5.36 6 7.92 6 11v5l-2 2v1h16v-1l-2-2v-5zm-6 11c.14 0 .27-.01.4-.04.65-.14 1.18-.58 1.44-1.18.1-.24.15-.5.15-.78h-4c.01 1.1.9 2 2.01 2z",
    "tool_friends" to "M16 11c1.66 0 2.99-1.34 2.99-3S17.66 5 16 5s-3 1.34-3 3 1.34 3 3 3zm-8 0c1.66 0 2.99-1.34 2.99-3S9.66 5 8 5 5 6.34 5 8s1.34 3 3 3zm0 2c-2.33 0-7 1.17-7 3.5V19h14v-2.5c0-2.33-4.67-3.5-7-3.5zm8 0c-.29 0-.62.02-.97.05 1.16.84 1.97 1.97 1.97 3.45V19h6v-2.5c0-2.33-4.67-3.5-7-3.5z",
    "tool_places" to "M20.5 3l-.16.03L15 5.1 9 3 3.36 4.9c-.21.07-.36.25-.36.48V20.5c0 .28.22.5.5.5l.16-.03L9 18.9l6 2.1 5.64-1.9c.21-.07.36-.25.36-.48V3.5c0-.28-.22-.5-.5-.5zM15 19l-6-2.11V5l6 2.11V19z",
    "tool_faith" to "M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z",
    "compass" to "M12 2 6 20l6-4 6 4z",
).mapValues { (name, path) -> ImageVector.Builder(name, 24.dp, 24.dp, 24f, 24f).addPath(addPathNodes(path), fill = SolidColor(Color.Black)).build() }
fun icon(name: String): ImageVector = ICONS.getValue(name)

@Composable
fun Panel(title: String?, action: (@Composable RowScope.() -> Unit)? = null, content: @Composable ColumnScope.() -> Unit) {
    Surface(Modifier.fillMaxWidth(), RoundedCornerShape(32.dp), MaterialTheme.colorScheme.surfaceContainer) {
        Column(Modifier.padding(20.dp), Arrangement.spacedBy(4.dp)) {
            if (title != null) Row(Modifier.heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(title, Modifier.weight(1f).semantics { heading() }, style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.ExtraBold)
                action?.invoke(this)
            }
            content()
        }
    }
}
@Composable fun Muted(text: String, modifier: Modifier = Modifier) = Text(text, modifier, MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.bodyMedium)

@Composable
fun ItemRow(
    title: String, end: String, onOpen: () -> Unit, sub: String? = null, endSub: String? = null, color: Color? = null, endColor: Color = Color.Unspecified,
    action: (@Composable () -> Unit)? = null, below: (@Composable () -> Unit)? = null,
) {
    Column {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Row(Modifier.weight(1f).clip(RoundedCornerShape(10.dp)).clickable(onClick = onOpen).heightIn(min = 56.dp).padding(vertical = 6.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                if (color != null) Box(Modifier.size(10.dp).background(color, CircleShape))
                Column(Modifier.weight(1f)) {
                    Text(title, fontWeight = FontWeight.Medium, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    if (!sub.isNullOrEmpty()) Muted(sub)
                }
                Column(horizontalAlignment = Alignment.End) {
                    Text(end, color = endColor, fontWeight = FontWeight.SemiBold)
                    if (!endSub.isNullOrEmpty()) Muted(endSub)
                }
            }
            if (action != null) { Spacer(Modifier.width(8.dp)); action() }
        }
        below?.invoke()
    }
}
@Composable
fun Bar(value: Long, max: Long, label: String, color: Color = LocalLook.current.primary, warnOver: Boolean = true) {
    val part = if (max > 0) (value.toDouble() / max).coerceIn(0.0, 1.0).toFloat() else if (value > 0) 1f else 0f
    LinearProgressIndicator(
        progress = { part }, modifier = Modifier.fillMaxWidth().padding(vertical = 4.dp).height(6.dp).semantics { contentDescription = label },
        color = if (warnOver && value > max) MaterialTheme.colorScheme.error else color, trackColor = MaterialTheme.colorScheme.surfaceVariant,
    )
}
/** The top of every page: a few big words, & Buddy busy with whatever the page is about. */
@Composable
fun Hero(label: String, amount: String, place: Place, note: String? = null, content: (@Composable ColumnScope.() -> Unit)? = null) {
    val look = LocalLook.current
    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(40.dp)).background(look.hero)) {
        Box(Modifier.fillMaxWidth().height(380.dp)) {
            Scene(place, Modifier.align(Alignment.BottomEnd).width(264.dp).offset(x = 14.dp))
            Column(Modifier.padding(start = 22.dp, end = 22.dp, top = 18.dp)) {
                Text(label, color = Color.White, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                Text(amount, color = Color.White, fontSize = 48.sp, lineHeight = 52.sp, letterSpacing = (-1.6).sp, fontWeight = FontWeight.ExtraBold)
                if (note != null) Text(note, color = Color.White, fontWeight = FontWeight.Bold)
            }
        }
        if (content != null) Column(Modifier.fillMaxWidth().background(look.ground).padding(start = 22.dp, end = 22.dp, top = 6.dp, bottom = 22.dp), Arrangement.spacedBy(12.dp), content = content)
    }
}
/** How much of the budget is used, with a few words under it. */
@Composable
fun HeroBar(value: Long, max: Long, label: String, start: String, end: String) {
    val part = if (max > 0) (value.toDouble() / max).coerceIn(0.0, 1.0).toFloat() else 0f
    LinearProgressIndicator(
        progress = { part }, modifier = Modifier.fillMaxWidth().height(14.dp).semantics { contentDescription = label },
        color = if (value > max) Color(0xFFFF9E40) else Color(0xFF8DF0B0), trackColor = Color.White.copy(alpha = .16f),
    )
    Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween) { for (words in listOf(start, end)) Text(words, color = Color.White.copy(alpha = .84f), style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Bold) }
}
@Composable
fun HeroPair(vararg items: Pair<String, String>) = Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
    for ((label, amount) in items) Column(Modifier.weight(1f)) {
        Text(label, color = Color.White.copy(alpha = .76f), style = MaterialTheme.typography.bodyMedium)
        Text(amount, color = Color.White, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
    }
}
@Composable
fun Stats(vararg items: Triple<String, String, Color>) = Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
    items.toList().chunked(2).forEach { pair ->
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            pair.forEach { (label, value, color) ->
                Surface(Modifier.weight(1f), RoundedCornerShape(16.dp), MaterialTheme.colorScheme.surfaceContainer) {
                    Column(Modifier.padding(14.dp)) { Muted(label); Text(value, color = color, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold) }
                }
            }
        }
    }
}

/** A labelled drop-down. `options` are value to text. */
@Composable
fun Choice(label: String, value: String, options: List<Pair<String, String>>, modifier: Modifier = Modifier, error: String? = null, onChange: (String) -> Unit) {
    var open by remember { mutableStateOf(false) }
    val shown = options.firstOrNull { it.first == value }?.second ?: options.firstOrNull()?.second.orEmpty()
    Column(modifier) {
        Text(label, Modifier.clearAndSetSemantics {}, MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.labelMedium)
        Box {
            OutlinedButton({ open = true }, Modifier.fillMaxWidth().heightIn(min = 52.dp).semantics { contentDescription = "$label: $shown" }, shape = RoundedCornerShape(10.dp)) {
                Text(shown, Modifier.weight(1f), MaterialTheme.colorScheme.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text("▾")
            }
            DropdownMenu(open, { open = false }) {
                options.forEach { (key, text) -> DropdownMenuItem({ Text(text) }, { open = false; onChange(key) }) }
            }
        }
        if (error != null) Text(error, color = MaterialTheme.colorScheme.error, style = MaterialTheme.typography.bodySmall)
    }
}
@Composable fun Quiet(text: String, label: String = text, onClick: () -> Unit) = TextButton(onClick, Modifier.semantics { contentDescription = label }) { Text(text) }
