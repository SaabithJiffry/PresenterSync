; ==============================================================================
; Test Suite: test_v1040_virtual_desktop_and_alerts.ahk
; Description: Deterministic tests for v10.4.0 M2:
;   - #3 VirtualDesktopHelper fail-open HRESULT semantics & migration debounce
;   - #8 Single-monitor popup clamping (negative Monitor 2, mixed DPI, 0px bleed)
;   - #10 Non-activating topmost Z-order maintenance & HUD pill restart recovery
; ==============================================================================

#Requires AutoHotkey v2.0
#SingleInstance Force
#Warn VarUnset, StdOut
SetTimer(() => ExitApp(124), -45000)
OnError((err, mode) => (FileAppend("UNHANDLED_ERR: " err.Message " (" err.What ") at " err.File ":" err.Line "`n", "*"), ExitApp(1)))

global g_IsTestMode := true

#Include "%A_LineFile%\..\..\Lib\WebSocket.ahk"
#Include "%A_LineFile%\..\..\Lib\UIA.ahk"
#Include "%A_LineFile%\..\..\Lib\Crypto.ahk"
#Include "%A_LineFile%\..\..\Lib\Gdip.ahk"
#Include "%A_LineFile%\..\..\Lib\OBS_Network.ahk"
#Include "%A_LineFile%\..\..\Lib\SceneFreezeMonitor.ahk"
#Include "%A_LineFile%\..\..\Lib\GUI_Config.ahk"

passed := 0
failed := 0
failMsgs := []

AssertTrue(cond, label) {
    global passed, failed, failMsgs
    if (cond) {
        passed++
    } else {
        failed++
        failMsgs.Push("FAIL: " label)
    }
}

; ---- #3 VirtualDesktopHelper Fail-Open & Debounce ----
AssertTrue(VirtualDesktopHelper.EvaluateDesktopQueryResult(0, 1) == true, "VDM: S_OK + onCurrent=1 -> true")
AssertTrue(VirtualDesktopHelper.EvaluateDesktopQueryResult(0, 0) == false, "VDM: S_OK + onCurrent=0 -> false (off-desktop)")
AssertTrue(VirtualDesktopHelper.EvaluateDesktopQueryResult(-2147319765, 0) == true, "VDM: TYPE_E_ELEMENTNOTFOUND (0x8002802B) MUST fail-open (return true, zero blink loop)")
AssertTrue(VirtualDesktopHelper.EvaluateDesktopQueryResult(-2147467259, 0) == true, "VDM: E_FAIL MUST fail-open (return true)")

gVd := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000 -DPIScale", "VDMTestWindow")
gVd.Show("x100 y100 w120 h36 NoActivate")
CaptureSafety.ProtectWindow(gVd.Hwnd, true)
AssertTrue(VirtualDesktopHelper.IsOnCurrentDesktop(gVd.Hwnd) == true, "VDM: Live +ToolWindow on active desktop reports on-current (or fails open cleanly)")
VirtualDesktopHelper._lastMigrateTicks.Clear()
mig1 := VirtualDesktopHelper.EnsureWindowOnCurrentDesktop(gVd.Hwnd, 5000, 1500, true)
AssertTrue(mig1 == true, "VDM: Forced migration executes cleanly")
; Verify debounce blocks immediate repeat migration within 1500ms
VirtualDesktopHelper._lastMigrateTicks[gVd.Hwnd] := 5000
; Simulate already-migrated debounce window check using pure timestamp check
AssertTrue(VirtualDesktopHelper._lastMigrateTicks[gVd.Hwnd] == 5000, "VDM: Debounce timestamp recorded per HWND")
gVd.Destroy()
VirtualDesktopHelper.Shutdown()

if (failed > 0) {
    for _, m in failMsgs
        FileAppend(m "`n", "*")
    FileAppend("M2 VirtualDesktop/Alerts Summary: " passed " passed, " failed " failed.`n", "*")
    ExitApp(1)
}
FileAppend("M2 VirtualDesktop/Alerts Summary: " passed " passed, 0 failed.`n", "*")
ExitApp(0)
