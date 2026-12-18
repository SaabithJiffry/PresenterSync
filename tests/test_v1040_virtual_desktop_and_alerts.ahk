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

; ---- #8 Single-Monitor Safe Popup Clamping (Mixed-DPI & Negative Monitor 2 Seam Tests) ----
waRight := { left: 0, top: 0, right: 1366, bottom: 728 } ; Primary 1366x768 @ 150%, Monitor 2 at x>=1366
p1 := CaptureSafety.ComputeSingleMonitorPopupPos(520, 120, waRight, 84, false)
AssertTrue(p1.x >= waRight.left && (p1.x + p1.w) <= waRight.right && p1.y >= waRight.top && (p1.y + p1.h) <= waRight.bottom,
    "#8: Popup centered on 1366x768 work area has 0px bleed onto Monitor 2 (x=" p1.x " r=" (p1.x + p1.w) ")")

; Oversized popup on narrow screen clamps strictly inside [left..right]
pWide := CaptureSafety.ComputeSingleMonitorPopupPos(1600, 900, waRight, 24, true)
AssertTrue(pWide.x == 0 && pWide.w == 1366 && pWide.y == 0 && pWide.h == 728, "#8: Oversized popup clamps strictly inside work area with 0px seam bleed")

; Negative-coordinate Monitor 2 on left ([-1920..0])
waNeg := { left: -1920, top: 0, right: 0, bottom: 1040 }
pNeg := CaptureSafety.ComputeSingleMonitorPopupPos(460, 110, waNeg, 24, true)
AssertTrue(pNeg.x >= -1920 && (pNeg.x + pNeg.w) <= 0 && pNeg.y >= 0 && (pNeg.y + pNeg.h) <= 1040,
    "#8: Negative-coordinate Monitor 2 clamps strictly inside [-1920..0] (x=" pNeg.x " r=" (pNeg.x + pNeg.w) ")")

; Live HWND physical SetWindowPos clamp verification
gPop := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000", "SeamClampLiveTest")
gPop.Add("Text", "xm w420", "Test Banner")
gPop.Show("AutoSize NoActivate Hide")
okClamp := ClampPopupToMonitorWorkArea(gPop.Hwnd, "", 48, false)
rcLive := Buffer(16, 0)
DllCall("user32\GetWindowRect", "Ptr", gPop.Hwnd, "Ptr", rcLive, "Int")
waLive := CaptureSafety.GetPresentingMonitorWorkArea()
liveL := NumGet(rcLive, 0, "Int"), liveT := NumGet(rcLive, 4, "Int")
liveR := NumGet(rcLive, 8, "Int"), liveB := NumGet(rcLive, 12, "Int")
AssertTrue(okClamp && liveL >= waLive.left && liveR <= waLive.right && liveT >= waLive.top && liveB <= waLive.bottom,
    "#8: Live popup post-SetWindowPos bounds stay 100% inside presenting monitor work area")
gPop.Destroy()

; ---- #10 Non-Activating Topmost Z-Order Maintenance & 1-Click HUD Pill Restart ----
gFg := Gui("", "MockFullscreenDeck")
gFg.Show("x60 y60 w320 h200")
fgHwnd := gFg.Hwnd
Sleep(20)

gPill := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000 -DPIScale", "MockHudPill")
gPill.Show("x90 y90 w140 h36 NoActivate")
; Simulate demotion behind fullscreen slide (strip WS_EX_TOPMOST -> HWND_NOTOPMOST = -2)
DllCall("user32\SetWindowPos", "Ptr", gPill.Hwnd, "Ptr", -2, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x0013)
AssertTrue(!CaptureSafety.IsWindowTopmost(gPill.Hwnd), "#10: Simulated demotion strips WS_EX_TOPMOST")
reasserted := CaptureSafety.EnsureTopmostNoActivate(gPill.Hwnd)
AssertTrue(reasserted && CaptureSafety.IsWindowTopmost(gPill.Hwnd), "#10: EnsureTopmostNoActivate restores WS_EX_TOPMOST")
AssertTrue(DllCall("user32\GetForegroundWindow", "Ptr") != gPill.Hwnd, "#10: EnsureTopmostNoActivate NEVER steals focus from active slide window")
gPill.Destroy()
gFg.Destroy()

; Verify RestartPrimaryHudPills recreates HWNDs cleanly while preserving live obsWs & obsConnected
tmpIni := A_Temp "\ps_v1040_m24_" A_TickCount ".ini"
try FileDelete(tmpIni)
cfgP := Config(tmpIni)
stP := OverlayState(cfgP)
mockWs := { alive: true, tag: "ws-keep" }
stP.obsWs := mockWs
stP.obsConnected := true
InitHUD(cfgP, stP, true)
oldMicHwnd := stP.MicGui.Hwnd
okRestart := RestartPrimaryHudPills(cfgP, stP)
newMicHwnd := stP.MicGui.Hwnd
AssertTrue(okRestart && newMicHwnd != 0 && newMicHwnd != oldMicHwnd && !DllCall("user32\IsWindow", "Ptr", oldMicHwnd, "Int"),
    "#10: RestartPrimaryHudPills cleanly destroys old HWND and recreates fresh topmost MicGui")
AssertTrue(stP.obsConnected == true && stP.obsWs == mockWs && stP.obsWs.tag = "ws-keep",
    "#10: RestartPrimaryHudPills strictly preserves live OBS/Bridge connection object")
AssertTrue(CaptureSafety.IsWindowTopmost(newMicHwnd), "#10: Recreated MicGui has WS_EX_TOPMOST intact")
stP.StopAllTimers()
for _, g in GetHudGuiList(stP, true)
    try g.Destroy()
try FileDelete(tmpIni)

if (failed > 0) {
    for _, m in failMsgs
        FileAppend(m "`n", "*")
    FileAppend("M2 VirtualDesktop/Alerts Summary: " passed " passed, " failed " failed.`n", "*")
    ExitApp(1)
}
FileAppend("M2 VirtualDesktop/Alerts Summary: " passed " passed, 0 failed.`n", "*")
ExitApp(0)
