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

FileAppend("test_v1030_security_hardening Summary: " passed " passed, " failed " failed.`n", "*")
ExitApp(failed > 0 ? 1 : 0)
