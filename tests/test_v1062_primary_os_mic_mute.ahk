; ==============================================================================
; Test Suite: test_v1062_primary_os_mic_mute.ahk
; Description: Deterministic Windows Primary tests for System-Level (OS) Mic Mute
;              Detection, Endpoint Matching, Dedicated All-HUDs-Closed Alert Banner,
;              1-Click Unmute + Hardware-Switch Fallback, and Layer 1 Mic Pill
;              Dual-Tone Outer Glow + OS MUTE / OS Chip Geometry & Pixel Sampling.
; ==============================================================================

#Requires AutoHotkey v2.0
#SingleInstance Force
#Warn VarUnset, StdOut
SetTimer(() => ExitApp(124), -45000)
OnError((err, mode) => (FileAppend("UNHANDLED_ERR: " err.Message " (" err.What ") at " err.File ":" err.Line "`n", "*"), ExitApp(1)))

global g_IsTestMode := true

#Include "%A_LineFile%\..\..\Lib\Gdip.ahk"
#Include "%A_LineFile%\..\..\Lib\DiagnosticLogger.ahk"
#Include "%A_LineFile%\..\..\Lib\SessionTimeline.ahk"
#Include "%A_LineFile%\..\..\Lib\GUI_Config.ahk"
#Include "%A_LineFile%\..\..\Lib\WindowFit.ahk"
#Include "%A_LineFile%\..\..\Lib\OBS_Network.ahk"
#Include "%A_LineFile%\..\..\Lib\HudRenderer.ahk"
#Include "%A_LineFile%\..\..\Lib\SetupWizard.ahk"
#Include "%A_LineFile%\..\..\Lib\ControlCenter.ahk"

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

GetWinAffinity(hwnd) {
    aff := 0
    ok := !!DllCall("user32\GetWindowDisplayAffinity", "Ptr", hwnd, "UInt*", &aff, "Int")
    return { ok: ok, aff: aff }
}

; Sample ARGB pixel directly from Gdip cached layered DIB surface for hwnd
SampleSurfacePixel(hwnd, px, py) {
    key := Integer(hwnd)
    if (!Gdip._surfaces.Has(key))
        return 0
    surf := Gdip._surfaces[key]
    if (px < 0 || py < 0 || px >= surf.w || py >= surf.h)
        return 0
    ; Read via GetDIBits from surf.hbm into 32-bit top-down buffer
    bi := Buffer(40, 0)
    NumPut("UInt", 40, bi, 0), NumPut("Int", surf.w, bi, 4), NumPut("Int", -surf.h, bi, 8)
    NumPut("UShort", 1, bi, 12), NumPut("UShort", 32, bi, 14)
    bits := Buffer(surf.w * surf.h * 4, 0)
    hdcScr := DllCall("GetDC", "Ptr", 0, "Ptr")
    DllCall("gdi32\GetDIBits", "Ptr", hdcScr, "Ptr", surf.hbm, "UInt", 0, "UInt", surf.h, "Ptr", bits, "Ptr", bi, "UInt", 0, "Int")
    DllCall("ReleaseDC", "Ptr", 0, "Ptr", hdcScr)
    return NumGet(bits, (py * surf.w + px) * 4, "UInt")
}

CountNonZeroAlphaInBand(hwnd, x1, y1, x2, y2) {
    key := Integer(hwnd)
    if (!Gdip._surfaces.Has(key))
        return 0
    surf := Gdip._surfaces[key]
    bi := Buffer(40, 0)
    NumPut("UInt", 40, bi, 0), NumPut("Int", surf.w, bi, 4), NumPut("Int", -surf.h, bi, 8)
    NumPut("UShort", 1, bi, 12), NumPut("UShort", 32, bi, 14)
    bits := Buffer(surf.w * surf.h * 4, 0)
    hdcScr := DllCall("GetDC", "Ptr", 0, "Ptr")
    DllCall("gdi32\GetDIBits", "Ptr", hdcScr, "Ptr", surf.hbm, "UInt", 0, "UInt", surf.h, "Ptr", bits, "Ptr", bi, "UInt", 0, "Int")
    DllCall("ReleaseDC", "Ptr", 0, "Ptr", hdcScr)
    cnt := 0
    cx1 := Max(0, Integer(x1)), cy1 := Max(0, Integer(y1))
    cx2 := Min(surf.w - 1, Integer(x2)), cy2 := Min(surf.h - 1, Integer(y2))
    y := cy1
    while (y <= cy2) {
        x := cx1
        while (x <= cx2) {
            px := NumGet(bits, (y * surf.w + x) * 4, "UInt")
            a := (px >> 24) & 0xFF
            if (a >= 24)
                cnt += 1
            x += 1
        }
        y += 1
    }
    return cnt
}

tmpIni := A_Temp "\PresenterSync_v1062_osmic_" A_TickCount ".ini"
try FileDelete(tmpIni)
cfg := Config(tmpIni)
state := OverlayState(cfg)
state.hudCfg := cfg
Theme.Init("Dark")

; =============================================================================
; 1. Config Persistence & Portable Prefs Registration (OsMicAlertMode)
; =============================================================================
AssertEq(cfg.OsMicAlertMode, "Always", "OsMicAlertMode defaults to Always")
cfg.Write("Settings", "OsMicAlertMode", "LiveOnly")
cfg2 := Config(tmpIni)
AssertEq(cfg2.OsMicAlertMode, "LiveOnly", "OsMicAlertMode persists and reloads LiveOnly")
foundOsModeSpec := false
for _, sp in cfg.GetProfileFieldSpecs() {
    if (sp.prop = "OsMicAlertMode")
        foundOsModeSpec := true
}
AssertTrue(foundOsModeSpec, "OsMicAlertMode registered in GetProfileFieldSpecs for Portable Prefs JSON")
cfg.OsMicAlertMode := "Always"
cfg.Write("Settings", "OsMicAlertMode", "Always")

; =============================================================================
; 2. AudioMeter Target Endpoint Resolution & Hot-Swap Rebind
; =============================================================================
AudioMeter.Shutdown()
AudioMeter._mockOsMute := ""
AudioMeter._mockSetOsMuteFn := ""
AudioMeter._mockDeviceName := ""
AudioMeter._mockEnumDevices := [
    { id: "{dev-default}", name: "Realtek High Definition Audio" },
    { id: "{dev-yeti}",    name: "Blue Yeti Stereo Microphone" },
    { id: "{dev-usb}",     name: "Shure MV7 USB Microphone" }
]
AudioMeter._mockDeviceMuteMap := Map("{dev-default}", false, "{dev-yeti}", true, "{dev-usb}", false)

; 2a. Exact OBS device_id match takes highest priority
AudioMeter.SetTargetDeviceHint("{dev-yeti}", "Mic/Aux", 1)
info1 := AudioMeter.GetOsMicStateInfo()
AssertEq(info1.matchedBy, "obs_device_id", "Exact OBS device_id matched")
AssertEq(info1.deviceName, "Blue Yeti Stereo Microphone", "Friendly name extracted for matched endpoint")
AssertEq(info1.muted, true, "Reads mute state of exact matched endpoint")

; 2b. Friendly name match when device_id is empty/default
AudioMeter.SetTargetDeviceHint("default", "Shure MV7", 1)
info2 := AudioMeter.GetOsMicStateInfo()
AssertEq(info2.matchedBy, "friendly_name", "Friendly name matched when device_id is default")
AssertEq(info2.deviceId, "{dev-usb}", "Friendly name resolved to {dev-usb}")
AssertEq(info2.muted, false, "Reads mute state of friendly-name matched endpoint")

; 2c. Generic "Mic/Aux" falls back cleanly to default endpoint
AudioMeter.SetTargetDeviceHint("", "Mic/Aux", 1)
info3 := AudioMeter.GetOsMicStateInfo()
AssertEq(info3.matchedBy, "default", "Generic Mic/Aux falls back cleanly to default endpoint")
AssertEq(info3.deviceId, "{dev-default}", "Fallback selects first/default capture device")

; 2d. Hot-swap rebind detects device change when >3000ms elapses
AudioMeter._mockEnumDevices := [
    { id: "{dev-yeti}", name: "Blue Yeti Stereo Microphone" }
]
AudioMeter._lastHotSwapCheckTick := 0
rebound := AudioMeter.CheckHotSwapRebind(A_TickCount + 5000)
AssertTrue(rebound, "CheckHotSwapRebind detects default capture device hot-swap")
AssertEq(AudioMeter._activeDeviceId, "{dev-yeti}", "Hot-swap rebinds activeDeviceId to new device")

; =============================================================================
; 3. Dual-State Model (osMicMuted vs osMicMutedDrift), All-HUDs-Closed Alert & Escalation
; =============================================================================
AudioMeter._mockEnumDevices := ""
AudioMeter._mockDeviceMuteMap := ""
AudioMeter._mockDeviceName := "Blue Yeti Stereo Microphone"
AudioMeter._mockOsMute := true

; All HUDs closed! Dedicated pop-up alert MUST still fire cleanly.
cfg.ShowIndicator := false
cfg.ExcludeFromCapture := true
CaptureSafety.SetGlobalExclude(true)
state.isMuted := true ; OBS MUTED + OS Muted
state.suppressNudgeBanners := false

driftWhileObsMuted := EvaluateOsMicDrift(cfg, state, true, 100000, "Blue Yeti Stereo Microphone")
AssertEq(driftWhileObsMuted, false, "Backward compat: EvaluateOsMicDrift returns false when OBS is muted")
AssertEq(state.osMicMutedDrift, false, "Backward compat: osMicMutedDrift stays false when OBS is muted")
AssertEq(state.osMicMuted, true, "Dual-state: osMicMuted is true even while OBS is muted")
AssertTrue(IsObject(state._osMicAlertBannerGui) && WinExist("ahk_id " state._osMicAlertBannerGui.Hwnd), "Dedicated OS Mic alert fires in Always mode even when ALL HUDs are closed")
AssertEq(GetWinAffinity(state._osMicAlertBannerGui.Hwnd).aff, 0x11, "OS Mic alert banner respects WDA_EXCLUDEFROMCAPTURE")
bEx := DllCall("user32\GetWindowLongPtr", "Ptr", state._osMicAlertBannerGui.Hwnd, "Int", -20, "Ptr")
AssertTrue((bEx & 0x08000000) != 0, "OS Mic alert banner has WS_EX_NOACTIVATE")
AssertTrue(InStr(state._osMicAlertBannerCtrls.title.Text, "OBS MUTED") > 0, "Banner shows ADVISORY title while OBS is muted")
AssertTrue(InStr(state._osMicAlertBannerCtrls.dev.Text, "Blue Yeti Stereo Microphone") > 0, "Banner names affected microphone endpoint")

; Dismiss while OBS muted -> banner hides; staying muted does NOT spam
state._osMicAlertDismissedEpisode := true
state._osMicAlertDismissedWhileObsMuted := true
DismissOsMicMutedBanner(state)
EvaluateOsMicDrift(cfg, state, true, 102000, "Blue Yeti Stereo Microphone")
AssertTrue(!IsObject(state._osMicAlertBannerGui), "Dismissed advisory banner does not re-spam while OBS remains muted")

; Presenter unmutes OBS while OS mic is STILL muted -> MUST re-arm and escalate to CRITICAL!
SyncUIState(cfg, state, false)
AssertEq(state.osMicMutedDrift, true, "Unmuting OBS while OS-muted sets osMicMutedDrift = true")
AssertTrue(IsObject(state._osMicAlertBannerGui) && WinExist("ahk_id " state._osMicAlertBannerGui.Hwnd), "Unmuting OBS re-arms and pops CRITICAL OS Mic alert")
AssertTrue(InStr(state._osMicAlertBannerCtrls.title.Text, "OBS IS LIVE") > 0, "Escalated banner displays CRITICAL OBS IS LIVE wording")

; LiveOnly mode suppresses banner while OBS muted, keeps osMicMuted=true, fires when LIVE
DismissOsMicMutedBanner(state)
cfg.OsMicAlertMode := "LiveOnly"
state.isMuted := true
state._osMicAlertDismissedEpisode := false
EvaluateOsMicDrift(cfg, state, true, 200000, "Blue Yeti Stereo Microphone")
AssertEq(state.osMicMuted, true, "LiveOnly mode still keeps osMicMuted = true for Mic Pill glow")
AssertTrue(!IsObject(state._osMicAlertBannerGui), "LiveOnly mode suppresses pop-up alert while OBS is muted")
state.isMuted := false
EvaluateOsMicDrift(cfg, state, true, 201000, "Blue Yeti Stereo Microphone")
AssertTrue(IsObject(state._osMicAlertBannerGui) && WinExist("ahk_id " state._osMicAlertBannerGui.Hwnd), "LiveOnly mode pops alert when OBS becomes LIVE")
cfg.OsMicAlertMode := "Always"

; Auto-dismiss immediately when OS mic unmutes
EvaluateOsMicDrift(cfg, state, false, 205000)
AssertEq(state.osMicMuted, false, "Auto-clear resets osMicMuted to false")
AssertEq(state.osMicMutedDrift, false, "Auto-clear resets osMicMutedDrift to false")
AssertTrue(!IsObject(state._osMicAlertBannerGui), "Banner auto-dismisses immediately upon OS unmute")

; =============================================================================
; 4. 1-Click Unmute & Hardware-Switch Fallback Verification
; =============================================================================
; 4a. Software unmute succeeds
mockBox := { val: true }
AudioMeter._mockOsMute := true
AudioMeter._mockSetOsMuteFn := (m) => (mockBox.val := m, AudioMeter._mockOsMute := m, true)
EvaluateOsMicDrift(cfg, state, true, 300000, "Blue Yeti Stereo Microphone")
resOk := UnmuteOsMicFromPrimary(cfg, state, 0)
AssertTrue(resOk.ok && !resOk.hwLocked, "UnmuteOsMicFromPrimary succeeds when SetOsMicMute clears OS mute")
AssertEq(mockBox.val, false, "SetOsMicMute(false) invoked")
AssertEq(state.osMicMuted, false, "osMicMuted cleared after 1-click unmute")
AssertTrue(!IsObject(state._osMicAlertBannerGui), "Banner auto-dismissed after 1-click unmute")

; 4b. Hardware switch snaps back / stays muted
AudioMeter._mockOsMute := true
AudioMeter._mockSetOsMuteFn := (m) => (AudioMeter._mockOsMute := true, true)
EvaluateOsMicDrift(cfg, state, true, 310000, "USB Hardware Mic")
resHw := UnmuteOsMicFromPrimary(cfg, state, 0)
AssertTrue(!resHw.ok && resHw.hwLocked, "UnmuteOsMicFromPrimary detects physical hardware switch staying muted")
AssertEq(state.osMicUnmuteFailedHw, true, "osMicUnmuteFailedHw flagged true")
AssertTrue(IsObject(state._osMicAlertBannerGui) && InStr(state._osMicAlertBannerCtrls.dev.Text, "Hardware mute switch") > 0, "Banner advises pressing physical mic mute switch")

; 4c. Gesture action UnmuteOsMic
AudioMeter._mockSetOsMuteFn := (m) => (AudioMeter._mockOsMute := m, true)
AssertTrue(ExecutePrimaryPillGestureAction(cfg, state, "mic", "UnmuteOsMic"), "UnmuteOsMic gesture action unmutes system mic")
AssertEq(state.osMicMuted, false, "Gesture UnmuteOsMic cleared osMicMuted")

; =============================================================================
; 5. Layer 1 Mic Pill Translucent Glass OS MUTE Redesign — Geometry & Pixel Verification
; =============================================================================
cfg.ShowIndicator := true
cfg.EnableWS := true
cfg.ShowExtraHuds := true
cfg.ShowRow2RecChatHud := true
cfg.ShowRow3StudioSceneHud := true
cfg.ShowFreezeHud := true
cfg.ShowStreamHud := true
cfg.IndicatorScale := 1.0
cfg.ShowText := true
state.ComputeDimensions(cfg)
InitHUD(cfg, state, false)
state.savedX := 300
state.savedY := 300
state.suppressNudgeBanners := true

; Helper: verify zero neon magenta/purple outer-glow or opaque dark-indigo sticker pixels
CountGaudyClutterPixels(hwnd) {
    key := Integer(hwnd)
    if (!Gdip._surfaces.Has(key))
        return 0
    surf := Gdip._surfaces[key]
    bi := Buffer(40, 0)
    NumPut("UInt", 40, bi, 0), NumPut("Int", surf.w, bi, 4), NumPut("Int", -surf.h, bi, 8)
    NumPut("UShort", 1, bi, 12), NumPut("UShort", 32, bi, 14)
    bits := Buffer(surf.w * surf.h * 4, 0)
    hdcScr := DllCall("GetDC", "Ptr", 0, "Ptr")
    DllCall("gdi32\GetDIBits", "Ptr", hdcScr, "Ptr", surf.hbm, "UInt", 0, "UInt", surf.h, "Ptr", bits, "Ptr", bi, "UInt", 0, "Int")
    DllCall("ReleaseDC", "Ptr", 0, "Ptr", hdcScr)
    gaudy := 0
    Loop surf.w * surf.h {
        px := NumGet(bits, (A_Index - 1) * 4, "UInt")
        a := (px >> 24) & 0xFF
        if (a < 20)
            continue
        r := (px >> 16) & 0xFF, g := (px >> 8) & 0xFF, b := px & 0xFF
        ; Reject neon magenta/purple (high R+B, low G) or opaque dark-indigo box (0x1E1B4B: B > R+25 and B > G+25)
        if ((r >= 160 && b >= 160 && g <= 95) || (b >= 60 && b > r + 25 && b > g + 25))
            gaudy += 1
    }
    return gaudy
}

; Sample baseline standard LIVE green and standard MUTED red interior pixels for contrast comparison
state.isMuted := false
EvaluateOsMicDrift(cfg, state, false)
ApplyMicAppearance(cfg, state)
livePx := SampleSurfacePixel(state.MicGui.Hwnd, 12, 20)
AssertEq(state.micGlowPad, 0, "Normal state has micGlowPad == 0")
AssertEq(Gdip._surfaces[Integer(state.MicGui.Hwnd)].w, 168, "Normal Text Mode surface width == 168px")
AssertEq(Gdip._surfaces[Integer(state.MicGui.Hwnd)].h, 40, "Normal Text Mode surface height == 40px")

state.isMuted := true
ApplyMicAppearance(cfg, state)
mutedPx := SampleSurfacePixel(state.MicGui.Hwnd, 12, 20)
AssertTrue(state.currentAlpha < 255, "HUD pills use translucent glass alpha (< 255)")

; Verify BOTH Text (168px) and Icon-Only (80px), BOTH Dark & Light, BOTH OBS LIVE & OBS MUTED
for _, isText in [true, false] {
    cfg.ShowText := isText
    baseW := isText ? 168 : 80
    state.ComputeDimensions(cfg)
    for _, mode in ["Dark", "Light"] {
        Theme.SetMode(mode)
        osLiveFillPx := 0
        osMutedFillPx := 0
        for _, obsMuted in [false, true] {
            state.isMuted := obsMuted
            state.osMicMuted := true
            state.osMicMutedDrift := !obsMuted
            ApplyMicAppearance(cfg, state)
            surf := Gdip._surfaces[Integer(state.MicGui.Hwnd)]
            tag := mode "/" (isText ? "168px" : "80px") "/" (obsMuted ? "MUTED" : "LIVE")
            ; Single-layer glass geometry: exact 168x40 / 80x40 (zero outer-glow canvas bloat!)
            AssertEq(state.micGlowPad, 0, tag ": micGlowPad == 0 (single-layer flush glass geometry)")
            AssertEq(surf.w, baseW, tag ": exact surface width == " baseW "px (zero outer halo bloat)")
            AssertEq(surf.h, 40, tag ": exact surface height == 40px (matches neighboring HUD pills)")

            ; Sample interior glass fill pixel (corner-safe background fill inside pill)
            fillPx := SampleSurfacePixel(state.MicGui.Hwnd, 6, 8)
            fR := (fillPx >> 16) & 0xFF, fG := (fillPx >> 8) & 0xFF, fB := fillPx & 0xFF
            AssertTrue(fillPx != livePx && fillPx != mutedPx, tag ": translucent glass fill distinct from BOTH LIVE green and MUTED red")
            osSt := _ResolveOsMicGlassStyle(cfg, state, obsMuted)
            AssertEq(osSt.osRimColor, 0, tag ": zero custom colored OS accent rim (pure native glass edge)")
            AssertEq(osSt.borderArgb, Gdip.HexToArgb(osSt.bgRgb), tag ": borderArgb matches native glass fill (no colored border)")
            layOs := _ComputeOsMicPillLayout(baseW, 40, 1.0, isText, baseW)
            AssertTrue(layOs.iconX > 0 && layOs.osX > layOs.iconX + layOs.iconW, tag ": pixel-locked justified layout separates left icon and right OS marker")
            if (!obsMuted) {
                AssertEq(osSt.statusText, "LIVE", tag ": OBS LIVE+OS Muted middle status is LIVE")
                AssertEq(osSt.osMarker, "OS", tag ": OBS LIVE+OS Muted right marker is OS")
                AssertEq(osSt.labelText, "LIVE · OS", tag ": OBS LIVE+OS Muted uses symmetric LIVE · OS label")
                AssertEq(osSt.iconLabel, "OS!", tag ": OBS LIVE+OS Muted icon-only label is OS!")
                AssertTrue(fR > fG && fG > fB + 30, tag ": OBS LIVE+OS Muted uses translucent Warm Amber glass hue (R > G > B+30)")
                osLiveFillPx := fillPx
            } else {
                AssertEq(osSt.statusText, "MUTED", tag ": OBS MUTED+OS Muted middle status is MUTED")
                AssertEq(osSt.osMarker, "OS", tag ": OBS MUTED+OS Muted right marker is OS")
                AssertEq(osSt.labelText, "MUTED · OS", tag ": OBS MUTED+OS Muted uses symmetric MUTED · OS label")
                AssertEq(osSt.iconLabel, "OS", tag ": OBS MUTED+OS Muted icon-only label is OS")
                AssertTrue(fR > fG + 35 && Abs(fG - fB) <= 12, tag ": OBS MUTED+OS Muted uses translucent Crimson-Rust glass hue (R > G+35, G~=B)")
                osMutedFillPx := fillPx
            }
            ; WCAG AA contrast check (>= 4.5:1) between solid glass fill and ink hex
            lumBg := ColorRelativeLuminance(osSt.bgRgb)
            lumInk := ColorRelativeLuminance(osSt.inkHex)
            cr := (Max(lumBg, lumInk) + 0.05) / (Min(lumBg, lumInk) + 0.05)
            AssertTrue(cr >= 4.5, tag ": OS-muted ink contrast >= 4.5:1 (actual=" Round(cr, 2) ")")

            ; Zero gaudy magenta/purple outer glow or dark-indigo nested sticker pixels
            AssertEq(CountGaudyClutterPixels(state.MicGui.Hwnd), 0, tag ": zero neon magenta glow or dark-indigo nested sticker pixels")

            ; Verify exact flush alignment + AnchorFromHwnd 0px drag drift
            rcW := Buffer(16, 0)
            DllCall("user32\GetWindowRect", "Ptr", state.MicGui.Hwnd, "Ptr", rcW)
            wx := NumGet(rcW, 0, "Int"), wy := NumGet(rcW, 4, "Int")
            AssertEq(wx, state.savedX, tag ": MicGui left aligns flush at savedX (0px shift)")
            AssertEq(wy, state.savedY, tag ": MicGui top aligns flush at savedY (0px shift)")
            anc := AnchorFromHwnd(state, state.MicGui.Hwnd, wx, wy)
            AssertEq(anc.x, state.savedX, tag ": AnchorFromHwnd recovers exact savedX (0px drift)")
            AssertEq(anc.y, state.savedY, tag ": AnchorFromHwnd recovers exact savedY (0px drift)")
            pos := ComputeHudLayout(state, anc.x, anc.y, cfg)
            AssertEq(pos.recX, pos.micX, tag ": Layer 3 flush left with Mic pill body")
            AssertEq(pos.micW, baseW, tag ": ComputeHudLayout micW stays exact " baseW "px")
        }
        AssertTrue(osLiveFillPx != osMutedFillPx, mode "/" (isText ? "168px" : "80px") ": OBS LIVE+OS Muted tint subtly distinct from OBS MUTED+OS Muted tint")
    }
}

; Clear OS mute -> stays clean 80x40 with micGlowPad == 0
state.osMicMuted := false
state.osMicMutedDrift := false
ApplyMicAppearance(cfg, state)
AssertEq(state.micGlowPad, 0, "Clearing OS mute keeps micGlowPad == 0")
AssertEq(Gdip._surfaces[Integer(state.MicGui.Hwnd)].w, 80, "Clearing OS mute keeps exact 80px surface")

; =============================================================================
; 6. Test Alerts Sandbox (Primary-Only, Zero Mutation)
; =============================================================================
state.suppressNudgeBanners := false
state.osMicMuted := false
resTest := TriggerTestAlertSandbox(cfg, state, "System Mic Muted (OS)", true)
AssertTrue(resTest.ok && resTest.isTest && resTest.shown, "Test Alerts Sandbox shows System Mic Muted (OS) banner")
AssertEq(resTest.forwarded, 0, "System Mic Muted (OS) sandbox alert is strictly Primary-only (forwarded == 0)")
AssertEq(state.osMicMuted, false, "Test Alerts Sandbox does NOT mutate state.osMicMuted")
AssertTrue(IsObject(state._osMicAlertBannerGui) && InStr(state._osMicAlertBannerCtrls.title.Text, "[TEST]") > 0, "Test banner displays [TEST] prefix")
DismissOsMicMutedBanner(state)

; =============================================================================
; 7. Pre-Flight Readiness Fix, Auto-Chapters & Control Center Quick Search Parity
; =============================================================================
; 7a. Pre-Flight detects OS mic mute even while OBS is muted and fixes via real SetOsMicMute(false)
pfMock := { called: false, val: true }
AudioMeter._mockOsMute := true
AudioMeter._mockSetOsMuteFn := (m) => (pfMock.called := true, pfMock.val := m, AudioMeter._mockOsMute := m, true)
state.isMuted := true
state.osMicMuted := true
state.osMicMutedDrift := false
state.osMicDeviceName := "Blue Yeti Stereo Microphone"
pfRes := RunPreFlightReadinessChecks(cfg, state, { obsConnected: true, freeMB: 8192 })
AssertEq(pfRes.overall, "fail", "Pre-Flight reports FAIL when OS mic is muted (even while OBS is muted)")
micGate := ""
for _, ck in pfRes.checks {
    if (ck.id = "mic")
        micGate := ck
}
AssertTrue(IsObject(micGate) && micGate.status = "FAIL" && micGate.fixAction = "fix_os_mute", "Pre-Flight mic gate exposes fix_os_mute")
okPfFix := ExecutePreFlightFixAction(cfg, state, "fix_os_mute")
AssertTrue(okPfFix && pfMock.called && pfMock.val == false && !state.osMicMuted, "Pre-Flight fix_os_mute invokes real SetOsMicMute(false) and clears OS mute")

; 7b. Auto-Mark Fault Chapters logs [Auto] System Mic Muted once during active recording
cfg.AutoMarkFaultChapters := true
state.obsRecState := 1
state.recElapsedSec := 95
state.suppressNudgeBanners := true
state._osMicAutoChapterLoggedEpisode := false
SessionTimeline.Entries := []
EvaluateOsMicDrift(cfg, state, true, 600000, "Blue Yeti Stereo Microphone")
foundAutoChap := false
for _, ent in SessionTimeline.Entries {
    if (InStr(ent.summary, "[Auto] System Mic Muted") > 0)
        foundAutoChap := true
}
AssertTrue(foundAutoChap, "Auto-Chapters records [Auto] System Mic Muted when recording is active")
EvaluateOsMicDrift(cfg, state, false, 601000)
state.obsRecState := 0

; 7c. Control Center Quick Search finds OS Mic Mute settings for all required keywords
for _, qKw in ["os mute", "system mute", "hardware mute", "wasapi", "glow"] {
    mHits := FilterControlCenterSearchIndex(qKw)
    AssertTrue(mHits.Length > 0, "ControlCenter Quick Search matches: " qKw)
}

; 7d. Zero Theme.OpenWindows leak across repeated OS Mic alert banner show/dismiss cycles
themeWinBefore := Theme.OpenWindows.Count
Loop 3 {
    ShowOsMicMutedBanner(cfg, state, true)
    DismissOsMicMutedBanner(state)
}
AssertEq(Theme.OpenWindows.Count, themeWinBefore, "DismissOsMicMutedBanner unregisters banner cleanly from Theme.OpenWindows (0 leaks)")

; Cleanup
AudioMeter._mockOsMute := ""
AudioMeter._mockSetOsMuteFn := ""
AudioMeter._mockDeviceName := ""
AudioMeter._mockEnumDevices := ""
AudioMeter._mockDeviceMuteMap := ""
AudioMeter.Shutdown()
for _, g in GetHudGuiList(state, true) {
    try Gdip.ReleaseSurface(g.Hwnd)
    try g.Destroy()
}
try FileDelete(tmpIni)
try FileAppend("PASS=" passed " FAIL=" failed "`n", "*")
ExitApp(failed > 0 ? 1 : 0)
