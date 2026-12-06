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

; 6. C3-safe WAN Relay pair_bootstrap provisioning, RBAC/revocation enforcement & zero plaintext leak
cfgBoot := {
    EnableWS: true,
    EnableRemoteConnections: true,
    RemoteNetworkMode: "Internet",
    SessionPairingCode: "K7M-9P2",
    InternetPairingCode: "PAIR-BOOT-01",
    WSPort: 4466,
    targetMicName: "StageMic",
    obsPassword: "UltraSecretObsPassword!",
    EnableRelayEncryption: true,
    AllowLegacyPlaintextRelay: true
}
stBoot := {
    isMuted: false,
    relayConnected: true,
    relayWs: mockHostWs,
    relayMockWs: MockRelayWs(),
    relayReplayGuard: RelayReplayGuard(),
    relayBootstrapReplayGuard: RelayReplayGuard()
}

; QR URI must NEVER embed plaintext obsPassword (only &rpw=1 marker)
qrUri := BuildHostPairingUri(cfgBoot, "127.0.0.1", 4456)
AssertTrue(!InStr(qrUri, "UltraSecretObsPassword") && InStr(qrUri, "&rpw=1"), "QR pairing URI excludes plaintext obsPassword and signals rpw=1")

; Authorized native Presenter receives PSGCM2 pair_bootstrap_ok with obsFallback credentials
class MockBootstrapBridge {
    revoked := Map()
    roles := Map()
    AuthorizeWanBootstrap(devId, devName, plat, normSessCode, cfgObj) {
        if (this.revoked.Has(devId) && this.revoked[devId] = normSessCode)
            return { ok: false, reason: "revoked", role: "Presenter", allowDirectObsFallback: false }
        r := this.roles.Has(devId) ? this.roles[devId] : "Presenter"
        if (r = "Director")
            return { ok: false, reason: "director_protected", role: "Director", allowDirectObsFallback: false }
        allowFb := (r != "Tally-Only") && (StrLower(plat) = "android" || StrLower(plat) = "windows")
        return { ok: true, reason: "", role: r, allowDirectObsFallback: allowFb }
    }
}
mb := MockBootstrapBridge()
mb.roles["tally-dev"] := "Tally-Only"
mb.roles["dir-dev"] := "Director"
mb.revoked["revoked-dev"] := "K7M9P2"
stBoot._hostBridgeOverride := mb

bootReq := FormatRelayPairBootstrapPacket(cfgBoot.InternetPairingCode, cfgBoot.SessionPairingCode, "android-auth-1", "PixelStage", "Android", { _relayOutSeq: 1, _relaySessionId: "boot-s1" })
AssertTrue(InStr(bootReq, "PSGCM2|") == 1 && !InStr(bootReq, "K7M9P2"), "pair_bootstrap request uses PSGCM2 encryption")
HandleHostRelayMessage(cfgBoot, stBoot, mockHostWs, bootReq)
AssertTrue(stBoot.relayMockWs.sent.Length >= 1 && InStr(stBoot.relayMockWs.sent[1], "PSGCM2|") == 1, "Primary responds to pair_bootstrap with PSGCM2 envelope")
bootSecret := GetRelayBootstrapSecret(cfgBoot.SessionPairingCode)
bootResp := ParseRelayEnvelope(stBoot.relayMockWs.sent[1], cfgBoot.InternetPairingCode, bootSecret, RelayReplayGuard(), false)
AssertTrue(IsObject(bootResp) && bootResp.ok && bootResp.cmd = "pair_bootstrap_ok" && bootResp.obsFallbackDirectAllowed && bootResp.obsFallbackPassword == "UltraSecretObsPassword!" && bootResp.obsFallbackPort == 4466 && bootResp.obsFallbackTargetMic == "StageMic", "Authorized Presenter receives OBS password, port and mic over encrypted WAN Relay bootstrap")

; Tally-Only must receive allowDirectObsFallback=false and empty obsPassword
stBoot.relayMockWs.sent := []
tallyReq := FormatRelayPairBootstrapPacket(cfgBoot.InternetPairingCode, cfgBoot.SessionPairingCode, "tally-dev", "TallyTab", "Android", { _relayOutSeq: 2, _relaySessionId: "boot-s2" })
HandleHostRelayMessage(cfgBoot, stBoot, mockHostWs, tallyReq)
tallyResp := ParseRelayEnvelope(stBoot.relayMockWs.sent[1], cfgBoot.InternetPairingCode, bootSecret, RelayReplayGuard(), false)
AssertTrue(IsObject(tallyResp) && tallyResp.ok && tallyResp.cmd = "pair_bootstrap_ok" && !tallyResp.obsFallbackDirectAllowed && tallyResp.obsFallbackPassword == "", "Tally-Only never receives obsPassword over WAN Relay bootstrap")

; Revoked deviceId receives pair_bootstrap_denied (revoked) with zero obsPassword
stBoot.relayMockWs.sent := []
revReq := FormatRelayPairBootstrapPacket(cfgBoot.InternetPairingCode, cfgBoot.SessionPairingCode, "revoked-dev", "OldPhone", "Android", { _relayOutSeq: 3, _relaySessionId: "boot-s3" })
HandleHostRelayMessage(cfgBoot, stBoot, mockHostWs, revReq)
revResp := ParseRelayEnvelope(stBoot.relayMockWs.sent[1], cfgBoot.InternetPairingCode, bootSecret, RelayReplayGuard(), false)
AssertTrue(IsObject(revResp) && revResp.ok && revResp.cmd = "pair_bootstrap_denied" && revResp.bootstrapReason = "revoked" && revResp.obsFallbackPassword == "", "Revoked device is denied WAN Relay bootstrap with zero obsPassword")

; Existing Director deviceId cannot be claimed via pair_bootstrap
stBoot.relayMockWs.sent := []
dirReq := FormatRelayPairBootstrapPacket(cfgBoot.InternetPairingCode, cfgBoot.SessionPairingCode, "dir-dev", "DirectorPad", "Android", { _relayOutSeq: 4, _relaySessionId: "boot-s4" })
HandleHostRelayMessage(cfgBoot, stBoot, mockHostWs, dirReq)
dirResp := ParseRelayEnvelope(stBoot.relayMockWs.sent[1], cfgBoot.InternetPairingCode, bootSecret, RelayReplayGuard(), false)
AssertTrue(IsObject(dirResp) && dirResp.ok && dirResp.cmd = "pair_bootstrap_denied" && dirResp.bootstrapReason = "director_protected" && dirResp.obsFallbackPassword == "", "Director deviceId cannot be claimed via WAN Relay pair_bootstrap")

; Wrong SessionPairingCode or legacy plaintext PSRELAY| bootstrap must never receive credentials
stBoot.relayMockWs.sent := []
badCodeReq := FormatRelayPairBootstrapPacket(cfgBoot.InternetPairingCode, "WRNG99", "android-auth-1", "PixelStage", "Android", { _relayOutSeq: 5, _relaySessionId: "boot-s5" })
HandleHostRelayMessage(cfgBoot, stBoot, mockHostWs, badCodeReq)
AssertTrue(stBoot.relayMockWs.sent.Length == 0, "Wrong session code pair_bootstrap is silently rejected")

HandleHostRelayMessage(cfgBoot, stBoot, mockHostWs, "PSRELAY|remote|pair_bootstrap|K7M9P2|" GetInternetRelayAuthToken(cfgBoot.InternetPairingCode, cfgBoot.obsPassword))
HandleHostRelayMessage(cfgBoot, stBoot, mockHostWs, "PSRELAY|remote|pair_bootstrap|K7M9P2|bad")
noLegacyCreds := true
for _, sMsg in stBoot.relayMockWs.sent {
    if (InStr(sMsg, "pair_bootstrap_ok") || InStr(sMsg, "UltraSecretObsPassword"))
        noLegacyCreds := false
}
AssertTrue(noLegacyCreds, "Plaintext PSRELAY pair_bootstrap never yields pair_bootstrap_ok or obsPassword")

; Passwords containing quotes and braces round-trip safely through _RelayExtractJsonObject
stBoot.relayMockWs.sent := []
cfgBoot.obsPassword := 'Ultra{Secret}"Pw}!'
braceReq := FormatRelayPairBootstrapPacket(cfgBoot.InternetPairingCode, cfgBoot.SessionPairingCode, "android-auth-1", "PixelStage", "Android", { _relayOutSeq: 6, _relaySessionId: "boot-s6" })
HandleHostRelayMessage(cfgBoot, stBoot, mockHostWs, braceReq)
braceResp := ParseRelayEnvelope(stBoot.relayMockWs.sent[1], cfgBoot.InternetPairingCode, bootSecret, RelayReplayGuard(), false)
AssertTrue(IsObject(braceResp) && braceResp.ok && braceResp.obsFallbackPassword == 'Ultra{Secret}"Pw}!', "obsFallback password with braces and quotes round-trips intact")

FileAppend("SUMMARY: PASS=" pass " FAIL=" fail "`n", "*")
ExitApp(fail > 0 ? 1 : 0)
