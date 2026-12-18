package com.saabithjiffry.presentersync.remote

import com.saabithjiffry.presentersync.remote.network.ConnectionUiState
import com.saabithjiffry.presentersync.remote.network.RelayCrypto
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
}
