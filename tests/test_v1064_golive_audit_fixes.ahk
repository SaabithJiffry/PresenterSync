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
; E1: Web Remote renderMicPillVisual respects alertsEnabled & resetToAuth cleans banners (R2-4)
; =============================================================================
webHtml := BuildWebRemoteHtml("10.6.3")
AssertTrue(InStr(webHtml, 'function renderMicPillVisual(){const btn=qs("micBtn"),lbl=qs("micLbl"),sub=qs("micSub"),wb=qs("warnBadge");if(!btn||!lbl||!sub)return;btn.className="pill role-ctl "+(lastState.isMuted?"muted":"live")+(alertsEnabled&&lastState.isMuted&&lastState.voiceWhileMuted?" warn":"");') > 0, "E1: Web Remote renderMicPillVisual respects alertsEnabled on optimistic mic pill update")
AssertTrue(InStr(webHtml, 'if(wb)wb.classList.toggle("hide",!(alertsEnabled&&lastState.isMuted&&lastState.voiceWhileMuted));') > 0, "E1: Web Remote renderMicPillVisual respects alertsEnabled on warnBadge")
AssertTrue(InStr(webHtml, 'if(qs("clipBanner"))qs("clipBanner").classList.add("hide");') > 0 && InStr(webHtml, 'if(qs("dualDeckBar"))qs("dualDeckBar").classList.add("hide");') > 0 && InStr(webHtml, 'if(qs("stageTimerBar"))qs("stageTimerBar").classList.add("hide");') > 0, "R2-4: Web Remote resetToAuth hides clipBanner, dualDeckBar, and stageTimerBar on disconnect")

; =============================================================================
; R2-1 / R2-2 / R2-3: Round 2 Adversarial Audit Regression Assertions
; =============================================================================
; R2-1: Broadcast mode + DualDeckLinked=false MUST block "all" broadcast while allowing targeted A/B nudges
hbR2 := HostCompanionBridge()
hbR2.cfg := cfg
hbR2.state := state
hbR2.running := true
bcastLog := []
class MockCliR2 {
    kind := "ws"
    authenticated := true
    deviceId := ""
    __New(id) {
        this.deviceId := id
    }
}
hbR2.clients := Map(1, MockCliR2("r2-a"), 2, MockCliR2("r2-b"))
hbR2.DefineProp("_QueueWsFrame", { Call: (self, cli, op, payload) => (InStr(payload, '"type":"slide_sync"') ? bcastLog.Push({ dev: cli.deviceId, payload: payload }) : 0) })
g_HostCompanionBridge := hbR2
cfg.DualDeckMode := "Broadcast"
cfg.DualDeckLinked := false
DualDeckSync.ResetLoopShield()
resUnlAll := DualDeckSync.DispatchLocalOrigin(cfg, state, "next", "all")
AssertEq(resUnlAll.broadcastCount, 0, "R2-1: Broadcast mode while Unlinked blocks targetDeck='all' broadcast")
AssertEq(bcastLog.Length, 0, "R2-1: Zero slide_sync frames sent on 'all' while Unlinked")
resNdgA := DualDeckSync.NudgeDeck(cfg, state, "A", "next")
AssertEq(resNdgA.broadcastCount, 2, "R2-1: Targeted Deck A nudge still broadcasts cleanly while Unlinked")
AssertTrue(bcastLog.Length >= 1 && InStr(bcastLog[1].payload, '"targetDeck":"DeckA"') > 0, "R2-1: Targeted nudge specifies DeckA")
bcastLog := []
resNdgB := DualDeckSync.NudgeDeck(cfg, state, "B", "prev")
AssertEq(resNdgB.broadcastCount, 2, "R2-1: Targeted Deck B nudge still broadcasts cleanly while Unlinked")
AssertTrue(bcastLog.Length >= 1 && InStr(bcastLog[1].payload, '"targetDeck":"DeckB"') > 0, "R2-1: Targeted nudge specifies DeckB")
hbR2.running := false
g_HostCompanionBridge := ""

; R2-2: PublishHostRelaySlideSync legacy plaintext fallback uses real auth token (never literal 'none')
class MockRelWsR2 {
    sent := []
    sendText(s) {
        this.sent.Push(s)
    }
}
mockRelR2 := MockRelWsR2()
cfg.RemoteNetworkMode := "Internet"
cfg.EnableRemoteConnections := true
cfg.EnableRelayEncryption := false
cfg.InternetPairingCode := "PS-R2-AUTH"
cfg.obsPassword := "passR2"
PublishHostRelaySlideSync(cfg, state, "next", "DeckB", 0, "host", "r2-leg-1", 1, mockRelR2)
expectedTokR2 := GetInternetRelayAuthToken(cfg.InternetPairingCode, cfg.obsPassword)
AssertEq(mockRelR2.sent.Length, 1, "R2-2: Legacy plaintext PublishHostRelaySlideSync emits 1 packet")
AssertTrue(InStr(mockRelR2.sent[1], expectedTokR2) > 0 && !InStr(mockRelR2.sent[1], "|none"), "R2-2: Legacy plaintext slide_sync uses real InternetRelayAuthToken (not 'none')")
cfg.EnableRelayEncryption := true

; R2-3: SendToPPT forwards fromRemote=true into DualDeckSync.DispatchAction for accurate Remote timeline attribution
AssertTrue(InStr(primSrc, 'DualDeckSync.DispatchAction(cfg, AppState, ddAct, "all", { fromRemote: true, originDeviceId: "host", ttl: 1') > 0, "R2-3: SendToPPT forwards fromRemote=true into DualDeckSync.DispatchAction")

; =============================================================================
; 6. Round 3: 3-Level HUD Corner Style (Pill / Rounded / Crisp) & Legacy Migration
; =============================================================================
AssertEq(NormalizeCornerStyle("pill"), "pill", "R3-1: NormalizeCornerStyle('pill') == 'pill'")
AssertEq(NormalizeCornerStyle("Rounded"), "rounded", "R3-1: NormalizeCornerStyle('Rounded') == 'rounded'")
AssertEq(NormalizeCornerStyle("Crisp (Subtle)"), "crisp", "R3-1: NormalizeCornerStyle('Crisp (Subtle)') == 'crisp'")
AssertEq(NormalizeCornerStyle("", true), "pill", "R3-1: Blank CornerStyle + legacySleek=true migrates to 'pill'")
AssertEq(NormalizeCornerStyle("", false), "rounded", "R3-1: Blank CornerStyle + legacySleek=false migrates to 'rounded'")

; Strict monotonic corner radii across all pill heights (26..40) and scales (0.75..1.5)
for _, scR3 in [0.75, 1.0, 1.25, 1.5] {
    for _, hBase in [26, 30, 34, 40] {
        hScaled := Round(hBase * scR3)
        rCrisp := GetCornerRadius({ IndicatorScale: scR3, CornerStyle: "crisp", SleekCorners: false, _cornerStyleExplicit: true }, hScaled)
        rRounded := GetCornerRadius({ IndicatorScale: scR3, CornerStyle: "rounded", SleekCorners: false, _cornerStyleExplicit: true }, hScaled)
        rPill := GetCornerRadius({ IndicatorScale: scR3, CornerStyle: "pill", SleekCorners: true, _cornerStyleExplicit: true }, hScaled)
        AssertTrue(rCrisp < rRounded && rRounded < rPill, "R3-2: Strict monotonic radii crisp(" Round(rCrisp, 2) ") < rounded(" Round(rRounded, 2) ") < pill(" Round(rPill, 2) ") at h=" hBase " sc=" scR3)
        AssertTrue(Abs(rPill - (hScaled / 2.0)) < 0.01, "R3-2: Pill radius equals h/2 at h=" hBase " sc=" scR3)
    }
}

; Legacy SleekCorners INI migration on Windows Primary Config
migIni1 := A_Temp "\PresenterSync_r3_mig1_" A_TickCount ".ini"
migIni0 := A_Temp "\PresenterSync_r3_mig0_" A_TickCount ".ini"
migIniC := A_Temp "\PresenterSync_r3_migC_" A_TickCount ".ini"
try FileDelete(migIni1), FileDelete(migIni0), FileDelete(migIniC)
FileAppend("[Settings]`r`nSleekCorners=1`r`n", migIni1)
FileAppend("[Settings]`r`nSleekCorners=0`r`n", migIni0)
FileAppend("[Settings]`r`nCornerStyle=crisp`r`nSleekCorners=1`r`n", migIniC)
cfgMig1 := Config(migIni1)
cfgMig0 := Config(migIni0)
cfgMigC := Config(migIniC)
AssertEq(cfgMig1.CornerStyle, "pill", "R3-3: Missing CornerStyle + SleekCorners=1 migrates to 'pill'")
AssertTrue(cfgMig1.SleekCorners, "R3-3: Migrated 'pill' keeps SleekCorners=true synced")
AssertEq(cfgMig0.CornerStyle, "rounded", "R3-3: Missing CornerStyle + SleekCorners=0 migrates to 'rounded'")
AssertTrue(!cfgMig0.SleekCorners, "R3-3: Migrated 'rounded' keeps SleekCorners=false synced")
AssertEq(cfgMigC.CornerStyle, "crisp", "R3-3: Explicit CornerStyle=crisp overrides legacy SleekCorners=1")
AssertTrue(!cfgMigC.SleekCorners, "R3-3: Explicit 'crisp' syncs SleekCorners=false")
try FileDelete(migIni1), FileDelete(migIni1 ".bak"), FileDelete(migIni0), FileDelete(migIni0 ".bak"), FileDelete(migIniC), FileDelete(migIniC ".bak")

; Verify CornerStyle is registered in Portable Prefs allowlist, ControlCenter Quick Search, and Windows Remote
hasCornerSpec := false
for _, sp in cfg.GetProfileFieldSpecs() {
    if (sp.key = "CornerStyle" && sp.prop = "CornerStyle")
        hasCornerSpec := true
}
AssertTrue(hasCornerSpec, "R3-4: CornerStyle registered in Config.GetProfileFieldSpecs() for Portable Prefs JSON")
ccSrc := FileRead(A_ScriptDir "\..\Lib\ControlCenter.ahk")
AssertTrue(InStr(ccSrc, '"ddlCornerStyle"') > 0 && InStr(ccSrc, 'corner corners style sleek pill rounded crisp') > 0, "R3-4: ControlCenter Quick Search indexes ddlCornerStyle with corner/sleek/pill/rounded/crisp")
AssertTrue(InStr(remSrc, 'key: "CornerStyle"') > 0 && InStr(remSrc, 'SetRemoteCornerStyle') > 0 && InStr(remSrc, 'Crisp (Subtle)') > 0, "R3-4: Windows Remote registers CornerStyle allowlist, migration, and 3-level Tray submenu")
AssertTrue(InStr(remSrc, 'ddlRemCornerStyle') > 0 && InStr(remSrc, 'WindowFit.RegisterAnchor(dlg, ddlRemCornerStyle') > 0, "R4-V1: ShowRemoteConnectionUI exposes 3-level Corner Style dropdown anchored via WindowFit")
AssertTrue(InStr(webHtml, '.ddBtn{min-height:44px;min-width:44px') > 0 && !InStr(webHtml, 'id="stTmrPauseBtn" type="button" class="sm role-ctl" style="min-height:36px"'), "R4-V2: Web Remote Dual-Deck and Stage Timer mobile touch targets >= 44px")

try FileDelete(tmpIni)
try FileAppend("PASS=" passed " FAIL=" failed "`n", "*")
ExitApp(failed > 0 ? 1 : 0)
