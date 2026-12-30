package ca.sheridancollege.budget.ui

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.keyframes
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.res.painterResource
import ca.sheridancollege.budget.core.Place

enum class Mood { SMILE, HAPPY, WORRIED, ASLEEP }

val Place.tint: Color get() = when (this) {
    Place.MONEY, Place.RECEIPT -> Color(0xFFFF9E40)
    Place.SLOW -> Color(0xFFA88CF5)
    Place.BILL -> Color(0xFFB899FF)
    Place.NIGHT, Place.WALLET -> Color(0xFF7878FF)
    Place.PLAN -> Color(0xFFA8DBFF)
    Place.GROW, Place.CAR -> Color(0xFF8CF0B0)
    Place.PRAYER -> Color(0xFFFF8A4D)
}
val Place.mood: Mood get() = when (this) { Place.SLOW -> Mood.WORRIED; Place.NIGHT -> Mood.ASLEEP; Place.GROW -> Mood.HAPPY; else -> Mood.SMILE }

/** One flat shape in the drawing's own 390 x 440 space. A width of 0 means it's filled in. */
private class Shape(data: String, val color: Color, val width: Float = 0f) { val path: Path = PathParser().parsePathString(data).toPath() }

private fun shapes(place: Place): List<Shape> {
    val paper = "M34 176H152V432L132 416L113 432L93 416L73 432L54 416L34 432Z"
    val pale = Color(0xFFCCCCCC)
    fun dot(x: Int, y: Int) = "M${x - 9} ${y}A9 9 0 1 1 ${x + 9} ${y}A9 9 0 1 1 ${x - 9} ${y}Z"
    return when (place) {
        Place.BILL -> listOf(Shape(paper, Color.White), Shape("M56 212H128M56 244H128M56 276H104", pale, 10f), Shape("M66 338L86 360L122 316", Color(0xFF2EAD66), 14f))
        Place.RECEIPT -> listOf(Shape(paper, Color.White), Shape("M56 212H128M56 244H128M56 276H128M56 308H96", pale, 10f), Shape("M56 360H128", Place.RECEIPT.tint, 16f))
        Place.PLAN -> listOf(
            Shape("M46 212H150Q166 212 166 228V402Q166 418 150 418H46Q30 418 30 402V228Q30 212 46 212Z", Color.White),
            Shape("M46 212H150Q166 212 166 228V258H30V228Q30 212 46 212Z", Color(0xFFFF5C8F)), Shape("M66 200V224M130 200V224", Color(0xFF4D4D4D), 9f),
        ) + (0 until 9).map { Shape(dot(66 + it % 3 * 32, 292 + it / 3 * 34), if (it < 5) Place.GROW.tint else Color(0xFFD6D6D6)) }
        Place.WALLET -> listOf(
            Shape("M20 236L154 200Q168 197 172 210L190 278Q193 292 180 296L46 332Q32 335 28 322L10 254Q7 240 20 236Z", Place.GROW.tint),
            Shape("M26 300H166Q182 300 182 316V398Q182 414 166 414H26Q10 414 10 398V316Q10 300 26 300Z", Color.White),
            Shape("M10 324H182V346H10Z", Color(0xFF292929)), Shape("M28 376H84V390H28Z", pale),
        )
        Place.GROW -> listOf(
            Shape("M44 430C44 380 40 350 46 300M346 430C346 390 350 370 344 336", Color(0xFF2EA869), 10f),
            Shape(
                "M45 360C12 358 -6 338 -10 310C22 306 44 326 45 360ZM46 330C78 328 98 306 100 276C66 274 46 296 46 330ZM46 304C28 290 26 266 36 246C56 260 58 286 46 304Z" +
                    "M346 400C314 398 296 380 292 354C322 350 344 370 346 400ZM346 372C376 370 396 350 398 324C366 322 346 342 346 372ZM344 340C330 326 328 306 338 288C354 302 356 324 344 340Z",
                Color(0xFF5CD18C),
            ),
        )
        Place.CAR -> listOf(
            Shape("M56 180H124Q146 180 146 202V430H34V202Q34 180 56 180Z", Color.White),
            Shape("M64 202H116Q128 202 128 214V256Q128 268 116 268H64Q52 268 52 256V214Q52 202 64 202Z", Color(0xFF1C1C1C)),
            Shape("M146 240H164Q176 240 176 254V350Q176 366 190 366", pale, 9f), Shape("M24 408H156V434H24Z", pale),
            Shape("M90 296C72 320 66 332 66 344Q66 368 90 368Q114 368 114 344C114 332 108 320 90 296Z", Place.MONEY.tint),
        )
        Place.NIGHT -> listOf(Shape("M34 322Q195 274 356 322V404Q356 432 328 432H62Q34 432 34 404Z", Color(0xFF333354)), Shape("M34 322Q195 274 356 322V368Q195 320 34 368Z", Color.White.copy(alpha = .16f)))
        else -> emptyList()
    }
}
private val pillow = Shape("M104 180H286Q338 180 338 232V360H52V232Q52 180 104 180Z", Color.White)

/** A mosque at sunset, kept inside the circle. */
private val mosque = listOf(
    Shape("M150 460V280H176C176 200 226 170 262 126C298 170 348 200 348 280H374V460ZM258 128V96H266V128ZM86 460V160L108 112L130 160V460ZM76 200H140V216H76Z", Color(0xFF3B144F)),
    Shape("M236 460V370Q236 334 262 316Q288 334 288 370V460Z", Color(0xFFFFC46B)), Shape("M262 60A20 20 0 1 0 282 80A17 17 0 1 1 262 60Z", Color(0xFFFFF0C9)),
)
private val circle = Path().apply { addOval(Rect(35f, 52f, 355f, 372f)) }

private fun DrawScope.draw(shape: Shape) =
    if (shape.width == 0f) drawPath(shape.path, shape.color) else drawPath(shape.path, shape.color, style = Stroke(shape.width, cap = StrokeCap.Round, join = StrokeJoin.Round))

/** Buddy's face is drawn here, so he can smile, worry, blink or sleep in every colour & outfit. */
private fun DrawScope.face(mood: Mood, light: Boolean, blink: Boolean) {
    val ink = if (light) Color(0xFFF7F7F7) else Color(0xFF0A0A0D)
    fun line(data: String, width: Float) = draw(Shape(data, ink, width))
    fun eyes() = listOf(-52f, 52f).forEach { x ->
        if (blink) line("M${x - 25} -18Q$x -12 ${x + 25} -18", 15f) else {
            drawRoundRect(ink, Offset(x - 25, -58f), Size(50f, 80f), CornerRadius(25f))
            drawCircle(if (light) Color(0xFF1A1A1A) else Color.White, 11f, Offset(x + 8, -37f))
        }
    }
    when (mood) {
        Mood.SMILE -> { eyes(); line("M-36 34Q0 68 36 34", 17f) }
        Mood.HAPPY -> { line("M-79 -14Q-52 -52 -25 -14M25 -14Q52 -52 79 -14", 18f); draw(Shape("M-34 20H34Q30 62 0 62Q-30 62 -34 20Z", ink)) }
        Mood.WORRIED -> { eyes(); line("M-84 -76L-38 -96M84 -76L38 -96M-26 52Q0 32 26 52", 15f) }
        Mood.ASLEEP -> { line("M-80 -28Q-52 6 -24 -28M24 -28Q52 6 80 -28", 18f); drawOval(ink, Offset(-13f, 27f), Size(26f, 30f)) }
    }
}
/** Buddy, `height` units tall, with his top left corner at `at`. */
private fun DrawScope.buddy(picture: Painter, at: Offset, height: Float, mood: Mood, light: Boolean, breath: Float, blink: Boolean) {
    val size = Size(height * 336 / 576, height)
    withTransform({
        rotate(-.6f + 2.2f * breath, Offset(at.x + size.width / 2, at.y + height))
        scale(1f, 1f + .018f * breath, Offset(at.x + size.width / 2, at.y + height))
        translate(at.x, at.y)
    }) {
        with(picture) { draw(size) }
        withTransform({ translate(size.width * .4859f, height * .59f); val unit = size.width * .9f / 560; scale(unit, unit, Offset.Zero) }) { face(mood, light, blink) }
    }
}

/** How far through a breath he is, & if his eyes are shut. Android turns this off with "Remove animations". */
@Composable
private fun life(): Pair<Float, Boolean> {
    val motion = rememberInfiniteTransition(label = "Buddy")
    val breath by motion.animateFloat(0f, 1f, infiniteRepeatable(tween(1700), RepeatMode.Reverse), label = "breath")
    val eyes by motion.animateFloat(0f, 0f, infiniteRepeatable(keyframes { durationMillis = 4600; 0f at 0 using LinearEasing; 0f at 4400 using LinearEasing; 1f at 4450 using LinearEasing; 1f at 4560 using LinearEasing }), label = "blink")
    return breath to (eyes > .5f)
}

@Composable
fun LivingBuddy(modifier: Modifier = Modifier, mood: Mood = Mood.SMILE) {
    val picture = painterResource(buddyPicture(LocalIcon.current))
    val light = LocalIcon.current == "white"
    val (breath, blink) = life()
    Canvas(modifier.aspectRatio(336f / 576)) {
        val unit = size.height / 576
        withTransform({ scale(unit, unit, Offset.Zero) }) { buddy(picture, Offset.Zero, 576f, mood, light, breath, blink) }
    }
}

/** Buddy in his circle, with whatever the page is about. */
@Composable
fun Scene(place: Place, modifier: Modifier = Modifier) {
    val picture = painterResource(buddyPicture(LocalIcon.current))
    val light = LocalIcon.current == "white"
    val look = LocalLook.current
    val front = remember(place) { shapes(place) }
    val (breath, blink) = life()
    val globe = if (look.plain) place.tint else look.globe
    Canvas(modifier.aspectRatio(390f / 440)) {
        val unit = size.width / 390
        withTransform({ scale(unit, unit, Offset.Zero) }) {
            drawCircle(globe, 160f, Offset(195f, 212f))
            if (place == Place.PRAYER) clipPath(circle) { mosque.forEach { draw(it) } }
            drawOval(look.ground, Offset(-405f, 410f), Size(1200f, 500f))
            if (place == Place.NIGHT) draw(pillow)
            val (at, height) = when (place) {
                Place.NIGHT -> Offset(98f, 66f) to 330f
                Place.PRAYER -> Offset(6f, 236f) to 190f
                Place.BILL, Place.PLAN, Place.RECEIPT, Place.WALLET, Place.CAR -> Offset(156f, 60f) to 370f
                else -> Offset(84f, 56f) to 380f
            }
            buddy(picture, at, height, place.mood, light, breath, blink)
            front.forEach { draw(it) }
        }
    }
}
