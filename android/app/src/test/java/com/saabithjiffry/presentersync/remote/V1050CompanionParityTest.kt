package com.saabithjiffry.presentersync.remote

import android.service.quicksettings.Tile
import com.saabithjiffry.presentersync.remote.network.ConnectionUiState
import com.saabithjiffry.presentersync.remote.network.DeviceHealthSnapshot
import com.saabithjiffry.presentersync.remote.network.DeviceHealthTelemetry
import com.saabithjiffry.presentersync.remote.network.HostBridgeCallbacks
import com.saabithjiffry.presentersync.remote.network.HostBridgeClient
import com.saabithjiffry.presentersync.remote.network.RelayCrypto
import com.saabithjiffry.presentersync.remote.service.resolveFloatingHudTileDisplay
import okhttp3.OkHttpClient
import org.json.JSONObject
import com.saabithjiffry.presentersync.remote.ui.screens.StageTimerVisualTier
import com.saabithjiffry.presentersync.remote.ui.screens.buildStageTimerDisplayModel
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class V1050CompanionParityTest {

    @Test
    fun stageTimerDisplayModelHidesWhenIdleAndColorsNormalAmberRedOvertime() {
        val idle = buildStageTimerDisplayModel(ConnectionUiState(stageTimerState = "idle", timerState = "stopped"))
        assertFalse(idle.visible)
        assertEquals(StageTimerVisualTier.HIDDEN, idle.tier)

        val normal = buildStageTimerDisplayModel(ConnectionUiState(stageTimerState = "running", timerState = "running", timerRemainingSec = 420, stageTimerLabel = "Keynote"))
        assertTrue(normal.visible)
        assertEquals("07:00", normal.formattedClock)
        assertEquals("Keynote", normal.headerLabel)
        assertEquals(StageTimerVisualTier.NORMAL, normal.tier)

        val amber = buildStageTimerDisplayModel(ConnectionUiState(stageTimerState = "running", timerState = "running", timerRemainingSec = 240))
        assertEquals("04:00", amber.formattedClock)
        assertEquals(StageTimerVisualTier.AMBER, amber.tier)

        val red = buildStageTimerDisplayModel(ConnectionUiState(stageTimerState = "running", timerState = "running", timerRemainingSec = 45))
        assertEquals("00:45", red.formattedClock)
        assertEquals(StageTimerVisualTier.RED, red.tier)

        val ot = buildStageTimerDisplayModel(ConnectionUiState(stageTimerState = "overtime", timerState = "overtime", timerRemainingSec = -18))
        assertEquals("+00:18 OT", ot.formattedClock)
        assertEquals(StageTimerVisualTier.RED, ot.tier)
    }

    @Test
    fun relayCryptoDecodesPreflightSummaryStageTimerClippingAndRecReminder() {
        val code = "PS-V1050-TEST"
        val plain = """{"v":2,"src":"host","cmd":"state","data":"0","seq":1,"ts":1700000000,"sid":"s1","auth":"ok","isMuted":false,"audioClippingWarn":true,"recReminderState":"paused_speaking","timerState":"running","timerRemainingSec":180,"timerPresetSec":900,"stageTimerState":"running","stageTimerRemainingMs":180000,"stageTimerDurationMs":900000,"stageTimerUpdatedEpochMs":1700000000123,"stageTimerLabel":"Q&A","stageTimerShowOvertime":true,"preflightSummary":{"overall":"warn","issueCount":2,"topIssue":"Freeze Filter ON"},"activeScene":"Slides","scenes":["Slides"]}"""
        val enc = RelayCrypto.encryptRelayPayload(plain, code, "")
        val parsed = RelayCrypto.parseRelayEnvelope(enc, code, "", allowLegacy = false)
        assertTrue(parsed != null && parsed.ok && parsed.telemetry != null)
        val tel = parsed!!.telemetry!!
        assertTrue(tel.audioClippingWarn)
        assertEquals("paused_speaking", tel.recReminderState)
        assertEquals("running", tel.stageTimerState)
        assertEquals(180_000L, tel.stageTimerRemainingMs)
        assertEquals("Q&A", tel.stageTimerLabel)
        assertEquals("warn", tel.preflightOverall)
        assertEquals(2, tel.preflightIssueCount)
        assertEquals("Freeze Filter ON", tel.preflightTopIssue)
    }

    @Test
    fun deviceHealthTelemetryComputesBatteryChargingAndNetworkLabels() {
        assertEquals(84, DeviceHealthTelemetry.computeBatteryPercent(84, 100))
        assertEquals(50, DeviceHealthTelemetry.computeBatteryPercent(25, 50))
        assertEquals(-1, DeviceHealthTelemetry.computeBatteryPercent(-1, 100))
        assertEquals(-1, DeviceHealthTelemetry.computeBatteryPercent(50, 0))
        assertTrue(DeviceHealthTelemetry.isChargingFromBatteryExtras(android.os.BatteryManager.BATTERY_STATUS_CHARGING, 0))
        assertTrue(DeviceHealthTelemetry.isChargingFromBatteryExtras(android.os.BatteryManager.BATTERY_STATUS_DISCHARGING, 1))
        assertFalse(DeviceHealthTelemetry.isChargingFromBatteryExtras(android.os.BatteryManager.BATTERY_STATUS_DISCHARGING, 0))
        assertEquals("Wi-Fi", DeviceHealthTelemetry.resolveNetworkTransportLabel(true, false, true, false))
        assertEquals("Ethernet", DeviceHealthTelemetry.resolveNetworkTransportLabel(false, true, false, false))
        assertEquals("Cellular", DeviceHealthTelemetry.resolveNetworkTransportLabel(false, false, true, false))
        assertEquals("", DeviceHealthTelemetry.resolveNetworkTransportLabel(false, false, false, false))
    }

    @Test
    fun hostBridgeClientAttachesDeviceHealthToAuthAndPingAndOmitsWhenUnknown() {
        val noopCallbacks = object : HostBridgeCallbacks {
            override fun onBridgeConnected(hostName: String) {}
            override fun onBridgeAuthFailed(reason: String) {}
            override fun onMuteStateChanged(isMuted: Boolean, routingMode: Int, targetMicName: String) {}
            override fun onCloseRemoteSignal() {}
            override fun onBridgeDisconnected(reason: String) {}
        }
        val clientWithHealth = HostBridgeClient(
            httpClient = OkHttpClient(),
            wsBaseUrl = "ws://127.0.0.1:4456",
            sessionToken = "tok",
            sessionCode = "ABC123",
            deviceId = "dev-1",
            deviceName = "Podium Pixel",
            callbacks = noopCallbacks,
            deviceHealthProvider = { DeviceHealthSnapshot(batteryPct = 14, isCharging = false, networkType = "Wi-Fi") }
        )
        val authJson = JSONObject(clientWithHealth.buildAuthPayloadJson())
        assertEquals(14, authJson.getInt("batteryPct"))
        assertFalse(authJson.getBoolean("isCharging"))
        assertEquals("Wi-Fi", authJson.getString("networkType"))

        val pingJson = JSONObject(clientWithHealth.buildPingPayloadJson())
        assertEquals("ping", pingJson.getString("type"))
        assertEquals(14, pingJson.getInt("batteryPct"))
        assertEquals("Wi-Fi", pingJson.getString("networkType"))

        val clientUnknown = HostBridgeClient(
            httpClient = OkHttpClient(),
            wsBaseUrl = "ws://127.0.0.1:4456",
            sessionToken = "tok",
            sessionCode = "ABC123",
            deviceId = "dev-1",
            deviceName = "Podium Pixel",
            callbacks = noopCallbacks,
            deviceHealthProvider = { DeviceHealthSnapshot(batteryPct = -1, isCharging = false, networkType = "") }
        )
        val unknownPing = JSONObject(clientUnknown.buildPingPayloadJson())
        assertFalse(unknownPing.has("batteryPct"))
        assertFalse(unknownPing.has("networkType"))
    }

    @Test
    fun floatingHudTileDisplayMapsServiceAndConnectionStates() {
        val off = resolveFloatingHudTileDisplay(isServiceRunning = false, connected = true, isMuted = false)
        assertEquals(Tile.STATE_INACTIVE, off.state)
        assertEquals("Off", off.subtitle)

        val connecting = resolveFloatingHudTileDisplay(isServiceRunning = true, connected = false, isMuted = false)
        assertEquals(Tile.STATE_ACTIVE, connecting.state)
        assertEquals("Connecting", connecting.subtitle)

        val live = resolveFloatingHudTileDisplay(isServiceRunning = true, connected = true, isMuted = false)
        assertEquals(Tile.STATE_ACTIVE, live.state)
        assertEquals("Live", live.subtitle)

        val muted = resolveFloatingHudTileDisplay(isServiceRunning = true, connected = true, isMuted = true)
        assertEquals(Tile.STATE_ACTIVE, muted.state)
        assertEquals("Muted", muted.subtitle)
    }

    @Test
    fun hostBridgeClientDispatchesTestAlertWithoutMutatingStageNudge() {
        var receivedCategory = ""
        var receivedMessage = ""
        var receivedAccent = ""
        var receivedDuration = 0L
        var stageNudgeCalls = 0
        val callbacks = object : HostBridgeCallbacks {
            override fun onBridgeConnected(hostName: String) {}
            override fun onBridgeAuthFailed(reason: String) {}
            override fun onMuteStateChanged(isMuted: Boolean, routingMode: Int, targetMicName: String) {}
            override fun onStageNudgeReceived(message: String, sender: String, accentHex: String) {
                stageNudgeCalls++
            }
            override fun onTestAlertReceived(category: String, message: String, accentHex: String, durationMs: Long) {
                receivedCategory = category
                receivedMessage = message
                receivedAccent = accentHex
                receivedDuration = durationMs
            }
            override fun onCloseRemoteSignal() {}
            override fun onBridgeDisconnected(reason: String) {}
        }
        val client = HostBridgeClient(
            httpClient = OkHttpClient(),
            wsBaseUrl = "ws://127.0.0.1:4456",
            sessionToken = "tok",
            sessionCode = "ABC123",
            deviceId = "dev-1",
            deviceName = "Podium Pixel",
            callbacks = callbacks
        )
        client.dispatchTestAlertJson(
            JSONObject("""{"type":"test_alert","category":"audio_clipping","message":"[TEST] Audio clipping","accentHex":"EF4444","durationMs":3000,"isTest":true}""")
        )
        assertEquals("audio_clipping", receivedCategory)
        assertEquals("[TEST] Audio clipping", receivedMessage)
        assertEquals("EF4444", receivedAccent)
        assertEquals(3000L, receivedDuration)
        assertEquals(0, stageNudgeCalls)
    }
}
