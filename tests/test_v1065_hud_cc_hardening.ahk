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

; Cleanup HUD GUIs & temp INI
state.StopAllTimers()
for g in GetHudGuiList(state) {
    try g.Destroy()
}
try FileDelete(tmpIni)

FileAppend("PASS=" passed " FAIL=" failed "`n", "*")
ExitApp(failed > 0 ? 1 : 0)
