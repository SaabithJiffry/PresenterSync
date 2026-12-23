; ==============================================================================
; Test Suite: test_v1050_audio_clipping_and_rec_guards.ahk
; Description: Verifies v10.5.0 M1.2 (#4 Audio Clipping Alert) and M1.3 (#3
;              Forgot to Record / Still Paused Safety Reminders).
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

tmpIni := A_Temp "\ps_v1050_clip_rec_" A_TickCount ".ini"
try FileDelete(tmpIni)
cfg := Config(tmpIni)
st := OverlayState(cfg)
st.suppressNudgeBanners := true
st.isMuted := false
st.isStandby := false

; --- #4 Audio Clipping Alert ---
; 1. InputVolumeMeters subscription bit (65536) stays active when only EnableAudioClippingAlert is true
cfg.EnableDeadMicWatchdog := false
cfg.EnableVoiceWhileMutedAlert := false
cfg.EnableRecPausedReminder := false
cfg.EnableNotRecordingReminder := false
cfg.EnableAudioClippingAlert := true
AssertTrue((GetObsEventSubscriptions(cfg) & 65536) == 65536, "#4: GetObsEventSubscriptions enables InputVolumeMeters when EnableAudioClippingAlert=true")
cfg.EnableAudioClippingAlert := false
AssertTrue((GetObsEventSubscriptions(cfg) & 65536) == 0, "#4: GetObsEventSubscriptions drops InputVolumeMeters when all audio meter alerts OFF")
cfg.EnableAudioClippingAlert := true
cfg.EnableRecPausedReminder := true

; 2. Brief peak (< 2000ms) does NOT false-alarm
AssertTrue(!EvaluateAudioClippingWatchdog(cfg, st, 0.99, true, 10000), "#4: Initial hot peak does not immediately trigger")
AssertTrue(!EvaluateAudioClippingWatchdog(cfg, st, 0.99, true, 11500), "#4: 1500ms hot peak (< 2000ms) does not false-alarm")
AssertTrue(!EvaluateAudioClippingWatchdog(cfg, st, 0.30, true, 11800) && st._clipSinceTick == 0, "#4: Normal level resets clipping timer")

; 3. Sustained peak >= 0.98 for >= 2000ms triggers while unmuted
EvaluateAudioClippingWatchdog(cfg, st, 0.99, true, 20000)
AssertTrue(EvaluateAudioClippingWatchdog(cfg, st, 0.99, true, 22100) && st.audioClippingWarn, "#4: Sustained >=0.98 peak for >=2000ms sets audioClippingWarn=true")
firstAlertTick := st._lastClipAlertTick
AssertTrue(firstAlertTick == 22100, "#4: Records last alert tick for cooldown")

; 4. Auto-clears after >= 1500ms of healthy peaks
EvaluateAudioClippingWatchdog(cfg, st, 0.40, true, 23000)
AssertTrue(st.audioClippingWarn, "#4: Does not flicker-clear before 1500ms healthy window")
EvaluateAudioClippingWatchdog(cfg, st, 0.40, true, 24600)
AssertTrue(!st.audioClippingWarn, "#4: Auto-clears after >=1500ms healthy audio")

; 5. Re-trigger cooldown prevents banner spam within 30s, while still updating live state
EvaluateAudioClippingWatchdog(cfg, st, 0.99, true, 30000)
EvaluateAudioClippingWatchdog(cfg, st, 0.99, true, 32100)
AssertTrue(st.audioClippingWarn && st._lastClipAlertTick == firstAlertTick, "#4: Cooldown suppresses repeat alert banner within 30s")

; 6. Muting immediately disarms & clears clipping state
st.isMuted := true
AssertTrue(!EvaluateAudioClippingWatchdog(cfg, st, 0.99, true, 33000) && !st.audioClippingWarn, "#4: Muted mic disarms and clears audioClippingWarn")
st.isMuted := false

; 7. HostBridge, RemoteBridgeClient, WAN Relay, and WebRemoteUI propagation
st.audioClippingWarn := true
hb := HostCompanionBridge()
hb.cfg := cfg
hb.state := st
hbJson := hb._BuildMuteStateJson()
AssertTrue(InStr(hbJson, '"audioClippingWarn":true'), "#4: HostBridge serializes audioClippingWarn")
ev := ParseHostBridgeWsEvent(hbJson)
AssertTrue(IsObject(ev) && ev.audioClippingWarn == true, "#4: RemoteBridgeClient parses audioClippingWarn")

cfg.InternetPairingCode := "PS-CLIP-1050"
relJson := FormatRelayStatePayload(cfg, st, "state", 1, 1700000000, "s1")
AssertTrue(InStr(relJson, '"audioClippingWarn":true'), "#4: Relay payload encodes audioClippingWarn")
enc := EncryptRelayPayload(relJson, cfg.InternetPairingCode, "")
dec := ParseRelayEnvelope(enc, cfg.InternetPairingCode, "")
AssertTrue(IsObject(dec) && dec.ok && dec.audioClippingWarn == true, "#4: Relay envelope decodes audioClippingWarn")

webHtml := BuildWebRemoteHtml("10.4.1", 4456)
AssertTrue(InStr(webHtml, 'id="clipBanner"') && InStr(webHtml, 'id="clipBadge"') && InStr(webHtml, "m.audioClippingWarn"),
    "#4: WebRemoteUI includes Audio Clipping banner and badge")

; --- #3 Forgot to Record / Still Paused Safety Reminders ---
; 8. Defaults: Paused-Too-Long ON (20s), Not-Recording OFF (60s)
AssertTrue(cfg.EnableRecPausedReminder == true && cfg.RecPausedReminderSec == 20, "#3: Paused-Too-Long defaults ON at 20s")
AssertTrue(cfg.EnableNotRecordingReminder == false && cfg.NotRecordingReminderSec == 60, "#3: Not-Recording defaults OFF at 60s")

; 9. Paused-Too-Long triggers after >= 20s sustained speech on non-BRB scene and clears immediately on resume
st.obsConnected := true
st.obsRecState := 2 ; paused
st.isMuted := false
st.isStandby := false
st.currentSceneName := "Main Camera"
AssertTrue(EvaluateRecordingSafetyReminders(cfg, st, 0.25, 100000) = "none", "#3: Initial speech while paused does not trigger prematurely")
AssertTrue(EvaluateRecordingSafetyReminders(cfg, st, 0.25, 115000) = "none", "#3: 15s speech (< 20s) does not trigger paused reminder")
AssertTrue(EvaluateRecordingSafetyReminders(cfg, st, 0.25, 120500) = "paused_speaking" && st.recReminderState = "paused_speaking",
    "#3: >=20s sustained speech while OBS recording paused triggers paused_speaking")

; 10. Resuming OBS recording clears paused_speaking immediately
st.obsRecState := 1
AssertTrue(EvaluateRecordingSafetyReminders(cfg, st, 0.25, 121000) = "none" && st.recReminderState = "none",
    "#3: Resuming recording clears paused_speaking immediately")

; 11. BRB scene suppresses paused reminder cleanly
st.obsRecState := 2
st.isStandby := true
EvaluateRecordingSafetyReminders(cfg, st, 0.25, 130000)
AssertTrue(EvaluateRecordingSafetyReminders(cfg, st, 0.25, 160000) = "none", "#3: BRB standby suppresses paused reminder")
st.isStandby := false

; 12. Not-Recording guard stays silent when default OFF
st.obsRecState := 0
EvaluateRecordingSafetyReminders(cfg, st, 0.25, 200000)
AssertTrue(EvaluateRecordingSafetyReminders(cfg, st, 0.25, 270000) = "none", "#3: Opt-in Not-Recording guard stays silent when OFF")

; 13. Opt-in Not-Recording guard triggers after 60s and honors once-per-session ignore
cfg.EnableNotRecordingReminder := true
EvaluateRecordingSafetyReminders(cfg, st, 0.25, 300000)
AssertTrue(EvaluateRecordingSafetyReminders(cfg, st, 0.25, 350000) = "none", "#3: 50s (< 60s) does not trigger not_recording")
AssertTrue(EvaluateRecordingSafetyReminders(cfg, st, 0.25, 361000) = "not_recording" && st.recReminderState = "not_recording",
    "#3: >=60s sustained speech triggers not_recording when opted in")
st._notRecIgnoredSession := true
AssertTrue(EvaluateRecordingSafetyReminders(cfg, st, 0.25, 430000) = "none", "#3: Ignore for Session suppresses further not_recording reminders")

; 14. Protocol v2 HostBridge, RemoteBridgeClient, WAN Relay & WebRemoteUI propagation for recReminderState
st.recReminderState := "paused_speaking"
hbJson2 := hb._BuildMuteStateJson()
AssertTrue(InStr(hbJson2, '"recReminderState":"paused_speaking"'), "#3: HostBridge serializes recReminderState")
ev2 := ParseHostBridgeWsEvent(hbJson2)
AssertTrue(IsObject(ev2) && ev2.recReminderState = "paused_speaking", "#3: RemoteBridgeClient parses recReminderState")
relJson2 := FormatRelayStatePayload(cfg, st, "state", 2, 1700000010, "s2")
enc2 := EncryptRelayPayload(relJson2, cfg.InternetPairingCode, "")
dec2 := ParseRelayEnvelope(enc2, cfg.InternetPairingCode, "")
AssertTrue(IsObject(dec2) && dec2.ok && dec2.recReminderState = "paused_speaking", "#3: Relay envelope decodes recReminderState")
AssertTrue(InStr(webHtml, 'id="recRemBanner"') && InStr(webHtml, "m.recReminderState"), "#3: WebRemoteUI includes recording reminder banner")

; --- #6 Test Alerts & Preview HUD Sandbox ---
cat := GetTestAlertCatalog()
AssertTrue(cat.Length == 9, "#6: Test alert catalog has all 9 required alert types (incl. System Mic Muted (OS))")
st.isMuted := false
st.obsRecState := 0
st.deadMicWarn := false
st.audioClippingWarn := false
st.sceneFreezeState := "ok"
st.recReminderState := "none"
tlBefore := SessionTimeline.Entries.Length
resT := TriggerTestAlertSandbox(cfg, st, "Audio Clipping", false)
AssertTrue(resT.ok && resT.isTest && resT.durationMs == 3000 && InStr(resT.message, "[TEST]") && resT.category = "audio_clipping",
    "#6: TriggerTestAlertSandbox returns isolated 3s [TEST] spec")
AssertTrue(!st.isMuted && st.obsRecState == 0 && !st.deadMicWarn && !st.audioClippingWarn && st.sceneFreezeState = "ok" && st.recReminderState = "none",
    "#6: Test alert sandbox NEVER mutates live OBS/HUD alert states")
AssertTrue(SessionTimeline.Entries.Length == tlBefore, "#6: Test alert sandbox NEVER records auto-chapters or timeline faults")
evTest := ParseHostBridgeWsEvent('{"type":"test_alert","category":"audio_clipping","message":"[TEST] Clip","accentHex":"EF4444","durationMs":3000,"isTest":true}')
AssertTrue(IsObject(evTest) && evTest.kind = "test_alert" && evTest.category = "audio_clipping" && evTest.isTest == true && evTest.durationMs == 3000,
    "#6: RemoteBridgeClient parses test_alert pulse cleanly")
AssertTrue(InStr(webHtml, 'm.type==="test_alert"'), "Audit F-03: WebRemoteUI handles forwarded test_alert frames")

; Audit F-01: HostBridgeBroadcastTestAlert forwards to authenticated WS clients using _BroadcastJsonToAuthenticated
global g_HostCompanionBridge := hb
hb.running := true
hb.clients := Map()
mockCli := { key: 9001, sock: 0, kind: "ws", authenticated: true, sendBuf: Buffer(4096, 0), sendLen: 4, closeAfterSend: false, closed: false, deviceId: "dev-test" }
hb.clients[9001] := mockCli
fwdCount := HostBridgeBroadcastTestAlert("audio_clipping", "[TEST] Clipping", "EF4444", 3000)
AssertTrue(fwdCount == 1 && mockCli.sendLen > 4, "Audit F-01: HostBridgeBroadcastTestAlert forwards to authenticated WS client")
hb.clients := Map()
hb.running := false
g_HostCompanionBridge := ""

; Audit F-02: SafetyWatchdogTick evaluates Recording Safety Reminders even when Dead-Mic & Clipping alerts are disabled
cfg.EnableDeadMicWatchdog := false
cfg.EnableAudioClippingAlert := false
cfg.EnableRecPausedReminder := true
cfg.RecPausedReminderSec := 5
st.obsConnected := true
st.obsRecState := 2
st.isMuted := false
st.isStandby := false
st.recReminderState := "none"
st._recPausedSpeakSinceTick := 0
st._recPausedLastSpeakTick := 0
st._recPausedDismissed := false
st.obsMicPeak := 0.25
st.obsMicPeakTick := A_TickCount
SafetyWatchdogTick(cfg, st)
AssertTrue(st._recPausedSpeakSinceTick > 0, "Audit F-02: SafetyWatchdogTick samples peak for Recording Reminders even when Dead-Mic and Clipping are disabled")

; Fresh-context Audit F2-01: WebRemoteUI recRemActBtn has static data-cmd binding, Director-only disabled gate, and session_reset clears v10.5.0 alert/stageTimer state
AssertTrue(InStr(webHtml, 'id="recRemActBtn" type="button" class="sm act role-dir" data-cmd="pause_record"'),
    "Audit F2-01: WebRemoteUI recRemActBtn includes data-cmd so startup [data-cmd] listener binds clicks")
AssertTrue(InStr(webHtml, 'rrB.disabled=(window._psRole!=="Director")'),
    "Audit F2-01: WebRemoteUI recRemActBtn enforces Director-only disabled state")
AssertTrue(InStr(webHtml, 'audioClippingWarn:false,recReminderState:"none",timerState:"stopped"') && InStr(webHtml, 'stageTimerState:"idle"'),
    "Audit F2-03: WebRemoteUI session_reset resets stageTimerState, audioClippingWarn, and recReminderState")

; Fresh-context Audit F2-04: GetObsEventSubscriptions retains InputVolumeMeters (65536) for Recording Reminders when Dead-Mic/Voice/Clipping are off
cfgSubs := { EnableDeadMicWatchdog: false, EnableVoiceWhileMutedAlert: false, EnableAudioClippingAlert: false, EnableRecPausedReminder: true, EnableNotRecordingReminder: false }
AssertTrue((GetObsEventSubscriptions(cfgSubs) & 65536) == 65536,
    "Audit F2-04: GetObsEventSubscriptions subscribes to InputVolumeMeters when only EnableRecPausedReminder is enabled")
cfgSubs.EnableRecPausedReminder := false
cfgSubs.EnableNotRecordingReminder := true
AssertTrue((GetObsEventSubscriptions(cfgSubs) & 65536) == 65536,
    "Audit F2-04: GetObsEventSubscriptions subscribes to InputVolumeMeters when only EnableNotRecordingReminder is enabled")
cfgSubs.EnableNotRecordingReminder := false
AssertTrue((GetObsEventSubscriptions(cfgSubs) & 65536) == 0,
    "Audit F2-04: GetObsEventSubscriptions drops InputVolumeMeters when all 5 audio meter watchdogs are disabled")

try FileDelete(tmpIni)
try FileDelete(tmpIni ".bak")
FileAppend("PASS=" passed " FAIL=" failed "`n", "*")
ExitApp(failed > 0 ? 1 : 0)
