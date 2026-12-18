#Requires AutoHotkey v2.0
#SingleInstance Force

global g_IsTestMode := true
OnError((err, mode) => (FileAppend("RUNTIME ERROR: " err.Message " (" err.File ":" err.Line ")`n", "*"), ExitApp(2)))
global g_TestPass := 0
global g_TestFail := 0
global g_TestErrors := []

#Include ..\Lib\SceneFreezeMonitor.ahk
#Include ..\Lib\Gdip.ahk
#Include ..\Lib\OBS_Network.ahk
#Include ..\Lib\GUI_Config.ahk
#Include ..\Lib\HudRenderer.ahk
#Include ..\Lib\HostBridge.ahk
#Include ..\Lib\WebRemoteUI.ahk

class _MockObsWs {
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

MakeLuma(baseVal, spread := 25) {
    buf := Buffer(16, 0)
    loop 16
        NumPut("UChar", baseVal + Mod(A_Index * 7, spread), buf, A_Index - 1)
    return { samples: buf, variance: 80.0, mean: Float(baseVal + 10) }
}

Gdip.Startup()

tmpIni := A_Temp "\presentersync_test_v1040_freeze_" A_TickCount ".ini"
if FileExist(tmpIni)
    try FileDelete(tmpIni)

cfg := Config(tmpIni)
cfg.Load()
state := OverlayState(cfg)
state.hudCfg := cfg

; 1. Fresh-install default & DisableAllExtraHuds
AssertEq(cfg.ShowFreezeHud, false, "Fresh install ShowFreezeHud defaults to false")
AssertEq(cfg.FreezeFilterHotkey, "", "Fresh install FreezeFilterHotkey defaults to empty")
tiersFresh := GetHudTierFlags(cfg)
AssertEq(tiersFresh.showFreeze, false, "Fresh install tier showFreeze is false")
AssertEq(tiersFresh.row3, false, "Fresh install row3 is false")

cfg.ShowExtraHuds := true
cfg.ShowFreezeHud := true
cfg.ShowRow3StudioSceneHud := true
DisableAllExtraHuds(cfg, state)
AssertEq(cfg.ShowFreezeHud, false, "DisableAllExtraHuds clears ShowFreezeHud")
AssertEq(cfg.ShowRow3StudioSceneHud, false, "DisableAllExtraHuds clears ShowRow3StudioSceneHud")
AssertEq(cfg.ShowExtraHuds, false, "DisableAllExtraHuds clears ShowExtraHuds")

; 2. Layer 4 geometry (168px flush Text Mode + 80px 2-row Icon-Only Mode + partial hide + AnchorFromHwnd lockstep)
cfg.EnableWS := true
cfg.ShowExtraHuds := true
cfg.ShowRow3StudioSceneHud := true
cfg.ShowFreezeHud := true
cfg.ShowText := true
cfg.IndicatorScale := 1.0
state.ComputeDimensions(cfg)
AssertEq(state.baseWidth, 168, "Base stack width is 168px at 1.0x")
AssertEq(state.studioW, 32, "Compact STD width is 32px when Freeze pill is shown")
AssertEq(state.freezeW, 44, "FRZ width is 44px at 1.0x")
AssertEq(state.sceneW, 84, "Scene width is 84px when Freeze pill is shown")
AssertEq(state.row3Gap, 4, "Row 3 gap is 4px when 3 pills shown")
AssertEq(state.row3OffsetX, 0, "Row 3 offset is 0px (32+4+44+4+84 = 168px flush)")
AssertEq(state.row3TwoRow, false, "Text Mode uses single-row Layer 4")

pos := ComputeHudLayout(state, 500, 500, cfg)
AssertEq(pos.studioX, 500, "studioX == micX (500, zero left overhang)")
AssertEq(pos.freezeX, 536, "freezeX = 500 + 32 + 4 = 536")
AssertEq(pos.sceneX, 584, "sceneX = 536 + 44 + 4 = 584")
AssertEq(pos.sceneX + pos.sceneW, 500 + 168, "Row 4 right edge is flush with 168px stack")

; Stub HWNDs for AnchorFromHwnd lockstep (Text Mode + Monitor 2 negative coords)
state.StudioGui := { Hwnd: 1001 }
state.FreezeGui := { Hwnd: 1002 }
state.SceneGui := { Hwnd: 1003 }
state.StreamGui := { Hwnd: 1004 }
state.BitrateGui := { Hwnd: 1005 }
aStd := AnchorFromHwnd(state, 1001, pos.studioX, pos.studioY)
aFrz := AnchorFromHwnd(state, 1002, pos.freezeX, pos.freezeY)
aScn := AnchorFromHwnd(state, 1003, pos.sceneX, pos.sceneY)
AssertEq(aStd.x, 500, "AnchorFromHwnd(StudioGui).x recovers 500")
AssertEq(aStd.y, 500, "AnchorFromHwnd(StudioGui).y recovers 500")
AssertEq(aFrz.x, 500, "AnchorFromHwnd(FreezeGui).x recovers 500")
AssertEq(aFrz.y, 500, "AnchorFromHwnd(FreezeGui).y recovers 500")
AssertEq(aScn.x, 500, "AnchorFromHwnd(SceneGui).x recovers 500")
AssertEq(aScn.y, 500, "AnchorFromHwnd(SceneGui).y recovers 500")

; Icon-Only Mode (80px): 2-row Layer 4 split ([STD 38px] + 4 + [FRZ 38px] above [Scene 80px])
cfg.ShowText := false
cfg.ShowRow2RecChatHud := true
cfg.ShowStreamHud := true
state.ComputeDimensions(cfg)
AssertEq(state.baseWidth, 80, "Icon-Only base width is 80px at 1.0x")
AssertEq(state.row3TwoRow, true, "Icon-Only Mode enables 2-row Layer 4 split")
AssertEq(state.studioW, 38, "Icon-Only STD width is 38px")
AssertEq(state.freezeW, 38, "Icon-Only FRZ width is 38px")
AssertEq(state.sceneW, 80, "Icon-Only Scene width is full 80px")
AssertEq(state.studioW + state.row3Gap + state.freezeW, 80, "Icon-Only STD + 4 + FRZ == 80px exact")

posIcon := ComputeHudLayout(state, -1200, 300, cfg)
AssertEq(posIcon.row3TwoRow, true, "ComputeHudLayout reports row3TwoRow=true in Icon-Only Mode")
AssertEq(posIcon.sceneX, -1200, "Icon-Only Scene X flush with Mic X on Monitor 2 negative coords")
AssertEq(posIcon.sceneW, 80, "Icon-Only Scene W == 80px")
AssertEq(posIcon.studioX, -1200, "Icon-Only STD X flush with Mic X")
AssertEq(posIcon.freezeX, -1200 + 38 + 4, "Icon-Only FRZ X == anchorX + 38 + 4")
AssertEq(posIcon.studioY, posIcon.freezeY, "Icon-Only STD and FRZ share upper sub-row Y")
AssertEq(posIcon.sceneY - (posIcon.studioY + posIcon.studioH), 4, "Icon-Only upper sub-row sits 4px above Scene")
AssertEq(posIcon.recY - (posIcon.sceneY + posIcon.sceneH), state.hudGap, "Icon-Only Scene sits hudGap above Layer 3")
AssertEq(posIcon.studioY - (posIcon.streamY + posIcon.streamH), state.hudGap, "Icon-Only Layer 5 sits hudGap above upper Layer 4")

aIconStd := AnchorFromHwnd(state, 1001, posIcon.studioX, posIcon.studioY)
aIconFrz := AnchorFromHwnd(state, 1002, posIcon.freezeX, posIcon.freezeY)
aIconScn := AnchorFromHwnd(state, 1003, posIcon.sceneX, posIcon.sceneY)
aIconStr := AnchorFromHwnd(state, 1004, posIcon.streamX, posIcon.streamY)
aIconBit := AnchorFromHwnd(state, 1005, posIcon.bitrateX, posIcon.bitrateY)
AssertEq(aIconStd.x, -1200, "Icon-Only AnchorFromHwnd(StudioGui).x exact on negative coords")
AssertEq(aIconStd.y, 300, "Icon-Only AnchorFromHwnd(StudioGui).y exact on negative coords")
AssertEq(aIconFrz.x, -1200, "Icon-Only AnchorFromHwnd(FreezeGui).x exact on negative coords")
AssertEq(aIconFrz.y, 300, "Icon-Only AnchorFromHwnd(FreezeGui).y exact on negative coords")
AssertEq(aIconScn.x, -1200, "Icon-Only AnchorFromHwnd(SceneGui).x exact on negative coords")
AssertEq(aIconScn.y, 300, "Icon-Only AnchorFromHwnd(SceneGui).y exact on negative coords")
AssertEq(aIconStr.y, 300, "Icon-Only AnchorFromHwnd(StreamGui).y exact above 2-row Layer 4")
AssertEq(aIconBit.y, 300, "Icon-Only AnchorFromHwnd(BitrateGui).y exact above 2-row Layer 4")

; Icon-Only partial hide: Freeze ON, Studio+Scene OFF -> single-row flush 80px (zero dead gap)
cfg.ShowRow3StudioSceneHud := false
cfg.ShowFreezeHud := true
state.ComputeDimensions(cfg)
AssertEq(state.row3TwoRow, false, "Icon-Only standalone FRZ collapses to single row")
AssertEq(state.freezeW, 80, "Icon-Only standalone FRZ spans 80px flush")
posIconFrzOnly := ComputeHudLayout(state, 500, 500, cfg)
AssertEq(posIconFrzOnly.freezeY - (posIconFrzOnly.streamY + posIconFrzOnly.streamH), state.hudGap, "Icon-Only standalone FRZ leaves zero dead vertical gap to Layer 5")

; Text Mode partial hide: Freeze ON, Studio+Scene OFF -> standalone flush [FRZ 168px]
cfg.ShowText := true
cfg.ShowRow3StudioSceneHud := false
cfg.ShowFreezeHud := true
state.ComputeDimensions(cfg)
AssertEq(state.studioW, 0, "studioW is 0 when Studio/Scene hidden")
AssertEq(state.sceneW, 0, "sceneW is 0 when Studio/Scene hidden")
AssertEq(state.freezeW, 168, "Standalone Text FRZ spans full 168px flush")
AssertEq(state.row3OffsetX, 0, "Standalone FRZ offset is 0px (flush inside 168px)")
posAlone := ComputeHudLayout(state, 500, 500, cfg)
AssertEq(posAlone.freezeX, 500, "Standalone FRZ left edge is flush with 168px stack")
AssertEq(posAlone.freezeX + posAlone.freezeW, 500 + 168, "Standalone FRZ right edge is flush with 168px stack")
aFrzAlone := AnchorFromHwnd(state, 1002, posAlone.freezeX, posAlone.freezeY)
AssertEq(aFrzAlone.x, 500, "AnchorFromHwnd(FreezeGui) standalone recovers 500")

; Classic 2-pill: Studio+Scene ON, Freeze OFF -> 168px unchanged
cfg.ShowRow3StudioSceneHud := true
cfg.ShowFreezeHud := false
state.ComputeDimensions(cfg)
AssertEq(state.freezeW, 0, "freezeW is 0 when ShowFreezeHud is false")
AssertEq(state.row3OffsetX, 0, "row3OffsetX is 0 when Freeze hidden")
AssertEq(state.row3TwoRow, false, "row3TwoRow is false when Freeze hidden")
AssertEq(state.studioW + state.hudGap + state.sceneW, 168, "Classic Studio + Scene equals 168px")
state.StreamGui := ""
state.BitrateGui := ""

; 3. OBS Freeze Filter detection & PiP multi-filter rule
fArr1 := [
    Map("filterName", "Color Correction", "filterKind", "color_filter", "filterEnabled", true),
    Map("filterName", "Freeze Smartboard", "filterKind", "freeze_filter", "filterEnabled", false)
]
m1 := FindMatchingFreezeFilter(fArr1)
AssertTrue(IsObject(m1), "FindMatchingFreezeFilter finds freeze_filter kind")
AssertEq(m1.filterName, "Freeze Smartboard", "Matched filter name is Freeze Smartboard")
AssertEq(m1.enabled, false, "Matched filter enabled is false")

fArr2 := [
    Map("filterName", "My Freeze Hold", "filterKind", "custom_shader", "filterEnabled", true)
]
m2 := FindMatchingFreezeFilter(fArr2)
AssertTrue(IsObject(m2) && m2.enabled == true, "FindMatchingFreezeFilter matches 'freeze' in filterName case-insensitively")

fArr3 := [
    Map("filterName", "Noise Suppression", "filterKind", "noise_suppress_filter", "filterEnabled", true)
]
AssertEq(FindMatchingFreezeFilter(fArr3), "", "FindMatchingFreezeFilter returns empty when no freeze filter present")

; Multi-filter PiP: applies state cleanly
ApplyFreezeFilterTargetsState(cfg, state, [
    { source: "HDMI Smartboard", filterName: "Freeze", enabled: true },
    { source: "Main Camera", filterName: "Freeze Cam", enabled: false }
])
AssertEq(state.freezeFilterAvailable, true, "freezeFilterAvailable is true with targets")
AssertEq(state.freezeFilterEnabled, true, "freezeFilterEnabled is true if any target active")
AssertEq(state.freezeFilterSource, "2 sources", "PiP multi-target reports count in freezeFilterSource")
AssertEq(state.freezeFilterName, "Freeze", "Primary freezeFilterName selected")

; 4. SceneFreezeMonitor Interlock (suppress Tier 2/3 frozen, preserve Tier 1 disconnected & Tier 1.5 corrupted)
cfg.FreezeMonitorEnabled := true
cfg.FreezeMonitorMode := "Camera"
cfg.FreezeCameraThresholdSec := 4
state.currentSceneName := "Main Cam"
state.obsConnected := true
state.freezeFilterEnabled := true
frameA := MakeLuma(90)

stRes1 := EvaluateSceneFreezeSample(cfg, state, { sourceName: "SonyCam", sourceKind: "camera", obsOk: true, obsLuma: frameA }, 1000)
stRes2 := EvaluateSceneFreezeSample(cfg, state, { sourceName: "SonyCam", sourceKind: "camera", obsOk: true, obsLuma: frameA }, 10000)
AssertEq(stRes1, "ok", "Interlock keeps state ok on first sample when freezeFilterEnabled=true")
AssertEq(stRes2, "ok", "Interlock suppresses Tier 2 frozen alert even after 9s static frames")

; Tier 1 Disconnected MUST still fire while Freeze Filter is enabled!
stDisc := EvaluateSceneFreezeSample(cfg, state, { sourceName: "SonyCam", sourceKind: "camera", deviceActive: false }, 12000)
AssertEq(stDisc, "disconnected", "Tier 1 disconnected signal loss STILL alerts while Freeze Filter is active")

; Tier 1.5 Corrupted MUST still fire while Freeze Filter is enabled!
state2 := OverlayState(cfg)
state2.hudCfg := cfg
state2.currentSceneName := "Main Cam"
state2.obsConnected := true
state2.freezeFilterEnabled := true
corruptLuma := { samples: frameA.samples, variance: 80.0, mean: 100.0, corruption: { detected: true, reason: "color_bars_detected" } }
EvaluateSceneFreezeSample(cfg, state2, { sourceName: "SonyCam", sourceKind: "camera", obsOk: true, obsLuma: corruptLuma }, 20000)
stCor := EvaluateSceneFreezeSample(cfg, state2, { sourceName: "SonyCam", sourceKind: "camera", obsOk: true, obsLuma: corruptLuma }, 23000)
AssertEq(stCor, "corrupted", "Tier 1.5 corrupted signal STILL alerts while Freeze Filter is active")

; Enabling Freeze Filter immediately clears an active "frozen" alert
state3 := OverlayState(cfg)
state3.hudCfg := cfg
state3.currentSceneName := "Main Cam"
state3.obsConnected := true
state3.freezeFilterEnabled := false
EvaluateSceneFreezeSample(cfg, state3, { sourceName: "SonyCam", sourceKind: "camera", obsOk: true, obsLuma: frameA }, 1000)
EvaluateSceneFreezeSample(cfg, state3, { sourceName: "SonyCam", sourceKind: "camera", obsOk: true, obsLuma: frameA }, 2000)
stFrzBefore := EvaluateSceneFreezeSample(cfg, state3, { sourceName: "SonyCam", sourceKind: "camera", obsOk: true, obsLuma: frameA }, 8000)
AssertEq(stFrzBefore, "frozen", "Precondition: camera freezes when Freeze Filter is OFF")
state3.freezeFilterEnabled := true
NotifyFreezeFilterInterlockChanged(cfg, state3, true)
AssertEq(state3.sceneFreezeState, "ok", "Enabling Freeze Filter immediately clears active frozen state")

; Disabling Freeze Filter resets baseline cleanly
state3.freezeFilterEnabled := false
NotifyFreezeFilterInterlockChanged(cfg, state3, false)
AssertEq(state3._freezeState.prevObsLuma, "", "Disabling Freeze Filter resets prevObsLuma baseline")

; 5. ExecuteHostToggleFreezeFilter sends OBS WebSocket payload
mockWs := _MockObsWs()
state.obsWs := mockWs
state.obsConnected := true
state.freezeFilterAvailable := true
state.freezeFilterEnabled := false
state.freezeFilterTargets := [{ source: "HDMI Smartboard", filterName: "Freeze", enabled: false }]
okToggle := ExecuteHostToggleFreezeFilter(cfg, state, "toggle")
AssertEq(okToggle, true, "ExecuteHostToggleFreezeFilter returns true when connected & available")
AssertEq(mockWs.sent.Length, 1, "Sent 1 OBS request for 1 target")
AssertTrue(InStr(mockWs.sent[1], "SetSourceFilterEnabled") > 0, "Request type is SetSourceFilterEnabled")
AssertTrue(InStr(mockWs.sent[1], '"filterEnabled":true') > 0, "Toggled false -> true")

; P0-2 regression: string modes "toggle" / "disable" / "enable" MUST unfreeze cleanly (not coerce to truthy!)
okToggleOff := ExecuteHostToggleFreezeFilter(cfg, state, "toggle")
AssertEq(okToggleOff, true, "P0-2: ExecuteHostToggleFreezeFilter('toggle') while frozen returns true")
AssertEq(state.freezeFilterEnabled, false, "P0-2: 'toggle' while frozen flips state true -> false")
AssertTrue(InStr(mockWs.sent[2], '"filterEnabled":false') > 0, "P0-2: 'toggle' sends filterEnabled:false")

okEn := ExecuteHostToggleFreezeFilter(cfg, state, "enable")
AssertEq(okEn, true, "P0-2: ExecuteHostToggleFreezeFilter('enable') returns true")
AssertEq(state.freezeFilterEnabled, true, "P0-2: 'enable' sets freezeFilterEnabled=true")
AssertTrue(InStr(mockWs.sent[3], '"filterEnabled":true') > 0, "P0-2: 'enable' sends filterEnabled:true")

okDis := ExecuteHostToggleFreezeFilter(cfg, state, "disable")
AssertEq(okDis, true, "P0-2: ExecuteHostToggleFreezeFilter('disable') returns true")
AssertEq(state.freezeFilterEnabled, false, "P0-2: 'disable' sets freezeFilterEnabled=false")
AssertTrue(InStr(mockWs.sent[4], '"filterEnabled":false') > 0, "P0-2: 'disable' sends filterEnabled:false")

; P1-2 regression: Layer 4 194px right-flush clamp near left monitor edge (x=0) has 0px AnchorFromHwnd desync
cfg.ShowRow3StudioSceneHud := true
cfg.ShowFreezeHud := true
cfg.ShowExtraHuds := true
cfg.ShowText := true
cfg.IndicatorScale := 1.0
state.ComputeDimensions(cfg)
state.StudioGui := { Hwnd: 1001 }
state.FreezeGui := { Hwnd: 1002 }
state.SceneGui := { Hwnd: 1003 }
posLeft := ComputeHudLayout(state, 0, 200, cfg)
AssertTrue(posLeft.studioX >= 0, "P1-2: Layer 4 clamps studioX >= 0 at left edge")
ancStudio := AnchorFromHwnd(state, 1001, posLeft.studioX, posLeft.studioY)
ancFreeze := AnchorFromHwnd(state, 1002, posLeft.freezeX, posLeft.freezeY)
ancScene := AnchorFromHwnd(state, 1003, posLeft.sceneX, posLeft.sceneY)
AssertEq(ancStudio.x, 0, "P1-2: AnchorFromHwnd(StudioGui) returns exact anchorX=0 when clamped at x=0 (0px jump)")
AssertEq(ancFreeze.x, 0, "P1-2: AnchorFromHwnd(FreezeGui) returns exact anchorX=0 when clamped at x=0 (0px jump)")
AssertEq(ancScene.x, 0, "P1-2: AnchorFromHwnd(SceneGui) returns exact anchorX=0 when clamped at x=0 (0px jump)")
state.StudioGui := ""
state.FreezeGui := ""
state.SceneGui := ""

; Live GDI+ Snowflake vector smoke in Icon-Only Mode (all 3 states + hold ring, zero crash)
Gdip.Startup()
frzTestGui := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x80000 +E0x08000000 -DPIScale")
state.FreezeGui := frzTestGui
cfg.ShowRow3StudioSceneHud := true
cfg.ShowFreezeHud := true
cfg.ShowText := false
cfg.IndicatorScale := 1.0
state.ComputeDimensions(cfg)
state.freezeFilterAvailable := true
state.freezeFilterEnabled := true
state.freezeHoldProgress := 0.5
state.freezeHoldStage := 1
AssertEq(ApplyFreezeAppearance(cfg, state), true, "Snowflake Icon-Only renders FROZEN state with hold ring")
state.freezeFilterEnabled := false
state.freezeHoldProgress := 0.0
AssertEq(ApplyFreezeAppearance(cfg, state), true, "Snowflake Icon-Only renders FRZ ready state")
state.freezeFilterAvailable := false
AssertEq(ApplyFreezeAppearance(cfg, state), true, "Snowflake Icon-Only renders NO FRZ unavailable state")
Gdip.ReleaseSurface(frzTestGui.Hwnd)
frzTestGui.Destroy()
state.FreezeGui := ""

; Unavailable target returns false cleanly without sending
state.freezeFilterAvailable := false
state.freezeFilterTargets := []
prevSentLen := mockWs.sent.Length
okUnavail := ExecuteHostToggleFreezeFilter(cfg, state, "toggle")
AssertEq(okUnavail, false, "ExecuteHostToggleFreezeFilter returns false when unavailable")
AssertEq(mockWs.sent.Length, prevSentLen, "No OBS request sent when unavailable")

; 6. M3.2 Protocol v2: HostBridge RBAC, HostBridge & Relay serialization, and WebRemoteUI controls
AssertEq(HostCompanionBridge.HasPermissionForCmd("Director", "toggle_freeze_filter"), true, "RBAC allows toggle_freeze_filter for Director")
AssertEq(HostCompanionBridge.HasPermissionForCmd("Presenter", "toggle_freeze_filter"), true, "RBAC allows toggle_freeze_filter for Presenter")
AssertEq(HostCompanionBridge.HasPermissionForCmd("Tally-Only", "toggle_freeze_filter"), false, "RBAC blocks toggle_freeze_filter for Tally-Only")

state.freezeFilterAvailable := true
state.freezeFilterEnabled := true
state.freezeFilterSource := "HDMI Smartboard"
state.freezeFilterName := "Freeze"
mockBridge := { cfg: cfg, state: state, stateSeq: 9, _EnsureBootId: (this) => "boot-1" }
mockBridge.base := HostCompanionBridge.Prototype
hbJson := mockBridge._BuildStateFieldsJson()
AssertTrue(InStr(hbJson, '"freezeFilterAvailable":true') > 0, "HostBridge serializes freezeFilterAvailable=true")
AssertTrue(InStr(hbJson, '"freezeFilterEnabled":true') > 0, "HostBridge serializes freezeFilterEnabled=true")
AssertTrue(InStr(hbJson, '"freezeFilterSource":"HDMI Smartboard"') > 0, "HostBridge serializes freezeFilterSource")
AssertTrue(InStr(hbJson, '"freezeFilterName":"Freeze"') > 0, "HostBridge serializes freezeFilterName")

relayJson := FormatRelayStatePayload(cfg, state)
AssertTrue(InStr(relayJson, '"freezeFilterAvailable":true') > 0, "Relay serializes freezeFilterAvailable=true")
AssertTrue(InStr(relayJson, '"freezeFilterEnabled":true') > 0, "Relay serializes freezeFilterEnabled=true")
AssertTrue(InStr(relayJson, '"freezeFilterSource":"HDMI Smartboard"') > 0, "Relay serializes freezeFilterSource")

webHtml := BuildWebRemoteHtml("10.3.0", 4456)
AssertTrue(InStr(webHtml, 'id="freezeFilterBtn"') > 0, "Web Remote includes Main Deck freezeFilterBtn")
AssertTrue(InStr(webHtml, 'id="podiumFreezeBtn"') > 0, "Web Remote includes Podium podiumFreezeBtn")
AssertTrue(InStr(webHtml, 'toggle_freeze_filter') > 0, "Web Remote sends toggle_freeze_filter command")
AssertTrue(InStr(webHtml, 'bindFreezeHold("freezeFilterBtn")') > 0, "Web Remote binds 600ms guarded hold on freezeFilterBtn")

; Cleanup
if FileExist(tmpIni)
    try FileDelete(tmpIni)

summary := Format("PASS={} FAIL={}", g_TestPass, g_TestFail)
if (g_TestFail > 0) {
    for _, err in g_TestErrors
        summary .= "`n" err
}
FileAppend(summary "`n", "*")
ExitApp(g_TestFail > 0 ? 1 : 0)
