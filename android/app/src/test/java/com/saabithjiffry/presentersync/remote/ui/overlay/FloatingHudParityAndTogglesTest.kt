package com.saabithjiffry.presentersync.remote.ui.overlay

import com.saabithjiffry.presentersync.remote.config.AppConstants
import com.saabithjiffry.presentersync.remote.config.HudCornerStyle
import com.saabithjiffry.presentersync.remote.config.RemoteConfig
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class FloatingHudParityAndTogglesTest {

    @Test
    fun cornerRadiusMatchesMicPillExactlyForSleekAndDefaultCorners() {
        val density = 2.5f
        val scale = 1.0f
        val pillH = 36f * density
        // sleekCorners = false -> 8dp rounded rectangle (NOT capsule!)
        val defaultR = HudPillSurfaceHelper.computeCornerRadiusPx(pillH, sleekCorners = false, effectiveScale = scale, density = density)
        assertEquals(AppConstants.CORNER_RADIUS_DEFAULT * scale * density, defaultR, 0.01f)
        // sleekCorners = true -> full capsule (pillH / 2)
        val sleekR = HudPillSurfaceHelper.computeCornerRadiusPx(pillH, sleekCorners = true, effectiveScale = scale, density = density)
        assertEquals(pillH / 2f, sleekR, 0.01f)
    }

    @Test
    fun threeLevelCornerStyleRadiiAreStrictlyMonotonicAndMigrateLegacyPreference() {
        val density = 2.5f
        for (scale in listOf(0.75f, 1.0f, 1.25f, 1.5f)) {
            for (baseH in listOf(28f, 36f, 40f)) {
                val pillH = baseH * scale * density
                val rCrisp = HudPillSurfaceHelper.computeCornerRadiusPx(pillH, HudCornerStyle.CRISP, scale, density)
                val rRounded = HudPillSurfaceHelper.computeCornerRadiusPx(pillH, HudCornerStyle.ROUNDED, scale, density)
                val rPill = HudPillSurfaceHelper.computeCornerRadiusPx(pillH, HudCornerStyle.PILL, scale, density)
                assertTrue(
                    "Expected crisp ($rCrisp) < rounded ($rRounded) < pill ($rPill) at h=$baseH scale=$scale",
                    rCrisp < rRounded && rRounded < rPill
                )
                assertEquals(pillH / 2f, rPill, 0.01f)
            }
        }
        // Legacy sleekCorners migration parity
        assertEquals(HudCornerStyle.PILL, HudCornerStyle.fromRaw(null, legacySleek = true))
        assertEquals(HudCornerStyle.ROUNDED, HudCornerStyle.fromRaw(null, legacySleek = false))
        assertEquals(HudCornerStyle.CRISP, HudCornerStyle.fromRaw("crisp", legacySleek = true))
        assertEquals(HudCornerStyle.CRISP, HudCornerStyle.fromRaw("Crisp (Subtle)", legacySleek = false))
        assertEquals(HudCornerStyle.ROUNDED, RemoteConfig().effectiveCornerStyle())
        assertEquals(HudCornerStyle.PILL, RemoteConfig(sleekCorners = true).effectiveCornerStyle())
        assertEquals(HudCornerStyle.CRISP, RemoteConfig(cornerStyle = HudCornerStyle.CRISP).effectiveCornerStyle())
    }

    @Test
    fun allFourIndependentToggleCombinationsComputeExactVisualParityWidths() {
        // Combo 1: Mute-only (Scene=OFF, Freeze=OFF)
        val c1 = HudPillSurfaceHelper.computeTopRowMetricsDp(showScene = false, showFreeze = false)
        assertFalse(c1.visible)
        assertEquals(0f, c1.totalInnerWidthDp, 0.01f)

        // Combo 2: Scene + Mute (Scene=ON, Freeze=OFF) -> exact 168dp matching Mic pill
        val c2 = HudPillSurfaceHelper.computeTopRowMetricsDp(showScene = true, showFreeze = false)
        assertTrue(c2.visible && c2.showScene && !c2.showFreeze)
        assertEquals(AppConstants.BASE_WIDTH_TEXT.toFloat(), c2.sceneWidthDp, 0.01f)
        assertEquals(168f, c2.totalInnerWidthDp, 0.01f)

        // Combo 3: Standalone Freeze + Mute (Scene=OFF, Freeze=ON) -> never hidden when Scene=OFF
        val c3 = HudPillSurfaceHelper.computeTopRowMetricsDp(showScene = false, showFreeze = true)
        assertTrue(c3.visible && !c3.showScene && c3.showFreeze)
        assertEquals(FreezePillMetricsCalculator.STANDALONE_FREEZE_WIDTH_DP, c3.freezeWidthDp, 0.01f)
        assertEquals(0f, c3.sceneWidthDp, 0.01f)

        // Combo 4: Paired Freeze + Scene + Mute (Scene=ON, Freeze=ON) -> exact 168dp flush lockstep
        val c4 = HudPillSurfaceHelper.computeTopRowMetricsDp(showScene = true, showFreeze = true)
        assertTrue(c4.visible && c4.showScene && c4.showFreeze)
        assertEquals(54f, c4.freezeWidthDp, 0.01f)
        assertEquals(6f, c4.gapDp, 0.01f)
        assertEquals(108f, c4.sceneWidthDp, 0.01f)
        assertEquals(168f, c4.totalInnerWidthDp, 0.01f)
    }

    @Test
    fun remoteConfigPersistsSceneAndFreezeIndependentlyAndDefaultsBothFalse() {
        val fresh = RemoteConfig()
        assertFalse(fresh.showSceneIndicator)
        assertFalse(fresh.showFreezeIndicator)

        val freezeOnly = fresh.copy(showFreezeIndicator = true)
        assertFalse(freezeOnly.showSceneIndicator)
        assertTrue(freezeOnly.showFreezeIndicator)

        val sceneOnly = fresh.copy(showSceneIndicator = true)
        assertTrue(sceneOnly.showSceneIndicator)
        assertFalse(sceneOnly.showFreezeIndicator)

        val cleared = fresh.copy(showSceneIndicator = true, showFreezeIndicator = true, showPillMiniBadges = true)
            .copy(showSceneIndicator = false, showFreezeIndicator = false, showPillMiniBadges = false)
        assertFalse(cleared.showSceneIndicator)
        assertFalse(cleared.showFreezeIndicator)
        assertFalse(cleared.showPillMiniBadges)
    }
}
