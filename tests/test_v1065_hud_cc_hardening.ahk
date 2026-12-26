; ==============================================================================
; Test Suite: test_v1065_hud_cc_hardening.ahk
; Description: Regression verification for:
;   1. Control Center OnApplyClick & sibling handlers surviving window destroy
;   2. VCAM + all 11 Primary HUD pill surfaces rendering 2-stage hold rings
;      across Pill / Rounded / Crisp corner styles & Text / Icon-Only modes,
;      plus SecondaryMic stage isolation & Studio 2-stage color
;   3. Control Center Tab 4 Layer 5 Stream & Bitrate HUD checkbox (2-way sync,
;      Disable All Extra HUDs, Quick Search, INI persistence)
;   4. Auxiliary overlay lifecycle, theme parity, SuspendLockCount balance,
;      and live recording/stream timer restoration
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
#Include "%A_LineFile%\..\..\Lib\DiagnosticLogger.ahk"
#Include "%A_LineFile%\..\..\Lib\SessionTimeline.ahk"
#Include "%A_LineFile%\..\..\Lib\OBS_Network.ahk"
#Include "%A_LineFile%\..\..\Lib\SceneFreezeMonitor.ahk"
#Include "%A_LineFile%\..\..\Lib\GUI_Config.ahk"
#Include "%A_LineFile%\..\..\Lib\DualDeckSync.ahk"
#Include "%A_LineFile%\..\..\Lib\WindowFit.ahk"
#Include "%A_LineFile%\..\..\Lib\HudSnakeGame.ahk"
#Include "%A_LineFile%\..\..\Lib\HudArcadeBase.ahk"
#Include "%A_LineFile%\..\..\Lib\ArcadeVault.ahk"
#Include "%A_LineFile%\..\..\Lib\Arcade\GameDinoRunner.ahk"

Gdip.Startup()

passed := 0
failed := 0

AssertTrue(cond, label) {
    global passed, failed
    if (cond) {
        passed++
    } else {
        failed++
        FileAppend("FAIL: " label "`n", "*")
    }
}

tmpIni := A_Temp "\ps_test_v1065_" A_TickCount ".ini"
try FileDelete(tmpIni)

cfg := Config(tmpIni)
cfg.ShowIndicator := true
cfg.ShowExtraHuds := true
cfg.EnableWS := true
cfg.EnableZoom := true
cfg.ShowZoomLayerHud := true
cfg.ShowZoomChatHud := true
cfg.ShowZoomRecHud := true
cfg.ShowRow2RecChatHud := true
cfg.ShowRow3StudioSceneHud := true
cfg.ShowFreezeHud := true
cfg.ShowStreamHud := true
cfg.ShowSecondaryMicHud := true
cfg.ShowText := true
cfg.EnableHudClickActions := true
cfg.CornerStyle := "rounded"

state := OverlayState(cfg)
state.obsTimerFn := ""
state.relayTimerFn := ""
state.zoomTimerFn := ""
Theme.Init("Dark")
state.obsConnected := true
state.freezeFilterAvailable := true
state.freezeFilterEnabled := false
state.currentSceneName := "Main Camera"
InitHUD(cfg, state, false)

; ==============================================================================
; SECTION 1: Control Center OnApplyClick & Sibling Destruction Safety
; ==============================================================================
ccGui := ShowControlCenterWindow(cfg, state, 4)
AssertTrue(IsObject(ccGui) && ccGui.Hwnd != 0, "S1: Control Center opened cleanly")

; Destroy ccGui mid-apply via rebuildTrayFn hook (simulates Escape/Close during synchronous backend sync)
midApplyTrack := { fired: false }
prevRebuild := state.HasOwnProp("rebuildTrayFn") ? state.rebuildTrayFn : ""
state.rebuildTrayFn := (*) => (
    !midApplyTrack.fired ? (
        midApplyTrack.fired := true,
        Theme.UnregisterWindow(ccGui, "PresenterSync - Control Center"),
        ccGui._closed := true,
        Theme.ReleaseSuspend(),
        ccGui.Destroy()
    ) : 0
)
midApplyErr := ""
try {
    ccGui._applyClickFn.Call()
} catch as e {
    midApplyErr := e.Message
}
state.rebuildTrayFn := prevRebuild
AssertTrue(midApplyTrack.fired, "S1: Mid-apply destruction hook fired")
AssertTrue(midApplyErr = "", "S1: OnApplyClick survived mid-apply Control Center destruction without error (err='" midApplyErr "')")

; Post-destroy invocations of OnApplyClick / Search handlers must never throw
; (even if _closed flag was NOT flipped before raw Destroy!)
ccGui._closed := false
postDestroyErr := ""
try {
    ccGui._applyClickFn.Call()
    ccGui._searchUpdateFn.Call()
    ccGui._searchJumpFn.Call(1)
} catch as e {
    postDestroyErr := e.Message
}
ccGui._closed := true
AssertTrue(postDestroyErr = "", "S1: Post-destroy Control Center handlers returned safely (err='" postDestroyErr "')")
AssertTrue(Theme.SuspendLockCount == 0, "S1: Theme.SuspendLockCount restored to 0 after Control Center destroy (got " Theme.SuspendLockCount ")")

; ==============================================================================
; SECTION 2: VCAM & All 11 Primary HUD Pill Surfaces Hold-Ring Audit
; ==============================================================================
lastRenderCalls := Map()
origRenderPill := Gdip.GetMethod("RenderPill")
Gdip.DefineProp("RenderPill", {
    Call: (self, hwnd, x, y, w, h, bgArgb, borderArgb, alpha, radius, iconCfg := "", labelCfg := "", meterLevel := 0.0, meterArgb := 0, holdProgress := 0.0, holdArgb := 0, _unusedGlow := "", _unusedChip := "") => (
        lastRenderCalls[hwnd] := { progress: Float(holdProgress), argb: holdArgb, radius: Float(radius), w: w, h: h },
        origRenderPill.Call(self, hwnd, x, y, w, h, bgArgb, borderArgb, alpha, radius, iconCfg, labelCfg, meterLevel, meterArgb, holdProgress, holdArgb, _unusedGlow, _unusedChip)
    )
})

pillSpecs := [
    { key: "mic",     guiProp: "MicGui",          s1Col: 0xFFF59E0B, s2Col: 0xFFEF4444 },
    { key: "sec_mic", guiProp: "SecondaryMicGui", s1Col: 0xFFF59E0B, s2Col: 0xFFEF4444 },
    { key: "chat",    guiProp: "ChatGui",         s1Col: 0xFFF59E0B, s2Col: 0xFF38BDF8 },
    { key: "zoomrec", guiProp: "ZoomRecGui",      s1Col: 0xFFF59E0B, s2Col: 0xFFEF4444 },
    { key: "rec",     guiProp: "RecGui",          s1Col: 0xFFF59E0B, s2Col: 0xFFEF4444 },
    { key: "vcam",    guiProp: "VCamGui",         s1Col: 0xFFF59E0B, s2Col: 0xFF38BDF8 },
    { key: "studio",  guiProp: "StudioGui",       s1Col: 0xFFF59E0B, s2Col: 0xFFA78BFA },
    { key: "freeze",  guiProp: "FreezeGui",       s1Col: 0xFFF59E0B, s2Col: 0xFF38BDF8 },
    { key: "scene",   guiProp: "SceneGui",        s1Col: 0xFFF59E0B, s2Col: 0xFF06B6D4 },
    { key: "stream",  guiProp: "StreamGui",       s1Col: 0xFFF59E0B, s2Col: 0xFFEF4444 },
    { key: "bitrate", guiProp: "BitrateGui",      s1Col: 0xFFF59E0B, s2Col: 0xFF38BDF8 }
]
state.isMuted := false ; LIVE -> Stage 2 mic ring is red (0xFFEF4444)

for _, cStyle in ["pill", "rounded", "crisp"] {
    cfg.CornerStyle := cStyle
    cfg._cornerStyleExplicit := true
    cfg.SleekCorners := (cStyle = "pill")
    for _, showTxt in [true, false] {
        cfg.ShowText := showTxt
        state.ComputeDimensions(cfg)
        for _, ps in pillSpecs {
            gObj := state.%ps.guiProp%
            hwnd := gObj.Hwnd
            if (lastRenderCalls.Has(hwnd))
                lastRenderCalls.Delete(hwnd)

            ; Stage 1 hold progress
            ok1 := UpdatePrimaryPillHoldState(cfg, state, ps.key, 0.55, 1)
            AssertTrue(ok1 && lastRenderCalls.Has(hwnd), "S2 [" cStyle "/" (showTxt ? "Text" : "Icon") "]: " ps.key " Stage 1 rendered")
            if (lastRenderCalls.Has(hwnd)) {
                c1 := lastRenderCalls[hwnd]
                AssertTrue(Abs(c1.progress - 0.55) < 0.01, "S2 [" cStyle "/" (showTxt ? "Text" : "Icon") "]: " ps.key " Stage 1 holdProgress == 0.55")
                AssertTrue(c1.argb == ps.s1Col, "S2 [" cStyle "/" (showTxt ? "Text" : "Icon") "]: " ps.key " Stage 1 color is Amber (" Format("0x{:08X}", c1.argb) ")")
            }

            ; Stage 2 hold progress
            ok2 := UpdatePrimaryPillHoldState(cfg, state, ps.key, 0.78, 2)
            AssertTrue(ok2 && lastRenderCalls.Has(hwnd), "S2 [" cStyle "/" (showTxt ? "Text" : "Icon") "]: " ps.key " Stage 2 rendered")
            if (lastRenderCalls.Has(hwnd)) {
                c2 := lastRenderCalls[hwnd]
                AssertTrue(Abs(c2.progress - 0.78) < 0.01, "S2 [" cStyle "/" (showTxt ? "Text" : "Icon") "]: " ps.key " Stage 2 holdProgress == 0.78")
                AssertTrue(c2.argb == ps.s2Col, "S2 [" cStyle "/" (showTxt ? "Text" : "Icon") "]: " ps.key " Stage 2 color matches spec (" Format("0x{:08X}", c2.argb) ")")
            }

            ; Clear hold progress (release / drag cancel)
            ok0 := UpdatePrimaryPillHoldState(cfg, state, ps.key, 0.0, 0)
            AssertTrue(ok0 && lastRenderCalls.Has(hwnd) && lastRenderCalls[hwnd].progress == 0.0, "S2 [" cStyle "/" (showTxt ? "Text" : "Icon") "]: " ps.key " clears holdProgress to 0.0")
        }
    }
}

; Verify SecondaryMic stage isolation when Primary micHoldStage == 0 and SecondaryMic == Stage 1
cfg.ShowText := true
cfg.CornerStyle := "rounded"
state.ComputeDimensions(cfg)
state.micHoldStage := 0
state.micHoldProgress := 0.0
UpdatePrimaryPillHoldState(cfg, state, "sec_mic", 0.60, 1)
AssertTrue(lastRenderCalls[state.SecondaryMicGui.Hwnd].argb == 0xFFF59E0B, "S2: SecondaryMic uses secondaryMicHoldStage (Amber) independently of primary micHoldStage")
UpdatePrimaryPillHoldState(cfg, state, "sec_mic", 0.0, 0)

; Restore Gdip.RenderPill
Gdip.DefineProp("RenderPill", { Call: origRenderPill })

; Verify VCAM gesture action dispatch (offline local toggle)
state.obsConnected := false
state.vcamActive := false
AssertTrue(ExecutePrimaryPillGestureAction(cfg, state, "vcam", "ToggleVCam", "long"), "S2: VCAM ToggleVCam long-press dispatches")
AssertTrue(state.vcamActive == true, "S2: VCAM state toggled ON")
AssertTrue(ExecutePrimaryPillGestureAction(cfg, state, "vcam", "StopVCam", "very_long"), "S2: VCAM StopVCam very-long-press dispatches")
AssertTrue(state.vcamActive == false, "S2: VCAM state stopped OFF")

; ==============================================================================
; SECTION 3: Control Center Tab 4 Layer 5 Stream & Bitrate HUD Toggle
; ==============================================================================
cfg.ShowStreamHud := false
cfg.WriteBool("Settings", "ShowStreamHud", false)
ccGui2 := ShowControlCenterWindow(cfg, state, 4)
AssertTrue(IsObject(ccGui2) && ccGui2.HasOwnProp("_chkShowStreamHudTab4") && ccGui2.HasOwnProp("_chkStreamHud"), "S3: Control Center exposes synced Row 5 checkbox on Tab 4 and Tab 2")
AssertTrue(ccGui2._chkShowStreamHudTab4.Value == 0 && ccGui2._chkStreamHud.Value == 0, "S3: Both Stream HUD checkboxes initialize OFF")

; Toggle Tab 4 checkbox ON and apply
ccGui2._chkShowStreamHudTab4.Value := 1
ccGui2._chkStreamHud.Value := 1
ccGui2._applyClickFn.Call()
AssertTrue(cfg.ShowStreamHud == true, "S3: OnApplyClick enables cfg.ShowStreamHud")
AssertTrue(cfg.ReadBool("Settings", "ShowStreamHud", false) == true, "S3: ShowStreamHud persisted to INI")

; DisableAllExtraHuds clears ShowStreamHud
DisableAllExtraHuds(cfg, state)
AssertTrue(cfg.ShowStreamHud == false, "S3: DisableAllExtraHuds disables ShowStreamHud")

; Quick Search discovers Row 5 Stream/Bitrate HUD on Tab 4 across keywords
for _, q in ["stream", "streaming", "youtube", "bitrate", "layer 5"] {
    hits := FilterControlCenterSearchIndex(q)
    foundTab4 := false
    for _, h in hits {
        if (h.tab == 4 && h.key = "chkShowStreamHudTab4")
            foundTab4 := true
    }
    AssertTrue(foundTab4, "S3: Quick Search query '" q "' finds Tab 4 Layer 5 Stream & Bitrate checkbox")
}

; Close Control Center cleanly
cc2Hwnd := ccGui2.Hwnd
PostMessage(0x0010, 0, 0, , "ahk_id " cc2Hwnd)
Sleep(80)
if (WinExist("ahk_id " cc2Hwnd)) {
    Theme.UnregisterWindow(ccGui2, "PresenterSync - Control Center")
    if (!ccGui2._closed) {
        ccGui2._closed := true
        Theme.ReleaseSuspend()
    }
    try ccGui2.Destroy()
}
AssertTrue(Theme.SuspendLockCount == 0, "S3: Theme.SuspendLockCount == 0 after closing Control Center")

; ==============================================================================
; SECTION 4: Auxiliary Overlay Lifecycle, Theme & Live Timer Restoration
; ==============================================================================
; 4a. Terminal dialog balances AcquireSuspend / ReleaseSuspend
suspBefore := Theme.SuspendLockCount
termGui := ArcadeVault.ShowPasscodeDialog(cfg, state)
AssertTrue(IsObject(termGui) && Theme.SuspendLockCount == suspBefore + 1, "S4: Auxiliary prompt acquires suspend lock while open")
termHwnd := termGui.Hwnd
PostMessage(0x0010, 0, 0, , "ahk_id " termHwnd)
Sleep(80)
if (WinExist("ahk_id " termHwnd)) {
    if (!termGui._closed) {
        termGui._closed := true
        Theme.UnregisterWindow(termGui, "SectorZTerminal")
        Theme.ReleaseSuspend()
    }
    try termGui.Destroy()
}
AssertTrue(Theme.SuspendLockCount == suspBefore, "S4: Auxiliary prompt releases suspend lock cleanly on close")

; 4b. RestoreHostPolling preserves live rec & stream timers accurately
timerHits := { rec: 0, stream: 0 }
state.recTimerFn := (*) => (timerHits.rec += 1)
state.streamTimerFn := (*) => (timerHits.stream += 1)
state.recState := 1
state.streamState := 1
state.obsConnected := true
cfg.EnableWS := true
state._recTimerRunning := true
state._streamTimerRunning := true

savedPoll := HudArcadeBase.PauseHostPolling(state)
AssertTrue(state._recTimerRunning == false && state._streamTimerRunning == false, "S4: PauseHostPolling clears timer running flags")
HudArcadeBase.RestoreHostPolling(cfg, state, savedPoll)
AssertTrue(state._recTimerRunning == true, "S4: RestoreHostPolling restores _recTimerRunning when recState == 1")
AssertTrue(state._streamTimerRunning == true, "S4: RestoreHostPolling restores _streamTimerRunning when obsConnected && streamState == 1")

; When OBS is disconnected, RestoreHostPolling must NOT re-arm streamTimerFn
state.obsConnected := false
savedPoll2 := HudArcadeBase.PauseHostPolling(state)
HudArcadeBase.RestoreHostPolling(cfg, state, savedPoll2)
AssertTrue(state._streamTimerRunning == false, "S4: RestoreHostPolling does not re-arm streamTimerFn when OBS is disconnected")
AssertTrue(state._recTimerRunning == true, "S4: RestoreHostPolling still restores _recTimerRunning when recording active")
try SetTimer(state.recTimerFn, 0)
try SetTimer(state.streamTimerFn, 0)

; 4c. Primary auxiliary overlay pauses/restores live timers & respects reserved audio key
state.obsConnected := true
state.recState := 1
state.streamState := 1
cfg.HwMuteHotkey := "w"
AssertTrue(HudArcadeBase.IsReservedAudioKey(cfg, "w"), "S4: Reserved audio key 'w' detected")
AssertTrue(HudSnake.Start(cfg, state, true), "S4: Primary auxiliary overlay headless Start succeeds")
AssertTrue(state._recTimerRunning == false && state._streamTimerRunning == false, "S4: Primary auxiliary overlay pauses live timers on Start")
HudSnake.Stop()
AssertTrue(state._recTimerRunning == true && state._streamTimerRunning == true, "S4: Primary auxiliary overlay restores _recTimerRunning and _streamTimerRunning on Stop")
try SetTimer(state.recTimerFn, 0)
try SetTimer(state.streamTimerFn, 0)

; 4d. Theme mode resolution parity (Light & Dark) + secondary overlay lifecycle
cfg.ThemeMode := "Light"
AssertTrue(HudArcadeBase.ResolveDarkMode(cfg) == false, "S4: ResolveDarkMode respects Light ThemeMode")
cfg.ThemeMode := "Dark"
AssertTrue(HudArcadeBase.ResolveDarkMode(cfg) == true, "S4: ResolveDarkMode respects Dark ThemeMode")
AssertTrue(GameDinoRunner.Start(cfg, state, true), "S4: Secondary auxiliary overlay headless Start succeeds")
GameDinoRunner.StepForTest(0.1)
GameDinoRunner.Stop()
AssertTrue(!GameDinoRunner.IsActive, "S4: Secondary auxiliary overlay Stop cleans up cleanly")
AssertTrue(Theme.SuspendLockCount == 0, "S4: Final SuspendLockCount == 0")

; ==============================================================================
; SECTION 5: Strict OS Primary-Monitor Alert Pinning & Extended-Display HUD Freedom
; ==============================================================================
AssertTrue(CaptureSafety.ForcePrimaryMonitorPopups == true, "S5: CaptureSafety.ForcePrimaryMonitorPopups defaults to true universally")

; Static contract checks across BOTH Primary and Remote
primSrc5 := FileRead(A_LineFile "\..\..\PresenterSync.ahk")
remSrc5 := FileRead(A_LineFile "\..\..\PresenterSync_Remote.ahk")
hudSrc5 := FileRead(A_LineFile "\..\..\Lib\HudRenderer.ahk")
frzSrc5 := FileRead(A_LineFile "\..\..\Lib\SceneFreezeMonitor.ahk")
AssertTrue(InStr(primSrc5, "CaptureSafety.ForcePrimaryMonitorPopups := true") > 0, "S5: Windows Primary explicitly enables ForcePrimaryMonitorPopups at startup")
AssertTrue(InStr(remSrc5, "CaptureSafety.ForcePrimaryMonitorPopups := true") > 0, "S5: Windows Remote explicitly enables ForcePrimaryMonitorPopups at startup")
AssertTrue(InStr(hudSrc5, 'RegisterAlertBanner("stage_nudge", nGui.Hwnd, anchorSt, 10, true)') > 0, "S5: StageNudgeBanner pins strictly to Primary Monitor")
AssertTrue(InStr(hudSrc5, 'RegisterAlertBanner("os_mic_muted", bGui.Hwnd, state, 20, true)') > 0, "S5: OsMicMutedBanner pins strictly to Primary Monitor")
AssertTrue(InStr(hudSrc5, 'RegisterAlertBanner("mic_no_signal", bGui.Hwnd, state, 40, true)') > 0, "S5: MicNoSignalBanner pins strictly to Primary Monitor")
AssertTrue(InStr(hudSrc5, 'RegisterAlertBanner("rec_reminder", bGui.Hwnd, state, 50, true)') > 0, "S5: RecReminderBanner pins strictly to Primary Monitor")
AssertTrue(InStr(hudSrc5, "ClampPopupToPrimaryMonitorWorkArea(vGui.Hwnd, 24, true)") > 0, "S5: Primary VersionMismatchBanner pins strictly to Primary Monitor")
AssertTrue(InStr(hudSrc5, "ReclampPrimaryAlertBannersToPrimary(state)") > 0, "S5: Primary WM_DISPLAYCHANGE re-clamps alert banners and micro-toasts to Primary Monitor")
AssertTrue(InStr(frzSrc5, 'RegisterAlertBanner("scene_freeze", fGui.Hwnd, state, 30, true)') > 0, "S5: Primary SceneFreezeBanner pins strictly to Primary Monitor")
AssertTrue(InStr(remSrc5, "ReclampRemoteAlertBannersToPrimary(state)") > 0 && InStr(remSrc5, "CaptureSafety.ReclampMicroToastToPrimary()") > 0, "S5: Remote WM_DISPLAYCHANGE re-clamps alert banners and micro-toasts to Primary Monitor")

; Live runtime clamping: even when HUD / anchor is placed on extended right (x=2100) or negative left (x=-1200) coordinates,
; ALL alert banners (RegisterAlertBanner / ComputeAlertStackPositions) & ShowCaptureSafeMicroToast stay 100% inside OS Primary Monitor (0px bleed)
primWa := CaptureSafety.GetPrimaryMonitorWorkArea()
AssertTrue(primWa.right > primWa.left && primWa.bottom > primWa.top, "S5: GetPrimaryMonitorWorkArea returns valid rect")

extRightGui := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000", "ExtRightAnchor")
extRightGui.Show("x2100 y120 w168 h44 NoActivate")
extLeftGui := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000", "ExtLeftAnchor")
extLeftGui.Show("x-1200 y120 w168 h44 NoActivate")
bannerA := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000", "PrimaryAlertA")
bannerA.Show("x2100 y100 w420 h70 NoActivate")
bannerB := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000", "PrimaryAlertB")
bannerB.Show("x-1200 y100 w420 h70 NoActivate")

try {
    ; Presenting monitor resolution MUST ignore extended HUD anchors and return OS Primary Monitor
    waRight := CaptureSafety.GetPresentingMonitorWorkArea({ MicGui: extRightGui })
    waLeft := CaptureSafety.GetPresentingMonitorWorkArea({ MicGui: extLeftGui })
    AssertTrue(waRight.left == primWa.left && waRight.top == primWa.top && waRight.right == primWa.right && waRight.bottom == primWa.bottom, "S5: GetPresentingMonitorWorkArea ignores right extended HUD anchor (x=2100)")
    AssertTrue(waLeft.left == primWa.left && waLeft.top == primWa.top && waLeft.right == primWa.right && waLeft.bottom == primWa.bottom, "S5: GetPresentingMonitorWorkArea ignores negative-left extended HUD anchor (x=-1200)")

    ; Stacked alert banners registered with extended HUD anchors MUST clamp 100% inside primWa (0px bleed)
    CaptureSafety.ClearAlertBannerStack()
    AssertTrue(RegisterAlertBanner("s5_right", bannerA.Hwnd, { MicGui: extRightGui }, 10), "S5: RegisterAlertBanner succeeds with right-extended HUD anchor")
    AssertTrue(RegisterAlertBanner("s5_left", bannerB.Hwnd, { MicGui: extLeftGui }, 20), "S5: RegisterAlertBanner succeeds with left-extended HUD anchor")
    rcA := Buffer(16, 0), rcB := Buffer(16, 0)
    DllCall("user32\GetWindowRect", "Ptr", bannerA.Hwnd, "Ptr", rcA, "Int")
    DllCall("user32\GetWindowRect", "Ptr", bannerB.Hwnd, "Ptr", rcB, "Int")
    aL := NumGet(rcA, 0, "Int"), aT := NumGet(rcA, 4, "Int"), aR := NumGet(rcA, 8, "Int"), aB := NumGet(rcA, 12, "Int")
    bL := NumGet(rcB, 0, "Int"), bT := NumGet(rcB, 4, "Int"), bR := NumGet(rcB, 8, "Int"), bB := NumGet(rcB, 12, "Int")
    AssertTrue(aL >= primWa.left && aR <= primWa.right && aT >= primWa.top && aB <= primWa.bottom, "S5: Banner A stays 100% inside Primary Monitor with 0px bleed (rect=[" aL "," aT "," aR "," aB "])")
    AssertTrue(bL >= primWa.left && bR <= primWa.right && bT >= primWa.top && bB <= primWa.bottom, "S5: Banner B stays 100% inside Primary Monitor with 0px bleed (rect=[" bL "," bT "," bR "," bB "])")
    AssertTrue(bT >= aB, "S5: Stacked Primary banners do not overlap vertically (bT=" bT " >= aB=" aB ")")

    ; Micro-toast called with extended right & negative-left anchor HWNDs MUST stay 100% inside Primary Monitor (0px bleed)
    for _, extAnch in [{ lbl: "right(2100)", h: extRightGui.Hwnd }, { lbl: "left(-1200)", h: extLeftGui.Hwnd }] {
        AssertTrue(ShowCaptureSafeMicroToast("Primary-pinned toast (" extAnch.lbl ")", 1200, extAnch.h), "S5: ShowCaptureSafeMicroToast succeeds with " extAnch.lbl " anchor")
        rcT := Buffer(16, 0)
        DllCall("user32\GetWindowRect", "Ptr", CaptureSafety._MicroToastGui.Hwnd, "Ptr", rcT, "Int")
        tL := NumGet(rcT, 0, "Int"), tT := NumGet(rcT, 4, "Int"), tR := NumGet(rcT, 8, "Int"), tB := NumGet(rcT, 12, "Int")
        AssertTrue(tL >= primWa.left && tR <= primWa.right && tT >= primWa.top && tB <= primWa.bottom, "S5: MicroToast stays 100% inside Primary Monitor for " extAnch.lbl " anchor (rect=[" tL "," tT "," tR "," tB "])")
    }
    HideCaptureSafeMicroToast()

    ; Pure multi-monitor math: alert stack strictly clamps to primary workArea, while floating HUD pills remain 100% free on extended monitors
    simMons := [
        { left: -1920, top: 0, right: 0, bottom: 1040 },
        { left: 0, top: 0, right: 1920, bottom: 1040 },
        { left: 1920, top: 0, right: 3840, bottom: 1040 }
    ]
    hudRight := CaptureSafety.ClampRectToMonitors(2100, 200, 168, 44, simMons)
    hudLeft := CaptureSafety.ClampRectToMonitors(-1200, 200, 168, 44, simMons)
    AssertTrue(hudRight.x == 2100 && !hudRight.clamped, "S5: Floating HUD pill stays unrestricted on right extended monitor (x=2100)")
    AssertTrue(hudLeft.x == -1200 && !hudLeft.clamped, "S5: Floating HUD pill stays unrestricted on negative-left extended monitor (x=-1200)")
    snapRight := ComputeMagneticSnap(2100, 200, 168, 44, 0, 14, "", simMons[3])
    snapLeft := ComputeMagneticSnap(-1200, 200, 168, 44, 0, 14, "", simMons[1])
    AssertTrue(snapRight.x == 2100 && snapLeft.x == -1200, "S5: Magnetic snap preserves floating HUD pill placement on extended monitors (x=2100 & x=-1200)")
    layRight := ComputeHudLayout(state, 2100, 400, cfg)
    layLeft := ComputeHudLayout(state, -1200, 400, cfg)
    AssertTrue(layRight.micX == 2100 && layRight.streamX == 2100 && layLeft.micX == -1200 && layLeft.streamX == -1200, "S5: 5-Layer Primary HUD stack computes cleanly on right & negative-left extended displays")
} finally {
    CaptureSafety.ClearAlertBannerStack()
    try extRightGui.Destroy()
    try extLeftGui.Destroy()
    try bannerA.Destroy()
    try bannerB.Destroy()
}

; ==============================================================================
; SECTION 6: Uniform Alert Banner Card Width, 4px Accent Bar & Zero-Overlap Micro-Toasts
; ==============================================================================
AssertTrue(CaptureSafety.ALERT_BANNER_STD_WIDTH == 480 && CaptureSafety.ALERT_BANNER_ACCENT_W == 4, "S6: Shared uniform banner width (480) and accent bar (4px) constants defined")
AssertTrue(InStr(hudSrc5, "CaptureSafety.FinalizeBannerCard(") > 0 && InStr(frzSrc5, "CaptureSafety.FinalizeBannerCard(") > 0 && InStr(remSrc5, "CaptureSafety.FinalizeBannerCard(") > 0, "S6: Primary, SceneFreezeMonitor, and Remote all use CaptureSafety.FinalizeBannerCard")

lay6 := CaptureSafety.GetStandardBannerLayout(primWa)
bCard1 := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000", "S6BannerShort")
bCard1.MarginX := 14, bCard1.MarginY := 10
acc1 := bCard1.Add("Progress", "x0 y0 w" lay6.accentW " h80 BackgroundF59E0B cF59E0B", 100)
bCard1.Add("Text", "x" lay6.padX " y8 w" lay6.textW " +0x80", "SYSTEM MICROPHONE MUTED")
bCard1.Add("Text", "x" lay6.padX " y+3 w" lay6.textW " +0x80", "Short warning body.")
CaptureSafety.FinalizeBannerCard(bCard1, acc1, lay6.cardW)

bCard2 := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000", "S6BannerTall")
bCard2.MarginX := 14, bCard2.MarginY := 10
acc2 := bCard2.Add("Progress", "x0 y0 w" lay6.accentW " h80 BackgroundEF4444 cEF4444", 100)
bCard2.Add("Text", "x" lay6.padX " y8 w" lay6.textW " +0x80", "SIGNAL LOST")
bCard2.Add("Text", "x" lay6.padX " y+3 w" lay6.textW " +0x80", "Capture source disconnected — multi-line detail text verifying that taller cards still match the exact same flush left and right edges as compact cards.")
bCard2.Add("Button", "x" lay6.padX " y+8 w110 h26", "Dismiss")
CaptureSafety.FinalizeBannerCard(bCard2, acc2, lay6.cardW)

try {
    CaptureSafety.ClearAlertBannerStack()
    RegisterAlertBanner("s6_os_mic", bCard1.Hwnd, "", 20, true)
    DllCall("user32\ShowWindow", "Ptr", bCard1.Hwnd, "Int", 4)
    RegisterAlertBanner("s6_sig_lost", bCard2.Hwnd, "", 30, true)
    DllCall("user32\ShowWindow", "Ptr", bCard2.Hwnd, "Int", 4)

    rc1 := Buffer(16, 0), rc2 := Buffer(16, 0)
    DllCall("user32\GetWindowRect", "Ptr", bCard1.Hwnd, "Ptr", rc1, "Int")
    DllCall("user32\GetWindowRect", "Ptr", bCard2.Hwnd, "Ptr", rc2, "Int")
    c1L := NumGet(rc1, 0, "Int"), c1T := NumGet(rc1, 4, "Int"), c1R := NumGet(rc1, 8, "Int"), c1B := NumGet(rc1, 12, "Int")
    c2L := NumGet(rc2, 0, "Int"), c2T := NumGet(rc2, 4, "Int"), c2R := NumGet(rc2, 8, "Int"), c2B := NumGet(rc2, 12, "Int")
    AssertTrue(c1L == c2L && c1R == c2R && (c1R - c1L) == (c2R - c2L), "S6: Stacked banners have exact flush left/right edges and identical width (c1=[" c1L ".." c1R "] c2=[" c2L ".." c2R "])")
    AssertTrue(c2T >= c1B + 8, "S6: Stacked banners have clean vertical gap (c2T=" c2T " >= c1B+8=" (c1B + 8) ")")

    ; Micro-toast spawned while banners are visible MUST render strictly below the lowest active banner (0px overlap, 0px bleed)
    AssertTrue(ShowCaptureSafeMicroToast("Hold Freeze pill (0.6s) to toggle Freeze filter", 3000, 0), "S6: Micro-toast spawns cleanly while banners are active")
    rcMt := Buffer(16, 0)
    DllCall("user32\GetWindowRect", "Ptr", CaptureSafety._MicroToastGui.Hwnd, "Ptr", rcMt, "Int")
    mtL := NumGet(rcMt, 0, "Int"), mtT := NumGet(rcMt, 4, "Int"), mtR := NumGet(rcMt, 8, "Int"), mtB := NumGet(rcMt, 12, "Int")
    lowestBottom := Max(c1B, c2B)
    AssertTrue(mtT >= lowestBottom + 8, "S6: Micro-toast renders strictly below lowest active alert banner (mtT=" mtT " >= lowestBottom+8=" (lowestBottom + 8) ")")
    AssertTrue(mtL >= primWa.left && mtR <= primWa.right && mtT >= primWa.top && mtB <= primWa.bottom, "S6: Micro-toast below stack stays 100% inside Primary Monitor with 0px bleed")

    ; Dismissing both banners dynamically reflows visible micro-toast back cleanly to top-center
    UnregisterAlertBanner("s6_os_mic", "", true)
    DllCall("user32\ShowWindow", "Ptr", bCard1.Hwnd, "Int", 0)
    UnregisterAlertBanner("s6_sig_lost", "", true)
    DllCall("user32\ShowWindow", "Ptr", bCard2.Hwnd, "Int", 0)
    DllCall("user32\GetWindowRect", "Ptr", CaptureSafety._MicroToastGui.Hwnd, "Ptr", rcMt, "Int")
    mtT2 := NumGet(rcMt, 4, "Int"), mtL2 := NumGet(rcMt, 0, "Int"), mtR2 := NumGet(rcMt, 8, "Int"), mtB2 := NumGet(rcMt, 12, "Int")
    AssertTrue(mtT2 < mtT && mtT2 == primWa.top + CaptureSafety.ALERT_STACK_TOP_MARGIN_PX, "S6: Micro-toast reflows cleanly back to top-center when alert stack clears (mtT2=" mtT2 ")")
    AssertTrue(mtL2 >= primWa.left && mtR2 <= primWa.right && mtT2 >= primWa.top && mtB2 <= primWa.bottom, "S6: Reflowed micro-toast stays 100% inside Primary Monitor")
    HideCaptureSafeMicroToast()
} finally {
    CaptureSafety.ClearAlertBannerStack()
    try bCard1.Destroy()
    try bCard2.Destroy()
}

; ==============================================================================
; SECTION 7: Bottom-Edge Vertical-Extended Safety & Master Alert Notifications Switch
; ==============================================================================
; 7a. Bottom-edge clamping: tall banner stack near Primary workBottom NEVER spills micro-toast onto a vertically-below extended monitor
simPrimaryWa := { left: 0, top: 0, right: 1920, bottom: 1040 }
tallBanner := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000", "S7TallStack")
tallBanner.Show("x400 y960 w480 h70 NoActivate")
try {
    CaptureSafety.ClearAlertBannerStack()
    CaptureSafety._AlertStack := [{ key: "s7_bottom", hwnd: tallBanner.Hwnd, priority: 10, anchorState: "", usePrimaryOnly: true }]
    mtBot := CaptureSafety.ComputeMicroToastPos(320, 34, simPrimaryWa)
    AssertTrue(mtBot.y >= simPrimaryWa.top && (mtBot.y + mtBot.h) <= simPrimaryWa.bottom, "S7: Micro-toast below near-bottom stack clamps strictly inside Primary workBottom (y=" mtBot.y " h=" mtBot.h " <= 1040)")
    AssertTrue(mtBot.x >= simPrimaryWa.left && (mtBot.x + mtBot.w) <= simPrimaryWa.right, "S7: Micro-toast clamps strictly inside Primary left/right bounds")
    ; Narrow high-DPI Primary monitor layout stays inside workW - 24
    narrowLay := CaptureSafety.GetStandardBannerLayout({ left: 0, top: 0, right: 900, bottom: 520 })
    AssertTrue(narrowLay.cardW <= 480 && narrowLay.cardW >= 280 && narrowLay.textW < narrowLay.cardW, "S7: GetStandardBannerLayout clamps safely for narrow/high-DPI screens (cardW=" narrowLay.cardW ")")
} finally {
    CaptureSafety.ClearAlertBannerStack()
    try tallBanner.Destroy()
}

; 7b. Windows Primary Master EnableAlertNotifications switch (default ON -> OFF suppresses 100% banners/toasts & dismisses active -> ON restores)
AssertTrue(cfg.EnableAlertNotifications == true, "S7: Primary Config.EnableAlertNotifications defaults to true")
AssertTrue(CaptureSafety.AlertsEnabled == true, "S7: CaptureSafety.AlertsEnabled defaults to true")

; Portable Prefs profile specs include EnableAlertNotifications
hasAlertSpec := false
for _, sp in cfg.GetProfileFieldSpecs() {
    if (sp.prop = "EnableAlertNotifications")
        hasAlertSpec := true
}
AssertTrue(hasAlertSpec, "S7: EnableAlertNotifications registered in Portable Prefs GetProfileFieldSpecs()")

; Quick Search discovers Master Enable Alert Notifications checkbox on Tab 6
for _, aq in ["alert", "notifications", "mute alerts", "disable"] {
    ahits := FilterControlCenterSearchIndex(aq)
    foundMaster := false
    for _, h in ahits {
        if (h.tab == 6 && h.key = "chkEnableAlertNotif")
            foundMaster := true
    }
    AssertTrue(foundMaster, "S7: Quick Search query '" aq "' finds Tab 6 Master Enable Alert Notifications")
}

; Open active alert + micro-toast, then toggle Master OFF -> active banners dismissed + all new banners/toasts suppressed
AssertTrue(ShowCaptureSafeMicroToast("Visible before mute", 2000, 0), "S7: Micro-toast renders when Master Alerts ON")
AssertTrue(ShowOsMicMutedBanner(cfg, state, true), "S7: OS Mic Muted banner renders when Master Alerts ON")
AssertTrue(IsObject(state._osMicAlertBannerGui), "S7: Active OS Mic banner exists before Master OFF")

AssertTrue(TogglePrimaryAlertNotifications(cfg, state, false) == false, "S7: TogglePrimaryAlertNotifications(false) returns false")
AssertTrue(cfg.EnableAlertNotifications == false && cfg.ReadBool("Settings", "EnableAlertNotifications", true) == false, "S7: Master OFF persisted to INI")
AssertTrue(CaptureSafety.AlertsEnabled == false, "S7: CaptureSafety.AlertsEnabled synced to false")
AssertTrue(!IsObject(state._osMicAlertBannerGui) || state._osMicAlertBannerGui = "", "S7: Turning Master OFF immediately dismisses active OS Mic banner")
AssertTrue(ShowCaptureSafeMicroToast("Suppressed toast", 2000, 0) == false, "S7: ShowCaptureSafeMicroToast suppressed when Master OFF")
AssertTrue(ShowOsMicMutedBanner(cfg, state, true) == false, "S7: ShowOsMicMutedBanner suppressed when Master OFF")
AssertTrue(ShowMicNoSignalBanner(cfg, state) == false, "S7: ShowMicNoSignalBanner suppressed when Master OFF")
AssertTrue(ShowRecReminderBanner(cfg, state, "paused_speaking") == false, "S7: ShowRecReminderBanner suppressed when Master OFF")
AssertTrue(ShowSceneFreezeBanner(cfg, state, "frozen", "Cam", "static") == false, "S7: ShowSceneFreezeBanner suppressed when Master OFF")
AssertTrue(ShowStageNudgeBanner("Suppressed nudge", "F59E0B", 2000, "Test") == false, "S7: ShowStageNudgeBanner suppressed when Master OFF")
AssertTrue(TriggerTestAlertSandbox(cfg, state, "Feed Frozen", false).shown == false, "S7: TriggerTestAlertSandbox local banner suppressed when Master OFF")

; Layer 1 Mic Pill OS-muted glass indicator remains active even when pop-up alerts are OFF
state.osMicMuted := true
cfg.EnableOsMuteDriftWatchdog := true
AssertTrue(IsPrimaryOsMicGlowActive(cfg, state) == true, "S7: Mic Pill OS-muted HUD tint stays active while pop-up alerts are OFF")
state.osMicMuted := false

; Toggle Master back ON -> alerts and micro-toasts restore cleanly
AssertTrue(TogglePrimaryAlertNotifications(cfg, state, true) == true, "S7: TogglePrimaryAlertNotifications(true) restores ON")
AssertTrue(cfg.EnableAlertNotifications == true && CaptureSafety.AlertsEnabled == true, "S7: Master ON persisted and synced to CaptureSafety")
AssertTrue(ShowCaptureSafeMicroToast("Restored toast", 1200, 0) == true, "S7: ShowCaptureSafeMicroToast works again after Master ON")
HideCaptureSafeMicroToast()

; Static contract checks for Primary Tray/Mic-Pill menu & Remote CaptureSafety.SetAlertsEnabled sync
AssertTrue(InStr(primSrc5, 'TogglePrimaryAlertNotifications(cfg, state)') > 0 && InStr(primSrc5, 'CaptureSafety.SetAlertsEnabled(AppConfig.EnableAlertNotifications)') > 0, "S7: Windows Primary wires startup & Tray/Mic-Pill Master Alert Notifications toggle")
AssertTrue(InStr(remSrc5, 'CaptureSafety.SetAlertsEnabled(AppConfig.EnableAlertNotifications)') > 0 && InStr(remSrc5, 'CaptureSafety.SetAlertsEnabled(nextOn)') > 0, "S7: Windows Remote syncs CaptureSafety.SetAlertsEnabled on startup, toggle, and dialog save")

; Cleanup HUD GUIs & temp INI
state.StopAllTimers()
for g in GetHudGuiList(state) {
    try g.Destroy()
}
try FileDelete(tmpIni)

FileAppend("PASS=" passed " FAIL=" failed "`n", "*")
ExitApp(failed > 0 ? 1 : 0)
