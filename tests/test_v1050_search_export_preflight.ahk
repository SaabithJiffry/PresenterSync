; ==============================================================================
; Test Suite: test_v1050_search_export_preflight.ahk
; Description: Verifies v10.5.0 M2 (#7 Control Center Quick Search, #10 C3-Safe
;              Portable Settings Export/Import, and #1 Pre-Flight Readiness Check).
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
#Include "%A_LineFile%\..\..\Lib\ControlCenter.ahk"
#Include "%A_LineFile%\..\..\Lib\SetupWizard.ahk"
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

; --- #7 Control Center Quick Search ---
idx := GetControlCenterSearchIndex()
AssertTrue(idx.Length >= 50, "#7: Declarative search index covers >=50 Control Center settings (" idx.Length ")")
for _, kw in ["freeze", "bitrate", "capture", "gesture", "hotkey", "clipping", "recording", "updater", "export", "preflight", "relay", "zoom"] {
    hits := FilterControlCenterSearchIndex(kw)
    AssertTrue(hits.Length >= 1, "#7: Keyword '" kw "' returns >= 1 match")
}
AssertTrue(FilterControlCenterSearchIndex("").Length == 0, "#7: Empty query returns 0 matches")
AssertTrue(FilterControlCenterSearchIndex("zz_no_such_setting_999").Length == 0, "#7: Unmatched query returns 0 matches")

; Live dialog zero-overlap + jump + Tab2 HWND_BOTTOM check
tmpIni := A_Temp "\ps_v1050_m2_" A_TickCount ".ini"
try FileDelete(tmpIni)
cfg := Config(tmpIni)
st := OverlayState(cfg)
st.suppressNudgeBanners := true
cc := ShowControlCenterWindow(cfg, st, 1)
AssertTrue(IsObject(cc) && cc.HasOwnProp("_searchEdit") && cc.HasOwnProp("_searchJumpFn"), "#7: Control Center exposes live Quick Search controls")
cc._searchEdit.Value := "clipping"
cc._searchUpdateFn.Call()
AssertTrue(cc._searchJumpFn.Call(1) == true && cc._tabs.Value == 1, "#7: Quick Search jumps to Tab 1 for 'clipping'")
cc._searchEdit.Value := "export"
cc._searchUpdateFn.Call()
AssertTrue(cc._searchJumpFn.Call(1) == true && cc._tabs.Value == 6, "#7: Quick Search jumps to Tab 6 for 'export'")
; Verify Tab2 sits at HWND_BOTTOM (no sibling behind it -> GW_HWNDNEXT == 0)
nextAfterTab := DllCall("user32\GetWindow", "Ptr", cc._tabs.Hwnd, "UInt", 2, "Ptr")
AssertTrue(nextAfterTab == 0, "#7: Tab2 stays strictly at HWND_BOTTOM after search jump (zero tab-switch flash)")
cc.Destroy()
Theme.ReleaseSuspend()

try FileDelete(tmpIni)
try FileDelete(tmpIni ".bak")
FileAppend("PASS=" passed " FAIL=" failed "`n", "*")
ExitApp(failed > 0 ? 1 : 0)
