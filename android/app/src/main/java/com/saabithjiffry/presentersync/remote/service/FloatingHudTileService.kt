package com.saabithjiffry.presentersync.remote.service

import android.app.PendingIntent
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import androidx.core.service.quicksettings.PendingIntentActivityWrapper
import androidx.core.service.quicksettings.TileServiceCompat
import com.saabithjiffry.presentersync.remote.PresenterSyncRemoteApp
import com.saabithjiffry.presentersync.remote.R
import com.saabithjiffry.presentersync.remote.ui.screens.MainActivity

internal data class FloatingHudTileDisplay(
    val state: Int,
    val subtitle: String
)

internal fun resolveFloatingHudTileDisplay(
    isServiceRunning: Boolean,
    connected: Boolean,
    isMuted: Boolean
): FloatingHudTileDisplay {
    if (!isServiceRunning) {
        return FloatingHudTileDisplay(Tile.STATE_INACTIVE, "Off")
    }
    return when {
        connected && isMuted -> FloatingHudTileDisplay(Tile.STATE_ACTIVE, "Muted")
        connected -> FloatingHudTileDisplay(Tile.STATE_ACTIVE, "Live")
        else -> FloatingHudTileDisplay(Tile.STATE_ACTIVE, "Connecting")
    }
}

/**
 * Dedicated Quick Settings Tile to start/stop the Floating HUD foreground service in one tap
 * from anywhere in Android without opening PresenterSync Remote first.
 */
class FloatingHudTileService : TileService() {

    override fun onStartListening() {
        super.onStartListening()
        refreshTile()
    }

    override fun onClick() {
        super.onClick()
        if (FloatingHudForegroundService.isRunning) {
            FloatingHudForegroundService.stopService(this)
            applyDisplay(FloatingHudTileDisplay(Tile.STATE_INACTIVE, "Off"))
            return
        }

        if (Settings.canDrawOverlays(this)) {
            val started = FloatingHudForegroundService.startService(this)
            if (started) {
                applyDisplay(FloatingHudTileDisplay(Tile.STATE_ACTIVE, "Connecting"))
            } else {
                openActivitySafely(buildMainAutoStartIntent(), requestCode = 42)
            }
        } else {
            val overlayIntent = Intent(
                Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                Uri.parse("package:$packageName")
            ).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK
            }
            val resolved = if (overlayIntent.resolveActivity(packageManager) != null) {
                overlayIntent
            } else {
                buildMainAutoStartIntent()
            }
            openActivitySafely(resolved, requestCode = 43)
        }
    }

    private fun buildMainAutoStartIntent(): Intent {
        return Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra(MainActivity.EXTRA_AUTO_START_HUD, true)
        }
    }

    private fun openActivitySafely(intent: Intent, requestCode: Int) {
        val wrapper = PendingIntentActivityWrapper(
            this,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT,
            false
        )
        TileServiceCompat.startActivityAndCollapse(this, wrapper)
    }

    private fun refreshTile() {
        val app = application as? PresenterSyncRemoteApp
        val conn = app?.connectionManager?.uiState?.value
        val display = resolveFloatingHudTileDisplay(
            isServiceRunning = FloatingHudForegroundService.isRunning,
            connected = conn?.connected == true,
            isMuted = conn?.isMuted == true
        )
        applyDisplay(display)
    }

    private fun applyDisplay(display: FloatingHudTileDisplay) {
        val tile = qsTile ?: return
        tile.label = getString(R.string.qs_hud_tile_label)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            tile.subtitle = display.subtitle
        }
        tile.state = display.state
        tile.updateTile()
    }

    companion object {
        fun requestRefresh(context: Context) {
            runCatching {
                requestListeningState(
                    context.applicationContext,
                    ComponentName(context.applicationContext, FloatingHudTileService::class.java)
                )
            }
        }
    }
}
