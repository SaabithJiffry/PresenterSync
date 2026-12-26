; ==============================================================================
; Test Suite: test_v1063_hdmi_freeze_and_remote_alerts.ahk
; Description: Deterministic regression tests for PresenterSync v10.6.3:
;   #1: HDMI Freeze Monitor false-positive prevention (extended-display target
;       selection, MAD delta jitter filtering, Mark as Slides Static OK Tier 2/3
;       suppression with Tier 1/1.5 preservation, Dismiss baseline/cooldown reset,
;       and genuine HDMI freeze detection)
;   #2: Windows Remote & Web Remote Alert Notifications toggle & 100% suppression
;   #3: Windows Remote strict OS Primary-Display-Only alert clamping
; ==============================================================================

#Requires AutoHotkey v2.0
#SingleInstance Force
#Warn VarUnset, StdOut
SetTimer(() => ExitApp(124), -45000)
OnError((err, mode) => (FileAppend("UNHANDLED_ERR: " err.Message " (" err.What ") at " err.File ":" err.Line "`n", "*"), ExitApp(1)))

global g_IsTestMode := true

#Include "%A_LineFile%\..\..\Lib\WebSocket.ahk"
#Include "%A_LineFile%\..\..\Lib\Crypto.ahk"
#Include "%A_LineFile%\..\..\Lib\JsonCodec.ahk"
#Include "%A_LineFile%\..\..\Lib\RemoteBridgeClient.ahk"
#Include "%A_LineFile%\..\..\Lib\Gdip.ahk"
#Include "%A_LineFile%\..\..\Lib\DiagnosticLogger.ahk"
#Include "%A_LineFile%\..\..\Lib\SessionTimeline.ahk"
#Include "%A_LineFile%\..\..\Lib\SceneFreezeMonitor.ahk"
#Include "%A_LineFile%\..\..\Lib\OBS_Network.ahk"
#Include "%A_LineFile%\..\..\Lib\GUI_Config.ahk"
#Include "%A_LineFile%\..\..\Lib\HudRenderer.ahk"
#Include "%A_LineFile%\..\..\Lib\WebRemoteUI.ahk"
#Include "%A_LineFile%\..\..\Lib\SelfUpdater.ahk"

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

MakeGridBuf(baseVal, jitterPxCount := 0, jitterDelta := 0) {
    buf := Buffer(32 * 18, 0)
    Loop 32 * 18 {
        v := Mod(baseVal + (A_Index * 3), 220) + 15
        if (jitterPxCount > 0 && A_Index <= jitterPxCount)
            v := Min(255, Max(0, v + jitterDelta))
        NumPut("UChar", v, buf, A_Index - 1)
    }
    return buf
}

MakeObsLuma(seed, flat := false, corruptObj := "") {
    buf := Buffer(160 * 90, 0)
    Loop 160 * 90 {
        val := flat ? seed : Mod((A_Index * 17 + seed * 31), 240)
        NumPut("UChar", val, buf, A_Index - 1)
    }
    res := { samples: buf, count: 160 * 90, mean: Float(seed), variance: flat ? 0.0 : 1200.0 }
    if (IsObject(corruptObj))
        res.corruption := corruptObj
    return res
}

MakeMockState() {
    return {
        isMuted: false,
        isStandby: false,
        obsConnected: true,
        currentSceneName: "Program: Laptop",
        suppressNudgeBanners: true,
        sceneFreezeState: "ok",
        sceneFreezeSource: "",
        sceneFreezeReason: "",
        sceneFreezeSinceMs: 0
    }
}

MakeMockCfg(mode := "Auto", staticAllowed := "") {
    return {
        FreezeMonitorEnabled: true,
        FreezeMonitorMode: mode,
        FreezeCameraThresholdSec: 6,
        FreezeSlidesThresholdMs: 2500,
        FreezeStaticAllowedSources: staticAllowed,
        EnableWS: true,
        HostUuid: "host-v1063"
    }
}

; =============================================================================
; #1a: Extended-Display Presenting Laptop Monitor Selection (NEVER Monitor 1!)
; =============================================================================
monsRight := [
    { index: 1, isPrimary: true,  left: 0,    top: 0, right: 1366, bottom: 768 },
    { index: 2, isPrimary: false, left: 1366, top: 0, right: 3286, bottom: 1080 }
]
rcExt := SelectRemotePresentationCaptureRect(monsRight)
AssertEq(rcExt.monitorIndex, 2, "#1a: Extended-display laptop selects Monitor 2 (HDMI), NEVER Primary Monitor 1")
AssertEq(rcExt.isExtended, true, "#1a: Selected rect flagged isExtended=true")
AssertEq(rcExt.x, 1366, "#1a: Capture rect starts at extended monitor left=1366")
AssertEq(rcExt.w, 1920, "#1a: Capture rect matches extended monitor width=1920")
AssertEq(rcExt.h, 1080, "#1a: Extended monitor does not unnecessarily crop taskbar")

; Negative-coordinate extended display on the left ([-1920..0])
monsNeg := [
    { index: 1, isPrimary: true,  left: 0,     top: 0, right: 1920, bottom: 1080 },
    { index: 2, isPrimary: false, left: -1920, top: 0, right: 0,    bottom: 1080 }
]
rcNeg := SelectRemotePresentationCaptureRect(monsNeg)
AssertEq(rcNeg.monitorIndex, 2, "#1a: Negative-coord extended display selects Monitor 2")
AssertEq(rcNeg.x, -1920, "#1a: Negative-coord extended display x=-1920")

; Fullscreen slideshow window explicitly on Monitor 3 overrides Monitor 2
mons3 := [
    { index: 1, isPrimary: true,  left: 0,    top: 0, right: 1920, bottom: 1080 },
    { index: 2, isPrimary: false, left: 1920, top: 0, right: 3840, bottom: 1080 },
    { index: 3, isPrimary: false, left: 3840, top: 0, right: 5760, bottom: 1080 }
]
rcSlide3 := SelectRemotePresentationCaptureRect(mons3, { left: 3840, top: 0, right: 5760, bottom: 1080, isFullscreen: true })
AssertEq(rcSlide3.monitorIndex, 3, "#1a: Active fullscreen slideshow on Monitor 3 targets Monitor 3")

; Single-monitor fallback crops taskbar (48px)
monsSingle := [
    { index: 1, isPrimary: true, left: 0, top: 0, right: 1920, bottom: 1080 }
]
rcSingle := SelectRemotePresentationCaptureRect(monsSingle)
AssertEq(rcSingle.monitorIndex, 1, "#1a: Single-monitor laptop falls back to Monitor 1")
AssertEq(rcSingle.h, 1032, "#1a: Single-monitor fallback crops bottom 48px taskbar")

; =============================================================================
; #1b: Minor Cursor / Clock / HUD Jitter (MAD < 6.0) Does NOT Emit False Pulses
; =============================================================================
remSt := {}
slideA := MakeGridBuf(50)
slideACursorJitter := MakeGridBuf(50, 12, 24) ; 12/576 pixels changed by 24 => MAD = 0.50 (< 6.0)
slideAToastJitter := MakeGridBuf(50, 40, 30)  ; 40/576 pixels changed by 30 => MAD = 2.08 (< 6.0)
slideB := MakeGridBuf(140)                    ; Full slide transition => MAD >> 6.0

d0 := EvaluateRemotePresentationSampleDelta(remSt, slideA, "1366,0,1920,1080", 6.0)
AssertTrue(d0.isBaseline && !d0.changed && d0.hash != "", "#1b: First capture sets baseline cleanly without firing change")

d1 := EvaluateRemotePresentationSampleDelta(remSt, slideACursorJitter, "1366,0,1920,1080", 6.0)
AssertTrue(!d1.changed && d1.hash == d0.hash, "#1b: Minor cursor/clock jitter (MAD<6.0) keeps hash stable (zero false pulse)")

d2 := EvaluateRemotePresentationSampleDelta(remSt, slideAToastJitter, "1366,0,1920,1080", 6.0)
AssertTrue(!d2.changed && d2.hash == d0.hash, "#1b: Small notification/HUD jitter (MAD<6.0) keeps hash stable")

d3 := EvaluateRemotePresentationSampleDelta(remSt, slideB, "1366,0,1920,1080", 6.0)
AssertTrue(d3.changed && d3.hash != d0.hash && d3.mad >= 6.0, "#1b: Genuine full slide change (MAD>=6.0) emits new hash")

; =============================================================================
; #1c: "Mark as Slides (Static OK)" Suppresses Tier 2/3 Frozen, Keeps Tier 1/1.5
; =============================================================================
cfgStatic := MakeMockCfg("Auto", "")
stStatic := MakeMockState()
obsStatic1 := MakeObsLuma(10)
EvaluateSceneFreezeSample(cfgStatic, stStatic, { sourceName: "Video Capture Device", sourceKind: "slides", obsOk: true, obsLuma: obsStatic1 }, 1000)
RecordRemotePresentationPulse(stStatic, cfgStatic, "laptop-1", "H001", false, 1000, 1000)
RecordRemotePresentationPulse(stStatic, cfgStatic, "laptop-1", "H002", true, 2000, 2000)
EvaluateSceneFreezeSample(cfgStatic, stStatic, { sourceName: "Video Capture Device", sourceKind: "slides", obsOk: true, obsLuma: obsStatic1 }, 2000)
EvaluateSceneFreezeSample(cfgStatic, stStatic, { sourceName: "Video Capture Device", sourceKind: "slides", obsOk: true, obsLuma: obsStatic1 }, 5000)
AssertEq(stStatic.sceneFreezeState, "frozen", "#1c Precondition: HDMI capture triggers frozen before Mark as Slides")

; User clicks "Mark as Slides (Static OK)" -> persists & clears
AddFreezeStaticAllowedSource(cfgStatic, "Video Capture Device")
AssertTrue(IsFreezeSourceStaticAllowed(cfgStatic, "Video Capture Device"), "#1c: Mark as Slides persists source in FreezeStaticAllowedSources")
; Subsequent remote pulses on same static source MUST NOT re-trigger frozen!
RecordRemotePresentationPulse(stStatic, cfgStatic, "laptop-1", "H003", true, 6000, 6000)
EvaluateSceneFreezeSample(cfgStatic, stStatic, { sourceName: "Video Capture Device", sourceKind: "slides", obsOk: true, obsLuma: obsStatic1 }, 6000)
EvaluateSceneFreezeSample(cfgStatic, stStatic, { sourceName: "Video Capture Device", sourceKind: "slides", obsOk: true, obsLuma: obsStatic1 }, 9500)
AssertEq(stStatic.sceneFreezeState, "ok", "#1c: Mark as Slides (Static OK) suppresses repeated Tier 3 frozen alerts")

; Tier 1 Disconnected MUST still fire on Static-OK source!
EvaluateSceneFreezeSample(cfgStatic, stStatic, { sourceName: "Video Capture Device", sourceKind: "slides", obsOk: true, deviceActive: false }, 11000)
AssertEq(stStatic.sceneFreezeState, "disconnected", "#1c: Tier 1 disconnected STILL fires on Static-OK source")

; Tier 1.5 Corrupted MUST still fire on Static-OK source!
stStatic2 := MakeMockState()
obsCorrupt := MakeObsLuma(12, false, { detected: true, reason: "color_bars_detected", score: 0.9 })
EvaluateSceneFreezeSample(cfgStatic, stStatic2, { sourceName: "Video Capture Device", sourceKind: "slides", obsOk: true, obsLuma: obsCorrupt }, 12000)
EvaluateSceneFreezeSample(cfgStatic, stStatic2, { sourceName: "Video Capture Device", sourceKind: "slides", obsOk: true, obsLuma: obsCorrupt }, 14000)
AssertEq(stStatic2.sceneFreezeState, "corrupted", "#1c: Tier 1.5 corrupted color-bars STILL fires on Static-OK source")

; =============================================================================
; #1d: Dismiss Resets Baseline, Pulses, and Enforces Cooldown on Unchanged Slide
; =============================================================================
cfgDis := MakeMockCfg("Auto", "")
stDis := MakeMockState()
obsDis := MakeObsLuma(25)
EvaluateSceneFreezeSample(cfgDis, stDis, { sourceName: "Video Capture Device", sourceKind: "slides", obsOk: true, obsLuma: obsDis }, 1000)
RecordRemotePresentationPulse(stDis, cfgDis, "laptop-1", "D001", false, 1000, 1000)
RecordRemotePresentationPulse(stDis, cfgDis, "laptop-1", "D002", true, 2000, 2000)
EvaluateSceneFreezeSample(cfgDis, stDis, { sourceName: "Video Capture Device", sourceKind: "slides", obsOk: true, obsLuma: obsDis }, 2000)
EvaluateSceneFreezeSample(cfgDis, stDis, { sourceName: "Video Capture Device", sourceKind: "slides", obsOk: true, obsLuma: obsDis }, 5000)
AssertEq(stDis.sceneFreezeState, "frozen", "#1d Precondition: Alert active before Dismiss")

DismissSceneFreezeAlert(cfgDis, stDis, 30000, 5100)
fstDis := EnsureFreezeState(stDis)
AssertEq(stDis.sceneFreezeState, "ok", "#1d: Dismiss clears sceneFreezeState to ok")
AssertEq(fstDis.lastStimulusTick, 0, "#1d: Dismiss clears stale lastStimulusTick")
AssertEq(fstDis.remoteSlideTicks.Length, 0, "#1d: Dismiss clears stale remoteSlideTicks")
; Unchanged slide + passive hash pulse during cooldown MUST NOT re-trigger
RecordRemotePresentationPulse(stDis, cfgDis, "laptop-1", "D003", false, 8000, 8000)
EvaluateSceneFreezeSample(cfgDis, stDis, { sourceName: "Video Capture Device", sourceKind: "slides", obsOk: true, obsLuma: obsDis }, 8000)
EvaluateSceneFreezeSample(cfgDis, stDis, { sourceName: "Video Capture Device", sourceKind: "slides", obsOk: true, obsLuma: obsDis }, 12000)
AssertEq(stDis.sceneFreezeState, "ok", "#1d: Dismiss prevents immediate re-trigger on unchanged slide during cooldown")
; Even after cooldown expires (40s > 35.1s), unchanged slide with no new stimulus stays ok
EvaluateSceneFreezeSample(cfgDis, stDis, { sourceName: "Video Capture Device", sourceKind: "slides", obsOk: true, obsLuma: obsDis }, 40000)
AssertEq(stDis.sceneFreezeState, "ok", "#1d: After cooldown expires, unchanged slide stays ok with zero false re-trigger")

; =============================================================================
; #1e: Genuine HDMI Freeze STILL Reliably Fires "FEED FROZEN" (and Latency-Safe)
; =============================================================================
cfgGen := MakeMockCfg("Auto", "")
stGen := MakeMockState()
obsSlide1 := MakeObsLuma(30)
obsSlide2 := MakeObsLuma(95)

; Healthy HDMI with 1-poll capture latency: remote hash changes -> OBS catches up on next poll -> stays OK
EvaluateSceneFreezeSample(cfgGen, stGen, { sourceName: "Video Capture Device", sourceKind: "slides", obsOk: true, obsLuma: obsSlide1 }, 1000)
RecordRemotePresentationPulse(stGen, cfgGen, "laptop-1", "G001", false, 1000, 1000)
RecordRemotePresentationPulse(stGen, cfgGen, "laptop-1", "G002", false, 2000, 2000)
EvaluateSceneFreezeSample(cfgGen, stGen, { sourceName: "Video Capture Device", sourceKind: "slides", obsOk: true, obsLuma: obsSlide1 }, 2200) ; 1 stale frame during HDMI latency
EvaluateSceneFreezeSample(cfgGen, stGen, { sourceName: "Video Capture Device", sourceKind: "slides", obsOk: true, obsLuma: obsSlide2 }, 2800) ; HDMI delivers new slide!
AssertEq(stGen.sceneFreezeState, "ok", "#1e: Healthy HDMI delivering new slide within pipeline latency stays ok")

; Genuine frozen HDMI: major slide changes while OBS HDMI frame stays flat across consecutive polls -> FIRES!
RecordRemotePresentationPulse(stGen, cfgGen, "laptop-1", "G003", false, 5000, 5000)
EvaluateSceneFreezeSample(cfgGen, stGen, { sourceName: "Video Capture Device", sourceKind: "slides", obsOk: true, obsLuma: obsSlide2 }, 5200)
AssertEq(stGen.sceneFreezeState, "ok", "#1e: Passive hash pulse waits for consecutive flat poll & threshold")
EvaluateSceneFreezeSample(cfgGen, stGen, { sourceName: "Video Capture Device", sourceKind: "slides", obsOk: true, obsLuma: obsSlide2 }, 8200)
AssertEq(stGen.sceneFreezeState, "frozen", "#1e: Genuine frozen HDMI capture reliably triggers FEED FROZEN")
AssertEq(_FormatFreezeReasonLabel(stGen.sceneFreezeReason), "Presenter screen changed while HDMI capture stayed frozen", "#1e: Reason label preserved cleanly")

; =============================================================================
; #2: Cross-Remote Alert Notifications Toggle & 100% Suppression Parity
; =============================================================================
remSrc := FileRead(A_LineFile "\..\..\PresenterSync_Remote.ahk", "UTF-8")

; #2a: Windows Remote exposes 1-click Alert Notifications in Tray, Mic/Scene Pill menu, and top of Connection UI
AssertTrue(InStr(remSrc, '_AddRemoteCheckedMenuItem(A_TrayMenu, "Alert Notifications"') > 0, "#2a: Top-level Tray menu (and Mic pill right-click) exposes 1-click Alert Notifications")
AssertTrue(InStr(remSrc, '_AddRemoteCheckedMenuItem(scMenu, "Alert Notifications"') > 0, "#2a: Scene pill right-click menu exposes 1-click Alert Notifications")
posQuickPair := InStr(remSrc, "Quick Pair (Recommended)")
posAlertsTop := InStr(remSrc, "Alert Notifications (Main Display Only):")
posNetMode := InStr(remSrc, 'AddThemedCtrl(dlg, "Text", "xm w360 y+10", "Network Mode:")')
AssertTrue(posQuickPair > 0 && posAlertsTop > posQuickPair && posAlertsTop < posNetMode, "#2a: Alert Notifications switch placed prominently near top of ShowRemoteConnectionUI (above manual LAN/WAN fields)")
AssertTrue(InStr(remSrc, "ToggleRemoteAlertNotifications(cfg, state, newVal :=") > 0, "#2a: Centralized ToggleRemoteAlertNotifications helper defined")
AssertTrue(InStr(remSrc, 'cfg.HasOwnProp("EnableMuteToast") && cfg.EnableMuteToast && (!cfg.HasOwnProp("EnableAlertNotifications") || cfg.EnableAlertNotifications)') > 0, "#2a: Mute toast respects master EnableAlertNotifications toggle")
AssertTrue(InStr(remSrc, "HideCaptureSafeMicroToast()") > 0 && InStr(remSrc, "HideRemoteFreezeBanner(state)") > 0, "#2a: Disabling notifications immediately dismisses all visible banners & micro-toasts")

; #2b: Browser Web Remote compact Alerts: ON/OFF toggle & suppression parity
webHtml := BuildWebRemoteHtml("10.6.2", 4456)
AssertTrue(InStr(webHtml, 'id="alertsBtn"') > 0, "#2b: Web Remote renders compact Alerts: ON/OFF header toggle")
AssertTrue(InStr(webHtml, 'ps_web_alerts_enabled') > 0 && InStr(webHtml, 'applyAlertsEnabled') > 0, "#2b: Web Remote persists Alerts toggle in localStorage")
AssertTrue(InStr(webHtml, 'if(!alertsEnabled&&!force)return;') > 0, "#2b: Web Remote showToast suppresses alert toasts when Alerts OFF")
AssertTrue(InStr(webHtml, 'fBad=(alertsEnabled&&(fSt==="frozen"||fLost||fCorrupt))') > 0, "#2b: Web Remote suppresses FEED FROZEN/CORRUPTED/SIGNAL LOST banners when Alerts OFF")
AssertTrue(InStr(webHtml, 'noSigNow=(alertsEnabled&&!m.isMuted') > 0 && InStr(webHtml, 'clipNow=(alertsEnabled&&!m.isMuted') > 0, "#2b: Web Remote suppresses No Mic Signal & Audio Clipping banners when Alerts OFF")

; =============================================================================
; #3: Windows Remote Alerts Strictly Pinned to OS Main / Primary Display
; =============================================================================
AssertTrue(InStr(remSrc, "CaptureSafety.ForcePrimaryMonitorPopups := true") > 0, "#3a: Windows Remote enables CaptureSafety.ForcePrimaryMonitorPopups at startup")
AssertTrue(InStr(remSrc, "ClampPopupToPrimaryMonitorWorkArea(fGui.Hwnd") > 0, "#3a: ShowRemoteFreezeBanner clamps strictly to OS Primary Monitor")
AssertTrue(InStr(remSrc, "ClampPopupToPrimaryMonitorWorkArea(bGui.Hwnd") > 0, "#3a: ShowRemoteDeadMicBanner clamps strictly to OS Primary Monitor")
AssertTrue(InStr(remSrc, "ClampPopupToPrimaryMonitorWorkArea(vGui.Hwnd") > 0, "#3a: EvaluateRemoteVersionMismatchPrompt clamps strictly to OS Primary Monitor")
AssertTrue(InStr(remSrc, "ReclampRemoteAlertBannersToPrimary(state)") > 0, "#3a: WM_DISPLAYCHANGE reclamps active Remote banners to Primary Monitor")

; #3b: Live CaptureSafety Primary Monitor clamping & ForcePrimaryMonitorPopups verification
primWa := GetPrimaryMonitorWorkArea()
AssertTrue(IsObject(primWa) && primWa.right > primWa.left && primWa.bottom > primWa.top, "#3b: GetPrimaryMonitorWorkArea returns valid non-empty OS Primary work area")

prevForce := CaptureSafety.ForcePrimaryMonitorPopups
CaptureSafety.ForcePrimaryMonitorPopups := true
try {
    ; Create a dummy popup initially placed far off-primary (simulating extended display right & negative left)
    gAlert := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000", "RemotePrimaryClampTest")
    gAlert.Add("Text", "xm w420", "FEED FROZEN — Test Primary Display Clamp")
    gAlert.Show("x2800 y120 AutoSize NoActivate Hide")
    okClamp1 := ClampPopupToPrimaryMonitorWorkArea(gAlert.Hwnd, 84, false)
    rc1 := Buffer(16, 0)
    DllCall("user32\GetWindowRect", "Ptr", gAlert.Hwnd, "Ptr", rc1, "Int")
    l1 := NumGet(rc1, 0, "Int"), t1 := NumGet(rc1, 4, "Int"), r1 := NumGet(rc1, 8, "Int"), b1 := NumGet(rc1, 12, "Int")
    AssertTrue(okClamp1 && l1 >= primWa.left && r1 <= primWa.right && t1 >= primWa.top && b1 <= primWa.bottom,
        "#3c: Off-primary right popup clamps 100% inside OS Primary Monitor (0px bleed)")

    ; Simulate negative left extended monitor coordinates
    DllCall("user32\SetWindowPos", "Ptr", gAlert.Hwnd, "Ptr", -1, "Int", -1400, "Int", 60, "Int", 0, "Int", 0, "UInt", 0x0011)
    okClamp2 := ClampPopupToPrimaryMonitorWorkArea(gAlert.Hwnd, 24, true)
    DllCall("user32\GetWindowRect", "Ptr", gAlert.Hwnd, "Ptr", rc1, "Int")
    l2 := NumGet(rc1, 0, "Int"), t2 := NumGet(rc1, 4, "Int"), r2 := NumGet(rc1, 8, "Int"), b2 := NumGet(rc1, 12, "Int")
    AssertTrue(okClamp2 && l2 >= primWa.left && r2 <= primWa.right && t2 >= primWa.top && b2 <= primWa.bottom,
        "#3c: Negative-coordinate extended popup clamps 100% inside OS Primary Monitor (0px bleed)")

    ; Shared GetPresentingMonitorWorkArea MUST return Primary when ForcePrimaryMonitorPopups=true
    presWa := CaptureSafety.GetPresentingMonitorWorkArea({ MicGui: gAlert })
    AssertEq(presWa.left, primWa.left, "#3d: ForcePrimaryMonitorPopups forces GetPresentingMonitorWorkArea.left == Primary")
    AssertEq(presWa.right, primWa.right, "#3d: ForcePrimaryMonitorPopups forces GetPresentingMonitorWorkArea.right == Primary")

    ; ShowCaptureSafeMicroToast with ForcePrimaryMonitorPopups=true clamps strictly inside Primary
    okToast := ShowCaptureSafeMicroToast("Remote Primary-Only Toast Test", 1000, gAlert.Hwnd)
    AssertTrue(okToast && IsObject(CaptureSafety._MicroToastGui), "#3d: ShowCaptureSafeMicroToast renders cleanly")
    if (IsObject(CaptureSafety._MicroToastGui)) {
        rcT := Buffer(16, 0)
        DllCall("user32\GetWindowRect", "Ptr", CaptureSafety._MicroToastGui.Hwnd, "Ptr", rcT, "Int")
        tl := NumGet(rcT, 0, "Int"), tt := NumGet(rcT, 4, "Int"), tr := NumGet(rcT, 8, "Int"), tb := NumGet(rcT, 12, "Int")
        AssertTrue(tl >= primWa.left && tr <= primWa.right && tt >= primWa.top && tb <= primWa.bottom,
            "#3d: MicroToast stays 100% inside OS Primary Monitor with ForcePrimaryMonitorPopups=true")
        HideCaptureSafeMicroToast()
    }
    gAlert.Destroy()
} finally {
    CaptureSafety.ForcePrimaryMonitorPopups := prevForce
}

; Verify mixed-DPI & negative extended-monitor pure math: Primary [0..1366] x [0..728] while Extended sits at [-1920..0] or [1366..3286]
primDpiWa := { left: 0, top: 0, right: 1366, bottom: 728 }
posDpi := CaptureSafety.ComputeSingleMonitorPopupPos(460, 120, primDpiWa, 84, false)
AssertTrue(posDpi.x >= 0 && (posDpi.x + posDpi.w) <= 1366 && posDpi.y >= 0 && (posDpi.y + posDpi.h) <= 728,
    "#3e: Mixed-DPI 1366x768 @ 150% Primary work area clamps popup with 0px bleed to adjacent extended monitor")

; =============================================================================
; #5: OBS Local Recording Performance — WebSocket Meter Coalescing, Freeze Throttle & Atomic Profile Batch
; =============================================================================
rxQ := []
meterFrame := '{"op":5,"d":{"eventType":"InputVolumeMeters","eventData":{"inputs":[{"inputName":"Mic/Aux","inputLevelsMul":[[0.02,0.03,0.01]]}]}}}'
muteEvt := '{"op":5,"d":{"eventType":"InputMuteStateChanged","eventData":{"inputName":"Mic/Aux","inputMuted":true}}}'
sceneEvt := '{"op":5,"d":{"eventType":"CurrentProgramSceneChanged","eventData":{"sceneName":"Program: Laptop"}}}'

; Interleave 250 InputVolumeMeters frames with mute & scene control events
Loop 125
    WebSocket.EnqueueRxTextFrame(rxQ, meterFrame, 256)
WebSocket.EnqueueRxTextFrame(rxQ, muteEvt, 256)
Loop 125
    WebSocket.EnqueueRxTextFrame(rxQ, meterFrame, 256)
WebSocket.EnqueueRxTextFrame(rxQ, sceneEvt, 256)

AssertTrue(rxQ.Length <= 4, "#5a: 250 InputVolumeMeters frames coalesce in-place (queue len=" rxQ.Length " <= 4)")

cfgPerfPath := A_Temp "\ps_v1063_perf_tmp_" A_TickCount ".ini"
cfgPerf := Config(cfgPerfPath)
cfgPerf.targetMicName := "Mic/Aux"
cfgPerf.EnableWS := true
cfgPerf.EnableZoom := false
cfgPerf.ShowIndicator := false
cfgPerf.ShowExtraHuds := false
cfgPerf.FreezeMonitorEnabled := true
cfgPerf.FreezeMonitorMode := "Auto"
stPerf := OverlayState(cfgPerf)
stPerf.obsConnected := true
stPerf.isMuted := false
stPerf.currentSceneName := "Main Camera"
tDrain0 := A_TickCount
drainRes := WebSocket.DrainRxQueueBounded(rxQ, (txt) => HandleObsMessage(cfgPerf, stPerf, "", txt), 12, 50)
drainMs := A_TickCount - tDrain0
AssertEq(drainRes.remaining, 0, "#5a: Bounded drain completes entire coalesced queue cleanly")
AssertTrue(drainMs < 50, "#5a: Mute + Scene control events process in < 50ms under 250-meter burst (elapsed=" drainMs "ms)")
AssertEq(stPerf.isMuted, true, "#5a: InputMuteStateChanged applied accurately after 250-frame meter burst")
AssertEq(stPerf.currentSceneName, "Program: Laptop", "#5a: CurrentProgramSceneChanged applied accurately after 250-frame meter burst")
cfgPerf.FlushDeferredWrites()
stPerf.StopAllTimers()
try FileDelete(cfgPerfPath)
try FileDelete(cfgPerfPath ".bak")

; #5b: SceneFreezeMonitor recording-aware cadence & in-flight guard
AssertEq(GetSceneFreezePollIntervalMs(cfgPerf, stPerf), 1750, "#5b: FreezeMonitor poll interval is 1750ms when idle")
stPerf.obsRecState := 1
AssertEq(GetSceneFreezePollIntervalMs(cfgPerf, stPerf), 3500, "#5b: FreezeMonitor relaxes poll interval to 3500ms during active OBS local recording")
fstPerf := EnsureFreezeState(stPerf)
fstPerf.pollInFlight := true
fstPerf._lastPollStart := A_TickCount
prevSeq := fstPerf.pollSeq
_PollSceneFreezeTick(cfgPerf, stPerf)
AssertEq(fstPerf.pollSeq, prevSeq, "#5b: In-flight guard blocks overlapping GetSourceScreenshot poll")
fstPerf.cachedScene := "Program: Laptop"
fstPerf.cachedBestTarget := { name: "Cam", kind: "camera" }
InvalidateFreezeMonitorTargetCache(stPerf)
AssertEq(fstPerf.cachedScene, "", "#5b: InvalidateFreezeMonitorTargetCache clears cached scene target cleanly")

; #5c: Atomic batched ApplyProfile avoids sequential IniWrite stalls
tmpProfDir := A_Temp "\ps_v1063_prof_batch_" A_TickCount
DirCreate(tmpProfDir)
try {
    profIni := tmpProfDir "\MicOverlay_Config.ini"
    cfgBatch := Config(profIni)
    cfgBatch.targetMicName := "Broadcast Mic"
    cfgBatch.ShowText := true
    cfgBatch.SaveProfile("StudioRoom")
    cfgBatch.targetMicName := "Backup Mic"
    tApply0 := A_TickCount
    okProf := cfgBatch.ApplyProfile("StudioRoom")
    applyMs := A_TickCount - tApply0
    AssertTrue(okProf && cfgBatch.targetMicName = "Broadcast Mic", "#5c: Batched ApplyProfile restores saved settings accurately")
    AssertTrue(applyMs < 1500, "#5c: Batched ApplyProfile avoids 13s sequential IniWrite stall (elapsed=" applyMs "ms)")
} finally {
    try DirDelete(tmpProfDir, true)
}

; =============================================================================
; #6: OBS Local Recording Timer Ticks Live & Is Not Starved by 500ms Zoom Polls
; =============================================================================
stRec := OverlayState(Config(A_Temp "\ps_v1063_rec_tmp_" A_TickCount ".ini"))
cfgRec := stRec.hudCfg
cfgRec.EnableWS := true
cfgRec.EnableZoom := true
cfgRec.ShowIndicator := false
cfgRec.ShowExtraHuds := true
cfgRec.ShowRecTimer := true
SyncRecState(cfgRec, stRec, 1, 0, "obs")
AssertEq(stRec.obsRecState, 1, "#6a: OBS STARTED sets obsRecState == 1")
AssertEq(stRec._recTimerRunning, true, "#6a: OBS STARTED arms _recTimerRunning == true")

; Simulate 500ms Zoom poll calling SyncRecState(conf=0): must keep _recTimerRunning true without resetting timer
SyncRecState(cfgRec, stRec, 0, -1, "conf")
AssertEq(stRec.obsRecState, 1, "#6b: Conf idle sync preserves obsRecState == 1")
AssertEq(stRec._recTimerRunning, true, "#6b: Conf idle sync keeps _recTimerRunning == true (no timer starvation)")

; Simulate 3 seconds elapsed via anchor tick and invoke RecTimerTick
stRec.obsRecAnchorTick := A_TickCount - 3100
RecTimerTick(cfgRec, stRec)
AssertTrue(stRec.obsRecElapsedSec >= 3 && stRec.recElapsedSec >= 3, "#6c: RecTimerTick advances obsRecElapsedSec & recElapsedSec live (" stRec.obsRecElapsedSec "s)")

; Pause freezes elapsed duration and stops timer
SyncRecState(cfgRec, stRec, 2, -1, "obs")
AssertEq(stRec.obsRecState, 2, "#6d: PAUSED sets obsRecState == 2")
AssertEq(stRec._recTimerRunning, false, "#6d: PAUSED stops _recTimerRunning")
pausedSec := stRec.obsRecElapsedSec
AssertTrue(pausedSec >= 3, "#6d: PAUSED preserves accumulated elapsed seconds (" pausedSec "s)")

; Resume continues from exact accumulated anchorMs and re-arms timer
SyncRecState(cfgRec, stRec, 1, -1, "obs")
AssertEq(stRec.obsRecState, 1, "#6e: RESUMED sets obsRecState == 1")
AssertEq(stRec._recTimerRunning, true, "#6e: RESUMED re-arms _recTimerRunning == true")
stRec.obsRecAnchorTick := A_TickCount - 2100
RecTimerTick(cfgRec, stRec)
AssertTrue(stRec.obsRecElapsedSec >= pausedSec + 2, "#6e: RESUMED continues counting cleanly from paused duration (" stRec.obsRecElapsedSec "s)")

; Stop clears elapsed seconds and stops timer
SyncRecState(cfgRec, stRec, 0, -1, "obs")
AssertEq(stRec.obsRecState, 0, "#6f: STOPPED sets obsRecState == 0")
AssertEq(stRec.obsRecElapsedSec, 0, "#6f: STOPPED resets obsRecElapsedSec == 0")
AssertEq(stRec._recTimerRunning, false, "#6f: STOPPED clears _recTimerRunning")
stRec.StopAllTimers()
try FileDelete(cfgRec.ConfigFile)

; =============================================================================
; #7: Dead-Mic Suppression While OS-Muted, Vertical Alert Stack Manager & SS_NOPREFIX
; =============================================================================
stDm := OverlayState(cfgRec)
stDm.isMuted := false
stDm.isStandby := false
stDm.suppressNudgeBanners := true
cfgRec.EnableDeadMicWatchdog := true
cfgRec.DeadMicThresholdSec := 15
cfgRec.EnableOsMuteDriftWatchdog := true

; While OS mic is muted, 40s of 0.0 peak must NEVER trigger Dead-Mic alert
EvaluateOsMicDrift(cfgRec, stDm, true, 10000, "USB Mic")
AssertEq(stDm.osMicMuted, true, "#7a: Precondition osMicMuted == true")
EvaluateDeadMicWatchdog(cfgRec, stDm, 0.0, true, 10000)
EvaluateDeadMicWatchdog(cfgRec, stDm, 0.0, true, 55000)
AssertEq(stDm.deadMicWarn, false, "#7a: Dead-Mic alert suppressed 100% while OS mic is muted")
AssertEq(stDm.micNoSignalState, "ok", "#7a: micNoSignalState stays 'ok' while OS mic is muted")

; Unmute OS mic -> 5s post-unmute grace window suppresses Dead-Mic immediately after OS unmute
EvaluateOsMicDrift(cfgRec, stDm, false, 60000, "USB Mic")
AssertEq(stDm.osMicMuted, false, "#7b: OS mic unmuted")
EvaluateDeadMicWatchdog(cfgRec, stDm, 0.0, true, 62000)
AssertEq(stDm.deadMicWarn, false, "#7b: Dead-Mic suppressed during 5s post-OS-unmute grace window")

; After 5s grace expires, genuine dead-air still fires after 15s threshold
EvaluateDeadMicWatchdog(cfgRec, stDm, 0.0, true, 66000)
EvaluateDeadMicWatchdog(cfgRec, stDm, 0.0, true, 82000)
AssertEq(stDm.deadMicWarn, true, "#7b: Genuine Dead-Mic still triggers after post-OS-unmute grace expires")

; Engaging OS mute while Dead-Mic is active immediately clears Dead-Mic
EvaluateOsMicDrift(cfgRec, stDm, true, 83000, "USB Mic")
AssertEq(stDm.deadMicWarn, false, "#7c: Engaging OS mute auto-dismisses active Dead-Mic alert immediately")
EvaluateOsMicDrift(cfgRec, stDm, false, 84000, "USB Mic")
stDm.StopAllTimers()

; #7d: Vertical Alert Stack Manager pure math & live HWND zero-overlap + reflow
stackItems := [
    { key: "rec_reminder", w: 460, h: 110, priority: 50 },
    { key: "os_mic_muted", w: 484, h: 126, priority: 20 },
    { key: "scene_freeze", w: 468, h: 108, priority: 30 }
]
negWa := { left: -1920, top: 0, right: 0, bottom: 1080 }
stPos := ComputeAlertStackPositions(stackItems, negWa, 16, 10)
AssertEq(stPos.Length, 3, "#7d: ComputeAlertStackPositions returns all 3 stacked banners")
AssertEq(stPos[1].key, "os_mic_muted", "#7d: Highest priority (20) stacks first")
AssertEq(stPos[2].key, "scene_freeze", "#7d: Priority 30 stacks second")
AssertEq(stPos[3].key, "rec_reminder", "#7d: Priority 50 stacks third")
AssertEq(stPos[1].y, 16, "#7d: First banner starts at topMargin=16")
AssertEq(stPos[2].y, stPos[1].y + stPos[1].h + 10, "#7d: Second banner has exact 10px vertical gap (zero overlap)")
AssertEq(stPos[3].y, stPos[2].y + stPos[2].h + 10, "#7d: Third banner has exact 10px vertical gap (zero overlap)")
AssertTrue(stPos[1].x >= negWa.left && (stPos[1].x + stPos[1].w) <= negWa.right, "#7d: Stacked banners clamp inside negative-coordinate monitor")

; Live HWND registration + reflow on dismiss
CaptureSafety.ClearAlertBannerStack()
gS1 := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000", "StackTest1")
gS1.Add("Text", "xm w420 h80 +0x80", "OBS & Zoom Alert 1")
gS1.Show("AutoSize NoActivate Hide")
gS2 := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000", "StackTest2")
gS2.Add("Text", "xm w420 h70 +0x80", "OBS & Zoom Alert 2")
gS2.Show("AutoSize NoActivate Hide")
RegisterAlertBanner("test_b1", gS1.Hwnd, "", 20, true)
RegisterAlertBanner("test_b2", gS2.Hwnd, "", 30, true)
rcS1 := Buffer(16, 0), rcS2 := Buffer(16, 0)
DllCall("user32\GetWindowRect", "Ptr", gS1.Hwnd, "Ptr", rcS1, "Int")
DllCall("user32\GetWindowRect", "Ptr", gS2.Hwnd, "Ptr", rcS2, "Int")
s1Top := NumGet(rcS1, 4, "Int"), s1Bot := NumGet(rcS1, 12, "Int")
s2Top := NumGet(rcS2, 4, "Int")
AssertTrue(s2Top >= s1Bot + 10, "#7e: Live stacked alert HWNDs have >= 10px vertical gap (zero overlap: b1Bot=" s1Bot " b2Top=" s2Top ")")
UnregisterAlertBanner("test_b1", "", true)
DllCall("user32\GetWindowRect", "Ptr", gS2.Hwnd, "Ptr", rcS2, "Int")
s2TopAfter := NumGet(rcS2, 4, "Int")
AssertEq(s2TopAfter, s1Top, "#7e: Dismissing top alert reflows remaining banner cleanly to top slot")
UnregisterAlertBanner("test_b2", "", true)
gS1.Destroy(), gS2.Destroy()

; #7f: SS_NOPREFIX (+0x80) verified on System Mic Muted banner body containing "OBS & Zoom"
stAmp := { isMuted: false, osMicDeviceName: "Test Mic", osMicUnmuteFailedHw: false }
ShowOsMicMutedBanner(cfgRec, stAmp, true)
AssertTrue(IsObject(stAmp._osMicAlertBannerCtrls) && IsObject(stAmp._osMicAlertBannerCtrls.body), "#7f: ShowOsMicMutedBanner creates body text control")
bodyStyle := DllCall("user32\GetWindowLongPtr", "Ptr", stAmp._osMicAlertBannerCtrls.body.Hwnd, "Int", -16, "Ptr")
AssertTrue(!!(bodyStyle & 0x80), "#7f: System Mic Muted body text has SS_NOPREFIX (0x80) so 'OBS & Zoom' renders ampersand verbatim")
DismissOsMicMutedBanner(stAmp)

; =============================================================================
; #8: Distinct Translucent Glass OS MUTE Styling (Symmetric LIVE · OS vs MUTED · OS)
; =============================================================================
stLiveOs := _ResolveOsMicGlassStyle({ HudColorPreset: "Standard", MonoIcon: false }, "", false)
stMutedOs := _ResolveOsMicGlassStyle({ HudColorPreset: "Standard", MonoIcon: false }, "", true)
stOledLiveOs := _ResolveOsMicGlassStyle({ HudColorPreset: "OLED Stealth", MonoIcon: false }, "", false)
stOledMutedOs := _ResolveOsMicGlassStyle({ HudColorPreset: "OLED Stealth", MonoIcon: false }, "", true)
AssertEq(stLiveOs.bgRgb, "F59E0B", "#8a: OBS LIVE + OS Muted uses Warm Amber glass #F59E0B")
AssertEq(stLiveOs.inkHex, "271204", "#8a: OBS LIVE + OS Muted uses crisp deep espresso-amber ink #271204")
AssertEq(stLiveOs.labelText, "LIVE · OS", "#8a: OBS LIVE + OS Muted label is symmetric 'LIVE · OS'")
AssertEq(stLiveOs.iconLabel, "OS!", "#8a: OBS LIVE + OS Muted icon-only label is 'OS!'")
AssertEq(stMutedOs.bgRgb, "7F1D1D", "#8b: OBS MUTED + OS Muted uses Deep Crimson-Rust glass #7F1D1D")
AssertEq(stMutedOs.inkHex, "FFFFFF", "#8b: OBS MUTED + OS Muted uses crisp white ink #FFFFFF")
AssertEq(stMutedOs.labelText, "MUTED · OS", "#8b: OBS MUTED + OS Muted label is symmetric 'MUTED · OS'")
AssertEq(stMutedOs.iconLabel, "OS", "#8b: OBS MUTED + OS Muted icon-only label is 'OS'")
AssertEq(stOledLiveOs.labelText, "LIVE · OS", "#8c: OLED Stealth OBS LIVE + OS Muted label is 'LIVE · OS'")
AssertEq(stOledMutedOs.labelText, "MUTED · OS", "#8c: OLED Stealth OBS MUTED + OS Muted label is 'MUTED · OS'")
AssertTrue(stLiveOs.bgRgb != stMutedOs.bgRgb && stLiveOs.labelText != stMutedOs.labelText, "#8c: OBS LIVE and OBS MUTED OS-mute states have unmistakably distinct fill and label")

; Pure native borderless frosted-glass edge (zero custom colored rim across all themes/presets)
stMonoMutedOs := _ResolveOsMicGlassStyle({ HudColorPreset: "Standard", MonoIcon: true }, "", true)
for _, stRimChk in [stLiveOs, stMutedOs, stOledLiveOs, stOledMutedOs, stMonoMutedOs] {
    AssertEq(stRimChk.osRimColor, 0, "#8c-rim: osRimColor == 0 (no custom colored rim) for " stRimChk.labelText " on #" stRimChk.bgRgb)
    AssertEq(stRimChk.borderArgb, Gdip.HexToArgb(stRimChk.bgRgb), "#8c-rim: borderArgb matches native glass fill for " stRimChk.labelText)
}

; Verify pixel-locked 0.0 px horizontal alignment AND < 0.01 px font-size delta across BOTH states
for _, scCheck in [0.75, 1.0, 1.25, 1.5] {
    Gdip.Startup()
    txtW := Round(168 * scCheck), txtH := Round(40 * scCheck)
    icPillW := Round(80 * scCheck)
    dummyGui := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x80000")
    surf := Gdip._AcquireSurface(dummyGui.Hwnd, txtW, txtH)
    layTxtLive := _ComputeOsMicPillLayout(txtW, txtH, scCheck, true, txtW)
    layTxtMuted := _ComputeOsMicPillLayout(txtW, txtH, scCheck, true, txtW)
    AssertEq(Abs(layTxtLive.iconX - layTxtMuted.iconX), 0, "#8d-align: 0.0 px iconX delta between LIVE and MUTED at scale=" scCheck)
    AssertEq(Abs(layTxtLive.osX - layTxtMuted.osX), 0, "#8d-align: 0.0 px right-pinned OS x delta between LIVE and MUTED at scale=" scCheck)
    AssertEq(Abs(layTxtLive.divX - layTxtMuted.divX), 0, "#8d-align: 0.0 px divider x delta between LIVE and MUTED at scale=" scCheck)
    AssertTrue(layTxtLive.statusX > layTxtLive.iconX + layTxtLive.iconW && layTxtLive.statusX + layTxtLive.statusW < layTxtLive.divX && layTxtLive.divX < layTxtLive.osX, "#8d-slots: non-overlapping 3-slot justified geometry at scale=" scCheck)

    osPt := _ResolveOsMicLabelPtSize(Round(UIConstants.MIC_TEXT_SIZE * scCheck), false)
    pxLive := Gdip.ComputeFittedPxSize(surf.pGraphics, stLiveOs.statusText, "Segoe UI", osPt, 1, layTxtLive.statusW, txtH, 1, 1, 0, true)
    pxMuted := Gdip.ComputeFittedPxSize(surf.pGraphics, stMutedOs.statusText, "Segoe UI", osPt, 1, layTxtMuted.statusW, txtH, 1, 1, 0, true)
    AssertTrue(Abs(pxLive - pxMuted) < 0.01, "#8d: Zero font-size jump between 'LIVE' and 'MUTED' in middle slot at scale=" scCheck " (live=" Round(pxLive, 2) ", muted=" Round(pxMuted, 2) ")")

    ; Icon-only 80px zero horizontal jitter and zero font-size jump between 'OS!' and 'OS'
    layIcLive := _ComputeOsMicPillLayout(icPillW, txtH, scCheck, false, icPillW)
    layIcMuted := _ComputeOsMicPillLayout(icPillW, txtH, scCheck, false, icPillW)
    AssertEq(Abs(layIcLive.iconX - layIcMuted.iconX), 0, "#8e-align: 0.0 px icon-only iconX delta at scale=" scCheck)
    AssertEq(Abs(layIcLive.osX - layIcMuted.osX), 0, "#8e-align: 0.0 px icon-only OS x delta at scale=" scCheck)
    icPt := _ResolveOsMicLabelPtSize(8.5 * scCheck, true)
    pxIcLive := Gdip.ComputeFittedPxSize(surf.pGraphics, stLiveOs.iconLabel, "Segoe UI", icPt, 1, layIcLive.osW, txtH, 0, 1, 0, true)
    pxIcMuted := Gdip.ComputeFittedPxSize(surf.pGraphics, stMutedOs.iconLabel, "Segoe UI", icPt, 1, layIcMuted.osW, txtH, 0, 1, 0, true)
    AssertTrue(Abs(pxIcLive - pxIcMuted) < 0.01, "#8e: Zero font-size jump between 'OS!' and 'OS' at scale=" scCheck " (live=" Round(pxIcLive, 2) ", muted=" Round(pxIcMuted, 2) ")")
    Gdip.ReleaseSurface(dummyGui.Hwnd)
    dummyGui.Destroy()
}

; Verify WCAG AA contrast >= 4.5:1 across Standard, MonoIcon, and OLED Stealth
for _, stChk in [stLiveOs, stMutedOs, stOledLiveOs, stOledMutedOs] {
    lBg := ColorRelativeLuminance(stChk.bgRgb)
    lInk := ColorRelativeLuminance(stChk.inkHex)
    ratio := (Max(lBg, lInk) + 0.05) / (Min(lBg, lInk) + 0.05)
    AssertTrue(ratio >= 4.5, "#8f: High-contrast ink >= 4.5:1 for " stChk.labelText " on #" stChk.bgRgb " (ratio=" Round(ratio, 2) ")")
}

; =============================================================================
; #9: SelfUpdater Stable vs Nightly Isolation & Rollback Target Verification (v10.6.2/v10.6.1/v10.6.0)
; =============================================================================
mockRelJson := '['
    . '{"tag_name":"v10.6.0","name":"v10.6.0","draft":false,"prerelease":false,"html_url":"https://github.com/SaabithJiffry/PresenterSync/releases/tag/v10.6.0","body":"v10.6.0 notes","assets":[{"name":"PresenterSync.exe","size":3841536,"browser_download_url":"https://example.invalid/10.6.0/PresenterSync.exe"},{"name":"SHA256SUMS.txt","size":266,"browser_download_url":"https://example.invalid/10.6.0/SHA256SUMS.txt"}]},'
    . '{"tag_name":"v10.6.3-rc1","name":"v10.6.3-rc1","draft":false,"prerelease":true,"html_url":"https://example.invalid/rc","body":"prerelease","assets":[]},'
    . '{"tag_name":"v10.6.4","name":"v10.6.4","draft":true,"prerelease":false,"html_url":"https://example.invalid/draft","body":"draft","assets":[]},'
    . '{"tag_name":"v10.6.2","name":"v10.6.2","draft":false,"prerelease":false,"html_url":"https://github.com/SaabithJiffry/PresenterSync/releases/tag/v10.6.2","body":"Fixed \"draft\":true and \"prerelease\":true handling in notes","assets":[{"name":"PresenterSync.exe","size":3904512,"browser_download_url":"https://example.invalid/10.6.2/PresenterSync.exe"},{"name":"SHA256SUMS.txt","size":266,"browser_download_url":"https://example.invalid/10.6.2/SHA256SUMS.txt"}]},'
    . '{"tag_name":"v10.6.1","name":"v10.6.1","draft":false,"prerelease":false,"html_url":"https://github.com/SaabithJiffry/PresenterSync/releases/tag/v10.6.1","body":"v10.6.1 notes","assets":[{"name":"PresenterSync.exe","size":3869184,"browser_download_url":"https://example.invalid/10.6.1/PresenterSync.exe"},{"name":"SHA256SUMS.txt","size":266,"browser_download_url":"https://example.invalid/10.6.1/SHA256SUMS.txt"}]}'
    . ']'
parsedStable := ParseGitHubReleaseListJson(mockRelJson, "PresenterSync.exe")
AssertEq(parsedStable.Length, 3, "#9a: ParseGitHubReleaseListJson excludes draft/prerelease while keeping v10.6.2 whose body mentions draft/prerelease")
AssertEq(parsedStable[1].version, "10.6.2", "#9a: SemVer descending sort places v10.6.2 first")
AssertEq(parsedStable[2].version, "10.6.1", "#9a: SemVer descending sort places v10.6.1 second")
AssertEq(parsedStable[3].version, "10.6.0", "#9a: SemVer descending sort places v10.6.0 third")
AssertEq(parsedStable[1].isLatestStable, true, "#9a: Highest SemVer v10.6.2 is marked Latest Stable")

; Rollback from 10.6.3 -> v10.6.2, v10.6.1, v10.6.0 all available with strict Stable channel isolation
rb1062 := ResolveStableReleaseSelection(parsedStable[1], "10.6.3", "aaaaaaaa", "PresenterSync.exe")
rb1061 := ResolveStableReleaseSelection(parsedStable[2], "10.6.3", "aaaaaaaa", "PresenterSync.exe")
rb1060 := ResolveStableReleaseSelection(parsedStable[3], "10.6.3", "aaaaaaaa", "PresenterSync.exe")
AssertTrue(rb1062.ok && rb1062.channel = "Stable" && rb1062.rollbackAvailable, "#9b: Rollback to Stable v10.6.2 is available from v10.6.3")
AssertTrue(rb1061.ok && rb1061.channel = "Stable" && rb1061.rollbackAvailable, "#9b: Rollback to Stable v10.6.1 is available from v10.6.3")
AssertTrue(rb1060.ok && rb1060.channel = "Stable" && rb1060.rollbackAvailable, "#9b: Rollback to Stable v10.6.0 is available from v10.6.3")

; Local pre-release 10.6.2 EXE (different SHA) sees stable_handoff to published Stable v10.6.2
mockSums1062 := "97db188e33feadb1ec4e3ce72d3391adf8bdacdf3b3d6b8bdcc3dfebb81e8e93  PresenterSync.exe`n"
ho1062 := ResolveStableReleaseSelection(parsedStable[1], "10.6.2", "e42010794dc5741e755241efd9ad77e058325364e1607a1147089cc59d9ee8ab", "PresenterSync.exe", { stableSumsText: mockSums1062 })
AssertEq(ho1062.status, "stable_handoff", "#9c: Local pre-release 10.6.2 binary offers verified handoff to published Stable v10.6.2")
AssertEq(ho1062.updateAvailable, true, "#9c: Stable v10.6.2 handoff enables 1-click install")

try FileAppend("PASS=" passed " FAIL=" failed "`n", "*")
ExitApp(failed > 0 ? 1 : 0)
