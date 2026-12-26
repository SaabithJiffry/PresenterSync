; ==============================================================================
; Module: DualDeckSync.ahk
; Description: Unified Dual-Presentation Synchronized Slide Control engine
;              shared by Primary (PresenterSync) and Windows Remote.
;              Supports multi-instance PowerPoint (/x) COM binding via
;              AccessibleObjectFromWindow(OBJID_NATIVEOM), targeted HWND
;              PostMessage/ControlSend (Google Slides, LibreOffice Impress,
;              PDF viewers), opt-in <40ms focus-swap fallback, 3-layer echo
;              & infinite-loop prevention, drift nudges/resync, and a safe
;              5-second Animation Diagnostic.
; ==============================================================================

class DualDeckSync {
    static _seenCmdIds := Map()
    static _seenOrder := []
    static _maxSeen := 64
    static _seenTtlMs := 5000
    static _suppressHookUntil := 0
    static _cmdCounter := 0

    static VALID_MODES := ["Off", "LocalDual", "Broadcast", "Hybrid"]
    static VALID_ROLES := ["Off", "DeckA", "DeckB", "All", "LocalDual"]

    static NormalizeMode(mode) {
        m := StrLower(Trim(String(mode)))
        switch m {
            case "localdual", "local", "local dual", "local dual-window/com":
                return "LocalDual"
            case "broadcast", "remote", "broadcast to remote clients":
                return "Broadcast"
            case "hybrid", "both", "hybrid (local + broadcast)":
                return "Hybrid"
            default:
                return "Off"
        }
    }

    static GetModeLabel(mode) {
        switch this.NormalizeMode(mode) {
            case "LocalDual":
                return "Local Dual-Window / COM"
            case "Broadcast":
                return "Broadcast to Remote Clients"
            case "Hybrid":
                return "Hybrid (Local + Broadcast)"
            default:
                return "Off (Single Deck)"
        }
    }

    static NormalizeRole(role) {
        r := StrLower(Trim(String(role)))
        switch r {
            case "decka", "deck a", "a":
                return "DeckA"
            case "deckb", "deck b", "b":
                return "DeckB"
            case "all", "all remotes", "both":
                return "All"
            case "localdual", "local dual", "local":
                return "LocalDual"
            default:
                return "Off"
        }
    }

    static GetRoleLabel(role) {
        switch this.NormalizeRole(role) {
            case "DeckA":
                return "Deck A"
            case "DeckB":
                return "Deck B"
            case "All":
                return "All Remotes"
            case "LocalDual":
                return "Local Dual"
            default:
                return "Off (Single)"
        }
    }

    static IsEnabled(cfg) {
        if (!IsObject(cfg))
            return false
        if (cfg.HasOwnProp("DualDeckMode"))
            return this.NormalizeMode(cfg.DualDeckMode) != "Off"
        if (cfg.HasOwnProp("DualDeckRole"))
            return this.NormalizeRole(cfg.DualDeckRole) != "Off"
        return false
    }

    static IsLinked(cfg) {
        if (!IsObject(cfg))
            return true
        return (!cfg.HasOwnProp("DualDeckLinked") || !!cfg.DualDeckLinked)
    }

    static GetLabel(cfg, slot := "A") {
        s := StrUpper(Trim(String(slot)))
        prop := (s = "B") ? "DualDeckLabelB" : "DualDeckLabelA"
        def := (s = "B") ? "Deck B" : "Deck A"
        if (IsObject(cfg) && cfg.HasOwnProp(prop)) {
            v := Trim(String(cfg.%prop%))
            if (v != "")
                return SubStr(v, 1, 24)
        }
        return def
    }

    static ShouldRoleHandleTarget(role, targetDeck := "all") {
        r := this.NormalizeRole(role)
        if (r = "Off")
            return false
        t := StrLower(Trim(String(targetDeck)))
        if (t = "" || t = "all" || t = "both")
            return true
        if (r = "LocalDual")
            return (t = "a" || t = "b" || t = "decka" || t = "deckb")
        if (r = "All")
            return true
        if (r = "DeckA")
            return (t = "a" || t = "decka")
        if (r = "DeckB")
            return (t = "b" || t = "deckb")
        return false
    }

    static HasBlackoutConflict(cfg) {
        if (!IsObject(cfg))
            return false
        hw := cfg.HasOwnProp("HwMuteHotkey") ? StrLower(RegExReplace(Trim(String(cfg.HwMuteHotkey)), "^[~*$]+")) : ""
        return (hw = "b")
    }

    static MapKeyToAction(keyStr) {
        k := StrLower(Trim(String(keyStr)))
        if (k = "{right}" || k = "{down}" || k = "{pgdn}" || k = "{space}" || k = "right" || k = "down" || k = "pgdn" || k = "space" || k = "next")
            return "next"
        if (k = "{left}" || k = "{up}" || k = "{pgup}" || k = "left" || k = "up" || k = "pgup" || k = "prev" || k = "previous")
            return "prev"
        if (k = "b" || k = "{b}" || k = "blackout")
            return "blackout"
        return ""
    }

    static ActionToKeySpec(action) {
        a := StrLower(Trim(String(action)))
        if (a = "prev" || a = "previous")
            return { key: "{PgUp}", vk: 0x21 }
        if (a = "blackout")
            return { key: "b", vk: 0x42 }
        return { key: "{PgDn}", vk: 0x22 }
    }

    ; --- 3-LAYER ECHO & INFINITE-LOOP SHIELD ---
    static NextCmdId(prefix := "ss") {
        this._cmdCounter += 1
        return prefix "-" A_TickCount "-" this._cmdCounter "-" Random(100, 999)
    }

    static ResetLoopShield() {
        this._seenCmdIds := Map()
        this._seenOrder := []
        this._suppressHookUntil := 0
    }

    static MarkAndCheckSeenCmd(cmdId, nowTick := "") {
        cid := Trim(String(cmdId))
        if (cid = "")
            return true ; allow legacy/internal calls without cmdId (caller handles origin)
        now := (nowTick != "" && IsInteger(nowTick)) ? Integer(nowTick) : A_TickCount
        ; Prune expired entries (> 5000ms TTL)
        while (this._seenOrder.Length > 0) {
            oldest := this._seenOrder[1]
            if (!this._seenCmdIds.Has(oldest) || (now - this._seenCmdIds[oldest]) > this._seenTtlMs) {
                try this._seenCmdIds.Delete(oldest)
                this._seenOrder.RemoveAt(1)
            } else {
                break
            }
        }
        if (this._seenCmdIds.Has(cid))
            return false ; DUPLICATE -> drop
        this._seenCmdIds[cid] := now
        this._seenOrder.Push(cid)
        while (this._seenOrder.Length > this._maxSeen) {
            evict := this._seenOrder[1]
            try this._seenCmdIds.Delete(evict)
            this._seenOrder.RemoveAt(1)
        }
        return true
    }

    static BeginSyntheticGuard(durationMs := 120) {
        this._suppressHookUntil := A_TickCount + Max(20, Integer(durationMs))
    }

    static IsSyntheticGuarded(nowTick := "") {
        now := (nowTick != "" && IsInteger(nowTick)) ? Integer(nowTick) : A_TickCount
        return (this._suppressHookUntil > 0 && now < this._suppressHookUntil)
    }

    ; --- REFINEMENT #1: MULTI-INSTANCE POWERPOINT (/x) COM BINDING ---
    static GetPowerPointSlideShowWindowFromHwnd(hwnd) {
        if (!hwnd)
            return ""
        pDisp := 0
        try {
            ; IID_IDispatch = {00020400-0000-0000-C000-000000000046}
            iid := Buffer(16, 0)
            NumPut("UInt", 0x00020400, iid, 0)
            NumPut("UShort", 0, iid, 4)
            NumPut("UShort", 0, iid, 6)
            NumPut("UChar", 0xC0, iid, 8)
            NumPut("UChar", 0x46, iid, 15)
            ; OBJID_NATIVEOM = 0xFFFFFFF0 (-16)
            hr := DllCall("oleacc\AccessibleObjectFromWindow", "Ptr", hwnd, "UInt", 0xFFFFFFF0, "Ptr", iid.Ptr, "Ptr*", &pDisp, "Int")
            if (hr == 0 && pDisp) {
                obj := ComValue(9, pDisp)
                pDisp := 0
                return obj
            }
        } catch as err {
            if (pDisp)
                try ObjRelease(pDisp)
            this._LogComError("AccessibleObjectFromWindow", err)
        }
        return ""
    }

    static _LogComError(op, err) {
        msg := IsObject(err) ? String(err.Message) : String(err)
        if (IsSet(DiagnosticLogger)) {
            tag := (InStr(msg, "80010001") || InStr(msg, "800706BA")) ? "ComBusyOrLost" : "ComError"
            try DiagnosticLogger.RecordBreadcrumb("DualDeck", tag, op ": " msg)
        }
    }

    static EnumerateCandidateWindows() {
        list := []
        seen := Map()
        prevDetect := A_DetectHiddenWindows
        DetectHiddenWindows(false)
        try {
            for _, hwnd in WinGetList() {
                if (seen.Has(hwnd))
                    continue
                cls := "", exe := "", ttl := "", pid := 0
                try {
                    cls := WinGetClass("ahk_id " hwnd)
                    exe := StrLower(WinGetProcessName("ahk_id " hwnd))
                    ttl := Trim(WinGetTitle("ahk_id " hwnd))
                    pid := WinGetPID("ahk_id " hwnd)
                } catch {
                    continue
                }
                if (ttl = "")
                    continue
                kind := ""
                if (cls = "screenClass" && exe = "powerpnt.exe")
                    kind := "PowerPoint Show"
                else if (cls = "PPTFrameClass" && exe = "powerpnt.exe")
                    kind := "PowerPoint"
                else if ((exe = "chrome.exe" || exe = "msedge.exe" || exe = "brave.exe" || exe = "firefox.exe") && (InStr(ttl, "Google Slides") || InStr(ttl, "Slides") || InStr(ttl, "Presentation") || InStr(ttl, "Canva") || InStr(ttl, "PowerPoint") || InStr(ttl, "Pitch") || InStr(ttl, "Prezi")))
                    kind := "Browser Slides"
                else if (exe = "soffice.bin" || exe = "simpress.exe")
                    kind := "LibreOffice Impress"
                else if (exe = "acrobat.exe" || exe = "acrord32.exe" || exe = "sumatrapdf.exe" || exe = "foxitpdfreader.exe")
                    kind := "PDF Viewer"
                else if (exe = "wpp.exe" || exe = "wps.exe")
                    kind := "WPS Presentation"
                if (kind != "") {
                    seen[hwnd] := true
                    list.Push({ hwnd: hwnd, pid: pid, cls: cls, exe: exe, title: ttl, kind: kind, label: "[" kind "] " ttl })
                }
            }
        } finally {
            DetectHiddenWindows(prevDetect)
        }
        return list
    }

    static ResolveWindowForBinding(bindingStr, fallbackIndex := 1) {
        spec := Trim(String(bindingStr))
        if (spec != "" && StrLower(spec) != "auto" && !RegExMatch(spec, "i)^auto\b")) {
            ; Check explicit hwnd:<dec> or numeric hwnd
            if (RegExMatch(spec, "i)^hwnd:(\d+)$", &mH)) {
                h := Integer(mH[1])
                if (h && WinExist("ahk_id " h)) {
                    exe := ""
                    cls := ""
                    try exe := StrLower(WinGetProcessName("ahk_id " h))
                    try cls := WinGetClass("ahk_id " h)
                    return { hwnd: h, exe: exe, cls: cls, title: this._SafeTitle(h) }
                }
            }
            ; Match by title|exe or substring title
            parts := StrSplit(spec, "|")
            wantTitle := Trim(parts[1])
            wantExe := (parts.Length >= 2) ? StrLower(Trim(parts[2])) : ""
            for _, w in this.EnumerateCandidateWindows() {
                if (wantExe != "" && w.exe != wantExe)
                    continue
                if (wantTitle = "" || InStr(w.title, wantTitle) || InStr(w.label, wantTitle))
                    return { hwnd: w.hwnd, exe: w.exe, cls: w.cls, title: w.title }
            }
        }
        ; Auto mode: prefer PowerPoint SlideShowWindows (screenClass), then candidate list
        ssList := []
        try {
            for _, hwnd in WinGetList("ahk_class screenClass ahk_exe POWERPNT.EXE")
                ssList.Push({ hwnd: hwnd, exe: "powerpnt.exe", cls: "screenClass", title: this._SafeTitle(hwnd) })
        }
        if (ssList.Length >= fallbackIndex)
            return ssList[fallbackIndex]
        cands := this.EnumerateCandidateWindows()
        if (cands.Length >= fallbackIndex)
            return { hwnd: cands[fallbackIndex].hwnd, exe: cands[fallbackIndex].exe, cls: cands[fallbackIndex].cls, title: cands[fallbackIndex].title }
        return ""
    }

    static _SafeTitle(hwnd) {
        try return Trim(WinGetTitle("ahk_id " hwnd))
        catch
            return ""
    }

    static _ApplyViewAction(comObj, action, slideNum := 0) {
        if (!IsObject(comObj))
            return { ok: false, slideIndex: 0 }
        view := ""
        try {
            view := comObj.HasProp("View") ? comObj.View : comObj
        } catch {
            view := comObj
        }
        if (!IsObject(view))
            return { ok: false, slideIndex: 0 }
        a := StrLower(Trim(String(action)))
        ok := false
        try {
            if (a = "next") {
                view.Next()
                ok := true
            } else if (a = "prev" || a = "previous") {
                view.Previous()
                ok := true
            } else if (a = "goto" && slideNum > 0) {
                view.GotoSlide(Integer(slideNum))
                ok := true
            } else if (a = "blackout") {
                stVal := 1
                try stVal := Integer(view.State)
                ; ppSlideShowBlackScreen = 3, ppSlideShowRunning = 1
                view.State := (stVal == 3) ? 1 : 3
                ok := true
            }
        } catch as err {
            this._LogComError("View." a, err)
            ok := false
        }
        curPos := 0
        if (ok) {
            try curPos := Integer(view.CurrentShowPosition)
            catch
                curPos := 0
        }
        view := ""
        return { ok: ok, slideIndex: curPos }
    }

    static DispatchToLocalSlot(cfg, state, slot := "A", action := "next", slideNum := 0, mockComObj := "", fallbackIdx := 0) {
        s := StrUpper(Trim(String(slot)))
        slotIdx := (fallbackIdx > 0) ? Integer(fallbackIdx) : ((s = "B") ? 2 : 1)
        a := StrLower(Trim(String(action)))
        allowSwap := IsObject(cfg) && cfg.HasOwnProp("DualDeckAllowFocusSwap") && !!cfg.DualDeckAllowFocusSwap

        ; 1. Test-injectable COM object (unit tests / multi-instance mock)
        if (IsObject(mockComObj)) {
            res := this._ApplyViewAction(mockComObj, a, slideNum)
            if (res.ok)
                this._UpdateStateSlideIndex(state, s, res.slideIndex)
            return { ok: res.ok, method: "mock_com", slideIndex: res.slideIndex, hwnd: 0 }
        }

        winProp := (s = "B") ? "DualDeckWindowB" : "DualDeckWindowA"
        binding := (IsObject(cfg) && cfg.HasOwnProp(winProp)) ? cfg.%winProp% : ""
        winInfo := this.ResolveWindowForBinding(binding, slotIdx)
        targetHwnd := IsObject(winInfo) ? winInfo.hwnd : 0

        ; 2. Tier 1a: PowerPoint /x multi-instance HWND-bound COM via AccessibleObjectFromWindow(OBJID_NATIVEOM)
        if (targetHwnd && IsObject(winInfo) && winInfo.cls = "screenClass" && winInfo.exe = "powerpnt.exe") {
            omObj := this.GetPowerPointSlideShowWindowFromHwnd(targetHwnd)
            if (IsObject(omObj)) {
                res := this._ApplyViewAction(omObj, a, slideNum)
                omObj := ""
                if (res.ok) {
                    this._UpdateStateSlideIndex(state, s, res.slideIndex)
                    return { ok: true, method: "com_nativeom", slideIndex: res.slideIndex, hwnd: targetHwnd }
                }
            }
        }

        ; 3. Tier 1b: ComObjActive fallback for single-instance PowerPoint
        if (targetHwnd = 0 || (IsObject(winInfo) && winInfo.exe = "powerpnt.exe")) {
            ppt := ""
            try {
                ppt := ComObjActive("PowerPoint.Application")
                if (IsObject(ppt) && Integer(ppt.SlideShowWindows.Count) >= slotIdx) {
                    ssWin := IsSet(_GetComItemOrIndex) ? _GetComItemOrIndex(ppt.SlideShowWindows, slotIdx) : ppt.SlideShowWindows.Item(slotIdx)
                    if (IsObject(ssWin)) {
                        res := this._ApplyViewAction(ssWin, a, slideNum)
                        ssWin := ""
                        ppt := ""
                        if (res.ok) {
                            this._UpdateStateSlideIndex(state, s, res.slideIndex)
                            return { ok: true, method: "com_active", slideIndex: res.slideIndex, hwnd: targetHwnd }
                        }
                    }
                }
            } catch as err {
                this._LogComError("ComObjActive", err)
            }
            ppt := ""
        }

        if (!targetHwnd)
            return { ok: false, method: "no_window", slideIndex: 0, hwnd: 0 }

        ; GotoSlide is COM-only; gracefully degrade for non-COM targets
        if (a = "goto")
            return { ok: false, method: "goto_unsupported", slideIndex: 0, hwnd: targetHwnd }

        spec := this.ActionToKeySpec(a)
        this.BeginSyntheticGuard(120)

        ; 4. Tier 2: Non-focus-stealing PostMessage / ControlSend for Chrome/Edge/Impress/PDF/secondary PPT
        if (!IsSet(g_IsTestMode) || !g_IsTestMode) {
            try {
                if (winInfo.exe = "chrome.exe" || winInfo.exe = "msedge.exe" || winInfo.exe = "brave.exe" || winInfo.exe = "firefox.exe") {
                    if (allowSwap) {
                        return this._FocusSwapSend(targetHwnd, spec.key)
                    }
                    scanCode := DllCall("user32\MapVirtualKeyW", "UInt", spec.vk, "UInt", 0, "UInt") & 0xFF
                    extBit := (spec.vk == 0x21 || spec.vk == 0x22) ? 0x01000000 : 0
                    lParamDown := 1 | (scanCode << 16) | extBit
                    lParamUp := 0xC0000001 | (scanCode << 16) | extBit
                    DllCall("user32\PostMessageW", "Ptr", targetHwnd, "UInt", 0x0100, "Ptr", spec.vk, "Ptr", lParamDown)
                    DllCall("user32\PostMessageW", "Ptr", targetHwnd, "UInt", 0x0101, "Ptr", spec.vk, "Ptr", lParamUp)
                    return { ok: true, method: "postmessage", slideIndex: 0, hwnd: targetHwnd }
                }
                if (allowSwap) {
                    return this._FocusSwapSend(targetHwnd, spec.key)
                }
                ControlSend(spec.key, , "ahk_id " targetHwnd)
                return { ok: true, method: "controlsend", slideIndex: 0, hwnd: targetHwnd }
            } catch as err {
                this._LogComError("WindowDispatch", err)
                return { ok: false, method: "dispatch_error", slideIndex: 0, hwnd: targetHwnd }
            }
        }
        return { ok: true, method: "dry_run", slideIndex: 0, hwnd: targetHwnd }
    }

    static _FocusSwapSend(targetHwnd, keyStr) {
        prevFg := DllCall("user32\GetForegroundWindow", "Ptr")
        try {
            if (prevFg == targetHwnd) {
                SendInput(keyStr)
                return { ok: true, method: "focus_swap", slideIndex: 0, hwnd: targetHwnd }
            }
            DllCall("user32\SetForegroundWindow", "Ptr", targetHwnd)
            Sleep(12)
            SendInput(keyStr)
            Sleep(12)
            if (prevFg && prevFg != targetHwnd && WinExist("ahk_id " prevFg))
                DllCall("user32\SetForegroundWindow", "Ptr", prevFg)
            return { ok: true, method: "focus_swap", slideIndex: 0, hwnd: targetHwnd }
        } catch as err {
            this._LogComError("FocusSwap", err)
            return { ok: false, method: "focus_swap_error", slideIndex: 0, hwnd: targetHwnd }
        }
    }

    static _UpdateStateSlideIndex(state, slot, slideIdx) {
        if (!IsObject(state) || slideIdx <= 0)
            return
        if (StrUpper(slot) = "B")
            state.dualDeckSlideB := Integer(slideIdx)
        else
            state.dualDeckSlideA := Integer(slideIdx)
    }

    static ReadLocalSlideIndex(cfg, slot := "A") {
        s := StrUpper(Trim(String(slot)))
        slotIdx := (s = "B") ? 2 : 1
        winProp := (s = "B") ? "DualDeckWindowB" : "DualDeckWindowA"
        binding := (IsObject(cfg) && cfg.HasOwnProp(winProp)) ? cfg.%winProp% : ""
        winInfo := this.ResolveWindowForBinding(binding, slotIdx)
        if (IsObject(winInfo) && winInfo.hwnd && winInfo.cls = "screenClass" && winInfo.exe = "powerpnt.exe") {
            omObj := this.GetPowerPointSlideShowWindowFromHwnd(winInfo.hwnd)
            if (IsObject(omObj)) {
                pos := 0
                try {
                    v := omObj.HasProp("View") ? omObj.View : omObj
                    pos := Integer(v.CurrentShowPosition)
                }
                omObj := ""
                if (pos > 0)
                    return pos
            }
        }
        if (!IsObject(winInfo) || winInfo.exe = "powerpnt.exe") {
            ppt := ""
            try {
                ppt := ComObjActive("PowerPoint.Application")
                if (IsObject(ppt) && Integer(ppt.SlideShowWindows.Count) >= slotIdx) {
                    ssWin := IsSet(_GetComItemOrIndex) ? _GetComItemOrIndex(ppt.SlideShowWindows, slotIdx) : ppt.SlideShowWindows.Item(slotIdx)
                    if (IsObject(ssWin)) {
                        pos := Integer(ssWin.View.CurrentShowPosition)
                        ssWin := "", ppt := ""
                        if (pos > 0)
                            return pos
                    }
                }
            } catch {
            }
            ppt := ""
        }
        return 0
    }

    static DispatchAction(cfg, state, action, targetDeck := "all", opts := "") {
        a := StrLower(Trim(String(action)))
        t := StrLower(Trim(String(targetDeck)))
        if (t = "")
            t := "all"
        slideNum := (IsObject(opts) && opts.HasOwnProp("slideIndex")) ? Integer(opts.slideIndex) : 0
        fromRemote := (IsObject(opts) && opts.HasOwnProp("fromRemote")) ? !!opts.fromRemote : false
        originDev := (IsObject(opts) && opts.HasOwnProp("originDeviceId")) ? String(opts.originDeviceId) : ""
        cmdId := (IsObject(opts) && opts.HasOwnProp("cmdId") && opts.cmdId != "") ? String(opts.cmdId) : this.NextCmdId()
        ttl := (IsObject(opts) && opts.HasOwnProp("ttl")) ? Integer(opts.ttl) : 1
        mockA := (IsObject(opts) && opts.HasOwnProp("mockA")) ? opts.mockA : ""
        mockB := (IsObject(opts) && opts.HasOwnProp("mockB")) ? opts.mockB : ""

        if (ttl < 0)
            return { ok: false, dedup: false, expired: true, localOk: false, broadcastCount: 0 }
        if (!this.MarkAndCheckSeenCmd(cmdId))
            return { ok: true, dedup: true, expired: false, localOk: false, broadcastCount: 0 }

        mode := this.NormalizeMode(IsObject(cfg) && cfg.HasOwnProp("DualDeckMode") ? cfg.DualDeckMode : "Off")
        linked := this.IsLinked(cfg)
        doLocalA := false
        doLocalB := false
        doBroadcast := false

        if (t = "a" || t = "decka") {
            doLocalA := (mode = "LocalDual" || mode = "Hybrid")
            doBroadcast := (mode = "Broadcast" || mode = "Hybrid")
        } else if (t = "b" || t = "deckb") {
            doLocalB := (mode = "LocalDual")
            doBroadcast := (mode = "Broadcast" || mode = "Hybrid")
        } else {
            ; "all" synchronized presenter press (goto/resync always sync both decks even if unlinked)
            syncBoth := (linked || a = "goto")
            if (mode = "LocalDual") {
                doLocalA := true
                doLocalB := syncBoth
            } else if (mode = "Hybrid") {
                doLocalA := true
                doBroadcast := syncBoth
            } else if (mode = "Broadcast") {
                doBroadcast := syncBoth
            }
        }

        localOk := false
        resA := "", resB := ""
        if (doLocalA) {
            resA := this.DispatchToLocalSlot(cfg, state, "A", a, slideNum, mockA)
            if (resA.ok)
                localOk := true
        }
        if (doLocalB) {
            resB := this.DispatchToLocalSlot(cfg, state, "B", a, slideNum, mockB)
            if (resB.ok)
                localOk := true
        }

        if (IsSet(NotifyFreezeMonitorSlideAdvance) && IsObject(state) && (doLocalA || doLocalB || doBroadcast))
            try NotifyFreezeMonitorSlideAdvance(state)
        if (IsSet(SessionTimeline) && (a = "next" || a = "prev" || a = "goto"))
            try SessionTimeline.Record("Slide", "DualDeck " a " (" t ")", state, fromRemote ? "Remote" : "Local")

        bcastCount := 0
        if (doBroadcast && ttl > 0) {
            bTarget := (t = "a" || t = "decka") ? "DeckA" : ((t = "b" || t = "deckb") ? "DeckB" : "all")
            if (IsSet(HostBridgeBroadcastSlideSync))
                try bcastCount := HostBridgeBroadcastSlideSync(a, bTarget, slideNum, originDev, cmdId, ttl)
            if (IsSet(PublishHostRelaySlideSync))
                try PublishHostRelaySlideSync(cfg, state, a, bTarget, slideNum, originDev, cmdId, ttl)
        }
        if (IsSet(HostBridgeBroadcastMuteState) && IsObject(state))
            try HostBridgeBroadcastMuteState(cfg, state)
        return { ok: (localOk || bcastCount > 0 || mode != "Off"), dedup: false, expired: false, localOk: localOk, broadcastCount: bcastCount, cmdId: cmdId, resA: resA, resB: resB }
    }

    static DispatchLocalOrigin(cfg, state, action, targetDeck := "all") {
        return this.DispatchAction(cfg, state, action, targetDeck, { originDeviceId: "host", ttl: 1, cmdId: this.NextCmdId("host") })
    }

    static NudgeDeck(cfg, state, deckSlot, dir := "next") {
        slot := (StrUpper(Trim(String(deckSlot))) = "B") ? "B" : "A"
        act := (StrLower(Trim(String(dir))) = "prev" || StrLower(Trim(String(dir))) = "-1") ? "prev" : "next"
        return this.DispatchAction(cfg, state, act, slot, { originDeviceId: "host", ttl: 1, cmdId: this.NextCmdId("ndg") })
    }

    static ToggleLinked(cfg, state, forceVal := "") {
        if (!IsObject(cfg))
            return false
        nextVal := (forceVal = "") ? !this.IsLinked(cfg) : !!forceVal
        cfg.DualDeckLinked := nextVal
        try cfg.WriteBool("DualDeck", "DualDeckLinked", nextVal)
        if (IsSet(HostBridgeBroadcastMuteState) && IsObject(state))
            try HostBridgeBroadcastMuteState(cfg, state)
        return nextVal
    }

    static GotoSlideAll(cfg, state, slideNum) {
        n := IsInteger(slideNum) ? Integer(slideNum) : 0
        if (n <= 0)
            return { ok: false, error: "invalid_slide" }
        return this.DispatchAction(cfg, state, "goto", "all", { slideIndex: n, originDeviceId: "host", ttl: 1, cmdId: this.NextCmdId("gt") })
    }

    static ResyncBToA(cfg, state) {
        posA := (IsObject(state) && state.HasOwnProp("dualDeckSlideA") && Integer(state.dualDeckSlideA) > 0)
            ? Integer(state.dualDeckSlideA)
            : this.ReadLocalSlideIndex(cfg, "A")
        if (posA <= 0)
            return { ok: false, slideIndex: 0, message: "Slide # unavailable (use Goto Slide or +/- nudges for non-COM apps)." }
        res := this.DispatchAction(cfg, state, "goto", "B", { slideIndex: posA, originDeviceId: "host", ttl: 1, cmdId: this.NextCmdId("rs") })
        return { ok: res.ok, slideIndex: posA, message: "Resynced " this.GetLabel(cfg, "B") " -> Slide " posA }
    }

    ; --- 5-SECOND SAFE ANIMATION DIAGNOSTIC ---
    static RunAnimationDiagnostic(cfg, state) {
        t0 := A_TickCount
        wA := this.ResolveWindowForBinding(IsObject(cfg) && cfg.HasOwnProp("DualDeckWindowA") ? cfg.DualDeckWindowA : "", 1)
        wB := this.ResolveWindowForBinding(IsObject(cfg) && cfg.HasOwnProp("DualDeckWindowB") ? cfg.DualDeckWindowB : "", 2)
        pidA := 0, pidB := 0
        try pidA := IsObject(wA) && wA.hwnd ? WinGetPID("ahk_id " wA.hwnd) : 0
        try pidB := IsObject(wB) && wB.hwnd ? WinGetPID("ahk_id " wB.hwnd) : 0

        samePidPpt := (pidA > 0 && pidB > 0 && pidA == pidB && IsObject(wA) && wA.exe = "powerpnt.exe")
        beforeA := this.ReadLocalSlideIndex(cfg, "A")
        beforeB := this.ReadLocalSlideIndex(cfg, "B")

        rA := this.DispatchToLocalSlot(cfg, state, "A", "next")
        rB := this.DispatchToLocalSlot(cfg, state, "B", "next")
        elapsedMs := A_TickCount - t0
        afterA := rA.slideIndex > 0 ? rA.slideIndex : this.ReadLocalSlideIndex(cfg, "A")
        afterB := rB.slideIndex > 0 ? rB.slideIndex : this.ReadLocalSlideIndex(cfg, "B")

        advA := (beforeA > 0 && afterA > beforeA) ? ("+" (afterA - beforeA)) : (rA.ok ? "sent (" rA.method ")" : "none")
        advB := (beforeB > 0 && afterB > beforeB) ? ("+" (afterB - beforeB)) : (rB.ok ? "sent (" rB.method ")" : "none")
        advice := ""
        if (samePidPpt)
            advice := "Both PowerPoint decks share PID " pidA ". Launch Deck B with POWERPNT.EXE /x for independent slideshows."
        else if (IsObject(wB) && (wB.exe = "chrome.exe" || wB.exe = "msedge.exe" || wB.exe = "brave.exe"))
            advice := "Unfocused browser tabs may throttle animations; consider Hybrid (D) or 2-Laptop (C) + NDI."
        else if (!rA.ok || !rB.ok)
            advice := "Bind both Deck A/B windows (or select Hybrid/Broadcast if Deck B runs on a second PC)."
        else
            advice := "Both targets responded in " elapsedMs " ms. Visually check animations on the unfocused display."

        return {
            ok: (rA.ok && rB.ok && !samePidPpt),
            elapsedMs: elapsedMs,
            samePidPpt: samePidPpt,
            methodA: rA.method,
            methodB: rB.method,
            advA: advA,
            advB: advB,
            summary: "A: " advA " | B: " advB " (" elapsedMs " ms)`r`n" advice
        }
    }
}
