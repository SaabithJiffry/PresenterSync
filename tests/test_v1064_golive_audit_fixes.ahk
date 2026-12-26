; ==============================================================================
; Test Suite: test_v1064_golive_audit_fixes.ahk
; Description: Deterministic regression tests for Go-Live Audit fixes across
;              Dual-Deck Sync (A1-A6), WAN Relay Protocol v2 parity (B1),
;              Banner Virtual Desktop / Theme.OpenWindows lifecycle (C1-C2),
;              and Web Remote alert suppression parity (E1).
; ==============================================================================

#Requires AutoHotkey v2.0
#SingleInstance Force
#Warn VarUnset, StdOut
SetTimer(() => ExitApp(124), -45000)
OnError((err, mode) => (FileAppend("UNHANDLED_ERR: " err.Message " (" err.What ") at " err.File ":" err.Line "`n", "*"), ExitApp(1)))

global g_IsTestMode := true
global g_HostCompanionBridge := ""

#Include "%A_LineFile%\..\..\Lib\Gdip.ahk"
#Include "%A_LineFile%\..\..\Lib\DiagnosticLogger.ahk"
#Include "%A_LineFile%\..\..\Lib\SessionTimeline.ahk"
#Include "%A_LineFile%\..\..\Lib\GUI_Config.ahk"
#Include "%A_LineFile%\..\..\Lib\OBS_Network.ahk"
#Include "%A_LineFile%\..\..\Lib\SceneFreezeMonitor.ahk"
#Include "%A_LineFile%\..\..\Lib\HudRenderer.ahk"
#Include "%A_LineFile%\..\..\Lib\DualDeckSync.ahk"
#Include "%A_LineFile%\..\..\Lib\WebRemoteUI.ahk"
#Include "%A_LineFile%\..\..\Lib\HostBridge.ahk"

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

tmpIni := A_Temp "\PresenterSync_v1064_audit_" A_TickCount ".ini"
try FileDelete(tmpIni)
cfg := Config(tmpIni)
state := OverlayState(cfg)
state.hudCfg := cfg
Theme.Init("Dark")

; =============================================================================
; A1: Remote ppt_next / ppt_prev bypasses local cfg.EnablePPT=false
; =============================================================================
primSrc := FileRead(A_LineFile "\..\..\PresenterSync.ahk")
AssertTrue(InStr(primSrc, 'AppState.pptNextFn := (*) => SendToPPT(AppConfig, "{Right}", true)') > 0, "A1: pptNextFn invokes SendToPPT with fromRemote=true")
AssertTrue(InStr(primSrc, 'AppState.pptPrevFn := (*) => SendToPPT(AppConfig, "{Left}", true)') > 0, "A1: pptPrevFn invokes SendToPPT with fromRemote=true")
AssertTrue(InStr(primSrc, 'if (!fromRemote && !cfg.EnablePPT)') > 0, "A1: SendToPPT bypasses EnablePPT gate when invoked remotely")

; =============================================================================
; A2: Unlinked Hybrid/LocalDual HostBridge & WAN slide_sync MUST NOT advance local Deck A
; =============================================================================
hbSrc := FileRead(A_LineFile "\..\..\Lib\HostBridge.ahk")
AssertTrue(InStr(hbSrc, 'if ((ssTgtLow = "all" && syncAllowed) || ssTgtLow = "decka" || ssTgtLow = "a")') > 0, "A2: HostBridge slide_sync gates local Deck A on syncAllowed when targetDeck=all")
obsSrc := FileRead(A_LineFile "\..\..\Lib\OBS_Network.ahk")
AssertTrue(InStr(obsSrc, 'if ((ssTgtLow = "all" && syncAllowed) || ssTgtLow = "decka" || ssTgtLow = "a")') > 0, "A2: WAN Relay slide_sync gates local Deck A on syncAllowed when targetDeck=all")

; =============================================================================
; A3 & B1: WAN Relay Dual-Deck telemetry parity + WAN->WAN slide_sync fan-out + blackout/set_link
; =============================================================================
cfg.DualDeckMode := "Hybrid"
cfg.DualDeckLinked := false
cfg.DualDeckLabelA := "English"
cfg.DualDeckLabelB := "Spanish"
cfg.InternetPairingCode := "PS-TEST-9988"
cfg.obsPassword := "secret123"
state.dualDeckSlideA := 4
state.dualDeckSlideB := 3

relJson := FormatRelayStatePayload(cfg, state, "state", 1, 1700000000, "sid1")
AssertTrue(InStr(relJson, '"dualDeckEnabled":true') > 0, "B1: WAN Relay telemetry serializes dualDeckEnabled=true")
AssertTrue(InStr(relJson, '"dualDeckMode":"Hybrid"') > 0, "B1: WAN Relay telemetry serializes dualDeckMode")
AssertTrue(InStr(relJson, '"dualDeckLinked":false') > 0, "B1: WAN Relay telemetry serializes dualDeckLinked=false")
AssertTrue(InStr(relJson, '"dualDeckLabelA":"English"') > 0, "B1: WAN Relay telemetry serializes dualDeckLabelA")
AssertTrue(InStr(relJson, '"dualDeckLabelB":"Spanish"') > 0, "B1: WAN Relay telemetry serializes dualDeckLabelB")
AssertTrue(InStr(relJson, '"dualDeckSlideA":4') > 0, "B1: WAN Relay telemetry serializes dualDeckSlideA")
AssertTrue(InStr(relJson, '"dualDeckSlideB":3') > 0, "B1: WAN Relay telemetry serializes dualDeckSlideB")

encEnv := EncryptRelayPayload(relJson, cfg.InternetPairingCode, cfg.obsPassword)
parsedEnv := ParseRelayEnvelope(encEnv, cfg.InternetPairingCode, cfg.obsPassword, "", false)
AssertTrue(IsObject(parsedEnv) && parsedEnv.ok, "B1: Encrypted WAN Relay envelope decrypts cleanly")
AssertEq(parsedEnv.dualDeckEnabled, true, "B1: ParseRelayEnvelope extracts dualDeckEnabled=true")
AssertEq(parsedEnv.dualDeckMode, "Hybrid", "B1: ParseRelayEnvelope extracts dualDeckMode=Hybrid")
AssertEq(parsedEnv.dualDeckLinked, false, "B1: ParseRelayEnvelope extracts dualDeckLinked=false")
AssertEq(parsedEnv.dualDeckLabelA, "English", "B1: ParseRelayEnvelope extracts dualDeckLabelA")
AssertEq(parsedEnv.dualDeckLabelB, "Spanish", "B1: ParseRelayEnvelope extracts dualDeckLabelB")
AssertEq(parsedEnv.dualDeckSlideA, 4, "B1: ParseRelayEnvelope extracts dualDeckSlideA=4")
AssertEq(parsedEnv.dualDeckSlideB, 3, "B1: ParseRelayEnvelope extracts dualDeckSlideB=3")

; A3: Verify WAN incoming slide_sync republishes to WAN peers (with ttl-1) AND dual_deck_control supports set_link & blackout
AssertTrue(InStr(obsSrc, 'PublishHostRelaySlideSync(cfg, state, ssAct, ssTgt, ssIdx, ssOrg, ssCid, nextTtl)') > 0, "A3: WAN Relay slide_sync fans out to WAN peers with ttl-1")
AssertTrue(InStr(obsSrc, 'else if (subAct = "set_link")') > 0, "A3: WAN Relay dual_deck_control handles set_link")
AssertTrue(InStr(obsSrc, 'else if (subAct = "blackout")') > 0, "A3: WAN Relay dual_deck_control handles blackout")

; Execute WAN dual_deck_control set_link=true cleanly via HandleHostRelayMessage
DualDeckSync.ResetLoopShield()
cfg.EnableInternetRelay := true
cfg.DualDeckLinked := false
pktSetLink := FormatEncryptedRelayPacket("remote", "dual_deck_control", "set_link;1", cfg.InternetPairingCode, cfg.obsPassword, state)
HandleHostRelayMessage(cfg, state, "", pktSetLink)
AssertEq(cfg.DualDeckLinked, true, "A3: HandleHostRelayMessage processes dual_deck_control set_link=1")

; =============================================================================
; A5 & A6: Remote hook prefix + synthetic guard; Canva/browser PostMessage lParam + FocusSwap fast-path
; =============================================================================
remSrc := FileRead(A_LineFile "\..\..\PresenterSync_Remote.ahk")
AssertTrue(InStr(remSrc, 'if (DualDeckSync.IsSyntheticGuarded())') > 0, "A5: Remote SendRemoteBridgeDeckCommand checks DualDeckSync.IsSyntheticGuarded()")
AssertTrue(InStr(remSrc, 'regHk := (useHook && SubStr(hkVal, 1, 1) != "$") ? ("$" hkVal) : hkVal') > 0, "A5: Remote slide hotkeys enforce $ keyboard hook prefix")
AssertTrue(InStr(remSrc, 'dualDeckEnabled: telObj.HasOwnProp("dualDeckEnabled")') > 0, "B1: Windows Remote hydrates Dual-Deck fields from WAN Relay telemetry")

ddSrc := FileRead(A_LineFile "\..\..\Lib\DualDeckSync.ahk")
AssertTrue(InStr(ddSrc, 'InStr(ttl, "Canva")') > 0, "A6: EnumerateCandidateWindows discovers Canva browser tabs")
AssertTrue(InStr(ddSrc, 'MapVirtualKeyW') > 0 && InStr(ddSrc, '0x01000000') > 0, "A6: Chromium PostMessageW builds scanCode + extended-key lParam")
AssertTrue(InStr(ddSrc, 'if (prevFg == targetHwnd)') > 0, "A6: _FocusSwapSend skips sleep when target window is already foreground")

; =============================================================================
; C1 & C2: Virtual Desktop coverage + Zero Theme.OpenWindows leaks on ALL banners
; =============================================================================
hudSrc := FileRead(A_LineFile "\..\..\Lib\HudRenderer.ahk")
AssertTrue(InStr(hudSrc, 'VirtualDesktopHelper.EnsureWindowOnCurrentDesktop(state._osMicAlertBannerGui.Hwnd)') > 0, "C1: EnsurePrimaryOverlaysOnCurrentDesktop covers _osMicAlertBannerGui")
AssertTrue(InStr(hudSrc, 'VirtualDesktopHelper.EnsureWindowOnCurrentDesktop(state._recReminderBannerGui.Hwnd)') > 0, "C1: EnsurePrimaryOverlaysOnCurrentDesktop covers _recReminderBannerGui")
AssertTrue(InStr(hudSrc, 'CaptureSafety.EnsureTopmostNoActivate(state._osMicAlertBannerGui.Hwnd, forceReassert)') > 0, "C1: PrimaryZOrderWatchdogTick covers _osMicAlertBannerGui")
AssertTrue(InStr(hudSrc, 'CaptureSafety.EnsureTopmostNoActivate(state._recReminderBannerGui.Hwnd, forceReassert)') > 0, "C1: PrimaryZOrderWatchdogTick covers _recReminderBannerGui")

; Live zero-leak check across Dead-Mic, Rec-Reminder, and Scene-Freeze banner show/dismiss cycles
beforeCnt := Theme.OpenWindows.Count
Loop 2 {
    ShowMicNoSignalBanner(cfg, state)
    DismissMicNoSignalBanner(state)
    ShowRecReminderBanner(cfg, state, "paused_speaking")
    DismissRecReminderBanner(state)
    ShowSceneFreezeBanner(cfg, state, "frozen", "TestCamera", "camera_frozen")
    HideSceneFreezeBanner(state)
}
AssertEq(Theme.OpenWindows.Count, beforeCnt, "C2: Dead-Mic, Rec-Reminder, and Scene-Freeze banners leave ZERO Theme.OpenWindows leaks")
AssertTrue(InStr(remSrc, 'Theme.UnregisterWindow(state._remoteFreezeBannerGui)') > 0, "C2: HideRemoteFreezeBanner unregisters from Theme.OpenWindows")
AssertTrue(InStr(remSrc, 'Theme.UnregisterWindow(state._remoteDeadMicBannerGui)') > 0, "C2: HideRemoteDeadMicBanner unregisters from Theme.OpenWindows")

; =============================================================================
; E1: Web Remote renderMicPillVisual respects alertsEnabled
; =============================================================================
webHtml := BuildWebRemoteHtml("10.6.3")
AssertTrue(InStr(webHtml, 'function renderMicPillVisual(){const btn=qs("micBtn"),lbl=qs("micLbl"),sub=qs("micSub"),wb=qs("warnBadge");if(!btn||!lbl||!sub)return;btn.className="pill role-ctl "+(lastState.isMuted?"muted":"live")+(alertsEnabled&&lastState.isMuted&&lastState.voiceWhileMuted?" warn":"");') > 0, "E1: Web Remote renderMicPillVisual respects alertsEnabled on optimistic mic pill update")
AssertTrue(InStr(webHtml, 'if(wb)wb.classList.toggle("hide",!(alertsEnabled&&lastState.isMuted&&lastState.voiceWhileMuted));') > 0, "E1: Web Remote renderMicPillVisual respects alertsEnabled on warnBadge")

try FileDelete(tmpIni)
try FileAppend("PASS=" passed " FAIL=" failed "`n", "*")
ExitApp(failed > 0 ? 1 : 0)
