package com.saabithjiffry.presentersync.remote.ui.overlay

import android.animation.Animator
import android.animation.AnimatorListenerAdapter
import android.animation.ValueAnimator
import android.content.Context
import androidx.annotation.VisibleForTesting
import androidx.interpolator.view.animation.FastOutSlowInInterpolator
import android.view.HapticFeedbackConstants
import android.widget.ScrollView
import android.widget.Toast
import com.saabithjiffry.presentersync.remote.input.BubbleGestureAction
import com.saabithjiffry.presentersync.remote.input.BubbleGestureRecognizer
import com.saabithjiffry.presentersync.remote.input.BubbleHoldStage
import com.saabithjiffry.presentersync.remote.input.FourStageGestureRecognizer
import com.saabithjiffry.presentersync.remote.input.FreezeGestureAction
import com.saabithjiffry.presentersync.remote.input.GestureScheduler
import com.saabithjiffry.presentersync.remote.input.SceneGestureAction
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Rect
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
import android.util.TypedValue
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import com.saabithjiffry.presentersync.remote.config.AppConstants
import com.saabithjiffry.presentersync.remote.config.RemoteConfig
import com.saabithjiffry.presentersync.remote.config.RemoteConfigStore
import com.saabithjiffry.presentersync.remote.config.ThemeMode
import com.saabithjiffry.presentersync.remote.network.ConnectionManager
import com.saabithjiffry.presentersync.remote.network.ConnectionUiState
import com.saabithjiffry.presentersync.remote.ui.arcade.ArcadeVaultManager
import com.saabithjiffry.presentersync.remote.ui.screens.MainActivity
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin

class FloatingMicOverlayManager(
    private val context: Context,
    private val configStore: RemoteConfigStore,
    private val connectionManager: ConnectionManager,
    private val onLaunchEasterSnake: () -> Unit = {},
    private val onLaunchArcadeGame: (String) -> Unit = { _ -> onLaunchEasterSnake() }
) {
    private val windowManager = context.getSystemService(Context.WINDOW_SERVICE) as WindowManager
    private val handler = Handler(Looper.getMainLooper())

    private var stackContainer: FloatingHudStackContainer? = null
    private var pillView: MicPillCanvasView? = null
    private var groupedSceneView: ScenePillCanvasView? = null
    private var groupedFreezeView: FreezePillCanvasView? = null
    private var layoutParams: WindowManager.LayoutParams? = null
    private var currentGeom: FloatingHudStackGeometry? = null
    private var lastAppliedShowScene: Boolean? = null
    private var lastAppliedShowFreeze: Boolean? = null
    private var lastAppliedMicW: Int = -1
    private var lastAppliedMicH: Int = -1
    private var lastAppliedSceneW: Int = -1
    private var lastAppliedSceneH: Int = -1
    private var lastAppliedFreezeW: Int = -1
    private var lastAppliedFreezeH: Int = -1
    private var quickMenuView: View? = null
    private var quickMenuParams: WindowManager.LayoutParams? = null
    private var sceneQuickMenuView: View? = null
    private var sceneQuickMenuParams: WindowManager.LayoutParams? = null
    private var attached = false
    private var hiddenForEasterEgg = false
    private var suppressedForPodium = false
    private val isOverlaySuppressed: Boolean
        get() = hiddenForEasterEgg || suppressedForPodium
    private var easterHoldRunnable: Runnable? = null
    private var easterProgressRunnable: Runnable? = null
    private var activeSceneRecognizer: FourStageGestureRecognizer<SceneGestureAction>? = null
    private var sceneHoldTickRunnable: Runnable? = null
    private var activeFreezeRecognizer: FourStageGestureRecognizer<FreezeGestureAction>? = null
    private var freezeHoldTickRunnable: Runnable? = null
    private var freezeHoldStartScene: String = ""
    private var sceneHoldStartProg: String = ""
    private var sceneHoldStartPrev: String = ""
    @Volatile
    private var isTouchActive = false
    private var isDragging = false
    private var isAutoDodged = false
    private var flashSeq = 0
    private var isIdleDimmed = false
    private var lastIdleWakeKey = ""
    private var pendingStopRecordUntilMs: Long = 0L
    private var stopRecordResetRunnable: Runnable? = null

    private var currentConfig: RemoteConfig = configStore.current
    private var currentConn: ConnectionUiState = connectionManager.uiState.value

    private var currentAlpha: Int = currentConfig.opacityLevel
    private var breathDir: Int = -AppConstants.PULSE_STEP_NORMAL
    private var breathingActive: Boolean = false
    private var breathingAggressive: Boolean = false
    private var animSeq = 0
    private var muteTransitionAnimator: ValueAnimator? = null

    private val idleDimRunnable = Runnable {
        if (attached && currentConfig.showIndicator && currentConfig.idleDimAfterSec > 0 && !isDragging) {
            isIdleDimmed = true
            stopBreathing()
            syncOverlayFlagsAndRender()
        }
    }

    private fun resetIdleDimTimer(wakeNow: Boolean = true) {
        handler.removeCallbacks(idleDimRunnable)
        if (wakeNow && isIdleDimmed) {
            isIdleDimmed = false
            currentAlpha = currentConfig.opacityLevel
            syncOverlayFlagsAndRender()
            if (currentConn.connected && currentConn.isMuted && !isDragging && !isAutoDodged) {
                startBreathing()
            }
        }
        if (attached && currentConfig.showIndicator && currentConfig.idleDimAfterSec > 0) {
            handler.postDelayed(idleDimRunnable, currentConfig.idleDimAfterSec.coerceAtLeast(1) * 1000L)
        }
    }

    private val restoreDodgeRunnable = Runnable {
        if (attached && isAutoDodged) {
            isAutoDodged = false
            currentAlpha = currentConfig.opacityLevel
            syncOverlayFlagsAndRender()
            if (currentConn.connected && currentConn.isMuted) {
                startBreathing()
            }
        }
    }

    private val breathRunnable = object : Runnable {
        override fun run() {
            if (!attached || isDragging || isAutoDodged || isIdleDimmed || !currentConfig.showIndicator || !currentConn.connected || !currentConn.isMuted) {
                return
            }
            val minRatio = if (currentConfig.aggressivePulse) {
                AppConstants.PULSE_MIN_RATIO_AGGRESSIVE
            } else {
                AppConstants.PULSE_MIN_RATIO_NORMAL
            }
            val minAlpha = (currentConfig.opacityLevel * minRatio).roundToInt().coerceAtLeast(10)
            val stepMag = if (currentConfig.aggressivePulse) {
                AppConstants.PULSE_STEP_AGGRESSIVE
            } else {
                AppConstants.PULSE_STEP_NORMAL
            }
            currentAlpha += breathDir
            if (currentAlpha <= minAlpha) {
                currentAlpha = minAlpha
                breathDir = stepMag
            } else if (currentAlpha >= currentConfig.opacityLevel) {
                currentAlpha = currentConfig.opacityLevel
                breathDir = -stepMag
            }
            val bounds = ScreenBoundsCalculator.getSafeBoundsPx(context, windowManager)
            pillView?.updateRenderState(currentConfig, currentConn, currentAlpha, maxContainerWidthPx = bounds.width)
            if (isGroupedSceneVisible()) {
                groupedSceneView?.updateRenderState(
                    currentConfig,
                    currentConn,
                    currentConfig.opacityLevel,
                    bounds.width,
                    pairedWithFreeze = isGroupedFreezeVisible()
                )
            }
            val interval = if (currentConfig.aggressivePulse) {
                AppConstants.PULSE_INTERVAL_AGGRESSIVE_MS
            } else {
                AppConstants.PULSE_INTERVAL_NORMAL_MS
            }
            handler.postDelayed(this, interval)
        }
    }

    fun currentAnchorForToast(): Pair<OverlayPointPx, Int> {
        val density = context.resources.displayMetrics.density
        val bounds = ScreenBoundsCalculator.getSafeBoundsPx(context, windowManager)
        val view = pillView
        val w = view?.computeTargetWidthPx(bounds.width) ?: layoutParams?.width ?: 200
        val h = view?.computeTargetHeightPx(bounds.width) ?: layoutParams?.height ?: 80
        val inset = view?.computeOuterInsetPx(bounds.width) ?: 0
        val geom = currentGeom
        val pos = layoutParams?.let {
            OverlayPointPx(
                x = it.x + (geom?.micOffsetX ?: 0),
                y = it.y + (geom?.micOffsetY ?: 0)
            )
        } ?: ScreenBoundsCalculator.resolvePosition(
            savedX = currentConfig.savedX,
            savedY = currentConfig.savedY,
            bounds = bounds,
            viewWidthPx = w,
            viewHeightPx = h,
            marginXPx = (AppConstants.SCREEN_MARGIN_X * density).roundToInt(),
            marginYPx = (AppConstants.SCREEN_MARGIN_Y * density).roundToInt()
        )
        return OverlayPointPx(pos.x + inset, pos.y + inset) to (h - inset * 2).coerceAtLeast(16)
    }

    fun currentPillRectPx(): Rect {
        val bounds = ScreenBoundsCalculator.getSafeBoundsPx(context, windowManager)
        val view = pillView
        val w = view?.computeTargetWidthPx(bounds.width) ?: layoutParams?.width ?: 200
        val inset = view?.computeOuterInsetPx(bounds.width) ?: 0
        val (anchor, innerH) = currentAnchorForToast()
        val innerW = (w - inset * 2).coerceAtLeast(16)
        return Rect(anchor.x, anchor.y, anchor.x + innerW, anchor.y + innerH)
    }

    fun setHiddenForEasterEgg(hidden: Boolean) {
        if (hiddenForEasterEgg == hidden) return
        hiddenForEasterEgg = hidden
        applyOverlaySuppressionState()
    }

    fun setSuppressedForPodium(suppressed: Boolean) {
        if (suppressedForPodium == suppressed) return
        suppressedForPodium = suppressed
        applyOverlaySuppressionState()
    }

    private fun isGroupedSceneVisible(): Boolean =
        currentConfig.groupSceneWithMicHud && currentConfig.showSceneIndicator && !isOverlaySuppressed

    private fun isGroupedFreezeVisible(): Boolean =
        currentConfig.showFreezeIndicator && !isOverlaySuppressed

    private fun applyOverlaySuppressionState() {
        val visView: View? = stackContainer ?: pillView
        if (isOverlaySuppressed) {
            dismissQuickMenu()
            dismissSceneQuickMenu()
            stopBreathing()
            muteTransitionAnimator?.cancel()
            activeTouchController?.onCancel()
            sceneHoldTickRunnable?.let { handler.removeCallbacks(it) }
            sceneHoldTickRunnable = null
            activeSceneRecognizer?.onCancel()
            freezeHoldTickRunnable?.let { handler.removeCallbacks(it) }
            freezeHoldTickRunnable = null
            activeFreezeRecognizer?.onCancel()
            groupedFreezeView?.setHoldVisualState(BubbleHoldStage.IDLE, 0f)
            visView?.visibility = if (suppressedForPodium) View.GONE else View.INVISIBLE
        } else {
            visView?.visibility = View.VISIBLE
            resetIdleDimTimer(wakeNow = true)
            if (attached && currentConfig.showIndicator) {
                showOrUpdate(currentConfig, currentConn)
            }
        }
    }

    fun showOrUpdate(cfg: RemoteConfig, conn: ConnectionUiState) {
        val prevConn = currentConn
        currentConfig = cfg
        currentConn = conn

        if (activeFreezeRecognizer?.isHoldActive == true &&
            (!conn.connected || !conn.freezeFilterAvailable || conn.activeScene != freezeHoldStartScene)
        ) {
            freezeHoldTickRunnable?.let { handler.removeCallbacks(it) }
            freezeHoldTickRunnable = null
            activeFreezeRecognizer?.onCancel()
            groupedFreezeView?.setHoldVisualState(BubbleHoldStage.IDLE, 0f)
        }
        if (activeSceneRecognizer?.isHoldActive == true &&
            (conn.activeScene != sceneHoldStartProg || conn.previewScene != sceneHoldStartPrev) &&
            (prevConn.activeScene != conn.activeScene || prevConn.previewScene != conn.previewScene)
        ) {
            sceneHoldTickRunnable?.let { handler.removeCallbacks(it) }
            sceneHoldTickRunnable = null
            activeSceneRecognizer?.onCancel()
            groupedSceneView?.setHoldVisualState(BubbleHoldStage.IDLE, 0f)
        }

        if (!Settings.canDrawOverlays(context) || !cfg.showIndicator) {
            hide()
            return
        }

        if (!cfg.hudAutoDodge && isAutoDodged) {
            isAutoDodged = false
            handler.removeCallbacks(restoreDodgeRunnable)
        }

        val wasAttached = attached
        if (!attached) {
            attachView()
        } else {
            updateDimensionsAndPosition()
        }
        val visView: View? = stackContainer ?: pillView
        if (isOverlaySuppressed) {
            visView?.visibility = if (suppressedForPodium) View.GONE else View.INVISIBLE
            stopBreathing()
            return
        }
        visView?.visibility = View.VISIBLE

        val wakeKey = "${conn.connected}|${conn.isMuted}|${conn.connStatus}|${conn.streamDropWarn}|${conn.voiceWhileMuted}|${cfg.idleDimAfterSec}|${cfg.showIndicator}"
        if (cfg.idleDimAfterSec <= 0) {
            lastIdleWakeKey = wakeKey
            resetIdleDimTimer(wakeNow = true)
        } else if (!wasAttached || wakeKey != lastIdleWakeKey) {
            lastIdleWakeKey = wakeKey
            resetIdleDimTimer(wakeNow = wasAttached)
        }

        syncTouchableFlag()
        val safeW = ScreenBoundsCalculator.getSafeBoundsPx(context, windowManager).width

        if (!isDragging) {
            if (isAutoDodged) {
                muteTransitionAnimator?.cancel()
                stopBreathing()
                currentAlpha = min(cfg.opacityLevel, AppConstants.DODGE_ALPHA)
                renderStackViews(cfg, conn, currentAlpha, safeW)
            } else if (isIdleDimmed) {
                stopBreathing()
                renderStackViews(cfg, conn, currentAlpha, safeW)
            } else if (muteTransitionAnimator?.isRunning == true) {
                currentAlpha = cfg.opacityLevel
                renderStackViews(cfg, conn, currentAlpha, safeW)
            } else if (!conn.connected || !conn.isMuted) {
                stopBreathing()
                currentAlpha = cfg.opacityLevel
                renderStackViews(cfg, conn, currentAlpha, safeW)
            } else {
                renderStackViews(cfg, conn, currentAlpha, safeW)
                startBreathing()
            }
        }
    }

    private fun renderStackViews(cfg: RemoteConfig, conn: ConnectionUiState, alpha: Int, safeW: Int) {
        pillView?.updateRenderState(cfg, conn, alpha, maxContainerWidthPx = safeW)
        val showScene = isGroupedSceneVisible()
        val showFreeze = isGroupedFreezeVisible()
        val subAlpha = if (isAutoDodged || isIdleDimmed) alpha else cfg.opacityLevel
        if (showScene) {
            groupedSceneView?.updateRenderState(cfg, conn, subAlpha, safeW, pairedWithFreeze = showFreeze)
        }
        if (showFreeze) {
            groupedFreezeView?.updateRenderState(cfg, conn, subAlpha, safeW, pairedWithScene = showScene)
        }
    }

    fun playMuteTransition(newMuted: Boolean) {
        if (!attached || !currentConfig.showIndicator || isAutoDodged) return
        stopBreathing()
        muteTransitionAnimator?.cancel()
        val seq = ++animSeq
        val baseAlpha = currentConfig.opacityLevel
        val fromMuted = !newMuted
        val toMuted = newMuted
        currentAlpha = baseAlpha

        val view = pillView ?: return
        view.setMuteTransition(fromMuted, toMuted, 0f)
        view.updateRenderState(currentConfig, currentConn, baseAlpha)

        val animator = ValueAnimator.ofFloat(0f, 1f).apply {
            duration = MUTE_TRANSITION_DURATION_MS
            interpolator = FastOutSlowInInterpolator()
            addUpdateListener { anim ->
                if (!attached || isDragging || isAutoDodged || animSeq != seq || !currentConfig.showIndicator) {
                    anim.cancel()
                    return@addUpdateListener
                }
                val frac = (anim.animatedValue as Float).coerceIn(0f, 1f)
                val pulseScale = computeMuteTransitionPulseScale(frac)
                view.scaleX = pulseScale
                view.scaleY = pulseScale
                view.setMuteTransition(fromMuted, toMuted, frac)
                view.updateRenderState(currentConfig, currentConn, baseAlpha)
            }
            addListener(object : AnimatorListenerAdapter() {
                override fun onAnimationEnd(animation: Animator) {
                    if (muteTransitionAnimator === animation) {
                        muteTransitionAnimator = null
                    }
                    view.scaleX = 1f
                    view.scaleY = 1f
                    view.clearMuteTransition()
                    if (attached && !isDragging && !isAutoDodged && animSeq == seq && currentConfig.showIndicator) {
                        currentAlpha = baseAlpha
                        view.updateRenderState(currentConfig, currentConn, baseAlpha)
                        if (currentConn.connected && currentConn.isMuted) {
                            startBreathing()
                        }
                    }
                }

                override fun onAnimationCancel(animation: Animator) {
                    if (muteTransitionAnimator === animation) {
                        muteTransitionAnimator = null
                    }
                    view.scaleX = 1f
                    view.scaleY = 1f
                    view.clearMuteTransition()
                }
            })
        }
        muteTransitionAnimator = animator
        animator.start()
    }

    fun hide() {
        stopBreathing()
        muteTransitionAnimator?.cancel()
        muteTransitionAnimator = null
        activeTouchController?.onCancel()
        activeTouchController = null
        sceneHoldTickRunnable?.let { handler.removeCallbacks(it) }
        sceneHoldTickRunnable = null
        activeSceneRecognizer?.onCancel()
        activeSceneRecognizer = null
        freezeHoldTickRunnable?.let { handler.removeCallbacks(it) }
        freezeHoldTickRunnable = null
        activeFreezeRecognizer?.onCancel()
        activeFreezeRecognizer = null
        handler.removeCallbacks(restoreDodgeRunnable)
        handler.removeCallbacks(idleDimRunnable)
        isAutoDodged = false
        isIdleDimmed = false
        lastIdleWakeKey = ""
        animSeq++
        flashSeq++
        isTouchActive = false
        pillView?.setFlashHighlight(false)
        dismissQuickMenu()
        dismissSceneQuickMenu()
        val hostView: View? = stackContainer ?: pillView
        if (attached && hostView != null) {
            try {
                windowManager.removeViewImmediate(hostView)
            } catch (_: Exception) {
            }
        }
        stackContainer = null
        groupedSceneView = null
        groupedFreezeView = null
        pillView = null
        layoutParams = null
        currentGeom = null
        lastAppliedShowScene = null
        lastAppliedShowFreeze = null
        lastAppliedMicW = -1
        lastAppliedMicH = -1
        lastAppliedSceneW = -1
        lastAppliedSceneH = -1
        lastAppliedFreezeW = -1
        lastAppliedFreezeH = -1
        attached = false
    }

    private fun computeWindowAlpha(wantPassThrough: Boolean): Float {
        if (!wantPassThrough) return if (isIdleDimmed) 0.35f else 1.0f
        // Android 12+ (API 31+) blocks touches passing through TYPE_APPLICATION_OVERLAY if window alpha > 0.80
        val effective = if (isAutoDodged || isIdleDimmed) {
            min(currentAlpha, AppConstants.DODGE_ALPHA)
        } else {
            currentAlpha
        }
        val base = (effective / 255f).coerceIn(0.10f, AppConstants.MAX_PASS_THROUGH_ALPHA)
        return if (isIdleDimmed) min(base, 0.35f) else base
    }

    private fun attachView() {
        val micView = MicPillCanvasView(context)
        val sceneView = ScenePillCanvasView(context)
        val freezeView = FreezePillCanvasView(context)
        val stack = FloatingHudStackContainer(context, micView, sceneView, freezeView)
        val density = context.resources.displayMetrics.density
        val bounds = ScreenBoundsCalculator.getSafeBoundsPx(context, windowManager)
        micView.updateRenderState(currentConfig, currentConn, currentAlpha, maxContainerWidthPx = bounds.width)
        val micW = micView.computeTargetWidthPx(bounds.width)
        val micH = micView.computeTargetHeightPx(bounds.width)

        val showGroupedScene = currentConfig.groupSceneWithMicHud && currentConfig.showSceneIndicator
        val showGroupedFreeze = currentConfig.showFreezeIndicator
        val showTopRow = showGroupedScene || showGroupedFreeze
        sceneView.updateRenderState(currentConfig, currentConn, currentConfig.opacityLevel, bounds.width, pairedWithFreeze = showGroupedFreeze)
        freezeView.updateRenderState(currentConfig, currentConn, currentConfig.opacityLevel, bounds.width, pairedWithScene = showGroupedScene)
        val sceneW = sceneView.computeTargetWidthPx(bounds.width, paired = showGroupedFreeze)
        val sceneH = sceneView.computeTargetHeightPx(bounds.width)
        val freezeW = freezeView.computeTargetWidthPx(bounds.width, paired = showGroupedScene)
        val freezeH = freezeView.computeTargetHeightPx(bounds.width)
        val gapPx = (FloatingHudStackLayout.DEFAULT_GAP_DP * density).roundToInt()
        val topRowGapPx = if (showGroupedScene && showGroupedFreeze) (FreezePillMetricsCalculator.PAIRED_GAP_DP * density).roundToInt() else 0
        val topRowW = when {
            showGroupedScene && showGroupedFreeze -> freezeW + topRowGapPx + sceneW
            showGroupedScene -> sceneW
            showGroupedFreeze -> freezeW
            else -> 0
        }
        val topRowH = when {
            showGroupedScene && showGroupedFreeze -> maxOf(sceneH, freezeH)
            showGroupedScene -> sceneH
            showGroupedFreeze -> freezeH
            else -> 0
        }

        val approxW = if (showTopRow) maxOf(micW, topRowW) else micW
        val approxH = if (showTopRow) micH + gapPx + topRowH else micH
        val pos = ScreenBoundsCalculator.resolvePosition(
            savedX = currentConfig.savedX,
            savedY = currentConfig.savedY,
            bounds = bounds,
            viewWidthPx = approxW,
            viewHeightPx = approxH,
            marginXPx = (AppConstants.SCREEN_MARGIN_X * density).roundToInt(),
            marginYPx = (AppConstants.SCREEN_MARGIN_Y * density).roundToInt(),
            savedXRatio = currentConfig.savedXRatio,
            savedYRatio = currentConfig.savedYRatio
        )
        val geom = FloatingHudStackLayout.computeLayout(
            micW = micW,
            micH = micH,
            sceneW = topRowW,
            sceneH = topRowH,
            showScene = showTopRow,
            gapPx = gapPx,
            bounds = bounds,
            anchorX = pos.x,
            anchorY = pos.y
        )
        stack.applyArrangement(
            showScene = showGroupedScene,
            sceneAboveMic = geom.sceneAboveMic,
            gapPx = geom.gapPx,
            micW = micW,
            micH = micH,
            sceneW = sceneW,
            sceneH = sceneH,
            showFreeze = showGroupedFreeze,
            freezeW = freezeW,
            freezeH = freezeH,
            topRowGapPx = topRowGapPx
        )

        val wantPassThrough = currentConfig.hudClickThrough || isAutoDodged
        val baseFlags = computeOverlayFlags(
            baseFlags = WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            wantPassThrough = wantPassThrough,
            wantKeepScreenOn = currentConfig.keepScreenOn,
            hideFromScreenCapture = currentConfig.hideFromScreenCapture
        )

        val params = WindowManager.LayoutParams(
            geom.totalWidthPx,
            geom.totalHeightPx,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            baseFlags,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = geom.x
            y = geom.y
            alpha = computeWindowAlpha(wantPassThrough)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                layoutInDisplayCutoutMode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS
                } else {
                    WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
                }
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                fitInsetsTypes = 0
            }
        }

        setupTouchHandling(micView, stack, params)
        setupGroupedSceneTouchHandling(sceneView, stack, params)
        setupGroupedFreezeTouchHandling(freezeView, stack, params)
        setupHoverDodgeHandling(micView)
        setupHoverDodgeHandling(sceneView)
        setupHoverDodgeHandling(freezeView)

        try {
            windowManager.addView(stack, params)
            stackContainer = stack
            pillView = micView
            groupedSceneView = sceneView
            groupedFreezeView = freezeView
            layoutParams = params
            currentGeom = geom
            lastAppliedShowScene = showGroupedScene
            lastAppliedShowFreeze = showGroupedFreeze
            lastAppliedMicW = micW
            lastAppliedMicH = micH
            lastAppliedSceneW = sceneW
            lastAppliedSceneH = sceneH
            lastAppliedFreezeW = freezeW
            lastAppliedFreezeH = freezeH
            attached = true
            resetIdleDimTimer(wakeNow = false)
        } catch (_: Exception) {
        }
    }

    private fun syncTouchableFlag() {
        val view: View = stackContainer ?: pillView ?: return
        val params = layoutParams ?: return
        if (!attached) return

        val wantPassThrough = currentConfig.hudClickThrough || isAutoDodged
        val wantKeepScreenOn = currentConfig.keepScreenOn
        val wantSecure = currentConfig.hideFromScreenCapture
        val desiredWinAlpha = computeWindowAlpha(wantPassThrough)
        val hasTouchFlag = (params.flags and WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE) != 0
        val hasKeepScreenFlag = (params.flags and WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON) != 0
        val hasSecureFlag = (params.flags and WindowManager.LayoutParams.FLAG_SECURE) != 0
        val alphaChanged = abs(params.alpha - desiredWinAlpha) > 0.01f
        if (wantPassThrough != hasTouchFlag || wantKeepScreenOn != hasKeepScreenFlag || wantSecure != hasSecureFlag || alphaChanged) {
            params.flags = computeOverlayFlags(
                baseFlags = params.flags,
                wantPassThrough = wantPassThrough,
                wantKeepScreenOn = wantKeepScreenOn,
                hideFromScreenCapture = wantSecure
            )
            params.alpha = desiredWinAlpha
            runCatching { windowManager.updateViewLayout(view, params) }
        }
        for (pair in listOf(quickMenuView to quickMenuParams, sceneQuickMenuView to sceneQuickMenuParams)) {
            val mv = pair.first
            val mp = pair.second
            if (mv != null && mp != null) {
                val menuHasSecure = (mp.flags and WindowManager.LayoutParams.FLAG_SECURE) != 0
                if (wantSecure != menuHasSecure) {
                    mp.flags = if (wantSecure) {
                        mp.flags or WindowManager.LayoutParams.FLAG_SECURE
                    } else {
                        mp.flags and WindowManager.LayoutParams.FLAG_SECURE.inv()
                    }
                    runCatching { windowManager.updateViewLayout(mv, mp) }
                }
            }
        }
    }

    private fun syncOverlayFlagsAndRender() {
        val safeW = ScreenBoundsCalculator.getSafeBoundsPx(context, windowManager).width
        syncTouchableFlag()
        renderStackViews(currentConfig, currentConn, currentAlpha, safeW)
    }

    private fun setupHoverDodgeHandling(view: View) {
        view.setOnHoverListener { _, event ->
            if (!currentConfig.hudAutoDodge || currentConfig.hudClickThrough || isDragging) {
                return@setOnHoverListener false
            }
            when (event.actionMasked) {
                MotionEvent.ACTION_HOVER_ENTER,
                MotionEvent.ACTION_HOVER_MOVE -> {
                    engageAutoDodge()
                    true
                }
                else -> false
            }
        }
    }

    private fun engageAutoDodge() {
        dismissQuickMenu()
        dismissSceneQuickMenu()
        resetIdleDimTimer(wakeNow = true)
        if (!isAutoDodged) {
            isAutoDodged = true
            stopBreathing()
            currentAlpha = min(currentConfig.opacityLevel, AppConstants.DODGE_ALPHA)
            syncOverlayFlagsAndRender()
        }
        handler.removeCallbacks(restoreDodgeRunnable)
        handler.postDelayed(restoreDodgeRunnable, AppConstants.AUTO_DODGE_RESTORE_MS)
    }

    fun onDisplayConfigurationChanged() {
        handler.post {
            if (attached) {
                updateDimensionsAndPosition()
            }
        }
    }

    fun reattachForDisplayRecovery() {
        handler.post {
            if (attached && currentConfig.showIndicator) {
                hide()
                showOrUpdate(currentConfig, currentConn)
            }
        }
    }

    private fun updateDimensionsAndPosition() {
        val micView = pillView ?: return
        val sceneView = groupedSceneView ?: return
        val stack = stackContainer ?: return
        val params = layoutParams ?: return
        val density = context.resources.displayMetrics.density
        val bounds = ScreenBoundsCalculator.getSafeBoundsPx(context, windowManager)
        micView.updateRenderState(currentConfig, currentConn, currentAlpha, maxContainerWidthPx = bounds.width)
        val micW = micView.computeTargetWidthPx(bounds.width)
        val micH = micView.computeTargetHeightPx(bounds.width)

        val showGroupedScene = currentConfig.groupSceneWithMicHud && currentConfig.showSceneIndicator
        val showGroupedFreeze = currentConfig.showFreezeIndicator
        val showTopRow = showGroupedScene || showGroupedFreeze
        val freezeView = groupedFreezeView
        sceneView.updateRenderState(currentConfig, currentConn, currentConfig.opacityLevel, bounds.width, pairedWithFreeze = showGroupedFreeze)
        freezeView?.updateRenderState(currentConfig, currentConn, currentConfig.opacityLevel, bounds.width, pairedWithScene = showGroupedScene)
        val sceneW = sceneView.computeTargetWidthPx(bounds.width, paired = showGroupedFreeze)
        val sceneH = sceneView.computeTargetHeightPx(bounds.width)
        val freezeW = freezeView?.computeTargetWidthPx(bounds.width, paired = showGroupedScene) ?: 0
        val freezeH = freezeView?.computeTargetHeightPx(bounds.width) ?: 0
        val gapPx = (FloatingHudStackLayout.DEFAULT_GAP_DP * density).roundToInt()
        val topRowGapPx = if (showGroupedScene && showGroupedFreeze) (FreezePillMetricsCalculator.PAIRED_GAP_DP * density).roundToInt() else 0
        val topRowW = when {
            showGroupedScene && showGroupedFreeze -> freezeW + topRowGapPx + sceneW
            showGroupedScene -> sceneW
            showGroupedFreeze -> freezeW
            else -> 0
        }
        val topRowH = when {
            showGroupedScene && showGroupedFreeze -> maxOf(sceneH, freezeH)
            showGroupedScene -> sceneH
            showGroupedFreeze -> freezeH
            else -> 0
        }

        val approxW = if (showTopRow) maxOf(micW, topRowW) else micW
        val approxH = if (showTopRow) micH + gapPx + topRowH else micH
        val target = ScreenBoundsCalculator.resolvePosition(
            savedX = currentConfig.savedX,
            savedY = currentConfig.savedY,
            bounds = bounds,
            viewWidthPx = approxW,
            viewHeightPx = approxH,
            marginXPx = (AppConstants.SCREEN_MARGIN_X * density).roundToInt(),
            marginYPx = (AppConstants.SCREEN_MARGIN_Y * density).roundToInt(),
            savedXRatio = currentConfig.savedXRatio,
            savedYRatio = currentConfig.savedYRatio
        )
        val anchorX = if (isTouchActive || isDragging) params.x else target.x
        val anchorY = if (isTouchActive || isDragging) params.y else target.y
        val geom = FloatingHudStackLayout.computeLayout(
            micW = micW,
            micH = micH,
            sceneW = topRowW,
            sceneH = topRowH,
            showScene = showTopRow,
            gapPx = gapPx,
            bounds = bounds,
            anchorX = anchorX,
            anchorY = anchorY
        )

        var changed = false
        val arrangementChanged = lastAppliedShowScene != showGroupedScene ||
            lastAppliedShowFreeze != showGroupedFreeze ||
            currentGeom?.sceneAboveMic != geom.sceneAboveMic ||
            currentGeom?.gapPx != geom.gapPx ||
            lastAppliedMicW != micW || lastAppliedMicH != micH ||
            lastAppliedSceneW != sceneW || lastAppliedSceneH != sceneH ||
            lastAppliedFreezeW != freezeW || lastAppliedFreezeH != freezeH ||
            currentGeom?.totalWidthPx != geom.totalWidthPx ||
            currentGeom?.totalHeightPx != geom.totalHeightPx
        if (arrangementChanged) {
            stack.applyArrangement(
                showScene = showGroupedScene,
                sceneAboveMic = geom.sceneAboveMic,
                gapPx = geom.gapPx,
                micW = micW,
                micH = micH,
                sceneW = sceneW,
                sceneH = sceneH,
                showFreeze = showGroupedFreeze,
                freezeW = freezeW,
                freezeH = freezeH,
                topRowGapPx = topRowGapPx
            )
            lastAppliedShowScene = showGroupedScene
            lastAppliedShowFreeze = showGroupedFreeze
            lastAppliedMicW = micW
            lastAppliedMicH = micH
            lastAppliedSceneW = sceneW
            lastAppliedSceneH = sceneH
            lastAppliedFreezeW = freezeW
            lastAppliedFreezeH = freezeH
            changed = true
        }
        currentGeom = geom

        if (params.width != geom.totalWidthPx || params.height != geom.totalHeightPx) {
            params.width = geom.totalWidthPx
            params.height = geom.totalHeightPx
            changed = true
        }

        if (!isTouchActive && !isDragging && (params.x != geom.x || params.y != geom.y)) {
            params.x = geom.x
            params.y = geom.y
            changed = true
        }

        if (changed && attached) {
            try {
                windowManager.updateViewLayout(stack, params)
            } catch (_: Exception) {
            }
        }
    }

    private fun applyStackDragStep(
        stack: FloatingHudStackContainer,
        params: WindowManager.LayoutParams,
        rawX: Int,
        rawY: Int,
        density: Float
    ) {
        val bounds = ScreenBoundsCalculator.getSafeBoundsPx(context, windowManager)
        val showScene = isGroupedSceneVisible()
        val showFreeze = isGroupedFreezeVisible()
        val showTopRow = showScene || showFreeze
        val micView = pillView
        val sceneView = groupedSceneView
        val freezeView = groupedFreezeView
        val micW = micView?.computeTargetWidthPx(bounds.width) ?: params.width
        val micH = micView?.computeTargetHeightPx(bounds.width) ?: params.height
        val sceneW = sceneView?.computeTargetWidthPx(bounds.width, paired = showFreeze) ?: 0
        val sceneH = sceneView?.computeTargetHeightPx(bounds.width) ?: 0
        val freezeW = freezeView?.computeTargetWidthPx(bounds.width, paired = showScene) ?: 0
        val freezeH = freezeView?.computeTargetHeightPx(bounds.width) ?: 0
        val gapPx = (FloatingHudStackLayout.DEFAULT_GAP_DP * density).roundToInt()
        val topRowGapPx = if (showScene && showFreeze) (FreezePillMetricsCalculator.PAIRED_GAP_DP * density).roundToInt() else 0
        val topRowW = when {
            showScene && showFreeze -> freezeW + topRowGapPx + sceneW
            showScene -> sceneW
            showFreeze -> freezeW
            else -> 0
        }
        val topRowH = when {
            showScene && showFreeze -> maxOf(sceneH, freezeH)
            showScene -> sceneH
            showFreeze -> freezeH
            else -> 0
        }
        val computedGeom = FloatingHudStackLayout.computeLayout(
            micW = micW,
            micH = micH,
            sceneW = topRowW,
            sceneH = topRowH,
            showScene = showTopRow,
            gapPx = gapPx,
            bounds = bounds,
            anchorX = rawX,
            anchorY = rawY
        )
        // Lock child order during drag so removeAllViews() cannot fire mid-touch and cancel sceneView gestures.
        val geom = currentGeom?.let { prev -> computedGeom.copy(sceneAboveMic = prev.sceneAboveMic) } ?: computedGeom
        currentGeom = geom
        params.width = geom.totalWidthPx
        params.height = geom.totalHeightPx
        params.x = geom.x
        params.y = geom.y
        runCatching { windowManager.updateViewLayout(stack, params) }
    }

    private fun finishStackDragAndPersist(
        stack: FloatingHudStackContainer,
        params: WindowManager.LayoutParams,
        density: Float
    ) {
        val bounds = ScreenBoundsCalculator.getSafeBoundsPx(context, windowManager)
        if (currentConfig.enableMagneticSnap) {
            val snapped = ScreenBoundsCalculator.computeMagneticSnap(
                rawX = params.x,
                rawY = params.y,
                viewWidthPx = params.width,
                viewHeightPx = params.height,
                bounds = bounds,
                thresholdPx = (AppConstants.SNAP_THRESHOLD_DP * density).roundToInt()
            )
            applyStackDragStep(stack, params, snapped.x, snapped.y, density)
        }
        val (rx, ry) = ScreenBoundsCalculator.computePositionRatios(
            x = params.x,
            y = params.y,
            bounds = bounds,
            viewWidthPx = params.width,
            viewHeightPx = params.height
        )
        currentConfig = configStore.update {
            it.copy(
                savedX = params.x,
                savedY = params.y,
                savedXRatio = rx,
                savedYRatio = ry
            )
        }
        updateDimensionsAndPosition()
    }

    private var activeTouchController: FloatingPillTouchController? = null

    private fun setupTouchHandling(
        view: MicPillCanvasView,
        stack: FloatingHudStackContainer,
        params: WindowManager.LayoutParams
    ) {
        val density = context.resources.displayMetrics.density
        val slopPx = (AppConstants.SHORT_TAP_MAX_SLOP_DP * density).coerceAtLeast(
            ViewConfiguration.get(context).scaledTouchSlop * 1.5f
        )
        val lockCancelSlopPx = (56f * density).coerceAtLeast(slopPx * 2.5f)
        var downRawX = 0f
        var downRawY = 0f
        var startParamX = 0
        var startParamY = 0
        var movedPastSlop = false
        var lastStage = BubbleHoldStage.IDLE

        val scheduler = object : GestureScheduler {
            override fun schedule(delayMs: Long, task: () -> Unit): Any {
                val r = Runnable { task() }
                handler.postDelayed(r, delayMs)
                return r
            }

            override fun cancel(token: Any) {
                (token as? Runnable)?.let { handler.removeCallbacks(it) }
            }
        }

        var holdVisualTickRunnable: Runnable? = null
        fun stopHoldVisualTick() {
            holdVisualTickRunnable?.let { handler.removeCallbacks(it) }
            holdVisualTickRunnable = null
            view.setGestureFeedback(BubbleHoldStage.IDLE, 0f)
        }

        val touchController = FloatingPillTouchController(
            scheduler = scheduler,
            clockMs = { System.currentTimeMillis() },
            onGestureAction = { _, action ->
                if (action != BubbleGestureAction.NONE) {
                    runCatching { view.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP) }
                }
                executeBubbleAction(action)
            },
            onHoldStageUpdate = { stage, progressFraction ->
                if (stage != lastStage) {
                    when (stage) {
                        BubbleHoldStage.REACHED_LONG -> {
                            runCatching { view.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK) }
                        }
                        BubbleHoldStage.REACHED_VERY_LONG -> {
                            runCatching { view.performHapticFeedback(HapticFeedbackConstants.LONG_PRESS) }
                        }
                        else -> Unit
                    }
                    lastStage = stage
                }
                view.setGestureFeedback(stage, progressFraction)
                if (stage == BubbleHoldStage.IDLE) {
                    stopHoldVisualTick()
                }
            },
            onPttActivated = {
                stopHoldVisualTick()
                runCatching { view.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK) }
                connectionManager.setMuteFromHud(false)
            },
            onPttReleased = {
                connectionManager.setMuteFromHud(true)
            }
        )
        activeTouchController = touchController

        fun startHoldVisualTick() {
            stopHoldVisualTick()
            val ticker = object : Runnable {
                override fun run() {
                    if (touchController.isPttActive) {
                        stopHoldVisualTick()
                        return
                    }
                    val (stage, frac) = touchController.recognizer.currentVisualHoldState()
                    if (stage != lastStage) {
                        when (stage) {
                            BubbleHoldStage.REACHED_LONG -> {
                                runCatching { view.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK) }
                            }
                            BubbleHoldStage.REACHED_VERY_LONG -> {
                                runCatching { view.performHapticFeedback(HapticFeedbackConstants.LONG_PRESS) }
                            }
                            else -> Unit
                        }
                        lastStage = stage
                    }
                    view.setGestureFeedback(stage, frac)
                    if (holdVisualTickRunnable === this) {
                        handler.postDelayed(this, 32L)
                    }
                }
            }
            holdVisualTickRunnable = ticker
            handler.postDelayed(ticker, 48L)
        }

        view.setOnTouchListener { _, event ->
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    val formFactor = ScreenBoundsCalculator.resolveFormFactor(context, currentConfig.deviceProfileMode).deviceClass
                    if (ScreenBoundsCalculator.isPalmTouchForDevice(event.getToolType(0), event.touchMajor, density, formFactor)) {
                        return@setOnTouchListener false
                    }
                    isTouchActive = true
                    dismissQuickMenu()
                    resetIdleDimTimer(wakeNow = true)
                    downRawX = event.rawX
                    downRawY = event.rawY
                    startParamX = params.x
                    startParamY = params.y
                    movedPastSlop = false
                    lastStage = BubbleHoldStage.IDLE
                    val gestureCfg = currentConfig.toBubbleGestureConfig()
                    touchController.onDown(currentConfig, currentConn.isMuted)
                    if (gestureCfg.enabled &&
                        (gestureCfg.longPressAction != BubbleGestureAction.NONE ||
                            gestureCfg.veryLongPressAction != BubbleGestureAction.NONE)
                    ) {
                        startHoldVisualTick()
                    }
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = event.rawX - downRawX
                    val dy = event.rawY - downRawY
                    if (currentConfig.lockHudPosition) {
                        if (!movedPastSlop && (abs(dx) > lockCancelSlopPx || abs(dy) > lockCancelSlopPx)) {
                            movedPastSlop = true
                            stopHoldVisualTick()
                            touchController.onDragCancelled()
                        }
                        return@setOnTouchListener true
                    }
                    if (!movedPastSlop && (abs(dx) > slopPx || abs(dy) > slopPx)) {
                        movedPastSlop = true
                        isDragging = true
                        stopHoldVisualTick()
                        touchController.onDragCancelled()
                        stopBreathing()
                    }
                    if (movedPastSlop) {
                        applyStackDragStep(stack, params, startParamX + dx.roundToInt(), startParamY + dy.roundToInt(), density)
                    }
                    true
                }
                MotionEvent.ACTION_UP -> {
                    isTouchActive = false
                    stopHoldVisualTick()
                    resetIdleDimTimer(wakeNow = true)
                    if (isDragging) {
                        isDragging = false
                        finishStackDragAndPersist(stack, params, density)
                        touchController.onUp()
                        if (currentConn.connected && currentConn.isMuted) {
                            startBreathing()
                        }
                    } else {
                        touchController.onUp()
                    }
                    true
                }
                MotionEvent.ACTION_CANCEL -> {
                    isTouchActive = false
                    stopHoldVisualTick()
                    touchController.onCancel()
                    isDragging = false
                    if (currentConn.connected && currentConn.isMuted) {
                        startBreathing()
                    }
                    true
                }
                else -> false
            }
        }
    }

    private fun setupGroupedSceneTouchHandling(
        sceneView: ScenePillCanvasView,
        stack: FloatingHudStackContainer,
        params: WindowManager.LayoutParams
    ) {
        val density = context.resources.displayMetrics.density
        val slopPx = (AppConstants.SHORT_TAP_MAX_SLOP_DP * density).coerceAtLeast(
            ViewConfiguration.get(context).scaledTouchSlop * 1.5f
        )
        val lockCancelSlopPx = (56f * density).coerceAtLeast(slopPx * 2.5f)
        var downRawX = 0f
        var downRawY = 0f
        var downAtMs = 0L
        var startParamX = 0
        var startParamY = 0
        var movedPastSlop = false

        val scheduler = object : GestureScheduler {
            override fun schedule(delayMs: Long, task: () -> Unit): Any {
                val r = Runnable { task() }
                handler.postDelayed(r, delayMs)
                return r
            }

            override fun cancel(token: Any) {
                (token as? Runnable)?.let { handler.removeCallbacks(it) }
            }
        }

        fun stopSceneHoldTick() {
            sceneHoldTickRunnable?.let { handler.removeCallbacks(it) }
            sceneHoldTickRunnable = null
            sceneView.setHoldVisualState(BubbleHoldStage.IDLE, 0f)
        }

        val sceneRecognizer = createScenePillGestureRecognizer(
            context = context,
            scheduler = scheduler,
            view = sceneView,
            configProvider = { currentConfig },
            connectionManager = connectionManager,
            onOpenSceneMenu = { showGroupedSceneQuickMenu() }
        )
        activeSceneRecognizer = sceneRecognizer

        fun startSceneHoldTick() {
            stopSceneHoldTick()
            val cfgNow = currentConfig.toSceneGestureConfig()
            if (!cfgNow.enabled || (cfgNow.longPressAction == SceneGestureAction.NONE && cfgNow.veryLongPressAction == SceneGestureAction.NONE)) {
                return
            }
            val ticker = object : Runnable {
                override fun run() {
                    if (!isTouchActive || isDragging || !sceneRecognizer.isHoldActive) {
                        stopSceneHoldTick()
                        return
                    }
                    if (syncSceneHoldVisual(sceneView, sceneRecognizer)) {
                        handler.postDelayed(this, 32L)
                    } else {
                        sceneHoldTickRunnable = null
                    }
                }
            }
            sceneHoldTickRunnable = ticker
            handler.postDelayed(ticker, 48L)
        }

        sceneView.setOnTouchListener { _, event ->
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    val formFactor = ScreenBoundsCalculator.resolveFormFactor(context, currentConfig.deviceProfileMode).deviceClass
                    if (ScreenBoundsCalculator.isPalmTouchForDevice(event.getToolType(0), event.touchMajor, density, formFactor)) {
                        return@setOnTouchListener false
                    }
                    isTouchActive = true
                    dismissQuickMenu()
                    dismissSceneQuickMenu()
                    resetIdleDimTimer(wakeNow = true)
                    downRawX = event.rawX
                    downRawY = event.rawY
                    downAtMs = SystemClock.uptimeMillis()
                    startParamX = params.x
                    startParamY = params.y
                    movedPastSlop = false
                    sceneHoldStartProg = currentConn.activeScene
                    sceneHoldStartPrev = currentConn.previewScene
                    sceneRecognizer.onDown(currentConfig.toSceneGestureConfig())
                    startSceneHoldTick()
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = event.rawX - downRawX
                    val dy = event.rawY - downRawY
                    if (currentConfig.lockHudPosition) {
                        if (!movedPastSlop && (abs(dx) > lockCancelSlopPx || abs(dy) > lockCancelSlopPx)) {
                            movedPastSlop = true
                            stopSceneHoldTick()
                            sceneRecognizer.onDragCancelledGesture()
                        }
                        return@setOnTouchListener true
                    }
                    val activeSlop = resolveHoldTolerantDragSlopPx(slopPx, density, downAtMs, SystemClock.uptimeMillis())
                    if (!movedPastSlop && (abs(dx) > activeSlop || abs(dy) > activeSlop)) {
                        movedPastSlop = true
                        isDragging = true
                        stopSceneHoldTick()
                        sceneRecognizer.onDragCancelledGesture()
                        stopBreathing()
                    }
                    if (movedPastSlop) {
                        applyStackDragStep(stack, params, startParamX + dx.roundToInt(), startParamY + dy.roundToInt(), density)
                    }
                    true
                }
                MotionEvent.ACTION_UP -> {
                    isTouchActive = false
                    stopSceneHoldTick()
                    resetIdleDimTimer(wakeNow = true)
                    if (isDragging) {
                        isDragging = false
                        finishStackDragAndPersist(stack, params, density)
                        sceneRecognizer.onDragCancelledGesture()
                        if (currentConn.connected && currentConn.isMuted) {
                            startBreathing()
                        }
                    } else {
                        sceneRecognizer.onUp()
                    }
                    true
                }
                MotionEvent.ACTION_CANCEL -> {
                    isTouchActive = false
                    stopSceneHoldTick()
                    sceneRecognizer.onCancel()
                    isDragging = false
                    if (currentConn.connected && currentConn.isMuted) {
                        startBreathing()
                    }
                    true
                }
                else -> false
            }
        }
    }

    private fun setupGroupedFreezeTouchHandling(
        freezeView: FreezePillCanvasView,
        stack: FloatingHudStackContainer,
        params: WindowManager.LayoutParams
    ) {
        val density = context.resources.displayMetrics.density
        val slopPx = (AppConstants.SHORT_TAP_MAX_SLOP_DP * density).coerceAtLeast(
            ViewConfiguration.get(context).scaledTouchSlop * 1.5f
        )
        val lockCancelSlopPx = (56f * density).coerceAtLeast(slopPx * 2.5f)
        var downRawX = 0f
        var downRawY = 0f
        var downAtMs = 0L
        var startParamX = 0
        var startParamY = 0
        var movedPastSlop = false
        var wasUnavailableOnDown = false
        var lastHoldStage = BubbleHoldStage.IDLE

        val scheduler = object : GestureScheduler {
            override fun schedule(delayMs: Long, task: () -> Unit): Any {
                val r = Runnable { task() }
                handler.postDelayed(r, delayMs)
                return r
            }

            override fun cancel(token: Any) {
                (token as? Runnable)?.let { handler.removeCallbacks(it) }
            }
        }

        fun stopFreezeHoldTick() {
            freezeHoldTickRunnable?.let { handler.removeCallbacks(it) }
            freezeHoldTickRunnable = null
            freezeView.setHoldVisualState(BubbleHoldStage.IDLE, 0f)
        }

        val freezeRecognizer = FourStageGestureRecognizer(
            scheduler = scheduler,
            clockMs = { SystemClock.uptimeMillis() },
            initialConfig = currentConfig.toFreezeGestureConfig(),
            onActionTriggered = { _, action ->
                if (action != FreezeGestureAction.NONE) {
                    if (currentConn.isTallyOnly) {
                        android.widget.Toast.makeText(context, "Read-only Tally-Only role cannot toggle Freeze Filter.", android.widget.Toast.LENGTH_SHORT).show()
                    } else if (!currentConn.connected || !currentConn.freezeFilterAvailable) {
                        android.widget.Toast.makeText(context, "No Freeze filter on active scene", android.widget.Toast.LENGTH_SHORT).show()
                    } else {
                        connectionManager.executeFreezeGestureAction(action, source = "floating_freeze_hud")
                    }
                }
            },
            onHoldStageChanged = { stage, prog ->
                if (stage != lastHoldStage) {
                    if (stage == BubbleHoldStage.REACHED_LONG) {
                        freezeView.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
                    } else if (stage == BubbleHoldStage.REACHED_VERY_LONG) {
                        freezeView.performHapticFeedback(HapticFeedbackConstants.LONG_PRESS)
                    }
                    lastHoldStage = stage
                }
                freezeView.setHoldVisualState(stage, prog)
            }
        )
        activeFreezeRecognizer = freezeRecognizer

        fun startFreezeHoldTick() {
            stopFreezeHoldTick()
            val cfgNow = currentConfig.toFreezeGestureConfig()
            if (!cfgNow.enabled || (cfgNow.longPressAction == FreezeGestureAction.NONE && cfgNow.veryLongPressAction == FreezeGestureAction.NONE)) {
                return
            }
            val ticker = object : Runnable {
                override fun run() {
                    if (!isTouchActive || isDragging || !freezeRecognizer.isHoldActive || !currentConn.freezeFilterAvailable) {
                        stopFreezeHoldTick()
                        return
                    }
                    val (stg, p) = freezeRecognizer.currentVisualHoldState()
                    freezeView.setHoldVisualState(stg, p)
                    if (stg != BubbleHoldStage.IDLE) {
                        handler.postDelayed(this, 32L)
                    } else {
                        freezeHoldTickRunnable = null
                    }
                }
            }
            freezeHoldTickRunnable = ticker
            handler.postDelayed(ticker, 48L)
        }

        freezeView.setOnTouchListener { _, event ->
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    val formFactor = ScreenBoundsCalculator.resolveFormFactor(context, currentConfig.deviceProfileMode).deviceClass
                    if (ScreenBoundsCalculator.isPalmTouchForDevice(event.getToolType(0), event.touchMajor, density, formFactor)) {
                        return@setOnTouchListener false
                    }
                    isTouchActive = true
                    dismissQuickMenu()
                    dismissSceneQuickMenu()
                    resetIdleDimTimer(wakeNow = true)
                    downRawX = event.rawX
                    downRawY = event.rawY
                    downAtMs = SystemClock.uptimeMillis()
                    startParamX = params.x
                    startParamY = params.y
                    movedPastSlop = false
                    lastHoldStage = BubbleHoldStage.IDLE
                    wasUnavailableOnDown = !currentConn.connected || !currentConn.freezeFilterAvailable
                    freezeHoldStartScene = currentConn.activeScene
                    if (!wasUnavailableOnDown) {
                        freezeRecognizer.onDown(currentConfig.toFreezeGestureConfig())
                        startFreezeHoldTick()
                    }
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = event.rawX - downRawX
                    val dy = event.rawY - downRawY
                    if (currentConfig.lockHudPosition) {
                        if (!movedPastSlop && (abs(dx) > lockCancelSlopPx || abs(dy) > lockCancelSlopPx)) {
                            movedPastSlop = true
                            stopFreezeHoldTick()
                            freezeRecognizer.onDragCancelledGesture()
                        }
                        return@setOnTouchListener true
                    }
                    val activeSlop = resolveHoldTolerantDragSlopPx(slopPx, density, downAtMs, SystemClock.uptimeMillis())
                    if (!movedPastSlop && (abs(dx) > activeSlop || abs(dy) > activeSlop)) {
                        movedPastSlop = true
                        isDragging = true
                        stopFreezeHoldTick()
                        freezeRecognizer.onDragCancelledGesture()
                        stopBreathing()
                    }
                    if (movedPastSlop) {
                        applyStackDragStep(stack, params, startParamX + dx.roundToInt(), startParamY + dy.roundToInt(), density)
                    }
                    true
                }
                MotionEvent.ACTION_UP -> {
                    isTouchActive = false
                    stopFreezeHoldTick()
                    resetIdleDimTimer(wakeNow = true)
                    if (isDragging) {
                        isDragging = false
                        finishStackDragAndPersist(stack, params, density)
                        freezeRecognizer.onDragCancelledGesture()
                        if (currentConn.connected && currentConn.isMuted) {
                            startBreathing()
                        }
                    } else if (wasUnavailableOnDown) {
                        android.widget.Toast.makeText(context, "No Freeze filter on active scene", android.widget.Toast.LENGTH_SHORT).show()
                    } else {
                        freezeRecognizer.onUp()
                    }
                    true
                }
                MotionEvent.ACTION_CANCEL -> {
                    isTouchActive = false
                    stopFreezeHoldTick()
                    freezeRecognizer.onCancel()
                    isDragging = false
                    if (currentConn.connected && currentConn.isMuted) {
                        startBreathing()
                    }
                    true
                }
                else -> false
            }
        }
    }

    private fun showGroupedSceneQuickMenu() {
        dismissSceneQuickMenu()
        if (!attached || !Settings.canDrawOverlays(context)) return
        val lp = layoutParams
        val geom = currentGeom
        val bounds = ScreenBoundsCalculator.getSafeBoundsPx(context, windowManager)
        val anchorX = (lp?.x ?: bounds.left) + (geom?.sceneOffsetX ?: 0)
        val anchorY = (lp?.y ?: bounds.top) + (geom?.sceneOffsetY ?: 0)
        val anchorH = groupedSceneView?.computeTargetHeightPx(bounds.width) ?: 48
        val created = showSceneQuickMenuWindow(
            context = context,
            windowManager = windowManager,
            configStore = configStore,
            connectionManager = connectionManager,
            cfg = currentConfig,
            conn = currentConn,
            anchorX = anchorX,
            anchorY = anchorY,
            anchorH = anchorH,
            onDismiss = { dismissSceneQuickMenu() },
            onFlipCorner = null
        ) ?: return
        sceneQuickMenuView = created.first
        sceneQuickMenuParams = created.second
    }

    private fun dismissSceneQuickMenu() {
        val mv = sceneQuickMenuView ?: return
        sceneQuickMenuView = null
        sceneQuickMenuParams = null
        runCatching { windowManager.removeViewImmediate(mv) }
    }

    private fun executeBubbleAction(action: BubbleGestureAction) {
        when (action) {
            BubbleGestureAction.NONE -> Unit
            BubbleGestureAction.TOGGLE_MUTE -> connectionManager.toggleMuteFromHud()
            BubbleGestureAction.MUTE_ONLY -> connectionManager.setMuteFromHud(true)
            BubbleGestureAction.UNMUTE_ONLY -> connectionManager.setMuteFromHud(false)
            BubbleGestureAction.OPEN_QUICK_MENU -> showQuickMenu()
            BubbleGestureAction.OPEN_SETTINGS -> openSettingsActivity()
            BubbleGestureAction.RECONNECT -> {
                connectionManager.reconnectNow()
                Toast.makeText(context, "Reconnecting PresenterSync...", Toast.LENGTH_SHORT).show()
            }
            BubbleGestureAction.TRANSITION_SCENE -> {
                connectionManager.sendTransitionScene("gesture")
            }
            BubbleGestureAction.SLIDE_NEXT -> {
                connectionManager.sendPptNext("gesture")
            }
            BubbleGestureAction.SLIDE_PREV -> {
                connectionManager.sendPptPrev("gesture")
            }
            BubbleGestureAction.HIDE_PILL -> {
                configStore.update { it.copy(showIndicator = false) }
            }
        }
    }

    private fun showQuickMenu() {
        dismissQuickMenu()
        if (!attached || !Settings.canDrawOverlays(context)) return

        val density = context.resources.displayMetrics.density
        val isDark = when (currentConfig.themeMode) {
            ThemeMode.DARK -> true
            ThemeMode.LIGHT -> false
            ThemeMode.SYSTEM -> {
                val night = context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
                night != Configuration.UI_MODE_NIGHT_NO
            }
        }

        val surfaceBg = if (isDark) Color.parseColor("#2C2C2C") else Color.parseColor("#FFFFFF")
        val borderStroke = if (isDark) Color.parseColor("#3D3D3D") else Color.parseColor("#E5E5E5")
        val dividerColor = if (isDark) Color.parseColor("#383838") else Color.parseColor("#EAEAEA")
        val textColor = if (isDark) Color.WHITE else Color.parseColor("#1A1A1A")
        val accentColor = if (isDark) Color.parseColor("#60CDFF") else Color.parseColor("#0067C0")

        val container = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            val pad = (6 * density).roundToInt()
            setPadding(pad, pad, pad, pad)
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = 8f * density
                setColor(surfaceBg)
                setStroke((1f * density).roundToInt().coerceAtLeast(1), borderStroke)
            }
        }

        val header = TextView(context).apply {
            text = "PresenterSync Quick Menu"
            setTextColor(accentColor)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 11.5f)
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            val hp = (10 * density).roundToInt()
            val vp = (6 * density).roundToInt()
            setPadding(hp, vp, hp, (2 * density).roundToInt())
        }
        container.addView(header)

        if (currentConn.connected) {
            val recLabel = when (currentConn.recState) {
                1 -> "● REC ${currentConn.formattedRecElapsed()}"
                2 -> "❚❚ PAUSED ${currentConn.formattedRecElapsed()}"
                else -> "REC: OFF"
            }
            val streamLabel = if (currentConn.streamDropWarn) "⚠ STREAM DROP" else "Stream OK"
            val standbyLabel = if (currentConn.isStandby) " • BRB ON" else ""
            val timerLabel = if (currentConn.timerState != "stopped") {
                " • ${if (currentConn.timerState == "overtime") "OT " else "TMR "}${currentConn.formattedCountdown()}"
            } else ""
            val warnExtra = if (currentConn.voiceWhileMuted && currentConn.isMuted) "\n⚠ Mic signal detected while muted" else ""
            val telemetryBanner = TextView(context).apply {
                text = "$recLabel • $streamLabel$standbyLabel$timerLabel$warnExtra"
                setTextColor(
                    when {
                        currentConn.timerState == "overtime" -> Color.parseColor("#EF4444")
                        currentConn.isStandby -> Color.parseColor("#F59E0B")
                        currentConn.voiceWhileMuted && currentConn.isMuted -> Color.parseColor("#F59E0B")
                        currentConn.streamDropWarn -> Color.parseColor("#EF4444")
                        currentConn.recState == 1 -> Color.parseColor("#EF4444")
                        else -> if (isDark) Color.parseColor("#CBD5E1") else Color.parseColor("#475569")
                    }
                )
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 11f)
                val hp = (10 * density).roundToInt()
                setPadding(hp, 0, hp, (6 * density).roundToInt())
            }
            container.addView(telemetryBanner)
        }

        if (currentConn.connected && currentConn.isTallyOnly) {
            val tallyBanner = TextView(context).apply {
                text = "Read-Only Tally Mode (Controls Locked)"
                setTextColor(Color.parseColor("#F59E0B"))
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 11.5f)
                typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
                val hp = (10 * density).roundToInt()
                setPadding(hp, (4 * density).roundToInt(), hp, (6 * density).roundToInt())
            }
            container.addView(tallyBanner)
        }

        if (currentConn.connected && !currentConn.isTallyOnly) {
            val deckDivider = View(context).apply { setBackgroundColor(dividerColor) }
            container.addView(deckDivider, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, 1))

            val btnSurface = if (isDark) Color.parseColor("#383838") else Color.parseColor("#F1F5F9")
            val recSurface = if (currentConn.recState != 0) Color.parseColor("#DC2626") else btnSurface
            val recTextCol = if (currentConn.recState != 0) Color.WHITE else textColor

            fun addRowButton(row: LinearLayout, label: String, bgCol: Int, fgCol: Int, closeAfter: Boolean, onTap: () -> Unit): TextView {
                val tv = TextView(context).apply {
                    text = label
                    gravity = Gravity.CENTER
                    setTextColor(fgCol)
                    setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
                    typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
                    val vp = (8 * density).roundToInt()
                    setPadding((4 * density).roundToInt(), vp, (4 * density).roundToInt(), vp)
                    background = GradientDrawable().apply {
                        shape = GradientDrawable.RECTANGLE
                        cornerRadius = 6f * density
                        setColor(bgCol)
                    }
                    isClickable = true
                    isFocusable = false
                    setOnClickListener {
                        performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
                        onTap()
                        if (closeAfter) dismissQuickMenu()
                    }
                }
                val lp = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f).apply {
                    marginStart = (3 * density).roundToInt()
                    marginEnd = (3 * density).roundToInt()
                }
                row.addView(tv, lp)
                return tv
            }

            if (currentConn.usingBridge) {
                val deckRow = LinearLayout(context).apply {
                    orientation = LinearLayout.HORIZONTAL
                    val pad = (6 * density).roundToInt()
                    setPadding(pad, pad, pad, (3 * density).roundToInt())
                }
                addRowButton(deckRow, "◀ Prev", btnSurface, textColor, closeAfter = false) {
                    connectionManager.sendPptPrev("quick_menu")
                }
                var recBtn: TextView? = null
                recBtn = addRowButton(
                    deckRow,
                    label = if (currentConn.recState != 0) "⏹ Stop" else "⏺ Rec",
                    bgCol = recSurface,
                    fgCol = recTextCol,
                    closeAfter = false
                ) {
                    if (currentConn.recState == 0 || !currentConfig.confirmBeforeStopRecording) {
                        pendingStopRecordUntilMs = 0L
                        stopRecordResetRunnable?.let { handler.removeCallbacks(it) }
                        stopRecordResetRunnable = null
                        connectionManager.sendToggleRecord("quick_menu")
                        dismissQuickMenu()
                    } else {
                        val now = System.currentTimeMillis()
                        if (pendingStopRecordUntilMs > 0L && now < pendingStopRecordUntilMs) {
                            pendingStopRecordUntilMs = 0L
                            stopRecordResetRunnable?.let { handler.removeCallbacks(it) }
                            stopRecordResetRunnable = null
                            connectionManager.sendToggleRecord("quick_menu")
                            dismissQuickMenu()
                        } else {
                            pendingStopRecordUntilMs = now + STOP_RECORD_CONFIRM_WINDOW_MS
                            recBtn?.text = "Tap Stop (3s)"
                            (recBtn?.background as? GradientDrawable)?.setColor(Color.parseColor("#D97706"))
                            recBtn?.setTextColor(Color.WHITE)
                            stopRecordResetRunnable?.let { handler.removeCallbacks(it) }
                            val resetTask = Runnable {
                                stopRecordResetRunnable = null
                                if (quickMenuView != null && System.currentTimeMillis() >= pendingStopRecordUntilMs) {
                                    pendingStopRecordUntilMs = 0L
                                    recBtn?.text = if (currentConn.recState != 0) "⏹ Stop" else "⏺ Rec"
                                    (recBtn?.background as? GradientDrawable)?.setColor(recSurface)
                                    recBtn?.setTextColor(recTextCol)
                                }
                            }
                            stopRecordResetRunnable = resetTask
                            handler.postDelayed(resetTask, STOP_RECORD_CONFIRM_WINDOW_MS)
                        }
                    }
                }
                addRowButton(deckRow, "Next ▶", btnSurface, textColor, closeAfter = false) {
                    connectionManager.sendPptNext("quick_menu")
                }
                container.addView(deckRow, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT))
            }

            if (currentConn.usingBridge || currentConn.usingRelayFallback) {
                val dirRow = LinearLayout(context).apply {
                    orientation = LinearLayout.HORIZONTAL
                    val pad = (6 * density).roundToInt()
                    setPadding(pad, (3 * density).roundToInt(), pad, (3 * density).roundToInt())
                }
                val standbySurface = if (currentConn.isStandby) Color.parseColor("#D97706") else btnSurface
                val standbyTextCol = if (currentConn.isStandby) Color.WHITE else textColor
                addRowButton(
                    dirRow,
                    label = if (currentConn.recState == 2) "▶ Res" else "❚❚ Pause",
                    bgCol = btnSurface,
                    fgCol = textColor,
                    closeAfter = true
                ) {
                    connectionManager.sendPauseRecord("quick_menu")
                }
                addRowButton(dirRow, "Split", btnSurface, textColor, closeAfter = true) {
                    connectionManager.sendSplitRecord("quick_menu")
                }
                addRowButton(
                    dirRow,
                    label = if (currentConn.isStandby) "BRB ON" else "BRB",
                    bgCol = standbySurface,
                    fgCol = standbyTextCol,
                    closeAfter = true
                ) {
                    connectionManager.sendToggleStandby("quick_menu")
                }
                container.addView(dirRow, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT))
            }

            // 1-tap OBS Scene Transition (Preview <-> Program)
            val transRow = LinearLayout(context).apply {
                orientation = LinearLayout.HORIZONTAL
                val pad = (6 * density).roundToInt()
                setPadding(pad, (3 * density).roundToInt(), pad, (3 * density).roundToInt())
            }
            addRowButton(transRow, "⇄ Transition (Preview ↔ Program)", accentColor, Color.WHITE, closeAfter = true) {
                connectionManager.sendTransitionScene("quick_menu")
            }
            container.addView(transRow, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT))

            // Live Scene Switcher chips
            if (currentConn.scenes.isNotEmpty()) {
                val sceneScroll = android.widget.HorizontalScrollView(context).apply {
                    isHorizontalScrollBarEnabled = false
                }
                val sceneRow = LinearLayout(context).apply {
                    orientation = LinearLayout.HORIZONTAL
                    val pad = (6 * density).roundToInt()
                    setPadding(pad, (3 * density).roundToInt(), pad, (3 * density).roundToInt())
                }
                for (sceneName in currentConn.scenes) {
                    val isActive = sceneName == currentConn.activeScene
                    val chip = TextView(context).apply {
                        text = sceneName
                        setTextColor(if (isActive) Color.WHITE else textColor)
                        setTextSize(TypedValue.COMPLEX_UNIT_SP, 11.5f)
                        typeface = Typeface.create(Typeface.DEFAULT, if (isActive) Typeface.BOLD else Typeface.NORMAL)
                        val hp = (10 * density).roundToInt()
                        val vp = (6 * density).roundToInt()
                        setPadding(hp, vp, hp, vp)
                        background = GradientDrawable().apply {
                            shape = GradientDrawable.RECTANGLE
                            cornerRadius = 14f * density
                            setColor(if (isActive) accentColor else btnSurface)
                        }
                        isClickable = true
                        isFocusable = false
                        setOnClickListener {
                            performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
                            connectionManager.sendSwitchScene(sceneName, "quick_menu")
                            dismissQuickMenu()
                        }
                    }
                    val clp = LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT).apply {
                        marginStart = (3 * density).roundToInt()
                        marginEnd = (3 * density).roundToInt()
                    }
                    sceneRow.addView(chip, clp)
                }
                sceneScroll.addView(sceneRow)
                container.addView(sceneScroll, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT))
            }

            // Quick Timer controls (5m, 10m, 15m, Pause/Resume, Reset)
            val timerRow = LinearLayout(context).apply {
                orientation = LinearLayout.HORIZONTAL
                val pad = (6 * density).roundToInt()
                setPadding(pad, (3 * density).roundToInt(), pad, (3 * density).roundToInt())
            }
            addRowButton(timerRow, "5m", btnSurface, textColor, closeAfter = false) {
                connectionManager.sendTimerCommand("timer_start", 300, "quick_menu")
            }
            addRowButton(timerRow, "10m", btnSurface, textColor, closeAfter = false) {
                connectionManager.sendTimerCommand("timer_start", 600, "quick_menu")
            }
            addRowButton(timerRow, "15m", btnSurface, textColor, closeAfter = false) {
                connectionManager.sendTimerCommand("timer_start", 900, "quick_menu")
            }
            addRowButton(
                timerRow,
                label = if (currentConn.timerState == "paused") "▶" else "❚❚",
                bgCol = btnSurface,
                fgCol = textColor,
                closeAfter = false
            ) {
                connectionManager.sendTimerCommand("timer_pause", 0, "quick_menu")
            }
            addRowButton(timerRow, "↺", btnSurface, textColor, closeAfter = false) {
                connectionManager.sendTimerCommand("timer_reset", 0, "quick_menu")
            }
            container.addView(timerRow, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT))

            // Quick Stage Nudge buttons
            if (currentConn.usingBridge || currentConn.usingRelayFallback) {
                val nudgeRow = LinearLayout(context).apply {
                    orientation = LinearLayout.HORIZONTAL
                    val pad = (6 * density).roundToInt()
                    setPadding(pad, (3 * density).roundToInt(), pad, pad)
                }
                for (nudgeMsg in com.saabithjiffry.presentersync.remote.config.QuickNudgePresetHelper.resolve(currentConfig.quickNudgePresets, currentConn.quickNudges, 3)) {
                    addRowButton(nudgeRow, nudgeMsg, btnSurface, textColor, closeAfter = true) {
                        connectionManager.sendStageNudge(nudgeMsg)
                    }
                }
                container.addView(nudgeRow, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT))
            }
        }

        fun addMenuRow(label: String, onClick: () -> Unit) {
            val divider = View(context).apply { setBackgroundColor(dividerColor) }
            container.addView(divider, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, 1))

            val row = TextView(context).apply {
                text = label
                setTextColor(textColor)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 13.5f)
                val hp = (12 * density).roundToInt()
                val vp = (10 * density).roundToInt()
                setPadding(hp, vp, hp, vp)
                isClickable = true
                isFocusable = false
                setOnClickListener {
                    dismissQuickMenu()
                    onClick()
                }
            }
            container.addView(row, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT))
        }

        addMenuRow(if (currentConn.isMuted) "Unmute Mic (Currently MUTED)" else "Mute Mic (Currently LIVE)") {
            connectionManager.toggleMuteFromHud()
        }
        addMenuRow("Reconnect Host") {
            connectionManager.reconnectNow()
            Toast.makeText(context, "Reconnecting PresenterSync...", Toast.LENGTH_SHORT).show()
        }
        addMenuRow("Lock Pill Position: ${if (currentConfig.lockHudPosition) "LOCKED" else "UNLOCKED"}") {
            configStore.update { it.copy(lockHudPosition = !it.lockHudPosition) }
        }
        addMenuRow("Show Text Label: ${if (currentConfig.showText) "ON" else "OFF"}") {
            configStore.update { it.copy(showText = !it.showText) }
        }
        addMenuRow("Enable Click-Through Mode") {
            configStore.update { it.copy(hudClickThrough = true) }
        }
        addMenuRow("Flip Opposite Corner") {
            val lp = layoutParams ?: return@addMenuRow
            val pv = pillView ?: return@addMenuRow
            val bounds = ScreenBoundsCalculator.getSafeBoundsPx(context, windowManager)
            val flipped = ScreenBoundsCalculator.computeOppositeCornerFlip(lp.x, lp.y, lp.width, lp.height, bounds)
            lp.x = flipped.x
            lp.y = flipped.y
            try { windowManager.updateViewLayout(pv, lp) } catch (_: Exception) {}
            val (rx, ry) = ScreenBoundsCalculator.computePositionRatios(lp.x, lp.y, bounds, lp.width, lp.height)
            configStore.update { it.copy(savedX = lp.x, savedY = lp.y, savedXRatio = rx, savedYRatio = ry) }
        }
        addMenuRow("Hide Floating Pill") {
            configStore.update { it.copy(showIndicator = false) }
        }
        addMenuRow("Open Full Settings...") {
            openSettingsActivity()
        }

        if (ArcadeVaultManager.isUnlocked.value) {
            val vaultDivider = View(context).apply { setBackgroundColor(dividerColor) }
            container.addView(vaultDivider, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, 1))
            for (game in ArcadeVaultManager.games) {
                addMenuRow("${game.badge}: ${game.title}") {
                    onLaunchArcadeGame(game.id)
                }
            }
        }

        // Hidden-in-plain-sight Easter Egg trigger: single tap is intentionally a strict NO-OP
        // so Smart Boards remain 100% protected mid-lecture; gated by Sector Z Vault clearance.
        val easterDivider = View(context).apply { setBackgroundColor(dividerColor) }
        container.addView(easterDivider, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, 1))

        val easterWrap = FrameLayout(context).apply {
            tag = "quick_menu_easter_row"
            contentDescription = "Try at your own risk"
            minimumHeight = (44 * density).roundToInt()
            isClickable = true
            isFocusable = false
        }
        val easterLabel = TextView(context).apply {
            text = "Try at your own risk"
            setTextColor(if (isDark) Color.parseColor("#94A3B8") else Color.parseColor("#64748B"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12.5f)
            setTypeface(typeface, Typeface.ITALIC)
            val hp = (12 * density).roundToInt()
            val vp = (11 * density).roundToInt()
            setPadding(hp, vp, hp, vp)
            gravity = Gravity.CENTER_VERTICAL
        }
        easterWrap.addView(
            easterLabel,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.WRAP_CONTENT,
                Gravity.CENTER_VERTICAL
            )
        )
        val easterHairline = View(context).apply {
            setBackgroundColor(accentColor)
            visibility = View.INVISIBLE
            scaleX = 0f
            pivotX = 0f
        }
        easterWrap.addView(
            easterHairline,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                (2 * density).roundToInt().coerceAtLeast(2),
                Gravity.BOTTOM
            )
        )

        val maxHoldSlopPx = max(ViewConfiguration.get(context).scaledTouchSlop.toFloat(), 56f * density)
        var holdDownRawX = 0f
        var holdDownRawY = 0f
        var holdTriggered = false

        fun cancelSecretHold() {
            easterHoldRunnable?.let { handler.removeCallbacks(it) }
            easterHoldRunnable = null
            easterProgressRunnable?.let { handler.removeCallbacks(it) }
            easterProgressRunnable = null
            easterHairline.visibility = View.INVISIBLE
            easterHairline.scaleX = 0f
        }

        easterWrap.setOnTouchListener { v, ev ->
            when (ev.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    cancelSecretHold()
                    val holdStartMs = SystemClock.uptimeMillis()
                    holdDownRawX = ev.rawX
                    holdDownRawY = ev.rawY
                    holdTriggered = false
                    v.parent?.requestDisallowInterceptTouchEvent(true)

                    val triggerRun = Runnable {
                        holdTriggered = true
                        cancelSecretHold()
                        v.performHapticFeedback(HapticFeedbackConstants.LONG_PRESS)
                        dismissQuickMenu()
                        if (ArcadeVaultManager.isUnlocked.value) {
                            onLaunchEasterSnake()
                        } else {
                            Toast.makeText(context, ArcadeVaultManager.nextClue(), Toast.LENGTH_LONG).show()
                        }
                    }
                    val progressRun = object : Runnable {
                        override fun run() {
                            if (holdTriggered || quickMenuView == null) return
                            val elapsed = SystemClock.uptimeMillis() - holdStartMs
                            if (elapsed >= AppConstants.SECRET_SNAKE_HINT_DELAY_MS) {
                                val span = (AppConstants.SECRET_SNAKE_HOLD_MS - AppConstants.SECRET_SNAKE_HINT_DELAY_MS)
                                    .coerceAtLeast(1L).toFloat()
                                val frac = ((elapsed - AppConstants.SECRET_SNAKE_HINT_DELAY_MS) / span).coerceIn(0f, 1f)
                                easterHairline.visibility = View.VISIBLE
                                easterHairline.scaleX = frac
                            }
                            if (elapsed < AppConstants.SECRET_SNAKE_HOLD_MS) {
                                handler.postDelayed(this, 33L)
                            }
                        }
                    }
                    easterHoldRunnable = triggerRun
                    easterProgressRunnable = progressRun
                    handler.postDelayed(triggerRun, AppConstants.SECRET_SNAKE_HOLD_MS)
                    handler.postDelayed(progressRun, AppConstants.SECRET_SNAKE_HINT_DELAY_MS)
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    if (!holdTriggered &&
                        (abs(ev.rawX - holdDownRawX) > maxHoldSlopPx || abs(ev.rawY - holdDownRawY) > maxHoldSlopPx)
                    ) {
                        cancelSecretHold()
                        v.parent?.requestDisallowInterceptTouchEvent(false)
                    }
                    true
                }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                    if (!holdTriggered) {
                        cancelSecretHold()
                    }
                    v.parent?.requestDisallowInterceptTouchEvent(false)
                    true
                }
                else -> false
            }
        }
        container.addView(easterWrap, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT))

        val bounds = ScreenBoundsCalculator.getSafeBoundsPx(context, windowManager)
        val maxMenuW = (bounds.width - (16 * density).roundToInt()).coerceAtLeast((180 * density).roundToInt())
        val menuW = (248 * density).roundToInt().coerceAtMost(maxMenuW)
        container.measure(
            View.MeasureSpec.makeMeasureSpec(menuW, View.MeasureSpec.EXACTLY),
            View.MeasureSpec.makeMeasureSpec(0, View.MeasureSpec.UNSPECIFIED)
        )
        val maxMenuH = (bounds.height - (16 * density).roundToInt()).coerceAtLeast((160 * density).roundToInt())
        val menuH = container.measuredHeight.coerceIn((160 * density).roundToInt().coerceAtMost(maxMenuH), maxMenuH)

        val outerBg = container.background
        container.background = null
        val menuRoot = ScrollView(context).apply {
            isVerticalScrollBarEnabled = true
            background = outerBg
            addView(
                container,
                android.view.ViewGroup.LayoutParams(
                    android.view.ViewGroup.LayoutParams.MATCH_PARENT,
                    android.view.ViewGroup.LayoutParams.WRAP_CONTENT
                )
            )
        }

        val (anchor, pillH) = currentAnchorForToast()
        val gap = (8 * density).roundToInt()
        val targetX = anchor.x.coerceIn(bounds.left, (bounds.right - menuW).coerceAtLeast(bounds.left))
        val preferAbove = anchor.y - menuH - gap
        val rawY = if (preferAbove >= bounds.top) preferAbove else (anchor.y + pillH + gap)
        val targetY = rawY.coerceIn(bounds.top, (bounds.bottom - menuH).coerceAtLeast(bounds.top))

        val menuParams = WindowManager.LayoutParams(
            menuW,
            menuH,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_WATCH_OUTSIDE_TOUCH or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                (if (currentConfig.hideFromScreenCapture) WindowManager.LayoutParams.FLAG_SECURE else 0),
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = targetX
            y = targetY
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                layoutInDisplayCutoutMode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS
                } else {
                    WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
                }
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                fitInsetsTypes = 0
            }
        }

        menuRoot.setOnTouchListener { _, ev ->
            if (ev.actionMasked == MotionEvent.ACTION_OUTSIDE) {
                dismissQuickMenu()
                true
            } else {
                false
            }
        }

        runCatching {
            windowManager.addView(menuRoot, menuParams)
            quickMenuView = menuRoot
            quickMenuParams = menuParams
        }
    }

    private fun dismissQuickMenu() {
        pendingStopRecordUntilMs = 0L
        stopRecordResetRunnable?.let { handler.removeCallbacks(it) }
        stopRecordResetRunnable = null
        easterHoldRunnable?.let { handler.removeCallbacks(it) }
        easterHoldRunnable = null
        easterProgressRunnable?.let { handler.removeCallbacks(it) }
        easterProgressRunnable = null
        val mv = quickMenuView ?: return
        quickMenuView = null
        quickMenuParams = null
        runCatching { windowManager.removeViewImmediate(mv) }
    }

    fun flashPill(durationMs: Long = 1200L) {
        handler.post {
            val view = pillView ?: return@post
            if (!attached || !currentConfig.showIndicator) return@post
            resetIdleDimTimer(wakeNow = true)
            val seq = ++flashSeq
            val safeDur = durationMs.coerceIn(300L, 5000L)
            val step = (safeDur / 4L).coerceAtLeast(75L)
            view.setFlashHighlight(true)
            handler.postDelayed({ if (flashSeq == seq) pillView?.setFlashHighlight(false) }, step)
            handler.postDelayed({ if (flashSeq == seq) pillView?.setFlashHighlight(true) }, step * 2)
            handler.postDelayed({ if (flashSeq == seq) pillView?.setFlashHighlight(false) }, step * 4)
        }
    }

    private fun openSettingsActivity() {
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        context.startActivity(intent)
    }

    private fun startBreathing() {
        val aggressive = currentConfig.aggressivePulse
        if (breathingActive && breathingAggressive == aggressive) return
        handler.removeCallbacks(breathRunnable)
        breathingActive = true
        breathingAggressive = aggressive
        breathDir = if (aggressive) {
            -AppConstants.PULSE_STEP_AGGRESSIVE
        } else {
            -AppConstants.PULSE_STEP_NORMAL
        }
        val interval = if (aggressive) {
            AppConstants.PULSE_INTERVAL_AGGRESSIVE_MS
        } else {
            AppConstants.PULSE_INTERVAL_NORMAL_MS
        }
        handler.postDelayed(breathRunnable, interval)
    }

    private fun stopBreathing() {
        breathingActive = false
        handler.removeCallbacks(breathRunnable)
    }

    @VisibleForTesting
    internal fun openQuickMenuForTesting(): View? {
        dismissQuickMenu()
        showQuickMenu()
        return quickMenuView
    }

    @VisibleForTesting
    internal fun dismissQuickMenuForTesting() {
        dismissQuickMenu()
    }

    @VisibleForTesting
    internal fun isHiddenForEasterEggForTesting(): Boolean = hiddenForEasterEgg

    @VisibleForTesting
    internal fun isPillAttachedForTesting(): Boolean = pillView != null

    @VisibleForTesting
    internal fun currentPillViewForTesting(): MicPillCanvasView? = pillView

    companion object {
        const val PTT_HOLD_THRESHOLD_MS = 300L
        const val MUTE_TRANSITION_DURATION_MS = 160L
        const val STOP_RECORD_CONFIRM_WINDOW_MS = 3000L

        fun computeMuteTransitionPulseScale(fraction: Float): Float {
            return 1f + 0.05f * sin(Math.PI * fraction.coerceIn(0f, 1f)).toFloat()
        }

        fun computeOverlayFlags(
            baseFlags: Int,
            wantPassThrough: Boolean,
            wantKeepScreenOn: Boolean,
            hideFromScreenCapture: Boolean
        ): Int {
            var flags = baseFlags
            flags = if (wantPassThrough) {
                flags or WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE
            } else {
                flags and WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE.inv()
            }
            flags = if (wantKeepScreenOn) {
                flags or WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
            } else {
                flags and WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON.inv()
            }
            flags = if (hideFromScreenCapture) {
                flags or WindowManager.LayoutParams.FLAG_SECURE
            } else {
                flags and WindowManager.LayoutParams.FLAG_SECURE.inv()
            }
            return flags
        }
    }
}

internal class FloatingPillTouchController(
    private val scheduler: GestureScheduler,
    private val clockMs: () -> Long,
    private val onGestureAction: (String, BubbleGestureAction) -> Unit,
    private val onHoldStageUpdate: (BubbleHoldStage, Float) -> Unit,
    private val onPttActivated: () -> Unit,
    private val onPttReleased: () -> Unit
) {
    private var isTouchDown = false
    private var movedPastSlop = false
    private var pttPendingToken: Any? = null
    var isPttActive: Boolean = false
        private set

    val recognizer = BubbleGestureRecognizer(
        scheduler = scheduler,
        clockMs = clockMs,
        listener = object : BubbleGestureRecognizer.Listener {
            override fun onActionTriggered(gestureLabel: String, action: BubbleGestureAction) {
                onGestureAction.invoke(gestureLabel, action)
            }

            override fun onHoldStageChanged(stage: BubbleHoldStage, progressFraction: Float) {
                onHoldStageUpdate.invoke(stage, progressFraction)
            }
        }
    )

    fun onDown(cfg: RemoteConfig, isMuted: Boolean) {
        cancelPendingPtt()
        isTouchDown = true
        movedPastSlop = false
        isPttActive = false

        val canArmPtt = cfg.enablePushToTalk && cfg.enableHudClickActions && isMuted
        if (canArmPtt) {
            pttPendingToken = scheduler.schedule(FloatingMicOverlayManager.PTT_HOLD_THRESHOLD_MS) {
                pttPendingToken = null
                if (!isTouchDown || movedPastSlop || isPttActive) return@schedule
                isPttActive = true
                recognizer.onCancel()
                onPttActivated()
            }
        }
        recognizer.onDown(cfg.toBubbleGestureConfig())
    }

    fun onDragCancelled() {
        cancelPendingPtt()
        movedPastSlop = true
        if (isPttActive) {
            isPttActive = false
            onPttReleased()
        }
        recognizer.onDragCancelledGesture()
    }

    fun onUp() {
        cancelPendingPtt()
        isTouchDown = false
        if (isPttActive) {
            isPttActive = false
            onPttReleased()
        } else {
            recognizer.onUp()
        }
    }

    fun onCancel() {
        cancelPendingPtt()
        isTouchDown = false
        if (isPttActive) {
            isPttActive = false
            onPttReleased()
        }
        recognizer.onCancel()
    }

    private fun cancelPendingPtt() {
        pttPendingToken?.let { scheduler.cancel(it) }
        pttPendingToken = null
    }
}
