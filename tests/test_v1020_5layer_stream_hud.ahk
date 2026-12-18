; ==============================================================================
; Test Suite: test_v1020_5layer_stream_hud.ahk
; Description: Milestone M7D-D — 5-Layer Primary HUD, Dedicated Zoom Layer,
;              Live OBS Stream Bitrate + Health Colors & Streaming Click Popover
; ==============================================================================
#Requires AutoHotkey v2.0
#SingleInstance Force

global g_IsTestMode := true
OnError((err, mode) => (FileAppend("RUNTIME ERROR: " err.Message " (" err.File ":" err.Line ")`n", "*"), ExitApp(2)))
#Include "%A_LineFile%\..\..\Lib\GUI_Config.ahk"
#Include "%A_LineFile%\..\..\Lib\OBS_Network.ahk"
#Include "%A_LineFile%\..\..\Lib\HudRenderer.ahk"
#Include "%A_LineFile%\..\..\Lib\HostBridge.ahk"
#Include "%A_LineFile%\..\..\Lib\ControlCenter.ahk"

passed := 0
failed := 0

AssertTrue(cond, label, extra := "") {
    global passed, failed
    if (cond) {
        passed += 1
    } else {
        failed += 1
        try FileAppend("FAIL: " label (extra != "" ? " [" extra "]" : "") "`n", "*")
    }
}

tmpIni := A_Temp "\ps_v1020_5layer_" A_TickCount ".ini"
if FileExist(tmpIni)
    FileDelete(tmpIni)

cfg := Config(tmpIni)
cfg.EnableWS := true
cfg.EnableZoom := true
cfg.ShowExtraHuds := true
cfg.ShowZoomLayerHud := true
cfg.ShowZoomChatHud := true
cfg.ShowZoomRecHud := true
cfg.ShowRow2RecChatHud := true
cfg.ShowRow3StudioSceneHud := true
cfg.ShowStreamHud := true
cfg.ShowText := true

st := OverlayState(cfg)
st.hudCfg := cfg
InitHUD(cfg, st, false)

; 1. Verify all 5 layers stack bottom -> top gaplessly
pos := ComputeHudLayout(st, 900, 600, cfg)
AssertTrue(pos.micY == 600, "Layer 1 MicGui at anchor Y")
AssertTrue(pos.chatY == pos.zoomRecY && pos.chatY == pos.micY - st.zoomRowHeight - st.hudGap, "Layer 2 Chat+ZoomRec stacked above MicGui")
AssertTrue(pos.chatX + pos.chatW + st.hudGap == pos.zoomRecX && pos.chatW + st.hudGap + pos.zoomRecW == pos.micW, "Layer 2 Chat+ZoomRec spans exact baseWidth")
AssertTrue(pos.recY == pos.vcamY && pos.recY == pos.chatY - st.recHeight - st.hudGap, "Layer 3 OBS Rec+VCam stacked above Zoom layer")
AssertTrue(pos.recX + pos.recW + st.hudGap == pos.vcamX && pos.recW + st.hudGap + pos.vcamW == pos.micW, "Layer 3 OBS Rec+VCam spans exact baseWidth")
AssertTrue(pos.studioY == pos.sceneY && pos.studioY == pos.recY - st.row3Height - st.hudGap, "Layer 4 Studio+Scene stacked above OBS Rec+VCam")
AssertTrue(pos.streamY == pos.bitrateY && pos.streamY == pos.studioY - st.row4Height - st.hudGap, "Layer 5 Stream+Bitrate stacked at topmost tier")
AssertTrue(pos.streamX + pos.streamW + st.hudGap == pos.bitrateX && pos.streamW + st.hudGap + pos.bitrateW == pos.micW, "Layer 5 Stream+Bitrate spans exact baseWidth")

; 2. Verify AnchorFromHwnd recovers (900, 600) from EVERY pill across all 5 layers
for _, pill in [
    { name: "ChatGui", hwnd: st.ChatGui.Hwnd, x: pos.chatX, y: pos.chatY },
    { name: "ZoomRecGui", hwnd: st.ZoomRecGui.Hwnd, x: pos.zoomRecX, y: pos.zoomRecY },
    { name: "RecGui", hwnd: st.RecGui.Hwnd, x: pos.recX, y: pos.recY },
    { name: "VCamGui", hwnd: st.VCamGui.Hwnd, x: pos.vcamX, y: pos.vcamY },
    { name: "StudioGui", hwnd: st.StudioGui.Hwnd, x: pos.studioX, y: pos.studioY },
    { name: "SceneGui", hwnd: st.SceneGui.Hwnd, x: pos.sceneX, y: pos.sceneY },
    { name: "StreamGui", hwnd: st.StreamGui.Hwnd, x: pos.streamX, y: pos.streamY },
    { name: "BitrateGui", hwnd: st.BitrateGui.Hwnd, x: pos.bitrateX, y: pos.bitrateY }
] {
    back := AnchorFromHwnd(st, pill.hwnd, pill.x, pill.y)
    AssertTrue(back.x == 900 && back.y == 600, "AnchorFromHwnd from " pill.name " recovers exact anchor", "got " back.x "," back.y)
}

; 3. Verify single-pill centering/full-width when only Chat OR only ZoomRec is enabled
cfg.ShowZoomRecHud := false
st.ComputeDimensions(cfg)
posChatOnly := ComputeHudLayout(st, 900, 600, cfg)
AssertTrue(posChatOnly.chatW == st.baseWidth && posChatOnly.zoomRecW == 0, "Single Zoom Chat pill spans full baseWidth cleanly")
cfg.ShowZoomRecHud := true
cfg.ShowZoomChatHud := false
st.ComputeDimensions(cfg)
posZRecOnly := ComputeHudLayout(st, 900, 600, cfg)
backZOnly := AnchorFromHwnd(st, st.ZoomRecGui.Hwnd, posZRecOnly.zoomRecX, posZRecOnly.zoomRecY)
AssertTrue(posZRecOnly.zoomRecW == st.baseWidth && backZOnly.x == 900 && backZOnly.y == 600, "Single ZoomRec pill spans full baseWidth and AnchorFromHwnd works")
cfg.ShowZoomChatHud := true
st.ComputeDimensions(cfg)

; 4. Verify live Bitrate & Stream Health calculation + HostBridge serialization
st.obsConnected := true
SyncStreamState(cfg, st, 1, 0.05, 0, false, 1000000, 2000, 120, 1000)
SyncStreamState(cfg, st, 1, 0.08, 0, false, 1750000, 3000, 180, 2000) ; +750,000 bytes in 1000ms = 6,000 kbps
AssertTrue(Round(st.streamBitrateKbps) == 6000 && st.streamHealthState = "healthy", "Bitrate healthy ~6000 kbps calculated from bytes delta", "kbps=" st.streamBitrateKbps " state=" st.streamHealthState)

SyncStreamState(cfg, st, 1, 0.50, 2, false, 2250000, 4000, 240, 3000)
AssertTrue(st.streamHealthState = "degraded", "Moderate congestion (0.50) sets degraded state")

SyncStreamState(cfg, st, 2, 0.85, 20, true, 2250000, 5000, 300, 4000)
AssertTrue(st.streamHealthState = "critical" && st.streamState == 2, "Reconnecting / high congestion (0.85) sets critical state")

hb := HostCompanionBridge()
hb.cfg := cfg
hb.state := st
hbJson := hb._BuildMuteStateJson()
AssertTrue(InStr(hbJson, '"streamBitrateKbps":') && InStr(hbJson, '"streamHealthState":"critical"') && InStr(hbJson, '"streamTotalFrames":300'), "HostBridge telemetry includes streamBitrateKbps, streamTotalFrames, streamHealthState")

; 5. Verify Clickable Streaming Details Popover (toggle, capture exclusion, live update, dismiss)
st._allowTestPopover := true
HandleHudPillClick(cfg, st, st.StreamGui.Hwnd)
popHwnd := IsObject(st._streamPopoverGui) ? st._streamPopoverGui.Hwnd : 0
AssertTrue(popHwnd != 0 && WinExist("ahk_id " popHwnd), "Clicking StreamGui opens streaming details popover")
aff := 0
DllCall("user32\GetWindowDisplayAffinity", "Ptr", popHwnd, "UInt*", &aff)
AssertTrue(aff == 0x11 || (WinGetExStyle("ahk_id " popHwnd) & 0x08000000) != 0, "Popover enforces WDA_EXCLUDEFROMCAPTURE and WS_EX_NOACTIVATE")
SyncStreamState(cfg, st, 1, 0.12, 5, false, 3000000, 6000, 360, 5000)
AssertTrue(InStr(st._streamPopoverRefs.lblBitrate.Value, "kbps") && InStr(st._streamPopoverRefs.lblSkip.Value, "5 / 360"), "UpdateStreamDetailsPopover refreshes live telemetry labels")
st._streamPopoverRefs.lblSkip.GetPos(&sx, &sy, &sw, &sh)
st._streamPopoverGui.GetClientPos(, , &cw, &ch)
AssertTrue((sx + sw) <= cw && (sy + sh) <= ch, "Stream details popover bottom/right label fits without clipping (P1-05)")
HandleHudPillClick(cfg, st, st.BitrateGui.Hwnd)
AssertTrue(!IsObject(st._streamPopoverGui) && !WinExist("ahk_id " popHwnd), "Second click on BitrateGui closes popover cleanly")

; 6. F-06: Primary HUD pill windows carry WS_EX_NOACTIVATE (+E0x08000000)
prevDhwF06 := DetectHiddenWindows(true)
AssertTrue((WinGetExStyle("ahk_id " st.MicGui.Hwnd) & 0x08000000) != 0, "F-06: Primary MicGui has WS_EX_NOACTIVATE")
AssertTrue((WinGetExStyle("ahk_id " st.SceneGui.Hwnd) & 0x08000000) != 0, "F-06: Primary SceneGui has WS_EX_NOACTIVATE")
DetectHiddenWindows(prevDhwF06)

; 7. F-08: ComputeMagneticSnap resolves monitor via full MonitorGet bounds (including taskbar strip)
fakeWork := { left: 1920, top: 0, right: 3840, bottom: 1032 }
snapTaskbar := ComputeMagneticSnap(1934, 982, 120, 44, 0, 14, "", fakeWork)
AssertTrue(snapTaskbar.x == 1930 && snapTaskbar.y == 978, "F-08: Snap clamps against Monitor 2 workArea using SCREEN_MIN_PAD=10", "got " snapTaskbar.x "," snapTaskbar.y)

; 8. #2: Fresh installs default extra HUDs OFF; SchemaVersion 2->3 preserves existing users; opt-in & DisableAllExtraHuds
freshIni := A_Temp "\ps_v1030_fresh_" A_TickCount ".ini"
try FileDelete(freshIni)
cfgFresh := Config(freshIni)
AssertTrue(cfgFresh.ShowIndicator == true && !cfgFresh.ShowExtraHuds && !cfgFresh.ShowZoomLayerHud && !cfgFresh.ShowRow2RecChatHud && !cfgFresh.ShowRow3StudioSceneHud && !cfgFresh.ShowStreamHud,
    "#2: Fresh install enables only ShowIndicator and defaults all extra HUDs OFF")
try FileDelete(freshIni)
try FileDelete(freshIni ".bak")

legacyIni := A_Temp "\ps_v1030_legacy_" A_TickCount ".ini"
try FileDelete(legacyIni)
IniWrite("2", legacyIni, "ConfigMeta", "SchemaVersion")
IniWrite("0", legacyIni, "Settings", "ShowText")
IniWrite("0", legacyIni, "Settings", "ShowStreamHud")
cfgLegacy := Config(legacyIni)
AssertTrue(cfgLegacy.ShowExtraHuds && cfgLegacy.ShowRow2RecChatHud && cfgLegacy.ShowRow3StudioSceneHud && cfgLegacy.ShowZoomLayerHud && !cfgLegacy.ShowStreamHud,
    "#2: SchemaVersion 2->3 migration preserves existing implicit ON extra HUDs while keeping explicit ShowStreamHud=0")
try FileDelete(legacyIni)
try FileDelete(legacyIni ".bak")

cfgFresh.ShowExtraHuds := false
cfgFresh.ShowRow2RecChatHud := false
ToggleHudOptionAndRebuild(cfgFresh, st, "ShowRow2RecChatHud", "Settings", (*)=>0, (*)=>0)
AssertTrue(cfgFresh.ShowRow2RecChatHud && cfgFresh.ShowExtraHuds, "#2: Enabling individual extra row auto-enables ShowExtraHuds")

cfgFresh.ShowZoomLayerHud := true
cfgFresh.ShowRow3StudioSceneHud := true
cfgFresh.ShowStreamHud := true
cfgFresh.ShowSecondaryMicHud := true
DisableAllExtraHuds(cfgFresh, st)
AssertTrue(cfgFresh.ShowIndicator && !cfgFresh.ShowExtraHuds && !cfgFresh.ShowZoomLayerHud && !cfgFresh.ShowRow2RecChatHud && !cfgFresh.ShowRow3StudioSceneHud && !cfgFresh.ShowStreamHud && !cfgFresh.ShowSecondaryMicHud,
    "#2: DisableAllExtraHuds turns off all extra layers while preserving ShowIndicator")

; #7 Live Bitrate OBS parity, 1000ms cadence, fast step convergence & uneven-flush zero-dip guard
AssertTrue(UIConstants.STREAM_POLL_INTERVAL_MS == 1000, "#7: STREAM_POLL_INTERVAL_MS is 1000ms for OBS-parity live cadence")
SyncStreamState(cfg, st, 0, 0.0, 0, false, 0, 0, 0, 10000)
SyncStreamState(cfg, st, 1, 0.0, 0, false, 0, 1000, 60, 11000)
; 750,000 bytes / 1000 ms == 6,000.0 decimal kbps
SyncStreamState(cfg, st, 1, 0.0, 0, false, 750000, 2000, 120, 12000)
AssertTrue(Abs(st.streamBitrateKbps - 6000.0) < 1.0, "#7: Exact OBS decimal kbps (got " Round(st.streamBitrateKbps, 1) ")")
; Uneven RTMP flush: 0 delta bytes on tick 3, then 1,500,000 bytes on tick 4 -> sliding window keeps 3000->6000 without bogus 0 kbps critical red!
SyncStreamState(cfg, st, 1, 0.0, 0, false, 750000, 3000, 180, 13000)
AssertTrue(st.streamBitrateKbps > 2000.0 && st.streamHealthState == "healthy", "#7: Single uneven flush tick avoids 0 kbps drop & false critical red (kbps=" Round(st.streamBitrateKbps, 1) ", health=" st.streamHealthState ")")
; Fast step change to 2000 kbps (250,000 B/s): converges within 2 ticks (~2s), no 12s EMA drag!
SyncStreamState(cfg, st, 1, 0.0, 0, false, 1000000, 4000, 240, 14000)
SyncStreamState(cfg, st, 1, 0.0, 0, false, 1250000, 5000, 300, 15000)
SyncStreamState(cfg, st, 1, 0.0, 0, false, 1500000, 6000, 360, 16000)
AssertTrue(Abs(st.streamBitrateKbps - 2000.0) < 50.0, "#7: Fast convergence to 2,000 kbps within 2s window (got " Round(st.streamBitrateKbps, 1) ")")
; True sustained 0 kbps stall across >=2 ticks triggers critical
SyncStreamState(cfg, st, 1, 0.0, 0, false, 1500000, 7000, 420, 17000)
SyncStreamState(cfg, st, 1, 0.0, 0, false, 1500000, 8000, 480, 18000)
SyncStreamState(cfg, st, 1, 0.0, 0, false, 1500000, 9000, 540, 19000)
AssertTrue(st.streamBitrateKbps == 0.0 && st.streamHealthState == "critical", "#7: Sustained 0 kbps stall trips critical cleanly (kbps=" st.streamBitrateKbps ", health=" st.streamHealthState ")")
SyncStreamState(cfg, st, 0, 0.0, 0, false, 0, 0, 0, 20000)

st.StopAllTimers()
for _, g in GetHudGuiList(st, true)
    try g.Destroy()
try FileDelete(tmpIni)

FileAppend("PASS=" passed " FAIL=" failed "`n", "*")
ExitApp(failed > 0 ? 1 : 0)
