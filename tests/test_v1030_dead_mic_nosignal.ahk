#Requires AutoHotkey v2.0
#SingleInstance Force

OnError((err, mode) => (FileAppend("RUNTIME ERROR: " err.Message " (" err.File ":" err.Line ")`n", "*"), ExitApp(2)))

#Include ..\Lib\GUI_Config.ahk
#Include ..\Lib\OBS_Network.ahk
#Include ..\Lib\HudRenderer.ahk
#Include ..\Lib\HostBridge.ahk
#Include ..\Lib\WebRemoteUI.ahk
#Include ..\Lib\SceneFreezeMonitor.ahk

global g_IsTestMode := true
global pass := 0
global fail := 0

AssertTrue(cond, label) {
    global pass, fail
    if (cond) {
        pass += 1
        FileAppend("PASS: " label "`n", "*")
    } else {
        fail += 1
        FileAppend("FAIL: " label "`n", "*")
    }
}

; 1. OBS EventSubscriptions bitmask + mid-session Reidentify
cfgOn := { EnableDeadMicWatchdog: true, DeadMicThresholdSec: 20, DeadMicFloorDbfs: -55, targetMicName: "Shure USB Mic" }
cfgOff := { EnableDeadMicWatchdog: false, targetMicName: "Shure USB Mic" }
AssertTrue(GetObsEventSubscriptions(cfgOn) == (2047 | 65536), "#7: GetObsEventSubscriptions enables InputVolumeMeters when watchdog is on")
AssertTrue(GetObsEventSubscriptions(cfgOff) == 2047, "#7: GetObsEventSubscriptions excludes InputVolumeMeters when watchdog is off")

sentReidentify := ""
mockWs := { sent: "" }
mockWs.DefineProp("sendText", { Call: (this, txt) => (this.sent := txt, true) })
stReId := { obsConnected: true, obsWs: mockWs }
UpdateObsEventSubscriptions(cfgOff, stReId)
sentReidentify := mockWs.sent
AssertTrue(InStr(sentReidentify, '"op":3') && InStr(sentReidentify, '"eventSubscriptions":2047'), "#7: UpdateObsEventSubscriptions sends op=3 Reidentify with updated bitmask")

; 2. ParseObsInputVolumeMeterPeak: post-fader peak inputLevelsMul[ch][1], both key orders, empty [] -> 0.0, unrelated -> -1.0
jsonOrderA := '{"op":5,"d":{"eventType":"InputVolumeMeters","eventData":{"inputs":[{"inputName":"Desktop Audio","inputLevelsMul":[[0.8,0.9,0.9]]},{"inputName":"Shure USB Mic","inputLevelsMul":[[0.02,0.37,0.55],[0.01,0.44,0.61]]}]}}}'
jsonOrderB := '{"op":5,"d":{"eventType":"InputVolumeMeters","eventData":{"inputs":[{"inputLevelsMul":[[0.05,0.29,0.40]],"inputName":"Shure USB Mic"}]}}}'
jsonEmptyFader := '{"op":5,"d":{"eventType":"InputVolumeMeters","eventData":{"inputs":[{"inputLevelsMul":[],"inputName":"Shure USB Mic"}]}}}'
jsonMissingTarget := '{"op":5,"d":{"eventType":"InputVolumeMeters","eventData":{"inputs":[{"inputName":"Other Mic","inputLevelsMul":[[0.5,0.5,0.5]]}]}}}'

AssertTrue(Abs(ParseObsInputVolumeMeterPeak(jsonOrderA, "Shure USB Mic") - 0.44) < 0.001, "#7: ParseObsInputVolumeMeterPeak reads max post-fader channel peak inputLevelsMul[ch][1]")
AssertTrue(Abs(ParseObsInputVolumeMeterPeak(jsonOrderB, "Shure USB Mic") - 0.29) < 0.001, "#7: ParseObsInputVolumeMeterPeak handles inputLevelsMul before inputName")
AssertTrue(ParseObsInputVolumeMeterPeak(jsonEmptyFader, "Shure USB Mic") == 0.0, "#7: ParseObsInputVolumeMeterPeak treats empty [] (-inf dB fader) as 0.0")
AssertTrue(ParseObsInputVolumeMeterPeak(jsonMissingTarget, "Shure USB Mic") == -1.0, "#7: ParseObsInputVolumeMeterPeak ignores unrelated inputs (-1.0)")

; 3. Zero-log fast-path in HandleObsMessage + 250ms throttle
stFast := { obsWs: mockWs, obsMicPeak: -1.0, obsMicPeakTick: 0, _lastObsMeterParseTick: 0 }
HandleObsMessage(cfgOn, stFast, mockWs, jsonOrderA)
AssertTrue(Abs(stFast.obsMicPeak - 0.44) < 0.001 && stFast.obsMicPeakTick > 0, "#7: HandleObsMessage fast-path updates obsMicPeak on first InputVolumeMeters frame")
stFast.obsMicPeak := 0.11
HandleObsMessage(cfgOn, stFast, mockWs, jsonOrderB) ; immediate second call within 250ms must throttle cleanly
AssertTrue(Abs(stFast.obsMicPeak - 0.11) < 0.001, "#7: HandleObsMessage throttles InputVolumeMeters within 250ms window")

; 4. Watchdog arming guards, configurable duration/dBFS floor, single-fire & instant auto-clear
stWd := {
    isMuted: false,
    isStandby: false,
    deadMicWarn: false,
    micNoSignalState: "ok",
    micNoSignalSinceMs: 0,
    _deadMicSinceTick: 0,
    _lastDeadMicWarnTick: 0,
    _deadMicDismissedEpisode: false,
    _deadMicBannerGui: ""
}
; Floor at -55 dBFS is ~0.001778; 0.0005 triggers silent timer
AssertTrue(!EvaluateDeadMicWatchdog(cfgOn, stWd, 0.0005, true, 10000), "#7: Watchdog arms at 10000ms without firing immediately")
AssertTrue(!EvaluateDeadMicWatchdog(cfgOn, stWd, 0.0005, true, 29000), "#7: Watchdog waits full configurable 20s duration before firing")
AssertTrue(EvaluateDeadMicWatchdog(cfgOn, stWd, 0.0005, true, 30500), "#7: Watchdog fires once silent >= DeadMicThresholdSec")
AssertTrue(stWd.deadMicWarn && stWd.micNoSignalState = "no_signal" && stWd.micNoSignalSinceMs == 10000, "#7: Sets deadMicWarn + additive micNoSignalState/SinceMs")

; Signal returns above -55 dBFS (~0.005) -> instant auto-clear
AssertTrue(!EvaluateDeadMicWatchdog(cfgOn, stWd, 0.005, true, 31000), "#7: Audio return immediately returns false")
AssertTrue(!stWd.deadMicWarn && stWd.micNoSignalState = "ok" && stWd.micNoSignalSinceMs == 0, "#7: Audio return auto-clears micNoSignalState + deadMicWarn immediately")

; Disarms cleanly on mute / standby / disconnected
EvaluateDeadMicWatchdog(cfgOn, stWd, 0.0001, true, 40000)
EvaluateDeadMicWatchdog(cfgOn, stWd, 0.0001, true, 61000)
AssertTrue(stWd.micNoSignalState = "no_signal", "Precondition: second episode armed and fired")
stWd.isStandby := true
EvaluateDeadMicWatchdog(cfgOn, stWd, 0.0001, true, 62000)
AssertTrue(stWd.micNoSignalState = "ok" && stWd._deadMicSinceTick == 0, "#7: BRB Standby disarms and resets dead-mic timer")
stWd.isStandby := false
EvaluateDeadMicWatchdog(cfgOn, stWd, 0.0001, true, 70000)
EvaluateDeadMicWatchdog(cfgOn, stWd, 0.0001, true, 91000)
AssertTrue(stWd.micNoSignalState = "no_signal", "Precondition: third episode fired")
EvaluateDeadMicWatchdog(cfgOn, stWd, 0.0001, false, 92000)
AssertTrue(stWd.micNoSignalState = "ok" && stWd._deadMicSinceTick == 0, "#7: Disconnected (!isArmed) disarms and resets dead-mic timer")

; 5. Capture-safe all-HUDs-closed banner + WebSocket/Relay/Web Remote propagation
stHudOff := { isMuted: false, isStandby: false, ShowIndicator: false, ShowExtraHuds: false, _deadMicBannerGui: "", _deadMicDismissedEpisode: false }
AssertTrue(ShowMicNoSignalBanner(cfgOn, stHudOff) && IsObject(stHudOff._deadMicBannerGui) && WinExist("ahk_id " stHudOff._deadMicBannerGui.Hwnd), "#7: ShowMicNoSignalBanner displays cleanly even with all HUDs closed")
exStyle := WinGetExStyle("ahk_id " stHudOff._deadMicBannerGui.Hwnd)
AssertTrue((exStyle & 0x08000000) != 0, "#6/#7: Mic No-Signal banner has WS_EX_NOACTIVATE")
DismissMicNoSignalBanner(stHudOff)
AssertTrue(stHudOff._deadMicBannerGui = "", "#7: DismissMicNoSignalBanner destroys GUI cleanly")

stTel := { isMuted: false, isStandby: false, deadMicWarn: true, micNoSignalState: "no_signal", micNoSignalSinceMs: 42000, currentSceneName: "Main" }
mockBridge := { cfg: cfgOn, state: stTel, stateSeq: 5, _EnsureBootId: (this) => "b1" }
mockBridge.base := HostCompanionBridge.Prototype
hbJson := mockBridge._BuildStateFieldsJson()
AssertTrue(InStr(hbJson, '"micNoSignalState":"no_signal"') && InStr(hbJson, '"micNoSignalSinceMs":42000'), "#7: HostBridge serializes micNoSignalState and micNoSignalSinceMs")

relayJson := FormatRelayStatePayload(cfgOn, stTel)
AssertTrue(InStr(relayJson, '"micNoSignalState":"no_signal"') && InStr(relayJson, '"micNoSignalSinceMs":42000'), "#7: Relay JSON serializes micNoSignalState and micNoSignalSinceMs")

webHtml := BuildWebRemoteHtml("10.2.0", 4456)
AssertTrue(InStr(webHtml, 'id="micNoSigBanner"') && InStr(webHtml, "flMicNoSig") && InStr(webHtml, 'micNoSignalState'), "#7: Web Remote UI renders main & Float HUD no-signal warnings")

; 6. M6A Audit Regression Checks (P1-1, P1-2, P2-1, P2-3)
; P1-1: Idle PC with OBS off, Zoom off, and no slideshow must NOT arm dead-mic watchdog
stIdle := { isMuted: false, isStandby: false, obsConnected: false, zoomConnected: false, deadMicWarn: false, micNoSignalState: "no_signal", micNoSignalSinceMs: 1000, _deadMicSinceTick: 1000, _lastDeadMicWarnTick: 1000 }
SafetyWatchdogTick(cfgOn, stIdle)
AssertTrue(!stIdle.deadMicWarn && stIdle.micNoSignalState = "ok" && stIdle._deadMicSinceTick == 0, "P1-1: SafetyWatchdogTick does not arm or stay armed on idle PC without OBS/Zoom/Slideshow")

; P1-2: SyncUIState immediately clears micNoSignalState, micNoSignalSinceMs & banner on mute
stSync := { isMuted: false, isStandby: false, obsConnected: true, deadMicWarn: true, micNoSignalState: "no_signal", micNoSignalSinceMs: 5555, _deadMicSinceTick: 5555, _deadMicDismissedEpisode: true, _deadMicBannerGui: "", voiceWhileMuted: false, osMicMutedDrift: false, mutedVoiceAboveSince: 0, mutedVoiceQuietSince: 0, _optimisticMutePending: false, _reconcileAttempts: 0 }
ShowMicNoSignalBanner(cfgOn, stSync)
cfgSync := { IsMuted: false, AudioRoutingMode: 1, EnableAudioCue: false, EnableMuteToast: false, ShowVoiceMeter: false, WriteBoolDeferred: (this, s, k, v, d := 0) => true, WriteBool: (this, s, k, v) => true }
SyncUIState(cfgSync, stSync, true, false)
AssertTrue(stSync.isMuted && !stSync.deadMicWarn && stSync.micNoSignalState = "ok" && stSync.micNoSignalSinceMs == 0 && stSync._deadMicBannerGui = "", "P1-2: SyncUIState clears micNoSignalState, SinceMs, and banner immediately on mute")

; P2-3: InputVolumeMeters brace scan ignores {} in inputName AND peak-holds between 1s watchdog ticks
jsonCurly := '{"op":5,"d":{"eventType":"InputVolumeMeters","eventData":{"inputs":[{"inputName":"Stage {Mic} 1","inputLevelsMul":[[0.1,0.52,0.7]]}]}}}'
AssertTrue(Abs(ParseObsInputVolumeMeterPeak(jsonCurly, "Stage {Mic} 1") - 0.52) < 0.001, "P2-3: ParseObsInputVolumeMeterPeak ignores braces inside inputName")
stHold := { obsWs: mockWs, obsMicPeak: -1.0, obsMicPeakTick: 0, _obsMicPeakConsumed: true, _lastObsMeterParseTick: 0 }
HandleObsMessage(cfgOn, stHold, mockWs, jsonOrderA) ; 0.44
Sleep(260)
HandleObsMessage(cfgOn, stHold, mockWs, jsonEmptyFader) ; quiet sample before watchdog reads
AssertTrue(Abs(stHold.obsMicPeak - 0.44) < 0.001 && !stHold._obsMicPeakConsumed, "P2-3: HandleObsMessage peak-holds 0.44 across 250ms quiet sample until SafetyWatchdogTick consumes it")

; P2-1: GetActiveMonitorWorkArea checks MicGui safely
hudSrc := FileRead(A_ScriptDir "\..\Lib\HudRenderer.ahk", "UTF-8")
AssertTrue(InStr(hudSrc, 'state.HasOwnProp("MicGui")') > 0 && !InStr(hudSrc, 'state.HasOwnProp("MainGui")'), "P2-1: GetActiveMonitorWorkArea checks state.MicGui (never MainGui)")

; ---- #12 (M2.6) Pre-Fader Voice-While-Muted, Natural Speech Gap Tolerance & Case-Insensitive Matching ----
cfgVoiceOnly := { EnableDeadMicWatchdog: false, EnableVoiceWhileMutedAlert: true, targetMicName: "Shure USB Mic" }
AssertTrue(GetObsEventSubscriptions(cfgVoiceOnly) == (2047 | 65536), "#12: GetObsEventSubscriptions enables InputVolumeMeters when EnableVoiceWhileMutedAlert is on")

; Muted in OBS: post-fader peak is 0.0, while pre-fader inputPeak (index 3) is 0.24
jsonMutedVoice := '{"op":5,"d":{"eventType":"InputVolumeMeters","eventData":{"inputs":[{"inputName":"shure usb mic","inputLevelsMul":[[0.0,0.0,0.24],[0.0,0.0,0.19]]}]}}}'
lvMuted := ParseObsInputVolumeMeterLevels(jsonMutedVoice, "Shure USB Mic")
AssertTrue(lvMuted.ok && Abs(lvMuted.postFader - 0.0) < 0.001 && Abs(lvMuted.inputPeak - 0.24) < 0.001, "#12: ParseObsInputVolumeMeterLevels parses pre-fader inputPeak (0.24) while postFader is 0.0 and matches case-insensitively")

stPre := { obsWs: mockWs, obsMicPeak: -1.0, obsMicInputPeak: -1.0, obsMicPeakTick: 0, _lastObsMeterParseTick: 0 }
HandleObsMessage(cfgVoiceOnly, stPre, mockWs, jsonMutedVoice)
AssertTrue(Abs(stPre.obsMicInputPeak - 0.24) < 0.001 && Abs(stPre.obsMicPeak - 0.0) < 0.001, "#12: HandleObsMessage stores both obsMicInputPeak (pre-fader) and obsMicPeak (post-fader)")

; Natural conversational speech (peak 0.08 with 400ms inter-word pauses) triggers Voice-While-Muted cleanly
stSpeech := { isMuted: true, voiceWhileMuted: false, mutedVoiceAboveSince: 0, mutedVoiceQuietSince: 0, mutedVoiceLastLoudTick: 0 }
AssertTrue(!EvaluateMutedVoiceAlert(cfgVoiceOnly, stSpeech, 0.08, 1000), "#12: Speech starts at 1000ms")
AssertTrue(!EvaluateMutedVoiceAlert(cfgVoiceOnly, stSpeech, 0.01, 1400), "#12: Brief 400ms inter-word pause preserves accumulated speech window")
AssertTrue(!EvaluateMutedVoiceAlert(cfgVoiceOnly, stSpeech, 0.09, 1750), "#12: Speech resumes after brief pause")
AssertTrue(EvaluateMutedVoiceAlert(cfgVoiceOnly, stSpeech, 0.09, 2300) && stSpeech.voiceWhileMuted, "#12: Natural speech with brief inter-word gaps triggers voiceWhileMuted at >= 1200ms")
; Auto-clear after 1500ms quiet
AssertTrue(!EvaluateMutedVoiceAlert(cfgVoiceOnly, stSpeech, 0.005, 2500), "#12: Quiet period starts")
AssertTrue(EvaluateMutedVoiceAlert(cfgVoiceOnly, stSpeech, 0.005, 4100) && !stSpeech.voiceWhileMuted, "#12: Auto-clears after 1500ms quiet and re-arms cleanly")
; Single brief cough followed by > 600ms quiet resets cleanly (zero false alarm)
AssertTrue(!EvaluateMutedVoiceAlert(cfgVoiceOnly, stSpeech, 0.25, 5000), "#12: Single cough starts window")
AssertTrue(!EvaluateMutedVoiceAlert(cfgVoiceOnly, stSpeech, 0.005, 5800) && stSpeech.mutedVoiceAboveSince == 0, "#12: Gap > 600ms resets window so single cough never misfires")

FileAppend("SUMMARY: PASS=" pass " FAIL=" fail "`n", "*")
ExitApp(fail > 0 ? 1 : 0)
