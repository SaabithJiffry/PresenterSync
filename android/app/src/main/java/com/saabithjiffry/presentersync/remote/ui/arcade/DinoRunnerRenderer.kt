package com.saabithjiffry.presentersync.remote.ui.arcade

import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.view.HapticFeedbackConstants
import android.view.KeyEvent
import android.view.MotionEvent
import com.saabithjiffry.presentersync.remote.config.HudColorPalette
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

class DinoRunnerOverlayView(
    context: Context,
    private val engine: DinoRunnerEngine,
    onExitRequested: () -> Unit,
    onStateInteracted: () -> Unit = {},
    onMuteKeyEvent: (KeyEvent) -> Boolean = { false }
) : ArcadeCanvasBaseView(context, onExitRequested, onStateInteracted, onMuteKeyEvent) {

    private val cabRect = RectF()
    private val tmpRect = RectF()
    private val paintFill = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.FILL }
    private val paintStroke = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeCap = Paint.Cap.ROUND
    }
    private val labelPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        textAlign = Paint.Align.CENTER
        isFakeBoldText = true
    }

    private var duckPointerId = -1
    private var jumpPointerId = -1

    override fun buildScoreboardBadge(): String = "DINO RUNNER"

    override fun buildScoreboardStats(): String =
        "Score ${engine.score.toString().padStart(5, '0')} · Best ${engine.highScore.toString().padStart(5, '0')}"

    override fun buildExtraChipLabel(): String = if (engine.duckHeld) "Standing" else "Duck"

    override fun buildPauseTitle(): String = "DINO PAUSED"

    override fun buildPauseSubtitle(): String =
        "Tap Right half to Jump (Hold=High) · Hold Left half to Duck/Fast-Fall"

    override fun buildGameOverSubtitle(): String =
        "Score ${engine.score.toString().padStart(5, '0')} · Best ${engine.highScore.toString().padStart(5, '0')}"

    override fun isGamePaused(): Boolean = engine.phase == DinoRunnerPhase.PAUSED

    override fun isGameOver(): Boolean = engine.phase == DinoRunnerPhase.GAME_OVER

    override fun onExtraTopAction() {
        engine.setDuck(!engine.duckHeld)
    }

    override fun onTogglePause() {
        engine.togglePause()
    }

    override fun onRestartGame() {
        engine.resetMatch()
    }

    override fun onGameKey(keyCode: Int, isDown: Boolean, event: KeyEvent): Boolean {
        when (keyCode) {
            KeyEvent.KEYCODE_SPACE, KeyEvent.KEYCODE_DPAD_UP, KeyEvent.KEYCODE_W -> {
                if (isDown && event.repeatCount == 0) {
                    engine.onJumpDown()
                } else if (!isDown) {
                    engine.onJumpUp()
                }
                return true
            }
            KeyEvent.KEYCODE_DPAD_DOWN, KeyEvent.KEYCODE_S -> {
                engine.setDuck(isDown)
                return true
            }
            KeyEvent.KEYCODE_P -> {
                if (isDown && event.repeatCount == 0) engine.togglePause()
                return true
            }
            KeyEvent.KEYCODE_R -> {
                if (isDown && event.repeatCount == 0) engine.resetMatch()
                return true
            }
        }
        return false
    }

    override fun onGameTouch(event: MotionEvent): Boolean {
        if (engine.phase == DinoRunnerPhase.GAME_OVER) {
            if (event.actionMasked == MotionEvent.ACTION_DOWN) {
                engine.resetMatch()
                return true
            }
            return false
        }
        if (engine.phase != DinoRunnerPhase.PLAYING) return false

        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN, MotionEvent.ACTION_POINTER_DOWN -> {
                val idx = event.actionIndex
                val pid = event.getPointerId(idx)
                val x = event.getX(idx)
                if (x < width * 0.36f) {
                    duckPointerId = pid
                    engine.setDuck(true)
                } else {
                    jumpPointerId = pid
                    performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP)
                    engine.onJumpDown()
                }
                return true
            }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_POINTER_UP -> {
                val idx = event.actionIndex
                val pid = event.getPointerId(idx)
                if (pid == jumpPointerId) {
                    jumpPointerId = -1
                    engine.onJumpUp()
                }
                if (pid == duckPointerId) {
                    duckPointerId = -1
                    engine.setDuck(false)
                }
                return true
            }
            MotionEvent.ACTION_CANCEL -> {
                jumpPointerId = -1
                duckPointerId = -1
                engine.onJumpUp()
                engine.setDuck(false)
                return true
            }
        }
        return false
    }

    override fun onGameFrameRender(
        canvas: Canvas,
        palette: HudColorPalette,
        isDark: Boolean,
        opacity: Int
    ) {
        val d = density
        val sc = min((width - 24f * d) / DinoRunnerEngine.WORLD_W, (height - 140f * d) / DinoRunnerEngine.WORLD_H).coerceAtLeast(0.42f)
        val cw = DinoRunnerEngine.WORLD_W * sc
        val ch = DinoRunnerEngine.WORLD_H * sc
        val ox = (width - cw) * 0.5f
        val oy = max(92f * d, (height - ch) * 0.5f)

        paintFill.color = 0xEE0B1220.toInt()
        cabRect.set(ox, oy, ox + cw, oy + ch)
        canvas.drawRoundRect(cabRect, 14f * d, 14f * d, paintFill)

        paintStroke.color = if (engine.milestoneTimer > 0f) 0xFF10B981.toInt() else 0xAA38BDF8.toInt()
        paintStroke.strokeWidth = 2f * d
        canvas.drawRoundRect(cabRect, 14f * d, 14f * d, paintStroke)

        val gy = oy + DinoRunnerEngine.GROUND_Y * sc
        paintStroke.color = 0xFF64748B.toInt()
        paintStroke.strokeWidth = 2f * sc
        canvas.drawLine(ox + 16f * sc, gy, ox + (DinoRunnerEngine.WORLD_W - 16f) * sc, gy, paintStroke)

        var tx = -engine.groundOffset
        paintStroke.strokeWidth = 1.4f * sc
        while (tx < DinoRunnerEngine.WORLD_W - 24f) {
            if (tx >= 16f) {
                canvas.drawLine(ox + tx * sc, gy + 6f * sc, ox + (tx + 12f) * sc, gy + 6f * sc, paintStroke)
            }
            tx += 48f
        }

        for (ob in engine.obstacles) {
            val rx = ox + ob.x * sc
            val ry = oy + ob.y * sc
            val rw = ob.w * sc
            val rh = ob.h * sc
            if (ob.kind == "flyer") {
                paintFill.color = 0xFFF59E0B.toInt()
                tmpRect.set(rx + 4f * sc, ry + 7f * sc, rx + rw - 4f * sc, ry + 17f * sc)
                canvas.drawRoundRect(tmpRect, 4f * sc, 4f * sc, paintFill)
                val wy = if (sin(ob.flapPhase) >= 0f) ry else ry + 12f * sc
                paintFill.color = 0xFFFDE047.toInt()
                tmpRect.set(rx + 12f * sc, wy, rx + 26f * sc, wy + 9f * sc)
                canvas.drawRoundRect(tmpRect, 3f * sc, 3f * sc, paintFill)
            } else {
                paintFill.color = 0xFF22C55E.toInt()
                tmpRect.set(rx + rw * 0.28f, ry, rx + rw * 0.72f, ry + rh)
                canvas.drawRoundRect(tmpRect, 4f * sc, 4f * sc, paintFill)
                tmpRect.set(rx, ry + rh * 0.28f, rx + rw * 0.28f, ry + rh * 0.60f)
                canvas.drawRoundRect(tmpRect, 3f * sc, 3f * sc, paintFill)
                tmpRect.set(rx + rw * 0.72f, ry + rh * 0.18f, rx + rw, ry + rh * 0.52f)
                canvas.drawRoundRect(tmpRect, 3f * sc, 3f * sc, paintFill)
            }
        }

        val isCrouch = engine.onGround && engine.duckHeld
        val dx = ox + DinoRunnerEngine.DINO_X * sc
        val accent = if (isMicMuted) 0xFFEF4444.toInt() else 0xFF38BDF8.toInt()
        if (isCrouch) {
            val dy = oy + (DinoRunnerEngine.GROUND_Y - DinoRunnerEngine.DUCK_H) * sc
            paintFill.color = accent
            tmpRect.set(dx, dy + 4f * sc, dx + 44f * sc, dy + 22f * sc)
            canvas.drawRoundRect(tmpRect, 5f * sc, 5f * sc, paintFill)
            paintFill.color = 0xFFF8FAFC.toInt()
            tmpRect.set(dx + 32f * sc, dy, dx + 54f * sc, dy + 14f * sc)
            canvas.drawRoundRect(tmpRect, 4f * sc, 4f * sc, paintFill)
        } else {
            val dy = oy + engine.dinoY * sc
            paintFill.color = accent
            tmpRect.set(dx, dy + 18f * sc, dx + 12f * sc, dy + 28f * sc)
            canvas.drawRoundRect(tmpRect, 3f * sc, 3f * sc, paintFill)
            tmpRect.set(dx + 8f * sc, dy + 14f * sc, dx + 30f * sc, dy + 38f * sc)
            canvas.drawRoundRect(tmpRect, 6f * sc, 6f * sc, paintFill)
            paintFill.color = 0xFFF8FAFC.toInt()
            tmpRect.set(dx + 18f * sc, dy, dx + 40f * sc, dy + 18f * sc)
            canvas.drawRoundRect(tmpRect, 5f * sc, 5f * sc, paintFill)
            val lH = if (engine.onGround && engine.legFrame == 0) 10f * sc else 13f * sc
            val rH = if (engine.onGround && engine.legFrame == 1) 10f * sc else 13f * sc
            canvas.drawRect(dx + 11f * sc, dy + 35f * sc, dx + 16f * sc, dy + 35f * sc + lH, paintFill)
            canvas.drawRect(dx + 22f * sc, dy + 35f * sc, dx + 27f * sc, dy + 35f * sc + rH, paintFill)
        }

        if (engine.milestoneTimer > 0f) {
            labelPaint.color = 0xFF10B981.toInt()
            labelPaint.textSize = 14f * sc
            canvas.drawText("MILESTONE ${(engine.lastMilestone).toString().padStart(5, '0')}!", ox + cw * 0.5f, oy + 32f * sc, labelPaint)
        }
    }
}
