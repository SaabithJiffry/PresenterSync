#Requires AutoHotkey v2.0
#SingleInstance Force

OnError((err, mode) => (FileAppend("RUNTIME ERROR: " err.Message " (" err.File ":" err.Line ")`n", "*"), ExitApp(2)))

#Include ..\Lib\WebSocket.ahk
#Include ..\Lib\UIA.ahk
#Include ..\Lib\Crypto.ahk
#Include ..\Lib\JsonCodec.ahk
#Include ..\Lib\OBS_Network.ahk
#Include ..\Lib\GUI_Config.ahk
#Include ..\Lib\HostBridge.ahk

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

class MockRelayWs {
    sent := []
    shut := false
    sendText(txt) {
        this.sent.Push(txt)
        return true
    }
    shutdown() {
        this.shut := true
    }
}

; 1. Authoritative boolean state snapshot includes studioModeActive, previewSceneName, streamState, vcamActive
cfg := {
    EnableRemoteConnections: true,
    RemoteNetworkMode: "Internet",
    InternetPairingCode: "PAIR-SYNC-01",
    obsPassword: "secret-pw",
    EnableRelayEncryption: true,
    AllowLegacyPlaintextRelay: false
}
st := {
    isMuted: false,
    isStandby: false,
    studioModeActive: true,
    previewSceneName: "NextDeck",
    streamState: 1,
    vcamActive: true,
    currentSceneName: "MainPodium",
    sceneList: ["MainPodium", "NextDeck"],
    recState: 1,
    recElapsedSec: 42,
    relayConnected: false,
    relayWs: ""
}

payloadUnmuted := FormatRelayStatePayload(cfg, st, "state")
AssertTrue(InStr(payloadUnmuted, '"isMuted":false') && InStr(payloadUnmuted, '"data":"0"'), "FormatRelayStatePayload emits explicit boolean isMuted:false for unmuted host")
AssertTrue(InStr(payloadUnmuted, '"studioModeActive":true') && InStr(payloadUnmuted, '"previewSceneName":"NextDeck"'), "FormatRelayStatePayload includes studioModeActive and previewSceneName")
AssertTrue(InStr(payloadUnmuted, '"streamState":1') && InStr(payloadUnmuted, '"vcamActive":true'), "FormatRelayStatePayload includes streamState and vcamActive")

; 2. HandleHostRelayMessage responds to sync_req, request_state, and sync_hello with authoritative unmuted snapshot
mockHostWs := MockRelayWs()
mockSinkWs := MockRelayWs()
st.relayWs := mockHostWs
st.relayMockWs := mockSinkWs
st.relayReplayGuard := RelayReplayGuard()

for idx, cmdName in ["sync_req", "request_state", "sync_hello"] {
    inPkt := FormatEncryptedRelayPacket("remote", cmdName, "0", cfg.InternetPairingCode, cfg.obsPassword, { _relayOutSeq: idx, _relaySessionId: "install-A" })
    HandleHostRelayMessage(cfg, st, mockHostWs, inPkt)
}
AssertTrue(mockSinkWs.sent.Length = 3, "Host replies immediately to sync_req, request_state, and sync_hello (" mockSinkWs.sent.Length "/3)")
parsedReply := ParseRelayEnvelope(mockSinkWs.sent[1], cfg.InternetPairingCode, cfg.obsPassword, RelayReplayGuard(), false)
AssertTrue(IsObject(parsedReply) && parsedReply.ok && parsedReply.hasMutedField && !parsedReply.isMuted && parsedReply.studioModeActive && parsedReply.previewSceneName = "NextDeck", "Host sync reply decrypts cleanly with isMuted=false and studio/preview state")

; 3. Replay guard rejects duplicate (sid, seq) while accepting fresh sid after app reinstall
dupPkt := FormatEncryptedRelayPacket("remote", "sync_req", "0", cfg.InternetPairingCode, cfg.obsPassword, { _relayOutSeq: 1, _relaySessionId: "install-A" })
cntBefore := mockSinkWs.sent.Length
HandleHostRelayMessage(cfg, st, mockHostWs, dupPkt)
AssertTrue(mockSinkWs.sent.Length = cntBefore, "Replay of older seq on same sid is rejected")

reinstallPkt := FormatEncryptedRelayPacket("remote", "sync_hello", "0", cfg.InternetPairingCode, cfg.obsPassword, { _relayOutSeq: 1, _relaySessionId: "fresh-reinstall-B" })
HandleHostRelayMessage(cfg, st, mockHostWs, reinstallPkt)
AssertTrue(mockSinkWs.sent.Length = cntBefore + 1, "Freshly reinstalled client with new sid and seq=1 is accepted immediately")

; 4. ntfy open/keepalive frames update _lastRelayWsRxTick and reset replay guard without breaking
st.relayConnected := true
st._lastRelayWsRxTick := 1000
HandleHostRelayMessage(cfg, st, mockHostWs, '{"event":"keepalive"}')
AssertTrue(st._lastRelayWsRxTick > 1000, "Keepalive frame refreshes _lastRelayWsRxTick")

; 5. CheckHostRelayKeepaliveWatchdog tears down zombie relay socket past maxIdleMs
stZombie := {
    relayConnected: true,
    relayWs: MockRelayWs(),
    _activeRelayWsUrl: "wss://ntfy.sh/test/ws",
    _lastRelayWsRxTick: 10000
}
AssertTrue(!CheckHostRelayKeepaliveWatchdog(cfg, stZombie, 50000, 95000), "Relay keepalive watchdog ignores active socket within idle threshold")
AssertTrue(CheckHostRelayKeepaliveWatchdog(cfg, stZombie, 120000, 95000), "Relay keepalive watchdog reclaims zombie socket past 95s idle")
AssertTrue(!stZombie.relayConnected && stZombie.relayWs = "", "Zombie relay socket closed and relayConnected cleared for reconnect")

FileAppend("SUMMARY: PASS=" pass " FAIL=" fail "`n", "*")
ExitApp(fail > 0 ? 1 : 0)
