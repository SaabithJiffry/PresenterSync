; ==============================================================================
; Test Suite: test_v1030_security_hardening.ahk
; Description: Regression tests for Milestone 1 security hardening:
;   - F-10: Windows Remote explicit revocation secret wipe
;   - F-12a: Web Remote explicit revocation skips lastCode auto-retry
;   - F-19: Windows Remote client-side Tally-Only RBAC enforcement
; ==============================================================================

#Requires AutoHotkey v2.0
#SingleInstance Force
SetTimer(() => ExitApp(124), -45000)
OnError((err, mode) => (FileAppend("UNHANDLED_ERR: " err.Message " (" err.What ") at " err.File ":" err.Line "`n", "*"), ExitApp(1)))

#Include "%A_LineFile%\..\..\Lib\WebSocket.ahk"
#Include "%A_LineFile%\..\..\Lib\Crypto.ahk"
#Include "%A_LineFile%\..\..\Lib\Gdip.ahk"
#Include "%A_LineFile%\..\..\Lib\UIA.ahk"
#Include "%A_LineFile%\..\..\Lib\QrCode.ahk"
#Include "%A_LineFile%\..\..\Lib\OBS_Network.ahk"
#Include "%A_LineFile%\..\..\Lib\GUI_Config.ahk"
#Include "%A_LineFile%\..\..\Lib\HostBridge.ahk"
#Include "%A_LineFile%\..\..\Lib\WebRemoteUI.ahk"

global g_IsTestMode := true
rootDir := A_ScriptDir "\.."

passed := 0
failed := 0

AssertTrue(cond, label, detail := "") {
    global passed, failed
    if (cond) {
        passed++
        try FileAppend("[PASS] " label "`n", "*")
    } else {
        failed++
        try FileAppend("[FAIL] " label (detail != "" ? " — " detail : "") "`n", "*")
    }
}

; 1. F-12a: Verify Web Remote JS skips staleCodeRetried auto-retry and clears lastCode on explicit revocation
html := BuildWebRemoteHtml("StudioPC", "Mic/Aux")
AssertTrue(InStr(html, "isExplicitRevoke=/unpaired|revoked/i.test(errStr)") > 0, "F-12a: Web Remote auth_error checks isExplicitRevoke (/unpaired|revoked/i)")
AssertTrue(InStr(html, "if(!isExplicitRevoke&&!staleCodeRetried&&lastCode&&tok)") > 0, "F-12a: Web Remote gates pairing-code auto-retry with !isExplicitRevoke")
AssertTrue(InStr(html, 'if(isExplicitRevoke)lastCode=""') > 0, "F-12a: Web Remote clears lastCode on explicit revocation")

; 2. F-10 & F-19: Verify Windows Remote revocation wipe + Tally-Only client guards
remSrc := FileRead(rootDir "\PresenterSync_Remote.ahk", "UTF-8")

; F-10 check on HandleRemoteObsMessage auth_error
AssertTrue(
    InStr(remSrc, 'if (isExplicitRevoke)') > 0
    && InStr(remSrc, 'cfg.SessionToken := ""') > 0
    && InStr(remSrc, 'cfg.ObsPassword := ""') > 0
    && InStr(remSrc, 'cfg.DirectObsFallbackAllowed := false') > 0
    && InStr(remSrc, 'try cfg.Write("Connection", "ObsPassword", "")') > 0
    && InStr(remSrc, 'try cfg.WriteBool("Connection", "DirectObsFallbackAllowed", false)') > 0,
    "F-10: Windows Remote auth_error wipes SessionToken, ObsPassword, DirectObsFallbackAllowed on isExplicitRevoke"
)

; F-19 check across all mutating Remote surfaces
for _, fnName in ["SendRemoteBridgeDeckCommand", "SendRemoteSwitchScene", "ShowRemoteSceneSwitcherMenu", "SendRemoteTimerCommand", "SendRemoteStageNudge", "OnRemoteClickerMute"] {
    pos := InStr(remSrc, fnName "(")
    AssertTrue(pos > 0, "F-19: Found " fnName " in PresenterSync_Remote.ahk")
    slice := SubStr(remSrc, pos, 950)
    AssertTrue(InStr(slice, "IsRemoteReadOnlyRole(cfg, state)") > 0, "F-19: " fnName " enforces IsRemoteReadOnlyRole(cfg, state)")
}

; 3. P0-1 & P1-4: HostBridge RevokeEphemeralGuests explicit revocation, WS revoked auth_error, and Tally-Only Direct OBS denial
hbIni := A_Temp "\PresenterSync_sec_hb_" A_TickCount ".ini"
try FileDelete(hbIni)
cfgHb := { SessionPairingCode: "ABC-123", obsPassword: "ObsSecret!", targetMicName: "Mic/Aux", EnableWS: true, PairedDevicesJson: "", BridgePairedFile: "" }
stHb := { isMuted: false, isStandby: false, currentSceneName: "Main" }
hb := HostCompanionBridge()
hb.cfg := cfgHb
hb.state := stHb
hb.running := true
sentFrames := []
hb.DefineProp("_QueueWsFrame", { Call: (this, cli, op, payload) => sentFrames.Push(payload) })
hb.DefineProp("_FlushSendQueue", { Call: (this, cli) => true })
hb.DefineProp("SavePairedDevices", { Call: (this) => true })

; Pair ephemeral guest and promote to Direct OBS fallback, then demote to Tally-Only (P1-4)
hb.pairedDevices["guest-1"] := { deviceId: "guest-1", deviceName: "Board", platform: "Android", token: "tok-g1", role: "Presenter", trustTier: "Ephemeral Guest", allowDirectObsFallback: true, paused: false, expiresAt: 0, connected: true }
hb.validTokens["tok-g1"] := "guest-1"
cliG1 := { sock: 101, kind: "ws", ip: "127.0.0.1", authenticated: true, deviceId: "guest-1", role: "Presenter", allowDirectObsFallback: true }
hb.clients[101] := cliG1

hb.SetDeviceRole("guest-1", "Tally-Only")
AssertTrue(!hb.pairedDevices["guest-1"].allowDirectObsFallback, "P1-4: SetDeviceRole('Tally-Only') forces allowDirectObsFallback=false")
lastPush := sentFrames.Length > 0 ? sentFrames[sentFrames.Length - 1] : ""
hasDeniedObsFb := false
for _, pf in sentFrames {
    if (InStr(pf, '"type":"obs_fallback_update"') && InStr(pf, '"directObsAllowed":false') && !InStr(pf, "ObsSecret!"))
        hasDeniedObsFb := true
}
AssertTrue(hasDeniedObsFb, "P1-4: _PushPolicyUpdateToDevice strips obsPassword and disables directObsAllowed on Tally-Only demotion")
hb.SetDeviceDirectObsFallback("guest-1", true)
AssertTrue(!hb.pairedDevices["guest-1"].allowDirectObsFallback, "P1-4: SetDeviceDirectObsFallback refuses enabling Direct OBS on Tally-Only device")

; RevokeEphemeralGuests must send auth_error with unpaired/revoked and mark revokedDeviceIds (P0-1)
sentFrames := []
revCount := hb.RevokeEphemeralGuests()
AssertTrue(revCount == 1 && hb.revokedDeviceIds.Has("guest-1"), "P0-1: RevokeEphemeralGuests unpairs & records revokedDeviceIds")
sentRevokeAuthErr := false
for _, pf in sentFrames {
    if (InStr(pf, '"type":"auth_error"') && RegExMatch(pf, "i)unpaired|revoked"))
        sentRevokeAuthErr := true
}
AssertTrue(sentRevokeAuthErr, "P0-1: RevokeEphemeralGuests sends explicit revocation auth_error instead of plain disconnected")

; Subsequent WS reconnect by revoked deviceId with stale token OR session code must return explicit revoked auth_error (P0-1)
cliReconn1 := { sock: 102, kind: "ws", ip: "127.0.0.1", authenticated: false, deviceId: "", sendBuf: Buffer(0), sendLen: 0, rxBuf: Buffer(0), rxLen: 0 }
okTok := hb._TryAuthenticateWsClient(cliReconn1, "tok-g1", "", "guest-1", "Board", "Android")
AssertTrue(!okTok && InStr(StrLower(cliReconn1.lastAuthError), "revoked"), "P0-1: WS stale token reconnect from revoked deviceId sets explicit revoked lastAuthError")
okCode := hb._TryAuthenticateWsClient(cliReconn1, "", "ABC-123", "guest-1", "Board", "Android")
AssertTrue(!okCode && InStr(StrLower(cliReconn1.lastAuthError), "revoked"), "P0-1: WS pairing code reconnect from revoked deviceId sets explicit revoked lastAuthError")

FileAppend("test_v1030_security_hardening Summary: " passed " passed, " failed " failed.`n", "*")
ExitApp(failed > 0 ? 1 : 0)
