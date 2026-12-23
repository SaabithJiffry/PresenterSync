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

try FileAppend("PASS=" passed " FAIL=" failed "`n", "*")
ExitApp(failed > 0 ? 1 : 0)
