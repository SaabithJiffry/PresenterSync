#Requires AutoHotkey v2.0
#SingleInstance Force

SetTimer(() => ExitApp(124), -20000)
OnError((err, mode) => (FileAppend("RUNTIME ERROR: " err.Message " (" err.File ":" err.Line ")`n", "*"), ExitApp(2)))
global g_IsTestMode := true
#Include "%A_LineFile%\..\..\Lib\WebSocket.ahk"
#Include "%A_LineFile%\..\..\Lib\UIA.ahk"
#Include "%A_LineFile%\..\..\Lib\Crypto.ahk"
#Include "%A_LineFile%\..\..\Lib\JsonCodec.ahk"
#Include "%A_LineFile%\..\..\Lib\RemoteBridgeClient.ahk"
#Include "%A_LineFile%\..\..\Lib\Gdip.ahk"
#Include "%A_LineFile%\..\..\Lib\DiagnosticLogger.ahk"
#Include "%A_LineFile%\..\..\Lib\SessionTimeline.ahk"
#Include "%A_LineFile%\..\..\Lib\DualDeckSync.ahk"
#Include "%A_LineFile%\..\..\Lib\SceneFreezeMonitor.ahk"
#Include "%A_LineFile%\..\..\Lib\OBS_Network.ahk"
#Include "%A_LineFile%\..\..\Lib\GUI_Config.ahk"
#Include "%A_LineFile%\..\..\Lib\WindowFit.ahk"
#Include "%A_LineFile%\..\..\Lib\HostBridge.ahk"
#Include "%A_LineFile%\..\..\Lib\HudRenderer.ahk"
#Include "%A_LineFile%\..\..\Lib\OperatorConsole.ahk"

passed := 0
failed := 0

AssertTrue(cond, msg) {
    global passed, failed
    if (cond)
        passed += 1
    else {
        failed += 1
        try FileAppend("FAIL: " msg "`n", "*")
    }
}

AssertEq(actual, expected, msg) {
    AssertTrue(actual == expected, msg " (expected=" String(expected) ", actual=" String(actual) ")")
}

tmpIni := A_Temp "\PresenterSync_v1060_dd_sync_" A_TickCount ".ini"
try FileDelete(tmpIni)
cfg := Config(tmpIni)
cfg.DualDeckMode := "Hybrid"
cfg.DualDeckLabelA := "English"
cfg.DualDeckLabelB := "Sinhala"
cfg.obsPassword := "TEST_PASS_123"
cfg.InternetPairingCode := "PS-SYNC-TEST"
state := OverlayState(cfg)
state.hudCfg := cfg
Theme.Init("Dark")

; 1. 3-Layer Echo & Infinite-Loop Shield
DualDeckSync.ResetLoopShield()
cid := DualDeckSync.NextCmdId("sync")
AssertEq(DualDeckSync.MarkAndCheckSeenCmd(cid, 1000), true, "First sight of cmdId passes")
AssertEq(DualDeckSync.MarkAndCheckSeenCmd(cid, 1500), false, "Duplicate cmdId within 5s TTL dropped")
AssertEq(DualDeckSync.MarkAndCheckSeenCmd(cid, 7000), true, "Same cmdId accepted after 5s TTL expiry")

; Bound 64-entry ring buffer eviction
Loop 70
    DualDeckSync.MarkAndCheckSeenCmd("ring-" A_Index, 10000)
AssertTrue(DualDeckSync._seenOrder.Length <= 64, "Ring buffer bounded to <= 64 entries")

; Synthetic input suppression guard
DualDeckSync.BeginSyntheticGuard(150)
AssertEq(DualDeckSync.IsSyntheticGuarded(), true, "Synthetic guard active immediately after BeginSyntheticGuard")

; 2. RBAC enforcement on HostBridge (Tally-Only blocked, Presenter/Director allowed)
AssertEq(HostCompanionBridge.HasPermissionForCmd("Director", "slide_sync"), true, "Director allowed slide_sync")
AssertEq(HostCompanionBridge.HasPermissionForCmd("Presenter", "slide_sync"), true, "Presenter allowed slide_sync")
AssertEq(HostCompanionBridge.HasPermissionForCmd("Tally-Only", "slide_sync"), false, "Tally-Only DENIED slide_sync")
AssertEq(HostCompanionBridge.HasPermissionForCmd("Presenter", "dual_deck_control"), true, "Presenter allowed dual_deck_control")
AssertEq(HostCompanionBridge.HasPermissionForCmd("Tally-Only", "dual_deck_control"), false, "Tally-Only DENIED dual_deck_control")

; 3. HostBridge BroadcastSlideSync excludes originDeviceId (Refinement #2)
hb := HostCompanionBridge()
hb.cfg := cfg
hb.state := state
hb.running := true
sentFrames := Map()
class MockCli {
    kind := "ws"
    authenticated := true
    deviceId := ""
    __New(id) {
        this.deviceId := id
    }
}
hb.clients := Map(1, MockCli("devA"), 2, MockCli("devB"), 3, MockCli("devC"))
hb.DefineProp("_QueueWsFrame", { Call: (self, cli, opcode, payload) => (sentFrames[cli.deviceId] := payload) })
cnt := hb.BroadcastSlideSync("next", "all", 0, "devA", "cmd-echo-1", 1)
AssertEq(cnt, 2, "BroadcastSlideSync fanned out to 2 peer Remotes (excluding sender devA)")
AssertEq(sentFrames.Has("devA"), false, "Sender devA did NOT receive its own echoed slide_sync")
AssertEq(sentFrames.Has("devB"), true, "Peer devB received slide_sync")
AssertEq(sentFrames.Has("devC"), true, "Peer devC received slide_sync")

; 4. Role routing matrix & RemoteBridgeClient JSON parsing
AssertEq(DualDeckSync.ShouldRoleHandleTarget("DeckA", "all"), true, "DeckA handles 'all'")
AssertEq(DualDeckSync.ShouldRoleHandleTarget("DeckA", "DeckA"), true, "DeckA handles 'DeckA'")
AssertEq(DualDeckSync.ShouldRoleHandleTarget("DeckA", "DeckB"), false, "DeckA ignores 'DeckB'")
AssertEq(DualDeckSync.ShouldRoleHandleTarget("DeckB", "DeckB"), true, "DeckB handles 'DeckB'")
AssertEq(DualDeckSync.ShouldRoleHandleTarget("LocalDual", "DeckB"), true, "LocalDual handles 'DeckB'")
AssertEq(DualDeckSync.ShouldRoleHandleTarget("Off", "all"), false, "Off ignores 'all'")

msJson := hb._BuildMuteStateJson()
AssertTrue(InStr(msJson, '"dualDeckEnabled":true') && InStr(msJson, '"dualDeckLabelA":"English"') && InStr(msJson, '"dualDeckLabelB":"Sinhala"'), "mute_state carries additive dualDeck* telemetry")
evMs := ParseHostBridgeWsEvent(msJson)
AssertEq(evMs.dualDeckEnabled, true, "RemoteBridgeClient parses dualDeckEnabled")
AssertEq(evMs.dualDeckLabelA, "English", "RemoteBridgeClient parses dualDeckLabelA")
AssertEq(evMs.dualDeckLabelB, "Sinhala", "RemoteBridgeClient parses dualDeckLabelB")

ssOut := BuildRemoteSlideSyncJson({ DeviceId: "devA" }, "next", "all", 0, "cid-42", 1)
evSs := ParseHostBridgeWsEvent(ssOut)
AssertEq(evSs.kind, "slide_sync", "ParseHostBridgeWsEvent parses slide_sync")
AssertEq(evSs.originDeviceId, "devA", "Parsed slide_sync preserves originDeviceId")
AssertEq(evSs.ttl, 1, "Parsed slide_sync preserves ttl")

; 5. PSGCM2 WAN Relay slide_sync encryption roundtrip
class MockRelayWs {
    sent := []
    sendText(s) {
        this.sent.Push(s)
    }
}
relayMock := MockRelayWs()
cfg.RemoteNetworkMode := "Internet"
cfg.EnableRemoteConnections := true
cfg.EnableRelayEncryption := true
okRel := PublishHostRelaySlideSync(cfg, state, "next", "DeckB", 0, "host", "rc-1", 1, relayMock)
AssertEq(okRel, true, "PublishHostRelaySlideSync succeeds with mock relay socket")
AssertEq(relayMock.sent.Length, 1, "PublishHostRelaySlideSync emitted exactly 1 encrypted packet")
AssertTrue(relayMock.sent.Length >= 1 && InStr(relayMock.sent[1], "PSGCM2|") > 0, "Relay slide_sync packet uses PSGCM2 encryption")

; 6. Operator Console opens cleanly with Dual-Deck Sync strip (non-suspending)
prevSusp := Theme.SuspendLockCount
AssertEq(OperatorConsole.Show(cfg, state), true, "OperatorConsole opens with Dual-Deck Sync strip")
AssertEq(Theme.SuspendLockCount, prevSusp, "OperatorConsole remains strictly non-suspending")
AssertTrue(OperatorConsole._ctrls.Has("gbDual") && OperatorConsole._ctrls.Has("btnDualLink") && OperatorConsole._ctrls.Has("btnDualResync"), "OperatorConsole registers Dual-Deck controls")
OperatorConsole.Close()

hb.running := false
Theme.Shutdown()
Gdip.Shutdown()
try FileDelete(tmpIni)
try FileAppend("PASS=" passed " FAIL=" failed "`n", "*")
ExitApp(failed > 0 ? 1 : 0)
