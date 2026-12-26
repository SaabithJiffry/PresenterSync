; ==============================================================================
; Module: OBS_Network.ahk
; Description: OBS WebSocket v5 client connection, message handling & Zoom UIA sync
; ==============================================================================

#Include "%A_LineFile%\..\WebSocket.ahk"
#Include "%A_LineFile%\..\UIA.ahk"
#Include "%A_LineFile%\..\Crypto.ahk"
#Include "%A_LineFile%\..\JsonCodec.ahk"
#Include "%A_LineFile%\..\HostBridge.ahk"

FormatSendKey(hk) {
    if RegExMatch(hk, "^(.*?)([a-zA-Z0-9_]+)$", &m) {
        key := (StrLen(m[2]) == 1) ? StrLower(m[2]) : m[2]
        return m[1] "{" key "}"
    }
    if RegExMatch(hk, "^(.*?)([{}^!+#])$", &m)
        return m[1] "{" m[2] "}"
    return hk
}

StripHotkeyModifiers(hk, unwrapBraces := false) {
    clean := LTrim(Trim(String(hk)), "~*$")
    if (unwrapBraces)
        clean := RegExReplace(clean, "^\{(.+)\}$", "$1")
    return clean
}

ControlSendFast(hk, winTitle, pressDuration := 10, formatKey := true) {
    if (hk = "" || hk = "None" || winTitle = "")
        return false
    keys := formatKey ? FormatSendKey(hk) : String(hk)
    ok := false
    SetKeyDelay -1, pressDuration
    try {
        ControlSend keys, , winTitle
        ok := true
    } catch {
        ok := false
    } finally {
        SetKeyDelay -1, -1
    }
    return ok
}

_EngageSyncLock(state, source) {
    if (!IsObject(state))
        return
    state.IsSyncing := true
    if (state.HasOwnProp("syncSource"))
        state.syncSource := source
    if (state.HasOwnProp("releaseSyncTimerFn") && state.releaseSyncTimerFn)
        SetTimer state.releaseSyncTimerFn, -UIConstants.SYNC_LOCK_TIMEOUT_MS
}

_CommitHostSceneChange(cfg, state, sceneName) {
    if (IsSet(SyncSceneState))
        SyncSceneState(cfg, state, sceneName)
    else {
        if (state.HasOwnProp("currentSceneName") && state.currentSceneName != "" && state.currentSceneName != sceneName)
            state.previousProgramScene := state.currentSceneName
        state.currentSceneName := sceneName
    }
    BroadcastHostRelayDirectorState(cfg, state)
}

ExtractBaseKeyName(hk) {
    s := Trim(String(hk))
    if (s = "" || s = "None")
        return ""
    s := RegExReplace(s, "i)\s+up$", "")
    s := RegExReplace(s, "^[*~$<>^!+#]+(?=.+$)", "")
    return Trim(s)
}

_NormalizeCollisionKeyAlias(k) {
    static aliasMap := Map(
        "pagedown", "pgdn",
        "pageup", "pgup",
        "return", "enter",
        "escape", "esc"
    )
    low := StrLower(Trim(String(k)))
    return aliasMap.Has(low) ? aliasMap[low] : low
}

_ExtractNormalizedHotkeyMods(hk) {
    s := Trim(String(hk))
    mods := ""
    hasCtrl := false, hasAlt := false, hasShift := false, hasWin := false
    Loop Parse, s {
        ch := A_LoopField
        if (ch = "^")
            hasCtrl := true
        else if (ch = "!")
            hasAlt := true
        else if (ch = "+")
            hasShift := true
        else if (ch = "#")
            hasWin := true
        else if (ch = "$" || ch = "~" || ch = "*" || ch = "<" || ch = ">")
            continue
        else
            break
    }
    if (hasCtrl)
        mods .= "^"
    if (hasAlt)
        mods .= "!"
    if (hasShift)
        mods .= "+"
    if (hasWin)
        mods .= "#"
    return mods
}

_DoHotkeysCollide(hkA, hkB) {
    cleanA := LTrim(StripHotkeyModifiers(hkA, true), "^!+#<>")
    cleanB := LTrim(StripHotkeyModifiers(hkB, true), "^!+#<>")
    if (cleanA = "" || StrLower(cleanA) = "none" || cleanB = "" || StrLower(cleanB) = "none")
        return false
    modA := _ExtractNormalizedHotkeyMods(hkA)
    modB := _ExtractNormalizedHotkeyMods(hkB)
    if (modA != modB)
        return false
    normA := GetKeyName(cleanA)
    normB := GetKeyName(cleanB)
    keyA := _NormalizeCollisionKeyAlias(normA != "" ? normA : cleanA)
    keyB := _NormalizeCollisionKeyAlias(normB != "" ? normB : cleanB)
    return StrLower(keyA) = StrLower(keyB)
}

IsPptKeyAllowed(cfg, pptKey) {
    if (!IsObject(cfg))
        return false
    cleanPpt := StripHotkeyModifiers(pptKey, true)
    if (cleanPpt = "" || StrLower(cleanPpt) = "none")
        return false

    switch StrLower(cleanPpt) {
        case "down", "up", "left", "right":
            if (cfg.HasOwnProp("CatchArrows") && !cfg.CatchArrows)
                return false
        case "pgdn", "pgup", "pagedown", "pageup":
            if (cfg.HasOwnProp("CatchPg") && !cfg.CatchPg)
                return false
            if (!cfg.HasOwnProp("CatchPg") && cfg.HasOwnProp("CatchPgUpDn") && !cfg.CatchPgUpDn)
                return false
        case "space":
            if (cfg.HasOwnProp("CatchSpace") && !cfg.CatchSpace)
                return false
        case "enter", "return":
            if (cfg.HasOwnProp("CatchEnter") && !cfg.CatchEnter)
                return false
        case "tab":
            if (cfg.HasOwnProp("CatchTab") && !cfg.CatchTab)
                return false
        case "esc", "escape":
            if (cfg.HasOwnProp("CatchEsc") && !cfg.CatchEsc)
                return false
    }

    for _, prop in ["HwMuteHotkey", "ObsMuteHotkey", "HwTransitionHotkey", "ObsTransitionHotkey", "ZoomMuteHotkey", "TeamsMuteHotkey", "MeetMuteHotkey", "ObsRecHotkey", "ZoomRecHotkey", "ObsPauseHotkey", "ZoomPauseHotkey"] {
        if (cfg.HasOwnProp(prop) && _DoHotkeysCollide(cleanPpt, cfg.%prop%))
            return false
    }
    return true
}

_WaitKeyHoldAndRelease(hk, minHoldSec := 0.35, maxWaitSec := 15, keyWaitFn := "") {
    baseKey := ExtractBaseKeyName(hk)
    if (baseKey = "")
        return false
    waitFn := IsObject(keyWaitFn) ? keyWaitFn : KeyWait
    if (minHoldSec > 0.0) {
        holdOpt := "T" Format("{:.3f}", minHoldSec)
        if (waitFn.Call(baseKey, holdOpt))
            return false
    }
    waitFn.Call(baseKey, "T" Integer(Max(1, maxWaitSec)))
    return true
}

WaitPushToMuteRelease(cfg, hk, keyWaitFn := "") {
    if (!IsObject(cfg) || !cfg.HasOwnProp("EnablePushToMute") || !cfg.EnablePushToMute)
        return false
    holdSec := (IsSet(UIConstants) && UIConstants.HasOwnProp("PUSH_TO_MUTE_HOLD_MS")) ? (UIConstants.PUSH_TO_MUTE_HOLD_MS / 1000.0) : 0.35
    return _WaitKeyHoldAndRelease(hk, holdSec, 15, keyWaitFn)
}

WaitPushToTalkRelease(cfg, hk, keyWaitFn := "") {
    if (!IsObject(cfg) || !cfg.HasOwnProp("EnablePushToTalk") || !cfg.EnablePushToTalk)
        return false
    return _WaitKeyHoldAndRelease(hk, 0.0, 30, keyWaitFn)
}

ExecutePushToTalkHoldCycle(cfg, state, setMuteFn, hk, keyWaitFn := "") {
    if (!IsObject(cfg) || !cfg.HasOwnProp("EnablePushToTalk") || !cfg.EnablePushToTalk)
        return false
    if (!IsObject(state) || !state.HasOwnProp("isMuted") || !state.isMuted)
        return false
    if (!IsObject(setMuteFn))
        return false
    setMuteFn.Call(false)
    WaitPushToTalkRelease(cfg, hk, keyWaitFn)
    setMuteFn.Call(true)
    return true
}

GetConferencingAppNames() {
    return ["Auto", "Zoom", "Microsoft Teams", "Google Meet"]
}

NormalizeConferencingApp(name) {
    cleaned := StrLower(Trim(String(name)))
    if (cleaned = "auto")
        return "Auto"
    if (InStr(cleaned, "teams"))
        return "Microsoft Teams"
    if (InStr(cleaned, "meet"))
        return "Google Meet"
    return "Zoom"
}

_CollectConfWinSnapshots() {
    snaps := []
    activeHwnd := 0
    try activeHwnd := WinExist("A")
    try {
        for hwnd in WinGetList() {
            if !DllCall("IsWindowVisible", "Ptr", hwnd)
                continue
            exe := "", title := "", mm := 0
            try exe := WinGetProcessName(hwnd)
            try title := WinGetTitle(hwnd)
            try mm := WinGetMinMax(hwnd)
            if (exe != "")
                snaps.Push({ exe: exe, title: title, active: (hwnd == activeHwnd), minMax: mm })
        }
    }
    return snaps
}

ResolveAutoConfAppTarget(cfg := "", state := "", winSnapshots := "") {
    target := "Auto"
    if (IsObject(cfg)) {
        if (cfg.HasOwnProp("ConfAppTarget") && Trim(String(cfg.ConfAppTarget)) != "")
            target := Trim(String(cfg.ConfAppTarget))
        else if (cfg.HasOwnProp("ConferencingApp") && Trim(String(cfg.ConferencingApp)) != "")
            target := Trim(String(cfg.ConferencingApp))
    }
    if (StrLower(target) != "auto") {
        norm := NormalizeConferencingApp(target)
        if (IsObject(state))
            state.detectedConfApp := norm
        return norm
    }

    snaps := IsObject(winSnapshots) ? winSnapshots : _CollectConfWinSnapshots()
    bestApp := ""
    bestScore := 0
    for _, w in snaps {
        exeLow := StrLower(w.HasOwnProp("exe") ? String(w.exe) : "")
        titleStr := w.HasOwnProp("title") ? String(w.title) : ""
        isAct := w.HasOwnProp("active") ? !!w.active : false
        mm := w.HasOwnProp("minMax") ? Integer(w.minMax) : 0

        candApp := ""
        if (exeLow = "zoom.exe") {
            candApp := "Zoom"
        } else if (exeLow = "ms-teams.exe" || exeLow = "teams.exe") {
            candApp := "Teams"
        } else if (exeLow = "chrome.exe" || exeLow = "msedge.exe" || exeLow = "brave.exe") {
            if (InStr(titleStr, "Meet -") || InStr(titleStr, "Google Meet"))
                candApp := "Meet"
        }

        if (candApp != "") {
            score := isAct ? 3 : ((mm != -1) ? 2 : 1)
            if (score > bestScore) {
                bestScore := score
                bestApp := candApp
            }
        }
    }

    if (IsObject(state))
        state.detectedConfApp := bestApp
    return bestApp
}

GetConfiguredUiaKeywords(cfg := "") {
    muteList := ["mute", "mute my audio", "mute mic", "mute microphone", "turn off microphone"]
    unmuteList := ["unmute", "unmute my audio", "unmute mic", "unmute microphone", "turn on microphone"]
    seenM := Map(), seenU := Map()
    for _, k in muteList
        seenM[StrLower(k)] := true
    for _, k in unmuteList
        seenU[StrLower(k)] := true

    if (IsObject(cfg)) {
        if (cfg.HasOwnProp("UiaMuteKeywords") && Trim(String(cfg.UiaMuteKeywords)) != "") {
            for _, raw in StrSplit(String(cfg.UiaMuteKeywords), [",", ";"]) {
                kw := Trim(raw)
                if (kw != "" && !seenM.Has(StrLower(kw))) {
                    seenM[StrLower(kw)] := true
                    muteList.Push(kw)
                }
            }
        }
        if (cfg.HasOwnProp("UiaUnmuteKeywords") && Trim(String(cfg.UiaUnmuteKeywords)) != "") {
            for _, raw in StrSplit(String(cfg.UiaUnmuteKeywords), [",", ";"]) {
                kw := Trim(raw)
                if (kw != "" && !seenU.Has(StrLower(kw))) {
                    seenU[StrLower(kw)] := true
                    unmuteList.Push(kw)
                }
            }
        }
    }
    return { mute: muteList, unmute: unmuteList }
}

CheckMeetBackgroundTabWarning(cfg, state, winSnapshots := "") {
    static lastWarnTick := 0
    if (!IsObject(state))
        return false
    resolved := ResolveAutoConfAppTarget(cfg, state, winSnapshots)
    norm := NormalizeConferencingApp(resolved)
    if (resolved = "" || norm != "Google Meet") {
        state.meetBgTabWarn := false
        return false
    }

    snaps := IsObject(winSnapshots) ? winSnapshots : _CollectConfWinSnapshots()
    hasMeetWin := false
    meetMinimized := false
    browserSwitchedTab := false
    for _, w in snaps {
        exeLow := StrLower(w.HasOwnProp("exe") ? String(w.exe) : "")
        if !(exeLow = "chrome.exe" || exeLow = "msedge.exe" || exeLow = "brave.exe" || exeLow = "firefox.exe")
            continue
        titleStr := w.HasOwnProp("title") ? String(w.title) : ""
        isAct := w.HasOwnProp("active") ? !!w.active : false
        mm := w.HasOwnProp("minMax") ? Integer(w.minMax) : 0
        if (InStr(titleStr, "Meet -") || InStr(titleStr, "Google Meet")) {
            hasMeetWin := true
            if (mm == -1)
                meetMinimized := true
        } else if (isAct) {
            browserSwitchedTab := true
        }
    }

    warn := (meetMinimized || (!hasMeetWin && browserSwitchedTab))
    state.meetBgTabWarn := warn
    if (warn && (!IsSet(g_IsTestMode) || !g_IsTestMode)) {
        now := A_TickCount
        if (lastWarnTick == 0 || (now - lastWarnTick) >= 30000) {
            lastWarnTick := now
            try TrayTip("Google Meet is minimized or in a background browser tab — UIA mute sync may pause until restored.", "PresenterSync", 2)
        }
    }
    return warn
}

_GetComItemOrIndex(col, idx) {
    if (!IsObject(col))
        return ""
    try return col.Item(idx)
    try return col[idx]
    return ""
}

PollPowerPointSlideTelemetry(state, pptApp := "") {
    if (!IsObject(state))
        return false

    app := ""
    if (IsObject(pptApp)) {
        app := pptApp
    } else {
        try app := ComObjActive("PowerPoint.Application")
        catch
            app := ""
    }

    if (IsObject(app)) {
        ssWinCount := 0
        try ssWinCount := Integer(app.SlideShowWindows.Count)
        if (ssWinCount >= 1) {
            ssWin := _GetComItemOrIndex(app.SlideShowWindows, 1)
            if (IsObject(ssWin)) {
                curIdx := 0
                total := 0
                title := ""
                notes := ""
                try {
                    view := ssWin.View
                    curIdx := Integer(view.CurrentShowPosition)
                    slideObj := view.Slide
                    try total := Integer(ssWin.Presentation.Slides.Count)
                    catch {
                        try total := Integer(app.ActivePresentation.Slides.Count)
                    }
                    try title := Trim(String(slideObj.Shapes.Title.TextFrame.TextRange.Text))
                    try {
                        ph := _GetComItemOrIndex(slideObj.NotesPage.Shapes.Placeholders, 2)
                        if (IsObject(ph))
                            notes := Trim(String(ph.TextFrame.TextRange.Text))
                    }
                    if (StrLen(notes) > 2000)
                        notes := SubStr(notes, 1, 2000)
                }
                prevIdx := state.HasOwnProp("slideIndex") ? Integer(state.slideIndex) : 0
                state.slideIndex := curIdx
                state.slideTotal := total
                state.slideTitle := title
                state.slideNotes := notes
                if (curIdx > 0 && curIdx != prevIdx) {
                    if (IsSet(SessionTimeline))
                        try SessionTimeline.Record("slide", "Slide " curIdx (total > 0 ? ("/" total) : "") (title != "" ? (" - " title) : ""), state, title)
                    _ScheduleSlidePreviewExport(curIdx)
                }
                return true
            }
        }
    }

    state.slideIndex := 0
    state.slideTotal := 0
    state.slideTitle := ""
    state.slideNotes := ""
    global g_HostCompanionBridge
    if (IsSet(g_HostCompanionBridge) && IsObject(g_HostCompanionBridge))
        g_HostCompanionBridge.cachedSlidePreviewBuf := ""
    return false
}

_ScheduleSlidePreviewExport(slideIdx) {
    static _slidePreviewTimerFn := ""
    if (IsObject(_slidePreviewTimerFn))
        try SetTimer(_slidePreviewTimerFn, 0)
    _slidePreviewTimerFn := _RunDebouncedSlidePreviewExport.Bind(slideIdx)
    try SetTimer(_slidePreviewTimerFn, -200)
}

_RunDebouncedSlidePreviewExport(expectedIdx) {
    global g_HostCompanionBridge
    if (!IsSet(g_HostCompanionBridge) || !IsObject(g_HostCompanionBridge))
        return
    tmpJpg := A_Temp "\ps_slide_preview_" A_TickCount ".jpg"
    try {
        ppt := ComObjActive("PowerPoint.Application")
        if (!IsObject(ppt) || Integer(ppt.SlideShowWindows.Count) < 1)
            return
        ssWin := _GetComItemOrIndex(ppt.SlideShowWindows, 1)
        if (!IsObject(ssWin))
            return
        view := ssWin.View
        if (Integer(view.CurrentShowPosition) != expectedIdx)
            return
        slideObj := view.Slide
        slideObj.Export(tmpJpg, "JPG", 640, 360)
        if (FileExist(tmpJpg)) {
            g_HostCompanionBridge.cachedSlidePreviewBuf := FileRead(tmpJpg, "RAW")
            try FileDelete(tmpJpg)
        }
    } catch {
        try if FileExist(tmpJpg)
            FileDelete(tmpJpg)
    }
}

StartPowerPointSlideshow(pptApp := "") {
    app := ""
    if (IsObject(pptApp)) {
        app := pptApp
    } else {
        try app := ComObjActive("PowerPoint.Application")
        catch
            app := ""
    }
    if (IsObject(app)) {
        try {
            app.ActivePresentation.SlideShowSettings.Run()
            return true
        }
    }
    if (WinExist("ahk_exe POWERPNT.EXE")) {
        try {
            WinActivate("ahk_exe POWERPNT.EXE")
            Send("{F5}")
            return true
        }
    }
    return false
}

HandleWtsSessionChange(wParam, lParam, cfg, state) {
    if (Integer(wParam) == 0x7) { ; WTS_SESSION_LOCK
        if (IsObject(cfg) && (!cfg.HasOwnProp("AutoMuteOnLock") || cfg.AutoMuteOnLock)) {
            if (IsSet(DiagnosticLogger))
                try DiagnosticLogger.RecordBreadcrumb("Safety", "AutoMuteOnLock", "WTS_SESSION_LOCK")
            ExecuteHostRemoteSetMute(cfg, state, true)
            return true
        }
    }
    return false
}

CheckConfMeetingEndAutoMute(cfg, state, inMeetingNow) {
    if (!IsObject(state))
        return false
    wasIn := state.HasOwnProp("wasInConfMeeting") ? !!state.wasInConfMeeting : false
    nowIn := !!inMeetingNow
    state.wasInConfMeeting := nowIn
    if (wasIn && !nowIn && IsObject(cfg) && cfg.HasOwnProp("AutoMuteOnMeetingEnd") && cfg.AutoMuteOnMeetingEnd) {
        if (IsSet(DiagnosticLogger))
            try DiagnosticLogger.RecordBreadcrumb("Safety", "AutoMuteOnMeetingEnd", "meeting ended")
        ExecuteHostRemoteSetMute(cfg, state, true)
        return true
    }
    return false
}

DispatchCliCommandString(cmdStr, cfg, state) {
    cmd := Trim(String(cmdStr))
    if (cmd = "")
        return false
    cmdLow := StrLower(cmd)
    switch cmdLow {
        case "mute":
            ExecuteHostRemoteSetMute(cfg, state, true)
            return true
        case "unmute":
            ExecuteHostRemoteSetMute(cfg, state, false)
            return true
        case "toggle", "toggle-mute":
            ExecuteHostRemoteToggleMute(cfg, state)
            return true
        case "transition":
            TriggerObsSceneTransition(cfg, state, true)
            return true
        case "standby":
            ExecuteHostToggleStandby(cfg, state)
            return true
        case "panic":
            ExecuteHostEmergencyPanic(cfg, state)
            return true
        case "split":
            ExecuteHostSplitRecord(cfg, state)
            return true
        case "status":
            if (IsSet(DiagnosticLogger))
                try DiagnosticLogger.RecordBreadcrumb("CLI", "Status", "muted=" (state.isMuted ? 1 : 0) " scene=" (state.HasOwnProp("currentSceneName") ? state.currentSceneName : ""))
            return true
        case "__exit__":
            if (IsObject(state) && state.HasOwnProp("cliExitFn") && IsObject(state.cliExitFn))
                state.cliExitFn.Call()
            else
                SetTimer(() => ExitApp(0), -10)
            return true
    }
    if (SubStr(cmdLow, 1, 6) = "timer:") {
        tArg := StrLower(Trim(SubStr(cmd, 7)))
        if (tArg = "pause")
            return PauseHostPresenterTimer(cfg, state)
        if (tArg = "reset")
            return ResetHostPresenterTimer(cfg, state)
        if (IsInteger(tArg))
            return StartHostPresenterTimer(cfg, state, Integer(tArg))
        return false
    }
    if (SubStr(cmdLow, 1, 5) = "mark:") {
        lbl := Trim(SubStr(cmd, 6))
        if (lbl != "" && IsSet(SessionTimeline)) {
            SessionTimeline.Record("Bookmark", lbl, state, (state.HasOwnProp("recElapsedSec") ? String(state.recElapsedSec) "s" : ""))
            return true
        }
        return false
    }
    if (SubStr(cmdLow, 1, 6) = "macro:") {
        mName := Trim(SubStr(cmd, 7))
        return (mName != "") ? ExecuteHostMacro(cfg, state, mName) : false
    }
    if (SubStr(cmdLow, 1, 7) = "source:") {
        srcName := Trim(SubStr(cmd, 8))
        if (srcName != "") {
            cfg.targetMicName := srcName
            if (cfg.HasMethod("Write"))
                cfg.Write("Settings", "TargetMicName", srcName)
            if (state.obsConnected && IsObject(state.obsWs))
                SendObsRequest(state.obsWs, "GetInputMute", "InitState", '{"inputName":"' EscapeJsonStr(srcName) '"}')
            return true
        }
        return false
    }
    if (SubStr(cmdLow, 1, 6) = "nudge:") {
        txt := Trim(SubStr(cmd, 7))
        if (txt != "") {
            BroadcastHostStageNudge(cfg, state, txt, "CLI")
            return true
        }
        return false
    }
    if (SubStr(cmdLow, 1, 6) = "scene:") {
        sc := Trim(SubStr(cmd, 7))
        if (sc != "") {
            ExecuteHostSwitchScene(cfg, state, sc)
            return true
        }
        return false
    }
    return false
}

OnHostCopyData(cfg, state, wParam, lParam, msg, hwnd) {
    if (!lParam)
        return 0
    dwData := NumGet(lParam, 0, "UPtr")
    if (dwData != 0x5053434C) ; "PSCL"
        return 0
    cbData := NumGet(lParam, A_PtrSize, "UInt")
    lpData := NumGet(lParam, A_PtrSize * 2, "Ptr")
    if (!lpData || cbData == 0)
        return 0
    cmdStr := StrGet(lpData, cbData // 2, "UTF-16")
    cmdStr := RTrim(cmdStr, Chr(0))
    return DispatchCliCommandString(cmdStr, cfg, state) ? 1 : 0
}

ParseHostCliArgs(args) {
    if (!IsObject(args) || args.Length == 0)
        return ""
    i := 1
    while (i <= args.Length) {
        a := Trim(String(args[i]))
        aLow := StrLower(a)
        switch aLow {
            case "--mute":
                return "mute"
            case "--unmute":
                return "unmute"
            case "--toggle", "--toggle-mute":
                return "toggle-mute"
            case "--transition":
                return "transition"
            case "--standby", "--brb":
                return "standby"
            case "--panic":
                return "panic"
            case "--split":
                return "split"
            case "--status":
                return "status"
        }
        if (RegExMatch(aLow, "^--(nudge|scene|timer|mark|macro|source)=(.*)$", &mEq)) {
            val := Trim(SubStr(a, StrLen(mEq[1]) + 4), '"')
            return (val != "") ? (StrLower(mEq[1]) ":" val) : ""
        }
        if ((aLow = "--nudge" || aLow = "--scene" || aLow = "--timer" || aLow = "--mark" || aLow = "--macro" || aLow = "--source") && i < args.Length) {
            val := Trim(String(args[i + 1]), '"')
            return (val != "") ? (SubStr(aLow, 3) ":" val) : ""
        }
        i += 1
    }
    return ""
}

HasUnknownHostCliFlag(args) {
    if (!IsObject(args) || args.Length == 0)
        return false
    i := 1
    while (i <= args.Length) {
        a := Trim(String(args[i]))
        aLow := StrLower(a)
        if (aLow = "--nudge" || aLow = "--scene" || aLow = "--timer" || aLow = "--mark" || aLow = "--macro" || aLow = "--source"
            || aLow = "--cleanup-old-exe" || aLow = "-cleanup-old-exe" || aLow = "--config" || aLow = "-config" || aLow = "--instance" || aLow = "-instance") {
            i += 2
            continue
        }
        if (aLow = "--mute" || aLow = "--unmute" || aLow = "--toggle" || aLow = "--toggle-mute" || aLow = "--transition"
            || aLow = "--standby" || aLow = "--brb" || aLow = "--panic" || aLow = "--split" || aLow = "--status"
            || RegExMatch(aLow, "^--(nudge|scene|timer|mark|macro|source)=")
            || RegExMatch(aLow, "^--?(cleanup-old-exe|config|instance)=")) {
            i += 1
            continue
        }
        if (SubStr(aLow, 1, 2) = "--")
            return true
        i += 1
    }
    return false
}

SendHostCliCopyData(cmdStr, targetTitle := "PresenterSync_HostIpcMsg ahk_class AutoHotkeyGUI") {
    cmd := Trim(String(cmdStr))
    if (cmd = "")
        return false
    prevDetect := A_DetectHiddenWindows
    DetectHiddenWindows(true)
    hwnd := WinExist(targetTitle)
    DetectHiddenWindows(prevDetect)
    if (!hwnd)
        return false
    cds := Buffer(A_PtrSize * 3, 0)
    NumPut("UPtr", 0x5053434C, cds, 0) ; "PSCL"
    NumPut("UInt", (StrLen(cmd) + 1) * 2, cds, A_PtrSize)
    NumPut("Ptr", StrPtr(cmd), cds, A_PtrSize * 2)
    try {
        res := SendMessage(0x004A, 0, cds.Ptr, , hwnd, , , , 3000)
        return (res == 1)
    } catch {
        return false
    }
}

GetFallbackSlideKey(exe, dir := "next") {
    exeLow := StrLower(Trim(String(exe)))
    dLow := StrLower(Trim(String(dir)))
    isPrev := (dLow = "prev" || dLow = "previous" || dLow = "{left}" || dLow = "{up}" || dLow = "{pgup}")
    if (exeLow = "acrobat.exe" || exeLow = "acrord32.exe" || exeLow = "sumatrapdf.exe" || exeLow = "foxitpdfreader.exe"
        || exeLow = "wpp.exe" || exeLow = "wps.exe" || exeLow = "soffice.bin" || exeLow = "simpress.exe"
        || exeLow = "mswhiteboard.exe" || exeLow = "whiteboard.exe" || exeLow = "onenote.exe" || exeLow = "powerpnt.exe")
        return isPrev ? "{PgUp}" : "{PgDn}"
    if (exeLow = "chrome.exe" || exeLow = "msedge.exe" || exeLow = "brave.exe" || exeLow = "firefox.exe")
        return isPrev ? "{Left}" : "{Right}"
    return ""
}

TryDispatchFallbackSlideKey(dir := "next", mockWin := "", dryRun := false) {
    targetExe := ""
    targetSpec := ""
    isActive := false
    if (IsObject(mockWin)) {
        targetExe := mockWin.HasOwnProp("exe") ? String(mockWin.exe) : ""
        isActive := mockWin.HasOwnProp("active") ? !!mockWin.active : true
        targetSpec := "ahk_exe " targetExe
    } else {
        activeExe := ""
        try activeExe := WinGetProcessName("A")
        if (activeExe != "" && GetFallbackSlideKey(activeExe, dir) != "") {
            targetExe := activeExe
            targetSpec := "A"
            isActive := true
        } else {
            for _, cand in ["POWERPNT.EXE", "wpp.exe", "wps.exe", "soffice.bin", "simpress.exe", "Acrobat.exe", "AcroRd32.exe", "SumatraPDF.exe", "FoxitPDFReader.exe", "mswhiteboard.exe", "onenote.exe", "chrome.exe", "msedge.exe", "brave.exe", "firefox.exe"] {
                if (WinExist("ahk_exe " cand)) {
                    targetExe := cand
                    targetSpec := "ahk_exe " cand
                    break
                }
            }
        }
    }
    key := GetFallbackSlideKey(targetExe, dir)
    if (key = "")
        return { handled: false, exe: "", key: "" }
    if (!dryRun && (!IsSet(g_IsTestMode) || !g_IsTestMode)) {
        if (isActive) {
            try Send(key)
        } else if (targetSpec != "") {
            try ControlSend(key, , targetSpec)
        }
    }
    return { handled: true, exe: targetExe, key: key }
}

GetConferencingWindowSpec(appType := "Zoom") {
    switch NormalizeConferencingApp(appType) {
        case "Microsoft Teams":
            if WinExist("ahk_exe ms-teams.exe")
                return "ahk_exe ms-teams.exe"
            if WinExist("ahk_exe Teams.exe")
                return "ahk_exe Teams.exe"
            return "ahk_exe ms-teams.exe"
        case "Google Meet":
            for spec in ["Meet ahk_exe chrome.exe", "Meet ahk_exe msedge.exe", "Meet ahk_exe firefox.exe", "Meet ahk_exe brave.exe"] {
                if WinExist(spec)
                    return spec
            }
            return "Meet ahk_exe chrome.exe"
        default:
            return "ahk_exe Zoom.exe"
    }
}

GetActiveConferencingMuteHotkey(cfg) {
    if (!IsObject(cfg))
        return "!a"
    appType := cfg.HasOwnProp("ConferencingApp") ? NormalizeConferencingApp(cfg.ConferencingApp) : "Zoom"
    switch appType {
        case "Microsoft Teams":
            return (cfg.HasOwnProp("TeamsMuteHotkey") && cfg.TeamsMuteHotkey != "") ? cfg.TeamsMuteHotkey : "^+m"
        case "Google Meet":
            return (cfg.HasOwnProp("MeetMuteHotkey") && cfg.MeetMuteHotkey != "") ? cfg.MeetMuteHotkey : "^d"
        default:
            return (cfg.HasOwnProp("ZoomMuteHotkey") && cfg.ZoomMuteHotkey != "") ? cfg.ZoomMuteHotkey : "!a"
    }
}

ShouldOptimisticallyFlipMute(cfg, state) {
    zoomMonActive := (IsObject(state) && state.HasOwnProp("zoomConnected") && state.zoomConnected
        && (!IsObject(cfg) || !cfg.HasOwnProp("EnableZoom") || cfg.EnableZoom)
        && (!IsObject(cfg) || !cfg.HasOwnProp("EnableWS") || !cfg.EnableWS))
    obsMonActive := (IsObject(state) && state.HasOwnProp("obsConnected") && state.obsConnected)
    mode := (IsObject(cfg) && cfg.HasOwnProp("AudioRoutingMode")) ? cfg.AudioRoutingMode : 1
    if (mode == 2)
        return !zoomMonActive
    if (mode == 3)
        return !(obsMonActive || zoomMonActive)
    return !obsMonActive
}

TryCoreAudioFallbackMute(cfg, state, targetMuted, source := "CoreAudioFallback") {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    if (cfg.HasOwnProp("EnableCoreAudioFallback") && !cfg.EnableCoreAudioFallback)
        return false
    wantMuted := !!targetMuted
    if (!IsSet(AudioMeter) || !AudioMeter.SetOsMicMute(wantMuted))
        return false
    if (IsSet(DiagnosticLogger))
        try DiagnosticLogger.RecordBreadcrumb("Audio", "CoreAudioFallbackMute", "muted=" (wantMuted ? "1" : "0") " source=" String(source))
    if (IsSet(SyncUIState))
        SyncUIState(cfg, state, wantMuted)
    else {
        state.isMuted := wantMuted
        BroadcastHostRelayMuteState(cfg, state)
    }
    return true
}

DispatchHostMuteToggle(cfg, state) {
    obsOpen := WinExist("ahk_exe obs64.exe")
    appType := cfg.HasOwnProp("ConferencingApp") ? cfg.ConferencingApp : "Zoom"
    confSpec := GetConferencingWindowSpec(appType)
    confHk := GetActiveConferencingMuteHotkey(cfg)
    zoomOpen := WinExist(confSpec)

    if (cfg.AudioRoutingMode == 1) {
        if (state.obsConnected && IsObject(state.obsWs) && SendObsToggleInputMuteGroup(cfg, state, state.obsWs, "HostClickerMute")) {
            if (IsSet(SyncUIState))
                SyncUIState(cfg, state, !state.isMuted, true)
            return true
        }
        if (!obsOpen || cfg.ObsMuteHotkey = "None" || cfg.ObsMuteHotkey = "") {
            if (TryCoreAudioFallbackMute(cfg, state, !state.isMuted, "HostToggleMode1"))
                return true
            SoundPlay "*16"
            return false
        }
        ControlSendFast(cfg.ObsMuteHotkey, "ahk_exe obs64.exe")
    } else if (cfg.AudioRoutingMode == 2) {
        if (!zoomOpen || confHk = "" || confHk = "None") {
            if (TryCoreAudioFallbackMute(cfg, state, !state.isMuted, "HostToggleMode2"))
                return true
            SoundPlay "*16"
            return false
        }
        ControlSendFast(confHk, confSpec)
    } else if (cfg.AudioRoutingMode == 3) {
        if (state.obsConnected && IsObject(state.obsWs) && SendObsToggleInputMuteGroup(cfg, state, state.obsWs, "HostClickerMute")) {
            if (IsSet(SyncUIState))
                SyncUIState(cfg, state, !state.isMuted, true)
            return true
        }
        obsCanSend := (obsOpen && cfg.ObsMuteHotkey != "None" && cfg.ObsMuteHotkey != "")
        confCanSend := (zoomOpen && confHk != "" && confHk != "None")
        if (!obsCanSend && !confCanSend) {
            if (TryCoreAudioFallbackMute(cfg, state, !state.isMuted, "HostToggleMode3"))
                return true
            SoundPlay "*16"
            return false
        }
        _EngageSyncLock(state, "manual")
        if (obsCanSend)
            ControlSendFast(cfg.ObsMuteHotkey, "ahk_exe obs64.exe")
        if (confCanSend)
            ControlSendFast(confHk, confSpec)
    } else {
        if (cfg.EnableWS && state.obsConnected && IsObject(state.obsWs) && SendObsToggleInputMuteGroup(cfg, state, state.obsWs, "HostClickerMute")) {
            if (IsSet(SyncUIState))
                SyncUIState(cfg, state, !state.isMuted, true)
            return true
        }
        if (TryCoreAudioFallbackMute(cfg, state, !state.isMuted, "HostToggleMode0"))
            return true
    }

    if (ShouldOptimisticallyFlipMute(cfg, state))
        SyncUIState(cfg, state, !state.isMuted)
    return true
}

ShouldEnableHostInternetRelay(cfg) {
    if (!IsObject(cfg))
        return false
    if (cfg.HasOwnProp("EnableRemoteConnections") && !cfg.EnableRemoteConnections)
        return false
    pairCode := cfg.HasOwnProp("InternetPairingCode") ? Trim(cfg.InternetPairingCode) : ""
    if (pairCode = "")
        return false
    if (cfg.HasOwnProp("RemoteNetworkMode") && cfg.RemoteNetworkMode = "Internet")
        return true
    if (cfg.HasOwnProp("AudioRoutingMode") && cfg.AudioRoutingMode == 2)
        return true
    return false
}

IsRemoteUsingInternetChannel(cfg, state := "") {
    if (IsObject(cfg) && cfg.HasOwnProp("NetworkMode") && cfg.NetworkMode = "Internet")
        return true
    if (IsObject(state) && state.HasOwnProp("usingRelayFallback") && state.usingRelayFallback)
        return true
    return false
}

ShouldRemoteFallbackToRelay(cfg, state := "") {
    if (!IsObject(cfg))
        return false
    if (cfg.HasOwnProp("NetworkMode") && cfg.NetworkMode = "Internet")
        return false
    if (cfg.HasOwnProp("EnableRelayFallback") && !cfg.EnableRelayFallback)
        return false
    pairCode := cfg.HasOwnProp("InternetPairingCode") ? Trim(cfg.InternetPairingCode) : ""
    if (pairCode = "")
        return false
    if (IsObject(state) && state.HasOwnProp("usingRelayFallback") && state.usingRelayFallback)
        return false
    return true
}

IsRemoteUsingBridgeChannel(cfg, state := "") {
    return IsObject(state) && state.HasOwnProp("usingBridge") && state.usingBridge && state.HasOwnProp("obsConnected") && state.obsConnected && IsObject(state.obsWs)
}

IsRemoteUsingDirectObsChannel(cfg, state := "") {
    return IsObject(state) && state.HasOwnProp("obsConnected") && state.obsConnected && IsObject(state.obsWs)
        && (!state.HasOwnProp("usingBridge") || !state.usingBridge)
        && !IsRemoteUsingInternetChannel(cfg, state)
}

_NextRemoteBridgeCmdId(cfg, state) {
    devId := (IsObject(cfg) && cfg.HasOwnProp("DeviceId") && cfg.DeviceId != "") ? EscapeJsonStr(cfg.DeviceId) : "win-default"
    seq := IsObject(state) ? _NextRelaySequence(state) : A_TickCount
    return devId "-" seq
}

DispatchRemoteSetMute(cfg, state, targetMuted) {
    valStr := targetMuted ? "1" : "0"
    if (IsRemoteUsingInternetChannel(cfg, state)) {
        topic := GetInternetRelayTopic(cfg.InternetPairingCode)
        pktStr := BuildOutboundRelayPacket(cfg, state, "remote", "set_mute", valStr)
        mockWs := (state.HasOwnProp("relayMockWs") && IsObject(state.relayMockWs)) ? state.relayMockWs : ""
        if (!PublishInternetRelayPacket(topic, pktStr, GetEffectiveRelayBaseUrl(cfg), mockWs)) {
            if (IsSet(ShowCaptureSafeMicroToast))
                ShowCaptureSafeMicroToast("PresenterSync Remote: Internet Relay unreachable", 2000)
            return false
        }
        if (IsSet(ApplyRemoteOptimisticMute))
            ApplyRemoteOptimisticMute(cfg, state, !!targetMuted)
        return true
    }

    if (IsRemoteUsingBridgeChannel(cfg, state)) {
        devId := (IsObject(cfg) && cfg.HasOwnProp("DeviceId") && cfg.DeviceId != "") ? EscapeJsonStr(cfg.DeviceId) : "win-default"
        cid := _NextRemoteBridgeCmdId(cfg, state)
        payload := '{"type":"set_mute","cmdId":"' cid '","isMuted":' (targetMuted ? "true" : "false") ',"deviceId":"' devId '","source":"hud"}'
        if (!TrySendWsText(state.obsWs, payload)) {
            if (IsSet(ShowCaptureSafeMicroToast))
                ShowCaptureSafeMicroToast("PresenterSync Remote: Host Bridge disconnected", 2000)
            return false
        }
        if (IsSet(ApplyRemoteOptimisticMute))
            ApplyRemoteOptimisticMute(cfg, state, !!targetMuted)
        return true
    }

    if (!IsObject(state) || !IsObject(state.obsWs)) {
        if (IsSet(ShowCaptureSafeMicroToast))
            ShowCaptureSafeMicroToast("PresenterSync Remote: Not connected to OBS host", 2000)
        return false
    }
    escMic := EscapeJsonStr(cfg.TargetMicName)
    if (!SendObsRequest(state.obsWs, "SetInputMute", "RemoteClickerSetMute", '{"inputName":"' escMic '","inputMuted":' (targetMuted ? "true" : "false") '}')) {
        if (IsSet(ShowCaptureSafeMicroToast))
            ShowCaptureSafeMicroToast("PresenterSync Remote: Not connected to OBS host", 2000)
        return false
    }
    if (IsSet(ApplyRemoteOptimisticMute))
        ApplyRemoteOptimisticMute(cfg, state, !!targetMuted)
    return true
}

DispatchRemoteMuteToggle(cfg, state) {
    nextMuted := (IsObject(state) && state.HasOwnProp("isMuted")) ? !state.isMuted : true
    if (IsRemoteUsingInternetChannel(cfg, state)) {
        topic := GetInternetRelayTopic(cfg.InternetPairingCode)
        pktStr := BuildOutboundRelayPacket(cfg, state, "remote", "toggle_mute", "1")
        mockWs := (state.HasOwnProp("relayMockWs") && IsObject(state.relayMockWs)) ? state.relayMockWs : ""
        if (!PublishInternetRelayPacket(topic, pktStr, GetEffectiveRelayBaseUrl(cfg), mockWs)) {
            if (IsSet(ShowCaptureSafeMicroToast))
                ShowCaptureSafeMicroToast("PresenterSync Remote: Internet Relay unreachable", 2000)
            return false
        }
        if (IsSet(ApplyRemoteOptimisticMute))
            ApplyRemoteOptimisticMute(cfg, state, nextMuted)
        return true
    }

    if (IsRemoteUsingBridgeChannel(cfg, state)) {
        devId := (IsObject(cfg) && cfg.HasOwnProp("DeviceId") && cfg.DeviceId != "") ? EscapeJsonStr(cfg.DeviceId) : "win-default"
        cid := _NextRemoteBridgeCmdId(cfg, state)
        payload := '{"type":"toggle_mute","cmdId":"' cid '","deviceId":"' devId '","source":"clicker"}'
        if (!TrySendWsText(state.obsWs, payload)) {
            if (IsSet(ShowCaptureSafeMicroToast))
                ShowCaptureSafeMicroToast("PresenterSync Remote: Host Bridge disconnected", 2000)
            return false
        }
        if (IsSet(ApplyRemoteOptimisticMute))
            ApplyRemoteOptimisticMute(cfg, state, nextMuted)
        return true
    }

    if (!SendObsToggleInputMute(state.obsWs, cfg.TargetMicName, "RemoteClickerMute")) {
        if (IsSet(ShowCaptureSafeMicroToast))
            ShowCaptureSafeMicroToast("PresenterSync Remote: Not connected to OBS host", 2000)
        return false
    }
    if (IsSet(ApplyRemoteOptimisticMute))
        ApplyRemoteOptimisticMute(cfg, state, nextMuted)
    return true
}

EscapeJsonStr(str) {
    return JsonCodec.Escape(str)
}

UnescapeJsonStr(str) {
    return JsonCodec.Unescape(str)
}

ClearObsNetworkToolTip() {
    if (IsSet(HideCaptureSafeMicroToast))
        HideCaptureSafeMicroToast()
}

TrySendWsText(ws, payload) {
    if (!IsObject(ws))
        return false
    try {
        ws.sendText(payload)
        return true
    } catch {
        return false
    }
}

SendObsRequest(ws, requestType, requestId, requestDataJson := "") {
    dataPart := (requestDataJson != "") ? (',"requestData":' requestDataJson) : ""
    payload := '{"op":6,"d":{"requestType":"' EscapeJsonStr(requestType) '","requestId":"' EscapeJsonStr(requestId) '"' dataPart '}}'
    return TrySendWsText(ws, payload)
}

SendObsToggleInputMute(ws, micName, requestId := "HostClickerMute") {
    escMic := EscapeJsonStr(micName)
    return SendObsRequest(ws, "ToggleInputMute", requestId, '{"inputName":"' escMic '"}')
}

SendObsSetInputMute(ws, micName, muted, requestId := "ZoomSyncObsMute") {
    escMic := EscapeJsonStr(micName)
    mutedStr := muted ? "true" : "false"
    return SendObsRequest(ws, "SetInputMute", requestId, '{"inputName":"' escMic '","inputMuted":' mutedStr '}')
}

GetAllMutedAudioSources(cfg) {
    sources := []
    seen := Map()
    if (!IsObject(cfg))
        return sources
    primary := cfg.HasOwnProp("targetMicName") ? Trim(String(cfg.targetMicName))
        : (cfg.HasOwnProp("TargetMicName") ? Trim(String(cfg.TargetMicName)) : "")
    if (primary != "") {
        sources.Push(primary)
        seen[StrLower(primary)] := true
    }
    if (cfg.HasOwnProp("SecondaryAudioSources") && Trim(String(cfg.SecondaryAudioSources)) != "") {
        for _, rawItem in StrSplit(String(cfg.SecondaryAudioSources), [",", ";"]) {
            item := Trim(rawItem)
            if (item != "" && !seen.Has(StrLower(item))) {
                seen[StrLower(item)] := true
                sources.Push(item)
            }
        }
    }
    return sources
}

SendObsSetInputMuteGroup(cfg, ws, muted, requestId := "ZoomSyncObsMute") {
    sources := GetAllMutedAudioSources(cfg)
    if (sources.Length == 0)
        return false
    anySent := false
    for idx, srcName in sources {
        reqId := (idx == 1) ? requestId : (requestId "_" idx)
        if (SendObsSetInputMute(ws, srcName, muted, reqId))
            anySent := true
    }
    return anySent
}

SendObsToggleInputMuteGroup(cfg, state, ws, requestId := "HostClickerMute") {
    sources := GetAllMutedAudioSources(cfg)
    if (sources.Length == 0)
        return false
    if (sources.Length == 1)
        return SendObsToggleInputMute(ws, sources[1], requestId)
    targetMuted := (IsObject(state) && state.HasOwnProp("isMuted")) ? !state.isMuted : true
    return SendObsSetInputMuteGroup(cfg, ws, targetMuted, requestId)
}

SendObsBroadcastCloseRemote(ws, requestId := "ManualCloseRemote") {
    return SendObsRequest(ws, "BroadcastCustomEvent", requestId, '{"eventData":{"source":"PresenterSync","command":"CloseRemote"}}')
}

; Defer WebSocket shutdown past WinHTTP's synchronous read-callback frame so
; context buffers remain valid until WINHTTP_STATUS_READ_WRITE_COMPLETE exits.
SafeCloseWebSocketDeferred(ws, delayMs := 60) {
    if (!IsObject(ws))
        return
    SetTimer(() => _TryShutdownWsDeferred(ws), -Max(15, Integer(delayMs)))
}

_TryShutdownWsDeferred(ws) {
    if (IsObject(ws))
        try ws.shutdown()
}

GenerateInternetPairingCode() {
    chars := "23456789ABCDEFGHJKLMNPQRSTUVWXYZ"
    charCount := StrLen(chars)
    p1 := "", p2 := ""
    rnd := IsSet(GenerateRandomBytes) ? GenerateRandomBytes(8) : ""
    Loop 4 {
        b1 := IsObject(rnd) ? NumGet(rnd, A_Index - 1, "UChar") : Random(0, 255)
        b2 := IsObject(rnd) ? NumGet(rnd, A_Index + 3, "UChar") : Random(0, 255)
        p1 .= SubStr(chars, Mod(b1, charCount) + 1, 1)
        p2 .= SubStr(chars, Mod(b2, charCount) + 1, 1)
    }
    return "PS-" p1 "-" p2
}

NormalizeRelayBaseUrl(rawUrl := "") {
    clean := Trim(String(rawUrl))
    if (clean = "")
        return "https://ntfy.sh"
    if (RegExMatch(clean, "i)^wss://(.+)$", &m))
        clean := "https://" m[1]
    else if (RegExMatch(clean, "i)^ws://(.+)$", &m))
        clean := "http://" m[1]
    else if (!RegExMatch(clean, "i)^https?://"))
        clean := "https://" clean
    clean := RTrim(clean, "/")
    if (RegExMatch(clean, "[\s`r`n`t]") || !RegExMatch(clean, "i)^https?://[^\s/?#]+"))
        return "https://ntfy.sh"
    return clean
}

BuildRelayWsUrl(baseUrl, topic) {
    cleanTopic := Trim(String(topic), " /`t`r`n")
    if (cleanTopic = "")
        return ""
    httpBase := NormalizeRelayBaseUrl(baseUrl)
    if (RegExMatch(httpBase, "i)^https://(.+)$", &m))
        wsBase := "wss://" m[1]
    else if (RegExMatch(httpBase, "i)^http://(.+)$", &m))
        wsBase := "ws://" m[1]
    else
        wsBase := "wss://ntfy.sh"
    return wsBase "/" cleanTopic "/ws"
}

GetEffectiveRelayBaseUrl(cfg) {
    raw := (IsObject(cfg) && cfg.HasOwnProp("RelayBaseUrl")) ? cfg.RelayBaseUrl : ""
    return NormalizeRelayBaseUrl(raw)
}

_GetRelayPassword(cfg) {
    if (!IsObject(cfg))
        return ""
    if (cfg.HasOwnProp("obsPassword"))
        return String(cfg.obsPassword)
    if (cfg.HasOwnProp("ObsPassword"))
        return String(cfg.ObsPassword)
    return ""
}

ShouldUseRelayEncryption(cfg, state := "") {
    if (IsObject(cfg) && cfg.HasOwnProp("EnableRelayEncryption") && !cfg.EnableRelayEncryption)
        return false
    if (IsObject(state) && state.HasOwnProp("_relayPeerLegacy") && state._relayPeerLegacy)
        return false
    return IsSet(EncryptRelayPayload)
}

_NextRelaySequence(state := "") {
    static fallbackSeq := 0
    if (IsObject(state)) {
        if (!state.HasOwnProp("_relayOutSeq") || !IsInteger(state._relayOutSeq))
            state._relayOutSeq := 0
        state._relayOutSeq += 1
        return state._relayOutSeq
    }
    fallbackSeq += 1
    return fallbackSeq
}

_GetRelaySessionId(state := "") {
    static fallbackSid := ""
    if (IsObject(state)) {
        if (!state.HasOwnProp("_relaySessionId") || state._relaySessionId = "")
            state._relaySessionId := IsSet(GenerateRelaySessionId) ? GenerateRelaySessionId() : Format("{:08x}", Random(1, 0x7FFFFFFF))
        return state._relaySessionId
    }
    if (fallbackSid = "")
        fallbackSid := IsSet(GenerateRelaySessionId) ? GenerateRelaySessionId() : Format("{:08x}", Random(1, 0x7FFFFFFF))
    return fallbackSid
}

_GetHostSceneListForRelay(state) {
    out := []
    if (!IsObject(state))
        return out
    srcList := ""
    if (state.HasOwnProp("sceneList") && IsObject(state.sceneList))
        srcList := state.sceneList
    else if (state.HasOwnProp("scenes") && IsObject(state.scenes))
        srcList := state.scenes
    if (!IsObject(srcList))
        return out
    for _, sc in srcList {
        s := Trim(String(sc))
        if (s != "") {
            out.Push(s)
            if (out.Length >= 24)
                break
        }
    }
    return out
}

_BuildLegacyDirStatePayload(state) {
    standby := (IsObject(state) && state.HasOwnProp("isStandby") && state.isStandby) ? "1" : "0"
    recSt := (IsObject(state) && state.HasOwnProp("recState") && IsInteger(state.recState)) ? Integer(state.recState) : 0
    tSt := (IsObject(state) && state.HasOwnProp("timerState") && state.timerState != "") ? String(state.timerState) : "stopped"
    tRem := (IsObject(state) && state.HasOwnProp("timerRemainingSec") && IsInteger(state.timerRemainingSec)) ? Integer(state.timerRemainingSec) : 600
    tPre := (IsObject(state) && state.HasOwnProp("timerPresetSec") && IsInteger(state.timerPresetSec)) ? Max(60, Integer(state.timerPresetSec)) : 600
    stTmrState := (tSt = "stopped") ? "idle" : tSt
    stTmrRemMs := tRem * 1000
    stTmrDurMs := tPre * 1000
    stTmrUpdMs := (IsObject(state) && state.HasOwnProp("stageTimerUpdatedEpochMs") && IsInteger(state.stageTimerUpdatedEpochMs)) ? Integer(state.stageTimerUpdatedEpochMs) : 0
    stTmrLbl := (IsObject(state) && state.HasOwnProp("stageTimerLabel")) ? String(state.stageTimerLabel) : ""
    stTmrShowOt := (!IsObject(state) || !state.HasOwnProp("stageTimerShowOvertime") || state.stageTimerShowOvertime) ? true : false
    scene := (IsObject(state) && state.HasOwnProp("currentSceneName") && state.currentSceneName != "") ? StrReplace(StrReplace(String(state.currentSceneName), "|", "/"), ";", ",") : "Scene"
    recSec := (IsObject(state) && state.HasOwnProp("recElapsedSec") && IsInteger(state.recElapsedSec)) ? Max(0, Integer(state.recElapsedSec))
        : ((IsObject(state) && state.HasOwnProp("recSeconds") && IsInteger(state.recSeconds)) ? Max(0, Integer(state.recSeconds)) : 0)
    streamDrop := (IsObject(state) && ((state.HasOwnProp("streamDropWarn") && state.streamDropWarn) || (state.HasOwnProp("streamState") && state.streamState == 2))) ? "1" : "0"
    voiceMuted := (IsObject(state) && state.HasOwnProp("voiceWhileMuted") && state.voiceWhileMuted) ? "1" : "0"
    scenesCsv := ""
    for idx, scName in _GetHostSceneListForRelay(state) {
        cleanSc := StrReplace(StrReplace(StrReplace(scName, "|", "/"), ";", " "), ",", " ")
        scenesCsv .= (idx > 1 ? "," : "") cleanSc
    }
    return standby ";" recSt ";" tSt ";" tRem ";" tPre ";" scene ";" recSec ";" streamDrop ";" voiceMuted ";" scenesCsv
}

ParseDirStatePayload(dataStr, fallbackState := "") {
    dParts := StrSplit(String(dataStr), ";")
    if (dParts.Length < 5)
        return ""
    fbRecSt := (IsObject(fallbackState) && fallbackState.HasOwnProp("recState")) ? Integer(fallbackState.recState) : 0
    fbRecSec := (IsObject(fallbackState) && fallbackState.HasOwnProp("recSeconds")) ? Integer(fallbackState.recSeconds) : 0
    fbDrop := (IsObject(fallbackState) && fallbackState.HasOwnProp("streamDropWarn")) ? !!fallbackState.streamDropWarn : false
    fbVoice := (IsObject(fallbackState) && fallbackState.HasOwnProp("voiceWhileMuted")) ? !!fallbackState.voiceWhileMuted : false
    fbRem := (IsObject(fallbackState) && fallbackState.HasOwnProp("timerRemainingSec")) ? Integer(fallbackState.timerRemainingSec) : 600
    fbPre := (IsObject(fallbackState) && fallbackState.HasOwnProp("timerPresetSec")) ? Integer(fallbackState.timerPresetSec) : 600
    fbScene := (IsObject(fallbackState) && fallbackState.HasOwnProp("activeScene")) ? String(fallbackState.activeScene) : "Scene"

    scenesArr := []
    if (dParts.Length >= 10 && Trim(dParts[10]) != "") {
        for _, scItem in StrSplit(dParts[10], ",") {
            scTrim := Trim(scItem)
            if (scTrim != "")
                scenesArr.Push(scTrim)
        }
    }
    return {
        isStandby: (dParts[1] = "1" || StrLower(dParts[1]) = "true"),
        recState: IsInteger(dParts[2]) ? Integer(dParts[2]) : fbRecSt,
        timerState: (dParts[3] != "" ? dParts[3] : "stopped"),
        timerRemainingSec: IsInteger(dParts[4]) ? Integer(dParts[4]) : fbRem,
        timerPresetSec: IsInteger(dParts[5]) ? Max(60, Integer(dParts[5])) : fbPre,
        activeScene: (dParts.Length >= 6 && dParts[6] != "") ? dParts[6] : fbScene,
        recSeconds: (dParts.Length >= 7 && IsInteger(dParts[7])) ? Max(0, Integer(dParts[7])) : fbRecSec,
        streamDropWarn: (dParts.Length >= 8) ? (dParts[8] = "1" || StrLower(dParts[8]) = "true") : fbDrop,
        voiceWhileMuted: (dParts.Length >= 9) ? (dParts[9] = "1" || StrLower(dParts[9]) = "true") : fbVoice,
        scenes: scenesArr
    }
}

FormatRelayStatePayload(cfg, state, cmd := "state", seq := 0, ts := 0, sid := "") {
    pairCode := StrUpper(Trim((IsObject(cfg) && cfg.HasOwnProp("InternetPairingCode")) ? cfg.InternetPairingCode : ""))
    auth := GetInternetRelayAuthToken(pairCode, _GetRelayPassword(cfg))
    isMuted := (IsObject(state) && state.HasOwnProp("isMuted") && state.isMuted) ? true : false
    isStandby := (IsObject(state) && state.HasOwnProp("isStandby") && state.isStandby) ? true : false
    recSt := (IsObject(state) && state.HasOwnProp("recState") && IsInteger(state.recState)) ? Integer(state.recState) : 0
    recSec := (IsObject(state) && state.HasOwnProp("recElapsedSec") && IsInteger(state.recElapsedSec)) ? Max(0, Integer(state.recElapsedSec))
        : ((IsObject(state) && state.HasOwnProp("recSeconds") && IsInteger(state.recSeconds)) ? Max(0, Integer(state.recSeconds)) : 0)
    streamDrop := (IsObject(state) && ((state.HasOwnProp("streamDropWarn") && state.streamDropWarn) || (state.HasOwnProp("streamState") && state.streamState == 2))) ? true : false
    voiceMuted := (IsObject(state) && state.HasOwnProp("voiceWhileMuted") && state.voiceWhileMuted) ? true : false
    osDrift := (IsObject(state) && state.HasOwnProp("osMicMutedDrift") && state.osMicMutedDrift) ? true : false
    lowDiskLvl := (IsObject(state) && state.HasOwnProp("lowDiskWarnLevel") && IsInteger(state.lowDiskWarnLevel)) ? Integer(state.lowDiskWarnLevel) : 0
    lowDiskMb := (IsObject(state) && state.HasOwnProp("lowDiskMb") && IsInteger(state.lowDiskMb)) ? Integer(state.lowDiskMb) : -1
    deadMic := (IsObject(state) && state.HasOwnProp("deadMicWarn") && state.deadMicWarn) ? true : false
    micNoSigSt := (IsObject(state) && state.HasOwnProp("micNoSignalState") && state.micNoSignalState != "") ? String(state.micNoSignalState) : (deadMic ? "no_signal" : "ok")
    clipWarn := (IsObject(state) && state.HasOwnProp("audioClippingWarn") && state.audioClippingWarn) ? true : false
    recRemSt := (IsObject(state) && state.HasOwnProp("recReminderState") && state.recReminderState != "") ? String(state.recReminderState) : "none"
    micNoSigSince := (IsObject(state) && state.HasOwnProp("micNoSignalSinceMs") && IsInteger(state.micNoSignalSinceMs)) ? Max(0, Integer(state.micNoSignalSinceMs)) : 0
    sIdx := (IsObject(state) && state.HasOwnProp("slideIndex") && IsInteger(state.slideIndex)) ? Max(0, Integer(state.slideIndex)) : 0
    sTot := (IsObject(state) && state.HasOwnProp("slideTotal") && IsInteger(state.slideTotal)) ? Max(0, Integer(state.slideTotal)) : 0
    sTitle := (IsObject(state) && state.HasOwnProp("slideTitle")) ? SubStr(Trim(String(state.slideTitle)), 1, 120) : ""
    tSt := (IsObject(state) && state.HasOwnProp("timerState") && state.timerState != "") ? String(state.timerState) : "stopped"
    tRem := (IsObject(state) && state.HasOwnProp("timerRemainingSec") && IsInteger(state.timerRemainingSec)) ? Integer(state.timerRemainingSec) : 600
    tPre := (IsObject(state) && state.HasOwnProp("timerPresetSec") && IsInteger(state.timerPresetSec)) ? Max(60, Integer(state.timerPresetSec)) : 600
    stTmrState := (tSt = "stopped") ? "idle" : tSt
    stTmrRemMs := tRem * 1000
    stTmrDurMs := tPre * 1000
    stTmrUpdMs := (IsObject(state) && state.HasOwnProp("stageTimerUpdatedEpochMs") && IsInteger(state.stageTimerUpdatedEpochMs)) ? Integer(state.stageTimerUpdatedEpochMs) : 0
    stTmrLbl := (IsObject(state) && state.HasOwnProp("stageTimerLabel")) ? String(state.stageTimerLabel) : ""
    stTmrShowOt := (!IsObject(state) || !state.HasOwnProp("stageTimerShowOvertime") || state.stageTimerShowOvertime) ? true : false
    activeScene := (IsObject(state) && state.HasOwnProp("currentSceneName") && state.currentSceneName != "") ? String(state.currentSceneName) : "Scene"
    obsRecSt := (IsObject(state) && state.HasOwnProp("obsRecState") && IsInteger(state.obsRecState)) ? Integer(state.obsRecState) : 0
    confRecSt := (IsObject(state) && state.HasOwnProp("confRecState") && IsInteger(state.confRecState)) ? Integer(state.confRecState) : 0
    recSrcTag := (IsObject(state) && state.HasOwnProp("recSourceTag")) ? String(state.recSourceTag) : ""
    unreadCnt := (IsObject(state) && state.HasOwnProp("unreadChatCount") && IsInteger(state.unreadChatCount)) ? Max(0, Integer(state.unreadChatCount)) : 0
    frzSt := (IsObject(state) && state.HasOwnProp("sceneFreezeState") && state.sceneFreezeState != "") ? String(state.sceneFreezeState) : "ok"
    frzSrc := (IsObject(state) && state.HasOwnProp("sceneFreezeSource")) ? String(state.sceneFreezeSource) : ""
    frzRsn := (IsObject(state) && state.HasOwnProp("sceneFreezeReason")) ? String(state.sceneFreezeReason) : ""
    frzSince := (IsObject(state) && state.HasOwnProp("sceneFreezeSinceMs") && IsInteger(state.sceneFreezeSinceMs)) ? Max(0, Integer(state.sceneFreezeSinceMs)) : 0
    ffAvail := (IsObject(state) && state.HasOwnProp("freezeFilterAvailable") && state.freezeFilterAvailable) ? true : false
    ffEn := (IsObject(state) && state.HasOwnProp("freezeFilterEnabled") && state.freezeFilterEnabled) ? true : false
    ffSrc := (IsObject(state) && state.HasOwnProp("freezeFilterSource")) ? String(state.freezeFilterSource) : ""
    ffName := (IsObject(state) && state.HasOwnProp("freezeFilterName")) ? String(state.freezeFilterName) : ""
    pfSum := IsSet(BuildPreFlightSummary) ? BuildPreFlightSummary(cfg, state) : { overall: "ready", issueCount: 0, topIssue: "" }
    ddEn := (IsSet(DualDeckSync) && DualDeckSync.IsEnabled(cfg)) ? true : false
    ddMode := IsSet(DualDeckSync) ? DualDeckSync.NormalizeMode(IsObject(cfg) && cfg.HasOwnProp("DualDeckMode") ? cfg.DualDeckMode : "Off") : "Off"
    ddLinked := (!IsSet(DualDeckSync) || DualDeckSync.IsLinked(cfg)) ? true : false
    ddLblA := IsSet(DualDeckSync) ? DualDeckSync.GetLabel(cfg, "A") : "Deck A"
    ddLblB := IsSet(DualDeckSync) ? DualDeckSync.GetLabel(cfg, "B") : "Deck B"
    ddSlA := (IsObject(state) && state.HasOwnProp("dualDeckSlideA") && IsInteger(state.dualDeckSlideA)) ? Max(0, Integer(state.dualDeckSlideA)) : 0
    ddSlB := (IsObject(state) && state.HasOwnProp("dualDeckSlideB") && IsInteger(state.dualDeckSlideB)) ? Max(0, Integer(state.dualDeckSlideB)) : 0

    sceneList := _GetHostSceneListForRelay(state)
    studioAct := (IsObject(state) && state.HasOwnProp("studioModeActive") && state.studioModeActive) ? true : false
    prevSc := (IsObject(state) && state.HasOwnProp("previewSceneName")) ? String(state.previewSceneName) : ""
    strmSt := (IsObject(state) && state.HasOwnProp("streamState") && IsInteger(state.streamState)) ? Integer(state.streamState) : 0
    vcamAct := (IsObject(state) && state.HasOwnProp("vcamActive") && state.vcamActive) ? true : false
    dataStr := (cmd = "state" || cmd = "state_snapshot") ? (isMuted ? "1" : "0") : ""
    seqNum := (seq > 0) ? Integer(seq) : _NextRelaySequence(state)
    tsNum := (ts > 0) ? Integer(ts) : (IsSet(GetCurrentUnixEpochSec) ? GetCurrentUnixEpochSec() : A_TickCount)
    sidStr := (sid != "") ? String(sid) : _GetRelaySessionId(state)

    buildJson(scArr, titleStr) {
        scJson := "["
        for idx, scName in scArr
            scJson .= (idx > 1 ? "," : "") '"' EscapeJsonStr(scName) '"'
        scJson .= "]"
        return '{"v":2,"src":"host","cmd":"' EscapeJsonStr(cmd) '","data":"' EscapeJsonStr(dataStr) '","seq":' seqNum ',"ts":' tsNum ',"sid":"' EscapeJsonStr(sidStr) '","auth":"' EscapeJsonStr(auth) '","appVersion":"' EscapeJsonStr(IsSet(UIConstants) ? UIConstants.APP_VERSION : "") '"'
            . ',"isMuted":' (isMuted ? "true" : "false")
            . ',"isStandby":' (isStandby ? "true" : "false")
            . ',"studioModeActive":' (studioAct ? "true" : "false")
            . ',"previewSceneName":"' EscapeJsonStr(prevSc) '"'
            . ',"streamState":' strmSt
            . ',"vcamActive":' (vcamAct ? "true" : "false")
            . ',"recState":' recSt
            . ',"obsRecState":' obsRecSt
            . ',"confRecState":' confRecSt
            . ',"recSourceTag":"' EscapeJsonStr(recSrcTag) '"'
            . ',"recSeconds":' recSec
            . ',"unreadChatCount":' unreadCnt
            . ',"streamDropWarn":' (streamDrop ? "true" : "false")
            . ',"voiceWhileMuted":' (voiceMuted ? "true" : "false")
            . ',"osMicMutedDrift":' (osDrift ? "true" : "false")
            . ',"lowDiskWarnLevel":' lowDiskLvl
            . ',"lowDiskMb":' lowDiskMb
            . ',"deadMicWarn":' (deadMic ? "true" : "false")
            . ',"micNoSignalState":"' EscapeJsonStr(micNoSigSt) '"'
            . ',"micNoSignalSinceMs":' micNoSigSince
            . ',"audioClippingWarn":' (clipWarn ? "true" : "false")
            . ',"recReminderState":"' EscapeJsonStr(recRemSt) '"'
            . ',"slideIndex":' sIdx
            . ',"slideTotal":' sTot
            . ',"slideTitle":"' EscapeJsonStr(titleStr) '"'
            . ',"dualDeckEnabled":' (ddEn ? "true" : "false")
            . ',"dualDeckMode":"' EscapeJsonStr(ddMode) '"'
            . ',"dualDeckLinked":' (ddLinked ? "true" : "false")
            . ',"dualDeckLabelA":"' EscapeJsonStr(ddLblA) '"'
            . ',"dualDeckLabelB":"' EscapeJsonStr(ddLblB) '"'
            . ',"dualDeckSlideA":' ddSlA
            . ',"dualDeckSlideB":' ddSlB
            . ',"timerState":"' EscapeJsonStr(tSt) '"'
            . ',"timerRemainingSec":' tRem
            . ',"timerPresetSec":' tPre
            . ',"stageTimerState":"' EscapeJsonStr(stTmrState) '"'
            . ',"stageTimerRemainingMs":' stTmrRemMs
            . ',"stageTimerDurationMs":' stTmrDurMs
            . ',"stageTimerUpdatedEpochMs":' stTmrUpdMs
            . ',"stageTimerLabel":"' EscapeJsonStr(stTmrLbl) '"'
            . ',"stageTimerShowOvertime":' (stTmrShowOt ? "true" : "false")
            . ',"sceneFreezeState":"' EscapeJsonStr(frzSt) '"'
            . ',"sceneFreezeSource":"' EscapeJsonStr(frzSrc) '"'
            . ',"sceneFreezeReason":"' EscapeJsonStr(frzRsn) '"'
            . ',"sceneFreezeSinceMs":' frzSince
            . ',"freezeFilterAvailable":' (ffAvail ? "true" : "false")
            . ',"freezeFilterEnabled":' (ffEn ? "true" : "false")
            . ',"freezeFilterSource":"' EscapeJsonStr(ffSrc) '"'
            . ',"freezeFilterName":"' EscapeJsonStr(ffName) '"'
            . ',"preflightSummary":{"overall":"' EscapeJsonStr(pfSum.overall) '","issueCount":' Integer(pfSum.issueCount) ',"topIssue":"' EscapeJsonStr(pfSum.topIssue) '"}'
            . ',"activeScene":"' EscapeJsonStr(activeScene) '"'
            . ',"scenes":' scJson '}'
    }

    outJson := buildJson(sceneList, sTitle)
    if (StrLen(outJson) > 2500) {
        sTitle := SubStr(sTitle, 1, 48)
        while (sceneList.Length > 12 && StrLen(buildJson(sceneList, sTitle)) > 2500)
            sceneList.Pop()
        outJson := buildJson(sceneList, sTitle)
    }
    return outJson
}

_RelayNormalizePairingCode(raw) {
    return RegExReplace(StrUpper(Trim(String(raw))), "[^A-Z0-9]", "")
}

GetRelayBootstrapSecret(sessionCode) {
    clean := _RelayNormalizePairingCode(sessionCode)
    if (clean = "")
        return ""
    return "PSBOOTSTRAP:" clean
}

GetRelayBootstrapReplySecret(bootSecret, reqNonce, sharedHashB64) {
    if (bootSecret = "" || reqNonce = "" || sharedHashB64 = "")
        return ""
    return "PSBOOTREPLY:" String(bootSecret) ":" String(reqNonce) ":" String(sharedHashB64)
}

FormatRelayPairBootstrapPacket(pairingCode, sessionCode, deviceId := "", deviceName := "", platform := "Remote", state := "", ivOverride := "", reqNonce := "", ephPub := "") {
    cleanPair := StrUpper(Trim(String(pairingCode)))
    bootSecret := GetRelayBootstrapSecret(sessionCode)
    if (cleanPair = "" || bootSecret = "")
        return ""
    normSess := _RelayNormalizePairingCode(sessionCode)
    useNonce := (Trim(String(reqNonce)) != "") ? Trim(String(reqNonce)) : (IsSet(GenerateRandomHex) ? GenerateRandomHex(16) : Format("{:08x}{:08x}", Random(1, 0x7FFFFFFF), A_TickCount))
    auth := GetInternetRelayAuthToken(cleanPair, bootSecret)
    seqNum := _NextRelaySequence(state)
    tsNum := IsSet(GetCurrentUnixEpochSec) ? GetCurrentUnixEpochSec() : A_TickCount
    sidStr := _GetRelaySessionId(state)
    plainJson := '{"v":1,"src":"remote","cmd":"pair_bootstrap","data":"1"'
        . ',"seq":' seqNum ',"ts":' tsNum ',"sid":"' EscapeJsonStr(sidStr) '","auth":"' EscapeJsonStr(auth) '"'
        . ',"code":"' EscapeJsonStr(normSess) '"'
        . ',"deviceId":"' EscapeJsonStr(String(deviceId)) '"'
        . ',"deviceName":"' EscapeJsonStr(String(deviceName)) '"'
        . ',"platform":"' EscapeJsonStr(String(platform)) '"'
        . ',"reqNonce":"' EscapeJsonStr(useNonce) '"'
        . ',"ephPub":"' EscapeJsonStr(Trim(String(ephPub))) '"}'
    return EncryptRelayPayload(plainJson, cleanPair, bootSecret, ivOverride, 2)
}

_RelayExtractJsonObject(jsonStr, key) {
    s := String(jsonStr)
    if (!RegExMatch(s, '"' key '"\s*:\s*\{', &mStart))
        return ""
    braceIdx := mStart.Pos + mStart.Len - 1
    len := StrLen(s)
    depth := 0
    inStr := false
    escaped := false
    pos := braceIdx
    while (pos <= len) {
        ch := SubStr(s, pos, 1)
        if (escaped) {
            escaped := false
        } else if (inStr) {
            if (ch = "\")
                escaped := true
            else if (ch = '"')
                inStr := false
        } else {
            if (ch = '"')
                inStr := true
            else if (ch = "{")
                depth += 1
            else if (ch = "}") {
                depth -= 1
                if (depth == 0)
                    return SubStr(s, braceIdx, pos - braceIdx + 1)
            }
        }
        pos += 1
    }
    return ""
}

FormatRelayPairBootstrapReply(cfg, state, reqPkt, bridgeOverride := "", ivOverride := "", &wasDenied := false, innerIvOverride := "") {
    global g_HostCompanionBridge
    wasDenied := false
    pairCode := (IsObject(cfg) && cfg.HasOwnProp("InternetPairingCode")) ? StrUpper(Trim(String(cfg.InternetPairingCode))) : ""
    sessCode := (IsObject(cfg) && cfg.HasOwnProp("SessionPairingCode")) ? String(cfg.SessionPairingCode) : ""
    normSess := _RelayNormalizePairingCode(sessCode)
    bootSecret := GetRelayBootstrapSecret(normSess)
    if (pairCode = "" || bootSecret = "") {
        wasDenied := true
        return ""
    }
    auth := GetInternetRelayAuthToken(pairCode, bootSecret)
    seqNum := _NextRelaySequence(state)
    tsNum := IsSet(GetCurrentUnixEpochSec) ? GetCurrentUnixEpochSec() : A_TickCount
    sidStr := _GetRelaySessionId(state)

    devId := (IsObject(reqPkt) && reqPkt.HasOwnProp("deviceId")) ? Trim(String(reqPkt.deviceId)) : ""
    devName := (IsObject(reqPkt) && reqPkt.HasOwnProp("deviceName")) ? Trim(String(reqPkt.deviceName)) : ""
    plat := (IsObject(reqPkt) && reqPkt.HasOwnProp("platform") && Trim(String(reqPkt.platform)) != "") ? Trim(String(reqPkt.platform)) : "Android"
    reqNonce := (IsObject(reqPkt) && reqPkt.HasOwnProp("reqNonce")) ? Trim(String(reqPkt.reqNonce)) : ""
    peerEphPub := (IsObject(reqPkt) && reqPkt.HasOwnProp("ephPub")) ? Trim(String(reqPkt.ephPub)) : ""
    if (reqNonce = "" || peerEphPub = "" || !IsSet(EcdhP256GenerateKeyPair)) {
        wasDenied := true
        return ""
    }

    hostPubB64 := ""
    sharedHashB64 := ""
    hostKp := ""
    try {
        hostKp := EcdhP256GenerateKeyPair()
        if (IsObject(hostKp) && hostKp.pubB64 != "") {
            sharedHashB64 := EcdhP256DeriveSharedSha256B64(hostKp, peerEphPub)
            hostPubB64 := hostKp.pubB64
        }
    } finally {
        if (IsObject(hostKp))
            try hostKp.Free()
    }
    replySecret := GetRelayBootstrapReplySecret(bootSecret, reqNonce, sharedHashB64)
    if (hostPubB64 = "" || replySecret = "") {
        wasDenied := true
        return ""
    }
    replyAuth := GetInternetRelayAuthToken(pairCode, replySecret)

    wsAllowed := (IsObject(cfg) && (!cfg.HasOwnProp("EnableWS") || cfg.EnableWS))
    bridgeObj := IsObject(bridgeOverride) ? bridgeOverride
        : ((IsObject(state) && state.HasOwnProp("_hostBridgeOverride") && IsObject(state._hostBridgeOverride)) ? state._hostBridgeOverride
        : ((IsSet(g_HostCompanionBridge) && IsObject(g_HostCompanionBridge)) ? g_HostCompanionBridge : ""))
    if (!IsObject(bridgeObj) || !bridgeObj.HasMethod("AuthorizeWanBootstrap")) {
        authz := { ok: false, reason: "bridge_unavailable", role: "Presenter", allowDirectObsFallback: false }
    } else if (devId = "") {
        authz := { ok: false, reason: "invalid_request", role: "Presenter", allowDirectObsFallback: false }
    } else {
        authz := bridgeObj.AuthorizeWanBootstrap(devId, devName, plat, normSess, cfg)
    }

    hostUuid := ""
    if (IsSet(EnsureHostUuid))
        try hostUuid := EnsureHostUuid(cfg)
    appVer := IsSet(UIConstants) ? String(UIConstants.APP_VERSION) : ""

    if (!authz.ok) {
        wasDenied := true
        innerDeny := '{"v":2,"src":"host","cmd":"pair_bootstrap_denied","data":"0"'
            . ',"seq":' seqNum ',"ts":' tsNum ',"sid":"' EscapeJsonStr(sidStr) '","auth":"' EscapeJsonStr(replyAuth) '"'
            . ',"targetDeviceId":"' EscapeJsonStr(devId) '"'
            . ',"reqNonce":"' EscapeJsonStr(reqNonce) '"'
            . ',"reason":"' EscapeJsonStr(authz.reason) '"'
            . ',"allowDirectObsFallback":false'
            . ',"hostUuid":"' EscapeJsonStr(hostUuid) '"'
            . ',"appVersion":"' EscapeJsonStr(appVer) '"}'
        sealedDeny := EncryptRelayPayload(innerDeny, pairCode, replySecret, innerIvOverride, 2)
        if (sealedDeny = "")
            return ""
        outerDeny := '{"v":2,"src":"host","cmd":"pair_bootstrap_reply","data":"0"'
            . ',"seq":' seqNum ',"ts":' tsNum ',"sid":"' EscapeJsonStr(sidStr) '","auth":"' EscapeJsonStr(auth) '"'
            . ',"targetDeviceId":"' EscapeJsonStr(devId) '"'
            . ',"reqNonce":"' EscapeJsonStr(reqNonce) '"'
            . ',"hostEphPub":"' EscapeJsonStr(hostPubB64) '"'
            . ',"sealed":"' EscapeJsonStr(sealedDeny) '"}'
        return EncryptRelayPayload(outerDeny, pairCode, bootSecret, ivOverride, 2)
    }

    allowFb := !!(wsAllowed && authz.allowDirectObsFallback && authz.role != "Tally-Only")
    obsPw := allowFb ? _GetRelayPassword(cfg) : ""
    obsPort := 4455
    if (IsObject(cfg)) {
        if (cfg.HasOwnProp("WSPort") && IsInteger(cfg.WSPort))
            obsPort := Integer(cfg.WSPort)
        else if (cfg.HasOwnProp("ObsPort") && IsInteger(cfg.ObsPort))
            obsPort := Integer(cfg.ObsPort)
        else if (cfg.HasOwnProp("HostPort") && IsInteger(cfg.HostPort))
            obsPort := Integer(cfg.HostPort)
    }
    micName := (IsObject(cfg) && cfg.HasOwnProp("targetMicName") && cfg.targetMicName != "") ? String(cfg.targetMicName) : "Mic/Aux"

    innerOk := '{"v":2,"src":"host","cmd":"pair_bootstrap_ok","data":"1"'
        . ',"seq":' seqNum ',"ts":' tsNum ',"sid":"' EscapeJsonStr(sidStr) '","auth":"' EscapeJsonStr(replyAuth) '"'
        . ',"targetDeviceId":"' EscapeJsonStr(devId) '"'
        . ',"reqNonce":"' EscapeJsonStr(reqNonce) '"'
        . ',"role":"' EscapeJsonStr(authz.role) '"'
        . ',"hostUuid":"' EscapeJsonStr(hostUuid) '"'
        . ',"appVersion":"' EscapeJsonStr(appVer) '"'
        . ',"allowDirectObsFallback":' (allowFb ? "true" : "false")
        . ',"obsFallback":{"port":' obsPort ',"targetMic":"' EscapeJsonStr(micName) '","password":"' EscapeJsonStr(obsPw) '","directObsAllowed":' (allowFb ? "true" : "false") '}}'
    sealedOk := EncryptRelayPayload(innerOk, pairCode, replySecret, innerIvOverride, 2)
    if (sealedOk = "") {
        wasDenied := true
        return ""
    }
    outerOk := '{"v":2,"src":"host","cmd":"pair_bootstrap_reply","data":"1"'
        . ',"seq":' seqNum ',"ts":' tsNum ',"sid":"' EscapeJsonStr(sidStr) '","auth":"' EscapeJsonStr(auth) '"'
        . ',"targetDeviceId":"' EscapeJsonStr(devId) '"'
        . ',"reqNonce":"' EscapeJsonStr(reqNonce) '"'
        . ',"hostEphPub":"' EscapeJsonStr(hostPubB64) '"'
        . ',"sealed":"' EscapeJsonStr(sealedOk) '"}'
    return EncryptRelayPayload(outerOk, pairCode, bootSecret, ivOverride, 2)
}

FormatEncryptedRelayPacket(src, cmd, data, pairingCode, password := "", state := "", ivOverride := "") {
    cleanCode := StrUpper(Trim(String(pairingCode)))
    auth := GetInternetRelayAuthToken(cleanCode, password)
    seqNum := _NextRelaySequence(state)
    tsNum := IsSet(GetCurrentUnixEpochSec) ? GetCurrentUnixEpochSec() : A_TickCount
    sidStr := _GetRelaySessionId(state)
    plainJson := '{"v":1,"src":"' EscapeJsonStr(src) '","cmd":"' EscapeJsonStr(cmd) '","data":"' EscapeJsonStr(data) '","seq":' seqNum ',"ts":' tsNum ',"sid":"' EscapeJsonStr(sidStr) '","auth":"' EscapeJsonStr(auth) '"}'
    return EncryptRelayPayload(plainJson, cleanCode, password, ivOverride)
}

BuildOutboundRelayPacket(cfg, state, src, cmd, data) {
    pairCode := (IsObject(cfg) && cfg.HasOwnProp("InternetPairingCode")) ? StrUpper(Trim(cfg.InternetPairingCode)) : ""
    pw := _GetRelayPassword(cfg)
    if (ShouldUseRelayEncryption(cfg, state)) {
        env := FormatEncryptedRelayPacket(src, cmd, data, pairCode, pw, state)
        if (env != "")
            return env
    }
    authTok := GetInternetRelayAuthToken(pairCode, pw)
    return FormatRelayPacket(src, cmd, data, authTok)
}

_RelayJsonExtractStr(jsonStr, key) {
    return JsonCodec.GetStr(jsonStr, key, "")
}

_RelayJsonExtractBool(jsonStr, key, defaultVal := false) {
    return JsonCodec.GetBool(jsonStr, key, defaultVal)
}

_RelayJsonExtractInt(jsonStr, key, defaultVal := 0) {
    return JsonCodec.GetInt(jsonStr, key, defaultVal)
}

_RelayJsonExtractStrArray(jsonStr, key) {
    return JsonCodec.GetStrArray(jsonStr, key)
}

ParseRelayEnvelope(rawMsg, pairingCode := "", password := "", replayGuard := "", allowLegacy := false, nowEpochSec := "") {
    msg := (Type(rawMsg) == "Buffer") ? StrGet(rawMsg, "UTF-8") : String(rawMsg)
    if ((InStr(msg, "PSGCM2|") || InStr(msg, "PSGCM1|")) && IsSet(DecryptRelayPayload)) {
        decOk := false
        plain := DecryptRelayPayload(msg, StrUpper(Trim(String(pairingCode))), password, &decOk)
        if (!decOk || plain = "")
            return { ok: false, encrypted: true, authError: true, replayRejected: false, clockSkewRejected: false, error: "decrypt_failed" }

        src := _RelayJsonExtractStr(plain, "src")
        cmd := _RelayJsonExtractStr(plain, "cmd")
        data := _RelayJsonExtractStr(plain, "data")
        auth := _RelayJsonExtractStr(plain, "auth")
        sid := _RelayJsonExtractStr(plain, "sid")
        seq := _RelayJsonExtractInt(plain, "seq", 0)
        ts := _RelayJsonExtractInt(plain, "ts", 0)

        if (src = "" || cmd = "")
            return { ok: false, encrypted: true, authError: true, replayRejected: false, clockSkewRejected: false, error: "malformed_json" }

        if (IsObject(replayGuard)) {
            senderKey := src (sid != "" ? (":" sid) : "")
            if (!replayGuard.Accept(senderKey, seq, ts, nowEpochSec)) {
                isSkew := (replayGuard.HasOwnProp("lastRejectReason") && replayGuard.lastRejectReason = "clock_skew")
                return { ok: false, encrypted: true, authError: false, replayRejected: !isSkew, clockSkewRejected: isSkew, error: (isSkew ? "clock_skew" : "replay_rejected"), src: src, cmd: cmd, seq: seq }
            }
        }

        hasTelemetry := (InStr(plain, '"recSeconds"') || InStr(plain, '"streamDropWarn"') || InStr(plain, '"voiceWhileMuted"') || InStr(plain, '"scenes"') || InStr(plain, '"activeScene"') || InStr(plain, '"osMicMutedDrift"') || InStr(plain, '"slideIndex"') || InStr(plain, '"unreadChatCount"') || InStr(plain, '"recSourceTag"') || InStr(plain, '"sceneFreezeState"') || InStr(plain, '"micNoSignalState"') || InStr(plain, '"audioClippingWarn"') || InStr(plain, '"recReminderState"') || InStr(plain, '"stageTimerState"') || InStr(plain, '"preflightSummary"') || InStr(plain, '"studioModeActive"') || InStr(plain, '"streamState"') || InStr(plain, '"dualDeckEnabled"'))
        hasMutedField := (InStr(plain, '"isMuted"') != 0)
        hasObsFb := (InStr(plain, '"obsFallback"') != 0)
        obsFbJson := hasObsFb ? _RelayExtractJsonObject(plain, "obsFallback") : ""
        pfJson := (InStr(plain, '"preflightSummary"') != 0) ? _RelayExtractJsonObject(plain, "preflightSummary") : ""
        return {
            ok: true,
            encrypted: true,
            authError: false,
            replayRejected: false,
            clockSkewRejected: false,
            src: src,
            cmd: cmd,
            data: data,
            auth: auth,
            seq: seq,
            ts: ts,
            sid: sid,
            appVersion: _RelayJsonExtractStr(plain, "appVersion"),
            deviceId: _RelayJsonExtractStr(plain, "deviceId"),
            deviceName: _RelayJsonExtractStr(plain, "deviceName"),
            platform: _RelayJsonExtractStr(plain, "platform"),
            bootstrapCode: _RelayJsonExtractStr(plain, "code"),
            bootstrapReason: _RelayJsonExtractStr(plain, "reason"),
            reqNonce: _RelayJsonExtractStr(plain, "reqNonce"),
            ephPub: _RelayJsonExtractStr(plain, "ephPub"),
            targetDeviceId: _RelayJsonExtractStr(plain, "targetDeviceId"),
            hostEphPub: _RelayJsonExtractStr(plain, "hostEphPub"),
            sealed: _RelayJsonExtractStr(plain, "sealed"),
            role: _RelayJsonExtractStr(plain, "role"),
            hostUuid: _RelayJsonExtractStr(plain, "hostUuid"),
            allowDirectObsFallback: _RelayJsonExtractBool(plain, "allowDirectObsFallback", false),
            hasObsFallback: hasObsFb,
            obsFallbackPort: (obsFbJson != "") ? _RelayJsonExtractInt(obsFbJson, "port", 4455) : 4455,
            obsFallbackTargetMic: (obsFbJson != "") ? _RelayJsonExtractStr(obsFbJson, "targetMic") : "",
            obsFallbackPassword: (obsFbJson != "") ? _RelayJsonExtractStr(obsFbJson, "password") : "",
            obsFallbackDirectAllowed: (obsFbJson != "") ? _RelayJsonExtractBool(obsFbJson, "directObsAllowed", false) : false,
            hasMutedField: hasMutedField,
            isMuted: hasMutedField ? _RelayJsonExtractBool(plain, "isMuted", false) : (data = "1" || StrLower(data) = "true"),
            hasTelemetry: hasTelemetry,
            isStandby: _RelayJsonExtractBool(plain, "isStandby", false),
            studioModeActive: _RelayJsonExtractBool(plain, "studioModeActive", false),
            previewSceneName: _RelayJsonExtractStr(plain, "previewSceneName"),
            streamState: _RelayJsonExtractInt(plain, "streamState", 0),
            vcamActive: _RelayJsonExtractBool(plain, "vcamActive", false),
            recState: _RelayJsonExtractInt(plain, "recState", 0),
            obsRecState: _RelayJsonExtractInt(plain, "obsRecState", 0),
            confRecState: _RelayJsonExtractInt(plain, "confRecState", 0),
            recSourceTag: _RelayJsonExtractStr(plain, "recSourceTag"),
            recSeconds: Max(0, _RelayJsonExtractInt(plain, "recSeconds", 0)),
            unreadChatCount: Max(0, _RelayJsonExtractInt(plain, "unreadChatCount", 0)),
            streamDropWarn: _RelayJsonExtractBool(plain, "streamDropWarn", false),
            voiceWhileMuted: _RelayJsonExtractBool(plain, "voiceWhileMuted", false),
            osMicMutedDrift: _RelayJsonExtractBool(plain, "osMicMutedDrift", false),
            lowDiskWarnLevel: _RelayJsonExtractInt(plain, "lowDiskWarnLevel", 0),
            lowDiskMb: _RelayJsonExtractInt(plain, "lowDiskMb", -1),
            deadMicWarn: _RelayJsonExtractBool(plain, "deadMicWarn", false),
            micNoSignalState: ((_mnss := _RelayJsonExtractStr(plain, "micNoSignalState")) != "" ? _mnss : (_RelayJsonExtractBool(plain, "deadMicWarn", false) ? "no_signal" : "ok")),
            audioClippingWarn: _RelayJsonExtractBool(plain, "audioClippingWarn", false),
            recReminderState: ((_rrs := _RelayJsonExtractStr(plain, "recReminderState")) != "" ? _rrs : "none"),
            micNoSignalSinceMs: Max(0, _RelayJsonExtractInt(plain, "micNoSignalSinceMs", 0)),
            slideIndex: Max(0, _RelayJsonExtractInt(plain, "slideIndex", 0)),
            slideTotal: Max(0, _RelayJsonExtractInt(plain, "slideTotal", 0)),
            slideTitle: _RelayJsonExtractStr(plain, "slideTitle"),
            dualDeckEnabled: _RelayJsonExtractBool(plain, "dualDeckEnabled", false),
            dualDeckMode: ((_ddm := _RelayJsonExtractStr(plain, "dualDeckMode")) != "" ? _ddm : "Off"),
            dualDeckLinked: _RelayJsonExtractBool(plain, "dualDeckLinked", true),
            dualDeckLabelA: ((_dda := _RelayJsonExtractStr(plain, "dualDeckLabelA")) != "" ? _dda : "Deck A"),
            dualDeckLabelB: ((_ddb := _RelayJsonExtractStr(plain, "dualDeckLabelB")) != "" ? _ddb : "Deck B"),
            dualDeckSlideA: Max(0, _RelayJsonExtractInt(plain, "dualDeckSlideA", 0)),
            dualDeckSlideB: Max(0, _RelayJsonExtractInt(plain, "dualDeckSlideB", 0)),
            timerState: _RelayJsonExtractStr(plain, "timerState"),
            timerRemainingSec: _RelayJsonExtractInt(plain, "timerRemainingSec", 600),
            timerPresetSec: Max(60, _RelayJsonExtractInt(plain, "timerPresetSec", 600)),
            stageTimerState: ((_sts := _RelayJsonExtractStr(plain, "stageTimerState")) != "" ? _sts : ((_ts := _RelayJsonExtractStr(plain, "timerState")) = "stopped" || _ts = "" ? "idle" : _ts)),
            stageTimerRemainingMs: _RelayJsonExtractInt(plain, "stageTimerRemainingMs", _RelayJsonExtractInt(plain, "timerRemainingSec", 600) * 1000),
            stageTimerDurationMs: _RelayJsonExtractInt(plain, "stageTimerDurationMs", Max(60, _RelayJsonExtractInt(plain, "timerPresetSec", 600)) * 1000),
            stageTimerUpdatedEpochMs: _RelayJsonExtractInt(plain, "stageTimerUpdatedEpochMs", 0),
            stageTimerLabel: _RelayJsonExtractStr(plain, "stageTimerLabel"),
            stageTimerShowOvertime: _RelayJsonExtractBool(plain, "stageTimerShowOvertime", true),
            activeScene: _RelayJsonExtractStr(plain, "activeScene"),
            scenes: _RelayJsonExtractStrArray(plain, "scenes"),
            sceneFreezeState: ((_sfs := _RelayJsonExtractStr(plain, "sceneFreezeState")) != "" ? _sfs : "ok"),
            sceneFreezeSource: _RelayJsonExtractStr(plain, "sceneFreezeSource"),
            sceneFreezeReason: _RelayJsonExtractStr(plain, "sceneFreezeReason"),
            sceneFreezeSinceMs: Max(0, _RelayJsonExtractInt(plain, "sceneFreezeSinceMs", 0)),
            freezeFilterAvailable: _RelayJsonExtractBool(plain, "freezeFilterAvailable", false),
            freezeFilterEnabled: _RelayJsonExtractBool(plain, "freezeFilterEnabled", false),
            freezeFilterSource: _RelayJsonExtractStr(plain, "freezeFilterSource"),
            freezeFilterName: _RelayJsonExtractStr(plain, "freezeFilterName"),
            preflightOverall: (pfJson != "" && (_pfo := _RelayJsonExtractStr(pfJson, "overall")) != "" ? _pfo : "ready"),
            preflightIssueCount: (pfJson != "") ? _RelayJsonExtractInt(pfJson, "issueCount", 0) : 0,
            preflightTopIssue: (pfJson != "") ? _RelayJsonExtractStr(pfJson, "topIssue") : ""
        }
    }

    if (!allowLegacy)
        return ""
    pkt := ParseRelayPacket(msg)
    if (!IsObject(pkt))
        return ""
    return {
        ok: true,
        encrypted: false,
        authError: false,
        replayRejected: false,
        clockSkewRejected: false,
        src: pkt.src,
        cmd: pkt.cmd,
        data: pkt.data,
        auth: pkt.auth,
        seq: 0,
        ts: 0,
        sid: "",
        appVersion: "",
        hasMutedField: (pkt.cmd = "state"),
        isMuted: (pkt.data = "1" || StrLower(pkt.data) = "true"),
        hasTelemetry: false,
        scenes: []
    }
}

GetInternetRelayTopic(pairingCode) {
    clean := StrUpper(Trim(pairingCode))
    if (clean = "")
        return ""
    hash := HashSHA256_Base64("PresenterSync_RelayTopic_v1|" clean)
    safe := RegExReplace(hash, "[^a-zA-Z0-9]", "")
    return "psync_" SubStr(safe, 1, 28)
}

GetInternetRelayAuthToken(pairingCode, password := "") {
    clean := StrUpper(Trim(pairingCode))
    hash := HashSHA256_Base64("PresenterSync_RelayAuth_v1|" clean "|" password)
    return RegExReplace(hash, "[^a-zA-Z0-9]", "")
}

FormatRelayPacket(src, cmd, data, authToken) {
    return "PSRELAY|" src "|" cmd "|" data "|" authToken
}

ParseRelayPacket(rawMsg) {
    msg := (Type(rawMsg) == "Buffer") ? StrGet(rawMsg, "UTF-8") : String(rawMsg)
    if RegExMatch(msg, 'PSRELAY\|([^|"]*)\|([^|"]*)\|([^|"]*)\|([^|"\r\n\s}]*)', &m) {
        return {src: m[1], cmd: m[2], data: m[3], auth: m[4]}
    }
    return ""
}

PublishInternetRelayPacket(topic, packetStr, relayBaseUrl := "https://ntfy.sh", mockTargetWs := "") {
    static activeRequests := []
    static lastHttpWarnTick := 0
    if (topic = "" || packetStr = "")
        return false
    if IsObject(mockTargetWs)
        return TrySendWsText(mockTargetWs, packetStr)
    ; Check any completed prior async requests for HTTP 429/413 rate-limit or payload warnings
    for _, prevWhr in activeRequests {
        try {
            if (prevWhr.WaitForResponse(0)) {
                stCode := Integer(prevWhr.Status)
                if ((stCode == 429 || stCode == 413) && (lastHttpWarnTick == 0 || (A_TickCount - lastHttpWarnTick) >= 30000)) {
                    lastHttpWarnTick := A_TickCount
                    if (IsSet(DiagnosticLogger))
                        try DiagnosticLogger.RecordBreadcrumb("Relay", "Http" stCode, "WAN Relay returned HTTP " stCode)
                    if (!IsSet(g_IsTestMode) || !g_IsTestMode)
                        try TrayTip(stCode == 429 ? "WAN Relay rate limited (HTTP 429) — slowing updates." : "WAN Relay message rejected (HTTP 413 too large).", "PresenterSync", 2)
                }
            }
        }
    }
    try {
        baseUrl := NormalizeRelayBaseUrl(relayBaseUrl)
        whr := ComObject("WinHttp.WinHttpRequest.5.1")
        try whr.SetTimeouts(5000, 5000, 8000, 8000)
        whr.Open("POST", baseUrl "/" topic, true)
        whr.SetRequestHeader("Cache-Control", "no-cache")
        whr.Send(packetStr)
        activeRequests.Push(whr)
        if (activeRequests.Length > 8)
            activeRequests.RemoveAt(1)
        return true
    } catch {
        return false
    }
}

BroadcastHostRelayDirectorState(cfg, state) {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    if (!ShouldEnableHostInternetRelay(cfg))
        return false
    pairCode := cfg.HasOwnProp("InternetPairingCode") ? StrUpper(Trim(cfg.InternetPairingCode)) : ""
    topic := GetInternetRelayTopic(pairCode)
    if (topic = "")
        return false
    pw := _GetRelayPassword(cfg)
    if (ShouldUseRelayEncryption(cfg, state)) {
        jsonPayload := FormatRelayStatePayload(cfg, state, "dir_state")
        pkt := EncryptRelayPayload(jsonPayload, pairCode, pw)
        if (pkt = "")
            return false
    } else {
        auth := GetInternetRelayAuthToken(pairCode, pw)
        pkt := FormatRelayPacket("host", "dir_state", _BuildLegacyDirStatePayload(state), auth)
    }
    mockWs := (state.HasOwnProp("relayMockWs") && IsObject(state.relayMockWs)) ? state.relayMockWs : ""
    return PublishInternetRelayPacket(topic, pkt, GetEffectiveRelayBaseUrl(cfg), mockWs)
}

BroadcastHostRelayMuteState(cfg, state) {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    HostBridgeBroadcastMuteState(cfg, state)
    if (!ShouldEnableHostInternetRelay(cfg))
        return false
    pairCode := cfg.HasOwnProp("InternetPairingCode") ? StrUpper(Trim(cfg.InternetPairingCode)) : ""
    topic := GetInternetRelayTopic(pairCode)
    if (topic = "")
        return false
    pw := _GetRelayPassword(cfg)
    if (ShouldUseRelayEncryption(cfg, state)) {
        jsonPayload := FormatRelayStatePayload(cfg, state, "state")
        pkt := EncryptRelayPayload(jsonPayload, pairCode, pw)
        if (pkt = "")
            return false
    } else {
        auth := GetInternetRelayAuthToken(pairCode, pw)
        pkt := FormatRelayPacket("host", "state", state.isMuted ? "1" : "0", auth)
    }
    mockWs := (state.HasOwnProp("relayMockWs") && IsObject(state.relayMockWs)) ? state.relayMockWs : ""
    return PublishInternetRelayPacket(topic, pkt, GetEffectiveRelayBaseUrl(cfg), mockWs)
}

UpdateHostInternetRelay(cfg, state) {
    if (!IsObject(cfg) || !IsObject(state))
        return
    if (state.HasOwnProp("relayTimerFn") && state.relayTimerFn)
        SetTimer state.relayTimerFn, 0
    if (ShouldEnableHostInternetRelay(cfg)) {
        desiredWsUrl := BuildRelayWsUrl(GetEffectiveRelayBaseUrl(cfg), GetInternetRelayTopic(cfg.HasOwnProp("InternetPairingCode") ? cfg.InternetPairingCode : ""))
        urlChanged := (state.HasOwnProp("_activeRelayWsUrl") && state._activeRelayWsUrl != "" && desiredWsUrl != "" && state._activeRelayWsUrl != desiredWsUrl)
        if (urlChanged) {
            state.relayConnected := false
            state._activeRelayWsUrl := ""
            if IsObject(state.relayWs) {
                try state.relayWs.shutdown()
                state.relayWs := ""
            }
        }
        if (!state.relayConnected && state.HasOwnProp("relayTimerFn") && state.relayTimerFn)
            SetTimer state.relayTimerFn, -80
    } else {
        state.relayConnected := false
        state._activeRelayWsUrl := ""
        if IsObject(state.relayWs) {
            try state.relayWs.shutdown()
            state.relayWs := ""
        }
    }
}

ConnectHostInternetRelay(cfg, state) {
    if (state.HasOwnProp("relayTimerFn") && state.relayTimerFn)
        SetTimer state.relayTimerFn, 0
    if (!ShouldEnableHostInternetRelay(cfg) || state.relayConnected)
        return
    topic := GetInternetRelayTopic(cfg.InternetPairingCode)
    if (topic = "")
        return
    if IsObject(state.relayWs) {
        try state.relayWs.shutdown()
        state.relayWs := ""
    }
    wsUrl := BuildRelayWsUrl(GetEffectiveRelayBaseUrl(cfg), topic)
    if (wsUrl = "")
        return
    if (state.HasOwnProp("relayReplayGuard") && IsObject(state.relayReplayGuard))
        try state.relayReplayGuard.Reset()
    state._activeRelayWsUrl := wsUrl
    state._lastRelayWsRxTick := A_TickCount
    try {
        state.relayWs := WebSocket(wsUrl, {
            message: HandleHostRelayMessage.Bind(cfg, state),
            close: HandleHostRelayClose.Bind(cfg, state)
        }, true, "", 4000)
    } catch {
        state.relayWs := ""
        state._activeRelayWsUrl := ""
        state._lastRelayWsRxTick := 0
        if (ShouldEnableHostInternetRelay(cfg) && state.HasOwnProp("relayTimerFn") && state.relayTimerFn)
            SetTimer state.relayTimerFn, -3000
    }
}

CheckHostRelayKeepaliveWatchdog(cfg, state, nowTick := "", maxIdleMs := 95000) {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    if (!ShouldEnableHostInternetRelay(cfg))
        return false
    if (!state.HasOwnProp("relayConnected") || !state.relayConnected)
        return false
    if (!state.HasOwnProp("_lastRelayWsRxTick") || !IsInteger(state._lastRelayWsRxTick) || state._lastRelayWsRxTick <= 0)
        return false
    t := (nowTick != "") ? Integer(nowTick) : A_TickCount
    if ((t - state._lastRelayWsRxTick) <= maxIdleMs)
        return false
    if (IsSet(DiagnosticLogger))
        try DiagnosticLogger.RecordBreadcrumb("Relay", "KeepaliveTimeoutReconnect", "idleMs=" (t - state._lastRelayWsRxTick))
    if (state.HasOwnProp("relayWs") && IsObject(state.relayWs)) {
        try state.relayWs.shutdown()
        state.relayWs := ""
    }
    state.relayConnected := false
    state._activeRelayWsUrl := ""
    state._lastRelayWsRxTick := 0
    if (state.HasOwnProp("relayTimerFn") && state.relayTimerFn)
        try SetTimer state.relayTimerFn, -80
    if (!IsSet(g_IsTestMode) || !g_IsTestMode)
        ConnectHostInternetRelay(cfg, state)
    return true
}

HandleHostRelayClose(cfg, state, ws, status, reason) {
    if IsObject(ws)
        try ws.shutdown()
    if (IsObject(ws) && IsObject(state.relayWs) && state.relayWs != ws)
        return
    if (state.relayWs == ws)
        state.relayWs := ""
    state.relayConnected := false
    state._activeRelayWsUrl := ""
    state._lastRelayWsRxTick := 0
    if (state.HasOwnProp("refreshHelpFn") && state.refreshHelpFn)
        try state.refreshHelpFn.Call()
    if (ShouldEnableHostInternetRelay(cfg) && state.HasOwnProp("relayTimerFn") && state.relayTimerFn)
        SetTimer state.relayTimerFn, -3000
}

HandleHostRelayMessage(cfg, state, ws, rawMsg) {
    if (IsObject(ws) && IsObject(state.relayWs) && ws != state.relayWs)
        return
    state._lastRelayWsRxTick := A_TickCount
    msg := (Type(rawMsg) == "Buffer") ? StrGet(rawMsg, "UTF-8") : String(rawMsg)
    if RegExMatch(msg, '"event"\s*:\s*"open"') {
        state.relayConnected := true
        if (state.HasOwnProp("relayReplayGuard") && IsObject(state.relayReplayGuard))
            try state.relayReplayGuard.Reset()
        BroadcastHostRelayMuteState(cfg, state)
        if (state.HasOwnProp("refreshHelpFn") && state.refreshHelpFn)
            try state.refreshHelpFn.Call()
        return
    }
    if RegExMatch(msg, '"event"\s*:\s*"keepalive"') {
        return
    }

    if (!state.HasOwnProp("relayReplayGuard") || !IsObject(state.relayReplayGuard)) {
        if (IsSet(RelayReplayGuard))
            state.relayReplayGuard := RelayReplayGuard()
    }
    guard := (state.HasOwnProp("relayReplayGuard") && IsObject(state.relayReplayGuard)) ? state.relayReplayGuard : ""
    pw := _GetRelayPassword(cfg)
    allowLegacy := (IsObject(cfg) && cfg.HasOwnProp("AllowLegacyPlaintextRelay") && cfg.AllowLegacyPlaintextRelay) ? true : false
    topic := GetInternetRelayTopic(cfg.InternetPairingCode)
    mockWs := (state.HasOwnProp("relayMockWs") && IsObject(state.relayMockWs)) ? state.relayMockWs : ""
    pkt := ParseRelayEnvelope(msg, cfg.InternetPairingCode, pw, guard, allowLegacy)

    if (!IsObject(pkt) || !pkt.ok) {
        sessCode := (IsObject(cfg) && cfg.HasOwnProp("SessionPairingCode")) ? cfg.SessionPairingCode : ""
        bootSecret := GetRelayBootstrapSecret(sessCode)
        if (bootSecret != "" && InStr(msg, "PSGCM2|")) {
            if (!state.HasOwnProp("relayBootstrapReplayGuard") || !IsObject(state.relayBootstrapReplayGuard)) {
                if (IsSet(RelayReplayGuard))
                    state.relayBootstrapReplayGuard := RelayReplayGuard()
            }
            bGuard := (state.HasOwnProp("relayBootstrapReplayGuard") && IsObject(state.relayBootstrapReplayGuard)) ? state.relayBootstrapReplayGuard : ""
            bootPkt := ParseRelayEnvelope(msg, cfg.InternetPairingCode, bootSecret, bGuard, false)
            if (IsObject(bootPkt) && bootPkt.ok && bootPkt.encrypted && bootPkt.src = "remote" && bootPkt.cmd = "pair_bootstrap") {
                expectedBootAuth := GetInternetRelayAuthToken(cfg.InternetPairingCode, bootSecret)
                if (bootPkt.auth == expectedBootAuth && _RelayNormalizePairingCode(bootPkt.bootstrapCode) == _RelayNormalizePairingCode(sessCode)) {
                    wasDenied := false
                    replyPkt := FormatRelayPairBootstrapReply(cfg, state, bootPkt, "", "", &wasDenied)
                    if (replyPkt != "")
                        PublishInternetRelayPacket(topic, replyPkt, GetEffectiveRelayBaseUrl(cfg), mockWs)
                    if (!wasDenied && IsSet(DiagnosticLogger))
                        try DiagnosticLogger.RecordBreadcrumb("Relay", "PairBootstrapReplied", "role=" (bootPkt.HasOwnProp("platform") ? bootPkt.platform : ""))
                    if (!wasDenied)
                        BroadcastHostRelayMuteState(cfg, state)
                    return
                }
            }
        }
    }

    if (!IsObject(pkt))
        return
    if (!pkt.ok) {
        if (IsSet(DiagnosticLogger))
            try DiagnosticLogger.RecordBreadcrumb("Relay", (pkt.HasOwnProp("clockSkewRejected") && pkt.clockSkewRejected) ? "ClockSkewRejected" : (pkt.replayRejected ? "ReplayRejected" : "DecryptRejected"), pkt.error)
        if (pkt.HasOwnProp("clockSkewRejected") && pkt.clockSkewRejected && (!IsSet(g_IsTestMode) || !g_IsTestMode)) {
            if (!state.HasOwnProp("_lastSkewWarnTick") || (A_TickCount - state._lastSkewWarnTick) >= 60000) {
                state._lastSkewWarnTick := A_TickCount
                try TrayTip("WAN Relay message rejected (>5 min clock skew). Sync system clock on Host and Remote.", "PresenterSync", 2)
            }
        }
        return
    }
    if (pkt.src != "remote")
        return

    expectedAuth := GetInternetRelayAuthToken(cfg.InternetPairingCode, pw)
    if (pkt.auth != expectedAuth) {
        errPkt := ShouldUseRelayEncryption(cfg, state)
            ? FormatEncryptedRelayPacket("host", "auth_error", "0", cfg.InternetPairingCode, pw, state)
            : FormatRelayPacket("host", "auth_error", "0", "none")
        PublishInternetRelayPacket(topic, errPkt, GetEffectiveRelayBaseUrl(cfg), mockWs)
        return
    }

    state._relayPeerLegacy := (allowLegacy && !pkt.encrypted)

    if (pkt.cmd = "sync_req" || pkt.cmd = "request_state" || pkt.cmd = "sync_hello") {
        BroadcastHostRelayMuteState(cfg, state)
        if (state._relayPeerLegacy) {
            hasDirActivity := (state.HasOwnProp("isStandby") && state.isStandby)
                || (state.HasOwnProp("timerState") && state.timerState != "stopped")
                || (state.HasOwnProp("recState") && state.recState > 0)
                || (state.HasOwnProp("streamDropWarn") && state.streamDropWarn)
                || (state.HasOwnProp("voiceWhileMuted") && state.voiceWhileMuted)
                || (_GetHostSceneListForRelay(state).Length > 0)
            if (hasDirActivity)
                BroadcastHostRelayDirectorState(cfg, state)
        }
    } else if (pkt.cmd = "toggle_mute") {
        ExecuteHostRemoteToggleMute(cfg, state)
    } else if (pkt.cmd = "set_mute") {
        wantMuted := (StrLower(Trim(String(pkt.data))) = "1" || StrLower(Trim(String(pkt.data))) = "true")
        ExecuteHostRemoteSetMute(cfg, state, wantMuted)
    } else if (pkt.cmd = "ppt_next") {
        ExecuteHostRemotePptCommand(cfg, state, "next")
    } else if (pkt.cmd = "ppt_prev") {
        ExecuteHostRemotePptCommand(cfg, state, "prev")
    } else if (pkt.cmd = "slide_start") {
        if (IsSet(StartPowerPointSlideshow))
            StartPowerPointSlideshow()
        BroadcastHostRelayMuteState(cfg, state)
    } else if (pkt.cmd = "slide_sync") {
        ; Format: action;targetDeck;slideIndex;originDeviceId;cmdId;ttl
        parts := StrSplit(String(pkt.data), ";")
        ssAct := (parts.Length >= 1 && parts[1] != "") ? StrLower(Trim(parts[1])) : "next"
        ssTgt := (parts.Length >= 2 && parts[2] != "") ? Trim(parts[2]) : "all"
        ssIdx := (parts.Length >= 3 && IsInteger(parts[3])) ? Integer(parts[3]) : 0
        ssOrg := (parts.Length >= 4) ? Trim(parts[4]) : "relay"
        ssCid := (parts.Length >= 5) ? Trim(parts[5]) : ""
        ssTtl := (parts.Length >= 6 && IsInteger(parts[6])) ? Integer(parts[6]) : 1
        if (ssTtl > 0 && IsSet(DualDeckSync) && DualDeckSync.MarkAndCheckSeenCmd(ssCid)) {
            ddMode := (cfg.HasOwnProp("DualDeckMode")) ? DualDeckSync.NormalizeMode(cfg.DualDeckMode) : "Off"
            ssTgtLow := StrLower(ssTgt)
            syncAllowed := (ssTgtLow != "all" || DualDeckSync.IsLinked(cfg) || ssAct = "goto")
            if (ddMode = "LocalDual" || ddMode = "Hybrid") {
                if ((ssTgtLow = "all" && syncAllowed) || ssTgtLow = "decka" || ssTgtLow = "a")
                    DualDeckSync.DispatchToLocalSlot(cfg, state, "A", ssAct, ssIdx)
                if (ddMode = "LocalDual" && (ssTgtLow = "deckb" || ssTgtLow = "b" || (ssTgtLow = "all" && syncAllowed)))
                    DualDeckSync.DispatchToLocalSlot(cfg, state, "B", ssAct, ssIdx)
            }
            if (ddMode != "Off" && IsSet(NotifyFreezeMonitorSlideAdvance) && IsObject(state))
                try NotifyFreezeMonitorSlideAdvance(state)
            if ((ddMode = "Broadcast" || ddMode = "Hybrid") && syncAllowed) {
                nextTtl := Max(0, ssTtl - 1)
                if (IsSet(HostBridgeBroadcastSlideSync))
                    HostBridgeBroadcastSlideSync(ssAct, ssTgt, ssIdx, ssOrg, ssCid, nextTtl)
                PublishHostRelaySlideSync(cfg, state, ssAct, ssTgt, ssIdx, ssOrg, ssCid, nextTtl)
            }
            if (IsSet(HostBridgeBroadcastMuteState) && IsObject(state))
                try HostBridgeBroadcastMuteState(cfg, state)
            BroadcastHostRelayMuteState(cfg, state)
        }
    } else if (pkt.cmd = "dual_deck_control") {
        parts := StrSplit(String(pkt.data), ";")
        subAct := (parts.Length >= 1) ? StrLower(Trim(parts[1])) : ""
        slNum := (parts.Length >= 2 && IsInteger(parts[2])) ? Integer(parts[2]) : 0
        if (IsSet(DualDeckSync)) {
            if (subAct = "toggle_link")
                DualDeckSync.ToggleLinked(cfg, state)
            else if (subAct = "set_link")
                DualDeckSync.ToggleLinked(cfg, state, (parts.Length >= 2) ? (parts[2] = "1" || StrLower(Trim(parts[2])) = "true") : true)
            else if (subAct = "nudge_a_next" || subAct = "nudge_a")
                DualDeckSync.NudgeDeck(cfg, state, "A", "next")
            else if (subAct = "nudge_a_prev")
                DualDeckSync.NudgeDeck(cfg, state, "A", "prev")
            else if (subAct = "nudge_b_next" || subAct = "nudge_b")
                DualDeckSync.NudgeDeck(cfg, state, "B", "next")
            else if (subAct = "nudge_b_prev")
                DualDeckSync.NudgeDeck(cfg, state, "B", "prev")
            else if (subAct = "resync")
                DualDeckSync.ResyncBToA(cfg, state)
            else if (subAct = "goto" && slNum > 0)
                DualDeckSync.GotoSlideAll(cfg, state, slNum)
            else if (subAct = "blackout")
                DualDeckSync.DispatchLocalOrigin(cfg, state, "blackout", "all")
        }
        BroadcastHostRelayMuteState(cfg, state)
    } else if (pkt.cmd = "toggle_record") {
        ExecuteHostToggleRecord(cfg, state)
    } else if (pkt.cmd = "pause_record") {
        ExecuteHostPauseRecord(cfg, state)
    } else if (pkt.cmd = "split_record") {
        ExecuteHostSplitRecord(cfg, state)
    } else if (pkt.cmd = "toggle_standby") {
        ExecuteHostToggleStandby(cfg, state)
    } else if (pkt.cmd = "switch_scene") {
        ExecuteHostSwitchScene(cfg, state, pkt.data)
    } else if (pkt.cmd = "transition_scene") {
        if (IsObject(state) && state.HasOwnProp("triggerTransitionFn") && IsObject(state.triggerTransitionFn))
            state.triggerTransitionFn.Call()
        else
            TriggerObsSceneTransition(cfg, state, true)
    } else if (pkt.cmd = "reset_active_scene") {
        ExecuteHostResetActiveScene(cfg, state)
    } else if (pkt.cmd = "reset_staged_scene") {
        ExecuteHostResetStagedScene(cfg, state)
    } else if (pkt.cmd = "toggle_freeze_filter") {
        fMode := StrLower(Trim(String(pkt.data)))
        if (fMode != "enable" && fMode != "disable")
            fMode := "toggle"
        ExecuteHostToggleFreezeFilter(cfg, state, fMode)
    } else if (pkt.cmd = "timer_start") {
        dur := IsInteger(Trim(String(pkt.data))) ? Integer(Trim(String(pkt.data))) : 0
        StartHostPresenterTimer(cfg, state, dur)
    } else if (pkt.cmd = "timer_pause") {
        PauseHostPresenterTimer(cfg, state)
    } else if (pkt.cmd = "timer_reset") {
        dur := IsInteger(Trim(String(pkt.data))) ? Integer(Trim(String(pkt.data))) : 0
        ResetHostPresenterTimer(cfg, state, dur)
    } else if (pkt.cmd = "stage_nudge") {
        sep := InStr(pkt.data, ";")
        if (!sep)
            sep := InStr(pkt.data, "|")
        nSender := sep > 0 ? SubStr(pkt.data, 1, sep - 1) : "Remote"
        nMsg := sep > 0 ? SubStr(pkt.data, sep + 1) : pkt.data
        BroadcastHostStageNudge(cfg, state, nMsg, nSender)
    }
}

ExecuteHostRemoteToggleMute(cfg, state) {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    if (state.HasOwnProp("panicUnmuteLocked") && state.panicUnmuteLocked && state.HasOwnProp("isMuted") && state.isMuted) {
        if (IsSet(ShowCaptureSafeMicroToast))
            try ShowCaptureSafeMicroToast("Emergency Panic Lock active — clear Panic to unmute", 2500)
        HostBridgeBroadcastMuteState(cfg, state)
        return false
    }
    if (cfg.AudioRoutingMode != 2 && state.obsConnected && IsObject(state.obsWs) && SendObsToggleInputMuteGroup(cfg, state, state.obsWs, "HostClickerMute")) {
        if (IsSet(SyncUIState))
            SyncUIState(cfg, state, !state.isMuted, true)
        return true
    }
    return _DispatchHostRemoteControlSend(cfg, state, !state.isMuted)
}

ExecuteHostRemoteSetMute(cfg, state, targetMuted) {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    wantMuted := !!targetMuted
    if (!wantMuted && state.HasOwnProp("panicUnmuteLocked") && state.panicUnmuteLocked) {
        if (IsSet(ShowCaptureSafeMicroToast))
            try ShowCaptureSafeMicroToast("Emergency Panic Lock active — clear Panic to unmute", 2500)
        HostBridgeBroadcastMuteState(cfg, state)
        return false
    }
    if (cfg.AudioRoutingMode != 2 && state.obsConnected && IsObject(state.obsWs) && SendObsSetInputMuteGroup(cfg, state.obsWs, wantMuted, "HostRemoteSetMute")) {
        if (IsSet(SyncUIState))
            SyncUIState(cfg, state, wantMuted, true)
        if (!!state.isMuted = wantMuted)
            BroadcastHostRelayMuteState(cfg, state)
        return true
    }
    if (!!state.isMuted != wantMuted)
        return _DispatchHostRemoteControlSend(cfg, state, wantMuted)
    BroadcastHostRelayMuteState(cfg, state)
    return true
}

_DispatchZoomOrLocalRecordState(cfg, state, targetState) {
    if (cfg.EnableZoom && state.zoomConnected && cfg.HasOwnProp("ZoomRecHotkey") && cfg.ZoomRecHotkey != "" && cfg.ZoomRecHotkey != "None") {
        confSpec := GetConferencingWindowSpec(cfg.HasOwnProp("ConferencingApp") ? cfg.ConferencingApp : "Zoom")
        ControlSendFast(cfg.ZoomRecHotkey, confSpec)
        state.zoomRecGraceUntil := A_TickCount + UIConstants.ZOOM_REC_GRACE_MS
    }
    SyncRecState(cfg, state, targetState)
    return true
}

ExecuteHostToggleRecord(cfg, state, requireStopConfirm := false) {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    obsReady := (cfg.EnableWS && state.obsConnected && IsObject(state.obsWs))
    isRecording := obsReady
        ? (state.HasOwnProp("obsRecState") && state.obsRecState != 0)
        : ((state.HasOwnProp("recState") && state.recState != 0) || (state.HasOwnProp("obsRecState") && state.obsRecState != 0))
    if (requireStopConfirm && isRecording && IsSet(TryConfirmStopRecording) && !TryConfirmStopRecording(cfg, state))
        return false
    if (obsReady)
        return SendObsRequest(state.obsWs, "ToggleRecord", "ClickToggleRec")
    return _DispatchZoomOrLocalRecordState(cfg, state, state.recState == 0 ? 1 : 0)
}

ExecuteHostStartRecord(cfg, state) {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    if (cfg.EnableWS && state.obsConnected && IsObject(state.obsWs))
        return SendObsRequest(state.obsWs, "StartRecord", "ClickStartRec")
    if (state.HasOwnProp("recState") && state.recState != 0)
        return false
    return _DispatchZoomOrLocalRecordState(cfg, state, 1)
}

ExecuteHostStopRecord(cfg, state) {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    if (cfg.EnableWS && state.obsConnected && IsObject(state.obsWs))
        return SendObsRequest(state.obsWs, "StopRecord", "HoldStopRec")
    return _DispatchZoomOrLocalRecordState(cfg, state, 0)
}

ExecuteHostSwitchScene(cfg, state, sceneName) {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    clean := Trim(String(sceneName))
    if (clean = "")
        return false
    if (state.HasOwnProp("obsSceneSwitchFn") && IsObject(state.obsSceneSwitchFn)) {
        res := state.obsSceneSwitchFn.Call(clean)
        if (res = false)
            return false
        _CommitHostSceneChange(cfg, state, clean)
        return true
    }
    if (cfg.HasOwnProp("EnableWS") && cfg.EnableWS && state.HasOwnProp("obsConnected") && state.obsConnected && state.HasOwnProp("obsWs") && IsObject(state.obsWs)) {
        ok := SendObsRequest(state.obsWs, "SetCurrentProgramScene", "SwitchScene", '{"sceneName":"' EscapeJsonStr(clean) '"}')
        if (ok)
            _CommitHostSceneChange(cfg, state, clean)
        return ok
    }
    return false
}

TriggerObsSceneTransition(cfg, state, fromHudClick := false) {
    static lastTick := 0
    if (!IsObject(cfg) || !IsObject(state))
        return false
    now := A_TickCount
    if (lastTick != 0 && (now - lastTick < 25))
        return false
    if (!fromHudClick && (!cfg.HasOwnProp("EnablePointerTransition") || !cfg.EnablePointerTransition))
        return false
    lastTick := now

    t0 := A_TickCount
    state.lastTransitionFailReason := ""
    if (IsSet(DiagnosticLogger))
        DiagnosticLogger.RecordBreadcrumb("Input", "TriggerObsSceneTransition", fromHudClick ? "hud_or_remote" : "pointer")

    dispatched := false
    detail := ""
    obsReady := (state.HasOwnProp("obsConnected") && state.obsConnected && state.HasOwnProp("obsWs") && IsObject(state.obsWs))
    if (obsReady) {
        if (state.HasOwnProp("studioModeActive") && state.studioModeActive) {
            dispatched := SendObsRequest(state.obsWs, "TriggerStudioModeTransition", "HostSceneTransition")
            detail := "ws:TriggerStudioModeTransition"
        } else {
            prevScene := state.HasOwnProp("previewSceneName") ? state.previewSceneName : ""
            curScene := state.HasOwnProp("currentSceneName") ? state.currentSceneName : ""
            prevProg := state.HasOwnProp("previousProgramScene") ? state.previousProgramScene : ""
            targetScene := (prevScene != "" && prevScene != curScene) ? prevScene : prevProg
            if (targetScene = "" && state.HasOwnProp("sceneList") && IsObject(state.sceneList) && state.sceneList.Length >= 2) {
                curIdx := 0
                for idx, scName in state.sceneList {
                    if (scName == curScene) {
                        curIdx := idx
                        break
                    }
                }
                nextIdx := (curIdx > 0) ? (Mod(curIdx, state.sceneList.Length) + 1) : 1
                cand := state.sceneList[nextIdx]
                if (cand == curScene && state.sceneList.Length >= 2)
                    cand := state.sceneList[(Mod(nextIdx, state.sceneList.Length) + 1)]
                if (cand != "" && cand != curScene)
                    targetScene := cand
            }
            if (targetScene != "") {
                dispatched := SendObsRequest(state.obsWs, "SetCurrentProgramScene", "HostSceneTransition", '{"sceneName":"' EscapeJsonStr(targetScene) '"}')
                detail := "ws:SetCurrentProgramScene:" targetScene
            }
        }
    }
    if (!dispatched && WinExist("ahk_exe obs64.exe") && cfg.HasOwnProp("ObsTransitionHotkey") && cfg.ObsTransitionHotkey != "None" && cfg.ObsTransitionHotkey != "") {
        ControlSendFast(cfg.ObsTransitionHotkey, "ahk_exe obs64.exe", 10)
        dispatched := true
        detail := "controlsend:" cfg.ObsTransitionHotkey
    }
    if (!dispatched)
        state.lastTransitionFailReason := obsReady ? "no_target_scene" : "obs_offline"

    if (IsSet(DiagnosticLogger))
        DiagnosticLogger.CheckLatency("Input", "TriggerObsSceneTransition", t0, 120, detail)
    return dispatched
}

ExecuteHostPauseRecord(cfg, state) {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    if (state.HasOwnProp("obsRecPauseFn") && IsObject(state.obsRecPauseFn)) {
        res := state.obsRecPauseFn.Call()
        if (res = false)
            return false
        if (state.recState == 1 || state.recState == 2)
            SyncRecState(cfg, state, state.recState == 1 ? 2 : 1)
        return true
    }
    if (cfg.HasOwnProp("EnableWS") && cfg.EnableWS && state.HasOwnProp("obsConnected") && state.obsConnected && state.HasOwnProp("obsWs") && IsObject(state.obsWs)) {
        obsSt := state.HasOwnProp("obsRecState") ? state.obsRecState : 0
        reqName := (obsSt == 1) ? "PauseRecord" : ((obsSt == 2) ? "ResumeRecord" : "ToggleRecordPause")
        ok := SendObsRequest(state.obsWs, reqName, "HostPauseRec")
        if (ok && (obsSt == 1 || obsSt == 2))
            SyncRecState(cfg, state, obsSt == 1 ? 2 : 1, -1, "obs")
        return ok
    }
    if (cfg.EnableZoom && state.zoomConnected && cfg.HasOwnProp("ZoomPauseHotkey") && cfg.ZoomPauseHotkey != "" && cfg.ZoomPauseHotkey != "None") {
        confSpec := GetConferencingWindowSpec(cfg.HasOwnProp("ConferencingApp") ? cfg.ConferencingApp : "Zoom")
        ControlSendFast(cfg.ZoomPauseHotkey, confSpec)
        state.zoomRecGraceUntil := A_TickCount + UIConstants.ZOOM_REC_GRACE_MS
        if (state.recState == 1 || state.recState == 2)
            SyncRecState(cfg, state, state.recState == 1 ? 2 : 1)
        return true
    }
    return false
}

ExecuteHostSplitRecord(cfg, state) {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    if (IsSet(SessionTimeline))
        SessionTimeline.Record("Recording", "Chapter Split Marker", state, cfg.targetMicName)
    if (state.HasOwnProp("obsRecSplitFn") && IsObject(state.obsRecSplitFn)) {
        res := state.obsRecSplitFn.Call()
        return (res != false)
    }
    if (cfg.HasOwnProp("EnableWS") && cfg.EnableWS && state.HasOwnProp("obsConnected") && state.obsConnected && state.HasOwnProp("obsWs") && IsObject(state.obsWs)) {
        return SendObsRequest(state.obsWs, "SplitRecordFile", "HostSplitRec")
    }
    return false
}

_HasObsSceneName(state, sceneName) {
    if (!IsObject(state) || !state.HasOwnProp("sceneList") || !IsObject(state.sceneList) || state.sceneList.Length == 0)
        return true ; Cannot verify when scene list not yet loaded
    want := Trim(String(sceneName))
    for _, sc in state.sceneList {
        if (Trim(String(sc)) = want)
            return true
    }
    return false
}

UpdateObsBreakTextSource(cfg, state, textVal) {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    src := cfg.HasOwnProp("BreakCountdownObsTextSource") ? Trim(String(cfg.BreakCountdownObsTextSource)) : ""
    if (src = "" || !cfg.EnableWS || !state.obsConnected || !IsObject(state.obsWs))
        return false
    escSrc := EscapeJsonStr(src)
    escTxt := EscapeJsonStr(String(textVal))
    return SendObsRequest(state.obsWs, "SetInputSettings", "BreakTextUpdate", '{"inputName":"' escSrc '","inputSettings":{"text":"' escTxt '"},"overlay":true}')
}

_CancelBrbUnmuteCountdown(state) {
    if (!IsObject(state))
        return
    if (state.HasOwnProp("_brbCountdownTimerFn") && IsObject(state._brbCountdownTimerFn))
        try SetTimer(state._brbCountdownTimerFn, 0)
    state._brbCountdownRem := 0
}

_StepBrbUnmuteCountdown(cfg, state) {
    if (!IsObject(state) || !state.HasOwnProp("_brbCountdownRem")) {
        _CancelBrbUnmuteCountdown(state)
        return
    }
    rem := Integer(state._brbCountdownRem) - 1
    state._brbCountdownRem := rem
    if (rem > 0) {
        if (IsSet(ShowCaptureSafeMicroToast))
            try ShowCaptureSafeMicroToast("BRB Exit — Unmuting in " rem "s...", 950)
        return
    }
    _CancelBrbUnmuteCountdown(state)
    if (!state.HasOwnProp("panicUnmuteLocked") || !state.panicUnmuteLocked)
        ExecuteHostRemoteSetMute(cfg, state, false)
}

ExecuteHostEmergencyPanic(cfg, state, activate := "") {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    curPanic := state.HasOwnProp("isPanic") ? !!state.isPanic : false
    wantPanic := (activate == "") ? !curPanic : !!activate
    if (wantPanic == curPanic)
        return true

    _CancelBrbUnmuteCountdown(state)
    brbScene := (cfg.HasOwnProp("StandbySceneName") && Trim(cfg.StandbySceneName) != "") ? Trim(cfg.StandbySceneName) : "BRB"
    panicScene := (cfg.HasOwnProp("PanicSceneName") && Trim(cfg.PanicSceneName) != "") ? Trim(cfg.PanicSceneName) : brbScene

    if (wantPanic) {
        state.isPanic := true
        state.panicUnmuteLocked := true
        ; Mute Primary + all Secondary inputs
        ExecuteHostRemoteSetMute(cfg, state, true)
        if (cfg.EnableWS && state.obsConnected && IsObject(state.obsWs))
            SendObsSetInputMuteGroup(cfg, state.obsWs, true, "PanicMuteAll")
        ; Verify & switch to Safe Curtain scene
        if ((cfg.EnableWS && state.obsConnected && IsObject(state.obsWs)) || (state.HasOwnProp("obsSceneSwitchFn") && IsObject(state.obsSceneSwitchFn))) {
            if (_HasObsSceneName(state, panicScene))
                ExecuteHostSwitchScene(cfg, state, panicScene)
            else if (IsSet(ShowCaptureSafeMicroToast))
                try ShowCaptureSafeMicroToast("Panic Curtain: scene '" panicScene "' not found in OBS (mic muted)", 3000)
        }
        ; Optionally stop Virtual Camera & pause recording
        if ((!cfg.HasOwnProp("PanicStopVCam") || cfg.PanicStopVCam) && state.HasOwnProp("vcamActive") && state.vcamActive) {
            if (cfg.EnableWS && state.obsConnected && IsObject(state.obsWs))
                SendObsRequest(state.obsWs, "StopVirtualCam", "PanicStopVCam")
            state.vcamActive := false
        }
        if ((!cfg.HasOwnProp("PanicPauseRecord") || cfg.PanicPauseRecord) && state.HasOwnProp("recState") && state.recState == 1)
            ExecuteHostPauseRecord(cfg, state)
        if (IsSet(ShowStageNudgeBanner) && (!state.HasOwnProp("suppressNudgeBanners") || !state.suppressNudgeBanners))
            ShowStageNudgeBanner("EMERGENCY PANIC CURTAIN ACTIVE (" panicScene ") — Inputs Muted & Unmute Locked", "EF4444", 4500, "Director")
    } else {
        state.isPanic := false
        state.panicUnmuteLocked := false
        if (!state.isMuted)
            ExecuteHostRemoteSetMute(cfg, state, true)
        if (IsSet(ShowStageNudgeBanner) && (!state.HasOwnProp("suppressNudgeBanners") || !state.suppressNudgeBanners))
            ShowStageNudgeBanner("Emergency Panic Cleared — Mic Kept Safely Muted", "10B981", 3200, "Director")
    }
    HostBridgeBroadcastMuteState(cfg, state)
    BroadcastHostRelayDirectorState(cfg, state)
    if (IsSet(SessionTimeline))
        SessionTimeline.Record("Panic", wantPanic ? ("Emergency Panic ON (" panicScene ")") : "Emergency Panic Cleared", state)
    if (state.HasOwnProp("rebuildTrayFn") && state.rebuildTrayFn)
        try state.rebuildTrayFn.Call()
    return true
}

ExecuteHostToggleStandby(cfg, state, enterStandby := "") {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    curStandby := state.HasOwnProp("isStandby") ? !!state.isStandby : false
    wantStandby := (enterStandby == "") ? !curStandby : !!enterStandby
    if (wantStandby == curStandby)
        return true

    brbScene := (cfg.HasOwnProp("StandbySceneName") && Trim(cfg.StandbySceneName) != "") ? Trim(cfg.StandbySceneName) : "BRB"
    if (wantStandby) {
        _CancelBrbUnmuteCountdown(state)
        prevScene := state.HasOwnProp("currentSceneName") ? String(state.currentSceneName) : "Scene"
        state.standbySnapshot := {
            muted: (state.HasOwnProp("isMuted") ? !!state.isMuted : false),
            scene: prevScene,
            recWasActive: (state.HasOwnProp("recState") && state.recState == 1)
        }
        if (!state.isMuted)
            ExecuteHostRemoteSetMute(cfg, state, true)
        if ((cfg.EnableWS && state.obsConnected && IsObject(state.obsWs)) || (state.HasOwnProp("obsSceneSwitchFn") && IsObject(state.obsSceneSwitchFn))) {
            if (_HasObsSceneName(state, brbScene))
                ExecuteHostSwitchScene(cfg, state, brbScene)
            else if (IsSet(ShowCaptureSafeMicroToast))
                try ShowCaptureSafeMicroToast("BRB scene '" brbScene "' not found in OBS — mic muted only", 2800)
        }
        if (state.HasOwnProp("recState") && state.recState == 1)
            ExecuteHostPauseRecord(cfg, state)
        state.isStandby := true
        if (IsSet(ShowStageNudgeBanner) && (!state.HasOwnProp("suppressNudgeBanners") || !state.suppressNudgeBanners))
            ShowStageNudgeBanner("Standby Mode ON (" brbScene ") — Mic Muted & Rec Paused", "F59E0B", 3500, "Director")
    } else {
        snap := state.HasOwnProp("standbySnapshot") ? state.standbySnapshot : ""
        safeExitMuted := (!cfg.HasOwnProp("ExitBrbSafelyMuted") || cfg.ExitBrbSafelyMuted)
        unmuteCdSec := cfg.HasOwnProp("BrbUnmuteCountdownSec") ? Integer(cfg.BrbUnmuteCountdownSec) : 0
        state.isStandby := false
        state.standbySnapshot := ""
        if (IsObject(snap)) {
            if (snap.HasOwnProp("scene") && snap.scene != "" && ((cfg.EnableWS && state.obsConnected && IsObject(state.obsWs)) || (state.HasOwnProp("obsSceneSwitchFn") && IsObject(state.obsSceneSwitchFn))))
                ExecuteHostSwitchScene(cfg, state, snap.scene)
            if (snap.HasOwnProp("recWasActive") && snap.recWasActive && state.HasOwnProp("recState") && state.recState == 2)
                ExecuteHostPauseRecord(cfg, state)
        }
        if (safeExitMuted || (state.HasOwnProp("panicUnmuteLocked") && state.panicUnmuteLocked)) {
            if (!state.isMuted)
                ExecuteHostRemoteSetMute(cfg, state, true)
        } else if (IsObject(snap) && snap.HasOwnProp("muted")) {
            if (!snap.muted && unmuteCdSec > 0) {
                state._brbCountdownRem := unmuteCdSec
                if (!state.HasOwnProp("_brbCountdownTimerFn") || !IsObject(state._brbCountdownTimerFn))
                    state._brbCountdownTimerFn := _StepBrbUnmuteCountdown.Bind(cfg, state)
                if (IsSet(ShowCaptureSafeMicroToast))
                    try ShowCaptureSafeMicroToast("BRB Exit — Unmuting in " unmuteCdSec "s...", 950)
                try SetTimer(state._brbCountdownTimerFn, 1000)
            } else {
                ExecuteHostRemoteSetMute(cfg, state, snap.muted)
            }
        }
        if (IsSet(ShowStageNudgeBanner) && (!state.HasOwnProp("suppressNudgeBanners") || !state.suppressNudgeBanners))
            ShowStageNudgeBanner(safeExitMuted ? "Standby Mode OFF — Session Restored (Mic Kept Safely Muted)" : "Standby Mode OFF — Session Restored", "10B981", 3200, "Director")
    }
    HostBridgeBroadcastMuteState(cfg, state)
    BroadcastHostRelayDirectorState(cfg, state)
    if (IsSet(SessionTimeline))
        SessionTimeline.Record("Standby", wantStandby ? ("Standby Mode ON (" brbScene ")") : "Standby Mode OFF", state)
    if (state.HasOwnProp("rebuildTrayFn") && state.rebuildTrayFn)
        try state.rebuildTrayFn.Call()
    if (state.HasOwnProp("refreshHelpFn") && state.refreshHelpFn)
        try state.refreshHelpFn.Call()
    return true
}

_GetStageTimerEpochMs() {
    sec := IsSet(GetCurrentUnixEpochSec) ? Integer(GetCurrentUnixEpochSec()) : Integer(DateDiff(A_NowUTC, "19700101000000", "Seconds"))
    return (sec * 1000) + Integer(A_MSec)
}

StartHostPresenterTimer(cfg, state, durationSec := 0) {
    if (!IsObject(state))
        return false
    if (Integer(durationSec) > 0) {
        state.timerPresetSec := Integer(durationSec)
        state.timerRemainingSec := Integer(durationSec)
    } else if (!state.HasOwnProp("timerState") || state.timerState = "stopped") {
        preset := (state.HasOwnProp("timerPresetSec") && Integer(state.timerPresetSec) > 0) ? Integer(state.timerPresetSec) : 600
        state.timerPresetSec := preset
        state.timerRemainingSec := preset
    }
    state.timerState := (state.timerRemainingSec <= 0) ? "overtime" : "running"
    state.stageTimerUpdatedEpochMs := _GetStageTimerEpochMs()
    if (state.HasOwnProp("presenterTimerFn") && state.presenterTimerFn)
        SetTimer(state.presenterTimerFn, 1000)
    HostBridgeBroadcastMuteState(cfg, state)
    BroadcastHostRelayDirectorState(cfg, state)
    if (IsSet(SessionTimeline))
        SessionTimeline.Record("Timer", "Countdown Started", state, FormatCountdownClock(state.timerRemainingSec))
    if (state.HasOwnProp("rebuildTrayFn") && state.rebuildTrayFn)
        try state.rebuildTrayFn.Call()
    return true
}

PauseHostPresenterTimer(cfg, state) {
    if (!IsObject(state))
        return false
    cur := state.HasOwnProp("timerState") ? state.timerState : "stopped"
    if (cur = "stopped")
        return StartHostPresenterTimer(cfg, state, 0)
    if (cur = "running" || cur = "overtime") {
        state.timerState := "paused"
        if (state.HasOwnProp("presenterTimerFn") && state.presenterTimerFn)
            SetTimer(state.presenterTimerFn, 0)
    } else if (cur = "paused") {
        state.timerState := (state.timerRemainingSec <= 0) ? "overtime" : "running"
        if (state.HasOwnProp("presenterTimerFn") && state.presenterTimerFn)
            SetTimer(state.presenterTimerFn, 1000)
    }
    state.stageTimerUpdatedEpochMs := _GetStageTimerEpochMs()
    HostBridgeBroadcastMuteState(cfg, state)
    BroadcastHostRelayDirectorState(cfg, state)
    if (IsSet(SessionTimeline))
        SessionTimeline.Record("Timer", (state.timerState = "paused") ? "Countdown Paused" : "Countdown Resumed", state, FormatCountdownClock(state.timerRemainingSec))
    if (state.HasOwnProp("rebuildTrayFn") && state.rebuildTrayFn)
        try state.rebuildTrayFn.Call()
    return true
}

AddHostPresenterTimerSeconds(cfg, state, deltaSec := 300) {
    if (!IsObject(state))
        return false
    d := IsInteger(deltaSec) ? Integer(deltaSec) : 300
    curRem := state.HasOwnProp("timerRemainingSec") ? Integer(state.timerRemainingSec) : 600
    curPre := state.HasOwnProp("timerPresetSec") ? Integer(state.timerPresetSec) : 600
    state.timerRemainingSec := curRem + d
    if (state.timerRemainingSec > curPre)
        state.timerPresetSec := state.timerRemainingSec
    if (state.HasOwnProp("timerState") && state.timerState = "overtime" && state.timerRemainingSec > 0)
        state.timerState := "running"
    state.stageTimerUpdatedEpochMs := _GetStageTimerEpochMs()
    HostBridgeBroadcastMuteState(cfg, state)
    BroadcastHostRelayDirectorState(cfg, state)
    return true
}

SetHostStageTimerOptions(cfg, state, label := "__KEEP__", showOvertime := "") {
    if (!IsObject(state))
        return false
    if (label != "__KEEP__")
        state.stageTimerLabel := SubStr(Trim(String(label)), 1, 40)
    if (showOvertime != "")
        state.stageTimerShowOvertime := !!showOvertime
    state.stageTimerUpdatedEpochMs := _GetStageTimerEpochMs()
    HostBridgeBroadcastMuteState(cfg, state)
    BroadcastHostRelayDirectorState(cfg, state)
    return true
}

; #8 1-Click "Mark Edit Point" + Auto-Chapter Markers
; Logs exact OBS recording timecode (HH:MM:SS) + active scene into SessionTimeline AND
; invokes OBS WebSocket v5 CreateRecordChapter when actively recording (silent safe fallback).
ExecuteHostMarkEditPoint(cfg, state, label := "", actor := "Host", isAutoFault := false) {
    if (!IsObject(state))
        return { ok: false, obsChapterSent: false, label: "", timecode: "00:00:00" }
    cleanLbl := Trim(String(label))
    if (cleanLbl = "")
        cleanLbl := "Edit Point"
    cleanLbl := SubStr(cleanLbl, 1, 80)
    scName := (state.HasOwnProp("currentSceneName") && state.currentSceneName != "") ? String(state.currentSceneName) : "Scene"
    recSec := (state.HasOwnProp("obsRecElapsedSec") && IsInteger(state.obsRecElapsedSec)) ? Max(0, Integer(state.obsRecElapsedSec)) : ((state.HasOwnProp("recElapsedSec") && IsInteger(state.recElapsedSec)) ? Max(0, Integer(state.recElapsedSec)) : 0)
    tc := IsSet(SessionTimeline) ? SessionTimeline.FormatHms(recSec) : "00:00:00"
    fullTitle := cleanLbl " [" scName "]"
    if (IsSet(SessionTimeline))
        try SessionTimeline.AddBookmark(fullTitle, state, actor)
    obsSent := false
    isObsRec := (state.HasOwnProp("obsRecState") && Integer(state.obsRecState) == 1)
    if (isObsRec && state.HasOwnProp("obsConnected") && state.obsConnected && state.HasOwnProp("obsWs") && IsObject(state.obsWs)) {
        try {
            chapName := SubStr(cleanLbl " (" scName ")", 1, 100)
            obsSent := !!SendObsRequest(state.obsWs, "CreateRecordChapter", "MarkEditPoint", '{"chapterName":"' EscapeJsonStr(chapName) '"}')
        } catch {
            obsSent := false
        }
    }
    if (!isAutoFault && (!IsSet(g_IsTestMode) || !g_IsTestMode) && IsSet(ShowCaptureSafeMicroToast)) {
        try ShowCaptureSafeMicroToast("Marked Edit Point (" tc "): " cleanLbl, 2400)
    }
    return { ok: true, obsChapterSent: obsSent, label: fullTitle, timecode: tc }
}

; Opt-in Auto-Chapter / Timeline fault bookmark during active recordings (strictly ignores [TEST] sandbox alerts)
RecordAutoFaultChapterIfEnabled(cfg, state, faultLabel, isTest := false) {
    if (isTest || !IsObject(cfg) || !IsObject(state))
        return false
    if (cfg.HasOwnProp("AutoMarkFaultChapters") && !cfg.AutoMarkFaultChapters)
        return false
    if (!state.HasOwnProp("obsRecState") || Integer(state.obsRecState) != 1)
        return false
    res := ExecuteHostMarkEditPoint(cfg, state, "[Auto] " Trim(String(faultLabel)), "AutoGuard", true)
    return res.ok
}

ExecuteHostStageTimerControl(cfg, state, action, durationSec := 0, deltaSec := 300, label := "__KEEP__", showOvertime := "") {
    if (!IsObject(state))
        return false
    if (label != "__KEEP__")
        state.stageTimerLabel := SubStr(Trim(String(label)), 1, 40)
    if (showOvertime != "")
        state.stageTimerShowOvertime := !!showOvertime
    act := StrLower(Trim(String(action)))
    switch act {
        case "start":
            return StartHostPresenterTimer(cfg, state, durationSec)
        case "pause":
            if (state.HasOwnProp("timerState") && (state.timerState = "running" || state.timerState = "overtime"))
                return PauseHostPresenterTimer(cfg, state)
            return true
        case "resume":
            if (state.HasOwnProp("timerState") && state.timerState = "paused")
                return PauseHostPresenterTimer(cfg, state)
            return StartHostPresenterTimer(cfg, state, durationSec)
        case "toggle":
            return PauseHostPresenterTimer(cfg, state)
        case "add", "add_time", "plus5m":
            return AddHostPresenterTimerSeconds(cfg, state, deltaSec)
        case "reset", "stop":
            return ResetHostPresenterTimer(cfg, state, durationSec)
        case "configure", "options":
            return SetHostStageTimerOptions(cfg, state, label, showOvertime)
        default:
            return false
    }
}

ResetHostPresenterTimer(cfg, state, durationSec := 0) {
    if (!IsObject(state))
        return false
    if (state.HasOwnProp("presenterTimerFn") && state.presenterTimerFn)
        SetTimer(state.presenterTimerFn, 0)
    preset := (Integer(durationSec) > 0) ? Integer(durationSec) : ((state.HasOwnProp("timerPresetSec") && Integer(state.timerPresetSec) > 0) ? Integer(state.timerPresetSec) : 600)
    state.timerPresetSec := preset
    state.timerRemainingSec := preset
    state.timerState := "stopped"
    state.stageTimerUpdatedEpochMs := _GetStageTimerEpochMs()
    UpdateObsBreakTextSource(cfg, state, FormatCountdownClock(preset))
    HostBridgeBroadcastMuteState(cfg, state)
    BroadcastHostRelayDirectorState(cfg, state)
    if (IsSet(SessionTimeline))
        SessionTimeline.Record("Timer", "Countdown Reset", state, FormatCountdownClock(preset))
    if (state.HasOwnProp("rebuildTrayFn") && state.rebuildTrayFn)
        try state.rebuildTrayFn.Call()
    return true
}

StepHostPresenterTimerTick(cfg, state) {
    if (!IsObject(state))
        return false
    cur := state.HasOwnProp("timerState") ? state.timerState : "stopped"
    if (cur != "running" && cur != "overtime")
        return false
    prevRem := Integer(state.timerRemainingSec)
    state.timerRemainingSec := prevRem - 1
    state.stageTimerUpdatedEpochMs := _GetStageTimerEpochMs()
    UpdateObsBreakTextSource(cfg, state, FormatCountdownClock(state.timerRemainingSec))
    if (state.timerRemainingSec <= 0 && cur = "running") {
        showOt := (!state.HasOwnProp("stageTimerShowOvertime") || state.stageTimerShowOvertime)
        if (!showOt) {
            state.timerRemainingSec := 0
            state.timerState := "paused"
            if (state.HasOwnProp("presenterTimerFn") && state.presenterTimerFn)
                SetTimer(state.presenterTimerFn, 0)
            BroadcastHostStageNudge(cfg, state, "Time Up (00:00)", "Timer", "EF4444")
            HostBridgeBroadcastMuteState(cfg, state)
            BroadcastHostRelayDirectorState(cfg, state)
            return true
        }
        state.timerState := "overtime"
        BroadcastHostStageNudge(cfg, state, "Time Up — Overtime (" FormatCountdownClock(state.timerRemainingSec) ")", "Timer", "EF4444")
        HostBridgeBroadcastMuteState(cfg, state)
        BroadcastHostRelayDirectorState(cfg, state)
        return true
    }
    if (prevRem == 121 && state.timerRemainingSec == 120) {
        BroadcastHostStageNudge(cfg, state, "2:00 Remaining", "Timer", "F59E0B")
        HostBridgeBroadcastMuteState(cfg, state)
        BroadcastHostRelayDirectorState(cfg, state)
        return true
    }
    if (Mod(Abs(state.timerRemainingSec), 5) == 0) {
        HostBridgeBroadcastMuteState(cfg, state)
        BroadcastHostRelayDirectorState(cfg, state)
    }
    return true
}

PresenterTimerTick(cfg, state) {
    if (!IsObject(state) || (state.timerState != "running" && state.timerState != "overtime")) {
        if (IsObject(state) && state.HasOwnProp("presenterTimerFn") && state.presenterTimerFn)
            SetTimer(state.presenterTimerFn, 0)
        return
    }
    StepHostPresenterTimerTick(cfg, state)
}

BroadcastHostStageNudge(cfg, state, message, sender := "Stage", accentHex := "F59E0B", opts := "") {
    msgClean := SubStr(Trim(String(message)), 1, 140)
    if (msgClean = "")
        return false
    senderClean := SubStr(Trim(String(sender)), 1, 40)
    if (senderClean = "")
        senderClean := "Stage"
    accClean := IsSet(NormalizeColorHex) ? NormalizeColorHex(accentHex, "F59E0B") : "F59E0B"
    if (IsSet(ShowStageNudgeBanner) && (!IsObject(state) || !state.HasOwnProp("suppressNudgeBanners") || !state.suppressNudgeBanners))
        ShowStageNudgeBanner(msgClean, accClean, 4500, senderClean)
    HostBridgeBroadcastStageNudge(cfg, state, msgClean, senderClean, accClean, opts)
    if (IsSet(SessionTimeline))
        SessionTimeline.Record("Intercom", "Stage Cue (" senderClean "): " msgClean, state)
    if (ShouldEnableHostInternetRelay(cfg)) {
        topic := GetInternetRelayTopic(cfg.HasOwnProp("InternetPairingCode") ? cfg.InternetPairingCode : "")
        if (topic != "") {
            safeMsg := StrReplace(StrReplace(msgClean, "|", "/"), ";", ",")
            safeSender := StrReplace(StrReplace(senderClean, "|", "/"), ";", ",")
            pkt := BuildOutboundRelayPacket(cfg, state, "host", "nudge", safeSender ";" safeMsg)
            mockWs := (IsObject(state) && state.HasOwnProp("relayMockWs") && IsObject(state.relayMockWs)) ? state.relayMockWs : ""
            PublishInternetRelayPacket(topic, pkt, GetEffectiveRelayBaseUrl(cfg), mockWs)
        }
    }
    return true
}

PublishHostRelaySlideSync(cfg, state, action, targetDeck := "all", slideIndex := 0, originDeviceId := "", cmdId := "", ttl := 1, mockWs := "") {
    if (!ShouldEnableHostInternetRelay(cfg) || !IsObject(cfg) || cfg.InternetPairingCode = "")
        return false
    topic := GetInternetRelayTopic(cfg.InternetPairingCode)
    if (topic = "")
        return false
    pw := cfg.HasOwnProp("obsPassword") ? cfg.obsPassword : ""
    pairCode := cfg.InternetPairingCode
    cid := (cmdId != "") ? cmdId : (IsSet(DualDeckSync) ? DualDeckSync.NextCmdId("rs") : ("rs-" A_TickCount))
    dataStr := action ";" targetDeck ";" Integer(slideIndex) ";" originDeviceId ";" cid ";" Integer(ttl)
    pkt := ShouldUseRelayEncryption(cfg, state)
        ? FormatEncryptedRelayPacket("host", "slide_sync", dataStr, pairCode, pw, state)
        : FormatRelayPacket("host", "slide_sync", dataStr, GetInternetRelayAuthToken(pairCode, pw))
    return PublishInternetRelayPacket(topic, pkt, GetEffectiveRelayBaseUrl(cfg), mockWs)
}

ExecuteHostRemotePptCommand(cfg, state, direction := "next") {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    isPrev := (StrLower(Trim(String(direction))) = "prev")
    fnProp := isPrev ? "pptPrevFn" : "pptNextFn"
    if (state.HasOwnProp(fnProp) && IsObject(state.%fnProp%)) {
        try {
            res := state.%fnProp%.Call()
            if (res != false && IsSet(SessionTimeline))
                SessionTimeline.Record("Slide", isPrev ? "Slide Previous" : "Slide Next", state, "Remote")
            return (res != false)
        } catch {
            return false
        }
    }
    if (!cfg.HasOwnProp("EnablePPT") || !cfg.EnablePPT)
        return false
    fb := TryDispatchFallbackSlideKey(isPrev ? "prev" : "next")
    return fb.handled
}

_DispatchHostRemoteControlSend(cfg, state, nextMuted) {
    obsOpen := WinExist("ahk_exe obs64.exe")
    appType := cfg.HasOwnProp("ConferencingApp") ? cfg.ConferencingApp : "Zoom"
    confSpec := GetConferencingWindowSpec(appType)
    confHk := GetActiveConferencingMuteHotkey(cfg)
    zoomOpen := WinExist(confSpec)
    obsCanSend := ((cfg.AudioRoutingMode == 1 || cfg.AudioRoutingMode == 3) && obsOpen && cfg.ObsMuteHotkey != "None" && cfg.ObsMuteHotkey != "")
    confCanSend := ((cfg.AudioRoutingMode == 2 || cfg.AudioRoutingMode == 3) && zoomOpen && confHk != "" && confHk != "None")
    sentObs := false
    sentConf := false
    if (cfg.AudioRoutingMode == 3 && (obsCanSend || confCanSend))
        _EngageSyncLock(state, "manual")
    if (obsCanSend)
        sentObs := ControlSendFast(cfg.ObsMuteHotkey, "ahk_exe obs64.exe")
    if (confCanSend)
        sentConf := ControlSendFast(confHk, confSpec)
    if (!sentObs && !sentConf && TryCoreAudioFallbackMute(cfg, state, nextMuted, "HostRemoteControlSend"))
        return true
    if (ShouldOptimisticallyFlipMute(cfg, state))
        SyncUIState(cfg, state, nextMuted)
    else
        BroadcastHostRelayMuteState(cfg, state)
    return true
}

IsLoopbackHost(host) {
    h := StrLower(Trim(String(host), " []"))
    return (h = "127.0.0.1" || h = "localhost" || h = "::1")
}

; Fast non-blocking (<1ms) local TCP listener check so closed localhost OBS/Host ports do not freeze the AHK UI thread for 2s in WinHttpSendRequest.
; Fails open (returns true) on unexpected Win32 API errors so non-standard network stacks remain functional.
IsLocalTcpPortListening(port) {
    try targetPort := Integer(port)
    catch
        return true
    if (targetPort < 1 || targetPort > 65535)
        return false
    v4Checked := false
    for af in [2, 23] {
        sz := 0
        rc := DllCall("iphlpapi\GetExtendedTcpTable", "Ptr", 0, "UInt*", &sz, "Int", 0, "UInt", af, "Int", 3, "UInt", 0, "UInt")
        if (rc == 232 || (rc == 0 && sz <= 4)) {
            if (af == 2)
                v4Checked := true
            continue
        }
        if (af == 23 && rc != 122)
            continue
        if (rc != 122 || sz < 4)
            return true
        buf := Buffer(sz, 0)
        rc := DllCall("iphlpapi\GetExtendedTcpTable", "Ptr", buf.Ptr, "UInt*", &sz, "Int", 0, "UInt", af, "Int", 3, "UInt", 0, "UInt")
        if (rc != 0)
            return (af == 2) ? true : (v4Checked ? false : true)
        if (af == 2)
            v4Checked := true
        cnt := NumGet(buf, 0, "UInt")
        rowSize := (af == 2) ? 24 : 56
        portOff := (af == 2) ? 8 : 20
        if (buf.Size < 4 + cnt * rowSize)
            return true
        Loop cnt {
            base := 4 + (A_Index - 1) * rowSize
            rawPort := NumGet(buf, base + portOff, "UInt")
            hostPort := ((rawPort & 0xFF) << 8) | ((rawPort >> 8) & 0xFF)
            if (hostPort == targetPort)
                return true
        }
    }
    return false
}

SendCloseRemoteSignal(cfg, state) {
    sentLan := false
    sentWan := false
    sentBridge := (HostBridgeBroadcastCloseRemote() > 0)

    obsPort := (IsObject(cfg) && cfg.HasOwnProp("ObsWsPort") && Integer(cfg.ObsWsPort) > 0) ? Integer(cfg.ObsWsPort) : 4455
    ; 1. Dispatch over active OBS WebSocket (LAN Mode)
    if (IsObject(state) && state.obsConnected && IsObject(state.obsWs)) {
        sentLan := SendObsBroadcastCloseRemote(state.obsWs)
    } else if (IsLocalTcpPortListening(obsPort)) {
        ; One-shot loopback connect to local OBS in case Host WS Sync is currently off
        try {
            tempBox := {ws: ""}
            CleanupTempWs() {
                SetTimer CleanupTempWs, 0
                if IsObject(tempBox.ws) {
                    try tempBox.ws.shutdown()
                    tempBox.ws := ""
                }
            }
            OnTempMsg(wsObj, raw) {
                m := (Type(raw) == "Buffer") ? StrGet(raw, "UTF-8") : String(raw)
                if RegExMatch(m, '"op"\s*:\s*0') {
                    authStr := ""
                    if (RegExMatch(m, '"salt"\s*:\s*"([^"]+)"', &mS) && RegExMatch(m, '"challenge"\s*:\s*"([^"]+)"', &mC)) {
                        sec := HashSHA256_Base64(cfg.obsPassword . mS[1])
                        resp := HashSHA256_Base64(sec . mC[1])
                        authStr := ',"authentication":"' resp '"'
                    }
                    TrySendWsText(wsObj, '{"op":1,"d":{"rpcVersion":1,"eventSubscriptions":0' authStr '}}')
                } else if RegExMatch(m, '"op"\s*:\s*2') {
                    SendObsBroadcastCloseRemote(wsObj)
                    SetTimer CleanupTempWs, -250
                }
            }
            tempBox.ws := WebSocket("ws://127.0.0.1:" obsPort, {
                message: OnTempMsg,
                close: (wsObj, st, re) => CleanupTempWs()
            }, true, "", 1000)
            SetTimer CleanupTempWs, -1200
            sentLan := true
        }
    }

    ; 2. Also dispatch over Internet Relay if Internet Pairing Code is configured
    if (IsObject(cfg) && cfg.HasOwnProp("InternetPairingCode") && cfg.InternetPairingCode != "") {
        topic := GetInternetRelayTopic(cfg.InternetPairingCode)
        mockWs := (IsObject(state) && state.HasOwnProp("relayMockWs") && IsObject(state.relayMockWs)) ? state.relayMockWs : ""
        if (topic != "")
            sentWan := PublishInternetRelayPacket(topic, BuildOutboundRelayPacket(cfg, state, "host", "close_remote", "1"), GetEffectiveRelayBaseUrl(cfg), mockWs)
    }

    return (sentLan || sentWan || sentBridge)
}

FormatPassthroughHook(hk) {
    return "~$" StripHotkeyModifiers(hk)
}

ConnectToOBS(cfg, state) {
    SetTimer state.obsTimerFn, 0
    if (!cfg.EnableWS || state.obsConnected)
        return

    if IsObject(state.obsWs) {
        try state.obsWs.shutdown()
        state.obsWs := ""
    }

    obsHost := (IsObject(cfg) && cfg.HasOwnProp("ObsWsHost") && Trim(cfg.ObsWsHost) != "") ? Trim(cfg.ObsWsHost) : "127.0.0.1"
    obsPort := (IsObject(cfg) && cfg.HasOwnProp("ObsWsPort") && Integer(cfg.ObsWsPort) > 0) ? Integer(cfg.ObsWsPort) : 4455
    if ((obsHost = "127.0.0.1" || obsHost = "localhost") && !IsLocalTcpPortListening(obsPort)) {
        if (cfg.EnableWS)
            SetTimer state.obsTimerFn, -UIConstants.OBS_RECONNECT_MS
        return
    }

    try {
        state.obsWs := WebSocket("ws://" obsHost ":" obsPort, {
            message: HandleObsMessage.Bind(cfg, state),
            close: HandleObsClose.Bind(cfg, state)
        }, true, "", 2000)
    } catch {
        state.obsWs := ""
        if (cfg.EnableWS)
            SetTimer state.obsTimerFn, -UIConstants.OBS_RECONNECT_MS
    }
}

ApplyHostObsCredentialsChange(cfg, state, oldPw, oldMic := "") {
    if (!IsObject(cfg))
        return false
    pwChanged := (String(cfg.obsPassword) !== String(oldPw))
    micChanged := (oldMic != "" && String(cfg.targetMicName) !== String(oldMic))
    if (!pwChanged && !micChanged)
        return false
    if (IsSet(DiagnosticLogger))
        try DiagnosticLogger.RecordBreadcrumb("OBS", "CredentialsChangedReconnect", "pw=" (pwChanged ? 1 : 0) " mic=" (micChanged ? 1 : 0))
    if (IsObject(state) && cfg.HasOwnProp("EnableWS") && cfg.EnableWS) {
        if (state.HasOwnProp("obsWs") && IsObject(state.obsWs)) {
            SafeCloseWebSocketDeferred(state.obsWs, 40)
            state.obsWs := ""
        }
        if (state.HasOwnProp("obsConnected"))
            state.obsConnected := false
        if (state.HasOwnProp("obsTimerFn") && state.obsTimerFn)
            SetTimer(state.obsTimerFn, -100)
    }
    if (IsSet(HostBridgeBroadcastObsFallback))
        try HostBridgeBroadcastObsFallback(cfg)
    if (IsObject(state))
        try BroadcastHostRelayMuteState(cfg, state)
    return true
}

HandleObsClose(cfg, state, ws, status, reason) {
    if IsObject(ws)
        try ws.shutdown()
    if (IsObject(ws) && IsObject(state.obsWs) && state.obsWs != ws)
        return
    if (state.obsWs == ws)
        state.obsWs := ""

    if (!cfg.EnableWS)
        return

    if (!state.obsConnected) {
        if (status == 4009) {
            SetTimer state.obsTimerFn, 0
            newPw := PromptForPassword("OBS WebSocket authentication failed or a password is required.`n`nEnter your OBS WebSocket password (or close to disable WebSocket Sync):")
            if (newPw != "") {
                cfg.obsPassword := newPw
                cfg.Write("Settings", "ObsPassword", newPw)
                if (IsSet(HostBridgeBroadcastObsFallback))
                    try HostBridgeBroadcastObsFallback(cfg)
                BroadcastHostRelayMuteState(cfg, state)
                if state.HasOwnProp("refreshHelpFn") && state.refreshHelpFn
                    try state.refreshHelpFn.Call()
                SetTimer state.obsTimerFn, -100
            } else {
                cfg.obsPassword := ""
                cfg.Write("Settings", "ObsPassword", "")
                cfg.EnableWS := false
                cfg.WriteBool("Settings", "EnableWS", false)
                BroadcastHostRelayMuteState(cfg, state)
                if (state.HasOwnProp("rebuildTrayFn") && state.rebuildTrayFn)
                    try state.rebuildTrayFn.Call()
                UpdateZoomMonitorTimer(cfg, state)
                RefreshHudAppearance(cfg, state)
                if state.HasOwnProp("refreshHelpFn") && state.refreshHelpFn
                    try state.refreshHelpFn.Call()
            }
            return
        }
        SetTimer state.obsTimerFn, -UIConstants.OBS_RECONNECT_MS
        return
    }

    state.obsConnected := false
    state.obsMicPeak := -1.0
    state.obsMicPeakTick := 0
    state._obsMicPeakConsumed := true
    state._lastObsMeterParseTick := 0
    state.recordDirectory := ""
    state.streamDropWarn := false
    if (state.HasOwnProp("obsRecState") && state.obsRecState == 1) {
        state.obsCrashedRecWarn := true
        if (IsSet(ShowStageNudgeBanner) && (!state.HasOwnProp("suppressNudgeBanners") || !state.suppressNudgeBanners))
            ShowStageNudgeBanner("OBS Disconnected unexpectedly while Recording was active!", "EF4444", 5500, "OBS Guard")
        if (IsSet(DiagnosticLogger))
            try DiagnosticLogger.RecordBreadcrumb("Safety", "ObsCrashedDuringRec", "OBS WS closed during obsRecState=1")
    }
    state._forgotRecSinceTick := 0
    state._streamDropSinceTick := 0
    state._streamDropBackupTriggered := false
    SyncRecState(cfg, state, 0)
    SyncStreamState(cfg, state, 0)
    SyncVCamState(cfg, state, false)
    SyncStudioState(cfg, state, false)
    SyncSceneState(cfg, state, "Scene")
    if (IsSet(StopSceneFreezeMonitor))
        try StopSceneFreezeMonitor(state, cfg)
    state.previewSceneName := ""
    state.previousProgramScene := ""
    state.sceneList := []
    if state.HasOwnProp("refreshHelpFn") && state.refreshHelpFn
        try state.refreshHelpFn.Call()
    SetTimer state.obsTimerFn, -UIConstants.OBS_RECONNECT_MS
}

RequestObsInputList(ws := "", state := "") {
    if (!IsObject(ws) && IsObject(state) && state.HasOwnProp("obsWs"))
        ws := state.obsWs
    if (!IsObject(ws))
        return false
    if (IsObject(state) && state.HasOwnProp("obsConnected") && !state.obsConnected)
        return false
    return SendObsRequest(ws, "GetInputList", "InitInputList")
}

IsObsAudioInputKind(kind) {
    k := StrLower(Trim(String(kind)))
    if (k = "")
        return false
    static knownAudioKinds := Map(
        "wasapi_input_capture", true,
        "wasapi_output_capture", true,
        "coreaudio_input_capture", true,
        "coreaudio_output_capture", true,
        "pulse_input_capture", true,
        "pulse_output_capture", true,
        "alsa_input_capture", true,
        "jack_input_capture", true,
        "oss_input_capture", true,
        "asio_input_capture", true,
        "dshow_input", true,
        "ffmpeg_source", true,
        "vlc_source", true,
        "ndi_source", true
    )
    if (knownAudioKinds.Has(k))
        return true
    return (InStr(k, "audio") || InStr(k, "input_capture") || InStr(k, "output_capture"))
}

ParseObsInputList(rawMsg) {
    allInputs := []
    audioInputs := []
    seenAll := Map()
    seenAudio := Map()
    pos := 1
    while (pos := RegExMatch(rawMsg, "\{[^{}]*\}", &objMatch, pos)) {
        objTxt := objMatch[0]
        if (RegExMatch(objTxt, '"inputName"\s*:\s*"((?:[^"\\]|\\.)*)"', &mName)) {
            name := UnescapeJsonStr(mName[1])
            kind := ""
            if (RegExMatch(objTxt, '"inputKind"\s*:\s*"((?:[^"\\]|\\.)*)"', &mKind))
                kind := UnescapeJsonStr(mKind[1])
            if (name != "" && !seenAll.Has(name)) {
                seenAll[name] := true
                allInputs.Push(name)
            }
            if (name != "" && IsObsAudioInputKind(kind) && !seenAudio.Has(name)) {
                seenAudio[name] := true
                audioInputs.Push(name)
            }
        }
        pos += objMatch.Len
    }
    return { all: allInputs, audio: audioInputs }
}

ParseObsSceneList(rawMsg) {
    scenes := []
    seen := Map()
    pos := 1
    while (pos := RegExMatch(rawMsg, '"sceneName"\s*:\s*"((?:[^"\\]|\\.)*)"', &m, pos)) {
        name := UnescapeJsonStr(m[1])
        if (name != "" && !seen.Has(name)) {
            scenes.Push(name)
            seen[name] := true
        }
        pos += m.Len
    }
    if (scenes.Length > 1) {
        rev := []
        Loop scenes.Length
            rev.Push(scenes[scenes.Length - A_Index + 1])
        return rev
    }
    return scenes
}

PollStreamStatus(cfg, state) {
    if (!cfg.EnableWS || !state.obsConnected || !IsObject(state.obsWs) || state.streamState == 0) {
        if (IsObject(state)) {
            state._streamTimerRunning := false
            if (state.HasOwnProp("streamTimerFn") && state.streamTimerFn)
                SetTimer(state.streamTimerFn, 0)
        }
        return
    }
    SendObsRequest(state.obsWs, "GetStreamStatus", "PollStreamStatus")
}

GetObsEventSubscriptions(cfg := "") {
    if (!IsObject(cfg))
        return 2047 | 65536
    deadWatch := (!cfg.HasOwnProp("EnableDeadMicWatchdog") || cfg.EnableDeadMicWatchdog)
    voiceWatch := (cfg.HasOwnProp("EnableVoiceWhileMutedAlert") && cfg.EnableVoiceWhileMutedAlert)
    clipWatch := (cfg.HasOwnProp("EnableAudioClippingAlert") && cfg.EnableAudioClippingAlert)
    recPausedWatch := (cfg.HasOwnProp("EnableRecPausedReminder") && cfg.EnableRecPausedReminder)
    notRecWatch := (cfg.HasOwnProp("EnableNotRecordingReminder") && cfg.EnableNotRecordingReminder)
    return (deadWatch || voiceWatch || clipWatch || recPausedWatch || notRecWatch) ? (2047 | 65536) : 2047
}

UpdateObsEventSubscriptions(cfg, state) {
    if (!IsObject(state) || !state.HasOwnProp("obsConnected") || !state.obsConnected)
        return false
    if (!state.HasOwnProp("obsWs") || !IsObject(state.obsWs))
        return false
    subs := GetObsEventSubscriptions(cfg)
    return TrySendWsText(state.obsWs, '{"op":3,"d":{"eventSubscriptions":' subs '}}')
}

; #12 Dual-metric OBS InputVolumeMeters parser:
; OBS tuple per channel is [magnitude, postFaderPeak, inputPeak] -> 1-based AHK [1]=mag, [2]=postFaderPeak, [3]=inputPeak (pre-fader/pre-mute!)
; Supports exact-first + case-insensitive fallback matching on inputName.
ParseObsInputVolumeMeterLevels(rawJson, targetMicName) {
    mic := Trim(String(targetMicName))
    if (mic = "" || !InStr(rawJson, '"InputVolumeMeters"'))
        return { ok: false, postFader: -1.0, inputPeak: -1.0 }
    needle := '"' EscapeJsonStr(mic) '"'
    namePos := 0
    if (InStr(rawJson, needle, true)) {
        safeNeedle := StrReplace(needle, "\E", "\E\\E\Q")
        namePos := RegExMatch(rawJson, '"inputName"\s*:\s*\Q' safeNeedle '\E')
    }
    if (!namePos && InStr(rawJson, needle, false)) {
        safeNeedle := StrReplace(needle, "\E", "\E\\E\Q")
        namePos := RegExMatch(rawJson, 'i)"inputName"\s*:\s*\Q' safeNeedle '\E')
    }
    if (!namePos)
        return { ok: false, postFader: -1.0, inputPeak: -1.0 }

    ; Locate enclosing {...} object around this input ignoring braces inside JSON strings
    rawLen := StrLen(rawJson)
    objStart := 0
    depth := 0
    inQuotes := false
    i := namePos - 1
    while (i >= 1) {
        ch := SubStr(rawJson, i, 1)
        if (ch = '"') {
            bs := 0
            k := i - 1
            while (k >= 1 && SubStr(rawJson, k, 1) = "\") {
                bs += 1
                k -= 1
            }
            if ((bs & 1) = 0)
                inQuotes := !inQuotes
        } else if (!inQuotes) {
            if (ch = "}")
                depth += 1
            else if (ch = "{") {
                if (depth = 0) {
                    objStart := i
                    break
                }
                depth -= 1
            }
        }
        i -= 1
    }
    if (!objStart)
        return { ok: false, postFader: -1.0, inputPeak: -1.0 }
    objEnd := 0
    depth := 0
    inQuotes := false
    i := objStart
    while (i <= rawLen) {
        ch := SubStr(rawJson, i, 1)
        if (inQuotes) {
            if (ch = "\" && i + 1 <= rawLen) {
                i += 2
                continue
            }
            if (ch = '"')
                inQuotes := false
        } else {
            if (ch = '"') {
                inQuotes := true
            } else if (ch = "{") {
                depth += 1
            } else if (ch = "}") {
                depth -= 1
                if (depth = 0) {
                    objEnd := i
                    break
                }
            }
        }
        i += 1
    }
    if (!objEnd || objEnd <= objStart)
        return { ok: false, postFader: -1.0, inputPeak: -1.0 }

    objSlice := SubStr(rawJson, objStart, objEnd - objStart + 1)
    if (!RegExMatch(objSlice, '"inputLevelsMul"\s*:\s*\[', &mHdr))
        return { ok: false, postFader: -1.0, inputPeak: -1.0 }
    startIdx := mHdr.Pos + mHdr.Len
    depth := 1
    pos := startIdx
    sliceLen := StrLen(objSlice)
    while (pos <= sliceLen && depth > 0) {
        ch := SubStr(objSlice, pos, 1)
        if (ch = "[")
            depth += 1
        else if (ch = "]")
            depth -= 1
        pos += 1
    }
    if (depth != 0)
        return { ok: false, postFader: -1.0, inputPeak: -1.0 }
    inner := Trim(SubStr(objSlice, startIdx, Max(0, (pos - 1) - startIdx)))
    if (inner = "")
        return { ok: true, postFader: 0.0, inputPeak: 0.0 }

    maxPost := 0.0
    maxInput := 0.0
    foundChannel := false
    chPos := 1
    while (RegExMatch(inner, "\[(.*?)\]", &mCh, chPos)) {
        chPos := mCh.Pos + mCh.Len
        foundChannel := true
        vals := StrSplit(mCh[1], ",")
        rawPost := (vals.Length >= 2) ? Trim(vals[2]) : (vals.Length >= 1 ? Trim(vals[1]) : "")
        if (rawPost != "" && IsNumber(rawPost)) {
            pk := Float(rawPost)
            if (pk > maxPost)
                maxPost := pk
        }
        rawIn := (vals.Length >= 3) ? Trim(vals[3]) : rawPost
        if (rawIn != "" && IsNumber(rawIn)) {
            ipk := Float(rawIn)
            if (ipk > maxInput)
                maxInput := ipk
        }
    }
    return { ok: true, postFader: foundChannel ? maxPost : 0.0, inputPeak: foundChannel ? maxInput : 0.0 }
}

ParseObsInputVolumeMeterPeak(rawJson, targetMicName) {
    res := ParseObsInputVolumeMeterLevels(rawJson, targetMicName)
    return res.ok ? res.postFader : -1.0
}

HandleObsMessage(cfg, state, ws, rawMsg) {
    if (IsObject(ws) && IsObject(state.obsWs) && ws != state.obsWs)
        return
    msg := (Type(rawMsg) == "Buffer") ? StrGet(rawMsg, "UTF-8") : String(rawMsg)

    ; High-frequency (20Hz) OBS InputVolumeMeters fast-path: short-circuit BEFORE any logging or generic parsing
    if (InStr(msg, '"InputVolumeMeters"')) {
        wantMeters := IsObject(cfg) && ((!cfg.HasOwnProp("EnableDeadMicWatchdog") || cfg.EnableDeadMicWatchdog)
            || (cfg.HasOwnProp("EnableVoiceWhileMutedAlert") && cfg.EnableVoiceWhileMutedAlert)
            || (cfg.HasOwnProp("EnableAudioClippingAlert") && cfg.EnableAudioClippingAlert)
            || (cfg.HasOwnProp("EnableRecPausedReminder") && cfg.EnableRecPausedReminder)
            || (cfg.HasOwnProp("EnableNotRecordingReminder") && cfg.EnableNotRecordingReminder))
        if (wantMeters && IsObject(state)) {
            nowMs := A_TickCount
            if (!state.HasOwnProp("_lastObsMeterParseTick") || (nowMs - state._lastObsMeterParseTick) >= 250) {
                state._lastObsMeterParseTick := nowMs
                lv := ParseObsInputVolumeMeterLevels(msg, cfg.targetMicName)
                if (lv.ok) {
                    consumed := !state.HasOwnProp("_obsMicPeakConsumed") || state._obsMicPeakConsumed
                    curPk := state.HasOwnProp("obsMicPeak") ? Float(state.obsMicPeak) : -1.0
                    if (consumed || lv.postFader > curPk)
                        state.obsMicPeak := lv.postFader
                    consumedIn := !state.HasOwnProp("_obsMicInputPeakConsumed") || state._obsMicInputPeakConsumed
                    curIn := state.HasOwnProp("obsMicInputPeak") ? Float(state.obsMicInputPeak) : -1.0
                    if (consumedIn || lv.inputPeak > curIn)
                        state.obsMicInputPeak := lv.inputPeak
                    state._obsMicPeakConsumed := false
                    state._obsMicInputPeakConsumed := false
                    state.obsMicPeakTick := nowMs
                    if (IsSet(EvaluateAudioClippingWatchdog)) {
                        clipPeak := Max(Float(lv.postFader), Float(lv.inputPeak))
                        EvaluateAudioClippingWatchdog(cfg, state, clipPeak, true, nowMs)
                    }
                }
            }
        }
        return
    }

    if (!RegExMatch(msg, '"op"\s*:\s*(\d+)', &matchOp))
        return
    opCode := Integer(matchOp[1])

    if (opCode == 0) {
        authString := ""
        if (RegExMatch(msg, '"salt"\s*:\s*"([^"]+)"', &matchSalt) && RegExMatch(msg, '"challenge"\s*:\s*"([^"]+)"', &matchChallenge)) {
            salt := matchSalt[1]
            challenge := matchChallenge[1]

            secret := HashSHA256_Base64(cfg.obsPassword . salt)
            authResponse := HashSHA256_Base64(secret . challenge)
            authString := ',"authentication":"' authResponse '"'
        }

        subs := GetObsEventSubscriptions(cfg)
        identifyJson := '{"op":1,"d":{"rpcVersion":1,"eventSubscriptions":' subs authString '}}'
        TrySendWsText(ws, identifyJson)
    }
    else if (opCode == 2) {
        if (IsObject(state) && state.HasOwnProp("obsTimerFn") && IsObject(state.obsTimerFn))
            SetTimer state.obsTimerFn, 0
        state.obsConnected := true
        state.obsCrashedRecWarn := false
        _RecoverOrphanSceneResetItems(cfg, state)
        escMic := EscapeJsonStr(cfg.targetMicName)
        SendObsRequest(ws, "GetInputMute", "InitState", '{"inputName":"' escMic '"}')
        SendObsRequest(ws, "GetInputSettings", "InitTargetMicSettings", '{"inputName":"' escMic '"}')
        if (IsSet(AudioMeter) && AudioMeter.HasMethod("SetTargetDeviceHint"))
            try AudioMeter.SetTargetDeviceHint(state.HasOwnProp("obsTargetMicDeviceId") ? state.obsTargetMicDeviceId : "", cfg.targetMicName, cfg.HasOwnProp("AudioRoutingMode") ? cfg.AudioRoutingMode : 1)
        SendObsRequest(ws, "GetRecordStatus", "InitRecState")
        SendObsRequest(ws, "GetRecordDirectory", "InitRecordDir")
        SendObsRequest(ws, "GetStudioModeEnabled", "InitStudioState")
        SendObsRequest(ws, "GetCurrentProgramScene", "InitSceneState")
        SendObsRequest(ws, "GetCurrentPreviewScene", "InitPreviewSceneState")
        SendObsRequest(ws, "GetSceneList", "InitSceneList")
        SendObsRequest(ws, "GetStreamStatus", "InitStreamState")
        SendObsRequest(ws, "GetVirtualCamStatus", "InitVCamState")
        RequestObsInputList(ws)
        if (IsSet(StartSceneFreezeMonitor))
            try StartSceneFreezeMonitor(cfg, state)
        if (!(state.HasOwnProp("hasEverConnectedObsThisRun") && state.hasEverConnectedObsThisRun)) {
            state.hasEverConnectedObsThisRun := true
            if (IsObject(cfg) && cfg.HasOwnProp("AutoMuteOnFirstObsConnect") && cfg.AutoMuteOnFirstObsConnect) {
                if (IsSet(DiagnosticLogger))
                    try DiagnosticLogger.RecordBreadcrumb("Safety", "AutoMuteOnFirstObsConnect", "first OBS Identified")
                ExecuteHostRemoteSetMute(cfg, state, true)
            }
        }
        if state.HasOwnProp("refreshHelpFn") && state.refreshHelpFn
            try state.refreshHelpFn.Call()
    }
    else if (opCode == 5) {
        if (RegExMatch(msg, '"eventType"\s*:\s*"InputMuteStateChanged"')) {
            if (RegExMatch(msg, '"inputName"\s*:\s*"((?:[^"\\]|\\.)*)"', &matchInput) && UnescapeJsonStr(matchInput[1]) == cfg.targetMicName) {
                if (RegExMatch(msg, '"inputMuted"\s*:\s*(true|false)', &matchMuted)) {
                    isMutedOBS := (matchMuted[1] == "true")
                    SyncUIState(cfg, state, isMutedOBS)
                    PushObsMuteToZoom(cfg, state, isMutedOBS)
                }
            }
        }
        else if (InStr(msg, '"eventType":"RecordStateChanged"') || InStr(msg, '"eventType": "RecordStateChanged"')) {
            if (RegExMatch(msg, '"outputState"\s*:\s*"([^"]+)"', &matchRecOut)) {
                outState := matchRecOut[1]
                if (outState = "OBS_WEBSOCKET_OUTPUT_STARTED" || outState = "OBS_WEBSOCKET_OUTPUT_RESUMED") {
                    SyncRecState(cfg, state, 1)
                    if (IsObject(ws))
                        SendObsRequest(ws, "GetRecordStatus", "SyncRecStatus")
                } else if (outState = "OBS_WEBSOCKET_OUTPUT_PAUSED") {
                    SyncRecState(cfg, state, 2)
                    if (IsObject(ws))
                        SendObsRequest(ws, "GetRecordStatus", "SyncRecStatus")
                } else if (outState = "OBS_WEBSOCKET_OUTPUT_STOPPED") {
                    SyncRecState(cfg, state, 0)
                    if (IsSet(SessionTimeline))
                        try SessionTimeline.AutoExportSidecars(state)
                }
            }
        }
        else if (InStr(msg, '"eventType":"StreamStateChanged"') || InStr(msg, '"eventType": "StreamStateChanged"')) {
            if (RegExMatch(msg, '"outputActive"\s*:\s*(true|false)', &matchStrmAct)) {
                active := (matchStrmAct[1] == "true")
                reconn := InStr(msg, "OBS_WEBSOCKET_OUTPUT_RECONNECTING") != 0
                SyncStreamState(cfg, state, reconn ? 2 : (active ? 1 : 0), 0.0, state.HasOwnProp("streamSkippedFrames") ? state.streamSkippedFrames : 0, reconn)
            }
        }
        else if (InStr(msg, '"eventType":"VirtualcamStateChanged"') || InStr(msg, '"eventType": "VirtualcamStateChanged"')) {
            if (RegExMatch(msg, '"outputActive"\s*:\s*(true|false)', &matchVcAct)) {
                SyncVCamState(cfg, state, matchVcAct[1] == "true")
            }
        }
        else if (InStr(msg, '"eventType":"StudioModeStateChanged"') || InStr(msg, '"eventType": "StudioModeStateChanged"')) {
            if (RegExMatch(msg, '"studioModeEnabled"\s*:\s*(true|false)', &matchStudio)) {
                isStudio := (matchStudio[1] == "true")
                SyncStudioState(cfg, state, isStudio)
                if (isStudio && IsObject(ws))
                    SendObsRequest(ws, "GetCurrentPreviewScene", "InitPreviewSceneState")
            }
        }
        else if (InStr(msg, '"eventType":"CurrentProgramSceneChanged"') || InStr(msg, '"eventType": "CurrentProgramSceneChanged"')) {
            if (RegExMatch(msg, '"sceneName"\s*:\s*"((?:[^"\\]|\\.)*)"', &matchScene)) {
                SyncSceneState(cfg, state, UnescapeJsonStr(matchScene[1]))
                if (IsSet(NotifyFreezeMonitorSceneChanged))
                    try NotifyFreezeMonitorSceneChanged(state, cfg)
                RefreshObsFreezeFilterState(cfg, state)
            }
        }
        else if (InStr(msg, '"eventType":"SceneItemEnableStateChanged"') || InStr(msg, '"eventType": "SceneItemEnableStateChanged"')
            || InStr(msg, '"eventType":"SourceFilterCreated"') || InStr(msg, '"eventType": "SourceFilterCreated"')
            || InStr(msg, '"eventType":"SourceFilterRemoved"') || InStr(msg, '"eventType": "SourceFilterRemoved"')) {
            if (InStr(msg, '"SceneItemEnableStateChanged"') && IsSet(InvalidateFreezeMonitorTargetCache))
                try InvalidateFreezeMonitorTargetCache(state)
            RefreshObsFreezeFilterState(cfg, state)
        }
        else if (InStr(msg, '"eventType":"SourceFilterEnableStateChanged"') || InStr(msg, '"eventType": "SourceFilterEnableStateChanged"')) {
            _HandleObsSourceFilterEnableEvent(cfg, state, msg)
        }
        else if (InStr(msg, '"eventType":"CurrentPreviewSceneChanged"') || InStr(msg, '"eventType": "CurrentPreviewSceneChanged"')) {
            if (RegExMatch(msg, '"currentPreviewSceneName"\s*:\s*"((?:[^"\\]|\\.)*)"', &matchPrevScene) || RegExMatch(msg, '"sceneName"\s*:\s*"((?:[^"\\]|\\.)*)"', &matchPrevScene)) {
                state.previewSceneName := UnescapeJsonStr(matchPrevScene[1])
            }
        }
        else if (InStr(msg, '"eventType":"SceneListChanged"') || InStr(msg, '"eventType": "SceneListChanged"')) {
            parsedScenes := ParseObsSceneList(msg)
            if (parsedScenes.Length > 0) {
                state.sceneList := parsedScenes
                HostBridgeBroadcastMuteState(cfg, state)
                BroadcastHostRelayDirectorState(cfg, state)
            } else if IsObject(ws) {
                SendObsRequest(ws, "GetSceneList", "InitSceneList")
            }
        }
    }
    else if (opCode == 7) {
        if (InStr(msg, '"requestId":"InitState"') || InStr(msg, '"requestId": "InitState"')
            || InStr(msg, '"requestId":"ReconcileObsMute"') || InStr(msg, '"requestId": "ReconcileObsMute"')) {
            if (RegExMatch(msg, '"result"\s*:\s*false')) {
                if (InStr(msg, "InitState"))
                    TrayTip("Audio source '" cfg.targetMicName "' was not found in OBS Studio.", "PresenterSync", 2)
                else if (IsSet(RollbackHostOptimisticMute))
                    RollbackHostOptimisticMute(cfg, state, "OBS rejected mute query")
            } else if (RegExMatch(msg, '"inputMuted"\s*:\s*(true|false)', &matchMuted)) {
                isMutedOBS := (matchMuted[1] == "true")
                PushObsMuteToZoom(cfg, state, isMutedOBS)
                SyncUIState(cfg, state, isMutedOBS, false)
                BroadcastHostRelayMuteState(cfg, state)
            }
        }
        else if (InStr(msg, '"requestId":"InitTargetMicSettings"') || InStr(msg, '"requestId": "InitTargetMicSettings"')) {
            if (!RegExMatch(msg, '"result"\s*:\s*false')) {
                obsDevId := ""
                if (RegExMatch(msg, '"device_id"\s*:\s*"((?:[^"\\]|\\.)*)"', &mDevId))
                    obsDevId := UnescapeJsonStr(mDevId[1])
                state.obsTargetMicDeviceId := (StrLower(Trim(obsDevId)) = "default") ? "" : Trim(obsDevId)
                if (IsSet(AudioMeter) && AudioMeter.HasMethod("SetTargetDeviceHint"))
                    try AudioMeter.SetTargetDeviceHint(state.obsTargetMicDeviceId, cfg.targetMicName, cfg.HasOwnProp("AudioRoutingMode") ? cfg.AudioRoutingMode : 1)
            }
        }
        else if (InStr(msg, '"requestId":"HostClickerMute"') || InStr(msg, '"requestId": "HostClickerMute"')
            || InStr(msg, '"requestId":"HostRemoteSetMute"') || InStr(msg, '"requestId": "HostRemoteSetMute"')
            || InStr(msg, '"requestId":"RemoteClickerMute"') || InStr(msg, '"requestId": "RemoteClickerMute"')
            || InStr(msg, '"requestId":"RemoteClickerSetMute"') || InStr(msg, '"requestId": "RemoteClickerSetMute"')) {
            if (RegExMatch(msg, '"result"\s*:\s*false')) {
                if (IsSet(ShowCaptureSafeMicroToast))
                    ShowCaptureSafeMicroToast("PresenterSync: Audio source '" cfg.targetMicName "' not found in OBS", 2500)
                if (IsSet(RollbackHostOptimisticMute))
                    RollbackHostOptimisticMute(cfg, state, "OBS returned an error")
            }
        }
        else if (InStr(msg, '"requestId":"HostSceneTransition"') || InStr(msg, '"requestId": "HostSceneTransition"')) {
            if (RegExMatch(msg, '"result"\s*:\s*false')) {
                if (IsSet(DiagnosticLogger))
                    DiagnosticLogger.RecordBreadcrumb("OBS", "HostSceneTransitionFailed", SubStr(msg, 1, 200))
                if (!IsSet(g_IsTestMode) || !g_IsTestMode) {
                    if (IsSet(ShowCaptureSafeMicroToast))
                        ShowCaptureSafeMicroToast("PresenterSync: OBS scene transition failed (check Studio Mode / scenes)", 2500)
                }
            }
        }
        else if (InStr(msg, '"requestId":"InitRecState"') || InStr(msg, '"requestId": "InitRecState"')
            || InStr(msg, '"requestId":"SyncRecStatus"') || InStr(msg, '"requestId": "SyncRecStatus"')
            || InStr(msg, '"requestId":"PollRecStatus"') || InStr(msg, '"requestId": "PollRecStatus"')) {
            if (RegExMatch(msg, '"outputActive"\s*:\s*(true|false)', &matchActive)) {
                active := (matchActive[1] == "true")
                paused := false
                if (RegExMatch(msg, '"outputPaused"\s*:\s*(true|false)', &matchPaused))
                    paused := (matchPaused[1] == "true")
                durMs := -1
                if (RegExMatch(msg, '"outputDuration"\s*:\s*(\d+)', &matchDur))
                    durMs := Integer(matchDur[1])
                SyncRecState(cfg, state, active ? (paused ? 2 : 1) : 0, durMs)
                if (RegExMatch(msg, '"outputBytes"\s*:\s*(\d+)', &matchBytes) && IsSet(EvaluateRecStallWatchdog))
                    EvaluateRecStallWatchdog(cfg, state, Integer(matchBytes[1]), active && !paused)
            }
        }
        else if (InStr(msg, '"requestId":"PollObsStats"') || InStr(msg, '"requestId": "PollObsStats"')) {
            if (!RegExMatch(msg, '"result"\s*:\s*false')) {
                fps := RegExMatch(msg, '"activeFps"\s*:\s*([\d.]+)', &mFps) ? Float(mFps[1]) : 0.0
                rSkip := RegExMatch(msg, '"renderSkippedFrames"\s*:\s*(\d+)', &mRs) ? Integer(mRs[1]) : 0
                oSkip := RegExMatch(msg, '"outputSkippedFrames"\s*:\s*(\d+)', &mOs) ? Integer(mOs[1]) : 0
                avgMs := RegExMatch(msg, '"averageFrameRenderTime"\s*:\s*([\d.]+)', &mAvg) ? Float(mAvg[1]) : 0.0
                if (IsSet(EvaluateEncoderOverloadWatchdog))
                    EvaluateEncoderOverloadWatchdog(cfg, state, fps, rSkip, oSkip, avgMs)
            }
        }
        else if (InStr(msg, '"requestId":"InitRecordDir"') || InStr(msg, '"requestId": "InitRecordDir"')) {
            if (RegExMatch(msg, '"recordDirectory"\s*:\s*"((?:[^"\\]|\\.)*)"', &matchRecDir))
                state.recordDirectory := UnescapeJsonStr(matchRecDir[1])
        }
        else if (InStr(msg, '"requestId":"InitStreamState"') || InStr(msg, '"requestId": "InitStreamState"')
            || InStr(msg, '"requestId":"PollStreamStatus"') || InStr(msg, '"requestId": "PollStreamStatus"')) {
            if (RegExMatch(msg, '"outputActive"\s*:\s*(true|false)', &matchStrmAct)) {
                active := (matchStrmAct[1] == "true")
                reconn := false
                if (RegExMatch(msg, '"outputReconnecting"\s*:\s*(true|false)', &matchReconn))
                    reconn := (matchReconn[1] == "true")
                cong := 0.0
                if (RegExMatch(msg, '"outputCongestion"\s*:\s*([0-9.]+)', &matchCong))
                    cong := Float(matchCong[1])
                skipped := 0
                if (RegExMatch(msg, '"outputSkippedFrames"\s*:\s*(\d+)', &matchSkip))
                    skipped := Integer(matchSkip[1])
                bytesOut := -1
                if (RegExMatch(msg, '"outputBytes"\s*:\s*(\d+)', &matchBytesOut))
                    bytesOut := Integer(matchBytesOut[1])
                durMs := -1
                if (RegExMatch(msg, '"outputDuration"\s*:\s*(\d+)', &matchStrmDur))
                    durMs := Integer(matchStrmDur[1])
                totFrames := -1
                if (RegExMatch(msg, '"outputTotalFrames"\s*:\s*(\d+)', &matchTotFrm))
                    totFrames := Integer(matchTotFrm[1])
                SyncStreamState(cfg, state, reconn ? 2 : (active ? 1 : 0), cong, skipped, reconn, bytesOut, durMs, totFrames)
            }
        }
        else if (InStr(msg, '"requestId":"InitVCamState"') || InStr(msg, '"requestId": "InitVCamState"')) {
            if (RegExMatch(msg, '"outputActive"\s*:\s*(true|false)', &matchVcAct)) {
                SyncVCamState(cfg, state, matchVcAct[1] == "true")
            }
        }
        else if (InStr(msg, '"requestId":"InitStudioState"') || InStr(msg, '"requestId": "InitStudioState"')) {
            if (RegExMatch(msg, '"studioModeEnabled"\s*:\s*(true|false)', &matchStudio)) {
                isStudio := (matchStudio[1] == "true")
                SyncStudioState(cfg, state, isStudio)
                if (isStudio && IsObject(ws))
                    SendObsRequest(ws, "GetCurrentPreviewScene", "InitPreviewSceneState")
            }
        }
        else if (InStr(msg, '"requestId":"InitSceneState"') || InStr(msg, '"requestId": "InitSceneState"')) {
            if (RegExMatch(msg, '"currentProgramSceneName"\s*:\s*"((?:[^"\\]|\\.)*)"', &matchScene) || RegExMatch(msg, '"sceneName"\s*:\s*"((?:[^"\\]|\\.)*)"', &matchScene)) {
                SyncSceneState(cfg, state, UnescapeJsonStr(matchScene[1]))
                RefreshObsFreezeFilterState(cfg, state)
            }
        }
        else if (RegExMatch(msg, '"requestId"\s*:\s*"(FreezeFilt(?:Scene|Crawl|Src):[^"]*)"', &mFfId)) {
            _HandleObsFreezeFilterResponse(cfg, state, mFfId[1], msg)
        }
        else if (InStr(msg, '"requestId":"InitPreviewSceneState"') || InStr(msg, '"requestId": "InitPreviewSceneState"')) {
            if (RegExMatch(msg, '"currentPreviewSceneName"\s*:\s*"((?:[^"\\]|\\.)*)"', &matchPrevScene) || RegExMatch(msg, '"sceneName"\s*:\s*"((?:[^"\\]|\\.)*)"', &matchPrevScene)) {
                state.previewSceneName := UnescapeJsonStr(matchPrevScene[1])
            }
        }
        else if (InStr(msg, '"requestId":"InitSceneList"') || InStr(msg, '"requestId": "InitSceneList"')) {
            parsedScenes := ParseObsSceneList(msg)
            if (parsedScenes.Length > 0) {
                state.sceneList := parsedScenes
                HostBridgeBroadcastMuteState(cfg, state)
                BroadcastHostRelayDirectorState(cfg, state)
            }
        }
        else if (InStr(msg, '"requestId":"ResetActiveSceneList"') || InStr(msg, '"requestId": "ResetActiveSceneList"')) {
            _HandleResetActiveSceneItemList(cfg, state, msg)
        }
        else if (RegExMatch(msg, '"requestId"\s*:\s*"(Reset(?:ProgCrawl|SceneCrawl|CheckDshow|VerifyDshow):[^"]+)"', &mRstId)) {
            _HandleObsSceneResetMessage(cfg, state, mRstId[1], msg)
        }
        else if (RegExMatch(msg, '"requestId"\s*:\s*"(Freeze(?:Crawl|CheckDshow|CheckMedia|ShotSec|Shot):[^"]+)"', &mFrzId)) {
            if (IsSet(_HandleSceneFreezeObsMessage))
                _HandleSceneFreezeObsMessage(cfg, state, mFrzId[1], msg)
        }
        else if (InStr(msg, '"requestId":"InitInputList"') || InStr(msg, '"requestId": "InitInputList"')) {
            parsedInputs := ParseObsInputList(msg)
            state.obsInputs := parsedInputs.all
            state.obsAudioInputs := parsedInputs.audio
            if (state.HasOwnProp("refreshInputsFn") && IsObject(state.refreshInputsFn))
                try state.refreshInputsFn.Call(state.obsAudioInputs, state.obsInputs)
        }
        else if (InStr(msg, '"requestId":"HostSplitRec"') || InStr(msg, '"requestId": "HostSplitRec"')) {
            if (RegExMatch(msg, '"result"\s*:\s*true') && IsSet(ShowStageNudgeBanner) && (!state.HasOwnProp("suppressNudgeBanners") || !state.suppressNudgeBanners))
                ShowStageNudgeBanner("Recording chapter file split saved", "10B981", 3000, "OBS")
        }
    }
}

ReleaseSyncLock(state) {
    state.IsSyncing := false
    if (state.HasOwnProp("syncSource"))
        state.syncSource := ""
}

IsProcessElevatedMismatch(hwnd) {
    if (!hwnd)
        return false
    pid := 0
    try pid := WinGetPID("ahk_id " hwnd)
    if (!pid)
        return false
    ; If current process is elevated, no UIPI block
    if (A_IsAdmin)
        return false
    hProc := DllCall("OpenProcess", "UInt", 0x1000, "Int", false, "UInt", pid, "Ptr") ; PROCESS_QUERY_LIMITED_INFORMATION
    if (!hProc)
        return true ; Access denied strongly implies target is elevated / protected
    hTok := 0
    elevated := false
    try {
        if (DllCall("Advapi32\OpenProcessToken", "Ptr", hProc, "UInt", 0x0008, "Ptr*", &hTok)) {
            buf := Buffer(4, 0)
            retLen := 0
            if (DllCall("Advapi32\GetTokenInformation", "Ptr", hTok, "Int", 20, "Ptr", buf, "UInt", 4, "UInt*", &retLen))
                elevated := (NumGet(buf, 0, "UInt") != 0)
            DllCall("CloseHandle", "Ptr", hTok)
        }
    } finally {
        DllCall("CloseHandle", "Ptr", hProc)
    }
    return elevated
}

FocusConferencingWindow(cfg) {
    appType := (IsObject(cfg) && cfg.HasOwnProp("ConferencingApp")) ? cfg.ConferencingApp : "Zoom"
    confSpec := GetConferencingWindowSpec(appType)
    hwnd := WinExist(confSpec)
    if (!hwnd)
        return false
    try {
        if (WinGetMinMax("ahk_id " hwnd) == -1)
            WinRestore("ahk_id " hwnd)
        WinActivate("ahk_id " hwnd)
        return true
    }
    return false
}

ExecuteHostMacro(cfg, state, macroName) {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    raw := cfg.HasOwnProp("RunOfShowMacros") ? Trim(String(cfg.RunOfShowMacros)) : ""
    if (raw = "")
        return false
    want := StrLower(Trim(String(macroName)))
    stepsStr := ""
    for _, entry in StrSplit(raw, "|") {
        eq := InStr(entry, "=")
        if (eq > 1 && StrLower(Trim(SubStr(entry, 1, eq - 1))) = want) {
            stepsStr := Trim(SubStr(entry, eq + 1))
            break
        }
    }
    if (stepsStr = "")
        return false
    for _, step in StrSplit(stepsStr, ";") {
        s := Trim(step)
        if (s != "")
            DispatchCliCommandString(s, cfg, state)
    }
    if (IsSet(SessionTimeline))
        SessionTimeline.Record("Macro", "Executed Macro: " macroName, state)
    return true
}

ExecuteHostSetPreviewScene(cfg, state, sceneName) {
    sc := Trim(String(sceneName))
    if (!IsObject(cfg) || !IsObject(state) || sc = "")
        return false
    if (cfg.HasOwnProp("EnableWS") && cfg.EnableWS && state.HasOwnProp("obsConnected") && state.obsConnected && state.HasOwnProp("obsWs") && IsObject(state.obsWs)) {
        state.previewSceneName := sc
        ok := SendObsRequest(state.obsWs, "SetCurrentPreviewScene", "HostSetPreviewScene", '{"sceneName":"' EscapeJsonStr(sc) '"}')
        HostBridgeBroadcastMuteState(cfg, state)
        return ok
    }
    return false
}

ExecuteHostSetSceneItemEnabled(cfg, state, sceneName, sceneItemId, enabled) {
    sc := Trim(String(sceneName))
    if (!IsObject(cfg) || !IsObject(state) || sc = "" || Integer(sceneItemId) <= 0)
        return false
    if (cfg.HasOwnProp("EnableWS") && cfg.EnableWS && state.HasOwnProp("obsConnected") && state.obsConnected && state.HasOwnProp("obsWs") && IsObject(state.obsWs)) {
        return SendObsRequest(state.obsWs, "SetSceneItemEnabled", "HostSetSceneItem", '{"sceneName":"' EscapeJsonStr(sc) '","sceneItemId":' Integer(sceneItemId) ',"sceneItemEnabled":' (enabled ? "true" : "false") '}')
    }
    return false
}

ExecuteHostSetInputVolume(cfg, state, inputName, volumeMul) {
    inName := Trim(String(inputName))
    if (!IsObject(cfg) || !IsObject(state) || inName = "")
        return false
    mul := Max(0.0, Min(2.0, Float(volumeMul)))
    if (cfg.HasOwnProp("EnableWS") && cfg.EnableWS && state.HasOwnProp("obsConnected") && state.obsConnected && state.HasOwnProp("obsWs") && IsObject(state.obsWs)) {
        return SendObsRequest(state.obsWs, "SetInputVolume", "HostSetInputVol", '{"inputName":"' EscapeJsonStr(inName) '","inputVolumeMul":' Round(mul, 3) '}')
    }
    return false
}

_ClearSceneResetTimers(state) {
    if (!IsObject(state))
        return
    for _, prop in ["sceneResetWatchdogFn", "sceneResetRestoreTimerFn", "sceneResetVerifyTimerFn"] {
        if (state.HasOwnProp(prop) && IsObject(state.%prop%)) {
            try SetTimer(state.%prop%, 0)
            state.%prop% := ""
        }
    }
}

_ClearSceneResetWatchdog(state) {
    if (IsObject(state) && state.HasOwnProp("sceneResetWatchdogFn") && IsObject(state.sceneResetWatchdogFn)) {
        try SetTimer(state.sceneResetWatchdogFn, 0)
        state.sceneResetWatchdogFn := ""
    }
}

_OnSceneResetWatchdog(state) {
    if (!IsObject(state))
        return
    state.sceneResetWatchdogFn := ""
    state.sceneResetInProgress := false
    state.pendingSceneResetTarget := ""
    state._sceneResetCtx := ""
}

_ScheduleSceneResetWatchdog(state, targetScene) {
    _ClearSceneResetWatchdog(state)
    wdFn := _OnSceneResetWatchdog.Bind(state)
    state.sceneResetWatchdogFn := wdFn
    try SetTimer(wdFn, -5000)
}

IsProtectedObsAudioSource(cfg, inputName, inputKind := "") {
    nm := StrLower(Trim(String(inputName)))
    kd := StrLower(Trim(String(inputKind)))
    static audioKinds := Map(
        "wasapi_input_capture", true,
        "wasapi_output_capture", true,
        "coreaudio_input_capture", true,
        "coreaudio_output_capture", true,
        "pulse_input_capture", true,
        "pulse_output_capture", true,
        "alsa_input_capture", true,
        "oss_input_capture", true,
        "jack_output_capture", true,
        "sndio_output_capture", true
    )
    if (kd != "" && (audioKinds.Has(kd) || InStr(kd, "_input_capture")))
        return true
    if (nm = "" || !IsObject(cfg))
        return false
    prim := ""
    if (cfg.HasOwnProp("ObsTargetMicName") && Trim(String(cfg.ObsTargetMicName)) != "")
        prim := Trim(String(cfg.ObsTargetMicName))
    else if (cfg.HasOwnProp("TargetMicName") && Trim(String(cfg.TargetMicName)) != "")
        prim := Trim(String(cfg.TargetMicName))
    if (prim != "" && nm = StrLower(prim))
        return true
    if (cfg.HasOwnProp("SecondaryAudioSources") && Trim(String(cfg.SecondaryAudioSources)) != "") {
        for _, rawSec in StrSplit(String(cfg.SecondaryAudioSources), [",", ";"]) {
            secClean := StrLower(Trim(rawSec))
            if (secClean != "" && nm = secClean)
                return true
        }
    }
    return false
}

ClassifyObsSourceResetKind(inputKind) {
    kd := StrLower(Trim(String(inputKind)))
    if (kd = "dshow_input" || kd = "v4l2_input" || kd = "av_capture_input_v2" || kd = "av_capture_input")
        return "dshow"
    if (kd = "browser_source")
        return "browser"
    if (kd = "ffmpeg_source" || kd = "vlc_source")
        return "media"
    return "toggle"
}

_SendResetSceneItemEnabled(cfg, state, sceneName, sceneItemId, enabled) {
    sc := Trim(String(sceneName))
    if (!IsObject(state) || !state.HasOwnProp("obsConnected") || !state.obsConnected || !state.HasOwnProp("obsWs") || !IsObject(state.obsWs) || sc = "" || Integer(sceneItemId) <= 0)
        return false
    reqId := (state.HasOwnProp("_sceneResetCtx") && IsObject(state._sceneResetCtx) && state._sceneResetCtx.isRemote) ? "RemoteResetSetItem" : "HostSetSceneItem"
    return SendObsRequest(state.obsWs, "SetSceneItemEnabled", reqId, '{"sceneName":"' EscapeJsonStr(sc) '","sceneItemId":' Integer(sceneItemId) ',"sceneItemEnabled":' (enabled ? "true" : "false") '}')
}

_RecoverOrphanSceneResetItems(cfg, state) {
    if (!IsObject(state) || !state.HasOwnProp("_pendingSceneReenableItems") || !IsObject(state._pendingSceneReenableItems) || state._pendingSceneReenableItems.Length == 0)
        return false
    if (!state.HasOwnProp("obsConnected") || !state.obsConnected || !state.HasOwnProp("obsWs") || !IsObject(state.obsWs))
        return false
    orphans := state._pendingSceneReenableItems
    state._pendingSceneReenableItems := []
    seenRec := Map()
    for _, item in orphans {
        _SendResetSceneItemEnabled(cfg, state, item.scene, item.id, true)
        if (item.HasOwnProp("kind") && item.kind = "dshow" && item.HasOwnProp("name") && item.name != "") {
            dKey := StrLower(item.name)
            if (!seenRec.Has(dKey)) {
                seenRec[dKey] := true
                SendObsRequest(state.obsWs, "PressInputPropertiesButton", "ResetRecoverActivate", '{"inputName":"' EscapeJsonStr(item.name) '","propertyName":"activate"}')
            }
        }
    }
    return true
}

_FinishObsSceneResetUi(cfg, state, targetScene, isRemote := false) {
    if (!isRemote && IsSet(SessionTimeline))
        try SessionTimeline.Record("OBS", "Scene Sources Reset: " targetScene, state, "Reset")
    if (IsObject(state) && (!state.HasOwnProp("suppressNudgeBanners") || !state.suppressNudgeBanners)) {
        if (isRemote && IsSet(ShowCaptureSafeMicroToast)) {
            try ShowCaptureSafeMicroToast("Scene Sources Reset: " targetScene, 2200)
        } else if (!isRemote && IsSet(ShowStageNudgeBanner)) {
            try ShowStageNudgeBanner("Scene Sources Reset: " targetScene, "10B981", 2200, "OBS")
        }
    }
}

_VerifyDshowResetPhase(cfg, state, token, dshowItems) {
    if (IsObject(state))
        state.sceneResetVerifyTimerFn := ""
    if (!IsObject(state) || !state.HasOwnProp("obsConnected") || !state.obsConnected || !state.HasOwnProp("obsWs") || !IsObject(state.obsWs))
        return
    seenVer := Map()
    for _, ds in dshowItems {
        if (ds.HasOwnProp("name") && ds.name != "") {
            dKey := StrLower(ds.name)
            if (!seenVer.Has(dKey)) {
                seenVer[dKey] := true
                SendObsRequest(state.obsWs, "GetInputSettings", "ResetVerifyDshow:" token ":" ds.name, '{"inputName":"' EscapeJsonStr(ds.name) '"}')
            }
        }
    }
}

_CompleteResetActiveSceneCtx(cfg, state, ctx) {
    _ClearSceneResetWatchdog(state)
    if (IsObject(state))
        state.sceneResetRestoreTimerFn := ""
    if (IsObject(cfg) && IsObject(state) && state.HasOwnProp("obsConnected") && state.obsConnected && state.HasOwnProp("obsWs") && IsObject(state.obsWs)) {
        for _, it in ctx.toggleItems
            _SendResetSceneItemEnabled(cfg, state, it.scene, it.id, true)
        seenDshowOn := Map()
        for _, ds in ctx.dshowItems {
            _SendResetSceneItemEnabled(cfg, state, ds.scene, ds.id, true)
            dKey := StrLower(ds.name)
            if (!seenDshowOn.Has(dKey)) {
                seenDshowOn[dKey] := true
                SendObsRequest(state.obsWs, "PressInputPropertiesButton", "ResetDshowOn", '{"inputName":"' EscapeJsonStr(ds.name) '","propertyName":"activate"}')
            }
        }
        state._pendingSceneReenableItems := []
        if (ctx.dshowItems.Length > 0) {
            vFn := _VerifyDshowResetPhase.Bind(cfg, state, ctx.token, ctx.dshowItems)
            state.sceneResetVerifyTimerFn := vFn
            try SetTimer(vFn, -1500)
        }
    }
    if (IsObject(state)) {
        state.sceneResetInProgress := false
        state.pendingSceneResetTarget := ""
        state._sceneResetCtx := ""
    }
    _FinishObsSceneResetUi(cfg, state, ctx.targetScene, ctx.isRemote)
}

_CompleteResetActiveSceneItems(cfg, state, targetScene, itemIds) {
    items := []
    for _, id in itemIds
        items.Push({scene: targetScene, id: id, kind: "toggle", name: ""})
    _CompleteResetActiveSceneCtx(cfg, state, {token: "legacy", targetScene: targetScene, isRemote: false, toggleItems: items, dshowItems: []})
}

_ExecuteObsSceneResetPhase1(cfg, state, ctx) {
    totalReset := ctx.toggleItems.Length + ctx.dshowItems.Length + ctx.browserInputs.Length + ctx.mediaInputs.Length
    if (totalReset == 0) {
        _ClearSceneResetWatchdog(state)
        state.sceneResetInProgress := false
        state.pendingSceneResetTarget := ""
        state._sceneResetCtx := ""
        if (!state.HasOwnProp("suppressNudgeBanners") || !state.suppressNudgeBanners) {
            if (ctx.isRemote && IsSet(ShowCaptureSafeMicroToast)) {
                try ShowCaptureSafeMicroToast("No active scene sources to reset", 2000)
            } else if (!ctx.isRemote && IsSet(ShowStageNudgeBanner)) {
                try ShowStageNudgeBanner("No active scene sources to reset", "F59E0B", 2000, "OBS")
            }
        }
        return false
    }
    for _, bName in ctx.browserInputs
        SendObsRequest(state.obsWs, "PressInputPropertiesButton", "ResetBrowser", '{"inputName":"' EscapeJsonStr(bName) '","propertyName":"refreshnocache"}')
    for _, mName in ctx.mediaInputs
        SendObsRequest(state.obsWs, "TriggerMediaInputAction", "ResetMedia", '{"inputName":"' EscapeJsonStr(mName) '","mediaAction":"OBS_WEBSOCKET_MEDIA_INPUT_ACTION_RESTART"}')

    reEnable := []
    seenDshowOff := Map()
    for _, ds in ctx.dshowItems {
        dKey := StrLower(ds.name)
        if (!seenDshowOff.Has(dKey)) {
            seenDshowOff[dKey] := true
            SendObsRequest(state.obsWs, "PressInputPropertiesButton", "ResetDshowOff", '{"inputName":"' EscapeJsonStr(ds.name) '","propertyName":"activate"}')
        }
        _SendResetSceneItemEnabled(cfg, state, ds.scene, ds.id, false)
        reEnable.Push({scene: ds.scene, id: ds.id, kind: "dshow", name: ds.name})
    }
    for _, it in ctx.toggleItems {
        _SendResetSceneItemEnabled(cfg, state, it.scene, it.id, false)
        reEnable.Push({scene: it.scene, id: it.id, kind: "toggle", name: ""})
    }
    state._pendingSceneReenableItems := reEnable

    if (reEnable.Length == 0) {
        _ClearSceneResetWatchdog(state)
        state.sceneResetInProgress := false
        state.pendingSceneResetTarget := ""
        state._sceneResetCtx := ""
        _FinishObsSceneResetUi(cfg, state, ctx.targetScene, ctx.isRemote)
        return true
    }

    doneFn := _CompleteResetActiveSceneCtx.Bind(cfg, state, ctx)
    state.sceneResetRestoreTimerFn := doneFn
    delayMs := IsSet(GetSceneResetDelayMs) ? GetSceneResetDelayMs(cfg) : 150
    try SetTimer(doneFn, -delayMs)
    return true
}

_HandleObsSceneResetMessage(cfg, state, reqId, rawMsg) {
    if (!IsObject(state))
        return false
    if (SubStr(reqId, 1, 17) = "ResetVerifyDshow:") {
        ; Phase 3 (+1500ms) self-heal verify for dshow_input cameras
        parsedV := JsonCodec.Parse(rawMsg, &errV)
        if (!IsObject(parsedV) || !(parsedV is Map) || !parsedV.Has("d"))
            return false
        dV := parsedV["d"]
        rdV := (dV is Map && dV.Has("responseData") && (dV["responseData"] is Map)) ? dV["responseData"] : ""
        inSet := (IsObject(rdV) && rdV.Has("inputSettings") && (rdV["inputSettings"] is Map)) ? rdV["inputSettings"] : ""
        if (IsObject(inSet) && inSet.Has("active") && !inSet["active"]) {
            restV := SubStr(reqId, 18)
            colonPos := InStr(restV, ":")
            inName := (colonPos > 0) ? SubStr(restV, colonPos + 1) : ""
            if (inName != "" && state.HasOwnProp("obsConnected") && state.obsConnected && IsObject(state.obsWs)) {
                SendObsRequest(state.obsWs, "PressInputPropertiesButton", "ResetSelfHeal", '{"inputName":"' EscapeJsonStr(inName) '","propertyName":"activate"}')
                if (IsSet(DiagnosticLogger))
                    try DiagnosticLogger.RecordBreadcrumb("OBS", "DshowSelfHeal", "Re-activated camera input: " inName, "WARN")
            }
        }
        return true
    }

    if (!state.HasOwnProp("sceneResetInProgress") || !state.sceneResetInProgress || !state.HasOwnProp("_sceneResetCtx") || !IsObject(state._sceneResetCtx))
        return false
    ctx := state._sceneResetCtx
    parsed := JsonCodec.Parse(rawMsg, &parseErr)
    dObj := (IsObject(parsed) && (parsed is Map) && parsed.Has("d") && (parsed["d"] is Map)) ? parsed["d"] : ""
    statusOk := (IsObject(dObj) && dObj.Has("requestStatus") && (dObj["requestStatus"] is Map) && dObj["requestStatus"].Has("result")) ? !!dObj["requestStatus"]["result"] : true
    rd := (IsObject(dObj) && dObj.Has("responseData") && (dObj["responseData"] is Map)) ? dObj["responseData"] : ""

    if (SubStr(reqId, 1, 15) = "ResetProgCrawl:") {
        rest := SubStr(reqId, 16)
        parts := StrSplit(rest, ":",, 3)
        if (parts.Length < 3 || parts[1] != ctx.token)
            return true
        ctx.programPending -= 1
        if (statusOk && IsObject(rd) && rd.Has("sceneItems") && (rd["sceneItems"] is Array)) {
            depth := IsInteger(parts[2]) ? Integer(parts[2]) : 0
            for _, item in rd["sceneItems"] {
                if (!IsObject(item) || !(item is Map))
                    continue
                if (!item.Has("sceneItemEnabled") || !item["sceneItemEnabled"])
                    continue
                srcName := item.Has("sourceName") ? Trim(String(item["sourceName"])) : ""
                srcType := item.Has("sourceType") ? Trim(String(item["sourceType"])) : ""
                isGrp := (item.Has("isGroup") && !!item["isGroup"])
                if (srcName != "")
                    ctx.protectedLiveSources[StrLower(srcName)] := true
                if (isGrp && srcName != "") {
                    vKey := "grp:" StrLower(srcName)
                    if (depth < 6 && !ctx.programVisited.Has(vKey)) {
                        ctx.programVisited[vKey] := true
                        ctx.programPending += 1
                        SendObsRequest(state.obsWs, "GetGroupSceneItemList", "ResetProgCrawl:" ctx.token ":" (depth + 1) ":" srcName, '{"sceneName":"' EscapeJsonStr(srcName) '"}')
                    }
                } else if (srcType = "OBS_SOURCE_TYPE_SCENE" && srcName != "") {
                    vKey := "scn:" StrLower(srcName)
                    if (depth < 6 && !ctx.programVisited.Has(vKey)) {
                        ctx.programVisited[vKey] := true
                        ctx.programPending += 1
                        SendObsRequest(state.obsWs, "GetSceneItemList", "ResetProgCrawl:" ctx.token ":" (depth + 1) ":" srcName, '{"sceneName":"' EscapeJsonStr(srcName) '"}')
                    }
                }
            }
        }
        if (ctx.programPending <= 0 && ctx.phase = "program_crawl") {
            ctx.phase := "target_crawl"
            ctx.pending := 1
            SendObsRequest(state.obsWs, "GetSceneItemList", "ResetSceneCrawl:" ctx.token ":0:" ctx.targetScene, '{"sceneName":"' EscapeJsonStr(ctx.targetScene) '"}')
        }
        return true
    } else if (SubStr(reqId, 1, 16) = "ResetSceneCrawl:") {
        rest := SubStr(reqId, 17)
        parts := StrSplit(rest, ":",, 3)
        if (parts.Length < 3 || parts[1] != ctx.token)
            return true
        ctx.pending -= 1
        if (statusOk && IsObject(rd) && rd.Has("sceneItems") && (rd["sceneItems"] is Array)) {
            depth := IsInteger(parts[2]) ? Integer(parts[2]) : 0
            containerName := parts[3]
            for _, item in rd["sceneItems"] {
                if (!IsObject(item) || !(item is Map))
                    continue
                if (!item.Has("sceneItemEnabled") || !item["sceneItemEnabled"])
                    continue
                itemId := item.Has("sceneItemId") ? Integer(item["sceneItemId"]) : -1
                srcName := item.Has("sourceName") ? Trim(String(item["sourceName"])) : ""
                srcType := item.Has("sourceType") ? Trim(String(item["sourceType"])) : ""
                inKind := item.Has("inputKind") ? Trim(String(item["inputKind"])) : ""
                isGrp := (item.Has("isGroup") && !!item["isGroup"])
                if (isGrp && srcName != "") {
                    vKey := "grp:" StrLower(srcName)
                    if (depth < 6 && !ctx.visited.Has(vKey)) {
                        ctx.visited[vKey] := true
                        ctx.pending += 1
                        SendObsRequest(state.obsWs, "GetGroupSceneItemList", "ResetSceneCrawl:" ctx.token ":" (depth + 1) ":" srcName, '{"sceneName":"' EscapeJsonStr(srcName) '"}')
                    }
                } else if (srcType = "OBS_SOURCE_TYPE_SCENE" && srcName != "") {
                    vKey := "scn:" StrLower(srcName)
                    if (depth < 6 && !ctx.visited.Has(vKey)) {
                        ctx.visited[vKey] := true
                        ctx.pending += 1
                        SendObsRequest(state.obsWs, "GetSceneItemList", "ResetSceneCrawl:" ctx.token ":" (depth + 1) ":" srcName, '{"sceneName":"' EscapeJsonStr(srcName) '"}')
                    }
                } else if (itemId > 0) {
                    if (IsProtectedObsAudioSource(cfg, srcName, inKind))
                        continue
                    if (ctx.HasOwnProp("protectedLiveSources") && (ctx.protectedLiveSources is Map) && srcName != "" && ctx.protectedLiveSources.Has(StrLower(srcName)))
                        continue
                    resetKind := ClassifyObsSourceResetKind(inKind)
                    if (resetKind = "dshow" && srcName != "") {
                        ctx.pending += 1
                        idx := ctx.dshowCandidates.Length + 1
                        ctx.dshowCandidates.Push({scene: containerName, id: itemId, name: srcName})
                        SendObsRequest(state.obsWs, "GetInputSettings", "ResetCheckDshow:" ctx.token ":" idx, '{"inputName":"' EscapeJsonStr(srcName) '"}')
                    } else if (resetKind = "browser" && srcName != "") {
                        if (!ctx.browserSet.Has(srcName)) {
                            ctx.browserSet[srcName] := true
                            ctx.browserInputs.Push(srcName)
                        }
                    } else if (resetKind = "media" && srcName != "") {
                        if (!ctx.mediaSet.Has(srcName)) {
                            ctx.mediaSet[srcName] := true
                            ctx.mediaInputs.Push(srcName)
                        }
                    } else {
                        ctx.toggleItems.Push({scene: containerName, id: itemId, kind: "toggle", name: srcName})
                    }
                }
            }
        }
    } else if (SubStr(reqId, 1, 16) = "ResetCheckDshow:") {
        rest := SubStr(reqId, 17)
        parts := StrSplit(rest, ":",, 2)
        if (parts.Length < 2 || parts[1] != ctx.token)
            return true
        ctx.pending -= 1
        if (IsInteger(parts[2])) {
            idx := Integer(parts[2])
            if (idx >= 1 && idx <= ctx.dshowCandidates.Length) {
                cand := ctx.dshowCandidates[idx]
                isActive := true
                if (statusOk && IsObject(rd) && rd.Has("inputSettings") && (rd["inputSettings"] is Map) && rd["inputSettings"].Has("active"))
                    isActive := !!rd["inputSettings"]["active"]
                if (isActive)
                    ctx.dshowItems.Push({scene: cand.scene, id: cand.id, name: cand.name, kind: "dshow"})
            }
        }
    }
    if (ctx.pending <= 0)
        return _ExecuteObsSceneResetPhase1(cfg, state, ctx)
    return true
}

_StartRecursiveObsSceneReset(cfg, state, targetScene, isRemote := false, excludeLiveProgramScene := "") {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    if (state.HasOwnProp("sceneResetInProgress") && state.sceneResetInProgress)
        return false
    sc := Trim(String(targetScene))
    if (sc = "" || !state.HasOwnProp("obsConnected") || !state.obsConnected || !state.HasOwnProp("obsWs") || !IsObject(state.obsWs))
        return false
    if (!isRemote && (!cfg.HasOwnProp("EnableWS") || !cfg.EnableWS))
        return false
    exclProg := Trim(String(excludeLiveProgramScene))
    token := String(A_TickCount)
    ctx := {
        token: token,
        targetScene: sc,
        isRemote: isRemote,
        phase: (exclProg != "") ? "program_crawl" : "target_crawl",
        excludeProgramScene: exclProg,
        programPending: (exclProg != "") ? 1 : 0,
        programVisited: (exclProg != "") ? Map("scn:" StrLower(exclProg), true) : Map(),
        protectedLiveSources: Map(),
        pending: (exclProg != "") ? 0 : 1,
        visited: Map("scn:" StrLower(sc), true),
        toggleItems: [],
        dshowCandidates: [],
        dshowItems: [],
        browserSet: Map(),
        browserInputs: [],
        mediaSet: Map(),
        mediaInputs: []
    }
    state.sceneResetInProgress := true
    state.pendingSceneResetTarget := sc
    state._sceneResetCtx := ctx
    _ScheduleSceneResetWatchdog(state, sc)
    ok := (exclProg != "")
        ? SendObsRequest(state.obsWs, "GetSceneItemList", "ResetProgCrawl:" token ":0:" exclProg, '{"sceneName":"' EscapeJsonStr(exclProg) '"}')
        : SendObsRequest(state.obsWs, "GetSceneItemList", "ResetSceneCrawl:" token ":0:" sc, '{"sceneName":"' EscapeJsonStr(sc) '"}')
    if (!ok) {
        _ClearSceneResetWatchdog(state)
        state.sceneResetInProgress := false
        state.pendingSceneResetTarget := ""
        state._sceneResetCtx := ""
    }
    return ok
}

_HandleResetActiveSceneItemList(cfg, state, rawMsg) {
    if (!IsObject(state) || !state.HasOwnProp("sceneResetInProgress") || !state.sceneResetInProgress)
        return false
    targetScene := (state.HasOwnProp("pendingSceneResetTarget") && state.pendingSceneResetTarget != "")
        ? Trim(String(state.pendingSceneResetTarget))
        : (state.HasOwnProp("currentSceneName") ? Trim(String(state.currentSceneName)) : "")
    parsed := JsonCodec.Parse(rawMsg, &parseErr)
    dObj := (IsObject(parsed) && (parsed is Map) && parsed.Has("d") && (parsed["d"] is Map)) ? parsed["d"] : ""
    statusOk := (IsObject(dObj) && dObj.Has("requestStatus") && (dObj["requestStatus"] is Map) && dObj["requestStatus"].Has("result"))
        ? !!dObj["requestStatus"]["result"]
        : true
    enabledIds := []
    if (statusOk && targetScene != "" && IsObject(dObj) && dObj.Has("responseData") && (dObj["responseData"] is Map)) {
        rd := dObj["responseData"]
        if (rd.Has("sceneItems") && (rd["sceneItems"] is Array)) {
            for _, item in rd["sceneItems"] {
                if (IsObject(item) && (item is Map) && item.Has("sceneItemId") && item.Has("sceneItemEnabled") && !!item["sceneItemEnabled"]) {
                    srcName := item.Has("sourceName") ? Trim(String(item["sourceName"])) : ""
                    inKind := item.Has("inputKind") ? Trim(String(item["inputKind"])) : ""
                    if (!IsProtectedObsAudioSource(cfg, srcName, inKind)) {
                        try enabledIds.Push(Integer(item["sceneItemId"]))
                    }
                }
            }
        }
    }
    if (!statusOk || targetScene = "" || enabledIds.Length = 0) {
        _ClearSceneResetWatchdog(state)
        state.sceneResetInProgress := false
        state.pendingSceneResetTarget := ""
        state._sceneResetCtx := ""
        if (statusOk && enabledIds.Length = 0 && IsSet(ShowStageNudgeBanner) && (!state.HasOwnProp("suppressNudgeBanners") || !state.suppressNudgeBanners))
            ShowStageNudgeBanner("No active scene sources to reset", "F59E0B", 2000, "OBS")
        return false
    }
    for _, itemId in enabledIds
        ExecuteHostSetSceneItemEnabled(cfg, state, targetScene, itemId, false)
    ; Capture exact targetScene + enabledIds so a scene change still re-enables the right items
    doneFn := _CompleteResetActiveSceneItems.Bind(cfg, state, targetScene, enabledIds)
    state.sceneResetRestoreTimerFn := doneFn
    delayMs := IsSet(GetSceneResetDelayMs) ? GetSceneResetDelayMs(cfg) : 150
    try SetTimer(doneFn, -delayMs)
    return true
}

DispatchResetSceneHotkey(cfg, state) {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    if (A_IsSuspended || (IsSet(Theme) && Theme.SuspendLockCount > 0))
        return false
    if (state.HasOwnProp("hotkeysSuspended") && state.hotkeysSuspended)
        return false
    if (state.HasOwnProp("kioskLocked") && state.kioskLocked)
        return false
    return ExecuteHostResetActiveScene(cfg, state)
}

ExecuteHostResetActiveScene(cfg, state) {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    if (state.HasOwnProp("sceneResetInProgress") && state.sceneResetInProgress)
        return false
    if (state.HasOwnProp("obsSceneResetFn") && IsObject(state.obsSceneResetFn)) {
        res := state.obsSceneResetFn.Call()
        return (res != false)
    }
    targetScene := state.HasOwnProp("currentSceneName") ? Trim(String(state.currentSceneName)) : ""
    return _StartRecursiveObsSceneReset(cfg, state, targetScene, false)
}

; #5 Staged Scene Reset (Studio Mode Preview Only):
; Guardrails: (1) refuses cleanly if Studio Mode is OFF or Preview == Program (NEVER resets live Program),
;             (2) crawls live Program first and skips any shared source currently enabled on-air.
ExecuteHostResetStagedScene(cfg, state) {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    if (state.HasOwnProp("sceneResetInProgress") && state.sceneResetInProgress) {
        state.lastStagedResetFailReason := "reset_in_progress"
        return false
    }
    studioOn := state.HasOwnProp("studioModeActive") && state.studioModeActive
    prevSc := state.HasOwnProp("previewSceneName") ? Trim(String(state.previewSceneName)) : ""
    progSc := state.HasOwnProp("currentSceneName") ? Trim(String(state.currentSceneName)) : ""
    if (!studioOn || prevSc = "" || StrLower(prevSc) = StrLower(progSc)) {
        state.lastStagedResetFailReason := !studioOn ? "studio_mode_off" : ((prevSc = "") ? "no_preview_scene" : "preview_matches_program")
        if ((!IsSet(g_IsTestMode) || !g_IsTestMode) && IsSet(ShowCaptureSafeMicroToast))
            try ShowCaptureSafeMicroToast("Enable Studio Mode with a different Preview scene to reset staged sources", 2600)
        return false
    }
    state.lastStagedResetFailReason := ""
    return _StartRecursiveObsSceneReset(cfg, state, prevSc, false, progSc)
}

; ==============================================================================
; #4 Dynamic Active-Scene OBS Freeze Filter Detection & PiP Multi-Filter Toggle
; - Matches filterKind == "freeze_filter" first, then case-insensitive "freeze" name.
; - PiP precedence: Scene-level Freeze Filter first; else ALL visible/enabled sources
;   recursively across Groups/Nested Scenes toggled together as an atomic unit.
; ==============================================================================
FindMatchingFreezeFilter(filtersArr) {
    if !(filtersArr is Array)
        return ""
    fallback := ""
    for _, f in filtersArr {
        if !(f is Map)
            continue
        fKind := f.Has("filterKind") ? StrLower(Trim(String(f["filterKind"]))) : ""
        fName := f.Has("filterName") ? Trim(String(f["filterName"])) : ""
        fEn := f.Has("filterEnabled") ? !!f["filterEnabled"] : false
        if (fName = "")
            continue
        if (fKind = "freeze_filter")
            return { filterName: fName, filterKind: fKind, enabled: fEn }
        if (!IsObject(fallback) && InStr(StrLower(fName), "freeze"))
            fallback := { filterName: fName, filterKind: fKind, enabled: fEn }
    }
    return fallback
}

ApplyFreezeFilterTargetsState(cfg, state, targets) {
    if (!IsObject(state))
        return false
    prevAvail := state.HasOwnProp("freezeFilterAvailable") ? !!state.freezeFilterAvailable : false
    prevEn := state.HasOwnProp("freezeFilterEnabled") ? !!state.freezeFilterEnabled : false
    prevSrc := state.HasOwnProp("freezeFilterSource") ? String(state.freezeFilterSource) : ""
    prevName := state.HasOwnProp("freezeFilterName") ? String(state.freezeFilterName) : ""

    cleanTargets := (targets is Array) ? targets : []
    state.freezeFilterTargets := cleanTargets
    state.freezeFilterAvailable := (cleanTargets.Length > 0)
    anyEn := false
    for _, t in cleanTargets {
        if (IsObject(t) && t.HasOwnProp("enabled") && t.enabled) {
            anyEn := true
            break
        }
    }
    state.freezeFilterEnabled := state.freezeFilterAvailable && anyEn
    if (cleanTargets.Length == 1) {
        state.freezeFilterSource := cleanTargets[1].source
        state.freezeFilterName := cleanTargets[1].filterName
    } else if (cleanTargets.Length > 1) {
        state.freezeFilterSource := cleanTargets.Length " sources"
        state.freezeFilterName := cleanTargets[1].filterName
    } else {
        state.freezeFilterSource := ""
        state.freezeFilterName := ""
    }

    if (prevEn != state.freezeFilterEnabled && IsSet(NotifyFreezeFilterInterlockChanged))
        try NotifyFreezeFilterInterlockChanged(cfg, state, state.freezeFilterEnabled)

    changed := (prevAvail != state.freezeFilterAvailable || prevEn != state.freezeFilterEnabled
        || prevSrc != state.freezeFilterSource || prevName != state.freezeFilterName)
    if (changed) {
        if (IsSet(ApplyFreezeAppearance) && state.HasOwnProp("FreezeGui") && IsGuiValid(state.FreezeGui))
            try ApplyFreezeAppearance(cfg, state)
        if (IsSet(_NotifyHostTelemetryChanged)) {
            try _NotifyHostTelemetryChanged(cfg, state, true)
        } else if (IsSet(HostBridgeBroadcastMuteState)) {
            try HostBridgeBroadcastMuteState(cfg, state)
        }
    }
    return changed
}

RefreshObsFreezeFilterState(cfg, state) {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    sc := state.HasOwnProp("currentSceneName") ? Trim(String(state.currentSceneName)) : ""
    if (sc = "" || !cfg.HasOwnProp("EnableWS") || !cfg.EnableWS || !state.HasOwnProp("obsConnected") || !state.obsConnected || !state.HasOwnProp("obsWs") || !IsObject(state.obsWs)) {
        ApplyFreezeFilterTargetsState(cfg, state, [])
        return false
    }
    seq := (state.HasOwnProp("_freezeFilterSeq") ? Integer(state._freezeFilterSeq) : 0) + 1
    state._freezeFilterSeq := seq
    tok := String(seq)
    state._freezeFilterCtx := {
        token: tok,
        scene: sc,
        pending: 1,
        visited: Map("scn:" StrLower(sc), true),
        checkedSources: Map(),
        targets: []
    }
    return SendObsRequest(state.obsWs, "GetSourceFilterList", "FreezeFiltScene:" tok, '{"sourceName":"' EscapeJsonStr(sc) '"}')
}

_HandleObsFreezeFilterResponse(cfg, state, reqId, rawMsg) {
    if (!IsObject(state) || !state.HasOwnProp("_freezeFilterCtx") || !IsObject(state._freezeFilterCtx))
        return false
    ctx := state._freezeFilterCtx
    parsed := JsonCodec.Parse(rawMsg)
    dObj := (IsObject(parsed) && (parsed is Map) && parsed.Has("d") && (parsed["d"] is Map)) ? parsed["d"] : ""
    reqSt := (IsObject(dObj) && dObj.Has("requestStatus") && (dObj["requestStatus"] is Map)) ? dObj["requestStatus"] : ""
    ok := (IsObject(reqSt) && reqSt.Has("result")) ? !!reqSt["result"] : !RegExMatch(rawMsg, '"result"\s*:\s*false')
    rd := (IsObject(dObj) && dObj.Has("responseData") && (dObj["responseData"] is Map)) ? dObj["responseData"] : ""

    if (SubStr(reqId, 1, 16) = "FreezeFiltScene:") {
        if (SubStr(reqId, 17) != ctx.token)
            return true
        if (ok && IsObject(rd) && rd.Has("filters") && (rd["filters"] is Array)) {
            m := FindMatchingFreezeFilter(rd["filters"])
            if (IsObject(m)) {
                ; Priority 1: Scene-level Freeze Filter wins over source-level filters
                state._freezeFilterCtx := ""
                ApplyFreezeFilterTargetsState(cfg, state, [{ source: ctx.scene, filterName: m.filterName, enabled: m.enabled, isSceneLevel: true }])
                return true
            }
        }
        ; Priority 2: Crawl visible sources inside active scene (recursively across Groups & Nested Scenes)
        ctx.pending := 1
        SendObsRequest(state.obsWs, "GetSceneItemList", "FreezeFiltCrawl:" ctx.token ":0:" ctx.scene, '{"sceneName":"' EscapeJsonStr(ctx.scene) '"}')
        return true
    }

    if (SubStr(reqId, 1, 16) = "FreezeFiltCrawl:") {
        parts := StrSplit(SubStr(reqId, 17), ":", , 3)
        if (parts.Length < 3 || parts[1] != ctx.token)
            return true
        depth := Integer(parts[2])
        ctx.pending -= 1
        if (ok && IsObject(rd) && rd.Has("sceneItems") && (rd["sceneItems"] is Array)) {
            for _, item in rd["sceneItems"] {
                if !(item is Map)
                    continue
                if (item.Has("sceneItemEnabled") && !item["sceneItemEnabled"])
                    continue
                sName := item.Has("sourceName") ? Trim(String(item["sourceName"])) : ""
                sType := item.Has("sourceType") ? Trim(String(item["sourceType"])) : ""
                isGrp := item.Has("isGroup") ? !!item["isGroup"] : false
                if (sName = "")
                    continue
                if ((isGrp || sType = "OBS_SOURCE_TYPE_SCENE") && depth < 6) {
                    vKey := (isGrp ? "grp:" : "scn:") StrLower(sName)
                    if (!ctx.visited.Has(vKey)) {
                        ctx.visited[vKey] := true
                        ctx.pending += 1
                        rType := isGrp ? "GetGroupSceneItemList" : "GetSceneItemList"
                        SendObsRequest(state.obsWs, rType, "FreezeFiltCrawl:" ctx.token ":" (depth + 1) ":" sName, '{"sceneName":"' EscapeJsonStr(sName) '"}')
                    }
                }
                lowS := StrLower(sName)
                if (!ctx.checkedSources.Has(lowS)) {
                    ctx.checkedSources[lowS] := true
                    ctx.pending += 1
                    SendObsRequest(state.obsWs, "GetSourceFilterList", "FreezeFiltSrc:" ctx.token ":" sName, '{"sourceName":"' EscapeJsonStr(sName) '"}')
                }
            }
        }
        if (ctx.pending <= 0) {
            state._freezeFilterCtx := ""
            ApplyFreezeFilterTargetsState(cfg, state, ctx.targets)
        }
        return true
    }

    if (SubStr(reqId, 1, 14) = "FreezeFiltSrc:") {
        parts := StrSplit(SubStr(reqId, 15), ":", , 2)
        if (parts.Length < 2 || parts[1] != ctx.token)
            return true
        sName := parts[2]
        ctx.pending -= 1
        if (ok && IsObject(rd) && rd.Has("filters") && (rd["filters"] is Array)) {
            m := FindMatchingFreezeFilter(rd["filters"])
            if (IsObject(m))
                ctx.targets.Push({ source: sName, filterName: m.filterName, enabled: m.enabled, isSceneLevel: false })
        }
        if (ctx.pending <= 0) {
            state._freezeFilterCtx := ""
            ApplyFreezeFilterTargetsState(cfg, state, ctx.targets)
        }
        return true
    }
    return false
}

_HandleObsSourceFilterEnableEvent(cfg, state, rawMsg) {
    if (!IsObject(state))
        return false
    sName := RegExMatch(rawMsg, '"sourceName"\s*:\s*"((?:[^"\\]|\\.)*)"', &mS) ? UnescapeJsonStr(mS[1]) : ""
    fName := RegExMatch(rawMsg, '"filterName"\s*:\s*"((?:[^"\\]|\\.)*)"', &mF) ? UnescapeJsonStr(mF[1]) : ""
    fEn := RegExMatch(rawMsg, '"filterEnabled"\s*:\s*(true|false)', &mE) ? (mE[1] = "true") : ""
    if (sName = "" || fName = "" || fEn = "")
        return false
    if (state.HasOwnProp("freezeFilterTargets") && (state.freezeFilterTargets is Array) && state.freezeFilterTargets.Length > 0) {
        matched := false
        for _, t in state.freezeFilterTargets {
            if (StrLower(t.source) = StrLower(sName) && StrLower(t.filterName) = StrLower(fName)) {
                t.enabled := fEn
                matched := true
            }
        }
        if (matched) {
            ApplyFreezeFilterTargetsState(cfg, state, state.freezeFilterTargets)
            return true
        }
    }
    if (InStr(StrLower(fName), "freeze"))
        RefreshObsFreezeFilterState(cfg, state)
    return false
}

ExecuteHostToggleFreezeFilter(cfg, state, desiredEnabled := "") {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    if (!state.HasOwnProp("freezeFilterAvailable") || !state.freezeFilterAvailable)
        return false
    if (!state.HasOwnProp("freezeFilterTargets") || !(state.freezeFilterTargets is Array) || state.freezeFilterTargets.Length == 0)
        return false
    if (!cfg.HasOwnProp("EnableWS") || !cfg.EnableWS || !state.HasOwnProp("obsConnected") || !state.obsConnected || !state.HasOwnProp("obsWs") || !IsObject(state.obsWs))
        return false

    curOn := state.HasOwnProp("freezeFilterEnabled") && state.freezeFilterEnabled
    if (desiredEnabled = "") {
        targetOn := !curOn
    } else if (desiredEnabled is String) {
        dLow := StrLower(Trim(desiredEnabled))
        if (dLow = "" || dLow = "toggle")
            targetOn := !curOn
        else if (dLow = "disable" || dLow = "false" || dLow = "off" || dLow = "0")
            targetOn := false
        else
            targetOn := true
    } else {
        targetOn := !!desiredEnabled
    }
    sentAny := false
    for _, t in state.freezeFilterTargets {
        payload := '{"sourceName":"' EscapeJsonStr(t.source) '","filterName":"' EscapeJsonStr(t.filterName) '","filterEnabled":' (targetOn ? "true" : "false") '}'
        if (SendObsRequest(state.obsWs, "SetSourceFilterEnabled", "ToggleFreezeFilter", payload)) {
            t.enabled := targetOn
            sentAny := true
        }
    }
    if (sentAny) {
        ApplyFreezeFilterTargetsState(cfg, state, state.freezeFilterTargets)
        if (IsSet(SessionTimeline) && (cfg is Config))
            try SessionTimeline.Record("Scene", targetOn ? ("Freeze Filter ON (" state.freezeFilterSource ")") : ("Freeze Filter OFF (" state.freezeFilterSource ")"), state)
    }
    return sentAny
}

DispatchFreezeFilterHotkey(cfg, state) {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    if (A_IsSuspended || (IsSet(Theme) && Theme.SuspendLockCount > 0))
        return false
    if (state.HasOwnProp("hotkeysSuspended") && state.hotkeysSuspended)
        return false
    if (state.HasOwnProp("kioskLocked") && state.kioskLocked)
        return false
    return ExecuteHostToggleFreezeFilter(cfg, state)
}

ExecuteHostAudioHandoff(cfg, state, mode := "both") {
    if (!IsObject(cfg) || !IsObject(state) || !cfg.HasOwnProp("EnableWS") || !cfg.EnableWS || !state.HasOwnProp("obsConnected") || !state.obsConnected || !state.HasOwnProp("obsWs") || !IsObject(state.obsWs))
        return false
    m := StrLower(Trim(String(mode)))
    if (m = "host")
        m := "solo_a"
    else if (m = "remote")
        m := "solo_b"
    primary := cfg.HasOwnProp("targetMicName") ? Trim(cfg.targetMicName) : "Mic/Aux"
    secList := []
    if (cfg.HasOwnProp("SecondaryAudioSources") && Trim(String(cfg.SecondaryAudioSources)) != "") {
        for _, rawItem in StrSplit(String(cfg.SecondaryAudioSources), [",", ";"]) {
            it := Trim(rawItem)
            if (it != "" && StrLower(it) != StrLower(primary))
                secList.Push(it)
        }
    }
    if (m = "solo_a") {
        SendObsSetInputMute(state.obsWs, primary, false, "HandoffPrimary")
        for _, s in secList
            SendObsSetInputMute(state.obsWs, s, true, "HandoffSec")
        SyncUIState(cfg, state, false, true)
        return true
    } else if (m = "solo_b" && secList.Length > 0) {
        SendObsSetInputMute(state.obsWs, primary, true, "HandoffPrimary")
        for idx, s in secList
            SendObsSetInputMute(state.obsWs, s, (idx != 1), "HandoffSec")
        SyncUIState(cfg, state, true, true)
        return true
    } else if (m = "both") {
        SendObsSetInputMute(state.obsWs, primary, false, "HandoffPrimary")
        for _, s in secList
            SendObsSetInputMute(state.obsWs, s, false, "HandoffSec")
        SyncUIState(cfg, state, false, true)
        return true
    }
    return false
}

ExecuteHostSaveReplayBuffer(cfg, state) {
    if (!IsObject(cfg) || !IsObject(state) || !cfg.EnableWS || !state.obsConnected || !IsObject(state.obsWs))
        return false
    return SendObsRequest(state.obsWs, "SaveReplayBuffer", "HostSaveReplay")
}

ExecuteHostSessionTurnover(cfg, state, revokeGuests := true) {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    if (state.HasOwnProp("recState") && state.recState != 0) {
        if (cfg.EnableWS && state.obsConnected && IsObject(state.obsWs))
            SendObsRequest(state.obsWs, "StopRecord", "TurnoverStopRec")
        SyncRecState(cfg, state, 0)
    }
    if (IsSet(SessionTimeline)) {
        try SessionTimeline.AutoExportSidecars(state)
        try SessionTimeline.ArchiveActiveSession()
    }
    ResetHostPresenterTimer(cfg, state, 0)
    if (state.HasOwnProp("isStandby") && state.isStandby)
        ExecuteHostToggleStandby(cfg, state, false)
    if (state.HasOwnProp("isPanic") && state.isPanic)
        ExecuteHostEmergencyPanic(cfg, state, false)
    state.unreadChatCount := 0
    state.slideIndex := 0
    state.slideTotal := 0
    state.slideTitle := ""
    state.slideNotes := ""
    state.presenterSignals := []
    ExecuteHostRemoteSetMute(cfg, state, true)
    global g_HostCompanionBridge
    if (IsSet(g_HostCompanionBridge) && IsObject(g_HostCompanionBridge))
        g_HostCompanionBridge.cachedSlidePreviewBuf := ""
    if (revokeGuests && IsSet(g_HostCompanionBridge) && IsObject(g_HostCompanionBridge))
        try g_HostCompanionBridge.RevokeEphemeralGuests()
    if (IsSet(g_HostCompanionBridge) && IsObject(g_HostCompanionBridge) && g_HostCompanionBridge.HasMethod("BroadcastSessionReset"))
        try g_HostCompanionBridge.BroadcastSessionReset()
    HostBridgeBroadcastMuteState(cfg, state)
    BroadcastHostRelayDirectorState(cfg, state)
    return true
}

PushObsMuteToZoom(cfg, state, obsIsMuted, mockZoomState := "", sendFn := "") {
    confHk := GetActiveConferencingMuteHotkey(cfg)
    curSrc := state.HasOwnProp("syncSource") ? state.syncSource : ""
    if (cfg.AudioRoutingMode != 3 || (state.IsSyncing && curSrc != "obs") || confHk = "" || confHk = "None")
        return
    appType := cfg.HasOwnProp("ConferencingApp") ? cfg.ConferencingApp : "Zoom"
    confSpec := GetConferencingWindowSpec(appType)
    if (!IsObject(mockZoomState) && !WinExist(confSpec))
        return

    zoomState := IsObject(mockZoomState) ? mockZoomState : DetectZoomStates(confSpec, appType)
    if (!zoomState.hasMic || zoomState.muted == obsIsMuted)
        return

    _EngageSyncLock(state, "obs")
    targetWin := zoomState.micHwnd ? ("ahk_id " zoomState.micHwnd) : confSpec
    if (zoomState.micHwnd && !IsObject(sendFn) && IsProcessElevatedMismatch(zoomState.micHwnd)) {
        if (!state.HasOwnProp("_uipiWarned") || !state._uipiWarned) {
            state._uipiWarned := true
            if (IsSet(ShowCaptureSafeMicroToast))
                try ShowCaptureSafeMicroToast("PresenterSync: " appType " is running as Admin — relaunch PresenterSync as Admin for Mode 3 sync", 4000)
        }
    }
    if (IsObject(sendFn)) {
        sendFn.Call(FormatSendKey(confHk), targetWin)
    } else {
        ControlSendFast(confHk, targetWin)
    }
}

_ExtractConfNodeRecord(item) {
    if !IsObject(item)
        return { text: String(item), aid: "", ct: 0 }
    parts := []
    for _, prop in ["name", "helpText", "fullDescription", "value", "legacyDesc"] {
        if (item.HasOwnProp(prop)) {
            v := Trim(String(item.%prop%))
            if (v != "")
                parts.Push(v)
        }
    }
    joined := ""
    for i, p in parts
        joined .= (i > 1 ? " | " : "") p
    aid := item.HasOwnProp("automationId") ? Trim(String(item.automationId)) : ""
    ct := (item.HasOwnProp("controlType") && IsInteger(item.controlType)) ? Integer(item.controlType) : 0
    return { text: joined, aid: aid, ct: ct }
}

ParseConferencingElementNames(names, appType := "Zoom", hwnd := 0, result := "", cfg := "") {
    if (!IsObject(result))
        result := {foundWindow: false, hasMic: false, muted: false, micHwnd: 0, hasRec: false, recState: 0, hasChat: false, unreadChat: 0, cameraActive: false, raisedHandCount: 0, screenShareActive: false, uipiMismatch: false}
    if (!result.HasOwnProp("cameraActive"))
        result.cameraActive := false
    if (!result.HasOwnProp("raisedHandCount"))
        result.raisedHandCount := 0
    if (!result.HasOwnProp("screenShareActive"))
        result.screenShareActive := false
    if (!result.HasOwnProp("uipiMismatch"))
        result.uipiMismatch := false
    normApp := NormalizeConferencingApp(appType)
    kwCfg := GetConfiguredUiaKeywords(cfg)
    hasCustomMute := (IsObject(cfg) && cfg.HasOwnProp("UiaMuteKeywords") && Trim(String(cfg.UiaMuteKeywords)) != "")
    hasCustomUnmute := (IsObject(cfg) && cfg.HasOwnProp("UiaUnmuteKeywords") && Trim(String(cfg.UiaUnmuteKeywords)) != "")

    nodeList := []
    for _, rawItem in names {
        nodeList.Push(_ExtractConfNodeRecord(rawItem))
    }

    for idx, node in nodeList {
        n := node.text
        aidLow := StrLower(node.aid)
        if (n = "" && aidLow = "")
            continue
        if (!result.hasMic && !RegExMatch(n, "i)\b(when joining|on entry|all|participants|everyone|settings)\b")) {
            nLow := StrLower(Trim(n))
            matchedCustom := false
            if (hasCustomUnmute) {
                for _, uk in kwCfg.unmute {
                    if (InStr(nLow, StrLower(uk))) {
                        result.hasMic := true, result.muted := true, result.micHwnd := hwnd, matchedCustom := true
                        break
                    }
                }
            }
            if (!matchedCustom && hasCustomMute) {
                for _, mk in kwCfg.mute {
                    if (InStr(nLow, StrLower(mk))) {
                        result.hasMic := true, result.muted := false, result.micHwnd := hwnd, matchedCustom := true
                        break
                    }
                }
            }
            if (!matchedCustom) {
                if (normApp = "Microsoft Teams") {
                    if RegExMatch(n, "i)\bunmute(\b.*\bmic|\b)|^turn on microphone") {
                        result.hasMic := true, result.muted := true, result.micHwnd := hwnd
                    } else if RegExMatch(n, "i)\bmute(\b.*\bmic|\b)|^turn off microphone") {
                        result.hasMic := true, result.muted := false, result.micHwnd := hwnd
                    }
                } else if (normApp = "Google Meet") {
                    if RegExMatch(n, "i)turn on microphone|unmute microphone") {
                        result.hasMic := true, result.muted := true, result.micHwnd := hwnd
                    } else if RegExMatch(n, "i)turn off microphone|mute microphone") {
                        result.hasMic := true, result.muted := false, result.micHwnd := hwnd
                    }
                } else {
                    if RegExMatch(n, "i)\bunmute\b.*\b(audio|mic|microphone)\b|^unmute(\b|,|$)|audio,?\s*currently\s+muted|microphone\s+(is\s+)?muted") {
                        result.hasMic := true, result.muted := true, result.micHwnd := hwnd
                    } else if RegExMatch(n, "i)\bmute\b.*\b(audio|mic|microphone)\b|^mute(\b|,|$)|audio,?\s*currently\s+unmuted|microphone\s+(is\s+)?unmuted") {
                        result.hasMic := true, result.muted := false, result.micHwnd := hwnd
                    } else if RegExMatch(n, "i)activar (el )?audio|reactivar (el )?mic|réactiver le micro|mikrofon aktivieren|ativar (o )?som|إلغاء كتم|ミュート解除|取消静音") {
                        result.hasMic := true, result.muted := true, result.micHwnd := hwnd
                    } else if RegExMatch(n, "i)silenciar|couper le micro|stummschalten|desativar som|كتم الصوت|ミュート|静音") {
                        result.hasMic := true, result.muted := false, result.micHwnd := hwnd
                    }
                }
            }
        }
        if (RegExMatch(n, "i)\b(stop video|turn off camera|desactivar cámara|arrêter la vidéo|kamera ausschalten)\b"))
            result.cameraActive := true
        if (RegExMatch(n, "i)(\d+)\s*(raised hands?|hands? raised|manos levantadas|mains levées)", &mHand))
            result.raisedHandCount := Max(result.raisedHandCount, Integer(mHand[1]))
        if (RegExMatch(n, "i)\b(stop shar(ing|e)|you are screen sharing|dejar de compartir|arrêter le partage)\b"))
            result.screenShareActive := true
        if (result.recState == 0) {
            if RegExMatch(n, "i)\bresume\b.*\brecording\b|\brecording paused\b|\bpaused\b.*\brecording\b") {
                result.hasRec := true, result.recState := 2
            } else if RegExMatch(n, "i)\b(pause|stop)\b.*\brecording\b|\bthis meeting is being recorded\b|\brecording\.\.\.|\brecording in progress\b|\b(cloud|local) recording\b") {
                result.hasRec := true, result.recState := 1
            } else if (!result.hasRec && RegExMatch(n, "i)^record(\b|,|$)|^record (on this computer|to the cloud)|^start recording\b")) {
                result.hasRec := true, result.recState := 0
            }
        }
        if RegExMatch(n, "i)(?:\bchat\b.*?(\d+)\+?\s*(?:unread|new\s+messages?|messages?)|(\d+)\+?\s*(?:unread|new)\b.*\bchat|^chat\s*\((\d+)\+?\)|^chat\s+(\d+)\+?$|\bmore\b.*?(\d+)\+?\s*(?:unread|new))", &mChat) {
            result.hasChat := true
            cntStr := ""
            Loop 5 {
                if (mChat[A_Index] != "") {
                    cntStr := mChat[A_Index]
                    break
                }
            }
            if (cntStr != "")
                result.unreadChat := Max(result.unreadChat, Integer(cntStr))
        } else if RegExMatch(n, "i)^(\d+)\+?\s*(?:unread|new)\s*(?:chat\s*)?messages?\b|\bnew chat message\b", &mToast) {
            result.hasChat := true
            cnt := (mToast[1] != "") ? Integer(mToast[1]) : 1
            result.unreadChat := Max(result.unreadChat, cnt)
        } else if (RegExMatch(n, "i)^chat(\b|,|$)|open (the )?chat|show chat|chat panel|chat with everyone|in-?meeting chat") || InStr(aidLow, "chat")) {
            result.hasChat := true
            ; Look ahead 1..2 sibling nodes for detached unread badge text ("3", "99+")
            Loop 2 {
                sibIdx := idx + A_Index
                if (sibIdx > nodeList.Length)
                    break
                sib := nodeList[sibIdx]
                sibTxt := Trim(sib.text)
                if ((sib.ct == 0 || sib.ct == 50020 || sib.ct == 50025) && RegExMatch(sibTxt, "^(\d+)\+?$", &mSib)) {
                    result.unreadChat := Max(result.unreadChat, Integer(mSib[1]))
                    break
                }
            }
        }
    }
    return result
}

IsModernZoomWindowClass(winClass) {
    static zoomClasses := Map(
        "ZPContentViewWndClass", true,
        "ConfMultiTabContentWndClass", true,
        "ZPFloatVideoWndClass", true,
        "ZPChatWndClass", true,
        "ZPNotifyWndClass", true
    )
    return zoomClasses.Has(Trim(String(winClass)))
}

DetectZoomStates(targetSpec := "ahk_exe Zoom.exe", appType := "Zoom", mockElementNames := "", cfg := "") {
    result := {foundWindow: false, hasMic: false, muted: false, micHwnd: 0, hasRec: false, recState: 0, hasChat: false, unreadChat: 0, cameraActive: false, raisedHandCount: 0, screenShareActive: false, uipiMismatch: false}
    if IsObject(mockElementNames) {
        result.foundWindow := true
        return ParseConferencingElementNames(mockElementNames, appType, 1, result, cfg)
    }

    hwndList := WinGetList(targetSpec)
    if (hwndList.Length == 0)
        return result

    result.foundWindow := true
    normApp := NormalizeConferencingApp(appType)
    totalBudgetMs := 12
    pollStartQpc := UIA.NowQpc()
    for hwnd in hwndList {
        elapsedMs := UIA.ElapsedMs(pollStartQpc)
        if (elapsedMs >= totalBudgetMs)
            break
        if !DllCall("IsWindowVisible", "Ptr", hwnd)
            continue
        ww := 0, wh := 0
        winCls := ""
        try winCls := WinGetClass("ahk_id " hwnd)
        try WinGetPos(,, &ww, &wh, hwnd)
        isModernZoom := (normApp = "Zoom" && IsModernZoomWindowClass(winCls))
        minW := isModernZoom ? 24 : 50
        minH := isModernZoom ? 20 : 50
        if (ww < minW || wh < minH)
            continue
        remBudget := Max(1.0, totalBudgetMs - UIA.ElapsedMs(pollStartQpc))
        nodes := UIA.FindConferencingNodes(hwnd, remBudget, 160)
        ParseConferencingElementNames(nodes, appType, hwnd, result, cfg)
        if (!result.hasMic && UIA.IsWindowElevatedMismatch(hwnd))
            result.uipiMismatch := true
        if (result.hasMic && result.hasRec && result.recState > 0 && result.hasChat && result.unreadChat > 0)
            break
    }
    return result
}

ZoomStateMonitor(cfg, state) {
    if (!cfg.EnableZoom && !cfg.EnableWS)
        return

    ; #5: Throttle idle no-window conferencing scans to 1000ms (every 2nd 500ms tick) while keeping 500ms when active
    if (!state.HasOwnProp("_zoomHadWindow") || !state._zoomHadWindow) {
        idleSkip := state.HasOwnProp("_zoomIdleToggle") ? !state._zoomIdleToggle : false
        state._zoomIdleToggle := idleSkip
        if (idleSkip)
            return
    } else {
        state._zoomIdleToggle := false
    }

    resolvedApp := ResolveAutoConfAppTarget(cfg, state)
    appType := (resolvedApp != "") ? resolvedApp : (cfg.HasOwnProp("ConferencingApp") ? cfg.ConferencingApp : "Zoom")
    CheckMeetBackgroundTabWarning(cfg, state)
    confSpec := GetConferencingWindowSpec(appType)
    zoomInfo := DetectZoomStates(confSpec, appType, "", cfg)
    state._zoomHadWindow := !!zoomInfo.foundWindow

    if (!zoomInfo.hasMic) {
        if (zoomInfo.HasOwnProp("uipiMismatch") && zoomInfo.uipiMismatch && (!state.HasOwnProp("_uipiPollWarned") || !state._uipiPollWarned)) {
            state._uipiPollWarned := true
            if (IsSet(DiagnosticLogger))
                try DiagnosticLogger.RecordBreadcrumb("UIA", "ElevationMismatch", appType " running elevated; UIA access may be limited")
        }
        if (zoomInfo.foundWindow && state.HasOwnProp("zoomConnected") && state.zoomConnected) {
            emptyPolls := (state.HasOwnProp("_zoomEmptyPolls") ? Integer(state._zoomEmptyPolls) : 0) + 1
            state._zoomEmptyPolls := emptyPolls
            if (emptyPolls < 3) {
                ; Auto-hidden toolbar grace hold while meeting HWND remains active
                if (zoomInfo.hasChat)
                    SyncChatState(cfg, state, zoomInfo.unreadChat)
                return
            }
        }
        state._zoomEmptyPolls := 0
        CheckConfMeetingEndAutoMute(cfg, state, false)
        SyncChatState(cfg, state, zoomInfo.hasChat ? zoomInfo.unreadChat : 0)
        wasConn := state.zoomConnected
        state.zoomConnected := false
        state.zoomLastMuted := -1
        state.zoomRecGraceUntil := 0
        state.zoomSawRecControl := false
        ; #6/#5: Only sync conf recording off if conferencing recording was actually active (avoids redundant 500ms SyncRecState calls)
        if (cfg.EnableZoom && state.HasOwnProp("confRecState") && state.confRecState != 0)
            SyncRecState(cfg, state, 0, -1, "conf")
        if (wasConn && state.HasOwnProp("refreshHelpFn") && state.refreshHelpFn)
            try state.refreshHelpFn.Call()
        return
    }

    state._zoomEmptyPolls := 0
    CheckConfMeetingEndAutoMute(cfg, state, true)
    if (zoomInfo.hasChat)
        SyncChatState(cfg, state, zoomInfo.unreadChat)
    else
        SyncChatState(cfg, state, 0)

    wasConn := state.zoomConnected
    state.zoomConnected := (cfg.EnableZoom && zoomInfo.hasMic)
    if (state.zoomConnected != wasConn && state.HasOwnProp("refreshHelpFn") && state.refreshHelpFn)
        try state.refreshHelpFn.Call()

    state.cameraActive := zoomInfo.HasOwnProp("cameraActive") ? !!zoomInfo.cameraActive : false
    state.raisedHandCount := zoomInfo.HasOwnProp("raisedHandCount") ? Integer(zoomInfo.raisedHandCount) : 0
    state.screenShareActive := zoomInfo.HasOwnProp("screenShareActive") ? !!zoomInfo.screenShareActive : false

    if (cfg.AudioRoutingMode == 3 && !state.IsSyncing) {
        if (state.zoomLastMuted != -1 && zoomInfo.muted != state.zoomLastMuted && zoomInfo.muted != state.isMuted) {
            sentObs := false
            if (cfg.EnableWS && state.obsConnected)
                sentObs := SendObsSetInputMuteGroup(cfg, state.obsWs, zoomInfo.muted)
            if (!sentObs && cfg.ObsMuteHotkey != "None" && cfg.ObsMuteHotkey != "" && WinExist("ahk_exe obs64.exe"))
                sentObs := ControlSendFast(cfg.ObsMuteHotkey, "ahk_exe obs64.exe")
            if (sentObs)
                _EngageSyncLock(state, "zoom")
        } else if (state.zoomLastMuted == zoomInfo.muted && zoomInfo.muted != state.isMuted && cfg.EnableWS && state.obsConnected) {
            ; Mode 3 target-state reconciler: OBS is authoritative when Zoom settled out-of-sync
            PushObsMuteToZoom(cfg, state, state.isMuted, zoomInfo)
        }
    }

    if (cfg.EnableZoom) {
        ; Mic mute follows Zoom only when OBS is not the mute authority; recording is tracked simultaneously.
        if (!cfg.EnableWS)
            SyncUIState(cfg, state, zoomInfo.muted)
        if (zoomInfo.hasRec) {
            state.zoomSawRecControl := true
            if (A_TickCount >= state.zoomRecGraceUntil)
                SyncRecState(cfg, state, zoomInfo.recState, -1, "conf")
        } else if (state.zoomSawRecControl && A_TickCount >= state.zoomRecGraceUntil) {
            state.zoomSawRecControl := false
            SyncRecState(cfg, state, 0, -1, "conf")
        }
    }
    state.zoomLastMuted := zoomInfo.muted
}

UpdateZoomMonitorTimer(cfg, state) {
    if (!IsObject(state) || !state.HasOwnProp("zoomTimerFn") || !IsObject(state.zoomTimerFn))
        return
    if (cfg.EnableZoom || cfg.AudioRoutingMode == 3)
        SetTimer state.zoomTimerFn, UIConstants.ZOOM_POLL_INTERVAL_MS
    else
        SetTimer state.zoomTimerFn, 0
}
