; ==============================================================================
; Test Suite: test_v1020_responsive_windowfit.ahk
; Description: Verifies v10.2.0 M3 & M7D-B deterministic WindowFit engine:
;   - ComputeAnchoredRect, ClampOuterSize (1366x768 @ 150% DPI), ComputeMinDipSize
;   - Deterministic safe inference (no H on single-line, no B in Tab/GroupBox,
;     no auto FX/FW splits, same-row collision guard gap >= 8 DIP + R:1)
;   - Scrolled-resize baseline immutability (zero scroll-resize drift)
;   - Tab2 header recalculation & Close HWND state cleanup
;   - Real Primary & Windows Remote dialog instantiation across min, baseline,
;     1024x700, 1440x900, 1920x1080, and scrolled-resize asserting 0 overlaps & 0 clips
; ==============================================================================

#Requires AutoHotkey v2.0
#SingleInstance Force
#Warn VarUnset, StdOut
SetTimer(() => ExitApp(124), -50000)
OnError((err, mode) => (FileAppend("UNHANDLED_ERR: " err.Message " (" err.What ") at " err.File ":" err.Line "`n", "*"), ExitApp(1)))

global g_IsTestMode := true
global g_IsChildMode := (A_Args.Length >= 1 && A_Args[1] = "--audit-dialog-child")

#Include "%A_LineFile%\..\..\Lib\WebSocket.ahk"
#Include "%A_LineFile%\..\..\Lib\UIA.ahk"
#Include "%A_LineFile%\..\..\Lib\Crypto.ahk"
#Include "%A_LineFile%\..\..\Lib\Gdip.ahk"
#Include "%A_LineFile%\..\..\Lib\OBS_Network.ahk"
#Include "%A_LineFile%\..\..\Lib\SceneFreezeMonitor.ahk"
#Include "%A_LineFile%\..\..\Lib\GUI_Config.ahk"
#Include "%A_LineFile%\..\..\Lib\WindowFit.ahk"
#Include "%A_LineFile%\..\..\Lib\OperatorConsole.ahk"
#Include "%A_LineFile%\..\..\Lib\HudSnakeGame.ahk"
#Include "%A_LineFile%\..\..\Lib\HudArcadeBase.ahk"
#Include "%A_LineFile%\..\..\Lib\ArcadeVault.ahk"

Gdip.Startup()

passed := 0
failed := 0
traceFile := A_ScriptDir "\v1020_windowfit_results.log"
try FileDelete(traceFile)

TraceStep(msg) {
    global traceFile
    try FileAppend("[TRACE] " msg "`n", traceFile, "UTF-8")
}

AssertTrue(cond, label) {
    global passed, failed, traceFile
    if (cond) {
        passed++
    } else {
        failed++
        try FileAppend("FAIL: " label "`n", traceFile, "UTF-8")
        try FileAppend("FAIL: " label "`n", "*")
    }
}

GetSpecObj(hwnd, ctrlHwnd) {
    if (!WindowFit._states.Has(hwnd))
        return ""
    for item in WindowFit._states[hwnd].items {
        if (item.hwnd == ctrlHwnd)
            return item.spec
    }
    return ""
}

AuditCurrentViewport(hwnd, label, checkBottomClip := true) {
    global passed, failed
    if (!WindowFit._states.Has(hwnd)) {
        AssertTrue(false, label ": WindowFit state missing")
        return
    }
    st := WindowFit._states[hwnd]
    cr := WindowFit._GetClientSizePx(hwnd)
    clW := cr.w
    clH := cr.h
    if (clW <= 0 || clH <= 0) {
        AssertTrue(false, label ": invalid client rect")
        return
    }

    visCtrls := []
    tabWrappers := []
    gbWrappers := []
    for ctrl in st.g {
        if (!ctrl.Hwnd)
            continue
        parentHwnd := 0
        try parentHwnd := DllCall("GetParent", "ptr", ctrl.Hwnd, "ptr")
        if (parentHwnd && parentHwnd != hwnd)
            continue
        if (!DllCall("user32\IsWindowVisible", "ptr", ctrl.Hwnd))
            continue
        rc := WindowFit._GetChildClientRectPx(hwnd, ctrl.Hwnd)
        if (rc.w <= 0 || rc.h <= 0)
            continue
        rec := {ctrl: ctrl, hwnd: ctrl.Hwnd, type: ctrl.Type, x: rc.x, y: rc.y, w: rc.w, h: rc.h}
        if (rec.type = "Tab" || rec.type = "Tab2" || rec.type = "Tab3")
            tabWrappers.Push(rec)
        else if (rec.type = "GroupBox")
            gbWrappers.Push(rec)
        else
            visCtrls.Push(rec)
    }

    ; Bounds check for all visible children
    boundsOk := true
    boundFailMsg := ""
    allVis := []
    for t in tabWrappers
        allVis.Push(t)
    for gb in gbWrappers
        allVis.Push(gb)
    for vc in visCtrls
        allVis.Push(vc)

    allowBottomCheck := (checkBottomClip && st.pos == 0 && clH + 2 >= st.contentH)
    for r in allVis {
        if (r.x < -3 || r.x + r.w > clW + 3) {
            boundsOk := false
            boundFailMsg := Format("{} x=[{}..{}] clientW={}", r.type, r.x, r.x + r.w, clW)
            break
        }
        if (allowBottomCheck && (r.y < -3 || r.y + r.h > clH + 3)) {
            boundsOk := false
            boundFailMsg := Format("{} y=[{}..{}] clientH={}", r.type, r.y, r.y + r.h, clH)
            break
        }
    }
    AssertTrue(boundsOk, label ": zero clipped/escaped controls" (boundFailMsg != "" ? " (" boundFailMsg ")" : ""))

    ; Controls inside a Tab2 must stay inside the Tab2 viewport
    tabContOk := true
    tabContMsg := ""
    for tc in tabWrappers {
        for vc in visCtrls {
            cx := vc.x + vc.w * 0.5
            cy := vc.y + vc.h * 0.5
            if (cx >= tc.x && cx <= tc.x + tc.w && vc.y >= tc.y && vc.y < tc.y + tc.h - 2) {
                if (vc.x < tc.x + 1 || vc.x + vc.w > tc.x + tc.w + 2 || vc.y + vc.h > tc.y + tc.h + 2) {
                    tabContOk := false
                    tabContMsg := Format("{} [{},{} {}x{}] escapes Tab [{},{} {}x{}]", vc.type, vc.x, vc.y, vc.w, vc.h, tc.x, tc.y, tc.w, tc.h)
                    break 2
                }
            }
        }
    }
    AssertTrue(tabContOk, label ": tab child controls stay inside Tab2 bounds" (tabContMsg != "" ? " (" tabContMsg ")" : ""))

    ; Pairwise overlap check across non-container visible siblings (allow 2px chrome touch)
    ovOk := true
    ovMsg := ""
    n := visCtrls.Length
    Loop n {
        i := A_Index
        a := visCtrls[i]
        j := i + 1
        while (j <= n) {
            b := visCtrls[j]
            ox := Min(a.x + a.w, b.x + b.w) - Max(a.x, b.x)
            oy := Min(a.y + a.h, b.y + b.h) - Max(a.y, b.y)
            if (ox > 3 && oy > 3) {
                ovOk := false
                ovMsg := Format("{}[{},{} {}x{}] vs {}[{},{} {}x{}] ox={} oy={}", a.type, a.x, a.y, a.w, a.h, b.type, b.x, b.y, b.w, b.h, ox, oy)
                break 2
            }
            j++
        }
    }
    AssertTrue(ovOk, label ": zero pairwise visible control overlaps" (ovMsg != "" ? " (" ovMsg ")" : ""))
}

FindTabControl(g) {
    for ctrl in g {
        if (ctrl.Type = "Tab" || ctrl.Type = "Tab2" || ctrl.Type = "Tab3")
            return ctrl
    }
    return ""
}

AssertDialogLayoutClean(g, label) {
    if (!IsObject(g) || !g.Hwnd || !WindowFit._states.Has(g.Hwnd)) {
        AssertTrue(false, label ": dialog failed to register with WindowFit")
        return
    }
    hwnd := g.Hwnd
    st := WindowFit._states[hwnd]
    dpi := WindowFit._GetDpiScale(hwnd)
    wr0 := WindowFit._GetWindowRectPx(hwnd)
    cr0 := WindowFit._GetClientSizePx(hwnd)
    chromeW := wr0.w - cr0.w
    chromeH := wr0.h - cr0.h
    wa := WindowFit.GetActiveWorkArea(hwnd, true)
    minDip := WindowFit.ComputeMinDipSize(st.designW, st.designH, wa.r - wa.l, dpi, WindowFit.MaxFraction)
    minOuterH := Round(minDip.h * dpi) + chromeH
    sbW := (st.contentH > Round(minDip.h * dpi) + 1) ? DllCall("user32\GetSystemMetrics", "int", 2, "int") : 0

    viewports := [
        {name: "baseline", w: Round(st.designW * dpi) + chromeW, h: Round(st.designH * dpi) + chromeH, checkBot: true},
        {name: "min", w: Round(minDip.w * dpi) + chromeW + sbW, h: minOuterH, checkBot: false},
        {name: "1024x700", w: 1024, h: Max(700, Round(st.designH * dpi) + chromeH), checkBot: true},
        {name: "1440x900", w: 1440, h: 900, checkBot: true},
        {name: "1920x1080", w: 1920, h: 1080, checkBot: true}
    ]
    tc := FindTabControl(g)
    tabCount := IsObject(tc) ? DllCall("SendMessage", "ptr", tc.Hwnd, "uint", 0x1304, "ptr", 0, "ptr", 0, "int") : 0

    for vp in viewports {
        DllCall("user32\SetWindowPos", "ptr", hwnd, "ptr", 0, "int", 0, "int", 0, "int", vp.w, "int", vp.h, "uint", 0x0016)
        Sleep(20)
        WindowFit.ApplyResponsiveLayout(hwnd)
        WindowFit._Refresh(hwnd)
        if (tabCount > 0) {
            Loop tabCount {
                tc.Choose(A_Index)
                Sleep(10)
                AuditCurrentViewport(hwnd, label " [" vp.name " Tab " A_Index "]", vp.checkBot)
            }
            tc.Choose(1)
        } else {
            AuditCurrentViewport(hwnd, label " [" vp.name "]", vp.checkBot)
        }
    }

    ; Scrolled-resize test: shrink height, scroll down if scrollable, widen, restore baseline
    DllCall("user32\SetWindowPos", "ptr", hwnd, "ptr", 0, "int", 0, "int", 0, "int", Round(st.designW * dpi) + chromeW, "int", 280 + chromeH, "uint", 0x0016)
    Sleep(20)
    WindowFit.ApplyResponsiveLayout(hwnd)
    WindowFit._Refresh(hwnd)
    if (st.contentH > WindowFit._ViewH(hwnd) + 10)
        WindowFit._ScrollTo(hwnd, 60)
    DllCall("user32\SetWindowPos", "ptr", hwnd, "ptr", 0, "int", 0, "int", 0, "int", 1024, "int", 280 + chromeH, "uint", 0x0016)
    Sleep(20)
    WindowFit.ApplyResponsiveLayout(hwnd)
    WindowFit._Refresh(hwnd)
    AuditCurrentViewport(hwnd, label " [scrolled-wide]", false)

    ; Restore full un-clamped baseline -> scroll must snap cleanly back to 0 without drift
    baseW := Round(st.designW * dpi) + chromeW
    baseH := Round(st.designH * dpi) + chromeH
    DllCall("user32\SetWindowPos", "ptr", hwnd, "ptr", 0, "int", 0, "int", 0, "int", baseW, "int", baseH, "uint", 0x0016)
    Sleep(20)
    WindowFit.ApplyResponsiveLayout(hwnd)
    WindowFit._Refresh(hwnd)
    restoredViewH := WindowFit._ViewH(hwnd)
    if (st.contentH <= restoredViewH + 1)
        AssertTrue(st.pos == 0, label ": scroll resets cleanly to 0 after restore (pos=" st.pos ")")
    else
        AssertTrue(st.pos <= Max(0, st.contentH - restoredViewH), label ": scroll clamps cleanly after restore on compact screen (pos=" st.pos ")")
    AuditCurrentViewport(hwnd, label " [restored]", true)
}

AssertClampedMaxScrollReachable(g, label, clampedHeights) {
    if (!IsObject(g) || !g.Hwnd || !WindowFit._states.Has(g.Hwnd)) {
        AssertTrue(false, label ": WindowFit state missing for maxScroll check")
        return
    }
    hwnd := g.Hwnd
    st := WindowFit._states[hwnd]
    wr0 := WindowFit._GetWindowRectPx(hwnd)
    for clampH in clampedHeights {
        DllCall("user32\SetWindowPos", "ptr", hwnd, "ptr", 0, "int", 0, "int", 0, "int", wr0.w, "int", clampH, "uint", 0x0016)
        Sleep(20)
        WindowFit.ApplyResponsiveLayout(hwnd)
        WindowFit._Refresh(hwnd)
        maxPos := WindowFit.GetMaxScrollPos(hwnd)
        WindowFit.ScrollToMax(hwnd)
        Sleep(10)
        cr := WindowFit._GetClientSizePx(hwnd)
        bottomBtnOk := true
        failInfo := ""
        maxBtnBot := -99999
        bottomBtns := []
        for ctrl in st.g {
            if (!ctrl.Hwnd || ctrl.Type != "Button")
                continue
            if (!DllCall("user32\IsWindowVisible", "ptr", ctrl.Hwnd))
                continue
            rc := WindowFit._GetChildClientRectPx(hwnd, ctrl.Hwnd)
            if (rc.w <= 0 || rc.h <= 0)
                continue
            if (rc.y + rc.h > maxBtnBot)
                maxBtnBot := rc.y + rc.h
            bottomBtns.Push({ text: ctrl.Text, y: rc.y, b: rc.y + rc.h })
        }
        for b in bottomBtns {
            if (b.b >= maxBtnBot - 8) {
                if (b.y < 0 || b.b > cr.h) {
                    bottomBtnOk := false
                    failInfo := Format("btn '{}' top={} bot={} vs clientH={} maxPos={} pos={}", b.text, b.y, b.b, cr.h, maxPos, st.pos)
                    break
                }
            }
        }
        AssertTrue(bottomBtnOk, label " [clampH=" clampH " maxScroll]: bottom buttons 100% visible" (failInfo != "" ? " (" failInfo ")" : ""))
    }
}

CloseTestDialog(g) {
    if (!IsObject(g) || !g.Hwnd)
        return
    hwnd := g.Hwnd
    try PostMessage(0x0010, 0, 0, hwnd) ; WM_CLOSE runs registered cleanup
    if (WinExist("ahk_id " hwnd))
        WinWaitClose("ahk_id " hwnd, , 1)
    if (WinExist("ahk_id " hwnd)) {
        try WindowFit._OnCloseCleanup(g)
        try g.Destroy()
    }
}

; ============================================================================
; 1. Pure Math & 1366x768 @ 150% DPI Clamping
; ============================================================================
rStretch := WindowFit.ComputeAnchoredRect({x: 12, y: 10, w: 500, h: 200}, 600, 420, 900, 620, {W: 1, H: 1})
AssertTrue(rStretch.x == 12 && rStretch.y == 10 && rStretch.w == 800 && rStretch.h == 400, "W:1 H:1 stretches width & height accurately")

rCorner := WindowFit.ComputeAnchoredRect({x: 480, y: 370, w: 100, h: 32}, 600, 420, 900, 620, {R: 1, B: 1})
AssertTrue(rCorner.x == 780 && rCorner.y == 570 && rCorner.w == 100 && rCorner.h == 32, "R:1 B:1 pins control to bottom-right")

rCol2 := WindowFit.ComputeAnchoredRect({x: 310, y: 370, w: 280, h: 32}, 600, 420, 800, 420, {FX: 0.5, FW: 0.5, B: 1})
AssertTrue(rCol2.x == 410 && rCol2.w == 380 && rCol2.y == 370, "FX:0.5 FW:0.5 proportional column math")

rCenter := WindowFit.ComputeAnchoredRect({x: 200, y: 50, w: 200, h: 100}, 600, 400, 800, 400, {CX: 1})
AssertTrue(rCenter.x == 300 && rCenter.w == 200, "CX:1 horizontally centers control on grow")

fit150 := WindowFit.ClampOuterSize(900, 900, 1366, 728, 0.90)
AssertTrue(fit150.clamped && fit150.w == 900 && fit150.h == 655, "1366x768 @ 150% DPI clamps outer height <= 90% work area")

minDip150 := WindowFit.ComputeMinDipSize(720, 570, 1366, 1.5, 0.90)
AssertTrue(minDip150.w == 720 && minDip150.h == 260, "ComputeMinDipSize preserves 720 DIP width floor on 1366@150% while allowing vertical scroll shrink")

unclampedDip := WindowFit.ComputeUnclampedDesignDip(380, 720, [{x: 16, y: 12, w: 360, h: 20}, {x: 16, y: 790, w: 360, h: 24}], 20, 16)
AssertTrue(unclampedDip.w >= 396 && unclampedDip.h >= 830, "ComputeUnclampedDesignDip preserves true bottom extent (" Round(unclampedDip.h) ") when window is clamped to 720 DIP")

; #6 Pure math across 1366x768 @ 100%/125%/150% and 1920x1080 @ 100%/125%
for dpiCase in [1.0, 1.25, 1.5] {
    botPx := Round(760 * dpiCase)
    chPx := WindowFit.ComputeBottomReachableContentHeightPx(botPx, 750, 16, dpiCase)
    view1366 := Floor(728 * 0.90) - 44
    maxS := Max(0, chPx - view1366)
    AssertTrue((botPx - maxS) <= view1366, "M1.3: 1366x768 @" Round(dpiCase * 100) "% DPI maxScroll reaches bottommost control (" (botPx - maxS) " <= " view1366 ")")
}

; ============================================================================
; 2. Deterministic Safe Inference & Collision Guard Unit Tests
; ============================================================================
gInf := Gui("+AlwaysOnTop -MinimizeBox -MaximizeBox", "Safe Inference Guard Test")
edSingle := gInf.Add("Edit", "x14 y12 w360 h26", "Single line")
ddlSingle := gInf.Add("DropDownList", "x14 y46 w360 Choose1", ["One", "Two"])
btnRow1 := gInf.Add("Button", "x14 y84 w176 h28", "Half A")
btnRow2 := gInf.Add("Button", "x198 y84 w176 h28", "Half B")
edBlockedLeft := gInf.Add("Edit", "x14 y122 w300 h26", "Blocked right")
btnFixedRight := gInf.Add("Button", "x318 y122 w56 h26", "Go") ; gap=4 DIP < 8 -> blocks left W:1!
gb := gInf.Add("GroupBox", "x14 y158 w360 h100", "Container")
btnInsideGb := gInf.Add("Button", "x24 y220 w120 h26", "InnerBtn")
WindowFit.Show(gInf, "w390 h280 Center")

spEd := GetSpecObj(gInf.Hwnd, edSingle.Hwnd)
spDdl := GetSpecObj(gInf.Hwnd, ddlSingle.Hwnd)
spB1 := GetSpecObj(gInf.Hwnd, btnRow1.Hwnd)
spB2 := GetSpecObj(gInf.Hwnd, btnRow2.Hwnd)
spBlk := GetSpecObj(gInf.Hwnd, edBlockedLeft.Hwnd)
spInner := GetSpecObj(gInf.Hwnd, btnInsideGb.Hwnd)

AssertTrue(spEd.H == 0 && spDdl.H == 0 && spB1.H == 0, "Single-line Edit/DDL/Button never auto-infer H > 0")
AssertTrue(!spB1.hasFX && !spB1.hasFW && !spB2.hasFX && !spB2.hasFW, "Auto FX/FW button splitting is disabled (explicit only)")
AssertTrue(spBlk.W == 0, "Same-row collision guard clears W:1 when gap < 8 DIP or right sibling stationary")
AssertTrue(spInner.B == 0, "Controls inside GroupBox never auto-infer B:1")
CloseTestDialog(gInf)

; Pass-2 Same-Column B>0 Guard + Clamped-Screen Tall Dialog Simulation (1024x720 -> 1440x900 / 1920x1080)
gTall := Gui("+AlwaysOnTop", "Clamped Screen Footer Guard Test")
gTall.MarginX := 20, gTall.MarginY := 16
gTall.Add("Text", "xm y16 w360 h20", "Top Header")
edTallMic := gTall.Add("Edit", "xm y640 w360 h24", "Mic/Aux")
lblTallLower := gTall.Add("Text", "xm y676 w360 h20", "Mid-form Label Above Explicit Static Text")
txtTallStatus := gTall.Add("Text", "xm y706 w360 h20 Center", "Status: Explicit W:1 B:0")
btnTallFoot := gTall.Add("Button", "xm y738 w360 h32", "Save & Reconnect")
WindowFit.RegisterAnchor(gTall, edTallMic, {W: 1})
WindowFit.RegisterAnchor(gTall, txtTallStatus, {W: 1})
WindowFit.RegisterAnchor(gTall, btnTallFoot, {W: 1, B: 1})
WindowFit.Show(gTall, "w400 h700 Center")
tallSt := WindowFit._states[gTall.Hwnd]
spMidLbl := GetSpecObj(gTall.Hwnd, lblTallLower.Hwnd)
AssertTrue(tallSt.designH >= 780 && spMidLbl.B == 0, "Clamped Show captures unclamped designH (" Round(tallSt.designH) ") and leaves mid-form Text B=0")
; Verify Pass-2 clears inferred B:1 directly even when designH is artificially truncated to 710
WindowFit._pendingAnchors[gTall.Hwnd] := Map(txtTallStatus.Hwnd, {W: 1}, btnTallFoot.Hwnd, {W: 1, B: 1}, edTallMic.Hwnd, {W: 1})
truncItems := WindowFit._BuildResponsiveItems(gTall, 400, 710, WindowFit._GetDpiScale(gTall.Hwnd))
truncLblB := -1
for it in truncItems {
    if (it.hwnd == lblTallLower.Hwnd)
        truncLblB := it.spec.B
}
AssertTrue(truncLblB == 0, "Pass-2 same-column bottom-anchor guard clears B:1 above B:0 sibling even if designH is truncated")
for tallVp in [{n: "1024x720", w: 1024, h: 720}, {n: "1440x900", w: 1440, h: 900}, {n: "1920x1080", w: 1920, h: 1080}] {
    DllCall("user32\SetWindowPos", "ptr", gTall.Hwnd, "ptr", 0, "int", 0, "int", 0, "int", tallVp.w, "int", tallVp.h, "uint", 0x0016)
    Sleep(15)
    WindowFit.ApplyResponsiveLayout(gTall.Hwnd)
    WindowFit._Refresh(gTall.Hwnd)
    AuditCurrentViewport(gTall.Hwnd, "ClampedTall [" tallVp.n "]", false)
}
CloseTestDialog(gTall)

; P2-4 Fixpoint convergence: staggered-staircase A (x10..260) above B (x160..420) above explicit static C (x310..560, B=0)
gStair := Gui("+AlwaysOnTop", "Fixpoint Staircase Guard Test")
txtStairA := gStair.Add("Text", "x10 y320 w250 h20", "Staircase Top A")
txtStairB := gStair.Add("Text", "x160 y350 w260 h20", "Staircase Mid B")
txtStairC := gStair.Add("Text", "x310 y380 w250 h20", "Staircase Bot C")
WindowFit.RegisterAnchor(gStair, txtStairC, {W: 1})
WindowFit.Show(gStair, "x-32000 y-32000 w580 h415")
WindowFit._pendingAnchors[gStair.Hwnd] := Map(txtStairC.Hwnd, {W: 1})
stairItems := WindowFit._BuildResponsiveItems(gStair, 580, 415, WindowFit._GetDpiScale(gStair.Hwnd))
stairAB := -1, stairBB := -1
for it in stairItems {
    if (it.hwnd == txtStairA.Hwnd)
        stairAB := it.spec.B
    else if (it.hwnd == txtStairB.Hwnd)
        stairBB := it.spec.B
}
AssertTrue(stairAB == 0 && stairBB == 0, "Pass-2 fixpoint clears transitive B:1 along staggered-column staircase (A.B=" stairAB ", B.B=" stairBB ")")
CloseTestDialog(gStair)

; ============================================================================
; 3. Live GUI resize + Tab2 recalculation + Finding B floor + Scrolled-Resize Drift + Cleanup
; ============================================================================
g := Gui("+AlwaysOnTop +MaximizeBox", "M3 Responsive Test")
Theme.ApplyToWindow(g)
edSearch := g.Add("Edit", "x14 y12 w480 h26", "Search")
btnClear := g.Add("Button", "x502 y12 w84 h26", "Clear")
tabs := g.Add("Tab2", "x14 y46 w572 h300 +0x0400 -0x0200", ["General", "Advanced", "Logs"])
Theme.RegisterControl(g, tabs, "Tab")
tabs.UseTab(1)
lv := g.Add("ListView", "x26 y90 w548 h236 Grid", ["Col A", "Col B"])
tabs.UseTab()
btnLeft := g.Add("Button", "x14 y360 w180 h32", "Action 1")
btnMid := g.Add("Button", "x206 y360 w180 h32", "Action 2")
btnClose := g.Add("Button", "x398 y360 w188 h32", "Close")

WindowFit.RegisterAnchor(g, edSearch, {W: 1})
WindowFit.RegisterAnchor(g, btnClear, {R: 1})
WindowFit.RegisterAnchor(g, tabs, {W: 1, H: 1})
WindowFit.RegisterAnchor(g, lv, {W: 1, H: 1})
WindowFit.RegisterAnchor(g, btnLeft, {FX: 0.0, FW: 0.333, B: 1})
WindowFit.RegisterAnchor(g, btnMid, {FX: 0.333, FW: 0.334, B: 1})
WindowFit.RegisterAnchor(g, btnClose, {FX: 0.667, FW: 0.333, B: 1})

WindowFit.Show(g, "w600 h410 Center")
hwnd := g.Hwnd
AssertTrue(WindowFit._states.Has(hwnd), "WindowFit tracks responsive dialog")
tabs.GetPos(, , &tabW0, &tabH0)
btnClose.GetPos(&btnCloseX0, &btnCloseY0, &btnCloseW0)
edY0 := WindowFit._GetChildClientRectPx(hwnd, edSearch.Hwnd).y

g.Move(, , 880, 610)
Sleep(80)
WindowFit.ApplyResponsiveLayout(hwnd)
tabs.GetPos(, , &tabW1, &tabH1)
btnClear.GetPos(&clrX1)
btnClose.GetPos(&btnCloseX1, &btnCloseY1, &btnCloseW1)
AssertTrue(tabW1 > tabW0 + 180 && tabH1 > tabH0 + 120, "Tab2 expands both width (" tabW0 "->" tabW1 ") and height (" tabH0 "->" tabH1 ")")
AssertTrue(btnCloseY1 > btnCloseY0 + 120 && btnCloseW1 > btnCloseW0 + 40, "Footer button anchors bottom and scales proportionally")
AssertTrue(clrX1 > 650, "Top-right button tracks right edge (" clrX1 ")")
AssertTrue(Theme.RecalcTabHeaderSizes(tabs), "Theme.RecalcTabHeaderSizes succeeds on live Tab2")

WindowFit._OnSize(g, -1, 0, 0)
tabs.GetPos(, , &tabWMin)
AssertTrue(tabWMin == tabW1, "Minimize event (-1) does not collapse layout")

; Finding B shrink + scroll-resize drift test
st := WindowFit._states[hwnd]
st.designW := 600
st.designH := 600
g.Move(, , 600, 320)
Sleep(60)
WindowFit.ApplyResponsiveLayout(hwnd)
WindowFit._Refresh(hwnd)
AssertTrue(st.contentH > WindowFit._ViewH(hwnd), "Finding B vertical scrollbar activates when viewport shrinks below designH")
WindowFit._ScrollTo(hwnd, 75)
g.Move(, , 820, 320)
Sleep(40)
WindowFit.ApplyResponsiveLayout(hwnd)
WindowFit._Refresh(hwnd)
edYScrolled := WindowFit._GetChildClientRectPx(hwnd, edSearch.Hwnd).y
g.Move(, , 600, 650)
Sleep(40)
WindowFit.ApplyResponsiveLayout(hwnd)
WindowFit._Refresh(hwnd)
edYRestored := WindowFit._GetChildClientRectPx(hwnd, edSearch.Hwnd).y
AssertTrue(st.pos == 0 && Abs(edYRestored - edY0) <= 2, "Zero scroll-resize drift after shrink->scroll->widen->restore (y0=" edY0 " yRest=" edYRestored ")")

WindowFit._OnCloseCleanup(g)
g.Destroy()
AssertTrue(!WindowFit._states.Has(hwnd), "WindowFit._states releases closed HWND (no leak)")

; ============================================================================
; 4. REAL PRIMARY DIALOGS ZERO-OVERLAP & ZERO-CLIP AUDIT
; ============================================================================
TraceStep("Starting Primary dialog audit")
tmpIni := A_Temp "\ps_v1020_m7db_" A_TickCount ".ini"
if FileExist(tmpIni)
    FileDelete(tmpIni)
cfg := Config(tmpIni)
cfg.EnableWS := false
cfg.EnableZoom := false
cfg.EnableRemoteConnections := false
stOp := OverlayState(cfg)
stOp.suppressNudgeBanners := true

TraceStep("Open ControlCenter")
ccGui := ShowControlCenterWindow(cfg, stOp)
AssertDialogLayoutClean(ccGui, "Primary.ControlCenter(6Tabs)")
AssertClampedMaxScrollReachable(ccGui, "Primary.ControlCenter", [430, 520, 655])
CloseTestDialog(ccGui)

TraceStep("Open SetupWizard")
wizGui := ShowGuidedSetupWizard(cfg, stOp)
AssertDialogLayoutClean(wizGui, "Primary.SetupWizard")
AssertClampedMaxScrollReachable(wizGui, "Primary.SetupWizard", [420, 540, 655])
CloseTestDialog(wizGui)

TraceStep("Open HudGestures")
gestGui := ShowHudGestureSettingsUI(cfg, stOp, "primary")
AssertDialogLayoutClean(gestGui, "Primary.HudGestures")
CloseTestDialog(gestGui)

TraceStep("Open HelpWindow")
helpGui := ShowHelpWindow(cfg, stOp)
AssertDialogLayoutClean(helpGui, "Primary.HelpWindow")
CloseTestDialog(helpGui)

TraceStep("Open AboutWindow")
aboutGui := ShowAboutWindow(cfg, stOp)
AssertDialogLayoutClean(aboutGui, "Primary.AboutWindow")
CloseTestDialog(aboutGui)

TraceStep("Open ProfileManager")
profGui := ShowProfileManagerUI(cfg, stOp)
AssertDialogLayoutClean(profGui, "Primary.ProfileManager")
CloseTestDialog(profGui)

TraceStep("Open RemoteCompanionInfo")
compGui := ShowRemoteCompanionInfo(cfg, stOp)
AssertDialogLayoutClean(compGui, "Primary.RemoteCompanionInfo")
CloseTestDialog(compGui)

TraceStep("Open ObsSettings")
obsSetGui := ChangeObsSettingsUI(cfg, stOp)
AssertDialogLayoutClean(obsSetGui, "Primary.ObsSettings")
CloseTestDialog(obsSetGui)

TraceStep("Open AppHotkeys")
appHkGui := ChangeAppHotkeysUI(cfg, stOp)
AssertDialogLayoutClean(appHkGui, "Primary.AppHotkeys")
CloseTestDialog(appHkGui)

TraceStep("Open UpdateAvailablePrompt")

mockUpd := {
    updateAvailable: true,
    rollbackAvailable: false,
    isAlreadyInstalled: false,
    current: "10.2.0",
    latest: "10.3.0",
    channel: "Nightly",
    statusHeadline: "Nightly Update Ready (abcdef1)",
    infoBoxText: "Full title + detailed changelog body for layout validation.",
    releaseNotes: "Full release notes body",
    url: "https://github.com/SaabithJiffry/PresenterSync/releases",
    assetUrl: "",
    assetName: "PresenterSync.exe",
    sha256Url: "https://example.invalid/SHA256SUMS.txt",
    nightlyBuilds: [{label: "abcdef1 (Main)", sha: "abcdef1", shortSha: "abcdef1", title: "Sample Nightly", body: "Full description", url: "https://github.com/SaabithJiffry/PresenterSync"}]
}
updGui := ShowWindowsUpdateAvailableDialog(mockUpd, cfg)
AssertDialogLayoutClean(updGui, "Primary.UpdateAvailablePrompt")
CloseTestDialog(updGui)

; F-09: Verify WindowFit._OnCtrlFocus auto-scrolls an off-viewport child control into view
fGui := Gui("+Resize", "FocusScrollTest")
fBtns := []
Loop 16
    fBtns.Push(fGui.Add("Button", "xm y+14 w240 h34", "Row " A_Index))
WindowFit.Show(fGui, "w320 h200")
fHwnd := fGui.Hwnd
if (WindowFit._states.Has(fHwnd)) {
    WindowFit._ScrollTo(fHwnd, 0)
    WindowFit._OnCtrlFocus(fGui, fBtns[16])
    AssertTrue(WindowFit._states[fHwnd].pos > 0, "F-09: WindowFit._OnCtrlFocus scrolls bottom off-screen control into view (pos=" WindowFit._states[fHwnd].pos ")")
}
CloseTestDialog(fGui)

AssertTrue(OperatorConsole.Show(cfg, stOp), "OperatorConsole.Show opens")
opHwnd := OperatorConsole._gui.Hwnd
AssertTrue(OperatorConsole._gui.HasOwnProp("_isDark"), "OperatorConsole applies Theme.ApplyToWindow")
AssertTrue(WindowFit._states.Has(opHwnd) && WindowFit._states[opHwnd].responsive, "OperatorConsole enables responsive WindowFit")
AssertDialogLayoutClean(OperatorConsole._gui, "Primary.OperatorConsole")
OperatorConsole.Close()
AssertTrue(!WindowFit._states.Has(opHwnd) || !WinExist("ahk_id " opHwnd), "OperatorConsole closes cleanly")

; ============================================================================
; 5. REAL WINDOWS REMOTE DIALOGS ZERO-OVERLAP AUDIT (ISOLATED SUBPROCESS)
; ============================================================================
remSrc := FileRead(A_ScriptDir "\..\PresenterSync_Remote.ahk", "UTF-8")
lines := StrSplit(remSrc, "`n", "`r")
remoteRunner := A_Temp "\ps_remote_wf_runner_" A_TickCount ".ahk"
remoteLog := A_Temp "\ps_remote_wf_log_" A_TickCount ".txt"
TraceStep("Preparing Remote runner")
remClassPart := ""
remFnPart := ""
inClass := false
inFn := false
Loop lines.Length {
    cur := lines[A_Index]
    tCur := Trim(cur)
    if (!inClass && InStr(tCur, "class RemoteConfig") == 1)
        inClass := true
    if (inClass && InStr(tCur, "AppConfig := RemoteConfig()") == 1)
        inClass := false
    if (!inFn && InStr(tCur, "; --- REMOTE NETWORKING ENGINE ---") == 1)
        inFn := true
    if (inClass)
        remClassPart .= cur "`n"
    else if (inFn)
        remFnPart .= cur "`n"
}

repoRoot := A_ScriptDir "\.."
sh := Chr(35)
auditHelper := "global g_IsTestMode := true`n"
    . "global AppConfig := ''`n"
    . "global AppState := ''`n"
    . "global g_RemoteCli := { instanceName: '', pairingUri: '' }`n"
    . sh "Requires AutoHotkey v2.0`n"
    . sh "SingleInstance Force`n"
    . sh "Warn VarUnset, StdOut`n"
    . "SetTimer(() => ExitApp(124), -35000)`n"
    . "OnError((err, mode) => (FileAppend('REMOTE_ERR: ' err.Message ' (' err.File ':' err.Line ')``n', '*'), ExitApp(2)))`n"
for _, incRel in ["WebSocket.ahk", "Crypto.ahk", "RemoteBridgeClient.ahk", "Gdip.ahk", "QrCode.ahk", "BridgePairReceiver.ahk", "OBS_Network.ahk", "GUI_Config.ahk", "WindowFit.ahk", "HudSnakeGame.ahk", "HudArcadeBase.ahk", "ArcadeVault.ahk"]
    auditHelper .= sh 'Include "' repoRoot '\Lib\' incRel '"`n'

remoteBody := '
(
Gdip.Startup()
OnExit((*) => (Theme.Shutdown(), Gdip.Shutdown()))
tmpRemIni := "__INI__"
try FileDelete(tmpRemIni)
AppConfig := RemoteConfig(tmpRemIni)
AppConfig.HostAddress := "127.0.0.1"
AppConfig.SessionPairingCode := "ABC-123"
AppState := RemoteState(AppConfig)
passed := 0
failed := 0
logOut := "__LOG__"
try FileDelete(logOut)

AssertR(cond, lbl) {
    global passed, failed, logOut
    if (cond)
        passed++
    else {
        failed++
        FileAppend("FAIL: " lbl Chr(10), logOut, "UTF-8")
    }
}

CheckDlg(g, lbl) {
    if (!IsObject(g) || !g.Hwnd || !WindowFit._states.Has(g.Hwnd)) {
        AssertR(false, lbl ": WindowFit not registered")
        return
    }
    hwnd := g.Hwnd
    st := WindowFit._states[hwnd]
    dpi := WindowFit._GetDpiScale(hwnd)
    wr0 := WindowFit._GetWindowRectPx(hwnd)
    cr0 := WindowFit._GetClientSizePx(hwnd)
    cW := wr0.w - cr0.w
    cH := wr0.h - cr0.h
    wa := WindowFit.GetActiveWorkArea(hwnd, true)
    minD := WindowFit.ComputeMinDipSize(st.designW, st.designH, wa.r - wa.l, dpi, WindowFit.MaxFraction)
    sbW := (st.contentH > Round(minD.h * dpi) + 1) ? DllCall("user32\GetSystemMetrics", "int", 2, "int") : 0
    vps := [
        {n: "baseline", w: wr0.w, h: wr0.h, chkB: true},
        {n: "min", w: Round(minD.w * dpi) + cW + sbW, h: Round(minD.h * dpi) + cH, chkB: false},
        {n: "1024x700", w: 1024, h: Max(700, wr0.h), chkB: true},
        {n: "1440x900", w: 1440, h: 900, chkB: true},
        {n: "1920x1080", w: 1920, h: 1080, chkB: true}
    ]
    tc := ""
    for c in g {
        if (c.Type = "Tab" || c.Type = "Tab2" || c.Type = "Tab3") {
            tc := c
            break
        }
    }
    tCnt := IsObject(tc) ? DllCall("SendMessage", "ptr", tc.Hwnd, "uint", 0x1304, "ptr", 0, "ptr", 0, "int") : 0
    _CheckVp(vpName, chkBot) {
        cr := WindowFit._GetClientSizePx(hwnd)
        vis := []
        for c in st.g {
            if (!c.Hwnd)
                continue
            pH := 0
            try pH := DllCall("GetParent", "ptr", c.Hwnd, "ptr")
            if (pH && pH != hwnd)
                continue
            if (!DllCall("user32\IsWindowVisible", "ptr", c.Hwnd))
                continue
            rc := WindowFit._GetChildClientRectPx(hwnd, c.Hwnd)
            if (rc.w <= 0 || rc.h <= 0)
                continue
            if (c.Type = "Tab" || c.Type = "Tab2" || c.Type = "Tab3" || c.Type = "GroupBox")
                continue
            if (rc.x < -3 || rc.x + rc.w > cr.w + 3) {
                AssertR(false, lbl " [" vpName "]: clipped H " c.Type " [" rc.x ".." (rc.x + rc.w) "] vs " cr.w)
                return
            }
            if (chkBot && st.pos == 0 && cr.h + 2 >= st.contentH && (rc.y < -3 || rc.y + rc.h > cr.h + 3)) {
                AssertR(false, lbl " [" vpName "]: clipped V " c.Type " [" rc.y ".." (rc.y + rc.h) "] vs " cr.h)
                return
            }
            vis.Push({t: c.Type, x: rc.x, y: rc.y, w: rc.w, h: rc.h})
        }
        n := vis.Length
        Loop n {
            i := A_Index
            a := vis[i]
            j := i + 1
            while (j <= n) {
                b := vis[j]
                ox := Min(a.x + a.w, b.x + b.w) - Max(a.x, b.x)
                oy := Min(a.y + a.h, b.y + b.h) - Max(a.y, b.y)
                if (ox > 3 && oy > 3) {
                    AssertR(false, lbl " [" vpName "]: overlap " a.t " vs " b.t " ox=" ox " oy=" oy)
                    return
                }
                j++
            }
        }
        AssertR(true, lbl " [" vpName "]: clean")
    }
    for vp in vps {
        DllCall("user32\SetWindowPos", "ptr", hwnd, "ptr", 0, "int", 0, "int", 0, "int", vp.w, "int", vp.h, "uint", 0x0016)
        Sleep(15)
        WindowFit.ApplyResponsiveLayout(hwnd)
        WindowFit._Refresh(hwnd)
        if (tCnt > 0) {
            Loop tCnt {
                tc.Choose(A_Index)
                Sleep(10)
                _CheckVp(vp.n " Tab " A_Index, vp.chkB)
            }
            tc.Choose(1)
        } else {
            _CheckVp(vp.n, vp.chkB)
        }
    }
    DllCall("user32\SetWindowPos", "ptr", hwnd, "ptr", 0, "int", 0, "int", 0, "int", wr0.w, "int", wr0.h, "uint", 0x0016)
    Sleep(15)
    WindowFit.ApplyResponsiveLayout(hwnd)
    WindowFit._Refresh(hwnd)
}

CloseR(g) {
    if (!IsObject(g) || !g.Hwnd)
        return
    h := g.Hwnd
    try PostMessage(0x0010, 0, 0, h)
    WinWaitClose("ahk_id " h, , 1)
    if (WinExist("ahk_id " h)) {
        try WindowFit._OnCloseCleanup(g)
        try g.Destroy()
    }
}

gConn := ShowRemoteConnectionUI(AppConfig, AppState, false)
CheckDlg(gConn, "Remote.ConnectionUI")
; #6 Clamped 1366x768 @ 100%/125%/150% maxScroll check on ShowRemoteConnectionUI
for clampH in [430, 520, 655] {
    wrC := WindowFit._GetWindowRectPx(gConn.Hwnd)
    DllCall("user32\SetWindowPos", "ptr", gConn.Hwnd, "ptr", 0, "int", 0, "int", 0, "int", wrC.w, "int", clampH, "uint", 0x0016)
    Sleep(20)
    WindowFit.ApplyResponsiveLayout(gConn.Hwnd)
    WindowFit._Refresh(gConn.Hwnd)
    WindowFit.ScrollToMax(gConn.Hwnd)
    Sleep(10)
    crC := WindowFit._GetClientSizePx(gConn.Hwnd)
    maxBtnBot := -99999
    btns := []
    for c in gConn {
        if (!c.Hwnd || c.Type != "Button" || !DllCall("user32\IsWindowVisible", "ptr", c.Hwnd))
            continue
        rcB := WindowFit._GetChildClientRectPx(gConn.Hwnd, c.Hwnd)
        if (rcB.w > 0 && rcB.h > 0) {
            if (rcB.y + rcB.h > maxBtnBot)
                maxBtnBot := rcB.y + rcB.h
            btns.Push({ t: c.Text, y: rcB.y, b: rcB.y + rcB.h })
        }
    }
    btnOk := true
    btnErr := ""
    for b in btns {
        if (b.b >= maxBtnBot - 8 && (b.y < 0 || b.b > crC.h)) {
            btnOk := false
            btnErr := b.t " y=" b.y " b=" b.b " clH=" crC.h
            break
        }
    }
    AssertR(btnOk, "Remote.ConnectionUI [clampH=" clampH " maxScroll]: bottom buttons visible" (btnErr != "" ? " (" btnErr ")" : ""))
}
CloseR(gConn)

gWiz := ShowRemoteFirstRunWizard(AppConfig, AppState)
CheckDlg(gWiz, "Remote.FirstRunWizard")
CloseR(gWiz)

gBp := ShowRemoteBridgePairDialog(AppConfig, AppState)
CheckDlg(gBp, "Remote.BridgePairDialog")
CloseR(gBp)

gDeck := ShowRemoteTouchDeckGUI(AppConfig, AppState)
WindowFit.Show(gDeck, "w620 h520")
CheckDlg(gDeck, "Remote.TouchDeckGUI")
CloseR(gDeck)

gHelp := ShowRemoteHelpUI(AppConfig, AppState)
CheckDlg(gHelp, "Remote.HelpUI")
CloseR(gHelp)

gAbt := ShowRemoteAboutUI(AppConfig, AppState)
CheckDlg(gAbt, "Remote.AboutUI")
CloseR(gAbt)

gHk := ChangeRemoteAppHotkeysUI(AppConfig, AppState)
CheckDlg(gHk, "Remote.AppHotkeysUI")
CloseR(gHk)

try FileDelete(tmpRemIni)
FileAppend(Format("REMOTE_SUMMARY passed={} failed={}" Chr(10), passed, failed), logOut, "UTF-8")
ExitApp(failed > 0 ? 1 : 0)
)'
remoteBody := StrReplace(StrReplace(remoteBody, "__INI__", A_Temp "\ps_v1020_rem_wf_" A_TickCount ".ini"), "__LOG__", remoteLog)

FileAppend(auditHelper "`n" remClassPart "`n" remoteBody "`n" remFnPart "`n", remoteRunner, "UTF-8")
TraceStep("Launching Remote runner")
rcRem := RunWait('cmd.exe /c ""' A_AhkPath '" /ErrorStdOut=UTF-8 /force "' remoteRunner '" > "' remoteLog '.std" 2>&1"', , "Hide")
remOut := FileExist(remoteLog) ? FileRead(remoteLog, "UTF-8") : ""
remStd := FileExist(remoteLog ".std") ? FileRead(remoteLog ".std", "UTF-8") : ""
try FileDelete(remoteRunner)
try FileDelete(remoteLog)
try FileDelete(remoteLog ".std")
TraceStep("Remote runner finished rc=" rcRem)
AssertTrue(rcRem == 0 && InStr(remOut, "failed=0") > 0, "Real Windows Remote dialogs pass 0-overlap / 0-clip layout audit (rc=" rcRem ") " StrReplace(Trim(remOut " " remStd), "`n", " | "))

try FileDelete(tmpIni)
if (failed == 0)
    try FileDelete(traceFile)
Theme.Shutdown()
UIA.Shutdown()
Gdip.Shutdown()
FileAppend("PASS=" passed " FAIL=" failed "`n", "*")
ExitApp(failed > 0 ? 1 : 0)
