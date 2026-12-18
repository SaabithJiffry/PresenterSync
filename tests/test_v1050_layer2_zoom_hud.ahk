; ==============================================================================
; Test Suite: test_v1050_layer2_zoom_hud.ahk
; Description: Verifies v10.5.0 M1.1 (#12) Windows Primary Layer 2 (Zoom Chat +
;              Zoom Recording) visibility, auto-EnableZoom sync, Text (168px) &
;              Icon-Only (80px) flush geometry, single-pill modes, AnchorFromHwnd,
;              and DisableAllExtraHuds.
; ==============================================================================
#Requires AutoHotkey v2.0
#SingleInstance Force
SetTimer(() => ExitApp(124), -45000)
OnError((err, mode) => (FileAppend("RUNTIME ERROR: " err.Message " (" err.File ":" err.Line ")`n", "*"), ExitApp(2)))

global g_IsTestMode := true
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

tmpIni := A_Temp "\ps_v1050_layer2_" A_TickCount ".ini"
try FileDelete(tmpIni)

cfg := Config(tmpIni)
cfg.ShowText := true
st := OverlayState(cfg)
st.hudCfg := cfg
InitHUD(cfg, st, false)
UpdateHudVisibility(cfg, st)

; 1. Fresh install: Layer 2 OFF -> hidden
t0 := GetHudTierFlags(cfg)
AssertTrue(!t0.rowZoom, "Layer 2 OFF on fresh install")
AssertTrue(!DllCall("IsWindowVisible", "Ptr", st.ChatGui.Hwnd) && !DllCall("IsWindowVisible", "Ptr", st.ZoomRecGui.Hwnd),
    "ChatGui and ZoomRecGui hidden when Layer 2 OFF")

; 2. Toggling ShowZoomLayerHud ON while EnableZoom=false auto-enables EnableZoom & shows both flush (168px Text)
AssertTrue(!cfg.EnableZoom, "EnableZoom starts false on fresh install")
ToggleHudOptionAndRebuild(cfg, st, "ShowZoomLayerHud", "Settings", RefreshHudAppearance, (*)=>0)
tBoth := GetHudTierFlags(cfg)
AssertTrue(cfg.ShowZoomLayerHud && cfg.ShowExtraHuds && cfg.EnableZoom,
    "ToggleHudOptionAndRebuild(ShowZoomLayerHud) enables ShowZoomLayerHud, ShowExtraHuds, and EnableZoom")
AssertTrue(tBoth.rowZoom, "GetHudTierFlags.rowZoom is true")
posTxt := ComputeHudLayout(st, 900, 600, cfg)
AssertTrue(posTxt.chatW == 71 && posTxt.zoomRecW == 91 && (posTxt.chatW + st.hudGap + posTxt.zoomRecW == 168),
    "Text Mode (168px) exact flush: [CHAT 71px] + 6px + [Z-REC 91px] = 168px",
    "chatW=" posTxt.chatW " zoomRecW=" posTxt.zoomRecW " gap=" st.hudGap)
AssertTrue(DllCall("IsWindowVisible", "Ptr", st.ChatGui.Hwnd) && DllCall("IsWindowVisible", "Ptr", st.ZoomRecGui.Hwnd),
    "Both ChatGui and ZoomRecGui visible when Layer 2 toggled ON")

; 3. Disabling EnableZoom separately STILL keeps Layer 2 visible in standby
cfg.EnableZoom := false
tStandby := GetHudTierFlags(cfg)
AssertTrue(tStandby.rowZoom, "Layer 2 remains visible in standby even if EnableZoom is separately turned OFF")

; 4. Icon-Only Mode (80px flush)
cfg.ShowText := false
st.ComputeDimensions(cfg)
posIcon := ComputeHudLayout(st, 900, 600, cfg)
AssertTrue(posIcon.chatW + st.hudGap + posIcon.zoomRecW == 80 && posIcon.chatW > 0 && posIcon.zoomRecW > 0,
    "Icon-Only Mode (80px) exact flush for Layer 2",
    "chatW=" posIcon.chatW " zoomRecW=" posIcon.zoomRecW " gap=" st.hudGap)

; 5. Chat ON only -> full width (both 80px Icon-Only and 168px Text) & ZoomRec hidden
cfg.ShowText := true
cfg.ShowZoomChatHud := true
cfg.ShowZoomRecHud := false
RefreshHudAppearance(cfg, st)
posChatOnly := ComputeHudLayout(st, 900, 600, cfg)
AssertTrue(posChatOnly.chatW == 168 && posChatOnly.zoomRecW == 0, "Chat ON only spans 168px flush in Text Mode")
AssertTrue(DllCall("IsWindowVisible", "Ptr", st.ChatGui.Hwnd) && !DllCall("IsWindowVisible", "Ptr", st.ZoomRecGui.Hwnd),
    "ChatGui visible and ZoomRecGui hidden when Chat ON only")
backChat := AnchorFromHwnd(st, st.ChatGui.Hwnd, posChatOnly.chatX, posChatOnly.chatY)
AssertTrue(backChat.x == 900 && backChat.y == 600, "AnchorFromHwnd recovers anchor from Chat-only pill")

; 6. Zoom Rec ON only -> full width & Chat hidden
cfg.ShowZoomChatHud := false
cfg.ShowZoomRecHud := true
RefreshHudAppearance(cfg, st)
posRecOnly := ComputeHudLayout(st, 900, 600, cfg)
AssertTrue(posRecOnly.chatW == 0 && posRecOnly.zoomRecW == 168, "ZoomRec ON only spans 168px flush in Text Mode")
AssertTrue(!DllCall("IsWindowVisible", "Ptr", st.ChatGui.Hwnd) && DllCall("IsWindowVisible", "Ptr", st.ZoomRecGui.Hwnd),
    "ZoomRecGui visible and ChatGui hidden when ZoomRec ON only")
backRec := AnchorFromHwnd(st, st.ZoomRecGui.Hwnd, posRecOnly.zoomRecX, posRecOnly.zoomRecY)
AssertTrue(backRec.x == 900 && backRec.y == 600, "AnchorFromHwnd recovers anchor from ZoomRec-only pill")

; 7. DisableAllExtraHuds hides Layer 2 cleanly while leaving EnableZoom untouched
cfg.EnableZoom := true
DisableAllExtraHuds(cfg, st)
AssertTrue(!GetHudTierFlags(cfg).rowZoom && !cfg.ShowZoomLayerHud && cfg.EnableZoom,
    "DisableAllExtraHuds hides Layer 2 cleanly and leaves EnableZoom untouched")
AssertTrue(!DllCall("IsWindowVisible", "Ptr", st.ChatGui.Hwnd) && !DllCall("IsWindowVisible", "Ptr", st.ZoomRecGui.Hwnd),
    "Both Layer 2 GUIs hidden after DisableAllExtraHuds")

; 8. ControlCenter ApplyControlCenterSettings turning Layer 2 ON auto-enables EnableZoom even if EnableZoom=0 in payload
cfg.EnableZoom := false
cfg.ShowZoomLayerHud := false
cfg.ShowZoomChatHud := false
cfg.ShowZoomRecHud := false
ApplyControlCenterSettings(cfg, st, { EnableZoom: 0, ShowExtraHuds: 1, ShowZoomLayerHud: 1, ShowZoomChatHud: 1, ShowZoomRecHud: 0 }, false)
AssertTrue(cfg.ShowZoomLayerHud && cfg.ShowZoomChatHud && !cfg.ShowZoomRecHud && cfg.EnableZoom,
    "ApplyControlCenterSettings turning Layer 2 ON auto-enables EnableZoom and respects sub-pill selection")

; Cleanup
try FileDelete(tmpIni)
try FileDelete(tmpIni ".bak")
FileAppend("PASS=" passed " FAIL=" failed "`n", "*")
ExitApp(failed > 0 ? 1 : 0)
