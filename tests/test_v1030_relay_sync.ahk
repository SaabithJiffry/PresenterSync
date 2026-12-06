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

; Unwrap an ephemeral-ECDH sealed pair_bootstrap_reply envelope
UnwrapBootstrapReply(rawMsg, pairCode, bootSecret, clientKp, expectDevId, expectNonce) {
    outer := ParseRelayEnvelope(rawMsg, pairCode, bootSecret, RelayReplayGuard(), false)
    if (!IsObject(outer) || !outer.ok || outer.cmd != "pair_bootstrap_reply")
        return { outerOk: false, innerOk: false, outer: outer, inner: "" }
    if (outer.targetDeviceId != expectDevId || outer.reqNonce != expectNonce || outer.hostEphPub = "" || outer.sealed = "")
        return { outerOk: false, innerOk: false, outer: outer, inner: "" }
    shared := EcdhP256DeriveSharedSha256B64(clientKp, outer.hostEphPub)
    if (shared = "")
        return { outerOk: true, innerOk: false, outer: outer, inner: "" }
    replySec := GetRelayBootstrapReplySecret(bootSecret, outer.reqNonce, shared)
    inner := ParseRelayEnvelope(outer.sealed, pairCode, replySec, "", false)
    innerOk := IsObject(inner) && inner.ok
    return { outerOk: true, innerOk: innerOk, outer: outer, inner: inner, replySecret: replySec }
}

; P1-2: Fail-closed when no HostCompanionBridge is available (must NEVER mint unauthorized credentials)
stNoBridge := {
    isMuted: false,
    relayConnected: true,
    relayWs: mockHostWs,
    relayMockWs: MockRelayWs(),
    relayReplayGuard: RelayReplayGuard(),
    relayBootstrapReplayGuard: RelayReplayGuard()
}
kpNoBridge := EcdhP256GenerateKeyPair()
reqNoBridge := FormatRelayPairBootstrapPacket(cfgBoot.InternetPairingCode, cfgBoot.SessionPairingCode, "android-nobridge", "PixelStage", "Android", { _relayOutSeq: 1, _relaySessionId: "boot-nb" }, "", "nonce-nb-01", kpNoBridge.pubB64)
HandleHostRelayMessage(cfgBoot, stNoBridge, mockHostWs, reqNoBridge)
bootSecret := GetRelayBootstrapSecret(cfgBoot.SessionPairingCode)
AssertTrue(stNoBridge.relayMockWs.sent.Length == 1, "Missing HostCompanionBridge emits fail-closed denial reply")
noBridgeRes := (stNoBridge.relayMockWs.sent.Length >= 1) ? UnwrapBootstrapReply(stNoBridge.relayMockWs.sent[1], cfgBoot.InternetPairingCode, bootSecret, kpNoBridge, "android-nobridge", "nonce-nb-01") : { outerOk: false, innerOk: false }
AssertTrue(noBridgeRes.outerOk && noBridgeRes.innerOk && noBridgeRes.inner.cmd = "pair_bootstrap_denied" && noBridgeRes.inner.bootstrapReason = "bridge_unavailable" && noBridgeRes.inner.obsFallbackPassword == "", "Missing HostCompanionBridge returns bridge_unavailable with zero obsPassword")
kpNoBridge.Free()

; P2-3: Exercise the real HostCompanionBridge implementation (no MockBootstrapBridge)
hbReal := HostCompanionBridge()
hbReal.cfg := cfgBoot
hbReal.state := stBoot
stBoot._hostBridgeOverride := hbReal
hbReal.AuthorizeWanBootstrap("tally-dev", "TallyTab", "Android", "K7M9P2", cfgBoot)
hbReal.SetDeviceRole("tally-dev", "Tally-Only")
hbReal.AuthorizeWanBootstrap("dir-dev", "DirectorPad", "Android", "K7M9P2", cfgBoot)
hbReal.SetDeviceRole("dir-dev", "Director")
hbReal.AuthorizeWanBootstrap("paused-dev", "PausedTab", "Android", "K7M9P2", cfgBoot)
hbReal.SetDevicePaused("paused-dev", true)
hbReal.revokedDeviceIds["revoked-dev"] := "K7M9P2"

; P0-1 / P1-5: Authorized native Presenter receives ECDH-sealed pair_bootstrap_reply -> pair_bootstrap_ok
kpAuth := EcdhP256GenerateKeyPair()
kpEavesdrop := EcdhP256GenerateKeyPair()
bootReq := FormatRelayPairBootstrapPacket(cfgBoot.InternetPairingCode, cfgBoot.SessionPairingCode, "android-auth-1", "PixelStage", "Android", { _relayOutSeq: 1, _relaySessionId: "boot-s1" }, "", "nonce-auth-01", kpAuth.pubB64)
AssertTrue(InStr(bootReq, "PSGCM2|") == 1 && !InStr(bootReq, "K7M9P2"), "pair_bootstrap request uses PSGCM2 encryption")
HandleHostRelayMessage(cfgBoot, stBoot, mockHostWs, bootReq)
AssertTrue(stBoot.relayMockWs.sent.Length >= 1 && InStr(stBoot.relayMockWs.sent[1], "PSGCM2|") == 1, "Primary responds to pair_bootstrap with PSGCM2 envelope")
bootUnwrap := UnwrapBootstrapReply(stBoot.relayMockWs.sent[1], cfgBoot.InternetPairingCode, bootSecret, kpAuth, "android-auth-1", "nonce-auth-01")
AssertTrue(bootUnwrap.outerOk && bootUnwrap.innerOk && bootUnwrap.inner.cmd = "pair_bootstrap_ok" && bootUnwrap.inner.obsFallbackDirectAllowed && bootUnwrap.inner.obsFallbackPassword == "UltraSecretObsPassword!" && bootUnwrap.inner.obsFallbackPort == 4466 && bootUnwrap.inner.obsFallbackTargetMic == "StageMic", "Authorized Presenter receives OBS password, port and mic over ECDH-sealed WAN Relay bootstrap")
eavesUnwrap := UnwrapBootstrapReply(stBoot.relayMockWs.sent[1], cfgBoot.InternetPairingCode, bootSecret, kpEavesdrop, "android-auth-1", "nonce-auth-01")
AssertTrue(eavesUnwrap.outerOk && !eavesUnwrap.innerOk, "Passive eavesdropper knowing SessionPairingCode cannot decrypt ECDH-sealed pair_bootstrap_reply")
wrongNonceUnwrap := UnwrapBootstrapReply(stBoot.relayMockWs.sent[1], cfgBoot.InternetPairingCode, bootSecret, kpAuth, "android-auth-1", "wrong-nonce")
AssertTrue(!wrongNonceUnwrap.outerOk, "Mismatched reqNonce is rejected on pair_bootstrap_reply")
kpAuth.Free()
kpEavesdrop.Free()

; Tally-Only must receive allowDirectObsFallback=false and empty obsPassword
stBoot.relayMockWs.sent := []
kpTally := EcdhP256GenerateKeyPair()
tallyReq := FormatRelayPairBootstrapPacket(cfgBoot.InternetPairingCode, cfgBoot.SessionPairingCode, "tally-dev", "TallyTab", "Android", { _relayOutSeq: 2, _relaySessionId: "boot-s2" }, "", "nonce-tally-02", kpTally.pubB64)
HandleHostRelayMessage(cfgBoot, stBoot, mockHostWs, tallyReq)
tallyUnwrap := UnwrapBootstrapReply(stBoot.relayMockWs.sent[1], cfgBoot.InternetPairingCode, bootSecret, kpTally, "tally-dev", "nonce-tally-02")
AssertTrue(tallyUnwrap.outerOk && tallyUnwrap.innerOk && tallyUnwrap.inner.cmd = "pair_bootstrap_ok" && !tallyUnwrap.inner.obsFallbackDirectAllowed && tallyUnwrap.inner.obsFallbackPassword == "", "Tally-Only never receives obsPassword over WAN Relay bootstrap")
kpTally.Free()

; Revoked deviceId receives ECDH-sealed pair_bootstrap_denied (revoked) with zero obsPassword
stBoot.relayMockWs.sent := []
kpRev := EcdhP256GenerateKeyPair()
revReq := FormatRelayPairBootstrapPacket(cfgBoot.InternetPairingCode, cfgBoot.SessionPairingCode, "revoked-dev", "OldPhone", "Android", { _relayOutSeq: 3, _relaySessionId: "boot-s3" }, "", "nonce-rev-03", kpRev.pubB64)
HandleHostRelayMessage(cfgBoot, stBoot, mockHostWs, revReq)
revUnwrap := UnwrapBootstrapReply(stBoot.relayMockWs.sent[1], cfgBoot.InternetPairingCode, bootSecret, kpRev, "revoked-dev", "nonce-rev-03")
AssertTrue(revUnwrap.outerOk && revUnwrap.innerOk && revUnwrap.inner.cmd = "pair_bootstrap_denied" && revUnwrap.inner.bootstrapReason = "revoked" && revUnwrap.inner.obsFallbackPassword == "", "Revoked device is denied WAN Relay bootstrap with zero obsPassword")
kpRev.Free()

; Existing Director deviceId cannot be claimed via pair_bootstrap
stBoot.relayMockWs.sent := []
kpDir := EcdhP256GenerateKeyPair()
dirReq := FormatRelayPairBootstrapPacket(cfgBoot.InternetPairingCode, cfgBoot.SessionPairingCode, "dir-dev", "DirectorPad", "Android", { _relayOutSeq: 4, _relaySessionId: "boot-s4" }, "", "nonce-dir-04", kpDir.pubB64)
HandleHostRelayMessage(cfgBoot, stBoot, mockHostWs, dirReq)
dirUnwrap := UnwrapBootstrapReply(stBoot.relayMockWs.sent[1], cfgBoot.InternetPairingCode, bootSecret, kpDir, "dir-dev", "nonce-dir-04")
AssertTrue(dirUnwrap.outerOk && dirUnwrap.innerOk && dirUnwrap.inner.cmd = "pair_bootstrap_denied" && dirUnwrap.inner.bootstrapReason = "director_protected" && dirUnwrap.inner.obsFallbackPassword == "", "Director deviceId cannot be claimed via WAN Relay pair_bootstrap")
kpDir.Free()

; Paused deviceId never receives obsFallback credentials (restricted like Tally-Only)
stBoot.relayMockWs.sent := []
kpPaused := EcdhP256GenerateKeyPair()
pausedReq := FormatRelayPairBootstrapPacket(cfgBoot.InternetPairingCode, cfgBoot.SessionPairingCode, "paused-dev", "PausedTab", "Android", { _relayOutSeq: 5, _relaySessionId: "boot-s5" }, "", "nonce-paused-05", kpPaused.pubB64)
HandleHostRelayMessage(cfgBoot, stBoot, mockHostWs, pausedReq)
pausedUnwrap := UnwrapBootstrapReply(stBoot.relayMockWs.sent[1], cfgBoot.InternetPairingCode, bootSecret, kpPaused, "paused-dev", "nonce-paused-05")
AssertTrue(pausedUnwrap.outerOk && pausedUnwrap.innerOk && pausedUnwrap.inner.cmd = "pair_bootstrap_ok" && !pausedUnwrap.inner.obsFallbackDirectAllowed && pausedUnwrap.inner.obsFallbackPassword == "", "Paused device never receives obsPassword over WAN Relay bootstrap")
kpPaused.Free()

; Wrong SessionPairingCode or legacy plaintext PSRELAY| bootstrap must never receive credentials
stBoot.relayMockWs.sent := []
kpBad := EcdhP256GenerateKeyPair()
badCodeReq := FormatRelayPairBootstrapPacket(cfgBoot.InternetPairingCode, "WRNG99", "android-auth-1", "PixelStage", "Android", { _relayOutSeq: 6, _relaySessionId: "boot-s6" }, "", "nonce-bad-06", kpBad.pubB64)
kpBad.Free()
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

; Passwords containing quotes and braces round-trip safely through _RelayExtractJsonObject + ECDH seal
stBoot.relayMockWs.sent := []
cfgBoot.obsPassword := 'Ultra{Secret}"Pw}!'
kpBrace := EcdhP256GenerateKeyPair()
braceReq := FormatRelayPairBootstrapPacket(cfgBoot.InternetPairingCode, cfgBoot.SessionPairingCode, "android-auth-1", "PixelStage", "Android", { _relayOutSeq: 7, _relaySessionId: "boot-s7" }, "", "nonce-brace-07", kpBrace.pubB64)
HandleHostRelayMessage(cfgBoot, stBoot, mockHostWs, braceReq)
braceUnwrap := UnwrapBootstrapReply(stBoot.relayMockWs.sent[1], cfgBoot.InternetPairingCode, bootSecret, kpBrace, "android-auth-1", "nonce-brace-07")
AssertTrue(braceUnwrap.outerOk && braceUnwrap.innerOk && braceUnwrap.inner.obsFallbackPassword == 'Ultra{Secret}"Pw}!', "obsFallback password with braces and quotes round-trips intact")
kpBrace.Free()

FileAppend("SUMMARY: PASS=" pass " FAIL=" fail "`n", "*")
ExitApp(fail > 0 ? 1 : 0)
