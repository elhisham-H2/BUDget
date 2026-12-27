package ca.sheridancollege.budget.ui

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.isSystemInDarkTheme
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
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.addPathNodes
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp

private val Light = lightColorScheme(
    primary = Color(0xFF6D28D9), onPrimary = Color.White, background = Color(0xFFF6F4FB), onBackground = Color(0xFF1B1530),
    surface = Color(0xFFF6F4FB), onSurface = Color(0xFF1B1530), surfaceVariant = Color(0xFFF0ECF9), onSurfaceVariant = Color(0xFF655D7C),
    surfaceContainer = Color.White, surfaceContainerHigh = Color.White, secondaryContainer = Color(0xFFE5DAFB), onSecondaryContainer = Color(0xFF4C1D95),
    outline = Color(0xFF8B82A3), outlineVariant = Color(0xFFDDD6EC), error = Color(0xFFB91C1C), tertiary = Color(0xFF15803D),
)
private val Dark = darkColorScheme(
    primary = Color(0xFFC4A5FD), onPrimary = Color(0xFF2D1258), background = Color(0xFF0D0916), onBackground = Color(0xFFF4F1FB),
    surface = Color(0xFF0D0916), onSurface = Color(0xFFF4F1FB), surfaceVariant = Color(0xFF231A36), onSurfaceVariant = Color(0xFFAAA0C4),
    surfaceContainer = Color(0xFF171124), surfaceContainerHigh = Color(0xFF231A36), secondaryContainer = Color(0xFF3B2368), onSecondaryContainer = Color(0xFFE9DDFF),
    outline = Color(0xFF7D7298), outlineVariant = Color(0xFF33284B), error = Color(0xFFFCA5A5), tertiary = Color(0xFF4ADE80),
)
@Composable fun isDark(theme: String) = theme == "dark" || (theme == "auto" && isSystemInDarkTheme())
@Composable fun BudgetTheme(dark: Boolean, content: @Composable () -> Unit) = MaterialTheme(if (dark) Dark else Light, content = content)

fun hex(color: String?) = Color(0xFF000000 or (color?.toLongOrNull(16) ?: 0x64748B))

private val ICONS = mapOf(
    "home" to "M3 11L12 4L21 11V20H15V14H9V20H3Z", "plan" to "M4 5H20V20H4ZM4 10H20M9 3V7M15 3V7", "activity" to "M4 6H20M4 12H20M4 18H14",
    "wallet" to "M3 7H21V19H3ZM3 11H21M16 15H18", "wealth" to "M4 18L10 12L14 16L20 7M15 7H20V12", "add" to "M12 5V19M5 12H19",
).mapValues { (name, path) ->
    ImageVector.Builder(name, 24.dp, 24.dp, 24f, 24f).addPath(
        addPathNodes(path), stroke = SolidColor(Color.Black), strokeLineWidth = 2f, strokeLineCap = StrokeCap.Round, strokeLineJoin = StrokeJoin.Round,
    ).build()
}
fun icon(name: String): ImageVector = ICONS.getValue(name)

@Composable
fun Panel(title: String?, action: (@Composable RowScope.() -> Unit)? = null, content: @Composable ColumnScope.() -> Unit) {
    Surface(Modifier.fillMaxWidth(), RoundedCornerShape(18.dp), MaterialTheme.colorScheme.surfaceContainer, border = BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant)) {
        Column(Modifier.padding(16.dp), Arrangement.spacedBy(4.dp)) {
            if (title != null) Row(Modifier.heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(title, Modifier.weight(1f).semantics { heading() }, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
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
fun Bar(value: Long, max: Long, label: String, color: Color = MaterialTheme.colorScheme.primary, warnOver: Boolean = true) {
    val part = if (max > 0) (value.toDouble() / max).coerceIn(0.0, 1.0).toFloat() else if (value > 0) 1f else 0f
    LinearProgressIndicator(
        progress = { part }, modifier = Modifier.fillMaxWidth().padding(vertical = 4.dp).height(6.dp).semantics { contentDescription = label },
        color = if (warnOver && value > max) MaterialTheme.colorScheme.error else color, trackColor = MaterialTheme.colorScheme.surfaceVariant,
    )
}
@Composable
fun Hero(label: String, amount: String, content: @Composable ColumnScope.() -> Unit = {}) {
    Column(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(22.dp)).background(Brush.linearGradient(listOf(Color(0xFF6D28D9), Color(0xFF2D1258)))).padding(22.dp),
        Arrangement.spacedBy(8.dp),
    ) {
        Text(label, color = Color.White)
        Text(amount, color = Color.White, style = MaterialTheme.typography.displaySmall, fontWeight = FontWeight.Bold)
        content()
    }
}
@Composable
fun Stats(vararg items: Triple<String, String, Color>) = Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
    items.toList().chunked(2).forEach { pair ->
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            pair.forEach { (label, value, color) ->
                Surface(Modifier.weight(1f), RoundedCornerShape(16.dp), MaterialTheme.colorScheme.surfaceContainer, border = BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant)) {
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
