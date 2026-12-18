package com.saabithjiffry.presentersync.remote.network

import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.BatteryManager

/**
 * Passive, zero-wake-lock device health snapshot (battery + active network transport)
 * read on-demand when sending HostBridge auth/ping frames. Requires zero new dangerous permissions.
 */
data class DeviceHealthSnapshot(
    val batteryPct: Int = -1,
    val isCharging: Boolean = false,
    val networkType: String = ""
)

object DeviceHealthTelemetry {

    internal fun computeBatteryPercent(level: Int, scale: Int): Int {
        if (level < 0 || scale <= 0) return -1
        return ((level * 100) / scale).coerceIn(0, 100)
    }

    internal fun isChargingFromBatteryExtras(status: Int, plugged: Int): Boolean {
        return status == BatteryManager.BATTERY_STATUS_CHARGING ||
            status == BatteryManager.BATTERY_STATUS_FULL ||
            plugged != 0
    }

    internal fun resolveNetworkTransportLabel(
        hasWifi: Boolean,
        hasEthernet: Boolean,
        hasCellular: Boolean,
        hasVpn: Boolean
    ): String = when {
        hasWifi -> "Wi-Fi"
        hasEthernet -> "Ethernet"
        hasCellular -> "Cellular"
        hasVpn -> "VPN"
        else -> ""
    }

    fun capture(context: Context): DeviceHealthSnapshot {
        val appCtx = context.applicationContext
        var pct = -1
        var charging = false
        try {
            val intent: Intent? = appCtx.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
            if (intent != null) {
                val level = intent.getIntExtra(BatteryManager.EXTRA_LEVEL, -1)
                val scale = intent.getIntExtra(BatteryManager.EXTRA_SCALE, -1)
                val status = intent.getIntExtra(BatteryManager.EXTRA_STATUS, -1)
                val plugged = intent.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0)
                pct = computeBatteryPercent(level, scale)
                charging = isChargingFromBatteryExtras(status, plugged)
            }
        } catch (_: Exception) {
            // Best-effort passive read; degrade silently
        }

        var netType = ""
        try {
            val cm = appCtx.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
            val caps = cm?.activeNetwork?.let { cm.getNetworkCapabilities(it) }
            if (caps != null) {
                netType = resolveNetworkTransportLabel(
                    hasWifi = caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI),
                    hasEthernet = caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET),
                    hasCellular = caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR),
                    hasVpn = caps.hasTransport(NetworkCapabilities.TRANSPORT_VPN)
                )
            }
        } catch (_: Exception) {
            // Best-effort passive read; degrade silently
        }

        return DeviceHealthSnapshot(
            batteryPct = pct,
            isCharging = charging,
            networkType = netType
        )
    }
}
