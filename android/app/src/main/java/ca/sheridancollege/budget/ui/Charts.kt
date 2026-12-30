package ca.sheridancollege.budget.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import ca.sheridancollege.budget.core.Kind
import ca.sheridancollege.budget.core.Place
import ca.sheridancollege.budget.core.soFar
import java.time.LocalDate
import java.time.format.TextStyle
import java.util.Locale

/** Each chart answers one question. The answer is the big text. The same charts as SummaryCharts.swift. */
@Composable
private fun ChartCard(question: String, answer: String, note: String?, content: @Composable ColumnScope.() -> Unit) =
    Surface(Modifier.fillMaxWidth(), RoundedCornerShape(36.dp), MaterialTheme.colorScheme.surfaceContainer) {
        Column(Modifier.padding(22.dp)) {
            Text(question, Modifier.semantics { heading() }, MaterialTheme.colorScheme.onSurfaceVariant, fontWeight = FontWeight.Bold)
            Text(answer, fontSize = 34.sp, lineHeight = 38.sp, letterSpacing = (-1).sp, fontWeight = FontWeight.ExtraBold)
            if (note != null) Muted(note)
            Spacer(Modifier.height(16.dp))
            content()
        }
    }

@Composable
fun MonthChart(b: Budget) {
    val s = b.summary
    val days = remember(s.cycle) { generateSequence(LocalDate.parse(s.cycle.start)) { it.plusDays(1) }.takeWhile { it < LocalDate.parse(s.cycle.end) }.map { it.toString() }.toList() }
    val points = remember(b.data, b.today) { soFar(b.data.live(Kind.TRANSACTIONS), days, b.today) }
    val now = points.lastOrNull() ?: 0L
    val end = maxOf(now + s.unpaidBills, now * days.size / maxOf(1, points.size))
    val over = s.budget in 1..<end
    val color = if (over) Place.MONEY.tint else MaterialTheme.colorScheme.tertiary
    val line = MaterialTheme.colorScheme.onSurfaceVariant
    val inside = MaterialTheme.colorScheme.surfaceContainer
    val plan = if (s.budget > 0) " ${b.t("yourPlanIs")} ${b.money(s.budget)}." else ""
    ChartCard(b.t("onTrack"), b.t(if (s.budget == 0L) "noPlan" else if (over) "notThisMonth" else "yesYouAre"), "${b.t("headingFor")} ${b.money(end)}.$plan") {
        Canvas(Modifier.fillMaxWidth().height(180.dp).semantics { contentDescription = "${b.t("spent")} ${b.money(now)}" }) {
            val edge = 10.dp.toPx()
            val top = maxOf(end, s.budget, 1L) * 1.16f
            fun x(i: Int) = edge + (size.width - 2 * edge) * i / maxOf(1, days.size - 1)
            fun y(v: Long) = size.height - edge - (size.height - 2 * edge) * (v / top)
            val path = Path().apply { points.forEachIndexed { i, v -> if (i == 0) moveTo(x(i), y(v)) else lineTo(x(i), y(v)) } }
            val last = x(maxOf(0, points.size - 1))
            val area = Path().apply { addPath(path); lineTo(last, size.height - edge); lineTo(edge, size.height - edge); close() }
            drawPath(area, color.copy(alpha = .2f))
            if (s.budget > 0) drawLine(line, Offset(edge, y(s.budget)), Offset(size.width - edge, y(s.budget)), 2.dp.toPx(), StrokeCap.Round, PathEffect.dashPathEffect(floatArrayOf(16f, 18f)))
            if (points.size < days.size) drawLine(color.copy(alpha = .7f), Offset(last, y(now)), Offset(size.width - edge, y(end)), 4.dp.toPx(), StrokeCap.Round, PathEffect.dashPathEffect(floatArrayOf(.1f, 10.dp.toPx())))
            drawPath(path, color, style = Stroke(6.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
            drawCircle(inside, 8.dp.toPx(), Offset(last, y(now)))
            drawCircle(color, 8.dp.toPx(), Offset(last, y(now)), style = Stroke(5.dp.toPx()))
        }
    }
}

@Composable
fun WeekChart(b: Budget) {
    var picked by remember { mutableStateOf(6) }
    val today = LocalDate.parse(b.today)
    val days = (0..6).map { today.plusDays(it - 6L) }
    val spent = remember(b.data, b.today) { val all = b.data.live(Kind.TRANSACTIONS).filter { it.s("type") == "expense" }; days.map { d -> all.filter { it.s("localDate") == d.toString() }.sumOf { it.n("amountMinor") } } }
    val most = maxOf(1L, spent.max())
    val locale = if (b.model.arabic) Locale("ar") else Locale.CANADA
    fun name(i: Int, style: TextStyle) = days[i].dayOfWeek.getDisplayName(style, locale)
    ChartCard(b.t("thisWeek"), b.money(spent[picked]), "${if (picked == 6) b.t("todayTitle") else name(picked, TextStyle.FULL)}. ${b.t("sevenDays")}: ${b.money(spent.sum())}") {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            days.indices.forEach { i ->
                val on = i == picked
                Column(
                    Modifier.weight(1f).clip(RoundedCornerShape(24.dp)).clickable { picked = i }.semantics { contentDescription = "${name(i, TextStyle.FULL)}: ${b.money(spent[i])}"; selected = on },
                    Arrangement.spacedBy(8.dp), Alignment.CenterHorizontally,
                ) {
                    Box(Modifier.fillMaxWidth().height(160.dp).background(MaterialTheme.colorScheme.surfaceVariant, RoundedCornerShape(50)), Alignment.BottomCenter) {
                        val part = if (spent[i] == 0L) .07f else maxOf(.22f, spent[i].toFloat() / most)
                        Box(Modifier.fillMaxWidth().fillMaxHeight(part).background(if (on) Color(0xFFFFC93D) else MaterialTheme.colorScheme.onSurface.copy(alpha = .32f), RoundedCornerShape(50)))
                    }
                    Text(name(i, TextStyle.NARROW), color = if (on) Color.Unspecified else MaterialTheme.colorScheme.onSurfaceVariant, fontWeight = FontWeight.ExtraBold)
                }
            }
        }
    }
}

private data class Slice(val name: String, val amount: Long, val color: Color)

@Composable
fun WhereChart(b: Budget) {
    var picked by remember { mutableStateOf<String?>(null) }
    val all = b.data.live(Kind.CATEGORIES).map { Slice(it.s("name").orEmpty(), b.summary.spentByCategory[it.id] ?: 0, hex(it.s("color"))) }.filter { it.amount > 0 }.sortedByDescending { it.amount }
    if (all.isEmpty()) return
    val slices = if (all.size > 6) all.take(5) + Slice(b.t("everythingElse"), all.drop(5).sumOf { it.amount }, Color(0xFF8A8A92)) else all
    val total = slices.sumOf { it.amount }
    val chosen = slices.firstOrNull { it.name == picked }
    ChartCard(b.t(if (chosen == null) "mostWentTo" else "youSpent"), chosen?.let { b.money(it.amount) } ?: slices[0].name, chosen?.name ?: b.money(slices[0].amount)) {
        Box(Modifier.fillMaxWidth(), Alignment.Center) {
            Canvas(Modifier.size(230.dp)) {
                val width = 38.dp.toPx()
                var start = -90f
                slices.forEach {
                    val sweep = 360f * it.amount / total
                    drawArc(it.color.copy(alpha = if (chosen == null || it == chosen) 1f else .35f), start, maxOf(1f, sweep - if (slices.size > 1) 2.5f else 0f), false, Offset(width / 2, width / 2), Size(size.width - width, size.height - width), style = Stroke(width))
                    start += sweep
                }
            }
            LivingBuddy(Modifier.height(116.dp))
        }
        Spacer(Modifier.height(12.dp))
        slices.forEach {
            Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).clickable { picked = if (picked == it.name) null else it.name }.heightIn(min = 48.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                Box(Modifier.size(18.dp).background(it.color, CircleShape))
                Text(it.name, Modifier.weight(1f), fontWeight = FontWeight.Bold, maxLines = 1)
                Muted("${(it.amount * 100 + total / 2) / total}%")
                Text(b.money(it.amount), fontWeight = FontWeight.ExtraBold)
            }
        }
    }
}
