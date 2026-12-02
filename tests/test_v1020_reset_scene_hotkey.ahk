; ==============================================================================
; Test Suite: test_v1020_reset_scene_hotkey.ahk
; Description: Milestone M7D-E — Dedicated Active Source Reset (#4) Shortcut Keystroke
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

tmpIni := A_Temp "\ps_v1020_m7de_" A_TickCount ".ini"
if FileExist(tmpIni)
    FileDelete(tmpIni)

; 1. Default ResetSceneHotkey is "" (unassigned) and persists custom hotkeys cleanly
cfg := Config(tmpIni)
AssertTrue(cfg.ResetSceneHotkey = "", "Primary ResetSceneHotkey defaults to empty unassigned string")
cfg.ResetSceneHotkey := "^!r"
cfg.Write("Settings", "ResetSceneHotkey", cfg.ResetSceneHotkey)
cfg2 := Config(tmpIni)
AssertTrue(cfg2.ResetSceneHotkey = "^!r", "Primary ResetSceneHotkey persists and reloads cleanly from INI")

; 2. Primary DispatchResetSceneHotkey honors hotkeysSuspended / kioskLocked and triggers ExecuteHostResetActiveScene
counter := { prim: 0, rem: 0 }
st := OverlayState(cfg2)
st.obsSceneResetFn := (*) => (counter.prim += 1, true)
st.hotkeysSuspended := true
AssertTrue(!DispatchResetSceneHotkey(cfg2, st) && counter.prim == 0, "Primary ResetSceneHotkey blocked while hotkeysSuspended is true")
st.hotkeysSuspended := false
st.kioskLocked := true
AssertTrue(!DispatchResetSceneHotkey(cfg2, st) && counter.prim == 0, "Primary ResetSceneHotkey blocked while kioskLocked is true")
st.kioskLocked := false
AssertTrue(DispatchResetSceneHotkey(cfg2, st) && counter.prim == 1, "Primary ResetSceneHotkey dispatches ExecuteHostResetActiveScene when active")

; 3. Windows Remote RBAC (C3): Tally-Only blocked, Presenter & Director permitted, hotkeysSuspended blocked
remSt := {
    remoteRole: "Tally-Only",
    hotkeysSuspended: false,
    kioskLocked: false,
    obsSceneResetFn: (*) => (counter.rem += 1, true)
}
remCfg := { ResetSceneHotkey: "^!r" }
AssertTrue(!DispatchRemoteResetSceneHotkey(remCfg, remSt) && counter.rem == 0, "Remote ResetSceneHotkey blocked for Tally-Only RBAC role (C3)")
remSt.remoteRole := "Presenter"
remSt.hotkeysSuspended := true
AssertTrue(!DispatchRemoteResetSceneHotkey(remCfg, remSt) && counter.rem == 0, "Remote ResetSceneHotkey blocked while hotkeysSuspended is true")
remSt.hotkeysSuspended := false
AssertTrue(DispatchRemoteResetSceneHotkey(remCfg, remSt) && counter.rem == 1, "Remote ResetSceneHotkey allowed for Presenter role")
remSt.remoteRole := "Director"
AssertTrue(DispatchRemoteResetSceneHotkey(remCfg, remSt) && counter.rem == 2, "Remote ResetSceneHotkey allowed for Director role")

; 4. Entry-script wiring checks for Primary & Remote UI / Help / Hotkey registration
primSrc := FileRead(A_ScriptDir "\..\PresenterSync.ahk", "UTF-8")
ccSrc := FileRead(A_ScriptDir "\..\Lib\ControlCenter.ahk", "UTF-8")
remSrc := FileRead(A_ScriptDir "\..\PresenterSync_Remote.ahk", "UTF-8")
AssertTrue(InStr(primSrc, "DispatchResetSceneHotkey(cfg, state)"), "Primary binds DispatchResetSceneHotkey in BindSystemHotkeys")
AssertTrue(InStr(ccSrc, "edHkResetScene") && InStr(ccSrc, '"resetScene"') && InStr(ccSrc, "Reset Active OBS Source:"), "ControlCenter, ChangeAppHotkeysUI, and HelpCenter expose ResetSceneHotkey")
AssertTrue(InStr(remSrc, "ResetSceneHotkey") && InStr(remSrc, "DispatchRemoteResetSceneHotkey") && InStr(remSrc, "IsRemoteReadOnlyRole"), "Remote persists, binds, exposes UI, and enforces RBAC on ResetSceneHotkey")

try FileDelete(tmpIni)
FileAppend("PASS=" passed " FAIL=" failed "`n", "*")
ExitApp(failed > 0 ? 1 : 0)
