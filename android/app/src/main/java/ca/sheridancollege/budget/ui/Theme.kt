@file:OptIn(ExperimentalTextApi::class)

package ca.sheridancollege.budget.ui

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
    /** The solid colour behind the big number on every page. White words always sit on it. */
    val hero = if (plain) grey(if (dark) 0f else .12f) else mix(Color.Black, deep, .82f)
    /** The circle behind Buddy & the hill he stands on. */
    val globe = mix(highlight, Color.White, .5f)
    val ground = if (plain) grey(if (dark) .085f else .2f) else mix(primary, Color.Black, .28f)
    val scheme = (if (dark) darkColorScheme() else lightColorScheme()).copy(
        primary = words, onPrimary = if (dark) mix(Color.Black, deep, .6f) else Color.White, background = back, onBackground = text, surface = back, onSurface = text,
        surfaceVariant = raised, onSurfaceVariant = muted, surfaceContainer = panel, surfaceContainerHigh = raised, surfaceContainerHighest = raised, surfaceContainerLow = panel,
        secondaryContainer = raised, onSecondaryContainer = text, outline = muted, outlineVariant = line,
        error = Color(if (dark) 0xFFFCA5A5 else 0xFFB91C1C), tertiary = Color(if (dark) 0xFF4ADE80 else 0xFF15803D),
    )
}
val LocalLook = staticCompositionLocalOf { Look(ACCENTS[0], true) }
val LocalIcon = staticCompositionLocalOf { "classic" }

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
fun BudgetTheme(accent: String, dark: Boolean, icon: String = "classic", content: @Composable () -> Unit) {
    val look = remember(accent, dark) { Look(accentOf(accent), dark) }
    CompositionLocalProvider(LocalLook provides look, LocalIcon provides icon) { MaterialTheme(look.scheme, typography = Type, content = content) }
}
/** One plain colour, so the numbers stand out. */
fun Modifier.backdrop(look: Look) = background(look.back)

/** The main button: the picked colour with white words, like the iPhone app. */
@Composable
fun Button(
    onClick: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true, colors: ButtonColors = ButtonDefaults.buttonColors(LocalLook.current.primary, Color.White),
    content: @Composable RowScope.() -> Unit,
) = androidx.compose.material3.Button(onClick, modifier, enabled, colors = colors, content = content)

private val LOGOS = mapOf(
    "classic" to R.drawable.logo_classic,
    "lavender" to R.drawable.logo_lavender,
    "violet" to R.drawable.logo_violet,
    "amethyst" to R.drawable.logo_amethyst,
    "orchid" to R.drawable.logo_orchid,
    "magenta" to R.drawable.logo_magenta,
    "bubblegum" to R.drawable.logo_bubblegum,
    "rose" to R.drawable.logo_rose,
    "cherry" to R.drawable.logo_cherry,
    "ruby" to R.drawable.logo_ruby,
    "burgundy" to R.drawable.logo_burgundy,
    "coral" to R.drawable.logo_coral,
    "peach" to R.drawable.logo_peach,
    "sunset" to R.drawable.logo_sunset,
    "orange" to R.drawable.logo_orange,
    "amber" to R.drawable.logo_amber,
    "gold" to R.drawable.logo_gold,
    "lemon" to R.drawable.logo_lemon,
    "lime" to R.drawable.logo_lime,
    "olive" to R.drawable.logo_olive,
    "emerald" to R.drawable.logo_emerald,
    "forest" to R.drawable.logo_forest,
    "mint" to R.drawable.logo_mint,
    "teal" to R.drawable.logo_teal,
    "turquoise" to R.drawable.logo_turquoise,
    "cyan" to R.drawable.logo_cyan,
    "sky" to R.drawable.logo_sky,
    "ocean" to R.drawable.logo_ocean,
    "sapphire" to R.drawable.logo_sapphire,
    "navy" to R.drawable.logo_navy,
    "midnight" to R.drawable.logo_midnight,
    "slate" to R.drawable.logo_slate,
    "bronze" to R.drawable.logo_bronze,
    "chocolate" to R.drawable.logo_chocolate,
    "cream" to R.drawable.logo_cream,
    "black" to R.drawable.logo_black,
    "white" to R.drawable.logo_white,
    "rainbow" to R.drawable.logo_rainbow,
    "cottoncandy" to R.drawable.logo_cottoncandy,
    "aurora" to R.drawable.logo_aurora,
    "newyear" to R.drawable.logo_newyear,
    "threekings" to R.drawable.logo_threekings,
    "lunarnewyear" to R.drawable.logo_lunarnewyear,
    "blackhistory" to R.drawable.logo_blackhistory,
    "valentines" to R.drawable.logo_valentines,
    "familyday" to R.drawable.logo_familyday,
    "carnival" to R.drawable.logo_carnival,
    "womensday" to R.drawable.logo_womensday,
    "holi" to R.drawable.logo_holi,
    "stpatricks" to R.drawable.logo_stpatricks,
    "nowruz" to R.drawable.logo_nowruz,
    "spring" to R.drawable.logo_spring,
    "ramadan" to R.drawable.logo_ramadan,
    "eid" to R.drawable.logo_eid,
    "eidaladha" to R.drawable.logo_eidaladha,
    "easter" to R.drawable.logo_easter,
    "passover" to R.drawable.logo_passover,
    "purim" to R.drawable.logo_purim,
    "cherryblossom" to R.drawable.logo_cherryblossom,
    "mahavir" to R.drawable.logo_mahavir,
    "vaisakhi" to R.drawable.logo_vaisakhi,
    "songkran" to R.drawable.logo_songkran,
    "earthday" to R.drawable.logo_earthday,
    "vesak" to R.drawable.logo_vesak,
    "mothersday" to R.drawable.logo_mothersday,
    "victoriaday" to R.drawable.logo_victoriaday,
    "fathersday" to R.drawable.logo_fathersday,
    "graduation" to R.drawable.logo_graduation,
    "juneteenth" to R.drawable.logo_juneteenth,
    "pride" to R.drawable.logo_pride,
    "summer" to R.drawable.logo_summer,
    "canadaday" to R.drawable.logo_canadaday,
    "independenceday" to R.drawable.logo_independenceday,
    "islamicnewyear" to R.drawable.logo_islamicnewyear,
    "mawlid" to R.drawable.logo_mawlid,
    "rakshabandhan" to R.drawable.logo_rakshabandhan,
    "onam" to R.drawable.logo_onam,
    "labourday" to R.drawable.logo_labourday,
    "backtoschool" to R.drawable.logo_backtoschool,
    "roshhashanah" to R.drawable.logo_roshhashanah,
    "midautumn" to R.drawable.logo_midautumn,
    "navratri" to R.drawable.logo_navratri,
    "autumn" to R.drawable.logo_autumn,
    "diwali" to R.drawable.logo_diwali,
    "thanksgiving" to R.drawable.logo_thanksgiving,
    "halloween" to R.drawable.logo_halloween,
    "dayofthedead" to R.drawable.logo_dayofthedead,
    "hanukkah" to R.drawable.logo_hanukkah,
    "winter" to R.drawable.logo_winter,
    "solstice" to R.drawable.logo_solstice,
    "christmas" to R.drawable.logo_christmas,
    "boxingday" to R.drawable.logo_boxingday,
    "kwanzaa" to R.drawable.logo_kwanzaa,
    "newyearseve" to R.drawable.logo_newyearseve,
    "birthday" to R.drawable.logo_birthday,
)
private val BUDDIES = mapOf(
    "classic" to R.drawable.buddy_classic,
    "lavender" to R.drawable.buddy_lavender,
    "violet" to R.drawable.buddy_violet,
    "amethyst" to R.drawable.buddy_amethyst,
    "orchid" to R.drawable.buddy_orchid,
    "magenta" to R.drawable.buddy_magenta,
    "bubblegum" to R.drawable.buddy_bubblegum,
    "rose" to R.drawable.buddy_rose,
    "cherry" to R.drawable.buddy_cherry,
    "ruby" to R.drawable.buddy_ruby,
    "burgundy" to R.drawable.buddy_burgundy,
    "coral" to R.drawable.buddy_coral,
    "peach" to R.drawable.buddy_peach,
    "sunset" to R.drawable.buddy_sunset,
    "orange" to R.drawable.buddy_orange,
    "amber" to R.drawable.buddy_amber,
    "gold" to R.drawable.buddy_gold,
    "lemon" to R.drawable.buddy_lemon,
    "lime" to R.drawable.buddy_lime,
    "olive" to R.drawable.buddy_olive,
    "emerald" to R.drawable.buddy_emerald,
    "forest" to R.drawable.buddy_forest,
    "mint" to R.drawable.buddy_mint,
    "teal" to R.drawable.buddy_teal,
    "turquoise" to R.drawable.buddy_turquoise,
    "cyan" to R.drawable.buddy_cyan,
    "sky" to R.drawable.buddy_sky,
    "ocean" to R.drawable.buddy_ocean,
    "sapphire" to R.drawable.buddy_sapphire,
    "navy" to R.drawable.buddy_navy,
    "midnight" to R.drawable.buddy_midnight,
    "slate" to R.drawable.buddy_slate,
    "bronze" to R.drawable.buddy_bronze,
    "chocolate" to R.drawable.buddy_chocolate,
    "cream" to R.drawable.buddy_cream,
    "black" to R.drawable.buddy_black,
    "white" to R.drawable.buddy_white,
    "rainbow" to R.drawable.buddy_rainbow,
    "cottoncandy" to R.drawable.buddy_cottoncandy,
    "aurora" to R.drawable.buddy_aurora,
    "newyear" to R.drawable.buddy_newyear,
    "threekings" to R.drawable.buddy_threekings,
    "lunarnewyear" to R.drawable.buddy_lunarnewyear,
    "blackhistory" to R.drawable.buddy_blackhistory,
    "valentines" to R.drawable.buddy_valentines,
    "familyday" to R.drawable.buddy_familyday,
    "carnival" to R.drawable.buddy_carnival,
    "womensday" to R.drawable.buddy_womensday,
    "holi" to R.drawable.buddy_holi,
    "stpatricks" to R.drawable.buddy_stpatricks,
    "nowruz" to R.drawable.buddy_nowruz,
    "spring" to R.drawable.buddy_spring,
    "ramadan" to R.drawable.buddy_ramadan,
    "eid" to R.drawable.buddy_eid,
    "eidaladha" to R.drawable.buddy_eidaladha,
    "easter" to R.drawable.buddy_easter,
    "passover" to R.drawable.buddy_passover,
    "purim" to R.drawable.buddy_purim,
    "cherryblossom" to R.drawable.buddy_cherryblossom,
    "mahavir" to R.drawable.buddy_mahavir,
    "vaisakhi" to R.drawable.buddy_vaisakhi,
    "songkran" to R.drawable.buddy_songkran,
    "earthday" to R.drawable.buddy_earthday,
    "vesak" to R.drawable.buddy_vesak,
    "mothersday" to R.drawable.buddy_mothersday,
    "victoriaday" to R.drawable.buddy_victoriaday,
    "fathersday" to R.drawable.buddy_fathersday,
    "graduation" to R.drawable.buddy_graduation,
    "juneteenth" to R.drawable.buddy_juneteenth,
    "pride" to R.drawable.buddy_pride,
    "summer" to R.drawable.buddy_summer,
    "canadaday" to R.drawable.buddy_canadaday,
    "independenceday" to R.drawable.buddy_independenceday,
    "islamicnewyear" to R.drawable.buddy_islamicnewyear,
    "mawlid" to R.drawable.buddy_mawlid,
    "rakshabandhan" to R.drawable.buddy_rakshabandhan,
    "onam" to R.drawable.buddy_onam,
    "labourday" to R.drawable.buddy_labourday,
    "backtoschool" to R.drawable.buddy_backtoschool,
    "roshhashanah" to R.drawable.buddy_roshhashanah,
    "midautumn" to R.drawable.buddy_midautumn,
    "navratri" to R.drawable.buddy_navratri,
    "autumn" to R.drawable.buddy_autumn,
    "diwali" to R.drawable.buddy_diwali,
    "thanksgiving" to R.drawable.buddy_thanksgiving,
    "halloween" to R.drawable.buddy_halloween,
    "dayofthedead" to R.drawable.buddy_dayofthedead,
    "hanukkah" to R.drawable.buddy_hanukkah,
    "winter" to R.drawable.buddy_winter,
    "solstice" to R.drawable.buddy_solstice,
    "christmas" to R.drawable.buddy_christmas,
    "boxingday" to R.drawable.buddy_boxingday,
    "kwanzaa" to R.drawable.buddy_kwanzaa,
    "newyearseve" to R.drawable.buddy_newyearseve,
    "birthday" to R.drawable.buddy_birthday,
)
fun logo(icon: String) = LOGOS[icon] ?: R.drawable.logo_classic
@Composable
fun Logo(icon: String, size: Int, modifier: Modifier = Modifier) = Image(painterResource(logo(icon)), null, modifier.size(size.dp).clip(RoundedCornerShape((size * .26f).dp)))
/** Buddy without his face, in the colour or holiday outfit of the picked icon. Scene.kt draws the face. */
fun buddyPicture(icon: String) = BUDDIES[icon] ?: R.drawable.buddy_classic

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
