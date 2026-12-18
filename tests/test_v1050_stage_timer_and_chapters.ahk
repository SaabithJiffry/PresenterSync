; ==============================================================================
; Test Suite: test_v1050_stage_timer_and_chapters.ahk
; Description: Verifies v10.5.0 M3.1 (#2 Synced Stage Countdown Timer) and M3.2
;              (#8 Mark Edit Point + Auto-Chapter Markers).
; ==============================================================================
#Requires AutoHotkey v2.0
#SingleInstance Force
SetTimer(() => ExitApp(124), -45000)
OnError((err, mode) => (FileAppend("RUNTIME ERROR: " err.Message " (" err.File ":" err.Line ")`n", "*"), ExitApp(2)))

global g_IsTestMode := true
#Include "%A_LineFile%\..\..\Lib\GUI_Config.ahk"
#Include "%A_LineFile%\..\..\Lib\OBS_Network.ahk"
#Include "%A_LineFile%\..\..\Lib\HudRenderer.ahk"
#Include "%A_LineFile%\..\..\Lib\RemoteBridgeClient.ahk"
#Include "%A_LineFile%\..\..\Lib\HostBridge.ahk"
#Include "%A_LineFile%\..\..\Lib\SessionTimeline.ahk"
#Include "%A_LineFile%\..\..\Lib\OperatorConsole.ahk"
#Include "%A_LineFile%\..\..\Lib\WebRemoteUI.ahk"

passed := 0
failed := 0

AssertTrue(cond, label, extra := "") {
    global passed, failed
    if (cond) {
        passed += 1
    } else {
        failed += 1
        try FileAppend("FAIL: " label (extra != "" ? " [" extra "]" : "") "`n", "*")
    }
}

tmpIni := A_Temp "\ps_v1050_m3_" A_TickCount ".ini"
try FileDelete(tmpIni)
cfg := Config(tmpIni)
cfg.InternetPairingCode := "PS-TMR-1050"
st := OverlayState(cfg)
st.suppressNudgeBanners := true

; --- #2 Synced Stage Countdown Timer ---
AssertTrue(ExecuteHostStageTimerControl(cfg, st, "start", 900, 0, "Keynote", true), "#2: Start 15m stage timer with label")
AssertTrue(st.timerState = "running" && st.timerRemainingSec == 900 && st.stageTimerLabel = "Keynote" && st.stageTimerUpdatedEpochMs > 0,
    "#2: Stage timer records running state, 900s, label, and authoritative epoch ms")

AssertTrue(ExecuteHostStageTimerControl(cfg, st, "add", 0, 300), "#2: +5m adds 300s cleanly")
AssertTrue(st.timerRemainingSec == 1200 && st.timerPresetSec == 1200, "#2: Remaining & preset advance to 1200s")

AssertTrue(ExecuteHostStageTimerControl(cfg, st, "pause"), "#2: Pause transitions running -> paused")
AssertTrue(st.timerState = "paused", "#2: Timer is paused")
AssertTrue(ExecuteHostStageTimerControl(cfg, st, "resume"), "#2: Resume transitions paused -> running")
AssertTrue(st.timerState = "running", "#2: Timer resumed cleanly")

; Overtime behavior when ShowOvertime=true vs false
st.timerRemainingSec := 1
st.stageTimerShowOvertime := true
StepHostPresenterTimerTick(cfg, st)
AssertTrue(st.timerState = "overtime" && st.timerRemainingSec == 0, "#2: ShowOvertime=true transitions to overtime at 0")

st.timerState := "running"
st.timerRemainingSec := 1
st.stageTimerShowOvertime := false
StepHostPresenterTimerTick(cfg, st)
AssertTrue(st.timerState = "paused" && st.timerRemainingSec == 0, "#2: ShowOvertime=false stops cleanly at 00:00 without overtime")

; RBAC: Director & Presenter allowed stage_timer_control; Tally-Only blocked
AssertTrue(HostCompanionBridge.HasPermissionForCmd("Director", "stage_timer_control"), "#2: Director allowed stage_timer_control")
AssertTrue(HostCompanionBridge.HasPermissionForCmd("Presenter", "stage_timer_control"), "#2: Presenter allowed stage_timer_control")
AssertTrue(!HostCompanionBridge.HasPermissionForCmd("Tally-Only", "stage_timer_control"), "#2: Tally-Only blocked from stage_timer_control")

; Protocol v2 serialization (HostBridge + RemoteBridgeClient + WAN Relay + WebRemoteUI)
st.timerState := "running"
st.timerRemainingSec := 240
hb := HostCompanionBridge()
hb.cfg := cfg
hb.state := st
hbJson := hb._BuildMuteStateJson()
AssertTrue(InStr(hbJson, '"stageTimerState":"running"') && InStr(hbJson, '"stageTimerRemainingMs":240000') && InStr(hbJson, '"stageTimerLabel":"Keynote"'),
    "#2: HostBridge serializes drift-free stageTimer* fields")
ev := ParseHostBridgeWsEvent(hbJson)
AssertTrue(IsObject(ev) && ev.stageTimerState = "running" && ev.stageTimerRemainingMs == 240000 && ev.stageTimerLabel = "Keynote" && ev.stageTimerUpdatedEpochMs > 0,
    "#2: RemoteBridgeClient parses stageTimer* fields")
relJson := FormatRelayStatePayload(cfg, st, "state", 1, 1700000000, "s1")
enc := EncryptRelayPayload(relJson, cfg.InternetPairingCode, "")
dec := ParseRelayEnvelope(enc, cfg.InternetPairingCode, "")
AssertTrue(IsObject(dec) && dec.ok && dec.stageTimerState = "running" && dec.stageTimerRemainingMs == 240000 && dec.stageTimerLabel = "Keynote",
    "#2: Relay envelope decodes stageTimer* fields")
webHtml := BuildWebRemoteHtml("10.4.1", 4456)
AssertTrue(InStr(webHtml, 'id="stageTimerBar"') && InStr(webHtml, "renderStageTimerBar") && InStr(webHtml, "stage_timer_control"),
    "#2: WebRemoteUI renders synced Podium Stage Timer bar")

; Reset returns idle
ExecuteHostStageTimerControl(cfg, st, "reset", 900)
hbIdle := hb._BuildMuteStateJson()
AssertTrue(st.timerState = "stopped" && InStr(hbIdle, '"stageTimerState":"idle"'), "#2: Reset maps stopped -> stageTimerState=idle")

; --- #8 1-Click Mark Edit Point + Auto-Chapter Markers ---
AssertTrue(cfg.MarkChapterHotkey = "" && cfg.AutoMarkFaultChapters == true, "#8: MarkChapterHotkey defaults unassigned ('') and AutoMarkFaultChapters defaults true")
AssertTrue(HostCompanionBridge.HasPermissionForCmd("Director", "mark_edit_point"), "#8: Director allowed mark_edit_point")
AssertTrue(HostCompanionBridge.HasPermissionForCmd("Presenter", "mark_edit_point"), "#8: Presenter allowed mark_edit_point")
AssertTrue(!HostCompanionBridge.HasPermissionForCmd("Tally-Only", "mark_edit_point"), "#8: Tally-Only blocked from mark_edit_point")

recActs := GetAllowedPillGestureActions("rec")
hasMarkAct := false
for _, a in recActs {
    if (a = "MarkEditPoint")
        hasMarkAct := true
}
AssertTrue(hasMarkAct && GetPillGestureDisplayLabel("MarkEditPoint") = "Mark Edit Point / Chapter", "#8: MarkEditPoint registered in REC pill gesture catalog")

; Manual marker logs exact timecode + scene to SessionTimeline & invokes CreateRecordChapter when OBS recording
SessionTimeline.Clear()
st.obsConnected := true
st.obsRecState := 1
st.obsRecElapsedSec := 3723 ; 01:02:03
st.currentSceneName := "Main Cam"
mockSent := []
mockWs := { sendText: (this, txt) => (mockSent.Push(txt), true) }
st.obsWs := mockWs
mkRes := ExecuteHostMarkEditPoint(cfg, st, "Key Quote", "Podium", false)
AssertTrue(mkRes.ok && mkRes.timecode = "01:02:03" && InStr(mkRes.label, "Main Cam") && SessionTimeline.Entries.Length >= 1,
    "#8: ExecuteHostMarkEditPoint records timestamped SessionTimeline bookmark with scene")
AssertTrue(mkRes.obsChapterSent && mockSent.Length >= 1 && InStr(mockSent[1], '"requestType":"CreateRecordChapter"'),
    "#8: Active OBS recording invokes OBS WS v5 CreateRecordChapter")

; Auto-fault chapters fire during active recording, ignore [TEST] alerts, and respect AutoMarkFaultChapters=false
tlCount1 := SessionTimeline.Entries.Length
AssertTrue(RecordAutoFaultChapterIfEnabled(cfg, st, "Feed Frozen", false) && SessionTimeline.Entries.Length == tlCount1 + 1,
    "#8: Auto-chapter drops [Auto] Feed Frozen bookmark during active recording")
AssertTrue(!RecordAutoFaultChapterIfEnabled(cfg, st, "Feed Frozen", true) && SessionTimeline.Entries.Length == tlCount1 + 1,
    "#8: Auto-chapter strictly ignores [TEST] sandbox alerts")
cfg.AutoMarkFaultChapters := false
AssertTrue(!RecordAutoFaultChapterIfEnabled(cfg, st, "Audio Clipping", false) && SessionTimeline.Entries.Length == tlCount1 + 1,
    "#8: Auto-chapter honors AutoMarkFaultChapters=false")
cfg.AutoMarkFaultChapters := true
st.obsRecState := 0
AssertTrue(!RecordAutoFaultChapterIfEnabled(cfg, st, "Audio Clipping", false), "#8: Auto-chapter stays silent when not recording")
AssertTrue(InStr(webHtml, 'id="markEditBtn"') && InStr(webHtml, 'data-cmd="mark_edit_point"'), "#8: WebRemoteUI exposes 44px Mark Edit Point button")

try FileDelete(tmpIni)
try FileDelete(tmpIni ".bak")
FileAppend("PASS=" passed " FAIL=" failed "`n", "*")
ExitApp(failed > 0 ? 1 : 0)
