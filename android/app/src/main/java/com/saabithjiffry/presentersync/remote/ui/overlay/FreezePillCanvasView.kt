package com.saabithjiffry.presentersync.remote.ui.overlay

import android.content.Context
import android.content.res.Configuration
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PathMeasure
import android.graphics.RectF
import android.graphics.Typeface
import android.view.View
import com.saabithjiffry.presentersync.remote.config.AppConstants
import com.saabithjiffry.presentersync.remote.config.RemoteConfig
import com.saabithjiffry.presentersync.remote.config.ThemeMode
import com.saabithjiffry.presentersync.remote.input.BubbleHoldStage
import com.saabithjiffry.presentersync.remote.network.ConnectionUiState
import kotlin.math.roundToInt

object FreezePillMetricsCalculator {
    const val STAGE1_AMBER_RING_ARGB: Int = 0xFFF59E0B.toInt()
    const val STAGE2_CYAN_RING_ARGB: Int = 0xFF38BDF8.toInt()
    const val PAIRED_FREEZE_WIDTH_DP: Float = 54f
    const val PAIRED_SCENE_WIDTH_DP: Float = 108f
    const val PAIRED_GAP_DP: Float = 6f
    const val STANDALONE_FREEZE_WIDTH_DP: Float = 72f
    const val FREEZE_BASE_HEIGHT_DP: Float = 36f

    fun formatLabel(conn: ConnectionUiState): String {
        if (!conn.connected || !conn.freezeFilterAvailable) return "NO FRZ"
        return if (conn.freezeFilterEnabled) "FROZEN" else "FRZ"
    }

    fun computeEffectiveScale(requestedScale: Float, safeWidthPx: Int, density: Float): Float {
        val safeDensity = density.coerceAtLeast(0.5f)
        val maxAllowedW = (safeWidthPx * AppConstants.PILL_MAX_VIEWPORT_WIDTH_FRACTION).coerceAtLeast(80f)
        val safeReq = requestedScale.coerceIn(0.5f, 3.0f)
        val maxScaleByViewport = maxAllowedW / (168f * safeDensity)
        return minOf(safeReq, maxScaleByViewport).coerceIn(0.65f, 3.0f)
    }
}

class FreezePillCanvasView(context: Context) : View(context) {
    private val haloPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.FILL }
    private val bgPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.FILL }
    private val specularRimPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE }
    private val borderPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE }
    private val iconPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeCap = Paint.Cap.ROUND
        strokeJoin = Paint.Join.ROUND
    }
    private val textPaint = Paint(
        Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG or Paint.LINEAR_TEXT_FLAG
    ).apply {
        typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        letterSpacing = MicPillMetricsCalculator.TEXT_LETTER_SPACING
        textAlign = Paint.Align.LEFT
    }
    private val ringPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeCap = Paint.Cap.ROUND
    }

    private val pillRect = RectF()
    private val specularRect = RectF()
    private val haloRect = RectF()
    private val holdPath = Path()
    private val holdSegmentPath = Path()
    private val holdMeasure = PathMeasure()

    private var cachedFillShader: LinearGradient? = null
    private var cachedFillColor: Int = 0
    private var cachedFillTop: Float = Float.NaN
    private var cachedFillBottom: Float = Float.NaN
    private var cachedSpecShader: LinearGradient? = null
    private var cachedSpecTop: Float = Float.NaN
    private var cachedSpecBottom: Float = Float.NaN

    private var config: RemoteConfig = RemoteConfig()
    private var connState: ConnectionUiState = ConnectionUiState()
    private var currentAlpha: Int = AppConstants.OPACITY_FROSTED
    private var maxContainerWidthPx: Int = 0
    private var pairedWithScene: Boolean = false
    private var holdStage: BubbleHoldStage = BubbleHoldStage.IDLE
    private var holdProgress: Float = 0f

    fun updateRenderState(
        cfg: RemoteConfig,
        conn: ConnectionUiState,
        alpha: Int = cfg.opacityLevel,
        maxContainerWidthPx: Int = this.maxContainerWidthPx,
        pairedWithScene: Boolean = this.pairedWithScene
    ) {
        val layoutChanged = config.indicatorScale != cfg.indicatorScale ||
            this.maxContainerWidthPx != maxContainerWidthPx ||
            this.pairedWithScene != pairedWithScene
        config = cfg
        connState = conn
        currentAlpha = alpha.coerceIn(0, 255)
        this.maxContainerWidthPx = maxContainerWidthPx
        this.pairedWithScene = pairedWithScene
        if (layoutChanged) {
            requestLayout()
        }
        invalidate()
    }

    fun setHoldVisualState(stage: BubbleHoldStage, progressFraction: Float) {
        val clamped = progressFraction.coerceIn(0f, 1f)
        if (holdStage == stage && kotlin.math.abs(holdProgress - clamped) < 0.01f) return
        holdStage = stage
        holdProgress = clamped
        invalidate()
    }

    private fun effScale(safeWidthPx: Int = maxContainerWidthPx): Float {
        val bound = if (safeWidthPx > 0) safeWidthPx else resources.displayMetrics.widthPixels
        return FreezePillMetricsCalculator.computeEffectiveScale(
            requestedScale = config.indicatorScale,
            safeWidthPx = bound,
            density = resources.displayMetrics.density
        )
    }

    fun computeTargetWidthPx(safeWidthPx: Int = maxContainerWidthPx, paired: Boolean = pairedWithScene): Int {
        val d = resources.displayMetrics.density.coerceAtLeast(0.5f)
        val sc = effScale(safeWidthPx)
        val baseDp = if (paired) {
            FreezePillMetricsCalculator.PAIRED_FREEZE_WIDTH_DP
        } else {
            FreezePillMetricsCalculator.STANDALONE_FREEZE_WIDTH_DP
        }
        val safeInset = MicPillMetricsCalculator.computeSafeOuterInsetPx(sc, d)
        // When paired with [Scene], right edge sits flush against the 6dp topRowSpacerView (zero doubled inset)
        val horizInsetTotal = if (paired) safeInset.roundToInt() else (safeInset * 2f).roundToInt()
        return ((baseDp * sc * d).roundToInt() + horizInsetTotal).coerceAtLeast(48)
    }

    fun computeTargetHeightPx(safeWidthPx: Int = maxContainerWidthPx): Int {
        val d = resources.displayMetrics.density.coerceAtLeast(0.5f)
        val sc = effScale(safeWidthPx)
        val safeInset = MicPillMetricsCalculator.computeSafeOuterInsetPx(sc, d)
        return ((FreezePillMetricsCalculator.FREEZE_BASE_HEIGHT_DP * sc * d).roundToInt() + (safeInset * 2f).roundToInt()).coerceAtLeast(36)
    }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val bound = if (maxContainerWidthPx > 0) maxContainerWidthPx else resources.displayMetrics.widthPixels
        setMeasuredDimension(computeTargetWidthPx(bound), computeTargetHeightPx(bound))
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        val d = resources.displayMetrics.density.coerceAtLeast(0.5f)
        val sc = effScale()
        val safeInset = MicPillMetricsCalculator.computeSafeOuterInsetPx(sc, d)
        val padLeft = safeInset
        val padRight = if (pairedWithScene) 0f else safeInset
        val padVert = safeInset
        pillRect.set(
            padLeft,
            padVert,
            (width - padRight).coerceAtLeast(padLeft + 12f),
            (height - padVert).coerceAtLeast(padVert + 12f)
        )
        val pillH = pillRect.height()
        val radius = HudPillSurfaceHelper.computeCornerRadiusPx(pillH, config.effectiveCornerStyle(), sc, d)

        val isDark = when (config.themeMode) {
            ThemeMode.DARK -> true
            ThemeMode.LIGHT -> false
            ThemeMode.SYSTEM -> {
                val night = resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
                night != Configuration.UI_MODE_NIGHT_NO
            }
        }

        val avail = connState.connected && connState.freezeFilterAvailable
        val isFrozen = avail && connState.freezeFilterEnabled
        val bgRgb = when {
            isFrozen -> Color.parseColor("#0284C7")
            avail -> if (isDark) Color.parseColor("#18181B") else Color.parseColor("#F8FAFC")
            else -> if (isDark) Color.parseColor("#1E293B") else Color.parseColor("#E2E8F0")
        }
        val borderRgb = when {
            isFrozen -> Color.parseColor("#38BDF8")
            avail -> if (isDark) Color.parseColor("#3F3F46") else Color.parseColor("#CBD5E1")
            else -> if (isDark) Color.parseColor("#334155") else Color.parseColor("#CBD5E1")
        }
        val fgRgb = when {
            isFrozen -> Color.WHITE
            avail -> if (isDark) Color.parseColor("#F8FAFC") else Color.parseColor("#0F172A")
            else -> Color.parseColor("#64748B")
        }
        val effAlpha = if (avail) currentAlpha.coerceIn(32, 255) else minOf(currentAlpha, 180).coerceIn(32, 255)
        val alphaScale = effAlpha / 255f

        HudPillSurfaceHelper.drawElevationHalo(canvas, pillRect, radius, sc, d, alphaScale, haloPaint, haloRect)

        if (cachedFillShader == null || cachedFillColor != bgRgb || cachedFillTop != pillRect.top || cachedFillBottom != pillRect.bottom) {
            cachedFillShader = HudPillSurfaceHelper.buildTonalGradient(bgRgb, pillRect.top, pillRect.bottom)
            cachedFillColor = bgRgb
            cachedFillTop = pillRect.top
            cachedFillBottom = pillRect.bottom
        }
        bgPaint.color = bgRgb
        bgPaint.shader = cachedFillShader
        bgPaint.alpha = effAlpha
        canvas.drawRoundRect(pillRect, radius, radius, bgPaint)

        val strokeW = MicPillMetricsCalculator.computeOpticalStrokePx(sc, d)
        val specW = MicPillMetricsCalculator.computeSpecularRimStrokePx(d)
        val specInset = strokeW / 2f + specW / 2f
        specularRect.set(pillRect.left + specInset, pillRect.top + specInset, pillRect.right - specInset, pillRect.bottom - specInset)
        if (specularRect.width() > 2f && specularRect.height() > 2f) {
            if (cachedSpecShader == null || cachedSpecTop != specularRect.top || cachedSpecBottom != specularRect.bottom) {
                cachedSpecShader = HudPillSurfaceHelper.buildSpecularGradient(specularRect.top, specularRect.bottom)
                cachedSpecTop = specularRect.top
                cachedSpecBottom = specularRect.bottom
            }
            specularRimPaint.strokeWidth = specW
            specularRimPaint.shader = cachedSpecShader
            specularRimPaint.alpha = effAlpha
            val specCorner = (radius - specInset).coerceAtLeast(1f)
            canvas.drawRoundRect(specularRect, specCorner, specCorner, specularRimPaint)
        }

        borderPaint.color = borderRgb
        borderPaint.alpha = effAlpha
        borderPaint.strokeWidth = strokeW
        canvas.drawRoundRect(pillRect, radius, radius, borderPaint)

        // Crisp 6-branch Snowflake vector icon + auto-fit label centered as a cohesive unit
        val label = FreezePillMetricsCalculator.formatLabel(connState)
        val iconRadius = (5.2f * d * sc).coerceIn(4.0f * d, 10f * d)
        val iconDiam = iconRadius * 2f
        val iconGap = (4.0f * d * sc).coerceAtLeast(3f * d)
        val padH = (6.0f * d * sc).coerceAtLeast(5f * d)

        textPaint.color = fgRgb
        textPaint.alpha = effAlpha
        var textSz = (10.5f * d * sc).coerceIn(7.5f * d, 19f * d)
        textPaint.textSize = textSz
        val maxTextW = (pillRect.width() - padH * 2f - iconDiam - iconGap).coerceAtLeast(10f)
        var measured = textPaint.measureText(label)
        if (measured > maxTextW && measured > 0f) {
            textSz = (textSz * (maxTextW / measured)).coerceAtLeast(7.0f * d)
            textPaint.textSize = textSz
            measured = textPaint.measureText(label)
        }
        val groupW = iconDiam + iconGap + measured
        val groupLeft = (pillRect.left + (pillRect.width() - groupW) / 2f).coerceAtLeast(pillRect.left + padH)
        val iconCx = groupLeft + iconRadius
        val iconCy = pillRect.centerY()

        iconPaint.color = if (isFrozen) Color.WHITE else if (avail) Color.parseColor("#38BDF8") else fgRgb
        iconPaint.alpha = effAlpha
        iconPaint.strokeWidth = (1.35f * d * sc).coerceIn(1.1f * d, 2.6f * d)
        HudPillSurfaceHelper.drawSnowflakeVector(canvas, iconCx, iconCy, iconRadius, iconPaint)

        val fm = textPaint.fontMetrics
        val baselineY = pillRect.centerY() - (fm.ascent + fm.descent) / 2f
        canvas.drawText(label, groupLeft + iconDiam + iconGap, baselineY, textPaint)

        if (avail && holdStage != BubbleHoldStage.IDLE && holdProgress > 0.01f) {
            ringPaint.color = if (holdStage == BubbleHoldStage.PROGRESS_VERY_LONG || holdStage == BubbleHoldStage.REACHED_VERY_LONG) {
                FreezePillMetricsCalculator.STAGE2_CYAN_RING_ARGB
            } else {
                FreezePillMetricsCalculator.STAGE1_AMBER_RING_ARGB
            }
            ringPaint.strokeWidth = MicPillMetricsCalculator.computeHoldRingStrokePx(strokeW, d)
            holdPath.reset()
            holdPath.addRoundRect(pillRect, radius, radius, Path.Direction.CW)
            holdMeasure.setPath(holdPath, false)
            val len = holdMeasure.length
            if (len > 0f) {
                holdSegmentPath.reset()
                holdMeasure.getSegment(0f, len * holdProgress.coerceIn(0f, 1f), holdSegmentPath, true)
                canvas.drawPath(holdSegmentPath, ringPaint)
            }
        }
    }
}
