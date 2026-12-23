; ==============================================================================
; Test Suite: test_v1061_all_windows_render_audit.ahk
; Description: Deterministic multi-window render, GroupBox Z-order, pixel-sampling,
;              overlap/clipping, GetUpdateRect, Dark/Light parity, and leak audit
;              across OperatorConsole and sibling Primary/Remote dialogs.
; ==============================================================================

#Requires AutoHotkey v2.0
#SingleInstance Force
#Warn VarUnset, StdOut
SetTimer(() => ExitApp(124), -50000)
OnError((err, mode) => (FileAppend("UNHANDLED_ERR: " err.Message " (" err.What ") at " err.File ":" err.Line "`n", "*"), ExitApp(1)))

#Include "%A_LineFile%\..\..\Lib\Gdip.ahk"
#Include "%A_LineFile%\..\..\Lib\DiagnosticLogger.ahk"
#Include "%A_LineFile%\..\..\Lib\GUI_Config.ahk"
#Include "%A_LineFile%\..\..\Lib\WindowFit.ahk"
#Include "%A_LineFile%\..\..\Lib\HudRenderer.ahk"
#Include "%A_LineFile%\..\..\Lib\OBS_Network.ahk"
#Include "%A_LineFile%\..\..\Lib\HelpCenter.ahk"
#Include "%A_LineFile%\..\..\Lib\ControlCenter.ahk"
#Include "%A_LineFile%\..\..\Lib\OperatorConsole.ahk"

global g_IsTestMode := true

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

GetChildRectInParent(parentHwnd, childHwnd) {
    rc := Buffer(16, 0)
    if (!DllCall("user32\GetWindowRect", "Ptr", childHwnd, "Ptr", rc))
        return { l: 0, t: 0, r: 0, b: 0, w: 0, h: 0 }
    DllCall("user32\MapWindowPoints", "Ptr", 0, "Ptr", parentHwnd, "Ptr", rc.Ptr, "UInt", 2)
    l := NumGet(rc, 0, "Int"), t := NumGet(rc, 4, "Int")
    r := NumGet(rc, 8, "Int"), b := NumGet(rc, 12, "Int")
    return { l: l, t: t, r: r, b: b, w: r - l, h: b - t }
}

; Capture window via PrintWindow(PW_RENDERFULLCONTENT) or WM_PRINTCLIENT and sample bright pixels (>= threshold)
; inside optional sub-rect (x1, y1, x2, y2 in client coords).
SampleWindowBrightPct(hwnd, threshold := 230, usePrintClient := false, subRect := "") {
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
    ; Pre-fill with white sentinel so any unpainted region immediately spikes bright%
    DllCall("RtlFillMemory", "Ptr", pBits, "UPtr", w * h * 4, "UChar", 0xFF)
    if (usePrintClient)
        DllCall("user32\SendMessageW", "Ptr", hwnd, "UInt", 0x0318, "Ptr", hdcMem, "Ptr", 0x00000004, "Ptr")
    else
        DllCall("user32\PrintWindow", "Ptr", hwnd, "Ptr", hdcMem, "UInt", 2)

    x1 := 0, y1 := 0, x2 := w, y2 := h
    if (IsObject(subRect)) {
        x1 := Max(0, Min(w - 1, Integer(subRect.l)))
        y1 := Max(0, Min(h - 1, Integer(subRect.t)))
        x2 := Max(x1 + 1, Min(w, Integer(subRect.r)))
        y2 := Max(y1 + 1, Min(h, Integer(subRect.b)))
    }
    bright := 0, total := 0
    y := y1
    while (y < y2) {
        x := x1
        while (x < x2) {
            px := NumGet(pBits, (y * w + x) * 4, "UInt")
            r := (px >> 16) & 0xFF, g := (px >> 8) & 0xFF, b := px & 0xFF
            if (r >= threshold && g >= threshold && b >= threshold)
                bright += 1
            total += 1
            x += 3
        }
        y += 3
    }
    DllCall("SelectObject", "Ptr", hdcMem, "Ptr", obm)
    DllCall("DeleteObject", "Ptr", hbm)
    DllCall("DeleteDC", "Ptr", hdcMem)
    DllCall("ReleaseDC", "Ptr", hwnd, "Ptr", hdcWin)
    return Round(bright * 100.0 / Max(1, total), 2)
}

; Verify that every GroupBox in guiObj sits strictly below every non-container leaf sibling in Win32 Z-order
CountGroupBoxesAboveLeafControls(guiObj) {
    gbSet := Map()
    tabSet := Map()
    for ctrl in guiObj {
        if (!ctrl.Hwnd)
            continue
        if (ctrl.Type = "GroupBox")
            gbSet[ctrl.Hwnd] := true
        else if (ctrl.Type = "Tab" || ctrl.Type = "Tab2" || ctrl.Type = "Tab3")
            tabSet[ctrl.Hwnd] := true
    }
    ; Walk Win32 Z-order from TOP (GW_CHILD=5) to BOTTOM (GW_HWNDNEXT=2)
    seenGroupBox := false
    badLeafBelowGb := 0
    cur := DllCall("user32\GetWindow", "Ptr", guiObj.Hwnd, "UInt", 5, "Ptr")
    while (cur) {
        if (gbSet.Has(cur)) {
            seenGroupBox := true
        } else if (!tabSet.Has(cur)) {
            if (seenGroupBox)
                badLeafBelowGb += 1
        }
        cur := DllCall("user32\GetWindow", "Ptr", cur, "UInt", 2, "Ptr")
    }
    return badLeafBelowGb
}

tmpIni := A_Temp "\PresenterSync_v1061_render_audit_" A_TickCount ".ini"
try FileDelete(tmpIni)
Gdip.Startup()
cfg := Config(tmpIni)
cfg.ThemeMode := "Dark"
cfg.ExcludeFromCapture := false
cfg.DualDeckMode := "Hybrid"
cfg.DualDeckLabelA := "English"
cfg.DualDeckLabelB := "Sinhala"
if (IsSet(CaptureSafety))
    CaptureSafety.SetGlobalExclude(false)
Theme.Init("Dark")
state := OverlayState(cfg)
state.hudCfg := cfg
state.obsConnected := true
state.sceneList := ["Main Cam", "Slides English", "Slides Sinhala"]
state.currentSceneName := "Main Cam"
state.previewSceneName := "Slides English"
state.dualDeckSlideA := 4
state.dualDeckSlideB := 4

; =============================================================================
; 1. OperatorConsole — Dark Mode Render, GroupBox Z-Order, Pixel & Overlap Audit
; =============================================================================
okOp := OperatorConsole.Show(cfg, state)
AssertTrue(okOp && OperatorConsole.IsOpen(), "OperatorConsole opens cleanly in Dark Mode")
opGui := OperatorConsole._gui
opHwnd := opGui.Hwnd

AssertEq(DllCall("user32\GetUpdateRect", "Ptr", opHwnd, "Ptr", 0, "Int", 0, "Int"), 0, "OperatorConsole Dark: GetUpdateRect == 0 after WindowFit.Show")
AssertEq(CountGroupBoxesAboveLeafControls(opGui), 0, "OperatorConsole Dark: 0 leaf controls trapped behind GroupBoxes in Z-order")

; Collect all 5 GroupBoxes sorted by top Y and verify 0 vertical overlap / header clipping
gbList := []
for ctrl in opGui {
    if (ctrl.Type = "GroupBox") {
        rc := GetChildRectInParent(opHwnd, ctrl.Hwnd)
        gbList.Push({ ctrl: ctrl, text: ctrl.Text, rc: rc })
    }
}
AssertEq(gbList.Length, 5, "OperatorConsole renders all 5 distinct GroupBox sections")

; Sort by rc.t ascending
i := 2
while (i <= gbList.Length) {
    curItem := gbList[i]
    j := i - 1
    while (j >= 1 && gbList[j].rc.t > curItem.rc.t) {
        gbList[j + 1] := gbList[j]
        j -= 1
    }
    gbList[j + 1] := curItem
    i += 1
}

Loop gbList.Length - 1 {
    upper := gbList[A_Index]
    lower := gbList[A_Index + 1]
    gapPx := lower.rc.t - upper.rc.b
    AssertTrue(gapPx >= 6, Format("OperatorConsole GroupBox gap '{}' -> '{}' is unclipped ({}px >= 6px)", upper.text, lower.text, gapPx))
}

; Verify footer sits strictly below gbRoster
rcRoster := gbList[5].rc
rcFooter := GetChildRectInParent(opHwnd, OperatorConsole._ctrls["btnPreFlight"].Hwnd)
AssertTrue(rcFooter.t >= rcRoster.b + 6, Format("OperatorConsole footer sits cleanly below Roster GroupBox (gap={}px)", rcFooter.t - rcRoster.b))

; Sample actual rendered pixels of EVERY GroupBox interior (must have 0 white/light blank panels)
opFullBright := SampleWindowBrightPct(opHwnd, 230, false)
AssertTrue(opFullBright < 4.0, "OperatorConsole Dark full window has <4% bright pixels (actual=" opFullBright "%)")

for idx, gbItem in gbList {
    ; Sample inset interior (skip 2px outer border)
    inset := { l: gbItem.rc.l + 4, t: gbItem.rc.t + 16, r: gbItem.rc.r - 4, b: gbItem.rc.b - 4 }
    inBright := SampleWindowBrightPct(opHwnd, 230, false, inset)
    AssertTrue(inBright < 5.0, Format("OperatorConsole GroupBox #{} ('{}') interior has no white block (bright={}%)", idx, gbItem.text, inBright))

    ; Also verify direct WM_PRINTCLIENT on each GroupBox paints Dark (not unpainted white)
    gbPcBright := SampleWindowBrightPct(gbItem.ctrl.Hwnd, 230, true)
    AssertTrue(gbPcBright < 5.0, Format("OperatorConsole GroupBox #{} WM_PRINTCLIENT paints Dark (bright={}%)", idx, gbPcBright))
}

; Verify dynamic WM_SETTEXT caption update (Refresh toggling Dual-Deck Linked -> Unlinked) stays Dark & accurate
DualDeckSync.ToggleLinked(cfg, state, false)
OperatorConsole.Refresh()
AssertTrue(InStr(OperatorConsole._ctrls["gbDual"].Text, "UNLINKED") > 0, "OperatorConsole GroupBox WM_SETTEXT updates Dual-Deck caption cleanly")
opPostRefreshBright := SampleWindowBrightPct(opHwnd, 230, false)
AssertTrue(opPostRefreshBright < 4.0, "OperatorConsole remains Dark after dynamic WM_SETTEXT Refresh (bright=" opPostRefreshBright "%)")

; Clamped 1366x768 @ 150% scrollability check on OperatorConsole
OperatorConsole.Close()
AssertTrue(!OperatorConsole.IsOpen() && !Theme.OpenWindows.Has(opHwnd), "OperatorConsole closes cleanly with 0 Theme.OpenWindows leak")

prevFrac := WindowFit.MaxFraction
WindowFit.MaxFraction := 0.45
OperatorConsole.Show(cfg, state)
opClampedHwnd := OperatorConsole._gui.Hwnd
maxScrollOp := WindowFit.GetMaxScrollPos(opClampedHwnd)
AssertTrue(maxScrollOp > 0, "Clamped OperatorConsole activates vertical scrollbar (maxPos=" maxScrollOp ")")
AssertEq(WindowFit.ScrollToMax(opClampedHwnd), maxScrollOp, "Clamped OperatorConsole scrolls cleanly to exact maxPos")
OperatorConsole.Close()
WindowFit.MaxFraction := prevFrac

; OperatorConsole Light Mode parity sanity
Theme.SetMode("Light")
OperatorConsole.Show(cfg, state)
opLightHwnd := OperatorConsole._gui.Hwnd
AssertEq(DllCall("user32\GetUpdateRect", "Ptr", opLightHwnd, "Ptr", 0, "Int", 0, "Int"), 0, "OperatorConsole Light: GetUpdateRect == 0")
opLightBright := SampleWindowBrightPct(opLightHwnd, 200, false)
AssertTrue(opLightBright > 40.0, "OperatorConsole Light Mode renders light surface cleanly (lightPct=" opLightBright "%)")
OperatorConsole.Close()

; =============================================================================
; 2. ShowDualDeckSetupUI — Dark Mode & Light Mode GroupBox Render Audit
; =============================================================================
Theme.SetMode("Dark")
ddGui := ShowDualDeckSetupUI(cfg, state)
AssertTrue(IsObject(ddGui) && WinExist("ahk_id " ddGui.Hwnd), "ShowDualDeckSetupUI opens cleanly in Dark Mode")
AssertEq(DllCall("user32\GetUpdateRect", "Ptr", ddGui.Hwnd, "Ptr", 0, "Int", 0, "Int"), 0, "DualDeckSetup Dark: GetUpdateRect == 0")
AssertEq(CountGroupBoxesAboveLeafControls(ddGui), 0, "DualDeckSetup Dark: 0 leaf controls behind GroupBoxes in Z-order")
ddGbs := []
for ctrl in ddGui {
    if (ctrl.Type = "GroupBox")
        ddGbs.Push({ ctrl: ctrl, rc: GetChildRectInParent(ddGui.Hwnd, ctrl.Hwnd), text: ctrl.Text })
}
AssertEq(ddGbs.Length, 2, "DualDeckSetup has 2 GroupBoxes (Deck A & Deck B)")
AssertTrue(ddGbs[2].rc.t >= ddGbs[1].rc.b + 6, "DualDeckSetup Deck A & Deck B GroupBoxes have clean vertical gap")
for idx, gbi in ddGbs {
    inset := { l: gbi.rc.l + 4, t: gbi.rc.t + 16, r: gbi.rc.r - 4, b: gbi.rc.b - 4 }
    bPct := SampleWindowBrightPct(ddGui.Hwnd, 230, false, inset)
    AssertTrue(bPct < 6.0, Format("DualDeckSetup GroupBox #{} ('{}') interior has no white block (bright={}%)", idx, gbi.text, bPct))
}
ddHwnd := ddGui.Hwnd
WinClose("ahk_id " ddHwnd)
AssertTrue(!Theme.OpenWindows.Has(ddHwnd), "DualDeckSetup unregisters cleanly on close")

; =============================================================================
; 3. Sibling Primary Dialogs Audit (Dark Mode + Light Mode Sanity + Zero Leaks)
; =============================================================================
AuditDialogDark(name, gObj, maxBright := 6.0) {
    AssertTrue(IsObject(gObj) && WinExist("ahk_id " gObj.Hwnd), name " opens cleanly in Dark Mode")
    if (!IsObject(gObj) || !WinExist("ahk_id " gObj.Hwnd))
        return
    h := gObj.Hwnd
    AssertEq(DllCall("user32\GetUpdateRect", "Ptr", h, "Ptr", 0, "Int", 0, "Int"), 0, name " Dark: GetUpdateRect == 0")
    AssertEq(CountGroupBoxesAboveLeafControls(gObj), 0, name " Dark: 0 GroupBox Z-order inversions")
    bPct := SampleWindowBrightPct(h, 230, false)
    AssertTrue(bPct < maxBright, Format("{} Dark has <{}% bright pixels (actual={}%)", name, maxBright, bPct))
    WinClose("ahk_id " h)
    AssertTrue(!Theme.OpenWindows.Has(h), name " unregisters cleanly on close")
}

; Pre-Flight Readiness Check (temporarily turn off g_IsTestMode only for UI creation, then restore)
g_IsTestMode := false
pfRes := ShowPreFlightReadinessDialog(cfg, state, { obsConnected: true, micPeak: 0.25, diskFreeGb: 50, bridgeOk: true })
g_IsTestMode := true
if (IsObject(pfRes) && pfRes.HasOwnProp("gui") && IsObject(pfRes.gui))
    AuditDialogDark("PreFlightReadiness", pfRes.gui, 6.0)
else
    AssertTrue(false, "PreFlightReadiness dialog returned valid gui")

; HelpCenter & About
AuditDialogDark("HelpCenter", ShowHelpWindow(cfg, state), 6.0)
AuditDialogDark("AboutWindow", ShowAboutWindow(cfg, state), 6.0)

; SelfUpdater dialog (mock response)
mockUpd := {
    ok: true, current: UIConstants.APP_VERSION, latest: UIConstants.APP_VERSION,
    channel: "Stable", isAlreadyInstalled: true, updateAvailable: false,
    statusHeadline: "Up to Date (v" UIConstants.APP_VERSION ")",
    url: "https://github.com/SaabithJiffry/PresenterSync/releases",
    releaseNotes: "Audit mock release notes.", assetName: "PresenterSync.exe",
    assetUrl: "", sha256Url: ""
}
g_IsTestMode := false
updGui := ShowWindowsUpdateAvailableDialog(mockUpd, cfg)
g_IsTestMode := true
AuditDialogDark("SelfUpdater", updGui, 6.0)

; SessionTimeline & DiagnosticLogger & CustomHudColors & StageNudge
g_IsTestMode := false
tlGui := SessionTimeline.ShowTimelineWindow(cfg, state)
dlRes := DiagnosticLogger.ShowLogViewerWindow(cfg, state)
g_IsTestMode := true
AuditDialogDark("SessionTimeline", tlGui, 6.0)
if (IsObject(dlRes) && dlRes.HasOwnProp("gui") && IsObject(dlRes.gui))
    AuditDialogDark("DiagnosticLogger", dlRes.gui, 6.0)
else
    AssertTrue(false, "DiagnosticLogger viewer returned valid gui")
AuditDialogDark("CustomHudColors", ConfigureCustomHudColorsUI(cfg, state), 8.0)
AuditDialogDark("StageNudge", PromptSendStageNudgeUI((*) => 0), 6.0)

; Light Mode sanity on HelpCenter & AboutWindow
Theme.SetMode("Light")
hwL := ShowHelpWindow(cfg, state)
AssertEq(DllCall("user32\GetUpdateRect", "Ptr", hwL.Hwnd, "Ptr", 0, "Int", 0, "Int"), 0, "HelpCenter Light: GetUpdateRect == 0")
AssertTrue(SampleWindowBrightPct(hwL.Hwnd, 200, false) > 35.0, "HelpCenter Light Mode renders light surface")
WinClose("ahk_id " hwL.Hwnd)

; =============================================================================
; 4. Windows Remote Source Theming Parity Guard
; =============================================================================
remSrc := FileRead(A_ScriptDir "\..\PresenterSync_Remote.ahk", "UTF-8")
AssertTrue(InStr(remSrc, 'Theme.RegisterControl(aboutGui, lblNightlyWarn, "Text", "warning")') > 0, "Remote ShowRemoteAboutUI registers lblNightlyWarn with Theme")
AssertTrue(InStr(remSrc, "CreateThemedRemoteDialog(") > 0 && InStr(remSrc, "Theme.ApplyToWindow(g)") > 0, "Remote dialogs use Theme.ApplyToWindow via CreateThemedRemoteDialog")

; Verify zero leaked OpenWindows entries
AssertEq(Theme.OpenWindows.Count, 0, "Zero leaked Theme.OpenWindows handles at test exit")

Theme.Shutdown()
Gdip.Shutdown()
try FileDelete(tmpIni)
try FileAppend("PASS=" passed " FAIL=" failed "`n", "*")
ExitApp(failed > 0 ? 1 : 0)
