package com.saabithjiffry.presentersync.remote.ui.overlay

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PathMeasure
import android.graphics.RectF
import android.graphics.Typeface
import android.view.View
import com.saabithjiffry.presentersync.remote.config.AppConstants
import com.saabithjiffry.presentersync.remote.config.RemoteConfig
import com.saabithjiffry.presentersync.remote.input.BubbleHoldStage
import com.saabithjiffry.presentersync.remote.network.ConnectionUiState
import kotlin.math.roundToInt

object FreezePillMetricsCalculator {
    const val STAGE1_AMBER_RING_ARGB: Int = 0xFFF59E0B.toInt()
    const val STAGE2_CYAN_RING_ARGB: Int = 0xFF38BDF8.toInt()
    const val PAIRED_FREEZE_WIDTH_DP: Float = 54f
    const val PAIRED_SCENE_WIDTH_DP: Float = 108f
    const val PAIRED_GAP_DP: Float = 6f
    const val STANDALONE_FREEZE_WIDTH_DP: Float = 68f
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
    private val bgPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.FILL }
    private val borderPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE }
    private val textPaint = Paint(
        Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG or Paint.LINEAR_TEXT_FLAG
    ).apply {
        typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        textAlign = Paint.Align.CENTER
    }
    private val ringPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeCap = Paint.Cap.ROUND
    }

    private val pillRect = RectF()
    private val holdPath = Path()
    private val holdSegmentPath = Path()
    private val holdMeasure = PathMeasure()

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
        val inset = if (paired) (3f * d).roundToInt() else (8f * d).roundToInt()
        return ((baseDp * sc * d).roundToInt() + inset * 2).coerceAtLeast(48)
    }

    fun computeTargetHeightPx(safeWidthPx: Int = maxContainerWidthPx): Int {
        val d = resources.displayMetrics.density.coerceAtLeast(0.5f)
        val sc = effScale(safeWidthPx)
        val inset = (8f * d).roundToInt()
        return ((FreezePillMetricsCalculator.FREEZE_BASE_HEIGHT_DP * sc * d).roundToInt() + inset * 2).coerceAtLeast(36)
    }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val bound = if (maxContainerWidthPx > 0) maxContainerWidthPx else resources.displayMetrics.widthPixels
        setMeasuredDimension(computeTargetWidthPx(bound), computeTargetHeightPx(bound))
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        val d = resources.displayMetrics.density.coerceAtLeast(0.5f)
        val sc = effScale()
        val padH = if (pairedWithScene) (3f * d) else (8f * d)
        val padV = 8f * d
        val left = padH
        val top = padV
        val right = (width - padH).coerceAtLeast(left + 12f)
        val bottom = (height - padV).coerceAtLeast(top + 12f)
        pillRect.set(left, top, right, bottom)
        val pillH = pillRect.height()
        val radius = if (config.sleekCorners) (10f * d * sc).coerceAtMost(pillH / 2f) else (pillH / 2f)

        val avail = connState.connected && connState.freezeFilterAvailable
        val isFrozen = avail && connState.freezeFilterEnabled
        val bgRgb = when {
            isFrozen -> Color.parseColor("#0284C7")
            avail -> Color.parseColor("#374151")
            else -> Color.parseColor("#1E293B")
        }
        val borderRgb = when {
            isFrozen -> Color.parseColor("#38BDF8")
            avail -> Color.parseColor("#4B5563")
            else -> Color.parseColor("#334155")
        }
        val textRgb = when {
            isFrozen -> Color.WHITE
            avail -> Color.parseColor("#E5E7EB")
            else -> Color.parseColor("#64748B")
        }
        val effAlpha = if (avail) currentAlpha else minOf(currentAlpha, 165)

        bgPaint.color = bgRgb
        bgPaint.alpha = effAlpha
        canvas.drawRoundRect(pillRect, radius, radius, bgPaint)

        borderPaint.color = borderRgb
        borderPaint.alpha = effAlpha
        borderPaint.strokeWidth = (1.5f * d).coerceAtLeast(1.5f)
        canvas.drawRoundRect(pillRect, radius, radius, borderPaint)

        val label = FreezePillMetricsCalculator.formatLabel(connState)
        textPaint.color = textRgb
        textPaint.alpha = effAlpha
        var textSz = (11f * d * sc).coerceIn(8f * d, 20f * d)
        textPaint.textSize = textSz
        val maxTextW = (pillRect.width() - 8f * d).coerceAtLeast(12f)
        val measured = textPaint.measureText(label)
        if (measured > maxTextW && measured > 0f) {
            textSz = (textSz * (maxTextW / measured)).coerceAtLeast(7.5f * d)
            textPaint.textSize = textSz
        }
        val fm = textPaint.fontMetrics
        val baselineY = pillRect.centerY() - (fm.ascent + fm.descent) / 2f
        canvas.drawText(label, pillRect.centerX(), baselineY, textPaint)

        if (avail && holdStage != BubbleHoldStage.IDLE && holdProgress > 0.01f) {
            ringPaint.color = if (holdStage == BubbleHoldStage.PROGRESS_VERY_LONG || holdStage == BubbleHoldStage.REACHED_VERY_LONG) {
                FreezePillMetricsCalculator.STAGE2_CYAN_RING_ARGB
            } else {
                FreezePillMetricsCalculator.STAGE1_AMBER_RING_ARGB
            }
            ringPaint.strokeWidth = (2.8f * d * sc).coerceIn(2.5f * d, 5.5f * d)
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
