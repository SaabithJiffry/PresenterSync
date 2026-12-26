; ==============================================================================
; Module: CaptureSafety.ahk
; Description: Centralized OS-build-aware screen-capture exclusion helper with
;              WDA_MONITOR fallback for legacy Windows 10 builds and diagnostic
;              error logging.
; ==============================================================================

class CaptureSafety {
    static WDA_NONE := 0x00000000
    static WDA_MONITOR := 0x00000001
    static WDA_EXCLUDEFROMCAPTURE := 0x00000011
    static MIN_EXCLUSION_BUILD := 19041

    static LastFailureCount := 0
    static LastErrorCode := 0
    static LastMode := ""
    static GlobalExcludeEnabled := true
    static ForcePrimaryMonitorPopups := true ; Pin ALL alert banners & micro-toasts strictly to OS Main / Primary Display (floating HUD pills remain free on extended displays)
    static AlertsEnabled := true ; Master pop-up alert & micro-toast gate (keeps core HUD pills active when OFF)
    static ProtectedWindows := Map()
    static TrackedWindows := Map()
    static _MicroToastGui := ""
    static _MicroToastTimerFn := ""
    static _AlertStack := []
    static ALERT_STACK_TOP_MARGIN_PX := 16
    static ALERT_STACK_GAP_PX := 10
    static ALERT_BANNER_STD_WIDTH := 480
    static ALERT_BANNER_ACCENT_W := 4

    static GetOsBuildNumber(osVerOverride := "") {
        verStr := (osVerOverride != "") ? String(osVerOverride) : String(A_OSVersion)
        parts := StrSplit(verStr, ".")
        if (parts.Length >= 3) {
            try return Integer(parts[3])
        }
        return 0
    }

    static ResolveDesiredAffinity(exclude := true, osBuildOverride := "") {
        if (!exclude)
            return this.WDA_NONE
        build := (osBuildOverride != "" && IsInteger(osBuildOverride)) ? Integer(osBuildOverride) : this.GetOsBuildNumber()
        return (build >= this.MIN_EXCLUSION_BUILD) ? this.WDA_EXCLUDEFROMCAPTURE : this.WDA_MONITOR
    }

    static _PruneDeadTrackedWindows() {
        if (this.TrackedWindows.Count <= 48)
            return
        dead := []
        for h, _ in this.TrackedWindows {
            if (!DllCall("user32\IsWindow", "Ptr", h, "Int"))
                dead.Push(h)
        }
        for h in dead
            try this.TrackedWindows.Delete(h)
    }

    static IsGlobalExcludeEnabled() {
        return !!this.GlobalExcludeEnabled
    }

    static SetGlobalExclude(exclude) {
        this.GlobalExcludeEnabled := !!exclude
        return this.GlobalExcludeEnabled
    }

    static SetAlertsEnabled(enabled) {
        this.AlertsEnabled := !!enabled
        if (!this.AlertsEnabled)
            this.HideMicroToast()
        return this.AlertsEnabled
    }

    static AreAlertsEnabled(cfg := "") {
        if (IsObject(cfg) && cfg.HasOwnProp("EnableAlertNotifications"))
            return !!cfg.EnableAlertNotifications
        return !!this.AlertsEnabled
    }

    static ProtectWindow(hwnd, exclude := "", osBuildOverride := "") {
        if (!hwnd)
            return false
        useExclude := (exclude = "") ? !!this.GlobalExcludeEnabled : !!exclude
        desired := this.ResolveDesiredAffinity(useExclude, osBuildOverride)
        applied := desired
        ok := false
        try ok := !!DllCall("user32\SetWindowDisplayAffinity", "Ptr", hwnd, "UInt", desired, "Int")
        catch
            ok := false

        if (!ok && useExclude && desired == this.WDA_EXCLUDEFROMCAPTURE) {
            try ok := !!DllCall("user32\SetWindowDisplayAffinity", "Ptr", hwnd, "UInt", this.WDA_MONITOR, "Int")
            catch
                ok := false
            if (ok)
                applied := this.WDA_MONITOR
        }

        this.TrackedWindows[hwnd] := { exclude: useExclude, applied: applied, tick: A_TickCount }
        this._PruneDeadTrackedWindows()

        if (!ok) {
            this.LastFailureCount += 1
            this.LastErrorCode := A_LastError
            this.LastMode := "failed"
            if (IsSet(DiagnosticLogger)) {
                try DiagnosticLogger.RecordBreadcrumb("CaptureSafety", "AffinityFailed", Format("hwnd={} desired=0x{:X} err={}", hwnd, desired, this.LastErrorCode))
            }
            return false
        }

        this.LastMode := (!useExclude ? "none" : (applied == this.WDA_EXCLUDEFROMCAPTURE ? "exclude" : "monitor_fallback"))
        if (useExclude)
            this.ProtectedWindows[hwnd] := { exclude: true, applied: applied, tick: A_TickCount }
        else if (this.ProtectedWindows.Has(hwnd))
            this.ProtectedWindows.Delete(hwnd)
        return true
    }

    ; Live universal sync: updates GlobalExcludeEnabled and immediately applies WDA_EXCLUDEFROMCAPTURE / WDA_NONE
    ; across ALL tracked windows, open Theme dialogs, micro-toasts, alert banners, popovers, and HUD pills.
    static SyncGlobalCaptureExclusion(exclude, state := "", cfg := "") {
        en := !!exclude
        this.GlobalExcludeEnabled := en
        targets := Map()
        dead := []
        for h, _ in this.TrackedWindows {
            if (DllCall("user32\IsWindow", "Ptr", h, "Int"))
                targets[h] := true
            else
                dead.Push(h)
        }
        for h in dead
            try this.TrackedWindows.Delete(h)

        if (IsSet(Theme) && IsObject(Theme.OpenWindows)) {
            for h, gObj in Theme.OpenWindows {
                if (h && DllCall("user32\IsWindow", "Ptr", h, "Int"))
                    targets[h] := true
            }
        }
        if (IsObject(this._MicroToastGui)) {
            try if (this._MicroToastGui.Hwnd && DllCall("user32\IsWindow", "Ptr", this._MicroToastGui.Hwnd, "Int"))
                targets[this._MicroToastGui.Hwnd] := true
        }
        global g_StageNudgeGui
        if (IsSet(g_StageNudgeGui) && IsObject(g_StageNudgeGui)) {
            try if (g_StageNudgeGui.Hwnd && DllCall("user32\IsWindow", "Ptr", g_StageNudgeGui.Hwnd, "Int"))
                targets[g_StageNudgeGui.Hwnd] := true
        }

        secHwnd := 0
        if (IsObject(state)) {
            if (IsSet(GetHudGuiList)) {
                try {
                    for _, g in GetHudGuiList(state, false) {
                        if (IsObject(g) && g.Hwnd && DllCall("user32\IsWindow", "Ptr", g.Hwnd, "Int"))
                            targets[g.Hwnd] := true
                    }
                }
            } else {
                for _, prop in ["MicGui", "SceneGui"] {
                    if (state.HasOwnProp(prop) && IsObject(state.%prop%)) {
                        try if (state.%prop%.Hwnd && DllCall("user32\IsWindow", "Ptr", state.%prop%.Hwnd, "Int"))
                            targets[state.%prop%.Hwnd] := true
                    }
                }
            }
            for _, prop in ["quickDeckGui", "_deadMicBannerGui", "_activeVersionMismatchGui", "_streamPopoverGui"] {
                if (state.HasOwnProp(prop) && IsObject(state.%prop%)) {
                    try if (state.%prop%.Hwnd && DllCall("user32\IsWindow", "Ptr", state.%prop%.Hwnd, "Int"))
                        targets[state.%prop%.Hwnd] := true
                }
            }
            if (state.HasOwnProp("_freezeState") && IsObject(state._freezeState) && state._freezeState.HasOwnProp("activeGui") && IsObject(state._freezeState.activeGui)) {
                try if (state._freezeState.activeGui.Hwnd && DllCall("user32\IsWindow", "Ptr", state._freezeState.activeGui.Hwnd, "Int"))
                    targets[state._freezeState.activeGui.Hwnd] := true
            }
            if (state.HasOwnProp("SecondaryMicGui") && IsObject(state.SecondaryMicGui)) {
                try if (state.SecondaryMicGui.Hwnd && DllCall("user32\IsWindow", "Ptr", state.SecondaryMicGui.Hwnd, "Int"))
                    secHwnd := state.SecondaryMicGui.Hwnd
            }
        }

        updated := 0
        for h, _ in targets {
            if (secHwnd && h == secHwnd)
                continue
            if (this.ProtectWindow(h, en))
                updated += 1
        }
        if (secHwnd) {
            exclSec := (IsObject(cfg) && cfg.HasOwnProp("ExcludeSecondaryFromCapture")) ? !!cfg.ExcludeSecondaryFromCapture : en
            if (this.ProtectWindow(secHwnd, exclSec))
                updated += 1
        }
        return updated
    }

    static VerifyHudProtection(hwnds, expectedExclude := true, osBuildOverride := "") {
        expected := this.ResolveDesiredAffinity(expectedExclude, osBuildOverride)
        total := 0, okCount := 0, mismatchedCount := 0, failedCount := 0
        details := []
        for _, hwnd in hwnds {
            if (!hwnd)
                continue
            total += 1
            res := this.GetWindowAffinity(hwnd)
            if (!res.ok) {
                failedCount += 1
                details.Push({ hwnd: hwnd, ok: false, affinity: 0, expected: expected })
            } else if (expectedExclude && (res.affinity == this.WDA_EXCLUDEFROMCAPTURE || res.affinity == this.WDA_MONITOR)) {
                okCount += 1
                details.Push({ hwnd: hwnd, ok: true, affinity: res.affinity, expected: expected })
            } else if (!expectedExclude && res.affinity == this.WDA_NONE) {
                okCount += 1
                details.Push({ hwnd: hwnd, ok: true, affinity: res.affinity, expected: expected })
            } else {
                mismatchedCount += 1
                details.Push({ hwnd: hwnd, ok: false, affinity: res.affinity, expected: expected })
            }
        }
        return { total: total, okCount: okCount, mismatchedCount: mismatchedCount, failedCount: failedCount, details: details }
    }

    static GetMonitorWorkAreas() {
        mons := []
        cnt := 0
        try cnt := MonitorGetCount()
        if (cnt <= 0)
            return [{ left: 0, top: 0, right: A_ScreenWidth, bottom: A_ScreenHeight }]
        Loop cnt {
            mL := 0, mT := 0, mR := 0, mB := 0
            try {
                MonitorGetWorkArea(A_Index, &mL, &mT, &mR, &mB)
                if (mR > mL && mB > mT)
                    mons.Push({ left: mL, top: mT, right: mR, bottom: mB })
            }
        }
        if (mons.Length == 0)
            mons.Push({ left: 0, top: 0, right: A_ScreenWidth, bottom: A_ScreenHeight })
        return mons
    }

    static IsRectOnAnyMonitor(x, y, w, h, monitors := "", minOverlapPx := 16) {
        mons := IsObject(monitors) ? monitors : this.GetMonitorWorkAreas()
        for _, m in mons {
            ox := Min(x + w, m.right) - Max(x, m.left)
            oy := Min(y + h, m.bottom) - Max(y, m.top)
            if (ox >= minOverlapPx && oy >= minOverlapPx)
                return true
        }
        return false
    }

    ; Preserves any rect already visible on ANY connected monitor (including extended Monitor 2),
    ; clamping only when completely off-screen (e.g. L-shaped dead corner or unplugged display).
    static ClampRectToMonitors(x, y, w, h, monitors := "") {
        mons := IsObject(monitors) ? monitors : this.GetMonitorWorkAreas()
        if (this.IsRectOnAnyMonitor(x, y, w, h, mons))
            return { x: x, y: y, clamped: false }

        bestMon := mons[1]
        bestDist := 1e15
        cx := x + (w / 2.0)
        cy := y + (h / 2.0)
        for _, m in mons {
            mcx := (m.left + m.right) / 2.0
            mcy := (m.top + m.bottom) / 2.0
            d := ((cx - mcx) ** 2) + ((cy - mcy) ** 2)
            if (d < bestDist) {
                bestDist := d
                bestMon := m
            }
        }
        nx := Max(bestMon.left, Min(x, bestMon.right - w))
        ny := Max(bestMon.top, Min(y, bestMon.bottom - h))
        return { x: nx, y: ny, clamped: true }
    }

    static GetWindowAffinity(hwnd) {
        if (!hwnd)
            return { ok: false, affinity: 0 }
        aff := 0
        ok := false
        try ok := !!DllCall("user32\GetWindowDisplayAffinity", "Ptr", hwnd, "UInt*", &aff, "Int")
        catch
            ok := false
        return { ok: ok, affinity: aff }
    }

    static GetStatusSummary(osBuildOverride := "") {
        build := (osBuildOverride != "" && IsInteger(osBuildOverride)) ? Integer(osBuildOverride) : this.GetOsBuildNumber()
        return {
            supported: (build >= this.MIN_EXCLUSION_BUILD),
            osBuild: build,
            mode: this.LastMode,
            failureCount: this.LastFailureCount,
            lastError: this.LastErrorCode
        }
    }

    static GetCaptureSafetyBannerText(exclude := true, osBuildOverride := "") {
        build := (osBuildOverride != "" && IsInteger(osBuildOverride)) ? Integer(osBuildOverride) : this.GetOsBuildNumber()
        if (!exclude)
            return "Visible in Screen Share (ExcludeFromCapture OFF)"
        if (build >= this.MIN_EXCLUSION_BUILD)
            return "Capture-Safe (Win10 " build "+ WDA_EXCLUDEFROMCAPTURE) | Tip: NDI / Game Capture hooks may still capture layered windows"
        return "Legacy Monitor Blackout (WDA_MONITOR — Win10 build " build " < 19041)"
    }

    static GetWorkAreaForMonitorHandle(hMon) {
        if (!hMon)
            return ""
        mi := Buffer(40, 0)
        NumPut("UInt", 40, mi, 0)
        if (!DllCall("user32\GetMonitorInfoW", "Ptr", hMon, "Ptr", mi, "Int"))
            return ""
        return {
            left: NumGet(mi, 20, "Int"),
            top: NumGet(mi, 24, "Int"),
            right: NumGet(mi, 28, "Int"),
            bottom: NumGet(mi, 32, "Int")
        }
    }

    static GetWorkAreaForHwnd(hwnd) {
        if (!hwnd)
            return ""
        try {
            hMon := DllCall("user32\MonitorFromWindow", "Ptr", hwnd, "UInt", 2, "Ptr") ; MONITOR_DEFAULTTONEAREST
            return this.GetWorkAreaForMonitorHandle(hMon)
        }
        return ""
    }

    ; Strict OS Main / Primary Monitor work area (#3): NEVER returns cursor, foreground, or extended display!
    static GetPrimaryMonitorWorkArea() {
        try {
            hMon := DllCall("user32\MonitorFromPoint", "Int64", 0, "UInt", 1, "Ptr") ; MONITOR_DEFAULTTOPRIMARY
            wa := this.GetWorkAreaForMonitorHandle(hMon)
            if (IsObject(wa) && wa.right > wa.left && wa.bottom > wa.top)
                return wa
        }
        try {
            primIdx := MonitorGetPrimary()
            mL := 0, mT := 0, mR := 0, mB := 0
            MonitorGetWorkArea(primIdx, &mL, &mT, &mR, &mB)
            if (mR > mL && mB > mT)
                return { left: mL, top: mT, right: mR, bottom: mB }
        }
        try {
            rc := Buffer(16, 0)
            if (DllCall("user32\SystemParametersInfoW", "UInt", 0x0030, "UInt", 0, "Ptr", rc, "UInt", 0, "Int")) { ; SPI_GETWORKAREA
                sL := NumGet(rc, 0, "Int"), sT := NumGet(rc, 4, "Int")
                sR := NumGet(rc, 8, "Int"), sB := NumGet(rc, 12, "Int")
                if (sR > sL && sB > sT)
                    return { left: sL, top: sT, right: sR, bottom: sB }
            }
        }
        return { left: 0, top: 0, right: A_ScreenWidth, bottom: A_ScreenHeight }
    }

    ; Target monitor for alerts/banners (#8 / #3):
    ; - When ForcePrimaryMonitorPopups is true (Windows Remote), ALWAYS pin strictly to OS Main / Primary Monitor!
    ; - Otherwise pin to HUD/presenting monitor (NEVER cursor/Monitor 2 slides).
    static GetPresentingMonitorWorkArea(anchorState := "") {
        if (this.ForcePrimaryMonitorPopups)
            return this.GetPrimaryMonitorWorkArea()
        if (IsObject(anchorState) && anchorState.HasOwnProp("MicGui") && IsObject(anchorState.MicGui) && WinExist("ahk_id " anchorState.MicGui.Hwnd)) {
            wa := this.GetWorkAreaForHwnd(anchorState.MicGui.Hwnd)
            if (IsObject(wa) && wa.right > wa.left && wa.bottom > wa.top)
                return wa
        }
        return this.GetPrimaryMonitorWorkArea()
    }

    static ClampPopupToPrimaryMonitorWorkArea(hwnd, yOffsetPx := 24, bottomAlign := false) {
        if (!hwnd || !DllCall("user32\IsWindow", "Ptr", hwnd, "Int"))
            return false
        rc := Buffer(16, 0)
        if (!DllCall("user32\GetWindowRect", "Ptr", hwnd, "Ptr", rc, "Int"))
            return false
        wPx := Max(1, NumGet(rc, 8, "Int") - NumGet(rc, 0, "Int"))
        hPx := Max(1, NumGet(rc, 12, "Int") - NumGet(rc, 4, "Int"))
        wa := this.GetPrimaryMonitorWorkArea()
        pos := this.ComputeSingleMonitorPopupPos(wPx, hPx, wa, yOffsetPx, bottomAlign)
        DllCall("user32\SetWindowPos", "Ptr", hwnd, "Ptr", -1, "Int", pos.x, "Int", pos.y, "Int", pos.w, "Int", pos.h, "UInt", 0x0210)
        if (DllCall("user32\GetWindowRect", "Ptr", hwnd, "Ptr", rc, "Int")) {
            actL := NumGet(rc, 0, "Int"), actT := NumGet(rc, 4, "Int")
            actR := NumGet(rc, 8, "Int"), actB := NumGet(rc, 12, "Int")
            if (actL < wa.left || actR > wa.right || actT < wa.top || actB > wa.bottom) {
                pos2 := this.ComputeSingleMonitorPopupPos(actR - actL, actB - actT, wa, yOffsetPx, bottomAlign)
                DllCall("user32\SetWindowPos", "Ptr", hwnd, "Ptr", -1, "Int", pos2.x, "Int", pos2.y, "Int", pos2.w, "Int", pos2.h, "UInt", 0x0210)
            }
        }
        return true
    }

    ; Pure DPI-normalized single-monitor clamping math (#8): 0px bleed outside workRect (supports negative coords & mixed DPI)
    static ComputeSingleMonitorPopupPos(wPx, hPx, workRect, yOffsetPx := 24, bottomAlign := false) {
        wl := Integer(workRect.left), wt := Integer(workRect.top)
        wr := Integer(workRect.right), wb := Integer(workRect.bottom)
        monW := Max(1, wr - wl)
        monH := Max(1, wb - wt)
        effW := Min(Max(1, Integer(wPx)), monW)
        effH := Min(Max(1, Integer(hPx)), monH)
        rawX := wl + Round((monW - effW) / 2.0)
        rawY := bottomAlign ? (wb - effH - Integer(yOffsetPx)) : (wt + Integer(yOffsetPx))
        nx := Max(wl, Min(rawX, wr - effW))
        ny := Max(wt, Min(rawY, wb - effH))
        return { x: nx, y: ny, w: effW, h: effH }
    }

    static ClampPopupToMonitorWorkArea(hwnd, anchorState := "", yOffsetPx := 24, bottomAlign := false) {
        if (!hwnd || !DllCall("user32\IsWindow", "Ptr", hwnd, "Int"))
            return false
        rc := Buffer(16, 0)
        if (!DllCall("user32\GetWindowRect", "Ptr", hwnd, "Ptr", rc, "Int"))
            return false
        wPx := Max(1, NumGet(rc, 8, "Int") - NumGet(rc, 0, "Int"))
        hPx := Max(1, NumGet(rc, 12, "Int") - NumGet(rc, 4, "Int"))
        wa := this.GetPresentingMonitorWorkArea(anchorState)
        pos := this.ComputeSingleMonitorPopupPos(wPx, hPx, wa, yOffsetPx, bottomAlign)
        ; Physical pixel SetWindowPos avoids AHK DPI-multiplying x/y across mixed-DPI seams
        DllCall("user32\SetWindowPos", "Ptr", hwnd, "Ptr", -1, "Int", pos.x, "Int", pos.y, "Int", pos.w, "Int", pos.h, "UInt", 0x0210) ; HWND_TOPMOST | SWP_NOACTIVATE | SWP_NOOWNERZORDER
        ; Post-move verification pass in case cross-DPI move adjusted window rect
        if (DllCall("user32\GetWindowRect", "Ptr", hwnd, "Ptr", rc, "Int")) {
            actL := NumGet(rc, 0, "Int"), actT := NumGet(rc, 4, "Int")
            actR := NumGet(rc, 8, "Int"), actB := NumGet(rc, 12, "Int")
            if (actL < wa.left || actR > wa.right || actT < wa.top || actB > wa.bottom) {
                pos2 := this.ComputeSingleMonitorPopupPos(actR - actL, actB - actT, wa, yOffsetPx, bottomAlign)
                DllCall("user32\SetWindowPos", "Ptr", hwnd, "Ptr", -1, "Int", pos2.x, "Int", pos2.y, "Int", pos2.w, "Int", pos2.h, "UInt", 0x0210)
            }
        }
        return true
    }

    ; ---- #7 Vertical Alert Stack Manager (Zero-Overlap Auto-Reflow, Monitor-Clamped) ----
    ; Pure helper: computes stacked non-overlapping Y coordinates clamped strictly within workRect.
    static ComputeAlertStackPositions(items, workRect, topMarginPx := 16, gapPx := 10) {
        out := []
        if (!IsObject(items) || !(items is Array) || items.Length == 0 || !IsObject(workRect))
            return out
        wl := Integer(workRect.left), wt := Integer(workRect.top)
        wr := Integer(workRect.right), wb := Integer(workRect.bottom)
        monW := Max(1, wr - wl)
        monH := Max(1, wb - wt)

        ; Stable sort by priority ascending (lower priority number stacks closer to top)
        ordered := []
        for idx, it in items
            ordered.Push({ item: it, origIdx: idx, prio: it.HasOwnProp("priority") ? Integer(it.priority) : 50 })
        Loop ordered.Length - 1 {
            i := A_Index
            Loop ordered.Length - i {
                j := i + A_Index
                if (ordered[j].prio < ordered[i].prio || (ordered[j].prio == ordered[i].prio && ordered[j].origIdx < ordered[i].origIdx)) {
                    tmp := ordered[i]
                    ordered[i] := ordered[j]
                    ordered[j] := tmp
                }
            }
        }

        curY := wt + Max(0, Integer(topMarginPx))
        gap := Max(0, Integer(gapPx))
        for _, rec in ordered {
            it := rec.item
            effW := Min(Max(1, Integer(it.w)), monW)
            effH := Min(Max(1, Integer(it.h)), monH)
            nx := Max(wl, Min(wl + Round((monW - effW) / 2.0), wr - effW))
            ny := Max(wt, Min(curY, wb - effH))
            out.Push({
                key: it.HasOwnProp("key") ? String(it.key) : "",
                hwnd: it.HasOwnProp("hwnd") ? it.hwnd : 0,
                priority: rec.prio,
                x: nx,
                y: ny,
                w: effW,
                h: effH
            })
            curY := ny + effH + gap
        }
        return out
    }

    static RegisterAlertBanner(key, hwnd, anchorState := "", priority := 50, usePrimaryOnly := false) {
        k := Trim(String(key))
        if (k = "" || !hwnd || !DllCall("user32\IsWindow", "Ptr", hwnd, "Int"))
            return false
        kept := []
        for _, ent in this._AlertStack {
            if (ent.key != k && ent.hwnd && DllCall("user32\IsWindow", "Ptr", ent.hwnd, "Int"))
                kept.Push(ent)
        }
        kept.Push({
            key: k,
            hwnd: hwnd,
            priority: Integer(priority),
            anchorState: anchorState,
            usePrimaryOnly: !!usePrimaryOnly
        })
        this._AlertStack := kept
        return this.ReflowAlertBannerStack(anchorState, usePrimaryOnly) > 0
    }

    ; Uniform card width & padding shared by ALL Primary & Remote alert banners (flush stacked edges)
    static GetStandardBannerLayout(workRect := "") {
        wa := IsObject(workRect) ? workRect : this.GetPrimaryMonitorWorkArea()
        dpiScale := Max(1.0, Float(A_ScreenDPI) / 96.0)
        maxDipW := Max(280, Floor((Integer(wa.right) - Integer(wa.left)) / dpiScale) - 24)
        cardW := Min(this.ALERT_BANNER_STD_WIDTH, maxDipW)
        accentW := this.ALERT_BANNER_ACCENT_W
        padX := 16
        textW := Max(200, cardW - padX - 14)
        return { cardW: cardW, accentW: accentW, padX: padX, textW: textW }
    }

    static FinalizeBannerCard(guiObj, accentBarCtrl := "", cardW := "") {
        if (!IsObject(guiObj))
            return false
        lay := this.GetStandardBannerLayout()
        targetW := (cardW != "" && Integer(cardW) > 0) ? Integer(cardW) : lay.cardW
        guiObj.Show("AutoSize NoActivate Hide")
        hDip := 0
        try guiObj.GetPos(, , , &hDip)
        if (hDip <= 0)
            hDip := 96
        guiObj.Show(Format("w{} h{} NoActivate Hide", targetW, hDip))
        if (IsObject(accentBarCtrl)) {
            try accentBarCtrl.Move(0, 0, lay.accentW, hDip)
        }
        return true
    }

    static GetAlertStackBottomPx(workRect := "") {
        maxBottom := 0
        hasWa := IsObject(workRect) && workRect.HasOwnProp("bottom")
        rc := Buffer(16, 0)
        for _, ent in this._AlertStack {
            if (!ent.hwnd || !DllCall("user32\IsWindow", "Ptr", ent.hwnd, "Int"))
                continue
            if (!DllCall("user32\IsWindowVisible", "Ptr", ent.hwnd, "Int"))
                continue
            if (DllCall("user32\GetWindowRect", "Ptr", ent.hwnd, "Ptr", rc, "Int")) {
                b := NumGet(rc, 12, "Int")
                if (hasWa)
                    b := Min(b, Integer(workRect.bottom))
                if (b > maxBottom)
                    maxBottom := b
            }
        }
        return maxBottom
    }

    static ComputeMicroToastPos(wPx, hPx, workRect := "") {
        wa := IsObject(workRect) ? workRect : this.GetPrimaryMonitorWorkArea()
        stackBottom := this.GetAlertStackBottomPx(wa)
        wl := Integer(wa.left), wt := Integer(wa.top)
        wr := Integer(wa.right), wb := Integer(wa.bottom)
        monW := Max(1, wr - wl)
        monH := Max(1, wb - wt)
        effW := Min(Max(1, Integer(wPx)), monW)
        effH := Min(Max(1, Integer(hPx)), monH)
        nx := Max(wl, Min(wl + Round((monW - effW) / 2.0), wr - effW))
        rawY := (stackBottom > 0) ? (stackBottom + this.ALERT_STACK_GAP_PX) : (wt + this.ALERT_STACK_TOP_MARGIN_PX)
        ny := Max(wt, Min(rawY, wb - effH))
        return { x: nx, y: ny, w: effW, h: effH, belowStack: (stackBottom > 0) }
    }

    static UnregisterAlertBanner(key, anchorState := "", usePrimaryOnly := false) {
        k := Trim(String(key))
        kept := []
        removed := false
        for _, ent in this._AlertStack {
            if (ent.key = k) {
                removed := true
                continue
            }
            if (ent.hwnd && DllCall("user32\IsWindow", "Ptr", ent.hwnd, "Int"))
                kept.Push(ent)
        }
        this._AlertStack := kept
        if (kept.Length > 0)
            this.ReflowAlertBannerStack(anchorState, usePrimaryOnly)
        else
            this.ReclampMicroToastToPrimary()
        return removed
    }

    static ReflowAlertBannerStack(anchorState := "", forcePrimary := false) {
        liveEntries := []
        liveItems := []
        effAnchor := anchorState
        effPrimary := !!(forcePrimary || this.ForcePrimaryMonitorPopups)
        rc := Buffer(16, 0)
        for _, ent in this._AlertStack {
            if (!ent.hwnd || !DllCall("user32\IsWindow", "Ptr", ent.hwnd, "Int"))
                continue
            if (!DllCall("user32\GetWindowRect", "Ptr", ent.hwnd, "Ptr", rc, "Int"))
                continue
            wPx := Max(1, NumGet(rc, 8, "Int") - NumGet(rc, 0, "Int"))
            hPx := Max(1, NumGet(rc, 12, "Int") - NumGet(rc, 4, "Int"))
            if (!IsObject(effAnchor) && IsObject(ent.anchorState))
                effAnchor := ent.anchorState
            if (ent.usePrimaryOnly)
                effPrimary := true
            liveEntries.Push(ent)
            liveItems.Push({ key: ent.key, hwnd: ent.hwnd, w: wPx, h: hPx, priority: ent.priority })
        }
        this._AlertStack := liveEntries
        if (liveItems.Length == 0) {
            this.ReclampMicroToastToPrimary()
            return 0
        }
        wa := effPrimary ? this.GetPrimaryMonitorWorkArea() : this.GetPresentingMonitorWorkArea(effAnchor)
        positions := this.ComputeAlertStackPositions(liveItems, wa, this.ALERT_STACK_TOP_MARGIN_PX, this.ALERT_STACK_GAP_PX)
        moved := 0
        for _, pos in positions {
            if (!pos.hwnd || !DllCall("user32\IsWindow", "Ptr", pos.hwnd, "Int"))
                continue
            DllCall("user32\SetWindowPos", "Ptr", pos.hwnd, "Ptr", -1, "Int", pos.x, "Int", pos.y, "Int", pos.w, "Int", pos.h, "UInt", 0x0210)
            if (DllCall("user32\GetWindowRect", "Ptr", pos.hwnd, "Ptr", rc, "Int")) {
                actL := NumGet(rc, 0, "Int"), actT := NumGet(rc, 4, "Int")
                actR := NumGet(rc, 8, "Int"), actB := NumGet(rc, 12, "Int")
                if (actL < wa.left || actR > wa.right || actT < wa.top || actB > wa.bottom) {
                    cx := Max(wa.left, Min(pos.x, wa.right - Max(1, actR - actL)))
                    cy := Max(wa.top, Min(pos.y, wa.bottom - Max(1, actB - actT)))
                    DllCall("user32\SetWindowPos", "Ptr", pos.hwnd, "Ptr", -1, "Int", cx, "Int", cy, "Int", actR - actL, "Int", actB - actT, "UInt", 0x0210)
                }
            }
            moved += 1
        }
        this.ReclampMicroToastToPrimary()
        return moved
    }

    static ClearAlertBannerStack() {
        this._AlertStack := []
    }

    ; ---- #10 Non-Activating Topmost Z-Order Maintenance (Zero Focus Steal C4) ----
    static IsWindowTopmost(hwnd) {
        if (!hwnd || !DllCall("user32\IsWindow", "Ptr", hwnd, "Int"))
            return false
        exStyle := DllCall("user32\GetWindowLongPtr", "Ptr", hwnd, "Int", -20, "Ptr")
        return !!(exStyle & 0x00000008) ; WS_EX_TOPMOST
    }

    static IsWindowBehindForeground(hwnd) {
        if (!hwnd || !DllCall("user32\IsWindow", "Ptr", hwnd, "Int"))
            return false
        fg := DllCall("user32\GetForegroundWindow", "Ptr")
        if (!fg || fg == hwnd)
            return false
        cur := hwnd
        Loop 32 {
            cur := DllCall("user32\GetWindow", "Ptr", cur, "UInt", 3, "Ptr") ; GW_HWNDPREV
            if (!cur)
                break
            if (cur == fg)
                return true
        }
        return false
    }

    static EnsureTopmostNoActivate(hwnd, forceReassert := false) {
        if (!hwnd || !DllCall("user32\IsWindow", "Ptr", hwnd, "Int"))
            return false
        if (!forceReassert && !DllCall("user32\IsWindowVisible", "Ptr", hwnd, "Int"))
            return false
        if (!forceReassert && this.IsWindowTopmost(hwnd) && !this.IsWindowBehindForeground(hwnd))
            return false
        ; HWND_TOPMOST(-1), SWP_NOMOVE(2)|SWP_NOSIZE(1)|SWP_NOACTIVATE(0x10)|SWP_NOOWNERZORDER(0x200) = 0x0213
        DllCall("user32\SetWindowPos", "Ptr", hwnd, "Ptr", -1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x0213)
        return true
    }

    static HideMicroToast(*) {
        if (IsObject(this._MicroToastTimerFn)) {
            try SetTimer(this._MicroToastTimerFn, 0)
        }
        if (IsObject(this._MicroToastGui)) {
            try this._MicroToastGui.Hide()
        }
    }

    static ReclampMicroToastToPrimary() {
        if (!IsObject(this._MicroToastGui))
            return false
        try {
            h := this._MicroToastGui.Hwnd
            if (!h || !DllCall("user32\IsWindow", "Ptr", h, "Int") || !DllCall("user32\IsWindowVisible", "Ptr", h, "Int"))
                return false
            rc := Buffer(16, 0)
            if (!DllCall("user32\GetWindowRect", "Ptr", h, "Ptr", rc, "Int"))
                return false
            wPx := Max(1, NumGet(rc, 8, "Int") - NumGet(rc, 0, "Int"))
            hPx := Max(1, NumGet(rc, 12, "Int") - NumGet(rc, 4, "Int"))
            wa := this.GetPrimaryMonitorWorkArea()
            pos := this.ComputeMicroToastPos(wPx, hPx, wa)
            DllCall("user32\SetWindowPos", "Ptr", h, "Ptr", -1, "Int", pos.x, "Int", pos.y, "Int", pos.w, "Int", pos.h, "UInt", 0x0210)
            if (DllCall("user32\GetWindowRect", "Ptr", h, "Ptr", rc, "Int")) {
                actL := NumGet(rc, 0, "Int"), actT := NumGet(rc, 4, "Int")
                actR := NumGet(rc, 8, "Int"), actB := NumGet(rc, 12, "Int")
                if (actL < wa.left || actR > wa.right || actT < wa.top || actB > wa.bottom) {
                    pos2 := this.ComputeMicroToastPos(actR - actL, actB - actT, wa)
                    DllCall("user32\SetWindowPos", "Ptr", h, "Ptr", -1, "Int", pos2.x, "Int", pos2.y, "Int", pos2.w, "Int", pos2.h, "UInt", 0x0210)
                }
            }
            return true
        }
        return false
    }

    static ShowMicroToast(text, durationMs := 1800, anchorHwnd := 0, exclude := "") {
        if (!this.AlertsEnabled) {
            this.HideMicroToast()
            return false
        }
        txt := Trim(String(text))
        if (txt = "") {
            this.HideMicroToast()
            return false
        }
        try {
            if (IsSet(Gdip))
                Gdip.Startup()
            if (!IsObject(this._MicroToastGui)) {
                this._MicroToastGui := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x80000 +E0x00000020 -DPIScale", "PresenterSync MicroToast")
            }
            useExcl := (exclude = "") ? !!this.GlobalExcludeEnabled : !!exclude
            this.ProtectWindow(this._MicroToastGui.Hwnd, useExcl)

            w := 240, h := 34
            if (IsSet(Gdip)) {
                measured := Gdip.MeasureTextWidthFloat(txt, "Segoe UI", 9.5, 1)
                w := Max(110, Min(560, Round(measured) + 28))
            } else {
                w := Max(110, Min(560, StrLen(txt) * 8 + 28))
            }

            mx := 0, my := 0
            targetWa := ""
            if (this.ForcePrimaryMonitorPopups) {
                targetWa := this.GetPrimaryMonitorWorkArea()
            } else if (anchorHwnd) {
                try {
                    targetWa := this.GetWorkAreaForHwnd(anchorHwnd)
                    WinGetPos(&ax, &ay, &aw, &ah, "ahk_id " anchorHwnd)
                    mx := ax + Round((aw - w) / 2)
                    my := ay - h - 8
                }
            }
            if (!IsObject(targetWa))
                targetWa := this.GetPresentingMonitorWorkArea()
            if (mx == 0 && my == 0) {
                pos := this.ComputeMicroToastPos(w, h, targetWa)
                x := pos.x, y := pos.y
            } else {
                x := Max(targetWa.left, Min(mx, targetWa.right - w))
                y := Max(targetWa.top, Min(my, targetWa.bottom - h))
            }

            if (IsObject(this._MicroToastGui)) {
                if (IsSet(VirtualDesktopHelper))
                    try VirtualDesktopHelper.EnsureWindowOnCurrentDesktop(this._MicroToastGui.Hwnd)
            }
            if (IsSet(Gdip)) {
                labelCfg := { text: txt, size: 9.5, bold: true, align: 1, color: 0xFFF8FAFC, x: 10, y: 0, w: w - 20, h: h }
                Gdip.RenderPill(this._MicroToastGui.Hwnd, x, y, w, h, 0xEE1E293B, 0xFF64748B, 240, 10, "", labelCfg)
            }
            this._MicroToastGui.Show(Format("NoActivate x{} y{} w{} h{}", x, y, w, h))
            try DllCall("user32\SetWindowPos", "Ptr", this._MicroToastGui.Hwnd, "Ptr", -1, "Int", x, "Int", y, "Int", w, "Int", h, "UInt", 0x0210)
            ; Post-move 0px-bleed verification pass (handles mixed-DPI seams strictly inside targetWa)
            rcM := Buffer(16, 0)
            if (DllCall("user32\GetWindowRect", "Ptr", this._MicroToastGui.Hwnd, "Ptr", rcM, "Int")) {
                actL := NumGet(rcM, 0, "Int"), actT := NumGet(rcM, 4, "Int")
                actR := NumGet(rcM, 8, "Int"), actB := NumGet(rcM, 12, "Int")
                if (actL < targetWa.left || actR > targetWa.right || actT < targetWa.top || actB > targetWa.bottom) {
                    pos2 := this.ComputeMicroToastPos(actR - actL, actB - actT, targetWa)
                    DllCall("user32\SetWindowPos", "Ptr", this._MicroToastGui.Hwnd, "Ptr", -1, "Int", pos2.x, "Int", pos2.y, "Int", pos2.w, "Int", pos2.h, "UInt", 0x0210)
                }
            }

            if (!IsObject(this._MicroToastTimerFn))
                this._MicroToastTimerFn := ObjBindMethod(CaptureSafety, "HideMicroToast")
            try SetTimer(this._MicroToastTimerFn, 0)
            if (durationMs > 0)
                SetTimer(this._MicroToastTimerFn, -Integer(durationMs))
            return true
        } catch {
            return false
        }
    }
}

ProtectWindowFromCapture(hwnd, exclude := "", osBuildOverride := "") => CaptureSafety.ProtectWindow(hwnd, exclude, osBuildOverride)
ShowCaptureSafeMicroToast(text, durationMs := 1800, anchorHwnd := 0, exclude := "") => CaptureSafety.ShowMicroToast(text, durationMs, anchorHwnd, exclude)
HideCaptureSafeMicroToast(*) => CaptureSafety.HideMicroToast()
ClampPopupToMonitorWorkArea(hwnd, anchorState := "", yOffsetPx := 24, bottomAlign := false) => CaptureSafety.ClampPopupToMonitorWorkArea(hwnd, anchorState, yOffsetPx, bottomAlign)
GetPrimaryMonitorWorkArea() => CaptureSafety.GetPrimaryMonitorWorkArea()
ClampPopupToPrimaryMonitorWorkArea(hwnd, yOffsetPx := 24, bottomAlign := false) => CaptureSafety.ClampPopupToPrimaryMonitorWorkArea(hwnd, yOffsetPx, bottomAlign)
RegisterAlertBanner(key, hwnd, anchorState := "", priority := 50, usePrimaryOnly := false) => CaptureSafety.RegisterAlertBanner(key, hwnd, anchorState, priority, usePrimaryOnly)
UnregisterAlertBanner(key, anchorState := "", usePrimaryOnly := false) => CaptureSafety.UnregisterAlertBanner(key, anchorState, usePrimaryOnly)
ReflowAlertBannerStack(anchorState := "", forcePrimary := false) => CaptureSafety.ReflowAlertBannerStack(anchorState, forcePrimary)
ComputeAlertStackPositions(items, workRect, topMarginPx := 16, gapPx := 10) => CaptureSafety.ComputeAlertStackPositions(items, workRect, topMarginPx, gapPx)

; ==============================================================================
; VirtualDesktopHelper - Official IVirtualDesktopManager COM wrapper (#3)
; - STRICT FAIL-OPEN: returns true on ANY non-S_OK HRESULT (e.g.
;   TYPE_E_ELEMENTNOTFOUND 0x8002802B for +ToolWindow layered HUD pills on Win11)
;   so the periodic watchdog NEVER triggers a SW_HIDE/SW_SHOWNOACTIVATE blink loop.
; - Debounces per-HWND migrations (>= 1500ms) for zero flicker.
; ==============================================================================
class VirtualDesktopHelper {
    static CLSID_VDM := "{aa509086-5ca9-4c25-8f95-589d3c07b48a}"
    static IID_IVDM := "{a5cd92ff-29be-454c-8d04-d82879fb3f1b}"
    static _vdm := ""
    static _initAttempted := false
    static _lastMigrateTicks := Map()
    static DEFAULT_DEBOUNCE_MS := 1500

    static _EnsureVdm() {
        if (this._initAttempted)
            return IsObject(this._vdm)
        this._initAttempted := true
        try this._vdm := ComObject(this.CLSID_VDM, this.IID_IVDM)
        catch
            this._vdm := ""
        return IsObject(this._vdm)
    }

    static Shutdown() {
        this._vdm := ""
        this._initAttempted := false
        this._lastMigrateTicks.Clear()
    }

    ; Pure/testable verdict helper: ONLY returns false when hr == 0 (S_OK) AND onCurrent == 0.
    static EvaluateDesktopQueryResult(hr, onCurrent) {
        if (hr != 0)
            return true ; Fail-open on TYPE_E_ELEMENTNOTFOUND or any non-S_OK HRESULT
        return (onCurrent != 0)
    }

    static IsOnCurrentDesktop(hwnd) {
        if (!hwnd)
            return true
        if (!this._EnsureVdm())
            return true
        onCurrent := 1
        hr := 0
        try {
            hr := ComCall(3, this._vdm, "Ptr", hwnd, "Int*", &onCurrent, "Int")
        } catch as err {
            ; Non-S_OK COM exceptions (e.g. TYPE_E_ELEMENTNOTFOUND) MUST fail-open
            return true
        }
        return this.EvaluateDesktopQueryResult(hr, onCurrent)
    }

    static _PruneDeadEntries() {
        if (this._lastMigrateTicks.Count <= 32)
            return
        dead := []
        for h, _ in this._lastMigrateTicks {
            if (!WinExist("ahk_id " h))
                dead.Push(h)
        }
        for h in dead
            try this._lastMigrateTicks.Delete(h)
    }

    static EnsureWindowOnCurrentDesktop(hwnd, nowTick := "", debounceMs := 1500, forceMigrate := false) {
        if (!hwnd || !DllCall("user32\IsWindow", "Ptr", hwnd, "Int"))
            return false
        if (!DllCall("user32\IsWindowVisible", "Ptr", hwnd, "Int") && !forceMigrate)
            return false
        if (!forceMigrate && this.IsOnCurrentDesktop(hwnd))
            return false

        t := (nowTick != "") ? Integer(nowTick) : A_TickCount
        deb := Max(0, Integer(debounceMs))
        lastT := this._lastMigrateTicks.Has(hwnd) ? this._lastMigrateTicks[hwnd] : 0
        if (!forceMigrate && lastT > 0 && (t - lastT) < deb)
            return false

        this._lastMigrateTicks[hwnd] := t
        this._PruneDeadEntries()
        ; Hide -> ShowNoActivate places an unowned +ToolWindow natively on the active Virtual Desktop without stealing focus
        try {
            DllCall("user32\ShowWindow", "Ptr", hwnd, "Int", 0) ; SW_HIDE
            DllCall("user32\ShowWindow", "Ptr", hwnd, "Int", 4) ; SW_SHOWNOACTIVATE
            DllCall("user32\SetWindowPos", "Ptr", hwnd, "Ptr", -1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x0213) ; HWND_TOPMOST | SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_NOOWNERZORDER
            if (CaptureSafety.TrackedWindows.Has(hwnd))
                CaptureSafety.ProtectWindow(hwnd, CaptureSafety.TrackedWindows[hwnd].exclude)
        }
        return true
    }
}
