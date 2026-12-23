#Requires AutoHotkey v2.0
; ============================================================================
; WindowFit.ahk - v10.2.0
; Deterministic work-area-clamped, DPI-consistent, resizable & auto-scrolling
; dialog layout engine.
;
; Usage: replace  dlg.Show(opts)  with  WindowFit.Show(dlg, opts)
;  - Separates physical pixels (work area, GetWindowRect, scroll px) from DIP
;    design coordinates consistently at 100%-175% DPI & across Monitor 2+.
;  - Stores immutable un-scrolled baseline DIP coordinates per child and
;    positions once via BeginDeferWindowPos (zero scroll-resize drift).
;  - Deterministic safe anchor inference: zero H on single-line controls,
;    zero B inside Tab/GroupBox containers, explicit-only FX/FW, and
;    same-row / same-column collision guards preventing overlap on resize.
;  - Supports optional "CaptureSafe" flag in opts (WDA_EXCLUDEFROMCAPTURE) and
;    "NoResponsive" to keep scroll/clamp behavior without repositioning children.
; ============================================================================

class WindowFit {
    static _states := Map()
    static _pendingAnchors := Map()
    static _autoEnabled := Map()
    static _hooked := false
    static MaxFraction := 0.90

    static _GetDpiScale(hwnd := 0) {
        dpi := 0
        if (hwnd)
            try dpi := DllCall("user32\GetDpiForWindow", "ptr", hwnd, "uint")
        return (dpi > 0 ? dpi : A_ScreenDPI) / 96.0
    }

    static _GetWindowRectPx(hwnd) {
        rc := Buffer(16, 0)
        if (!DllCall("user32\GetWindowRect", "ptr", hwnd, "ptr", rc))
            return {l: 0, t: 0, r: 0, b: 0, w: 0, h: 0}
        l := NumGet(rc, 0, "int")
        t := NumGet(rc, 4, "int")
        r := NumGet(rc, 8, "int")
        b := NumGet(rc, 12, "int")
        return {l: l, t: t, r: r, b: b, w: r - l, h: b - t}
    }

    static _GetClientSizePx(hwnd) {
        rc := Buffer(16, 0)
        if (!DllCall("user32\GetClientRect", "ptr", hwnd, "ptr", rc))
            return {w: 0, h: 0}
        return {w: NumGet(rc, 8, "int"), h: NumGet(rc, 12, "int")}
    }

    static _GetChildClientRectPx(parentHwnd, childHwnd) {
        rc := Buffer(16, 0)
        if (!DllCall("user32\GetWindowRect", "ptr", childHwnd, "ptr", rc))
            return {x: 0, y: 0, w: 0, h: 0}
        DllCall("user32\MapWindowPoints", "ptr", 0, "ptr", parentHwnd, "ptr", rc.Ptr, "uint", 2)
        l := NumGet(rc, 0, "int")
        t := NumGet(rc, 4, "int")
        r := NumGet(rc, 8, "int")
        b := NumGet(rc, 12, "int")
        return {x: l, y: t, w: r - l, h: b - t}
    }

    static _GetWorkAreaForMonitorHandle(hMon) {
        if (!hMon)
            return ""
        mi := Buffer(40, 0)
        NumPut("uint", 40, mi, 0)
        if (!DllCall("user32\GetMonitorInfoW", "ptr", hMon, "ptr", mi))
            return ""
        return {
            l: NumGet(mi, 20, "int"),
            t: NumGet(mi, 24, "int"),
            r: NumGet(mi, 28, "int"),
            b: NumGet(mi, 32, "int")
        }
    }

    static _PruneClosedStates() {
        dead := []
        for hwnd, _ in WindowFit._states {
            if (!WinExist("ahk_id " hwnd))
                dead.Push(hwnd)
        }
        for hwnd in dead {
            try WindowFit._states.Delete(hwnd)
            try WindowFit._pendingAnchors.Delete(hwnd)
            try WindowFit._autoEnabled.Delete(hwnd)
        }
    }

    static RegisterAnchor(g, ctrl, spec) {
        if (!IsObject(g) || !IsObject(ctrl) || !ctrl.Hwnd)
            return
        hwnd := g.Hwnd
        if (!WindowFit._pendingAnchors.Has(hwnd))
            WindowFit._pendingAnchors[hwnd] := Map()
        WindowFit._pendingAnchors[hwnd][ctrl.Hwnd] := WindowFit._NormalizeSpec(spec)
    }

    static EnableAutoResponsive(g, opts := "") {
        if (!IsObject(g) || !g.Hwnd)
            return
        WindowFit._autoEnabled[g.Hwnd] := opts
    }

    static _NormalizeSpec(spec) {
        if (IsObject(spec) && spec.HasOwnProp("_isNormSpec"))
            return spec
        getNum(k) {
            if (spec is Map)
                return spec.Has(k) ? Float(spec[k]) : 0.0
            if (IsObject(spec) && spec.HasOwnProp(k))
                return Float(spec.%k%)
            return 0.0
        }
        hasKey(k) {
            if (spec is Map)
                return spec.Has(k)
            return IsObject(spec) && spec.HasOwnProp(k)
        }
        return {
            _isNormSpec: true,
            L: getNum("L"),
            R: getNum("R"),
            W: getNum("W"),
            CX: getNum("CX"),
            hasFX: hasKey("FX"),
            FX: getNum("FX"),
            hasFW: hasKey("FW"),
            FW: getNum("FW"),
            T: getNum("T"),
            B: getNum("B"),
            H: getNum("H"),
            CY: getNum("CY")
        }
    }

    static _CloneSpec(spec) {
        s := WindowFit._NormalizeSpec(spec)
        return {
            _isNormSpec: true,
            L: s.L, R: s.R, W: s.W, CX: s.CX,
            hasFX: s.hasFX, FX: s.FX,
            hasFW: s.hasFW, FW: s.FW,
            T: s.T, B: s.B, H: s.H, CY: s.CY
        }
    }

    static ComputeAnchoredRect(base, designW, designH, effW, effH, spec) {
        s := WindowFit._NormalizeSpec(spec)
        dw := Float(effW - designW)
        dh := Float(effH - designH)
        if (s.hasFX || s.hasFW) {
            nx := base.x + Round((s.hasFX ? s.FX : 0.0) * dw)
            nw := Max(20, base.w + Round((s.hasFW ? s.FW : 0.0) * dw))
        } else {
            nx := base.x + Round(s.R * dw + s.CX * (dw / 2.0))
            nw := Max(20, base.w + Round(s.W * dw))
        }
        ny := base.y + Round(s.B * dh + s.CY * (dh / 2.0))
        nh := Max(16, base.h + Round(s.H * dh))
        return {x: nx, y: ny, w: nw, h: nh}
    }

    ; Pure helper: derive unclamped design size in DIP from current client DIP and child control DIP rects.
    static ComputeUnclampedDesignDip(clientW_dip, clientH_dip, childRectsDip, marginX := 8, marginY := 8) {
        maxW := Max(1.0, Float(clientW_dip))
        maxH := Max(1.0, Float(clientH_dip))
        if (IsObject(childRectsDip)) {
            for rc in childRectsDip {
                if (!IsObject(rc))
                    continue
                if ((rc.x + rc.w + marginX) > maxW)
                    maxW := rc.x + rc.w + marginX
                if ((rc.y + rc.h + marginY) > maxH)
                    maxH := rc.y + rc.h + marginY
            }
        }
        return {w: maxW, h: maxH}
    }

    ; Pure helper (unit-testable): clamp outer physical size to a fraction of physical work area.
    static ClampOuterSize(outerW, outerH, workW, workH, fraction := 0.90) {
        maxW := Max(320, Floor(workW * fraction))
        maxH := Max(240, Floor(workH * fraction))
        nw := Min(outerW, maxW)
        nh := Min(outerH, maxH)
        return {w: nw, h: nh, clamped: (nw != outerW || nh != outerH)}
    }

    ; Pure helper: keep rect inside physical work area (top-left clamp).
    static ClampPosition(x, y, w, h, wl, wt, wr, wb) {
        nx := Min(x, wr - w)
        ny := Min(y, wb - h)
        nx := Max(nx, wl)
        ny := Max(ny, wt)
        return {x: nx, y: ny}
    }

    ; Pure helper: physical scroll position clamp.
    static ClampScrollPos(pos, contentH, viewH) {
        maxPos := Max(0, contentH - viewH)
        return Max(0, Min(pos, maxPos))
    }

    ; Pure helper: guarantee scrollable contentH reaches past the true bottommost rendered child plus clean padding.
    static ComputeBottomReachableContentHeightPx(maxChildBottomPx, designH_dip, marginY_dip, dpiScale) {
        scale := Max(0.5, Float(dpiScale))
        padPx := Round(Max(12.0, Float(marginY_dip)) * scale)
        designPx := Round(Float(designH_dip) * scale)
        return Max(designPx, Ceil(Float(maxChildBottomPx)) + padPx)
    }

    static GetMaxScrollPos(hwnd) {
        if (!WindowFit._states.Has(hwnd))
            return 0
        st := WindowFit._states[hwnd]
        viewH := WindowFit._ViewH(hwnd)
        return Max(0, st.contentH - viewH)
    }

    static ScrollToMax(hwnd) {
        if (!WindowFit._states.Has(hwnd))
            return 0
        maxPos := WindowFit.GetMaxScrollPos(hwnd)
        WindowFit._ScrollTo(hwnd, maxPos)
        return WindowFit._states[hwnd].pos
    }

    ; Pure helper: DIP +MinSize floor from design DIP size, work area px, and DPI scale.
    static ComputeMinDipSize(designW, designH, workW_px, dpiScale, fraction := 0.90) {
        scale := Max(0.5, Float(dpiScale))
        maxAllowedDipW := Max(320, Floor((workW_px * fraction) / scale))
        minDipW := Min(Max(160, Round(designW)), maxAllowedDipW)
        minDipH := Min(Max(120, Round(designH)), 260)
        return {w: minDipW, h: minDipH}
    }

    static GetActiveWorkArea(hwnd := 0, preferWindow := false) {
        if (preferWindow && hwnd) {
            try {
                hMon := DllCall("user32\MonitorFromWindow", "ptr", hwnd, "uint", 2, "ptr")
                wa := WindowFit._GetWorkAreaForMonitorHandle(hMon)
                if IsObject(wa)
                    return wa
            }
        }
        try {
            CoordMode("Mouse", "Screen")
            MouseGetPos(&mx, &my)
            count := MonitorGetCount()
            Loop count {
                MonitorGet(A_Index, &l, &t, &r, &b)
                if (mx >= l && mx < r && my >= t && my < b) {
                    MonitorGetWorkArea(A_Index, &wl, &wt, &wr, &wb)
                    return {l: wl, t: wt, r: wr, b: wb}
                }
            }
        }
        if (hwnd) {
            try {
                hMon := DllCall("user32\MonitorFromWindow", "ptr", hwnd, "uint", 2, "ptr")
                wa := WindowFit._GetWorkAreaForMonitorHandle(hMon)
                if IsObject(wa)
                    return wa
            }
        }
        try {
            MonitorGetWorkArea(MonitorGetPrimary(), &wl, &wt, &wr, &wb)
            return {l: wl, t: wt, r: wr, b: wb}
        }
        return {l: 0, t: 0, r: A_ScreenWidth, b: A_ScreenHeight - 40}
    }

    static _StripCustomShowOpts(opts) {
        clean := RegExReplace(opts, "i)\b(?:NoResponsive|CaptureSafe)\b", "")
        return Trim(RegExReplace(clean, "\s{2,}", " "))
    }

    static Show(g, opts := "") {
        if (!IsObject(g))
            return
        WindowFit._PruneClosedStates()
        wantCenter := InStr(opts, "Center") != 0
        wantResp := !InStr(opts, "NoResponsive")
        wantCaptureSafe := InStr(opts, "CaptureSafe") != 0
        cleanOpts := WindowFit._StripCustomShowOpts(opts)
        hasExplicitXY := RegExMatch(cleanOpts, "i)(?:^|\s)[xy]-?\d+") != 0
        preferWinMon := hasExplicitXY && !wantCenter

        hwnd := g.Hwnd
        firstTime := !WindowFit._states.Has(hwnd)
        stPrev := !firstTime ? WindowFit._states[hwnd] : ""

        if (wantResp && !WindowFit._autoEnabled.Has(hwnd))
            WindowFit._autoEnabled[hwnd] := opts
        try g.Opt("+Resize +0x02000000") ; +Resize + WS_CLIPCHILDREN (avoid WS_EX_COMPOSITED DWM/DarkMode NCPAINT flash)
        ; Ensure container controls sit strictly behind leaf siblings BEFORE first Show:
        ; Top -> Leaf controls -> GroupBox -> Tab/Tab2/Tab3 (Bottom).
        try {
            tabHwnds := []
            for ctrl in g {
                if (!ctrl.Hwnd)
                    continue
                if (ctrl.Type = "GroupBox")
                    DllCall("user32\SetWindowPos", "Ptr", ctrl.Hwnd, "Ptr", 1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x001B)
                else if (ctrl.Type = "Tab" || ctrl.Type = "Tab2" || ctrl.Type = "Tab3")
                    tabHwnds.Push(ctrl.Hwnd)
            }
            for _, tHwnd in tabHwnds
                DllCall("user32\SetWindowPos", "Ptr", tHwnd, "Ptr", 1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x001B)
        }
        if (wantCaptureSafe) {
            if (IsSet(ProtectWindowFromCapture)) {
                try ProtectWindowFromCapture(hwnd)
            } else {
                try DllCall("user32\SetWindowDisplayAffinity", "ptr", hwnd, "uint", 0x11)
            }
        }

        showCmd := (!firstTime)
            ? Trim(RegExReplace(cleanOpts, "i)\bAutoSize\b", ""))
            : cleanOpts
        try g.Show((showCmd != "" ? showCmd " " : "") "Hide")
        catch {
            try g.Show(cleanOpts)
            return
        }

        wr := WindowFit._GetWindowRectPx(hwnd)
        cr := WindowFit._GetClientSizePx(hwnd)
        if (wr.w <= 0 || wr.h <= 0 || cr.w <= 0 || cr.h <= 0) {
            try g.Show()
            return
        }

        dpiScale := WindowFit._GetDpiScale(hwnd)
        if (IsObject(stPrev)) {
            designW := stPrev.designW
            designH := stPrev.designH
        } else {
            rawRectsDip := []
            try {
                for ctrl in g {
                    if (!ctrl.Hwnd)
                        continue
                    parentHwnd := 0
                    try parentHwnd := DllCall("GetParent", "ptr", ctrl.Hwnd, "ptr")
                    if (parentHwnd && parentHwnd != hwnd)
                        continue
                    cRcPx := WindowFit._GetChildClientRectPx(hwnd, ctrl.Hwnd)
                    if (cRcPx.w <= 0 || cRcPx.h <= 0)
                        continue
                    rawRectsDip.Push({x: cRcPx.x / dpiScale, y: cRcPx.y / dpiScale, w: cRcPx.w / dpiScale, h: cRcPx.h / dpiScale})
                }
            }
            marginX := (IsObject(g) && g.MarginX > 0) ? g.MarginX : 8
            marginY := (IsObject(g) && g.MarginY > 0) ? g.MarginY : 8
            unclamped := WindowFit.ComputeUnclampedDesignDip(cr.w / dpiScale, cr.h / dpiScale, rawRectsDip, marginX, marginY)
            designW := unclamped.w
            designH := unclamped.h
        }

        wa := WindowFit.GetActiveWorkArea(hwnd, preferWinMon)
        workW := wa.r - wa.l
        workH := wa.b - wa.t
        chromeH := wr.h - cr.h

        if (IsObject(stPrev) && stPrev.items.Length > 0) {
            respItems := stPrev.items
            if (WindowFit._pendingAnchors.Has(hwnd)) {
                explicitNow := WindowFit._pendingAnchors[hwnd]
                for item in respItems {
                    if (explicitNow.Has(item.hwnd))
                        item.spec := WindowFit._CloneSpec(explicitNow[item.hwnd])
                }
            }
        } else {
            respItems := WindowFit._BuildResponsiveItems(g, designW, designH, dpiScale)
        }

        contentH := WindowFit._ComputeContentHeightPx(g, respItems, designH, dpiScale)
        fit := WindowFit.ClampOuterSize(wr.w, wr.h, workW, workH, WindowFit.MaxFraction)
        nw := fit.w
        nh := fit.h
        needInitScroll := (contentH > (nh - chromeH) + 1)
        sbW := needInitScroll ? DllCall("user32\GetSystemMetrics", "int", 2, "int") : 0
        if (sbW > 0) {
            maxAllowW := Max(320, Floor(workW * WindowFit.MaxFraction))
            nw := Min(maxAllowW, nw + sbW)
        }
        minDip := WindowFit.ComputeMinDipSize(designW, designH, workW, dpiScale, WindowFit.MaxFraction)
        try g.Opt("+MinSize" minDip.w "x" minDip.h)

        needMove := fit.clamped || (sbW > 0) || wantCenter || wr.l < wa.l || wr.t < wa.t || wr.l + nw > wa.r || wr.t + nh > wa.b
        if (needMove) {
            if (wantCenter || fit.clamped) {
                nx := wa.l + (workW - nw) // 2
                ny := wa.t + (workH - nh) // 2
            } else {
                nx := wr.l
                ny := wr.t
            }
            pos := WindowFit.ClampPosition(nx, ny, nw, nh, wa.l, wa.t, wa.r, wa.b)
            DllCall("user32\SetWindowPos", "ptr", hwnd, "ptr", 0, "int", pos.x, "int", pos.y, "int", nw, "int", nh, "uint", 0x0014)
        }

        ; Mixed-DPI monitor move guard: if moving into target work area changed monitor DPI, refresh contentH & items
        postDpi := WindowFit._GetDpiScale(hwnd)
        if (Abs(postDpi - dpiScale) > 0.01) {
            dpiScale := postDpi
            if (!IsObject(stPrev))
                respItems := WindowFit._BuildResponsiveItems(g, designW, designH, dpiScale)
            contentH := WindowFit._ComputeContentHeightPx(g, respItems, designH, dpiScale)
        }

        WindowFit._states[hwnd] := {
            contentH: contentH,
            pos: 0,
            chromeH: chromeH,
            g: g,
            designW: designW,
            designH: designH,
            responsive: wantResp,
            items: respItems,
            _showing: true
        }
        WindowFit._EnsureHooks()
        if (firstTime) {
            try g.OnEvent("Size", WindowFit._OnSize.Bind(WindowFit))
            try g.OnEvent("Close", WindowFit._OnCloseCleanup.Bind(WindowFit))
            WindowFit._WireFocusScroll(g)
        }
        preShowCr := WindowFit._GetClientSizePx(hwnd)
        if (wantResp && respItems.Length > 0)
            WindowFit.ApplyResponsiveLayout(hwnd)
        WindowFit._Refresh(hwnd)
        try g.Show()
        ; Post-Show verification: re-layout only if client dimensions changed (scrollbar/DPI/clamp).
        if (WindowFit._states.Has(hwnd)) {
            postShowCr := WindowFit._GetClientSizePx(hwnd)
            if (wantResp && respItems.Length > 0 && (postShowCr.w != preShowCr.w || postShowCr.h != preShowCr.h))
                WindowFit.ApplyResponsiveLayout(hwnd)
            WindowFit._Refresh(hwnd)
            WindowFit._states[hwnd]._showing := false
            ; Refinement #3: Synchronous RDW_UPDATENOW flush strictly on initial WindowFit.Show (never on tab switches).
            if (firstTime)
                DllCall("user32\RedrawWindow", "ptr", hwnd, "ptr", 0, "ptr", 0, "uint", 0x0185)
        }
    }

    static _OnCloseCleanup(g, *) {
        try hwnd := g.Hwnd
        catch
            return 0
        try WindowFit._states.Delete(hwnd)
        try WindowFit._pendingAnchors.Delete(hwnd)
        try WindowFit._autoEnabled.Delete(hwnd)
        return 0
    }

    static _ComputeContentHeightPx(g, items, designH, dpiScale) {
        maxDip := 0.0
        if (IsObject(items) && items.Length > 0) {
            for item in items {
                bot := item.base.y + item.base.h
                if (bot > maxDip)
                    maxDip := bot
            }
        } else {
            try {
                for ctrl in g {
                    try {
                        rcPx := WindowFit._GetChildClientRectPx(g.Hwnd, ctrl.Hwnd)
                        bot := (rcPx.y + rcPx.h) / dpiScale
                        if (bot > maxDip)
                            maxDip := bot
                    }
                }
            }
        }
        margin := (IsObject(g) && g.MarginY > 0) ? g.MarginY : 8
        return WindowFit.ComputeBottomReachableContentHeightPx(maxDip * dpiScale, designH, margin, dpiScale)
    }

    static _BuildResponsiveItems(g, designW, designH, dpiScale := 1.0) {
        hwnd := g.Hwnd
        explicit := WindowFit._pendingAnchors.Has(hwnd) ? WindowFit._pendingAnchors[hwnd] : Map()
        rawList := []
        try {
            for ctrl in g {
                if (!ctrl.Hwnd)
                    continue
                parentHwnd := 0
                try parentHwnd := DllCall("GetParent", "ptr", ctrl.Hwnd, "ptr")
                if (parentHwnd && parentHwnd != hwnd)
                    continue
                rcPx := WindowFit._GetChildClientRectPx(hwnd, ctrl.Hwnd)
                if (rcPx.w <= 0 || rcPx.h <= 0)
                    continue
                cx := rcPx.x / dpiScale
                cy := rcPx.y / dpiScale
                cw := rcPx.w / dpiScale
                ch := rcPx.h / dpiScale
                style := 0
                try style := DllCall("GetWindowLongPtr", "ptr", ctrl.Hwnd, "int", -16, "ptr")
                rawList.Push({
                    ctrl: ctrl,
                    hwnd: ctrl.Hwnd,
                    type: ctrl.Type,
                    style: style,
                    visibleInit: (style & 0x10000000) != 0,
                    isContainer: (ctrl.Type = "Tab" || ctrl.Type = "Tab2" || ctrl.Type = "Tab3" || ctrl.Type = "GroupBox"),
                    base: {x: cx, y: cy, w: cw, h: ch}
                })
            }
        }

        ; Map each control to enclosing containers (Tab/Tab2/Tab3/GroupBox)
        enclosingMap := Map()
        for item in rawList {
            enc := []
            midX := item.base.x + item.base.w * 0.5
            midY := item.base.y + item.base.h * 0.5
            for cand in rawList {
                if (!cand.isContainer || cand.hwnd == item.hwnd)
                    continue
                if (midX >= cand.base.x && midX <= cand.base.x + cand.base.w && midY >= cand.base.y && midY <= cand.base.y + cand.base.h)
                    enc.Push(cand)
            }
            enclosingMap[item.hwnd] := enc
        }

        ; Pass 1: assign explicit anchors or deterministic safe inferred anchors
        items := []
        byHwnd := Map()
        for item in rawList {
            isExplicit := explicit.Has(item.hwnd)
            inContainer := enclosingMap[item.hwnd].Length > 0
            spec := isExplicit
                ? WindowFit._CloneSpec(explicit[item.hwnd])
                : WindowFit._CloneSpec(WindowFit._InferAnchor(item, rawList, designW, designH, inContainer, enclosingMap))
            entry := {
                ctrl: item.ctrl,
                hwnd: item.hwnd,
                type: item.type,
                isContainer: item.isContainer,
                visibleInit: item.visibleInit,
                isExplicit: isExplicit,
                enclosing: enclosingMap[item.hwnd],
                base: item.base,
                spec: spec,
                lastW: -1
            }
            items.Push(entry)
            byHwnd[item.hwnd] := entry
        }

        ; Pass 2: Container-child guard & Same-Row / Same-Column Collision Guards for inferred items
        _AreRelatedContainer(a, b) {
            for c in a.enclosing {
                if (c.hwnd == b.hwnd)
                    return true
            }
            for c in b.enclosing {
                if (c.hwnd == a.hwnd)
                    return true
            }
            return false
        }

        maxIter := Max(4, items.Length)
        Loop maxIter {
            changed := false
            for entry in items {
                if (entry.isExplicit)
                    continue
                ; Container-child guard: never stretch wider/taller than a non-stretching enclosing container
                for cRaw in entry.enclosing {
                    if (byHwnd.Has(cRaw.hwnd)) {
                        cEntry := byHwnd[cRaw.hwnd]
                        if (cEntry.spec.W <= 0.0 && !cEntry.spec.hasFW && entry.spec.W != 0.0) {
                            entry.spec.W := 0.0
                            changed := true
                        }
                        if (cEntry.spec.H <= 0.0 && entry.spec.H != 0.0) {
                            entry.spec.H := 0.0
                            changed := true
                        }
                    }
                }
                ; Same-row collision guard: if inferred W > 0, require ALL right siblings to have R >= 1 and gap >= 8 DIP
                if (entry.spec.W > 0.0) {
                    axRight := entry.base.x + entry.base.w
                    ay1 := entry.base.y
                    ay2 := entry.base.y + entry.base.h
                    for sib in items {
                        if (sib.hwnd == entry.hwnd || _AreRelatedContainer(entry, sib))
                            continue
                        ; On inactive vs active tabs inside a Tab control, skip siblings on strictly disjoint visibility ONLY if both belong to a Tab;
                        ; note that same-tab controls both share visibility, while non-explicit hidden controls conservatively keep W=0 on ambiguity.
                        if (sib.base.y < ay2 - 2.0 && (sib.base.y + sib.base.h) > ay1 + 2.0) {
                            if (sib.base.x >= axRight - 4.0) {
                                gap := sib.base.x - axRight
                                if (sib.spec.R < 1.0 || gap < 8.0) {
                                    entry.spec.W := 0.0
                                    changed := true
                                    break
                                }
                            }
                        }
                    }
                }
                ; Same-column vertical collision guard: if inferred H > 0, require lower overlapping siblings to have B >= 1
                if (entry.spec.H > 0.0) {
                    ax1 := entry.base.x
                    ax2 := entry.base.x + entry.base.w
                    ayBot := entry.base.y + entry.base.h
                    for sib in items {
                        if (sib.hwnd == entry.hwnd || _AreRelatedContainer(entry, sib))
                            continue
                        if (sib.base.x < ax2 - 2.0 && (sib.base.x + sib.base.w) > ax1 + 2.0) {
                            if (sib.base.y >= ayBot - 4.0 && sib.spec.B < 1.0) {
                                entry.spec.H := 0.0
                                changed := true
                                break
                            }
                        }
                    }
                }
                ; Same-column bottom-anchor guard: if inferred B > 0, never let it slide onto a lower sibling with smaller B
                if (entry.spec.B > 0.0) {
                    ax1 := entry.base.x
                    ax2 := entry.base.x + entry.base.w
                    ayBot := entry.base.y + entry.base.h
                    for sib in items {
                        if (sib.hwnd == entry.hwnd || _AreRelatedContainer(entry, sib))
                            continue
                        if (sib.base.x < ax2 - 2.0 && (sib.base.x + sib.base.w) > ax1 + 2.0) {
                            if (sib.base.y >= ayBot - 4.0 && sib.spec.B < entry.spec.B) {
                                entry.spec.B := 0.0
                                changed := true
                                break
                            }
                        }
                    }
                }
            }
            if (!changed)
                break
        }
        return items
    }

    static _InferAnchor(item, allItems, designW, designH, inContainer := false, enclosingMap := "") {
        bx := item.base.x, by := item.base.y, bw := item.base.w, bh := item.base.h
        t := item.type
        isFoot := (!inContainer && designH >= 96 && by >= designH * 0.55 && by >= designH - 58)

        if (t = "Tab" || t = "Tab2" || t = "Tab3")
            return {W: 1, H: 1}
        if (t = "ListView" || t = "TreeView" || t = "ListBox") {
            if (bw >= designW * 0.45 && bh >= 90)
                return {W: 1, H: 1}
            if (bw >= designW * 0.45)
                return {W: 1}
            if (bh >= 90)
                return {H: 1}
            return {}
        }
        if (t = "Edit") {
            isMulti := (item.style & 0x4) != 0
            if (isMulti && bw >= designW * 0.50 && bh >= 90)
                return {W: 1, H: 1}
            if (bw >= designW * 0.42)
                return {W: 1, B: isFoot ? 1 : 0}
            return isFoot ? {B: 1} : {}
        }
        if (t = "DDL" || t = "DropDownList" || t = "ComboBox" || t = "Slider" || t = "Progress" || t = "Hotkey") {
            if (bw >= designW * 0.45)
                return {W: 1, B: isFoot ? 1 : 0}
            return isFoot ? {B: 1} : {}
        }
        if (t = "GroupBox") {
            if (bw >= designW * 0.55)
                return {W: 1}
            return {}
        }
        if (t = "Pic" || t = "Picture") {
            if (bw >= designW * 0.65)
                return {CX: 1}
            return {}
        }
        if (t = "Text" || t = "CheckBox") {
            if (bw >= designW * 0.55)
                return {W: 1, B: isFoot ? 1 : 0}
            if (bx >= designW * 0.65 && bx + bw >= designW - 36)
                return {R: 1, B: isFoot ? 1 : 0}
            return isFoot ? {B: 1} : {}
        }
        if (t = "Button") {
            if (bw >= designW * 0.60)
                return {W: 1, B: isFoot ? 1 : 0}
            if (isFoot) {
                if (bx + bw >= designW - 44 && bx >= designW * 0.40)
                    return {R: 1, B: 1}
                return {B: 1}
            }
            if (bx >= designW * 0.55 && bx + bw >= designW - 48) {
                for sib in allItems {
                    if (sib.hwnd != item.hwnd && Abs(sib.base.y - by) <= 10 && sib.base.x + sib.base.w <= bx + 4 && sib.base.w >= designW * 0.28)
                        return {R: 1}
                }
            }
        }
        return {}
    }

    static ApplyResponsiveLayout(hwnd) {
        if (!WindowFit._states.Has(hwnd))
            return false
        st := WindowFit._states[hwnd]
        if (!st.responsive || !IsObject(st.items) || st.items.Length == 0)
            return false
        cr := WindowFit._GetClientSizePx(hwnd)
        curW_px := cr.w
        curH_px := cr.h
        if (curW_px <= 0 || curH_px <= 0)
            return false
        dpiScale := WindowFit._GetDpiScale(hwnd)
        effW := Max(curW_px / dpiScale, Float(st.designW))
        effH := Max(curH_px / dpiScale, Float(st.designH))

        rects := []
        maxBottomDip := 0.0
        for item in st.items {
            r := WindowFit.ComputeAnchoredRect(item.base, st.designW, st.designH, effW, effH, item.spec)
            rects.Push(r)
            if (r.y + r.h > maxBottomDip)
                maxBottomDip := r.y + r.h
        }

        margin := (IsObject(st.g) && st.g.MarginY > 0) ? st.g.MarginY : 8
        newContentH := WindowFit.ComputeBottomReachableContentHeightPx(maxBottomDip * dpiScale, st.designH, margin, dpiScale)
        newPos := (newContentH > curH_px + 1) ? WindowFit.ClampScrollPos(st.pos, newContentH, curH_px) : 0
        st.pos := newPos
        st.contentH := newContentH

        hdwp := DllCall("user32\BeginDeferWindowPos", "int", st.items.Length, "ptr")
        tabsToResize := []
        for idx, item in st.items {
            r := rects[idx]
            px := Round(r.x * dpiScale)
            py := Round(r.y * dpiScale) - newPos
            pw := Max(8, Round(r.w * dpiScale))
            ph := Max(8, Round(r.h * dpiScale))
            if (hdwp) {
                nextDwp := DllCall("user32\DeferWindowPos", "ptr", hdwp, "ptr", item.ctrl.Hwnd, "ptr", 0, "int", px, "int", py, "int", pw, "int", ph, "uint", 0x0014, "ptr")
                hdwp := nextDwp
                if (!hdwp)
                    DllCall("user32\SetWindowPos", "ptr", item.ctrl.Hwnd, "ptr", 0, "int", px, "int", py, "int", pw, "int", ph, "uint", 0x0014)
            } else {
                DllCall("user32\SetWindowPos", "ptr", item.ctrl.Hwnd, "ptr", 0, "int", px, "int", py, "int", pw, "int", ph, "uint", 0x0014)
            }
            if ((item.type = "Tab" || item.type = "Tab2" || item.type = "Tab3") && pw != item.lastW)
                tabsToResize.Push(item.ctrl)
            item.lastW := pw
        }
        if (hdwp)
            DllCall("user32\EndDeferWindowPos", "ptr", hdwp)

        ; Re-verify actual post-layout child bottom extents (accounts for OS min ComboBox/Button heights & text wrap at 125%-150% DPI)
        realMaxBotPx := maxBottomDip * dpiScale
        for item in st.items {
            try {
                rcActual := WindowFit._GetChildClientRectPx(hwnd, item.ctrl.Hwnd)
                if (rcActual.w > 0 && rcActual.h > 0) {
                    virtBot := rcActual.y + newPos + rcActual.h
                    if (virtBot > realMaxBotPx)
                        realMaxBotPx := virtBot
                }
            }
        }
        verifiedContentH := WindowFit.ComputeBottomReachableContentHeightPx(realMaxBotPx, st.designH, margin, dpiScale)
        if (verifiedContentH > st.contentH)
            st.contentH := verifiedContentH

        for tc in tabsToResize {
            if (IsSet(Theme) && Theme.HasMethod("RecalcTabHeaderSizes"))
                try Theme.RecalcTabHeaderSizes(tc)
        }
        DllCall("user32\RedrawWindow", "ptr", hwnd, "ptr", 0, "ptr", 0, "uint", 0x0085)
        return true
    }

    static _EnsureHooks() {
        if (WindowFit._hooked)
            return
        WindowFit._hooked := true
        OnMessage(0x0115, WindowFit._OnVScroll.Bind(WindowFit))   ; WM_VSCROLL
        OnMessage(0x020A, WindowFit._OnMouseWheel.Bind(WindowFit)) ; WM_MOUSEWHEEL
        OnMessage(0x02E0, WindowFit._OnDpiChanged.Bind(WindowFit)) ; WM_DPICHANGED
    }

    static _OnDpiChanged(wParam, lParam, msg, hwnd) {
        if (!WindowFit._states.Has(hwnd))
            return
        SetTimer((*) => (
            WindowFit._states.Has(hwnd) && WinExist("ahk_id " hwnd)
                ? (WindowFit.ApplyResponsiveLayout(hwnd), WindowFit._Refresh(hwnd))
                : 0
        ), -15)
    }

    static _OnSize(g, minMax, w, h) {
        if (minMax = -1)
            return
        try hwnd := g.Hwnd
        catch
            return
        if (WindowFit._states.Has(hwnd)) {
            if (WindowFit._states[hwnd].HasOwnProp("_showing") && WindowFit._states[hwnd]._showing)
                return
            if (WindowFit._states[hwnd].responsive)
                WindowFit.ApplyResponsiveLayout(hwnd)
        }
        WindowFit._Refresh(hwnd)
    }

    static _ViewH(hwnd) {
        return WindowFit._GetClientSizePx(hwnd).h
    }

    static _Refresh(hwnd) {
        if (!WindowFit._states.Has(hwnd))
            return
        st := WindowFit._states[hwnd]
        viewH := WindowFit._ViewH(hwnd)
        needScroll := (viewH > 0 && st.contentH > viewH + 1)
        if (!needScroll) {
            if (st.pos != 0)
                WindowFit._ScrollTo(hwnd, 0)
            WindowFit._SetInfo(hwnd, 0, 0, 0, 0, false)
            return
        }
        newPos := WindowFit.ClampScrollPos(st.pos, st.contentH, viewH)
        if (newPos != st.pos)
            WindowFit._ScrollTo(hwnd, newPos)
        WindowFit._SetInfo(hwnd, 0, st.contentH - 1, viewH, st.pos, true)
    }

    static _SetInfo(hwnd, nMin, nMax, nPage, nPos, enable) {
        si := Buffer(28, 0)
        NumPut("uint", 28, si, 0)
        NumPut("uint", 0x07, si, 4)  ; SIF_RANGE | SIF_PAGE | SIF_POS
        NumPut("int", nMin, si, 8)
        NumPut("int", enable ? nMax : 0, si, 12)
        NumPut("uint", enable ? nPage : 0, si, 16)
        NumPut("int", nPos, si, 20)
        DllCall("SetScrollInfo", "ptr", hwnd, "int", 1, "ptr", si, "int", true)
        if (!enable)
            DllCall("ShowScrollBar", "ptr", hwnd, "int", 1, "int", false)
    }

    static _ScrollTo(hwnd, newPos) {
        if (!WindowFit._states.Has(hwnd))
            return
        st := WindowFit._states[hwnd]
        viewH := WindowFit._ViewH(hwnd)
        newPos := WindowFit.ClampScrollPos(newPos, st.contentH, viewH)
        dy := st.pos - newPos
        if (dy = 0)
            return
        ; SW_SCROLLCHILDREN(1) | SW_INVALIDATE(2) | SW_ERASE(4)
        DllCall("ScrollWindowEx", "ptr", hwnd, "int", 0, "int", dy, "ptr", 0, "ptr", 0, "ptr", 0, "ptr", 0, "uint", 0x7)
        st.pos := newPos
        si := Buffer(28, 0)
        NumPut("uint", 28, si, 0)
        NumPut("uint", 0x04, si, 4)
        NumPut("int", newPos, si, 20)
        DllCall("SetScrollInfo", "ptr", hwnd, "int", 1, "ptr", si, "int", true)
    }

    static _OnVScroll(wParam, lParam, msg, hwnd) {
        if (!WindowFit._states.Has(hwnd) || lParam != 0)
            return
        st := WindowFit._states[hwnd]
        viewH := WindowFit._ViewH(hwnd)
        code := wParam & 0xFFFF
        dpiScale := WindowFit._GetDpiScale(hwnd)
        line := Round(20 * dpiScale)
        newPos := st.pos
        switch code {
            case 0: newPos := st.pos - line
            case 1: newPos := st.pos + line
            case 2: newPos := st.pos - viewH
            case 3: newPos := st.pos + viewH
            case 4, 5: newPos := (wParam >> 16) & 0xFFFF
            case 6: newPos := 0
            case 7: newPos := st.contentH
            default: return 0
        }
        if (code = 4 || code = 5) {
            si := Buffer(28, 0)
            NumPut("uint", 28, si, 0)
            NumPut("uint", 0x10, si, 4)
            if (DllCall("GetScrollInfo", "ptr", hwnd, "int", 1, "ptr", si))
                newPos := NumGet(si, 24, "int")
        }
        WindowFit._ScrollTo(hwnd, newPos)
        return 0
    }

    static _OnMouseWheel(wParam, lParam, msg, hwnd) {
        try {
            MouseGetPos(, , &winId, &ctrlHwnd, 2)
        } catch {
            return
        }
        if (!WindowFit._states.Has(winId))
            return
        cls := ""
        try cls := WinGetClass("ahk_id " ctrlHwnd)
        if (RegExMatch(cls, "i)^(SysListView32|SysTreeView32|ListBox|ComboLBox)$"))
            return
        if (cls = "Edit" && (DllCall("GetWindowLongPtr", "ptr", ctrlHwnd, "int", -16, "ptr") & 0x4))  ; ES_MULTILINE
            return
        st := WindowFit._states[winId]
        viewH := WindowFit._ViewH(winId)
        if (st.contentH <= viewH + 1)
            return
        delta := (wParam >> 16) & 0xFFFF
        if (delta > 0x7FFF)
            delta -= 0x10000
        dpiScale := WindowFit._GetDpiScale(winId)
        step := Round(60 * dpiScale)
        WindowFit._ScrollTo(winId, st.pos - (delta > 0 ? step : -step) * Max(1, Abs(delta) // 120))
        return 0
    }

    static _WireFocusScroll(g) {
        try {
            for ctrl in g {
                try ctrl.OnEvent("Focus", WindowFit._OnCtrlFocus.Bind(WindowFit, g))
            }
        }
    }

    static ScrollControlIntoView(g, ctrl) {
        if (!IsObject(g) || !IsObject(ctrl))
            return false
        WindowFit._OnCtrlFocus(g, ctrl)
        return true
    }

    static _OnCtrlFocus(g, ctrl, *) {
        try {
            hwnd := g.Hwnd
            if (!WindowFit._states.Has(hwnd))
                return
            st := WindowFit._states[hwnd]
            viewH := WindowFit._ViewH(hwnd)
            if (st.contentH <= viewH + 1)
                return
            rcPx := WindowFit._GetChildClientRectPx(hwnd, ctrl.Hwnd)
            cy := rcPx.y
            chh := rcPx.h
            pad := Round(8 * WindowFit._GetDpiScale(hwnd))
            if (cy < 0)
                WindowFit._ScrollTo(hwnd, st.pos + cy - pad)
            else if (cy + chh > viewH)
                WindowFit._ScrollTo(hwnd, st.pos + (cy + chh - viewH) + pad)
        }
    }
}
