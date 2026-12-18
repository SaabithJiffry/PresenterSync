package com.saabithjiffry.presentersync.remote

import com.saabithjiffry.presentersync.remote.config.RemoteConfig
import com.saabithjiffry.presentersync.remote.input.FreezeGestureAction
import com.saabithjiffry.presentersync.remote.input.SceneGestureAction
import com.saabithjiffry.presentersync.remote.network.ConnectionUiState
import com.saabithjiffry.presentersync.remote.ui.overlay.FreezePillMetricsCalculator
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class FreezeFilterCompanionTest {

    @Test
    fun freshInstallDefaultsHideFreezeIndicatorAndUseSafeLongPress() {
        val cfg = RemoteConfig()
        assertFalse("Fresh install must keep showFreezeIndicator OFF", cfg.showFreezeIndicator)
        assertEquals(FreezeGestureAction.NONE, cfg.freezeSingleTapAction)
        assertEquals(FreezeGestureAction.NONE, cfg.freezeDoubleTapAction)
        assertEquals(FreezeGestureAction.TOGGLE_FREEZE_FILTER, cfg.freezeLongPressAction)
        assertEquals(FreezeGestureAction.NONE, cfg.freezeVeryLongPressAction)
    }

    @Test
    fun pairedFreezeAndSceneMatch168dpMicStackWidth() {
        val totalDp = FreezePillMetricsCalculator.PAIRED_FREEZE_WIDTH_DP +
            FreezePillMetricsCalculator.PAIRED_GAP_DP +
            FreezePillMetricsCalculator.PAIRED_SCENE_WIDTH_DP
        assertEquals(168f, totalDp, 0.001f)
    }

    @Test
    fun freezeLabelReflectsDisconnectedUnavailableIdleAndActiveStates() {
        assertEquals("NO FRZ", FreezePillMetricsCalculator.formatLabel(ConnectionUiState(connected = false)))
        assertEquals(
            "NO FRZ",
            FreezePillMetricsCalculator.formatLabel(
                ConnectionUiState(connected = true, freezeFilterAvailable = false, freezeFilterEnabled = false)
            )
        )
        assertEquals(
            "FRZ",
            FreezePillMetricsCalculator.formatLabel(
                ConnectionUiState(connected = true, freezeFilterAvailable = true, freezeFilterEnabled = false)
            )
        )
        assertEquals(
            "FROZEN",
            FreezePillMetricsCalculator.formatLabel(
                ConnectionUiState(connected = true, freezeFilterAvailable = true, freezeFilterEnabled = true)
            )
        )
    }

    @Test
    fun freezeGestureActionFromRawParsesAllValues() {
        assertEquals(FreezeGestureAction.NONE, FreezeGestureAction.fromRaw("none"))
        assertEquals(FreezeGestureAction.TOGGLE_FREEZE_FILTER, FreezeGestureAction.fromRaw("toggle_freeze_filter"))
        assertEquals(FreezeGestureAction.ENABLE_FREEZE_FILTER, FreezeGestureAction.fromRaw("enable_freeze_filter"))
        assertEquals(FreezeGestureAction.DISABLE_FREEZE_FILTER, FreezeGestureAction.fromRaw("disable_freeze_filter"))
        assertEquals(FreezeGestureAction.NONE, FreezeGestureAction.fromRaw("invalid_value"))
    }

    @Test
    fun toFreezeGestureConfigRespectsTimingAndFastTapBypass() {
        val cfg = RemoteConfig(
            enableHudClickActions = true,
            freezeSingleTapAction = FreezeGestureAction.NONE,
            freezeDoubleTapAction = FreezeGestureAction.NONE,
            freezeLongPressAction = FreezeGestureAction.TOGGLE_FREEZE_FILTER,
            freezeVeryLongPressAction = FreezeGestureAction.NONE
        )
        val g = cfg.toFreezeGestureConfig()
        assertTrue(g.shouldBypassDoubleTapDelay())
        assertEquals(600L, g.clampedLongMs())
        assertEquals(1400L, g.clampedVeryLongMs())
    }

    @Test
    fun sceneGestureActionSupportsOptInResetStagedSceneWithoutChangingDefaults() {
        assertEquals(SceneGestureAction.RESET_STAGED_SCENE, SceneGestureAction.fromRaw("reset_staged_scene"))
        val cfg = RemoteConfig()
        assertEquals(SceneGestureAction.RESET_ACTIVE_SCENE, cfg.sceneVeryLongPressAction)
    }
}
