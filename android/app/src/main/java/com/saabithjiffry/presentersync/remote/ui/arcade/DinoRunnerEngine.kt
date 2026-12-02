package com.saabithjiffry.presentersync.remote.ui.arcade

import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.random.Random

enum class DinoRunnerPhase {
    IDLE, PLAYING, PAUSED, GAME_OVER
}

data class DinoObstacle(
    val kind: String,
    var x: Float,
    val y: Float,
    val w: Float,
    val h: Float,
    var flapPhase: Float = 0f
)

data class DinoHitbox(val x: Float, val y: Float, val w: Float, val h: Float)

class DinoRunnerEngine(
    private val onNewHighScore: (Int) -> Unit = {}
) {
    companion object {
        const val WORLD_W = 720f
        const val WORLD_H = 260f
        const val GROUND_Y = 214f
        const val DINO_X = 76f
        const val STAND_W = 40f
        const val STAND_H = 48f
        const val DUCK_W = 54f
        const val DUCK_H = 26f
        const val JUMP_VY = -640f
        const val GRAVITY = 1950f
        const val CUTOFF_GRAV_MUL = 2.6f
        const val FAST_FALL_GRAV_MUL = 3.4f
        const val COYOTE_SEC = 0.080f
        const val JUMP_BUFFER_SEC = 0.100f
        const val BASE_SPEED = 315f
        const val MAX_SPEED = 680f
        const val HITBOX_INSET_X = 6f
        const val HITBOX_INSET_Y = 5f

        fun computeMinGap(speed: Float, obstacleWidth: Float = 28f): Float {
            return speed * 0.48f + obstacleWidth + 140f
        }
    }

    var phase: DinoRunnerPhase = DinoRunnerPhase.IDLE
        private set
    var widthPx: Int = 1080
        private set
    var heightPx: Int = 1920
        private set
    var density: Float = 2f
        private set

    var dinoY: Float = GROUND_Y - STAND_H
        private set
    var dinoVy: Float = 0f
        private set
    var onGround: Boolean = true
        private set
    var duckHeld: Boolean = false
        private set
    var jumpHeld: Boolean = false
        private set
    var legFrame: Int = 0
        private set

    var speed: Float = BASE_SPEED
        private set
    var distance: Float = 0f
        private set
    var score: Int = 0
        private set
    var highScore: Int = 0
        private set
    var lastMilestone: Int = 0
        private set
    var milestoneTimer: Float = 0f
        private set
    var groundOffset: Float = 0f
        private set

    val obstacles = mutableListOf<DinoObstacle>()
    private var coyoteTimer: Float = COYOTE_SEC
    private var jumpBufferTimer: Float = 0f
    private var legTimer: Float = 0f
    private var distSinceSpawn: Float = 0f
    private var nextGapDist: Float = 260f

    fun startNewSession(widthPx: Int, heightPx: Int, screenDensity: Float, initialHighScore: Int) {
        this.widthPx = max(1, widthPx)
        this.heightPx = max(1, heightPx)
        this.density = screenDensity.coerceAtLeast(1f)
        this.highScore = max(0, initialHighScore)
        resetMatch()
    }

    fun updateDisplayMetrics(widthPx: Int, heightPx: Int, screenDensity: Float) {
        this.widthPx = max(1, widthPx)
        this.heightPx = max(1, heightPx)
        this.density = screenDensity.coerceAtLeast(1f)
    }

    fun resetMatch() {
        phase = DinoRunnerPhase.PLAYING
        dinoY = GROUND_Y - STAND_H
        dinoVy = 0f
        onGround = true
        jumpHeld = false
        duckHeld = false
        coyoteTimer = COYOTE_SEC
        jumpBufferTimer = 0f
        legTimer = 0f
        legFrame = 0
        speed = BASE_SPEED
        distance = 0f
        score = 0
        lastMilestone = 0
        milestoneTimer = 0f
        obstacles.clear()
        distSinceSpawn = 0f
        nextGapDist = 260f
        groundOffset = 0f
    }

    fun togglePause() {
        if (phase == DinoRunnerPhase.GAME_OVER || phase == DinoRunnerPhase.IDLE) return
        phase = if (phase == DinoRunnerPhase.PAUSED) DinoRunnerPhase.PLAYING else DinoRunnerPhase.PAUSED
    }

    fun stop() {
        phase = DinoRunnerPhase.IDLE
        jumpHeld = false
        duckHeld = false
    }

    fun onJumpDown() {
        when (phase) {
            DinoRunnerPhase.GAME_OVER -> resetMatch()
            DinoRunnerPhase.PAUSED -> phase = DinoRunnerPhase.PLAYING
            DinoRunnerPhase.PLAYING -> {
                jumpHeld = true
                jumpBufferTimer = JUMP_BUFFER_SEC
                tryConsumeJump()
            }
            DinoRunnerPhase.IDLE -> Unit
        }
    }

    fun onJumpUp() {
        jumpHeld = false
    }

    fun setDuck(down: Boolean) {
        duckHeld = down
    }

    private fun tryConsumeJump(): Boolean {
        if (jumpBufferTimer > 0f && (onGround || coyoteTimer > 0f)) {
            dinoVy = JUMP_VY
            onGround = false
            coyoteTimer = 0f
            jumpBufferTimer = 0f
            return true
        }
        return false
    }

    fun getRunnerHitbox(): DinoHitbox {
        val isCrouch = onGround && duckHeld
        val w = if (isCrouch) DUCK_W else STAND_W
        val h = if (isCrouch) DUCK_H else STAND_H
        val topY = if (isCrouch) (GROUND_Y - DUCK_H) else dinoY
        return DinoHitbox(
            x = DINO_X + HITBOX_INSET_X,
            y = topY + HITBOX_INSET_Y,
            w = max(4f, w - HITBOX_INSET_X * 2f),
            h = max(4f, h - HITBOX_INSET_Y * 2f)
        )
    }

    fun spawnObstacleForTest(kind: String, x: Float, y: Float? = null, w: Float = 28f, h: Float = 40f) {
        obstacles.add(DinoObstacle(kind, x, y ?: (GROUND_Y - h), w, h, 0f))
    }

    private fun spawnNextObstacle() {
        val canFly = score >= 150
        val pick = Random.nextInt(if (canFly) 5 else 3)
        val obs = when (pick) {
            0 -> DinoObstacle("cactus_s", WORLD_W + 24f, GROUND_Y - 36f, 24f, 36f)
            1 -> DinoObstacle("cactus_t", WORLD_W + 24f, GROUND_Y - 50f, 28f, 50f)
            2 -> DinoObstacle("cactus_c", WORLD_W + 24f, GROUND_Y - 40f, 52f, 40f)
            else -> {
                val fy = when (Random.nextInt(3)) {
                    0 -> GROUND_Y - 34f
                    1 -> GROUND_Y - 62f
                    else -> GROUND_Y - 94f
                }
                DinoObstacle("flyer", WORLD_W + 24f, fy, 42f, 24f)
            }
        }
        obstacles.add(obs)
        val minGap = computeMinGap(speed, obs.w)
        nextGapDist = minGap + Random.nextFloat() * 180f
        distSinceSpawn = 0f
    }

    fun step(dtSec: Float, autoSpawn: Boolean = true) {
        if (phase != DinoRunnerPhase.PLAYING) return
        val d = dtSec.coerceIn(0.0005f, 0.05f)

        if (milestoneTimer > 0f) milestoneTimer = max(0f, milestoneTimer - d)
        if (jumpBufferTimer > 0f) jumpBufferTimer = max(0f, jumpBufferTimer - d)

        if (onGround) {
            coyoteTimer = COYOTE_SEC
            legTimer += d
            if (legTimer >= 0.095f) {
                legTimer = 0f
                legFrame = 1 - legFrame
            }
        } else {
            coyoteTimer = max(0f, coyoteTimer - d)
        }

        tryConsumeJump()

        if (!onGround) {
            val gMul = when {
                duckHeld -> FAST_FALL_GRAV_MUL
                !jumpHeld && dinoVy < 0f -> CUTOFF_GRAV_MUL
                else -> 1f
            }
            dinoVy += GRAVITY * gMul * d
            if (duckHeld && dinoVy < 340f) {
                dinoVy = 340f
            }
            dinoY += dinoVy * d
            val standTop = GROUND_Y - STAND_H
            if (dinoY >= standTop) {
                dinoY = standTop
                dinoVy = 0f
                onGround = true
                coyoteTimer = COYOTE_SEC
                tryConsumeJump()
            }
        }

        val dx = speed * d
        distance += dx
        distSinceSpawn += dx
        groundOffset = (groundOffset + dx) % 48f

        val nextScore = (distance / 14f).toInt()
        if (nextScore > score) {
            score = nextScore
            if (score > highScore) {
                highScore = score
                onNewHighScore(highScore)
            }
            val ms = (score / 100) * 100
            if (ms >= 100 && ms > lastMilestone) {
                lastMilestone = ms
                milestoneTimer = 1.15f
            }
        }
        speed = min(MAX_SPEED, BASE_SPEED + score * 0.35f)

        if (autoSpawn && distSinceSpawn >= nextGapDist) {
            spawnNextObstacle()
        }

        val hb = getRunnerHitbox()
        val it = obstacles.iterator()
        while (it.hasNext()) {
            val ob = it.next()
            ob.x -= dx
            ob.flapPhase += d * 8f
            if (ob.x + ob.w < -40f) {
                it.remove()
                continue
            }
            val ox = ob.x + HITBOX_INSET_X
            val oy = ob.y + HITBOX_INSET_Y
            val ow = max(4f, ob.w - HITBOX_INSET_X * 2f)
            val oh = max(4f, ob.h - HITBOX_INSET_Y * 2f)
            if (hb.x < ox + ow && hb.x + hb.w > ox && hb.y < oy + oh && hb.y + hb.h > oy) {
                phase = DinoRunnerPhase.GAME_OVER
                onNewHighScore(highScore)
                break
            }
        }
    }
}
