#Requires AutoHotkey v2.0
#SingleInstance Force

global g_IsTestMode := true
OnError((err, mode) => (FileAppend("RUNTIME ERROR: " err.Message " (" err.File ":" err.Line ")`n", "*"), ExitApp(2)))
global g_TestPass := 0
global g_TestFail := 0
global g_TestErrors := []

#Include ..\Lib\Gdip.ahk
#Include ..\Lib\OBS_Network.ahk
#Include ..\Lib\GUI_Config.ahk
#Include ..\Lib\HudRenderer.ahk
#Include ..\Lib\HostBridge.ahk
#Include ..\Lib\ControlCenter.ahk

class _MockWs {
    sent := []
    sendText(payload) {
        this.sent.Push(payload)
    }
}

AssertTrue(cond, label) {
    global g_TestPass, g_TestFail, g_TestErrors
    if (cond) {
        g_TestPass += 1
    } else {
        g_TestFail += 1
        g_TestErrors.Push("FAIL: " label)
    }
}

AssertEq(actual, expected, label) {
    AssertTrue(actual == expected, label " (expected=" expected ", actual=" actual ")")
}

Gdip.Startup()
tmpIni := A_Temp "\presentersync_test_v1040_m4_" A_TickCount ".ini"
if FileExist(tmpIni)
    try FileDelete(tmpIni)

cfg := Config(tmpIni)
cfg.Load()
cfg.EnableWS := true
state := OverlayState(cfg)
state.hudCfg := cfg
ws := _MockWs()
state.obsWs := ws
state.obsConnected := true

; 1. M4.1 Guardrail 1: Studio Mode OFF -> refuses cleanly, never resets Program
state.studioModeActive := false
state.currentSceneName := "Live Program"
state.previewSceneName := "Staged Preview"
AssertEq(ExecuteHostResetStagedScene(cfg, state), false, "Refuses staged reset when Studio Mode is OFF")
AssertEq(state.lastStagedResetFailReason, "studio_mode_off", "Fail reason is studio_mode_off")
AssertEq(ws.sent.Length, 0, "Zero OBS requests sent when Studio Mode is OFF")

; 2. M4.1 Guardrail 1b: Preview == Program -> refuses cleanly
state.studioModeActive := true
state.currentSceneName := "Live Program"
state.previewSceneName := "Live Program"
AssertEq(ExecuteHostResetStagedScene(cfg, state), false, "Refuses staged reset when Preview equals Program")
AssertEq(state.lastStagedResetFailReason, "preview_matches_program", "Fail reason is preview_matches_program")
AssertEq(ws.sent.Length, 0, "Zero OBS requests sent when Preview == Program")

; 3. M4.1 Guardrail 2: Studio Mode ON & Preview != Program -> crawls Program first & skips shared live source
state.studioModeActive := true
state.currentSceneName := "Live Program"
state.previewSceneName := "Staged Preview"
okStart := ExecuteHostResetStagedScene(cfg, state)
AssertEq(okStart, true, "Starts staged reset when Studio Mode ON and Preview != Program")
AssertEq(ws.sent.Length, 1, "Initial request crawls live Program first")
AssertTrue(InStr(ws.sent[1], "ResetProgCrawl:") > 0 && InStr(ws.sent[1], '"sceneName":"Live Program"') > 0, "First crawl targets Live Program")

tok := state._sceneResetCtx.token
progResp := '{"op":7,"d":{"requestType":"GetSceneItemList","requestId":"ResetProgCrawl:' tok ':0:Live Program","requestStatus":{"result":true},"responseData":{"sceneItems":[{"sceneItemId":10,"sceneItemEnabled":true,"sourceName":"Shared Cam","sourceType":"OBS_SOURCE_TYPE_INPUT","inputKind":"dshow_input","isGroup":false},{"sceneItemId":11,"sceneItemEnabled":false,"sourceName":"Hidden On Prog","sourceType":"OBS_SOURCE_TYPE_INPUT","inputKind":"browser_source","isGroup":false}]}}}'
_HandleObsSceneResetMessage(cfg, state, "ResetProgCrawl:" tok ":0:Live Program", progResp)
AssertTrue(state._sceneResetCtx.protectedLiveSources.Has("shared cam"), "Enabled live Program source 'shared cam' added to protectedLiveSources")
AssertTrue(!state._sceneResetCtx.protectedLiveSources.Has("hidden on prog"), "Disabled Program source is NOT falsely protected")
AssertEq(ws.sent.Length, 2, "Second request crawls Staged Preview after Program crawl finishes")
AssertTrue(InStr(ws.sent[2], "ResetSceneCrawl:") > 0 && InStr(ws.sent[2], '"sceneName":"Staged Preview"') > 0, "Second crawl targets Staged Preview")

prevResp := '{"op":7,"d":{"requestType":"GetSceneItemList","requestId":"ResetSceneCrawl:' tok ':0:Staged Preview","requestStatus":{"result":true},"responseData":{"sceneItems":[{"sceneItemId":20,"sceneItemEnabled":true,"sourceName":"Shared Cam","sourceType":"OBS_SOURCE_TYPE_INPUT","inputKind":"dshow_input","isGroup":false},{"sceneItemId":21,"sceneItemEnabled":true,"sourceName":"Staged Deck Browser","sourceType":"OBS_SOURCE_TYPE_INPUT","inputKind":"browser_source","isGroup":false}]}}}'
_HandleObsSceneResetMessage(cfg, state, "ResetSceneCrawl:" tok ":0:Staged Preview", prevResp)
AssertEq(ws.sent.Length, 3, "Only Staged Deck Browser was reset (Shared Cam was skipped!)")
AssertTrue(InStr(ws.sent[3], "Staged Deck Browser") > 0 && InStr(ws.sent[3], "refreshnocache") > 0, "Reset command targeted Staged Deck Browser")
AssertTrue(InStr(ws.sent[3], "Shared Cam") == 0, "Shared Cam on live Program was NEVER touched")

; 4. RBAC & opt-in defaults
AssertEq(HostCompanionBridge.HasPermissionForCmd("Director", "reset_staged_scene"), true, "RBAC allows reset_staged_scene for Director")
AssertEq(HostCompanionBridge.HasPermissionForCmd("Presenter", "reset_staged_scene"), true, "RBAC allows reset_staged_scene for Presenter")
AssertEq(HostCompanionBridge.HasPermissionForCmd("Tally-Only", "reset_staged_scene"), false, "RBAC denies reset_staged_scene for Tally-Only")
sceneAllowed := GetAllowedPillGestureActions("scene")
hasStaged := false
for _, a in sceneAllowed {
    if (a = "ResetStagedScene")
        hasStaged := true
}
AssertEq(hasStaged, true, "ResetStagedScene is available in Scene pill allowed actions")
defs := GetDefaultPillGestures("primary")
AssertEq(defs["SceneVeryLongPressAction"], "ResetActiveScene", "Default Scene Very-Long-Press remains ResetActiveScene (ResetStagedScene is opt-in)")

; 5. M4.2 Unified 10-Pill Primary & 2-Pill Remote Declarative Gesture Registry
primSpecs := GetAllPillGestureSpecs("primary")
remSpecs := GetAllPillGestureSpecs("remote")
AssertEq(primSpecs.Length, 10, "Primary registry exposes all 10 HUD pills")
AssertEq(remSpecs.Length, 2, "Windows Remote registry exposes lean 2 pills (Mute + Scene, NO Freeze pill)")
AssertEq(remSpecs[1].key, "mic", "Remote spec 1 is mic")
AssertEq(remSpecs[2].key, "scene", "Remote spec 2 is scene")

; Verify Stream pill preserves Single Tap = ToggleStreamPopover and Double = Off (0ms bypass!)
strmMap := ResolvePillGestureMapping(cfg, "stream", "primary")
AssertEq(strmMap.single, "ToggleStreamPopover", "Stream pill defaults Single Tap to ToggleStreamPopover")
AssertEq(strmMap.double, "Off", "Stream pill defaults Double Tap to Off for 0ms popover latency")
brMap := ResolvePillGestureMapping(cfg, "bitrate", "primary")
AssertEq(brMap.single, "ToggleStreamPopover", "Bitrate pill defaults Single Tap to ToggleStreamPopover")

; Verify Studio & Freeze pills guard destructive/mode changes behind 0.6s Long Press
stuMap := ResolvePillGestureMapping(cfg, "studio", "primary")
AssertEq(stuMap.single, "Off", "Studio pill Single Tap defaults Off")
AssertEq(stuMap.long, "ToggleStudioMode", "Studio pill Long Press defaults ToggleStudioMode")
frzMap := ResolvePillGestureMapping(cfg, "freeze", "primary")
AssertEq(frzMap.single, "Off", "Freeze pill Single Tap defaults Off")
AssertEq(frzMap.long, "ToggleFreezeFilter", "Freeze pill Long Press defaults ToggleFreezeFilter")

; Verify ZoomRec reliable-only hooks
zrAllowed := GetAllowedPillGestureActions("zoomrec")
AssertTrue(zrAllowed.Length == 5, "ZoomRec exposes 5 reliable actions (Off, FocusConfApp, ToggleConfRec, PauseConfRec, OpenQuickMenu)")

; Verify primary gesture dispatch for ToggleStudioMode & ToggleVCam
ws.sent := []
state.studioModeActive := false
AssertEq(ExecutePrimaryPillGestureAction(cfg, state, "studio", "ToggleStudioMode"), true, "ExecutePrimaryPillGestureAction dispatches ToggleStudioMode")
AssertTrue(ws.sent.Length == 1 && InStr(ws.sent[1], "SetStudioModeEnabled") > 0, "ToggleStudioMode sends SetStudioModeEnabled")
ws.sent := []
AssertEq(ExecutePrimaryPillGestureAction(cfg, state, "vcam", "ToggleVCam"), true, "ExecutePrimaryPillGestureAction dispatches ToggleVCam")
AssertTrue(ws.sent.Length == 1 && InStr(ws.sent[1], "ToggleVirtualCam") > 0, "ToggleVCam sends ToggleVirtualCam")

; Verify Compact Indicator-Selector Settings UI creates cleanly for both Primary & Remote
dlgPrim := ShowHudGestureSettingsUI(cfg, state, "primary")
AssertTrue(IsObject(dlgPrim) && dlgPrim.Hwnd != 0, "ShowHudGestureSettingsUI('primary') constructs cleanly")
try dlgPrim.Destroy()
dlgRem := ShowHudGestureSettingsUI(cfg, state, "remote")
AssertTrue(IsObject(dlgRem) && dlgRem.Hwnd != 0, "ShowHudGestureSettingsUI('remote') constructs cleanly")
try dlgRem.Destroy()

; P0-4 regression: custom gestures across ALL 7 new primary pills MUST persist across Config reload (never clobbered by "scene" normalization)
cfg.Write("Gestures", "ChatSingleTapAction", "ClearUnreadChat")
cfg.Write("Gestures", "ZoomRecLongPressAction", "ToggleConfRec")
cfg.Write("Gestures", "VCamDoubleTapAction", "StopVCam")
cfg.Write("Gestures", "StudioVeryLongPressAction", "DisableStudioMode")
cfg.Write("Gestures", "FreezeSingleTapAction", "EnableFreezeFilter")
cfg.Write("Gestures", "FreezeLongPressAction", "DisableFreezeFilter")
cfg.Write("Gestures", "StreamLongPressAction", "StartStream")
cfg.Write("Gestures", "BitrateDoubleTapAction", "ToggleStreamPopover")
cfgReload := Config(tmpIni)
AssertEq(cfgReload.ChatSingleTapAction, "ClearUnreadChat", "P0-4: Chat custom gesture persists across Config reload")
AssertEq(cfgReload.ZoomRecLongPressAction, "ToggleConfRec", "P0-4: ZoomRec custom gesture persists across Config reload")
AssertEq(cfgReload.VCamDoubleTapAction, "StopVCam", "P0-4: VCam custom gesture persists across Config reload")
AssertEq(cfgReload.StudioVeryLongPressAction, "DisableStudioMode", "P0-4: Studio custom gesture persists across Config reload")
AssertEq(cfgReload.FreezeSingleTapAction, "EnableFreezeFilter", "P0-4: Freeze SingleTap custom gesture persists across Config reload")
AssertEq(cfgReload.FreezeLongPressAction, "DisableFreezeFilter", "P0-4: Freeze LongPress custom gesture persists across Config reload")
AssertEq(cfgReload.StreamLongPressAction, "StartStream", "P0-4: Stream LongPress custom gesture persists across Config reload")
AssertEq(cfgReload.BitrateDoubleTapAction, "ToggleStreamPopover", "P0-4: Bitrate DoubleTap custom gesture persists across Config reload")
; Verify GetProfileFieldSpecs includes all 10 primary pills' gestures
pfSpecs := cfgReload.GetProfileFieldSpecs()
hasFreezeSpec := false, hasStreamSpec := false
for _, pfs in pfSpecs {
    if (pfs.key = "FreezeLongPressAction")
        hasFreezeSpec := true
    if (pfs.key = "StreamLongPressAction")
        hasStreamSpec := true
}
AssertTrue(hasFreezeSpec && hasStreamSpec, "P0-4: Profile snapshot specs include new unified gesture fields")
Theme.Shutdown()

if FileExist(tmpIni)
    try FileDelete(tmpIni)

summary := Format("PASS={} FAIL={}", g_TestPass, g_TestFail)
if (g_TestFail > 0) {
    for _, err in g_TestErrors
        summary .= "`n" err
}
FileAppend(summary "`n", "*")
ExitApp(g_TestFail > 0 ? 1 : 0)
