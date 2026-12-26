package com.saabithjiffry.presentersync.remote.ui.overlay

import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Shader
import com.saabithjiffry.presentersync.remote.config.AppConstants
import com.saabithjiffry.presentersync.remote.config.HudCornerStyle
import kotlin.math.cos
import kotlin.math.roundToInt
import kotlin.math.sin

data class TopRowPillMetricsDp(
    val visible: Boolean,
    val showFreeze: Boolean,
    val showScene: Boolean,
    val freezeWidthDp: Float,
    val sceneWidthDp: Float,
    val gapDp: Float,
    val totalInnerWidthDp: Float
)

/**
 * Shared visual surface & geometry helper unifying [MicPillCanvasView],
 * [ScenePillCanvasView], and [FreezePillCanvasView] under one cohesive native HUD spec.
 */
object HudPillSurfaceHelper {
    /**
     * Exact 3-level corner-radius parity across Mute, Scene, and Freeze HUD pills:
     * PILL -> full capsule (pillH / 2), ROUNDED -> ~8dp (capped proportionally), CRISP -> ~3.75dp subtle micro-curve.
     */
    fun computeCornerRadiusPx(
        pillHeightPx: Float,
        cornerStyle: HudCornerStyle,
        effectiveScale: Float,
        density: Float
    ): Float {
        val halfH = (pillHeightPx / 2f).coerceAtLeast(1f)
        val safeDensity = density.coerceAtLeast(0.5f)
        val safeScale = effectiveScale.coerceAtLeast(0.25f)
        return when (cornerStyle) {
            HudCornerStyle.PILL -> halfH
            HudCornerStyle.CRISP -> minOf(
                AppConstants.CORNER_RADIUS_CRISP * safeScale * safeDensity,
                pillHeightPx * 0.105f,
                halfH
            ).coerceAtLeast(1f)
            HudCornerStyle.ROUNDED -> minOf(
                AppConstants.CORNER_RADIUS_DEFAULT * safeScale * safeDensity,
                pillHeightPx * 0.23f,
                halfH
            ).coerceAtLeast(1f)
        }
    }

    /**
     * Legacy Boolean overload delegating to [HudCornerStyle.PILL] / [HudCornerStyle.ROUNDED].
     */
    fun computeCornerRadiusPx(
        pillHeightPx: Float,
        sleekCorners: Boolean,
        effectiveScale: Float,
        density: Float
    ): Float = computeCornerRadiusPx(
        pillHeightPx = pillHeightPx,
        cornerStyle = if (sleekCorners) HudCornerStyle.PILL else HudCornerStyle.ROUNDED,
        effectiveScale = effectiveScale,
        density = density
    )

    /**
     * Pure deterministic layout metrics for all 4 independent [showScene] x [showFreeze] states.
     */
    fun computeTopRowMetricsDp(showScene: Boolean, showFreeze: Boolean): TopRowPillMetricsDp {
        return when {
            showScene && showFreeze -> TopRowPillMetricsDp(
                visible = true,
                showFreeze = true,
                showScene = true,
                freezeWidthDp = FreezePillMetricsCalculator.PAIRED_FREEZE_WIDTH_DP,
                sceneWidthDp = FreezePillMetricsCalculator.PAIRED_SCENE_WIDTH_DP,
                gapDp = FreezePillMetricsCalculator.PAIRED_GAP_DP,
                totalInnerWidthDp = FreezePillMetricsCalculator.PAIRED_FREEZE_WIDTH_DP +
                    FreezePillMetricsCalculator.PAIRED_GAP_DP +
                    FreezePillMetricsCalculator.PAIRED_SCENE_WIDTH_DP
            )
            showScene -> TopRowPillMetricsDp(
                visible = true,
                showFreeze = false,
                showScene = true,
                freezeWidthDp = 0f,
                sceneWidthDp = ScenePillMetricsCalculator.SCENE_BASE_WIDTH_DP,
                gapDp = 0f,
                totalInnerWidthDp = ScenePillMetricsCalculator.SCENE_BASE_WIDTH_DP
            )
            showFreeze -> TopRowPillMetricsDp(
                visible = true,
                showFreeze = true,
                showScene = false,
                freezeWidthDp = FreezePillMetricsCalculator.STANDALONE_FREEZE_WIDTH_DP,
                sceneWidthDp = 0f,
                gapDp = 0f,
                totalInnerWidthDp = FreezePillMetricsCalculator.STANDALONE_FREEZE_WIDTH_DP
            )
            else -> TopRowPillMetricsDp(
                visible = false,
                showFreeze = false,
                showScene = false,
                freezeWidthDp = 0f,
                sceneWidthDp = 0f,
                gapDp = 0f,
                totalInnerWidthDp = 0f
            )
        }
    }

    fun drawElevationHalo(
        canvas: Canvas,
        pillRect: RectF,
        cornerRadiusPx: Float,
        effectiveScale: Float,
        density: Float,
        alphaScale: Float,
        haloPaint: Paint,
        scratchRect: RectF
    ) {
        val (spread, offsetY) = MicPillMetricsCalculator.computeHaloMetricsPx(effectiveScale, density)
        val clampedScale = alphaScale.coerceIn(0f, 1f)
        val outerAlpha = (18f * clampedScale).roundToInt().coerceIn(0, 255)
        val innerAlpha = (32f * clampedScale).roundToInt().coerceIn(0, 255)
        if (outerAlpha > 0) {
            haloPaint.color = Color.argb(outerAlpha, 0, 0, 0)
            scratchRect.set(
                pillRect.left - spread * 0.7f,
                pillRect.top - spread * 0.35f + offsetY,
                pillRect.right + spread * 0.7f,
                pillRect.bottom + spread * 0.85f + offsetY
            )
            canvas.drawRoundRect(scratchRect, cornerRadiusPx + spread * 0.5f, cornerRadiusPx + spread * 0.5f, haloPaint)
        }
        if (innerAlpha > 0) {
            haloPaint.color = Color.argb(innerAlpha, 0, 0, 0)
            scratchRect.set(
                pillRect.left - spread * 0.3f,
                pillRect.top + offsetY * 0.5f,
                pillRect.right + spread * 0.3f,
                pillRect.bottom + spread * 0.35f + offsetY
            )
            canvas.drawRoundRect(scratchRect, cornerRadiusPx + spread * 0.25f, cornerRadiusPx + spread * 0.25f, haloPaint)
        }
    }

    fun buildTonalGradient(baseColor: Int, top: Float, bottom: Float): LinearGradient {
        val safeBottom = if (bottom > top + 0.5f) bottom else top + 1f
        return LinearGradient(
            0f, top, 0f, safeBottom,
            MicPillMetricsCalculator.computeTonalTopColor(baseColor),
            MicPillMetricsCalculator.computeTonalBottomColor(baseColor),
            Shader.TileMode.CLAMP
        )
    }

    fun buildSpecularGradient(top: Float, bottom: Float): LinearGradient {
        val safeBottom = if (bottom > top + 0.5f) bottom else top + 1f
        return LinearGradient(
            0f, top, 0f, safeBottom,
            intArrayOf(
                Color.argb(64, 255, 255, 255),
                Color.argb(14, 255, 255, 255),
                Color.argb(0, 255, 255, 255)
            ),
            floatArrayOf(0f, 0.45f, 1f),
            Shader.TileMode.CLAMP
        )
    }

    /**
     * Draws a crisp 6-branch vector Snowflake icon matching Windows Primary v10.4.1's Freeze pill.
     */
    fun drawSnowflakeVector(
        canvas: Canvas,
        cx: Float,
        cy: Float,
        radius: Float,
        paint: Paint
    ) {
        if (radius <= 1.5f) return
        val anglesDeg = floatArrayOf(0f, 60f, 120f)
        val branchDist = radius * 0.58f
        val barbLen = radius * 0.34f
        for (deg in anglesDeg) {
            val rad = Math.toRadians(deg.toDouble())
            val dx = (cos(rad) * radius).toFloat()
            val dy = (sin(rad) * radius).toFloat()
            canvas.drawLine(cx - dx, cy - dy, cx + dx, cy + dy, paint)
            for (dir in floatArrayOf(1f, -1f)) {
                val bx = cx + (cos(rad) * branchDist * dir).toFloat()
                val by = cy + (sin(rad) * branchDist * dir).toFloat()
                for (side in floatArrayOf(42f, -42f)) {
                    val bRad = Math.toRadians((deg + side).toDouble())
                    val ex = bx + (cos(bRad) * barbLen * dir).toFloat()
                    val ey = by + (sin(bRad) * barbLen * dir).toFloat()
                    canvas.drawLine(bx, by, ex, ey, paint)
                }
            }
        }
    }
}
