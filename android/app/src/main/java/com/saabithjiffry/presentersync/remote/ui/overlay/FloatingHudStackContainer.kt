package com.saabithjiffry.presentersync.remote.ui.overlay

import android.content.Context
import android.view.Gravity
import android.view.View
import android.widget.LinearLayout
import kotlin.math.roundToInt

data class FloatingHudStackGeometry(
    val totalWidthPx: Int,
    val totalHeightPx: Int,
    val sceneAboveMic: Boolean,
    val gapPx: Int,
    val micOffsetX: Int,
    val micOffsetY: Int,
    val sceneOffsetX: Int,
    val sceneOffsetY: Int,
    val x: Int,
    val y: Int
)

object FloatingHudStackLayout {
    const val DEFAULT_GAP_DP = 6f
    const val TOP_FLIP_FRACTION = 0.18f

    fun computeLayout(
        micW: Int,
        micH: Int,
        sceneW: Int,
        sceneH: Int,
        showScene: Boolean,
        gapPx: Int,
        bounds: SafeRectPx,
        anchorX: Int,
        anchorY: Int
    ): FloatingHudStackGeometry {
        val safeGap = if (showScene) gapPx.coerceAtLeast(0) else 0
        val totalW = if (showScene) maxOf(micW, sceneW) else micW
        val totalH = if (showScene) micH + safeGap + sceneH else micH
        val clampedX = anchorX.coerceIn(bounds.left, (bounds.right - totalW).coerceAtLeast(bounds.left))
        val clampedY = anchorY.coerceIn(bounds.top, (bounds.bottom - totalH).coerceAtLeast(bounds.top))
        val topFlipLimitY = bounds.top + (bounds.height * TOP_FLIP_FRACTION).roundToInt()
        val sceneAbove = showScene && (clampedY > topFlipLimitY)
        val micOffsetX = ((totalW - micW) / 2).coerceAtLeast(0)
        val sceneOffsetX = ((totalW - sceneW) / 2).coerceAtLeast(0)
        val (sceneOffsetY, micOffsetY) = if (!showScene) {
            0 to 0
        } else if (sceneAbove) {
            0 to (sceneH + safeGap)
        } else {
            (micH + safeGap) to 0
        }
        return FloatingHudStackGeometry(
            totalWidthPx = totalW,
            totalHeightPx = totalH,
            sceneAboveMic = sceneAbove,
            gapPx = safeGap,
            micOffsetX = micOffsetX,
            micOffsetY = micOffsetY,
            sceneOffsetX = sceneOffsetX,
            sceneOffsetY = sceneOffsetY,
            x = clampedX,
            y = clampedY
        )
    }
}

internal class FloatingHudStackContainer(
    context: Context,
    val micView: MicPillCanvasView,
    val sceneView: ScenePillCanvasView,
    val freezeView: FreezePillCanvasView? = null
) : LinearLayout(context) {

    private val spacerView = View(context)
    private val topRowSpacerView = View(context)
    private val topRowContainer = LinearLayout(context).apply {
        orientation = HORIZONTAL
        gravity = Gravity.CENTER_VERTICAL
        clipChildren = false
        clipToPadding = false
    }
    private var lastSceneAbove: Boolean? = null
    private var lastShowScene: Boolean? = null
    private var lastShowFreeze: Boolean? = null

    init {
        orientation = VERTICAL
        gravity = Gravity.CENTER_HORIZONTAL
        clipChildren = false
        clipToPadding = false
    }

    fun applyArrangement(
        showScene: Boolean,
        sceneAboveMic: Boolean,
        gapPx: Int,
        micW: Int,
        micH: Int,
        sceneW: Int,
        sceneH: Int,
        showFreeze: Boolean = false,
        freezeW: Int = 0,
        freezeH: Int = 0,
        topRowGapPx: Int = 0
    ) {
        val effFreeze = showFreeze && freezeView != null && freezeW > 0
        val showTopRow = showScene || effFreeze
        val topRowW = when {
            showScene && effFreeze -> freezeW + topRowGapPx + sceneW
            showScene -> sceneW
            effFreeze -> freezeW
            else -> 0
        }
        val topRowH = when {
            showScene && effFreeze -> maxOf(sceneH, freezeH)
            showScene -> sceneH
            effFreeze -> freezeH
            else -> 0
        }
        if (lastShowScene != showScene || lastShowFreeze != effFreeze || lastSceneAbove != sceneAboveMic || childCount == 0) {
            removeAllViews()
            topRowContainer.removeAllViews()
            if (showTopRow) {
                if (effFreeze && freezeView != null) {
                    topRowContainer.addView(freezeView, LayoutParams(freezeW, freezeH))
                }
                if (effFreeze && showScene) {
                    topRowContainer.addView(topRowSpacerView, LayoutParams(topRowGapPx.coerceAtLeast(0), 1))
                }
                if (showScene) {
                    topRowContainer.addView(sceneView, LayoutParams(sceneW, sceneH))
                }
                if (sceneAboveMic) {
                    addView(topRowContainer, LayoutParams(topRowW, topRowH))
                    addView(spacerView, LayoutParams(1, gapPx))
                    addView(micView, LayoutParams(micW, micH))
                } else {
                    addView(micView, LayoutParams(micW, micH))
                    addView(spacerView, LayoutParams(1, gapPx))
                    addView(topRowContainer, LayoutParams(topRowW, topRowH))
                }
            } else {
                addView(micView, LayoutParams(micW, micH))
            }
            lastShowScene = showScene
            lastShowFreeze = effFreeze
            lastSceneAbove = sceneAboveMic
        } else {
            (micView.layoutParams as? LayoutParams)?.let { lp ->
                if (lp.width != micW || lp.height != micH) {
                    lp.width = micW
                    lp.height = micH
                    micView.layoutParams = lp
                }
            }
            if (showTopRow) {
                (topRowContainer.layoutParams as? LayoutParams)?.let { lp ->
                    if (lp.width != topRowW || lp.height != topRowH) {
                        lp.width = topRowW
                        lp.height = topRowH
                        topRowContainer.layoutParams = lp
                    }
                }
                if (effFreeze && freezeView != null) {
                    (freezeView.layoutParams as? LayoutParams)?.let { lp ->
                        if (lp.width != freezeW || lp.height != freezeH) {
                            lp.width = freezeW
                            lp.height = freezeH
                            freezeView.layoutParams = lp
                        }
                    }
                }
                if (effFreeze && showScene) {
                    (topRowSpacerView.layoutParams as? LayoutParams)?.let { lp ->
                        if (lp.width != topRowGapPx) {
                            lp.width = topRowGapPx
                            topRowSpacerView.layoutParams = lp
                        }
                    }
                }
                if (showScene) {
                    (sceneView.layoutParams as? LayoutParams)?.let { lp ->
                        if (lp.width != sceneW || lp.height != sceneH) {
                            lp.width = sceneW
                            lp.height = sceneH
                            sceneView.layoutParams = lp
                        }
                    }
                }
                (spacerView.layoutParams as? LayoutParams)?.let { lp ->
                    if (lp.height != gapPx) {
                        lp.height = gapPx
                        spacerView.layoutParams = lp
                    }
                }
            }
        }
        sceneView.visibility = if (showScene) View.VISIBLE else View.GONE
        freezeView?.visibility = if (effFreeze) View.VISIBLE else View.GONE
        topRowContainer.visibility = if (showTopRow) View.VISIBLE else View.GONE
        spacerView.visibility = if (showTopRow) View.VISIBLE else View.GONE
    }
}
