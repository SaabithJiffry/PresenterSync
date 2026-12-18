#Requires AutoHotkey v2.0
#SingleInstance Force

OnError((err, mode) => (FileAppend("RUNTIME ERROR: " err.Message " (" err.File ":" err.Line ")`n", "*"), ExitApp(2)))

#Include ..\Lib\SceneFreezeMonitor.ahk
#Include ..\Lib\Gdip.ahk
#Include ..\Lib\OBS_Network.ahk
#Include ..\Lib\GUI_Config.ahk
#Include ..\Lib\HudRenderer.ahk
#Include ..\Lib\HostBridge.ahk
#Include ..\Lib\WebRemoteUI.ahk

global g_IsTestMode := true
global pass := 0
global fail := 0

AssertTrue(cond, label) {
    global pass, fail
    if (cond) {
        pass += 1
        FileAppend("PASS: " label "`n", "*")
    } else {
        fail += 1
        FileAppend("FAIL: " label "`n", "*")
    }
}

MakeSampleLuma(seed, flat := false) {
    buf := Buffer(3600, 0)
    Loop 3600 {
        val := flat ? seed : Mod((A_Index * 17 + seed * 31), 240)
        NumPut("UChar", val, buf, A_Index - 1)
    }
    return { samples: buf, count: 3600, mean: Float(seed), variance: flat ? 0.0 : 1200.0 }
}

MakeMockState() {
    return {
        isMuted: false,
        isStandby: false,
        obsConnected: true,
        currentSceneName: "Main Cam",
        suppressNudgeBanners: true,
        sceneFreezeState: "ok",
        sceneFreezeSource: "",
        sceneFreezeReason: "",
        sceneFreezeSinceMs: 0
    }
}

MakeMockCfg(mode := "Auto", camSec := 6, slidesMs := 2500) {
    return {
        FreezeMonitorEnabled: true,
        FreezeMonitorMode: mode,
        FreezeCameraThresholdSec: camSec,
        FreezeSlidesThresholdMs: slidesMs,
        AudioRoutingMode: 1,
        targetMicName: "Mic/Aux",
        ConferencingApp: "Zoom",
        StandbySceneName: "BRB",
        EnableWS: true,
        HostUuid: "test-host-uuid"
    }
}

; 1. Underlying active video/capture source selection (ignores overlays & hidden items)
items := [
    Map("sourceName", "Clock Overlay", "inputKind", "text_gdiplus_v2", "sceneItemEnabled", true),
    Map("sourceName", "Hidden Cam", "inputKind", "dshow_input", "sceneItemEnabled", false),
    Map("sourceName", "Logo", "inputKind", "image_source", "sceneItemEnabled", true),
    Map("sourceName", "Mic", "inputKind", "wasapi_input_capture", "sceneItemEnabled", true),
    Map("sourceName", "Webcam 1", "inputKind", "dshow_input", "sceneItemEnabled", true, "sceneItemTransform", Map("width", 1920, "height", 1080))
]
sel := SelectFreezeTargetFromSceneItems(items, "Main")
AssertTrue(IsObject(sel) && IsObject(sel.target), "Selector finds active video target")
AssertTrue(sel.target.name = "Webcam 1" && sel.target.kind = "camera", "Selector skips overlays/hidden/audio and picks underlying dshow camera source")
AssertTrue(ClassifyFreezeSourceKind("dshow_input", "HDMI Slides", "Main") = "slides", "#4: HDMI Slides dshow_input classifies as slides (zero false positives)")

collapsedItems := [
    Map("sourceName", "Tiny Source", "inputKind", "monitor_capture", "sceneItemEnabled", true, "sceneItemTransform", Map("width", 0, "height", 1080))
]
selCol := SelectFreezeTargetFromSceneItems(collapsedItems, "Slides")
AssertTrue(IsObject(selCol.target) && selCol.target.collapsed, "Selector detects 0x0 collapsed transform")

; 2. Base64 PNG decode -> flat vs textured luma variance
Gdip.Startup()
pBmp := 0
DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", 16, "Int", 16, "Int", 0, "Int", 0x26200A, "Ptr", 0, "Ptr*", &pBmp)
pG := 0
DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", pBmp, "Ptr*", &pG)
pBrush := 0
DllCall("gdiplus\GdipCreateSolidFill", "UInt", 0xFF0000FF, "Ptr*", &pBrush)
DllCall("gdiplus\GdipFillRectangleI", "Ptr", pG, "Ptr", pBrush, "Int", 0, "Int", 0, "Int", 16, "Int", 16)
DllCall("gdiplus\GdipDeleteBrush", "Ptr", pBrush)
DllCall("gdiplus\GdipDeleteGraphics", "Ptr", pG)
; Write to stream with PNG CLSID {557CF406-1A04-11D3-9A73-0000F81EF32E}
clsid := Buffer(16, 0)
DllCall("ole32\CLSIDFromString", "WStr", "{557CF406-1A04-11D3-9A73-0000F81EF32E}", "Ptr", clsid)
pStream := DllCall("Shlwapi\SHCreateMemStream", "Ptr", 0, "UInt", 0, "Ptr")
DllCall("gdiplus\GdipSaveImageToStream", "Ptr", pBmp, "Ptr", pStream, "Ptr", clsid, "Ptr", 0)
statStg := Buffer(80, 0)
ComCall(12, pStream, "Ptr", statStg, "UInt", 1) ; IStream::Stat(STATFLAG_NONAME)
szStream := NumGet(statStg, 16, "Int64")
ComCall(5, pStream, "Int64", 0, "UInt", 0, "Ptr", 0) ; Seek 0
pngBytes := Buffer(szStream, 0)
readOut := 0
ComCall(3, pStream, "Ptr", pngBytes.Ptr, "UInt", szStream, "UInt*", &readOut)
ObjRelease(pStream)
DllCall("gdiplus\GdipDisposeImage", "Ptr", pBmp)

b64Len := 0
DllCall("Crypt32\CryptBinaryToStringW", "Ptr", pngBytes.Ptr, "UInt", pngBytes.Size, "UInt", 0x40000001, "Ptr", 0, "UInt*", &b64Len)
b64Buf := Buffer(b64Len * 2, 0)
DllCall("Crypt32\CryptBinaryToStringW", "Ptr", pngBytes.Ptr, "UInt", pngBytes.Size, "UInt", 0x40000001, "Ptr", b64Buf.Ptr, "UInt*", &b64Len)
b64Uri := "data:image/png;base64," StrGet(b64Buf)
decLuma := DecodeBase64PngToLuma(b64Uri, 160, 90)
AssertTrue(IsObject(decLuma) && decLuma.variance < 1.0, "DecodeBase64PngToLuma decodes PNG and measures flat-signal variance < 4.0")

; 3. Tier 1: Disconnect / Device inactive / Flat signal
st := MakeMockState()
cfg := MakeMockCfg("Camera", 6, 2500)
EvaluateSceneFreezeSample(cfg, st, { sourceName: "Cam", sourceKind: "camera", deviceActive: false }, 1000)
AssertTrue(st.sceneFreezeState = "disconnected" && st.sceneFreezeReason = "device_inactive", "Tier 1 triggers disconnected on dshow active==false")

; Auto-clear on motion recovery
f1 := MakeSampleLuma(1)
f2 := MakeSampleLuma(2)
EvaluateSceneFreezeSample(cfg, st, { sourceName: "Cam", sourceKind: "camera", obsOk: true, deviceActive: true, obsLuma: f1 }, 2000)
EvaluateSceneFreezeSample(cfg, st, { sourceName: "Cam", sourceKind: "camera", obsOk: true, deviceActive: true, obsLuma: f2 }, 3750)
AssertTrue(st.sceneFreezeState = "ok" && st.sceneFreezeSource = "", "Auto-clears immediately when OBS frames resume moving")

; Tier 1 flat signal (>= 2 flat samples)
flatLuma := MakeSampleLuma(5, true)
EvaluateSceneFreezeSample(cfg, st, { sourceName: "Cam", sourceKind: "camera", obsOk: true, obsLuma: flatLuma }, 5000)
EvaluateSceneFreezeSample(cfg, st, { sourceName: "Cam", sourceKind: "camera", obsOk: true, obsLuma: flatLuma }, 6750)
AssertTrue(st.sceneFreezeState = "disconnected" && st.sceneFreezeReason = "flat_signal", "Tier 1 triggers disconnected on sustained flat/no-signal frame")

; 4. Tier 2: Camera MAD == 0 threshold (>= 6s)
stCam := MakeMockState()
EvaluateSceneFreezeSample(cfg, stCam, { sourceName: "SonyCam", sourceKind: "camera", obsOk: true, obsLuma: f1 }, 1000)
EvaluateSceneFreezeSample(cfg, stCam, { sourceName: "SonyCam", sourceKind: "camera", obsOk: true, obsLuma: f1 }, 5000)
AssertTrue(stCam.sceneFreezeState = "ok", "Tier 2 Camera does not trigger before threshold (4s < 6s)")
EvaluateSceneFreezeSample(cfg, stCam, { sourceName: "SonyCam", sourceKind: "camera", obsOk: true, obsLuma: f1 }, 7500)
AssertTrue(stCam.sceneFreezeState = "frozen" && stCam.sceneFreezeReason = "camera_frozen", "Tier 2 Camera triggers frozen at >= 6s identical pixels")

; 5. Tier 3: Slides mode - zero false positive on static slide
stSl := MakeMockState()
cfgSl := MakeMockCfg("Slides", 6, 2500)
EvaluateSceneFreezeSample(cfgSl, stSl, { sourceName: "Monitor2", sourceKind: "slides", obsOk: true, obsLuma: f1, localChanged: false }, 1000)
EvaluateSceneFreezeSample(cfgSl, stSl, { sourceName: "Monitor2", sourceKind: "slides", obsOk: true, obsLuma: f1, localChanged: false }, 25000)
AssertTrue(stSl.sceneFreezeState = "ok", "Tier 3 Slides never false-positives on static slide for 24s")

; Scenario B local change + OBS identical >= 2.5s
EvaluateSceneFreezeSample(cfgSl, stSl, { sourceName: "Monitor2", sourceKind: "slides", obsOk: true, obsLuma: f1, localChanged: true }, 26000)
AssertTrue(stSl.sceneFreezeState = "ok", "Tier 3 Slides waits for 2.5s persistence after local change")
EvaluateSceneFreezeSample(cfgSl, stSl, { sourceName: "Monitor2", sourceKind: "slides", obsOk: true, obsLuma: f1, localChanged: false }, 29000)
AssertTrue(stSl.sceneFreezeState = "frozen" && stSl.sceneFreezeReason = "local_capture_frozen", "Tier 3 Scenario B triggers frozen when local display changed but OBS stayed identical >= 2.5s")

; 6. Tier 3 Scenario A: Remote presentation_pulse correlation
stRem := MakeMockState()
EvaluateSceneFreezeSample(cfgSl, stRem, { sourceName: "HDMI", sourceKind: "camera", obsOk: true, obsLuma: f1 }, 1000)
RecordRemotePresentationPulse(stRem, cfgSl, "laptop-1", "HASH1111", false, 1000, 1000)
RecordRemotePresentationPulse(stRem, cfgSl, "laptop-1", "HASH2222", true, 2000, 2000)
EvaluateSceneFreezeSample(cfgSl, stRem, { sourceName: "HDMI", sourceKind: "camera", obsOk: true, obsLuma: f1 }, 2000)
EvaluateSceneFreezeSample(cfgSl, stRem, { sourceName: "HDMI", sourceKind: "camera", obsOk: true, obsLuma: f1 }, 4800)
AssertTrue(stRem.sceneFreezeState = "frozen", "Tier 3 Scenario A triggers frozen when remote screenHash pulse changed while HDMI stayed identical >= 2.5s")

; 7. HostBridge RBAC + JSON serialization + Relay JSON + WebRemote UI
AssertTrue(HostCompanionBridge.HasPermissionForCmd("Presenter", "presentation_pulse"), "RBAC allows presentation_pulse for Presenter")
AssertTrue(!HostCompanionBridge.HasPermissionForCmd("Tally-Only", "presentation_pulse"), "RBAC blocks presentation_pulse for Tally-Only")

mockBridge := {
    cfg: cfgSl,
    state: stRem,
    stateSeq: 9,
    _EnsureBootId: (this) => "boot-1"
}
mockBridge.base := HostCompanionBridge.Prototype
fieldsJson := mockBridge._BuildStateFieldsJson()
AssertTrue(InStr(fieldsJson, '"sceneFreezeState":"frozen"') && InStr(fieldsJson, '"sceneFreezeSource":"HDMI"'), "HostBridge telemetry serializes sceneFreezeState and sceneFreezeSource")

relayJson := FormatRelayStatePayload(cfgSl, stRem)
AssertTrue(InStr(relayJson, '"sceneFreezeState":"frozen"') && InStr(relayJson, '"sceneFreezeSource":"HDMI"'), "Relay payload serializes sceneFreezeState and sceneFreezeSource")

webHtml := BuildWebRemoteHtml("10.2.0", 4456)
AssertTrue(InStr(webHtml, 'id="freezeBanner"') && InStr(webHtml, 'id="freezeResetBtn"') && InStr(webHtml, "sceneFreezeState"), "Web Remote UI includes freeze alert banner and RBAC-gated Reset Source button")

; 8. P1-06: Slides mode ranks slides > camera in PiP scenes, and scene change / stop clears alerts
pipItems := [
    Map("sceneItemEnabled", true, "sourceName", "CamPiP", "sourceType", "OBS_SOURCE_TYPE_INPUT", "inputKind", "dshow_input"),
    Map("sceneItemEnabled", true, "sourceName", "SlideScreen", "sourceType", "OBS_SOURCE_TYPE_INPUT", "inputKind", "monitor_capture")
]
selAuto := SelectFreezeTargetFromSceneItems(pipItems, "Scene", "Auto")
selSlides := SelectFreezeTargetFromSceneItems(pipItems, "Scene", "Slides")
AssertTrue(IsObject(selAuto.target) && selAuto.target.kind = "camera" && IsObject(selSlides.target) && selSlides.target.kind = "slides", "Freeze mode Slides prioritizes display/slides capture over camera PiP (P1-06)")

stClr := MakeMockState()
stClr.sceneFreezeState := "frozen", stClr.sceneFreezeSource := "Cam1", stClr.sceneFreezeReason := "camera_frozen", stClr.sceneFreezeSinceMs := 5000
NotifyFreezeMonitorSceneChanged(stClr, cfgSl)
AssertTrue(stClr.sceneFreezeState = "ok" && stClr.sceneFreezeSource = "", "NotifyFreezeMonitorSceneChanged clears stale freeze alerts (P1-06)")
stClr.sceneFreezeState := "disconnected", stClr.sceneFreezeSource := "Cam1"
StopSceneFreezeMonitor(stClr, cfgSl)
AssertTrue(stClr.sceneFreezeState = "ok" && stClr.sceneFreezeSource = "", "StopSceneFreezeMonitor resets stale freeze alert state (P1-06)")

; 9. #4: HDMI capture-card dshow_input keywords & pipe-delimited FreezeStaticAllowedSources (with commas) classify as slides & never false-positive
AssertTrue(ClassifyFreezeSourceKind("dshow_input", "Elgato CamLink HDMI", "Stage Deck") = "slides", "#4: dshow_input with capture/HDMI keywords classifies as slides")
cfgStatic := { FreezeMonitorEnabled: true, FreezeMonitorMode: "Auto", FreezeCameraThresholdSec: 5, FreezeSlidesThresholdMs: 2500, FreezeStaticAllowedSources: "Main Stage, Slides Card|Keynote Cam" }
AssertTrue(IsFreezeSourceStaticAllowed(cfgStatic, "main stage, slides card"), "#4: FreezeStaticAllowedSources matches pipe-delimited names containing commas case-insensitively")
AssertTrue(ClassifyFreezeSourceKind("dshow_input", "Main Stage, Slides Card", "Main", cfgStatic) = "slides", "#4: dshow_input in FreezeStaticAllowedSources classifies as slides")

stHdmi := MakeMockState()
lumaStatic := MakeSampleLuma(7)
EvaluateSceneFreezeSample(cfgStatic, stHdmi, { sourceName: "HDMI Slides Card", sourceKind: "slides", obsOk: true, obsLuma: lumaStatic }, 1000)
EvaluateSceneFreezeSample(cfgStatic, stHdmi, { sourceName: "HDMI Slides Card", sourceKind: "slides", obsOk: true, obsLuma: lumaStatic }, 30000)
AssertTrue(stHdmi.sceneFreezeState = "ok", "#4: Static HDMI capture-card slides never trip camera_frozen after 29s")
EvaluateSceneFreezeSample(cfgStatic, stHdmi, { sourceName: "HDMI Slides Card", sourceKind: "slides", obsOk: true, deviceActive: false }, 31000)
AssertTrue(stHdmi.sceneFreezeState = "disconnected" && stHdmi.sceneFreezeReason = "device_inactive", "#4: Unplugged HDMI capture-card still fires Tier 1 device_inactive")

; 10. #4: ffmpeg_source / vlc_source (media) is Tier 1 health-only and never trips camera_frozen
stMedia := MakeMockState()
lumaMedia := MakeSampleLuma(12)
EvaluateSceneFreezeSample(cfgStatic, stMedia, { sourceName: "PromoLoop", sourceKind: "media", obsOk: true, obsLuma: lumaMedia }, 1000)
EvaluateSceneFreezeSample(cfgStatic, stMedia, { sourceName: "PromoLoop", sourceKind: "media", obsOk: true, obsLuma: lumaMedia }, 25000)
AssertTrue(stMedia.sceneFreezeState = "ok", "#4: Paused/static media source never triggers camera_frozen")
EvaluateSceneFreezeSample(cfgStatic, stMedia, { sourceName: "PromoLoop", sourceKind: "media", obsOk: true, mediaStoppedUnexpected: true }, 26000)
AssertTrue(stMedia.sceneFreezeState = "disconnected" && stMedia.sceneFreezeReason = "media_error", "#4: Media source error still fires Tier 1 media_error")

; 11. F-16: Intra-scene source switch immediately clears stale freeze alert
stSwap := MakeMockState()
lumaCam := MakeSampleLuma(21)
EvaluateSceneFreezeSample(cfgStatic, stSwap, { sourceName: "CamA", sourceKind: "camera", obsOk: true, obsLuma: lumaCam }, 1000)
EvaluateSceneFreezeSample(cfgStatic, stSwap, { sourceName: "CamA", sourceKind: "camera", obsOk: true, obsLuma: lumaCam }, 8000)
AssertTrue(stSwap.sceneFreezeState = "frozen", "Precondition: CamA trips frozen before intra-scene swap")
EvaluateSceneFreezeSample(cfgStatic, stSwap, { sourceName: "CamB", sourceKind: "camera", obsOk: true, obsLuma: lumaCam }, 9000)
AssertTrue(stSwap.sceneFreezeState = "ok" && stSwap.sceneFreezeSource = "", "F-16: Intra-scene source switch clears stale freeze alert")

; 12. #4: _FinalizeFreezePollIfReady never runs desktop correlation for window_capture; #6: banner + stale HWND recovery with all HUDs closed
cfgWinCap := { FreezeMonitorEnabled: true, FreezeMonitorMode: "Auto", FreezeCameraThresholdSec: 5, FreezeSlidesThresholdMs: 2500, FreezeStaticAllowedSources: "" }
stWinCap := MakeMockState()
stWinCap.ShowIndicator := false
stWinCap.ShowExtraHuds := false
stWinCap.SceneGui := ""
fstWin := EnsureFreezeState(stWinCap)
fstWin.pollInFlight := true
_FinalizeFreezePollIfReady(cfgWinCap, stWinCap, fstWin, { pending: 0, shotOk: true, imageData: "", deviceActive: true, mediaStoppedUnexpected: false, bestTarget: { name: "PPTWindow", kind: "slides", inputKind: "window_capture", collapsed: false } })
AssertTrue(fstWin.localChangeStreak = 0 && fstWin.prevLocalLuma = "", "#4: window_capture never triggers CaptureLocalDesktopLuma")

stBanner := MakeMockState()
fstB := EnsureFreezeState(stBanner)
AssertTrue(ShowSceneFreezeBanner(cfgWinCap, stBanner, "frozen", "CamA", "camera_frozen") && IsObject(fstB.activeGui), "#6: ShowSceneFreezeBanner renders even with all HUDs closed")
oldHwnd := fstB.activeGui.Hwnd
fstB.activeGui.Destroy()
AssertTrue(!WinExist("ahk_id " oldHwnd), "Precondition: Destroyed freeze banner HWND no longer exists")
AssertTrue(ShowSceneFreezeBanner(cfgWinCap, stBanner, "frozen", "CamA", "camera_frozen") && IsObject(fstB.activeGui) && fstB.activeGui.Hwnd != oldHwnd, "#6: ShowSceneFreezeBanner rebuilds if HWND was destroyed externally")
HideSceneFreezeBanner(stBanner)

; 13. NEW-#3: SMPTE/EBU vertical color bars ("Rainbow Screen") & signal corruption detection + zero slide false positives
MakeBgraGridBuffer(w, h, colorFn) {
    buf := Buffer(w * h * 4, 0)
    Loop h {
        y := A_Index - 1
        Loop w {
            x := A_Index - 1
            col := colorFn.Call(x, y, w, h)
            px := ((col.r & 0xFF) << 16) | ((col.g & 0xFF) << 8) | (col.b & 0xFF) | 0xFF000000
            NumPut("UInt", px, buf, ((y * w) + x) * 4)
        }
    }
    return buf
}

MakeSampleLumaWithCorruption(seed, corrObj) {
    l := MakeSampleLuma(seed)
    l.corruption := corrObj
    return l
}

smpteCols := [
    {r: 235, g: 235, b: 235}, ; White
    {r: 235, g: 235, b: 16},  ; Yellow
    {r: 16,  g: 235, b: 235}, ; Cyan
    {r: 16,  g: 235, b: 16},  ; Green
    {r: 235, g: 16,  b: 235}, ; Magenta
    {r: 235, g: 16,  b: 16},  ; Red
    {r: 16,  g: 16,  b: 235}  ; Blue
]
smpteBuf := MakeBgraGridBuffer(160, 90, (x, y, w, h) => smpteCols[Min(7, Max(1, Floor((x * 7) / w) + 1))])
smpteRes := AnalyzeBgraFrameCorruption(smpteBuf.Ptr, 160 * 4, 160, 90)
AssertTrue(smpteRes.detected && smpteRes.reason = "color_bars_detected", "NEW-#3: Canonical 7-bar SMPTE rainbow screen triggers color_bars_detected")

; Colorful PowerPoint slide (white background, header band, short chart bars + text lines) must NOT trigger color_bars_detected
slideChartColors := [
    {r: 220, g: 40, b: 40}, {r: 40, g: 160, b: 40}, {r: 40, g: 90, b: 220}, {r: 230, g: 160, b: 20}, {r: 160, g: 50, b: 200}
]
slideColorFn(x, y, w, h) {
    global slideChartColors
    if (y < 14)
        return {r: 20, g: 45, b: 90} ; header band
    if (x >= 16 && x < 144 && y >= 50 && y < 78) {
        idx := Floor(((x - 16) * 5) / 128) + 1
        return slideChartColors[Min(5, Max(1, idx))]
    }
    if (y >= 24 && y < 30 && Mod(x, 6) < 4)
        return {r: 30, g: 30, b: 35} ; subtitle text pixels
    return {r: 248, g: 250, b: 252} ; clean light slide background
}
slideBuf := MakeBgraGridBuffer(160, 90, slideColorFn)
slideRes := AnalyzeBgraFrameCorruption(slideBuf.Ptr, 160 * 4, 160, 90)
AssertTrue(!slideRes.detected, "NEW-#3: Colorful PowerPoint chart/slide produces zero false positives")

; Magenta/green sync-loss horizontal tearing frame
syncLossBuf := MakeBgraGridBuffer(160, 90, (x, y, w, h) => (Mod(y // 2, 2) = 0) ? {r: 245, g: 10, b: 245} : {r: 10, g: 245, b: 10})
syncLossRes := AnalyzeBgraFrameCorruption(syncLossBuf.Ptr, 160 * 4, 160, 90)
AssertTrue(syncLossRes.detected && syncLossRes.reason = "signal_corrupted", "NEW-#3: Magenta/green sync-loss banding triggers signal_corrupted")

; Debounce + Priority on HDMI static-allowed slide source + recovery auto-clear + all-HUDs-closed alert
cfgCorrupt := { FreezeMonitorEnabled: true, FreezeMonitorMode: "Slides", FreezeCameraThresholdSec: 5, FreezeSlidesThresholdMs: 2500, FreezeStaticAllowedSources: "HDMI Slide Capture", StandbySceneName: "BRB", EnableWS: true, HostUuid: "h1" }
stCorrupt := MakeMockState()
stCorrupt.ShowIndicator := false
stCorrupt.ShowExtraHuds := false
lumaBars := MakeSampleLumaWithCorruption(55, smpteRes)
AssertTrue(EvaluateSceneFreezeSample(cfgCorrupt, stCorrupt, { sourceName: "HDMI Slide Capture", sourceKind: "slides", obsOk: true, obsLuma: lumaBars }, 1000) = "ok", "NEW-#3: 1st color-bar poll debounces cleanly")
AssertTrue(EvaluateSceneFreezeSample(cfgCorrupt, stCorrupt, { sourceName: "HDMI Slide Capture", sourceKind: "slides", obsOk: true, obsLuma: lumaBars }, 2750) = "corrupted" && stCorrupt.sceneFreezeReason = "color_bars_detected", "NEW-#3: 2nd consecutive color-bar poll fires corrupted even on static-allowed HDMI slide source")
AssertTrue(ShowSceneFreezeBanner(cfgCorrupt, stCorrupt, "corrupted", "HDMI Slide Capture", "color_bars_detected"), "NEW-#3: FEED CORRUPTED banner renders with all HUDs closed")
HideSceneFreezeBanner(stCorrupt)

; Recovery to valid slide frame immediately clears corrupted -> ok
lumaValid := MakeSampleLumaWithCorruption(91, slideRes)
AssertTrue(EvaluateSceneFreezeSample(cfgCorrupt, stCorrupt, { sourceName: "HDMI Slide Capture", sourceKind: "slides", obsOk: true, obsLuma: lumaValid }, 4500) = "ok" && stCorrupt.sceneFreezeSource = "", "NEW-#3: Valid frame recovery immediately clears corrupted state to ok")

; Web Remote includes FEED CORRUPTED banner/badge label
AssertTrue(InStr(webHtml, "FEED CORRUPTED"), "NEW-#3: Web Remote UI handles sceneFreezeState corrupted banner and badge")

; ---- #11 (M2.5) Scene/Camera/Smartboard Freeze Detection Accuracy Regressions ----
AssertTrue(ClassifyFreezeSourceKind("dshow_input", "Smartboard Feed", "Lecture") = "slides", "#11: Smartboard dshow_input classifies as slides (zero static-slide false positives)")
AssertTrue(ClassifyFreezeSourceKind("dshow_input", "Projector Mirror", "Main") = "slides", "#11: Projector dshow_input classifies as slides")
AssertTrue(ClassifyFreezeSourceKind("dshow_input", "Whiteboard Capture", "Room A") = "slides", "#11: Whiteboard dshow_input classifies as slides")

; Capture-card compression jitter (MAD ~ 0.6 <= 0.85) MUST NOT defeat real camera freeze detection
MakeJitterLuma(baseSeed, delta) {
    base := MakeSampleLuma(baseSeed)
    sz := base.samples.Size
    buf := Buffer(sz, 0)
    Loop sz {
        v := NumGet(base.samples.Ptr + (A_Index - 1), 0, "UChar")
        nv := (Mod(A_Index, 2) = 0) ? Min(255, v + delta) : v
        NumPut("UChar", nv, buf.Ptr + (A_Index - 1))
    }
    return { samples: buf, count: sz, mean: base.mean, variance: base.variance }
}
stJitter := MakeMockState()
lBase := MakeSampleLuma(40)
lJit := MakeJitterLuma(40, 1) ; MAD ~ 0.50-0.55 (subtle MJPEG noise on frozen capture card)
EvaluateSceneFreezeSample(cfg, stJitter, { sourceName: "SonyCam", sourceKind: "camera", obsOk: true, obsLuma: lBase }, 1000)
EvaluateSceneFreezeSample(cfg, stJitter, { sourceName: "SonyCam", sourceKind: "camera", obsOk: true, obsLuma: lJit }, 4000)
EvaluateSceneFreezeSample(cfg, stJitter, { sourceName: "SonyCam", sourceKind: "camera", obsOk: true, obsLuma: lBase }, 8000)
AssertTrue(stJitter.sceneFreezeState = "frozen" && stJitter.sceneFreezeReason = "camera_frozen", "#11: Real freeze with subtle quantization jitter (MAD<=0.85) still fires frozen")
; Strong motion recovery auto-clears cleanly
EvaluateSceneFreezeSample(cfg, stJitter, { sourceName: "SonyCam", sourceKind: "camera", obsOk: true, obsLuma: MakeSampleLuma(99) }, 9500)
AssertTrue(stJitter.sceneFreezeState = "ok", "#11: Real motion recovery auto-clears frozen state")

; Single remote slide-advance pulse triggers correlation immediately (no 2-pulse gate)
stPulse1 := MakeMockState()
EvaluateSceneFreezeSample(cfgSl, stPulse1, { sourceName: "Smartboard HDMI", sourceKind: "slides", obsOk: true, obsLuma: f1 }, 1000)
RecordRemotePresentationPulse(stPulse1, cfgSl, "smartboard-1", "", true, 2000, 2000)
EvaluateSceneFreezeSample(cfgSl, stPulse1, { sourceName: "Smartboard HDMI", sourceKind: "slides", obsOk: true, obsLuma: f1 }, 2000)
EvaluateSceneFreezeSample(cfgSl, stPulse1, { sourceName: "Smartboard HDMI", sourceKind: "slides", obsOk: true, obsLuma: f1 }, 5000)
AssertTrue(stPulse1.sceneFreezeState = "frozen", "#11: Single remote slide-advance pulse correlates frozen Smartboard HDMI feed")

; Dual-slot PiP: Auto mode returns BOTH camera target AND secondaryTarget slides source; moving webcam never masks frozen Smartboard
AssertTrue(IsObject(selAuto.secondaryTarget) && selAuto.secondaryTarget.name = "SlideScreen", "#11: SelectFreezeTargetFromSceneItems exposes secondaryTarget slides in PiP Auto mode")
stPip := MakeMockState()
EvaluateSecondarySlidesFreezeSample(cfg, stPip, "SlideScreen", f1, false, 1000)
EvaluateSecondarySlidesFreezeSample(cfg, stPip, "SlideScreen", f1, true, 2000)
EvaluateSecondarySlidesFreezeSample(cfg, stPip, "SlideScreen", f1, false, 5000)
AssertTrue(stPip.sceneFreezeState = "frozen" && stPip.sceneFreezeSource = "SlideScreen", "#11: PiP dual-slot detects frozen Smartboard/Slides even while primary webcam is live")
EvaluateSecondarySlidesFreezeSample(cfg, stPip, "SlideScreen", MakeSampleLuma(88), false, 6500)
AssertTrue(stPip.sceneFreezeState = "ok", "#11: PiP dual-slot auto-clears when Smartboard/Slides resumes updating")

; P0-3 regression: HandleObsMessage dispatches FreezeShotSec:<token> to _HandleSceneFreezeObsMessage (never deadlocks ctx.pending!)
stPipDisp := MakeMockState()
fstDisp := EnsureFreezeState(stPipDisp)
fstDisp.crawlCtx := {
    token: "pip42",
    scene: "PiP",
    pending: 1,
    bestTarget: { name: "Cam", kind: "camera", inputKind: "dshow_input", scene: "PiP", collapsed: false, rank: 1 },
    secondaryTarget: { name: "SlideScreen", kind: "slides", inputKind: "monitor_capture", scene: "PiP", collapsed: false, rank: 2 },
    deviceActive: true,
    mediaStoppedUnexpected: false,
    shotOk: false
}
HandleObsMessage(cfg, stPipDisp, "", '{"op":7,"d":{"requestType":"GetSourceScreenshot","requestId":"FreezeShotSec:pip42","requestStatus":{"result":true,"code":100},"responseData":{"imageData":"data:image/png;base64,AA=="}}}')
AssertTrue(fstDisp.crawlCtx.pending == 0 && fstDisp.crawlCtx.HasOwnProp("secShotOk") && fstDisp.crawlCtx.secShotOk, "P0-3: HandleObsMessage routes FreezeShotSec:<token> cleanly without deadlocking PiP pending count")

; P1-3 regression: Multi-remote devices maintain isolated per-device hashes (no cross-device hash ping-pong false stimulus)
stMultiRem := MakeMockState()
fstMR := EnsureFreezeState(stMultiRem)
RecordRemotePresentationPulse(stMultiRem, cfgSl, "remote-A", "AAAA1111", false, 1000, 1000)
RecordRemotePresentationPulse(stMultiRem, cfgSl, "remote-B", "BBBB2222", false, 1500, 1500)
RecordRemotePresentationPulse(stMultiRem, cfgSl, "remote-A", "AAAA1111", false, 4000, 4000)
RecordRemotePresentationPulse(stMultiRem, cfgSl, "remote-B", "BBBB2222", false, 4500, 4500)
AssertTrue(fstMR.lastStimulusTick == 0, "P1-3: Two remotes with static screens do NOT ping-pong lastRemoteHash into false stimuli")
RecordRemotePresentationPulse(stMultiRem, cfgSl, "remote-B", "CCCC3333", false, 7000, 7000)
AssertTrue(fstMR.lastStimulusTick == 7000 && fstMR.lastStimulusType = "remote_hash_pulse", "P1-3: Genuine screen change on remote-B still triggers stimulus immediately")

Gdip.Shutdown()
FileAppend("SUMMARY: PASS=" pass " FAIL=" fail "`n", "*")
ExitApp(fail > 0 ? 1 : 0)
