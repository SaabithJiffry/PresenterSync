package com.saabithjiffry.presentersync.remote.ui.screens

import android.view.WindowManager
import androidx.compose.ui.window.SecureFlagPolicy
import com.saabithjiffry.presentersync.remote.config.RemoteConfig
import com.saabithjiffry.presentersync.remote.ui.arcade.ArcadeOverlayHost
import com.saabithjiffry.presentersync.remote.ui.overlay.FloatingMicOverlayManager
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class CaptureExclusionPolicyTest {

    @Test
    fun defaultConfigEnablesCaptureExclusion() {
        val cfg = RemoteConfig()
        assertTrue("hideFromScreenCapture must default to true for C4 broadcast safety", cfg.hideFromScreenCapture)
    }

    @Test
    fun resolveSecureFlagPolicyTogglesBetweenSecureOnAndInherit() {
        assertEquals(SecureFlagPolicy.SecureOn, resolveSecureFlagPolicy(true))
        assertEquals(SecureFlagPolicy.Inherit, resolveSecureFlagPolicy(false))
        assertEquals(SecureFlagPolicy.SecureOn, resolvePodiumScenePickerSecurePolicy(true))
        assertEquals(SecureFlagPolicy.Inherit, resolvePodiumScenePickerSecurePolicy(false))
    }

    @Test
    fun activityAndOverlayFlagsToggleFlagSecureLiveWithoutClobberingOtherFlags() {
        val baseActivityFlags = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
        val actOn = MainActivity.computeActivitySecureFlags(baseActivityFlags, true)
        assertNotEquals(0, actOn and WindowManager.LayoutParams.FLAG_SECURE)
        assertNotEquals(0, actOn and WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)

        val actOff = MainActivity.computeActivitySecureFlags(actOn, false)
        assertEquals(0, actOff and WindowManager.LayoutParams.FLAG_SECURE)
        assertNotEquals(0, actOff and WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)

        val ovOn = FloatingMicOverlayManager.computeOverlayFlags(
            baseFlags = WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,
            wantPassThrough = false,
            wantKeepScreenOn = true,
            hideFromScreenCapture = true
        )
        assertNotEquals(0, ovOn and WindowManager.LayoutParams.FLAG_SECURE)
        assertNotEquals(0, ovOn and WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)

        val ovOff = FloatingMicOverlayManager.computeOverlayFlags(
            baseFlags = ovOn,
            wantPassThrough = false,
            wantKeepScreenOn = true,
            hideFromScreenCapture = false
        )
        assertEquals(0, ovOff and WindowManager.LayoutParams.FLAG_SECURE)
        assertNotEquals(0, ovOff and WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)

        val arcOn = ArcadeOverlayHost.computeWindowFlags(hideFromScreenCapture = true, keepScreenOn = false)
        assertNotEquals(0, arcOn and WindowManager.LayoutParams.FLAG_SECURE)
        val arcOff = ArcadeOverlayHost.computeWindowFlags(hideFromScreenCapture = false, keepScreenOn = false)
        assertEquals(0, arcOff and WindowManager.LayoutParams.FLAG_SECURE)
    }
}
