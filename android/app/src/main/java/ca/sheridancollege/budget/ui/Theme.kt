@file:OptIn(ExperimentalTextApi::class)

package ca.sheridancollege.budget.ui

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Image
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.background
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ButtonColors
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.ExperimentalTextApi
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontVariation
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import ca.sheridancollege.budget.AppModel
import ca.sheridancollege.budget.R
import ca.sheridancollege.budget.core.ACCENTS
import ca.sheridancollege.budget.core.Accent
import ca.sheridancollege.budget.core.ICON_CHOICES

/** The picked colour. The amounts match Theme.swift & theme.ts. See section 5B of shared/SPEC.md. */
class Look(accent: Accent, val dark: Boolean) {
    val plain = accent.only != null
    val primary = hex(accent.primary)
    val highlight = hex(accent.highlight)
    val deep = hex(accent.deep)
    private fun mix(a: Color, b: Color, t: Float) = Color(a.red + (b.red - a.red) * t, a.green + (b.green - a.green) * t, a.blue + (b.blue - a.blue) * t)
    private fun grey(x: Float) = Color(x, x, x)
    private fun tone(light: Float, darkBy: Float, lift: Float, plainLight: Float, plainDark: Float) =
        if (plain) grey(if (dark) plainDark else plainLight) else if (dark) mix(grey(lift), deep, darkBy) else mix(Color.White, primary, light)
    val back = tone(.07f, .06f, .003f, 1f, 0f)
    val panel = tone(0f, .2f, .01f, 1f, .07f)
    val raised = tone(.14f, .32f, .015f, .955f, .125f)
    val text = if (dark) Color.White else mix(Color.Black, deep, .4f)
    val muted = if (dark) mix(raised, Color.White, .62f) else mix(text, back, .36f)
    val line = if (dark) Color.White.copy(alpha = if (plain) .14f else .08f) else primary.copy(alpha = .14f)
    val words = if (dark) highlight else deep
    val edge = BorderStroke(1.dp, Brush.linearGradient(listOf(highlight.copy(alpha = .45f), primary.copy(alpha = .2f), line)))
    val card = Brush.linearGradient(listOf(deep, mix(Color.Black, deep, .42f), mix(Color.Black, deep, .11f)))
    val scheme = (if (dark) darkColorScheme() else lightColorScheme()).copy(
        primary = words, onPrimary = if (dark) mix(Color.Black, deep, .6f) else Color.White, background = back, onBackground = text, surface = back, onSurface = text,
        surfaceVariant = raised, onSurfaceVariant = muted, surfaceContainer = panel, surfaceContainerHigh = raised, surfaceContainerHighest = raised, surfaceContainerLow = panel,
        secondaryContainer = raised, onSecondaryContainer = text, outline = muted, outlineVariant = line,
        error = Color(if (dark) 0xFFFCA5A5 else 0xFFB91C1C), tertiary = Color(if (dark) 0xFF4ADE80 else 0xFF15803D),
    )
}
val LocalLook = staticCompositionLocalOf { Look(ACCENTS[0], true) }

private val Rounded = FontFamily(listOf(400, 500, 600, 700, 800).map { Font(R.font.nunito, FontWeight(it), variationSettings = FontVariation.Settings(FontVariation.weight(it))) })
private val Type = Typography().run {
    fun TextStyle.r() = copy(fontFamily = Rounded)
    Typography(
        displayLarge.r(), displayMedium.r(), displaySmall.r(), headlineLarge.r(), headlineMedium.r(), headlineSmall.r(), titleLarge.r(), titleMedium.r(), titleSmall.r(),
        bodyLarge.r(), bodyMedium.r(), bodySmall.r(), labelLarge.r(), labelMedium.r(), labelSmall.r(),
    )
}
fun accentOf(id: String) = ACCENTS.firstOrNull { it.id == id } ?: ACCENTS[0]
/** Plain Black is always dark & Plain White is always light. */
@Composable fun isDark(model: AppModel) = accentOf(model.accent).only?.let { it == "dark" } ?: (model.theme == "dark" || (model.theme == "auto" && isSystemInDarkTheme()))

@Composable
fun BudgetTheme(accent: String, dark: Boolean, content: @Composable () -> Unit) {
    val look = remember(accent, dark) { Look(accentOf(accent), dark) }
    CompositionLocalProvider(LocalLook provides look) { MaterialTheme(look.scheme, typography = Type, content = content) }
}
/** The soft glow behind every screen. */
fun Modifier.backdrop(look: Look) = background(look.back).drawBehind {
    if (look.plain) return@drawBehind
    drawRect(Brush.radialGradient(listOf(look.primary.copy(alpha = .18f), Color.Transparent), Offset(size.width, 0f), 460.dp.toPx()))
    drawRect(Brush.radialGradient(listOf(look.highlight.copy(alpha = .1f), Color.Transparent), Offset(0f, size.height), 400.dp.toPx()))
}

/** The main button: the picked colour with white words, like the iPhone app. */
@Composable
fun Button(
    onClick: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true, colors: ButtonColors = ButtonDefaults.buttonColors(LocalLook.current.primary, Color.White),
    content: @Composable RowScope.() -> Unit,
) = androidx.compose.material3.Button(onClick, modifier, enabled, colors = colors, content = content)

private val LOGOS = mapOf(
    "classic" to R.drawable.logo_classic,
    "amethyst" to R.drawable.logo_amethyst,
    "midnight" to R.drawable.logo_midnight,
    "emerald" to R.drawable.logo_emerald,
    "teal" to R.drawable.logo_teal,
    "ocean" to R.drawable.logo_ocean,
    "rose" to R.drawable.logo_rose,
    "ruby" to R.drawable.logo_ruby,
    "sunset" to R.drawable.logo_sunset,
    "gold" to R.drawable.logo_gold,
    "black" to R.drawable.logo_black,
    "white" to R.drawable.logo_white,
    "ramadan" to R.drawable.logo_ramadan,
    "eid" to R.drawable.logo_eid,
    "christmas" to R.drawable.logo_christmas,
    "easter" to R.drawable.logo_easter,
    "hanukkah" to R.drawable.logo_hanukkah,
    "roshhashanah" to R.drawable.logo_roshhashanah,
    "diwali" to R.drawable.logo_diwali,
    "holi" to R.drawable.logo_holi,
    "vaisakhi" to R.drawable.logo_vaisakhi,
    "vesak" to R.drawable.logo_vesak,
    "mahavir" to R.drawable.logo_mahavir,
    "nowruz" to R.drawable.logo_nowruz,
    "lunarnewyear" to R.drawable.logo_lunarnewyear,
    "solstice" to R.drawable.logo_solstice,
    "kwanzaa" to R.drawable.logo_kwanzaa,
    "newyear" to R.drawable.logo_newyear,
)
fun logo(icon: String) = LOGOS[icon] ?: R.drawable.logo_classic
@Composable
fun Logo(icon: String, size: Int, modifier: Modifier = Modifier) = Image(painterResource(logo(icon)), null, modifier.size(size.dp).clip(RoundedCornerShape((size * .26f).dp)).border(LocalLook.current.edge, RoundedCornerShape((size * .26f).dp)))

@Composable
fun LookPicker(model: AppModel) {
    val t = model::t
    fun name(en: String, ar: String) = if (model.arabic) ar else en
    val chosen = accentOf(model.accent)
    val ring = MaterialTheme.colorScheme.onSurface
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text("${t("colour")}: ${name(chosen.name, chosen.ar)}", fontWeight = FontWeight.SemiBold)
        FlowRow {
            ACCENTS.forEach { a ->
                val fill = when (a.id) { "plainBlack" -> listOf(Color.Black, Color.Black); "plainWhite" -> listOf(Color.White, Color.White); else -> listOf(hex(a.highlight), hex(a.primary)) }
                Box(
                    Modifier.size(50.dp).selectable(a.id == model.accent, role = Role.RadioButton) { model.changeAccent(a.id) }.semantics { contentDescription = name(a.name, a.ar) }
                        .border(2.dp, if (a.id == model.accent) ring else Color.Transparent, CircleShape).padding(6.dp).background(Brush.linearGradient(fill), CircleShape).border(1.dp, if (a.only != null) Color.Gray else Color.Transparent, CircleShape),
                )
            }
        }
        chosen.only?.let { Muted(t(if (it == "dark") "alwaysDark" else "alwaysLight")) }
        Text(t("appIcon"), Modifier.padding(top = 8.dp), fontWeight = FontWeight.SemiBold)
        for ((group, title) in listOf("colour" to "colours", "holiday" to "holidays")) {
            Muted(t(title))
            Row(Modifier.horizontalScroll(rememberScrollState()), Arrangement.spacedBy(8.dp)) {
                ICON_CHOICES.filter { it.group == group }.forEach { i ->
                    Column(Modifier.clip(RoundedCornerShape(16.dp)).selectable(i.id == model.icon, role = Role.RadioButton) { model.changeIcon(i.id) }.padding(4.dp), Arrangement.spacedBy(4.dp), Alignment.CenterHorizontally) {
                        Box(Modifier.border(2.5.dp, if (i.id == model.icon) MaterialTheme.colorScheme.primary else Color.Transparent, RoundedCornerShape(20.dp)).padding(5.dp)) { Logo(i.id, 58) }
                        Text(name(i.name, i.ar), style = MaterialTheme.typography.labelSmall)
                    }
                }
            }
        }
        Muted(t("iconHint"))
    }
}
