#Requires AutoHotkey v2.0
#SingleInstance Force

OnError((err, mode) => (FileAppend("RUNTIME ERROR: " err.Message " (" err.File ":" err.Line ")`n", "*"), ExitApp(2)))

#Include ..\Lib\WebSocket.ahk
#Include ..\Lib\UIA.ahk
#Include ..\Lib\Crypto.ahk
#Include ..\Lib\JsonCodec.ahk
#Include ..\Lib\RemoteBridgeClient.ahk
#Include ..\Lib\Gdip.ahk
#Include ..\Lib\QrCode.ahk
#Include ..\Lib\BridgePairReceiver.ahk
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

; 1. Nonce cryptographic length + uniqueness
n1 := GenerateBridgePairNonce()
n2 := GenerateBridgePairNonce()
AssertTrue(StrLen(n1) == 32 && RegExMatch(n1, "^[0-9a-f]{32}$"), "GenerateBridgePairNonce produces 128-bit hex nonce")
AssertTrue(n1 != n2, "GenerateBridgePairNonce yields unique nonces")

; 2. Real QrCode.SavePng -> DecodeFromFile round-trip on BOTH LAN & Cross-Network WAN QR PNGs
Gdip.Startup()
lanUri := "presentersync://pair?v=2&h=192.168.1.44&bp=4456&op=4455&c=K7M-9P2"
wanUri := "presentersync://pair?v=2&m=internet&wan=PS-ABC-1234&r=https%3A%2F%2Fntfy.sh"
tmpLanPng := A_Temp "\ps_test_lan_qr_" A_TickCount ".png"
tmpWanPng := A_Temp "\ps_test_wan_qr_" A_TickCount ".png"
try {
    sLan := QrCode.SavePng(lanUri, tmpLanPng, 600)
    sWan := QrCode.SavePng(wanUri, tmpWanPng, 600)
    dLan := QrCode.DecodeFromFile(tmpLanPng)
    dWan := QrCode.DecodeFromFile(tmpWanPng)
    AssertTrue(sLan.ok && dLan.ok && dLan.text = lanUri, "LAN QR PNG SavePng -> DecodeFromFile exact round-trip")
    AssertTrue(sWan.ok && dWan.ok && dWan.text = wanUri, "Cross-Network WAN QR PNG SavePng -> DecodeFromFile exact round-trip")
} finally {
    try FileDelete(tmpLanPng)
    try FileDelete(tmpWanPng)
}

; 3. Non-cloning handoff sanitization (MUST strip deviceId & sessionToken)
rawBad := JsonCodec.Parse('{"nonce":"abc","hostAddress":"192.168.1.50","bridgePort":4456,"obsPort":4455,"sessionPairingCode":"ABC-123","deviceId":"android-clone-id","sessionToken":"android-clone-tok","obsPassword":"ObsPw!"}')
san := SanitizeBridgeHandoffPayload(rawBad)
AssertTrue(IsObject(san) && !san.HasOwnProp("deviceId") && !san.HasOwnProp("sessionToken"), "SanitizeBridgeHandoffPayload strips Android deviceId and sessionToken")
AssertTrue(san.sessionPairingCode = "ABC-123" && san.obsPassword = "ObsPw!", "SanitizeBridgeHandoffPayload keeps sessionPairingCode & obsPassword")

; 4. ApplyBridgeRelayHandoffToRemote clears SessionToken & pairs as own distinct DeviceId
cfgRem := {
    DeviceId: "win-distinct-999",
    SessionToken: "old-stale-token",
    HostAddress: "",
    BridgePort: "4456",
    HostPort: "4455",
    SessionPairingCode: "",
    InternetPairingCode: "",
    RelayBaseUrl: "https://ntfy.sh",
    PairedHostUuid: "",
    TargetMicName: "Mic/Aux",
    ObsPassword: "",
    NetworkMode: "LAN",
    DirectObsFallbackAllowed: false
}
pairCalls := { devId: "", code: "" }
applyOut := ApplyBridgeRelayHandoffToRemote(cfgRem, san, (h, bp, c, dId) => (
    pairCalls.devId := dId, pairCalls.code := c,
    { ok: true, sessionToken: "win-fresh-token-1", hostsCsv: h, obsPassword: "ObsPw!", allowDirectObsFallback: true }
))
AssertTrue(applyOut.ok && pairCalls.devId = "win-distinct-999" && cfgRem.SessionToken = "win-fresh-token-1", "ApplyBridgeRelayHandoffToRemote pairs as Windows Remote distinct deviceId")

AsyncHttpPost(url, jsonBody, timeoutMs := 2500) {
    wh := ComObject("WinHttp.WinHttpRequest.5.1")
    wh.SetTimeouts(timeoutMs, timeoutMs, timeoutMs, timeoutMs)
    wh.Open("POST", url, true)
    wh.SetRequestHeader("Content-Type", "application/json")
    wh.Send(jsonBody)
    deadline := A_TickCount + timeoutMs
    while (A_TickCount < deadline) {
        try {
            if (wh.WaitForResponse(0))
                return { ok: true, status: wh.Status, body: wh.ResponseText }
        } catch as e {
            return { ok: false, status: 0, body: e.Message }
        }
        Sleep(15)
    }
    return { ok: false, status: 0, body: "timeout" }
}

; 5. Live loopback BridgePairReceiverSession: wrong nonce -> 403, valid nonce -> 200 & immediate teardown
recvSpy := { payload: "" }
sess := BridgePairReceiverSession()
started := sess.Start((p) => (recvSpy.payload := p), "", 120, 0, true)
AssertTrue(started.ok && started.port > 0 && InStr(started.uri, "presentersync-bridge://handoff?v=1"), "BridgePairReceiverSession binds ephemeral loopback port and builds handoff URI")

url := "http://127.0.0.1:" started.port "/bridge-pair"
rBad := AsyncHttpPost(url, '{"nonce":"00000000000000000000000000000000","hostAddress":"192.168.1.9","sessionPairingCode":"XYZ-123"}')
AssertTrue(rBad.ok && rBad.status == 403 && sess.running, "BridgePairReceiver rejects wrong nonce with 403 and stays active")

rOk := AsyncHttpPost(url, '{"nonce":"' started.nonce '","hostAddress":"192.168.1.9","bridgePort":4456,"obsPort":4455,"sessionPairingCode":"XYZ-123","deviceId":"should-strip","sessionToken":"should-strip"}')
AssertTrue(rOk.ok && rOk.status == 200 && !sess.running && sess.consumed, "Valid nonce returns 200 and immediately tears down single-use listener")
AssertTrue(IsObject(recvSpy.payload) && recvSpy.payload.sessionPairingCode = "XYZ-123" && !recvSpy.payload.HasOwnProp("deviceId"), "Received payload contains host code and strips Android deviceId")

rReplay := AsyncHttpPost(url, '{"nonce":"' started.nonce '","hostAddress":"192.168.1.9","sessionPairingCode":"XYZ-123"}', 900)
AssertTrue(!rReplay.ok, "Closed single-use listener refuses replay connection immediately")

; 6. M7D-I.1 HostBridge POST /pair auto-enables allowDirectObsFallback ONLY on brand-new native Presenter/Director pairs
hb := HostCompanionBridge()
hb.cfg := {
    EnableWS: true, AudioRoutingMode: 1, targetMicName: "Mic/Aux",
    obsPassword: "ObsBridgeSecret!", SessionPairingCode: "K7M-9P2",
    InternetPairingCode: "", HostUuid: "host-uuid-9"
}
hb.state := { isMuted: false }
hb.boundTcpPort := 4456
sentResp := { status: "", body: "" }
hb.DefineProp("_SendHttpResponse", { Call: (t, c, st, b) => (sentResp.status := st, sentResp.body := b) })
hb.DefineProp("SavePairedDevices", { Call: (t) => true })

; New Android Presenter -> auto-enables allowDirectObsFallback & provisions obsPassword
cliNew := { ip: "192.168.1.50", sock: 1 }
hb._HandleHttpPairRequest(cliNew, '{"code":"K7M-9P2","deviceId":"and-new-1","deviceName":"Pixel","platform":"Android"}')
AssertTrue(InStr(sentResp.status, "200") && InStr(sentResp.body, '"allowDirectObsFallback":true') && InStr(sentResp.body, "ObsBridgeSecret!"), "New native Android Presenter /pair enables Direct OBS fallback and provisions obsPassword")

; Explicit revocation MUST NOT be overridden on re-pair
hb.SetDeviceDirectObsFallback("and-new-1", false)
hb._HandleHttpPairRequest(cliNew, '{"code":"K7M-9P2","deviceId":"and-new-1","deviceName":"Pixel","platform":"Android"}')
AssertTrue(InStr(sentResp.body, '"allowDirectObsFallback":false') && !InStr(sentResp.body, "ObsBridgeSecret!"), "Explicit Direct OBS revocation is preserved across re-pair")

; New Web client -> MUST stay allowDirectObsFallback=false
cliWeb := { ip: "192.168.1.51", sock: 2 }
hb._HandleHttpPairRequest(cliWeb, '{"code":"K7M-9P2","deviceId":"web-new-1","deviceName":"Browser","platform":"Web"}')
AssertTrue(InStr(sentResp.body, '"allowDirectObsFallback":false') && !InStr(sentResp.body, "ObsBridgeSecret!"), "Web platform /pair keeps allowDirectObsFallback=false (C3)")

; New Tally-Only preset device -> MUST stay allowDirectObsFallback=false
hb.pairedDevices["tally-new-1"] := {
    deviceId: "tally-new-1", deviceName: "Tally", platform: "Android", ip: "192.168.1.52",
    transport: "Paired", token: "tok", role: "Tally-Only", trustTier: "Ephemeral Guest",
    allowDirectObsFallback: false, paused: false, expiresAt: 0
}
hb._HandleHttpPairRequest({ ip: "192.168.1.52", sock: 3 }, '{"code":"K7M-9P2","deviceId":"tally-new-1","deviceName":"Tally","platform":"Android"}')
AssertTrue(InStr(sentResp.body, '"allowDirectObsFallback":false') && !InStr(sentResp.body, "ObsBridgeSecret!"), "Tally-Only role never receives obsPassword over /pair (C3)")

; P1-01: LAN /pair returning allowDirectObsFallback=false clears any handoff obsPassword
remDenyCfg := { NetworkMode: "LAN", HostAddress: "", BridgePort: "4456", HostPort: "4455", SessionPairingCode: "", InternetPairingCode: "", RelayBaseUrl: "", PairedHostUuid: "", TargetMicName: "", ObsPassword: "stale", SessionToken: "old", DirectObsFallbackAllowed: true, FirstRun: true, DeviceId: "win-rem-deny" }
ApplyBridgeRelayHandoffToRemote(remDenyCfg, {
    networkMode: "LAN", hostAddress: "192.168.1.10", bridgePort: "4456", obsPort: "4455",
    sessionPairingCode: "K7M-9P2", internetPairingCode: "", relayBaseUrl: "",
    hostUuid: "host-uuid-1", targetMicName: "Mic/Aux", obsPassword: "LeakedFromAndroidSecret"
}, (h, p, c, d) => { ok: true, sessionToken: "tok-tally", obsPassword: "", hostsCsv: "192.168.1.10", allowDirectObsFallback: false })
AssertTrue(remDenyCfg.ObsPassword = "" && !remDenyCfg.DirectObsFallbackAllowed, "Bridge handoff clears obsPassword when Primary denies Direct OBS fallback (P1-01)")

; P1-07: ParseRelayEnvelope extracts sceneFreeze* fields and sets hasTelemetry
relayFreezePayload := FormatRelayStatePayload(
    { InternetPairingCode: "ABCD1234", ObsPassword: "pw" },
    { isMuted: false, isStandby: false, recState: 0, obsRecState: 0, confRecState: 0, recSourceTag: "", recSeconds: 0, unreadChatCount: 0, streamDropWarn: false, voiceWhileMuted: false, osMicMutedDrift: false, lowDiskWarnLevel: 0, lowDiskMb: -1, deadMicWarn: false, slideIndex: 0, slideTotal: 0, slideTitle: "", timerState: "stopped", timerRemainingSec: 600, timerPresetSec: 600, activeScene: "Camera", scenes: ["Camera"], sceneFreezeState: "frozen", sceneFreezeSource: "Cam1", sceneFreezeReason: "camera_frozen", sceneFreezeSinceMs: 123456 }
)
parsedFreeze := ParseRelayEnvelope(EncryptRelayPayload(relayFreezePayload, "ABCD1234", "pw"), "ABCD1234", "pw")
AssertTrue(IsObject(parsedFreeze) && parsedFreeze.ok && parsedFreeze.hasTelemetry && parsedFreeze.sceneFreezeState = "frozen" && parsedFreeze.sceneFreezeSource = "Cam1" && parsedFreeze.sceneFreezeReason = "camera_frozen" && parsedFreeze.sceneFreezeSinceMs == 123456, "WAN Relay ParseRelayEnvelope preserves sceneFreeze* telemetry (P1-07)")

; 7. #1 & #5: Windows Remote top-level Connection/QR tray menu, ClickCount=1, and Quick Pair card top placement
remSrc := FileRead(A_ScriptDir "\..\PresenterSync_Remote.ahk", "UTF-8")
trayPos := InStr(remSrc, "BuildRemoteTrayMenu(cfg, state) {")
traySlice := SubStr(remSrc, trayPos, 1400)
AssertTrue(InStr(traySlice, 'A_TrayMenu.Add("Connection && Pairing Settings..."') > 0
    && InStr(traySlice, 'A_TrayMenu.Default := "Connection && Pairing Settings..."') > 0
    && InStr(traySlice, 'A_TrayMenu.ClickCount := 1') > 0
    && InStr(traySlice, 'A_TrayMenu.Add("Pair via Android Phone (QR)..."') > 0
    && InStr(traySlice, 'A_TrayMenu.Add("Import Pairing QR Image..."') > 0,
    "#1/#5: BuildRemoteTrayMenu exposes top-level Connection & QR Pairing entries with single-click default")
connPos := InStr(remSrc, "ShowRemoteConnectionUI(cfg, state, isInitialBoot := false)")
connHead := SubStr(remSrc, connPos, 1500)
AssertTrue(InStr(connHead, "Quick Pair (Recommended)") > 0 && InStr(connHead, "btnPairPhone :=") > 0 && InStr(connHead, "btnImportQr :=") > 0 && InStr(connHead, "btnPasteUri :=") > 0,
    "#1: ShowRemoteConnectionUI places Quick Pair card (Phone QR / Import QR / Paste URI) right at top of dialog")

Gdip.Shutdown()
FileAppend("SUMMARY: PASS=" pass " FAIL=" fail "`n", "*")
ExitApp(fail > 0 ? 1 : 0)
