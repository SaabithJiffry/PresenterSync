package com.saabithjiffry.presentersync.remote.ui.arcade

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class DinoRunnerEngineTest {
    private fun stepFor(engine: DinoRunnerEngine, totalSec: Float, autoSpawn: Boolean = true) {
        var rem = totalSec
        while (rem > 0f) {
            val dt = minOf(0.016f, rem)
            engine.step(dt, autoSpawn)
            rem -= dt
        }
    }

    @Test
    fun variableJumpHeightAndFastFallWork() {
        val eng = DinoRunnerEngine()
        eng.startNewSession(1080, 1920, 2f, 0)
        val baseY = eng.dinoY

        // Short hop (release early)
        eng.onJumpDown()
        stepFor(eng, 0.05f, autoSpawn = false)
        eng.onJumpUp()
        var minYShort = baseY
        repeat(40) {
            eng.step(0.016f, false)
            if (eng.dinoY < minYShort) minYShort = eng.dinoY
        }

        // Held high jump
        eng.resetMatch()
        eng.onJumpDown()
        var minYLong = baseY
        repeat(45) {
            eng.step(0.016f, false)
            if (eng.dinoY < minYLong) minYLong = eng.dinoY
        }
        assertTrue("Holding jump reaches higher peak than early tap-release", minYLong < minYShort - 12f)

        // Fast-fall lands faster when duck held airborne
        eng.resetMatch()
        eng.onJumpDown()
        stepFor(eng, 0.08f, autoSpawn = false)
        eng.setDuck(true)
        stepFor(eng, 0.22f, autoSpawn = false)
        assertTrue("Holding duck while airborne fast-falls back to ground", eng.onGround)
    }

    @Test
    fun duckClearsMidFlyerAndInsetHitboxPreventsNearMissGameOver() {
        val eng = DinoRunnerEngine()
        eng.startNewSession(1080, 1920, 2f, 0)

        // Mid flyer (GROUND_Y - 62 .. height 24 -> bottom GROUND_Y - 38): crouched dino top is GROUND_Y - 26 -> clears safely!
        eng.setDuck(true)
        eng.spawnObstacleForTest("flyer", DinoRunnerEngine.DINO_X + 60f, DinoRunnerEngine.GROUND_Y - 62f, 42f, 24f)
        stepFor(eng, 0.35f, autoSpawn = false)
        assertEquals(DinoRunnerPhase.PLAYING, eng.phase)

        // Exact collision hits cleanly
        eng.setDuck(false)
        eng.spawnObstacleForTest("cactus_s", DinoRunnerEngine.DINO_X + 12f, DinoRunnerEngine.GROUND_Y - 36f, 24f, 36f)
        stepFor(eng, 0.05f, autoSpawn = false)
        assertEquals(DinoRunnerPhase.GAME_OVER, eng.phase)
    }

    @Test
    fun fairGapFormulaAndVaultRegistrationAreValid() {
        val gapSlow = DinoRunnerEngine.computeMinGap(315f, 28f)
        val gapFast = DinoRunnerEngine.computeMinGap(650f, 52f)
        assertTrue("Minimum gap widens fairly with speed", gapFast > gapSlow + 120f)
        assertTrue(ArcadeVaultManager.games.any { it.id == "dino" && it.badge == "SECTOR Z-10" })
        assertFalse(ArcadeVaultManager.games.any { it.id == "pinball" })
    }
}
