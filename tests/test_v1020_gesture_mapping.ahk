; ==============================================================================
; Test Suite: test_v1020_gesture_mapping.ahk
; Description: Milestone M7D-F — 150ms Scene Reset Delay, Upgrade Migration,
;              Recording Guardrails & Unified 4-Gesture Engine
; ==============================================================================
#Requires AutoHotkey v2.0
#SingleInstance Force

global g_IsTestMode := true
OnError((err, mode) => (FileAppend("RUNTIME ERROR: " err.Message " (" err.File ":" err.Line ")`n", "*"), ExitApp(2)))

#Include "%A_LineFile%\..\..\Lib\WebSocket.ahk"
#Include "%A_LineFile%\..\..\Lib\Crypto.ahk"
#Include "%A_LineFile%\..\..\Lib\RemoteBridgeClient.ahk"
#Include "%A_LineFile%\..\..\Lib\GUI_Config.ahk"
#Include "%A_LineFile%\..\..\Lib\OBS_Network.ahk"
#Include "%A_LineFile%\..\..\Lib\HudRenderer.ahk"
#Include "%A_LineFile%\..\..\Lib\ControlCenter.ahk"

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

; 1. Verify SceneResetDelayMs defaults to 150ms and clamps safely to [50, 1500]
AssertTrue(GetSceneResetDelayMs("") == 150, "Default SceneResetDelayMs is 150ms")
AssertTrue(GetSceneResetDelayMs({ SceneResetDelayMs: 10 }) == 50, "SceneResetDelayMs clamps lower bound to 50ms")
AssertTrue(GetSceneResetDelayMs({ SceneResetDelayMs: 5000 }) == 1500, "SceneResetDelayMs clamps upper bound to 1500ms")

; 2. Simulate upgrading from v10.1.1 INI (no [Gestures] GestureConfigVersion) -> enforces Primary safe defaults once
tmpIni := A_Temp "\ps_v1020_m7df_" A_TickCount ".ini"
if FileExist(tmpIni)
    FileDelete(tmpIni)
IniWrite("1", tmpIni, "Settings", "ShowIndicator")
IniWrite("1", tmpIni, "Settings", "ObsRecOnTap") ; old unrelated key

cfg := Config(tmpIni)
AssertTrue(cfg.SceneResetDelayMs == 150, "Primary Config SceneResetDelayMs defaults to 150ms")
AssertTrue(cfg.GestureConfigVersion == 2, "Upgrade sets GestureConfigVersion = 2")
AssertTrue(cfg.MicSingleTapAction = "ToggleMute" && cfg.MicDoubleTapAction = "Off" && cfg.MicLongPressAction = "Off" && cfg.MicVeryLongPressAction = "Off", "Primary Mute defaults match safe spec")
AssertTrue(cfg.RecSingleTapAction = "Off" && cfg.RecDoubleTapAction = "Off" && cfg.RecLongPressAction = "PauseResumeRec" && cfg.RecVeryLongPressAction = "StopRec", "Primary OBS Recording defaults match safe spec")
AssertTrue(cfg.SceneSingleTapAction = "Off" && cfg.SceneDoubleTapAction = "Off" && cfg.SceneLongPressAction = "TransitionScene" && cfg.SceneVeryLongPressAction = "ResetActiveScene", "Primary OBS Scene defaults match safe spec")

; Verify subsequent manual edit stays preserved across reload (one-time migration only)
cfg.RecSingleTapAction := "StartRec"
cfg.Write("Gestures", "RecSingleTapAction", "StartRec")
cfg2 := Config(tmpIni)
AssertTrue(cfg2.RecSingleTapAction = "StartRec", "Manual gesture customization persists after GestureConfigVersion=2 migration")

; 3. Verify Windows Remote safe defaults (ALL Off across Mute, Rec, Scene)
remDefs := GetDefaultPillGestures("remote")
allRemoteOff := true
for _, v in remDefs {
    if (v != "Off")
        allRemoteOff := false
}
AssertTrue(allRemoteOff && remDefs.Count == 12, "Windows Remote defaults ALL 12 gesture slots to Off")

; 4. Verify Recording safety guardrail: PauseResumeRec ignores when idle (recState == 0)
st := OverlayState(cfg2)
ctr := { pauseCalls: 0, stopCalls: 0, startCalls: 0, muteCalls: 0, transCalls: 0, resetCalls: 0 }
st.obsRecState := 0
st.recState := 0
st.obsRecPauseFn := (*) => (ctr.pauseCalls += 1, true)
resIdlePause := ExecutePrimaryPillGestureAction(cfg2, st, "rec", "PauseResumeRec")
AssertTrue(!resIdlePause && ctr.pauseCalls == 0, "PauseResumeRec cleanly ignores when OBS is not recording")

st.obsRecState := 1
st.recState := 1
resActPause := ExecutePrimaryPillGestureAction(cfg2, st, "rec", "PauseResumeRec")
AssertTrue(resActPause && ctr.pauseCalls == 1, "PauseResumeRec dispatches when OBS is actively recording")

; 5. Verify 0ms Single-Tap fast path when Double Tap == Off, and double-tap vs single-tap dispatch
tapLog := []
DispatchPillTapWithDoubleTap(st, "mic", "ToggleMute", "Off", (act, gk) => tapLog.Push(gk ":" act), 250)
AssertTrue(tapLog.Length == 1 && tapLog[1] = "single:ToggleMute", "0ms synchronous Single Tap executes immediately when Double Tap is Off")

tapLog2 := []
DispatchPillTapWithDoubleTap(st, "rec", "StartRec", "PauseResumeRec", (act, gk) => tapLog2.Push(gk ":" act), 250)
AssertTrue(tapLog2.Length == 0 && st._pillTapTimers.Has("rec"), "First tap arms disambiguation timer when Double Tap is mapped")
DispatchPillTapWithDoubleTap(st, "rec", "StartRec", "PauseResumeRec", (act, gk) => tapLog2.Push(gk ":" act), 250)
AssertTrue(tapLog2.Length == 1 && tapLog2[1] = "double:PauseResumeRec" && !st._pillTapTimers.Has("rec"), "Second tap cancels timer and fires Double Tap action immediately")

; 6. Check Windows Remote & OBS Network wiring in source
obsSrc := FileRead(A_ScriptDir "\..\Lib\OBS_Network.ahk", "UTF-8")
remSrc := FileRead(A_ScriptDir "\..\PresenterSync_Remote.ahk", "UTF-8")
AssertTrue(!InStr(obsSrc, "SetTimer(doneFn, -600)") && InStr(obsSrc, "GetSceneResetDelayMs(cfg)"), "OBS_Network replaces hardcoded -600ms with GetSceneResetDelayMs(cfg)")
AssertTrue(InStr(remSrc, "_LoadOrMigrateRemoteGesturePrefs") && InStr(remSrc, "ExecuteRemotePillGestureAction") && InStr(remSrc, "IsRemoteReadOnlyRole(cfg, state)"), "Windows Remote wires migration, 4-gesture dispatcher, and Tally-Only RBAC")

st.StopAllTimers()
try FileDelete(tmpIni)
FileAppend("PASS=" passed " FAIL=" failed "`n", "*")
ExitApp(failed > 0 ? 1 : 0)
