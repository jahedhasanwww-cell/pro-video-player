package com.example.provideoplayer.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathMeasure
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.example.provideoplayer.BuildConfig
import com.example.provideoplayer.R
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

@Composable
fun AnimatedSplashScreen(
    onSplashFinished: () -> Unit
) {
    // ৩টি নিয়ন রিবন স্ট্রোকের ধাপে ধাপে আঁকার প্রোগ্রেস
    val cyanStroke = remember { Animatable(0f) }
    val purpleStroke = remember { Animatable(0f) }
    val magentaStroke = remember { Animatable(0f) }

    // আসল লোগোতে স্মুথ ক্রসফেড ও বাউন্স
    val logoAlpha = remember { Animatable(0f) }
    val logoScale = remember { Animatable(0.84f) }
    val glowAlpha = remember { Animatable(0f) }
    val titleAlpha = remember { Animatable(0f) }
    val screenAlpha = remember { Animatable(1f) }

    LaunchedEffect(Unit) {
        // ধাপ ১: সায়ান, পার্পল ও ম্যাজেন্টা স্ট্রোক একে একে এঁকে উঠবে
        launch {
            glowAlpha.animateTo(0.85f, tween(900, easing = FastOutSlowInEasing))
        }
        cyanStroke.animateTo(1f, tween(340, easing = FastOutSlowInEasing))
        purpleStroke.animateTo(1f, tween(320, easing = FastOutSlowInEasing))
        magentaStroke.animateTo(1f, tween(340, easing = FastOutSlowInEasing))

        // ধাপ ২: ২ নাম্বার নিয়ন রিবন লোগো পপ-ইন ও টাইটেল ফেড-ইন
        launch {
            logoAlpha.animateTo(1f, tween(420, easing = FastOutSlowInEasing))
        }
        launch {
            logoScale.animateTo(
                targetValue = 1f,
                animationSpec = spring(
                    dampingRatio = Spring.DampingRatioMediumBouncy,
                    stiffness = Spring.StiffnessLow
                )
            )
        }
        launch {
            delay(120)
            titleAlpha.animateTo(1f, tween(420, easing = FastOutSlowInEasing))
        }

        // কিছুক্ষণ লোগো দেখিয়ে স্মুথলি মেইন প্লেয়ারে প্রবেশ
        delay(950)
        screenAlpha.animateTo(0f, tween(320, easing = FastOutSlowInEasing))
        onSplashFinished()
    }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .alpha(screenAlpha.value)
            .background(Color(0xFF1B1F22)),
        contentAlignment = Alignment.Center
    ) {
        // ব্যাকগ্রাউন্ড নিয়ন রেডিয়াল গ্লো
        Canvas(modifier = Modifier.size(320.dp)) {
            drawCircle(
                brush = Brush.radialGradient(
                    colors = listOf(
                        Color(0xFF00E5FF).copy(alpha = 0.22f * glowAlpha.value),
                        Color(0xFF9C27B0).copy(alpha = 0.18f * glowAlpha.value),
                        Color(0xFFFF00E5).copy(alpha = 0.12f * glowAlpha.value),
                        Color.Transparent
                    ),
                    center = center,
                    radius = size.minDimension / 2f
                )
            )
        }

        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.Center
        ) {
            Box(
                modifier = Modifier.size(180.dp),
                contentAlignment = Alignment.Center
            ) {
                // ধাপে ধাপে আঁকা ৩-স্ট্রোক নিয়ন রিবন প্লে ট্রায়াঙ্গেল
                val canvasFade = (1f - logoAlpha.value * 0.85f).coerceIn(0f, 1f)
                Canvas(
                    modifier = Modifier
                        .size(164.dp)
                        .alpha(canvasFade)
                ) {
                    val w = size.width
                    val h = size.height
                    val strokeW = w * 0.085f

                    val topLeft = Offset(w * 0.24f, h * 0.16f)
                    val bottomLeft = Offset(w * 0.24f, h * 0.84f)
                    val midRight = Offset(w * 0.84f, h * 0.50f)

                    val innerTop = Offset(w * 0.36f, h * 0.30f)
                    val innerBottom = Offset(w * 0.36f, h * 0.70f)
                    val innerRight = Offset(w * 0.67f, h * 0.50f)

                    fun drawAnimatedPath(path: Path, progress: Float, brush: Brush) {
                        if (progress <= 0f) return
                        val measure = PathMeasure()
                        measure.setPath(path, false)
                        val segment = Path()
                        measure.getSegment(0f, measure.length * progress, segment, true)
                        drawPath(
                            path = segment,
                            brush = brush,
                            style = Stroke(
                                width = strokeW,
                                cap = StrokeCap.Round,
                                join = StrokeJoin.Round
                            )
                        )
                    }

                    // স্ট্রোক ১: সায়ান রিবন (বাম থেকে উপরের কোণ হয়ে ডানে)
                    val path1 = Path().apply {
                        moveTo(bottomLeft.x, bottomLeft.y)
                        lineTo(topLeft.x, topLeft.y)
                        lineTo(midRight.x, midRight.y)
                    }
                    drawAnimatedPath(
                        path = path1,
                        progress = cyanStroke.value,
                        brush = Brush.linearGradient(
                            colors = listOf(Color(0xFF00F0FF), Color(0xFF3A7BFF), Color(0xFF7B2FFF)),
                            start = topLeft,
                            end = midRight
                        )
                    )

                    // স্ট্রোক ২: ইলেকট্রিক পার্পল ইনার রিবন
                    val path2 = Path().apply {
                        moveTo(innerTop.x, innerTop.y)
                        lineTo(innerBottom.x, innerBottom.y)
                        lineTo(innerRight.x, innerRight.y)
                        lineTo(innerTop.x, innerTop.y)
                    }
                    drawAnimatedPath(
                        path = path2,
                        progress = purpleStroke.value,
                        brush = Brush.linearGradient(
                            colors = listOf(Color(0xFF6A1BFF), Color(0xFFB624FF)),
                            start = innerTop,
                            end = innerBottom
                        )
                    )

                    // স্ট্রোক ৩: নিয়ন ম্যাজেন্টা রিবন (ডান থেকে নিচের কোণ হয়ে বামে)
                    val path3 = Path().apply {
                        moveTo(midRight.x, midRight.y)
                        lineTo(bottomLeft.x, bottomLeft.y)
                        lineTo(innerTop.x, innerTop.y)
                    }
                    drawAnimatedPath(
                        path = path3,
                        progress = magentaStroke.value,
                        brush = Brush.linearGradient(
                            colors = listOf(Color(0xFFFF00E5), Color(0xFFB026FF), Color(0xFF00E5FF)),
                            start = midRight,
                            end = bottomLeft
                        )
                    )
                }

                // আসল ২ নাম্বার নিয়ন রিবন লোগো
                Image(
                    painter = painterResource(id = R.drawable.logo_neon_ribbon),
                    contentDescription = "Pro Video Player Logo",
                    contentScale = ContentScale.Crop,
                    modifier = Modifier
                        .size(168.dp)
                        .scale(logoScale.value)
                        .alpha(logoAlpha.value)
                        .clip(RoundedCornerShape(36.dp))
                )
            }

            Spacer(modifier = Modifier.height(22.dp))

            Text(
                text = "PRO VIDEO PLAYER",
                modifier = Modifier.alpha(titleAlpha.value),
                style = TextStyle(
                    fontSize = 22.sp,
                    fontWeight = FontWeight.ExtraBold,
                    letterSpacing = 2.sp,
                    brush = Brush.horizontalGradient(
                        colors = listOf(
                            Color(0xFF00F0FF),
                            Color(0xFFA855F7),
                            Color(0xFFFF00E5)
                        )
                    )
                )
            )

            Spacer(modifier = Modifier.height(6.dp))

            Text(
                text = "Media3 • HLS • DASH • DRM • v${BuildConfig.VERSION_NAME}",
                modifier = Modifier.alpha(titleAlpha.value * 0.78f),
                style = MaterialTheme.typography.labelMedium,
                color = Color(0xFFB0B8C4)
            )
        }
    }
}
