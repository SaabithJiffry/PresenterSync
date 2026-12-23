#Requires AutoHotkey v2.0
#SingleInstance Force

global g_IsTestMode := true
#Include "%A_LineFile%\..\..\Lib\Gdip.ahk"
#Include "%A_LineFile%\..\..\Lib\DiagnosticLogger.ahk"
#Include "%A_LineFile%\..\..\Lib\GUI_Config.ahk"
#Include "%A_LineFile%\..\..\Lib\WindowFit.ahk"
#Include "%A_LineFile%\..\..\Lib\HudRenderer.ahk"
#Include "%A_LineFile%\..\..\Lib\OBS_Network.ahk"
#Include "%A_LineFile%\..\..\Lib\HelpCenter.ahk"
#Include "%A_LineFile%\..\..\Lib\ControlCenter.ahk"

passed := 0
failed := 0

AssertTrue(cond, msg) {
    global passed, failed
    if (cond) {
        passed += 1
    } else {
        failed += 1
        try FileAppend("FAIL: " msg "`n", "*")
    }
}

AssertEq(actual, expected, msg) {
    AssertTrue(actual == expected, msg " (expected=" String(expected) ", actual=" String(actual) ")")
}

MeasureBrightPct(hwnd, threshold := 230, usePrintClient := false, useScreen := false) {
    rc := Buffer(16, 0)
    DllCall("GetClientRect", "Ptr", hwnd, "Ptr", rc)
    w := NumGet(rc, 8, "Int"), h := NumGet(rc, 12, "Int")
    if (w <= 0 || h <= 0)
        return 100.0
    hdcWin := DllCall("GetDC", "Ptr", hwnd, "Ptr")
    hdcMem := DllCall("CreateCompatibleDC", "Ptr", hdcWin, "Ptr")
    bi := Buffer(40, 0)
    NumPut("UInt", 40, bi, 0), NumPut("Int", w, bi, 4), NumPut("Int", -h, bi, 8)
    NumPut("UShort", 1, bi, 12), NumPut("UShort", 32, bi, 14)
    pBits := 0
    hbm := DllCall("CreateDIBSection", "Ptr", hdcMem, "Ptr", bi, "UInt", 0, "Ptr*", &pBits, "Ptr", 0, "UInt", 0, "Ptr")
    obm := DllCall("SelectObject", "Ptr", hdcMem, "Ptr", hbm, "Ptr")
    ; Pre-fill with magenta sentinel so unpainted pixels are immediately detectable
    DllCall("RtlFillMemory", "Ptr", pBits, "UPtr", w * h * 4, "UChar", 0xFF)
    if (usePrintClient) {
        DllCall("user32\SendMessageW", "Ptr", hwnd, "UInt", 0x0318, "Ptr", hdcMem, "Ptr", 0x00000004, "Ptr") ; WM_PRINTCLIENT PRF_CLIENT
    } else if (useScreen) {
        pt := Buffer(8, 0)
        DllCall("ClientToScreen", "Ptr", hwnd, "Ptr", pt)
        sx := NumGet(pt, 0, "Int"), sy := NumGet(pt, 4, "Int")
        hdcScr := DllCall("GetDC", "Ptr", 0, "Ptr")
        DllCall("BitBlt", "Ptr", hdcMem, "Int", 0, "Int", 0, "Int", w, "Int", h, "Ptr", hdcScr, "Int", sx, "Int", sy, "UInt", 0x00CC0020)
        DllCall("ReleaseDC", "Ptr", 0, "Ptr", hdcScr)
    } else {
        DllCall("user32\PrintWindow", "Ptr", hwnd, "Ptr", hdcMem, "UInt", 2)
    }
    bright := 0, total := 0
    y := 0
    while (y < h) {
        x := 0
        while (x < w) {
            px := NumGet(pBits, (y * w + x) * 4, "UInt")
            r := (px >> 16) & 0xFF, g := (px >> 8) & 0xFF, b := px & 0xFF
            if (r >= threshold && g >= threshold && b >= threshold)
                bright += 1
            total += 1
            x += 4
        }
        y += 4
    }
    DllCall("SelectObject", "Ptr", hdcMem, "Ptr", obm)
    DllCall("DeleteObject", "Ptr", hbm)
    DllCall("DeleteDC", "Ptr", hdcMem)
    DllCall("ReleaseDC", "Ptr", hwnd, "Ptr", hdcWin)
    return Round(bright * 100.0 / Max(1, total), 2)
}

tmpIni := A_Temp "\PresenterSync_v1060_firstopen_" A_TickCount ".ini"
try FileDelete(tmpIni)
Gdip.Startup()
cfg := Config(tmpIni)
cfg.ThemeMode := "Dark"
cfg.ExcludeFromCapture := false
if (IsSet(CaptureSafety))
    CaptureSafety.SetGlobalExclude(false)
Theme.Init("Dark")
state := OverlayState(cfg)
state.hudCfg := cfg
InitHUD(cfg, state, false)

; Simulate active startup timer pressure while opening Control Center cold (#1 repro condition)
BusyTimer() {
    t0 := A_TickCount
    while (A_TickCount - t0 < 12) {
    }
}
SetTimer(BusyTimer, 30)

; =============================================================================
; 1. Cold Open #1 Dark Mode under active timer load (0 white blocks + flushed)
; =============================================================================
cc1 := ShowControlCenterWindow(cfg, state, 1)
AssertTrue(IsObject(cc1) && WinExist("ahk_id " cc1.Hwnd), "ControlCenter Open #1 created cleanly (Dark)")
hasUpdCc := DllCall("user32\GetUpdateRect", "Ptr", cc1.Hwnd, "Ptr", 0, "Int", 0, "Int")
hasUpdTab := DllCall("user32\GetUpdateRect", "Ptr", cc1._tabs.Hwnd, "Ptr", 0, "Int", 0, "Int")
AssertEq(hasUpdCc, 0, "Open #1 Dark: GetUpdateRect(ccGui) == 0 (synchronously flushed)")
AssertEq(hasUpdTab, 0, "Open #1 Dark: GetUpdateRect(Tab2) == 0 (synchronously flushed)")

scrBright1 := MeasureBrightPct(cc1.Hwnd, 230, false, true)
pwBright1 := MeasureBrightPct(cc1.Hwnd, 230, false, false)
AssertTrue(scrBright1 < 1.5, "Open #1 Dark screen capture has <1.5% bright pixels (actual=" scrBright1 "%)")
AssertTrue(pwBright1 < 1.5, "Open #1 Dark PrintWindow has <1.5% bright pixels (actual=" pwBright1 "%)")

; Verify Tab2 style includes -TCS_MULTILINE (-0x0200) and lblUpdNightlyWarn is Theme-registered
tabSt := DllCall("user32\GetWindowLongPtr", "Ptr", cc1._tabs.Hwnd, "Int", -16, "Ptr")
AssertTrue((tabSt & 0x0200) == 0, "ControlCenter Tab2 omits TCS_MULTILINE (0x0200)")
unthemedWarn := 0
for ctrl in cc1 {
    if (ctrl.Type = "Text" && InStr(ctrl.Text, "Nightly builds come from")) {
        if (!ctrl.HasOwnProp("_themeRole") || ctrl._themeRole != "tabWarning")
            unthemedWarn += 1
    }
}
AssertEq(unthemedWarn, 0, "lblUpdNightlyWarn is Theme-registered with tabWarning role")

; =============================================================================
; 2. Direct WM_PRINTCLIENT (0x0318) on Tab2 & ParentDialog memory DC fallback
; =============================================================================
tabPcBright := MeasureBrightPct(cc1._tabs.Hwnd, 230, true, false)
AssertTrue(tabPcBright < 1.5, "Tab2 WM_PRINTCLIENT renders Dark (actual bright=" tabPcBright "%)")

ccPcBright := MeasureBrightPct(cc1.Hwnd, 230, true, false)
AssertTrue(ccPcBright < 1.5, "ParentDialog WM_PRINTCLIENT memory DC renders Dark (actual bright=" ccPcBright "%)")

; Verify ParentDialogSubclassProc WM_ERASEBKGND with memory DC (WindowFromDC == 0) fills DARK_BG_BGR
hdcScr := DllCall("GetDC", "Ptr", 0, "Ptr")
hdcOff := DllCall("CreateCompatibleDC", "Ptr", hdcScr, "Ptr")
biOff := Buffer(40, 0)
NumPut("UInt", 40, biOff, 0), NumPut("Int", 32, biOff, 4), NumPut("Int", -32, biOff, 8)
NumPut("UShort", 1, biOff, 12), NumPut("UShort", 32, biOff, 14)
pBitsOff := 0
hbmOff := DllCall("CreateDIBSection", "Ptr", hdcOff, "Ptr", biOff, "UInt", 0, "Ptr*", &pBitsOff, "Ptr", 0, "UInt", 0, "Ptr")
obmOff := DllCall("SelectObject", "Ptr", hdcOff, "Ptr", hbmOff, "Ptr")
DllCall("RtlFillMemory", "Ptr", pBitsOff, "UPtr", 32 * 32 * 4, "UChar", 0xFF)
AssertEq(DllCall("user32\WindowFromDC", "Ptr", hdcOff, "Ptr"), 0, "Offscreen memory DC has WindowFromDC == 0")
eraseRet := DllCall("user32\SendMessageW", "Ptr", cc1.Hwnd, "UInt", 0x0014, "Ptr", hdcOff, "Ptr", 0, "Ptr")
AssertEq(eraseRet, 1, "ParentDialog WM_ERASEBKGND returns 1 for memory DC")
px0 := NumGet(pBitsOff, 0, "UInt")
r0 := (px0 >> 16) & 0xFF, g0 := (px0 >> 8) & 0xFF, b0 := px0 & 0xFF
AssertTrue(r0 < 64 && g0 < 64 && b0 < 64, Format("Memory-DC WM_ERASEBKGND filled dark BGR (actual=#{:02X}{:02X}{:02X})", r0, g0, b0))
DllCall("SelectObject", "Ptr", hdcOff, "Ptr", obmOff), DllCall("DeleteObject", "Ptr", hbmOff), DllCall("DeleteDC", "Ptr", hdcOff), DllCall("ReleaseDC", "Ptr", 0, "Ptr", hdcScr)

; =============================================================================
; 3. Zero-flash tab switching + Tab Change event fires under Fast subclass
; =============================================================================
global g_TabChangedCount := 0
global g_LastTabSel := 0
global g_VisDrop := 0
global g_NcPaint := 0
_OnTabChangeProbe(ctrl, *) {
    global g_TabChangedCount, g_LastTabSel
    g_TabChangedCount += 1
    g_LastTabSel := ctrl.Value
}
cc1._tabs.OnEvent("Change", _OnTabChangeProbe)
_FlashProbe(hwnd, uMsg, wParam, lParam, uId, dwRef) {
    global g_VisDrop, g_NcPaint
    res := DllCall("comctl32\DefSubclassProc", "Ptr", hwnd, "UInt", uMsg, "Ptr", wParam, "Ptr", lParam, "Ptr")
    if (uMsg == 0x000B && !DllCall("user32\IsWindowVisible", "Ptr", hwnd, "Int"))
        g_VisDrop += 1
    else if (uMsg == 0x0085)
        g_NcPaint += 1
    return res
}
pProbe := CallbackCreate(_FlashProbe, "Fast")
DllCall("comctl32\SetWindowSubclass", "Ptr", cc1.Hwnd, "Ptr", pProbe, "Ptr", 98, "Ptr", 0)
Loop 6 {
    cc1._tabs.Choose(A_Index)
    ; Simulate WM_NOTIFY / TCN_SELCHANGE path check via TCM_SETCURFOCUS on 2nd tab below
}
DllCall("comctl32\RemoveWindowSubclass", "Ptr", cc1.Hwnd, "Ptr", pProbe, "Ptr", 98)
CallbackFree(pProbe)
AssertEq(g_VisDrop, 0, "ControlCenter tab switches have 0 WS_VISIBLE drops")
AssertEq(g_NcPaint, 0, "ControlCenter tab switches have 0 WM_NCPAINT flashes")

; Verify clicking tab 2 header triggers Change callback cleanly under Fast subclass
tRc := Buffer(16, 0)
DllCall("user32\SendMessageW", "Ptr", cc1._tabs.Hwnd, "UInt", 0x130A, "Ptr", 1, "Ptr", tRc.Ptr, "Ptr") ; tab index 1 ("OBS & Stream")
cx := (NumGet(tRc, 0, "Int") + NumGet(tRc, 8, "Int")) // 2
cy := (NumGet(tRc, 4, "Int") + NumGet(tRc, 12, "Int")) // 2
lClick := ((cy & 0xFFFF) << 16) | (cx & 0xFFFF)
g_TabChangedCount := 0
DllCall("user32\SendMessageW", "Ptr", cc1._tabs.Hwnd, "UInt", 0x0201, "Ptr", 1, "Ptr", lClick, "Ptr") ; WM_LBUTTONDOWN
DllCall("user32\SendMessageW", "Ptr", cc1._tabs.Hwnd, "UInt", 0x0202, "Ptr", 0, "Ptr", lClick, "Ptr") ; WM_LBUTTONUP
Sleep(30) ; let queued AHK GUI Change event dispatch after Fast callback returns
AssertTrue(cc1._tabs.Value == 2, "Tab2 click selects tab 2 under Fast subclass (actual=" cc1._tabs.Value ")")
AssertTrue(g_TabChangedCount >= 1, "Tab2 Change event fired cleanly under Fast subclass (count=" g_TabChangedCount ")")
WinClose("ahk_id " cc1.Hwnd)

; =============================================================================
; 4. Light Mode Open #1 + Clamped Scrollability (1366x768 @ 150% proxy) + Sibling HelpWindow
; =============================================================================
SetTimer(BusyTimer, 0)
Theme.SetMode("Light")
ccLight := ShowControlCenterWindow(cfg, state, 1)
AssertTrue(IsObject(ccLight) && WinExist("ahk_id " ccLight.Hwnd), "ControlCenter Open #1 created cleanly (Light)")
AssertEq(DllCall("user32\GetUpdateRect", "Ptr", ccLight.Hwnd, "Ptr", 0, "Int", 0, "Int"), 0, "Open #1 Light: GetUpdateRect(ccGui) == 0")
AssertEq(DllCall("user32\GetUpdateRect", "Ptr", ccLight._tabs.Hwnd, "Ptr", 0, "Int", 0, "Int"), 0, "Open #1 Light: GetUpdateRect(Tab2) == 0")
WinClose("ahk_id " ccLight.Hwnd)

Theme.SetMode("Dark")
prevMaxFrac := WindowFit.MaxFraction
WindowFit.MaxFraction := 0.45
ccScroll := ShowControlCenterWindow(cfg, state, 1)
maxPos := WindowFit.GetMaxScrollPos(ccScroll.Hwnd)
AssertTrue(maxPos > 0, "Clamped ControlCenter activates vertical scrollbar (maxPos=" maxPos ")")
scrolled := WindowFit.ScrollToMax(ccScroll.Hwnd)
AssertEq(scrolled, maxPos, "Clamped ControlCenter scrolls cleanly to exact maxPos")
WinClose("ahk_id " ccScroll.Hwnd)
WindowFit.MaxFraction := prevMaxFrac

; Verify sibling HelpWindow also flushes cleanly with 0 white blocks
hw := ShowHelpWindow(cfg, state)
AssertTrue(IsObject(hw) && WinExist("ahk_id " hw.Hwnd), "Sibling HelpWindow opens cleanly")
AssertEq(DllCall("user32\GetUpdateRect", "Ptr", hw.Hwnd, "Ptr", 0, "Int", 0, "Int"), 0, "Sibling HelpWindow Open #1 flushed (GetUpdateRect == 0)")
hwBright := MeasureBrightPct(hw.Hwnd, 230, false, false)
AssertTrue(hwBright < 5.0, "Sibling HelpWindow Dark PrintWindow has no white blocks (actual=" hwBright "%)")
WinClose("ahk_id " hw.Hwnd)

; Ensure RDW_UPDATENOW (0x0185) is NOT used in TabFluentSubclassProc
guiSrc := FileRead(A_ScriptDir "\..\Lib\GUI_Config.ahk", "UTF-8")
tStart := InStr(guiSrc, "TabFluentSubclassProc(")
tEnd := InStr(guiSrc, "_FillParentDialogBackground(", , tStart)
tSrc := SubStr(guiSrc, tStart, tEnd - tStart)
AssertTrue(!InStr(tSrc, "0x0185") && !InStr(tSrc, "RedrawWindow"), "Refinement #3: TabFluentSubclassProc never calls RDW_UPDATENOW")

for _, g in GetHudGuiList(state, true) {
    try Gdip.ReleaseSurface(g.Hwnd)
    try g.Destroy()
}
Theme.Shutdown()
Gdip.Shutdown()
try FileDelete(tmpIni)
try FileAppend("PASS=" passed " FAIL=" failed "`n", "*")
ExitApp(failed > 0 ? 1 : 0)
