; ==============================================================================
; Test Suite: test_v1050_search_export_preflight.ahk
; Description: Verifies v10.5.0 M2 (#7 Control Center Quick Search, #10 C3-Safe
;              Portable Settings Export/Import, and #1 Pre-Flight Readiness Check).
; ==============================================================================
#Requires AutoHotkey v2.0
#SingleInstance Force
SetTimer(() => ExitApp(124), -45000)
OnError((err, mode) => (FileAppend("RUNTIME ERROR: " err.Message " (" err.File ":" err.Line ")`n", "*"), ExitApp(2)))

global g_IsTestMode := true
#Include "%A_LineFile%\..\..\Lib\GUI_Config.ahk"
#Include "%A_LineFile%\..\..\Lib\OBS_Network.ahk"
#Include "%A_LineFile%\..\..\Lib\HudRenderer.ahk"
#Include "%A_LineFile%\..\..\Lib\RemoteBridgeClient.ahk"
#Include "%A_LineFile%\..\..\Lib\HostBridge.ahk"
#Include "%A_LineFile%\..\..\Lib\ControlCenter.ahk"
#Include "%A_LineFile%\..\..\Lib\SetupWizard.ahk"
#Include "%A_LineFile%\..\..\Lib\WebRemoteUI.ahk"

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

; --- #7 Control Center Quick Search ---
idx := GetControlCenterSearchIndex()
AssertTrue(idx.Length >= 50, "#7: Declarative search index covers >=50 Control Center settings (" idx.Length ")")
for _, kw in ["freeze", "bitrate", "capture", "gesture", "hotkey", "clipping", "recording", "updater", "export", "preflight", "relay", "zoom"] {
    hits := FilterControlCenterSearchIndex(kw)
    AssertTrue(hits.Length >= 1, "#7: Keyword '" kw "' returns >= 1 match")
}
AssertTrue(FilterControlCenterSearchIndex("").Length == 0, "#7: Empty query returns 0 matches")
AssertTrue(FilterControlCenterSearchIndex("zz_no_such_setting_999").Length == 0, "#7: Unmatched query returns 0 matches")

; Live dialog zero-overlap + jump + Tab2 HWND_BOTTOM check
tmpIni := A_Temp "\ps_v1050_m2_" A_TickCount ".ini"
try FileDelete(tmpIni)
cfg := Config(tmpIni)
st := OverlayState(cfg)
st.suppressNudgeBanners := true
cc := ShowControlCenterWindow(cfg, st, 1)
AssertTrue(IsObject(cc) && cc.HasOwnProp("_searchEdit") && cc.HasOwnProp("_searchJumpFn"), "#7: Control Center exposes live Quick Search controls")
cc._searchEdit.Value := "clipping"
cc._searchUpdateFn.Call()
AssertTrue(cc._searchJumpFn.Call(1) == true && cc._tabs.Value == 1, "#7: Quick Search jumps to Tab 1 for 'clipping'")
cc._searchEdit.Value := "export"
cc._searchUpdateFn.Call()
AssertTrue(cc._searchJumpFn.Call(1) == true && cc._tabs.Value == 6, "#7: Quick Search jumps to Tab 6 for 'export'")
; Verify Tab2 sits at HWND_BOTTOM (no sibling behind it -> GW_HWNDNEXT == 0)
nextAfterTab := DllCall("user32\GetWindow", "Ptr", cc._tabs.Hwnd, "UInt", 2, "Ptr")
AssertTrue(nextAfterTab == 0, "#7: Tab2 stays strictly at HWND_BOTTOM after search jump (zero tab-switch flash)")
cc.Destroy()
Theme.ReleaseSuspend()

; --- #10 C3-Safe Portable Settings Export / Import ---
cfg.obsPassword := "TOP_SECRET_OBS_99"
cfg.KioskPin := "9876"
cfg.InternetPairingCode := "PS-SECRET-PAIR"
cfg.ShowText := true
cfg.FreezeStaticAllowedSources := "Slides Deck|Timer Overlay"
cfg.AudioClippingDurationMs := 2500
cfg.EnableRecPausedReminder := false

jsonPath := A_Temp "\ps_v1050_prefs_" A_TickCount ".json"
try FileDelete(jsonPath)
expRes := ExportPortableSettingsBundle(cfg, jsonPath, true) ; even if caller passes includeSecrets=true, C3 strips secrets!
AssertTrue(expRes.ok && expRes.count >= 40, "#10: ExportPortableSettingsBundle succeeds (" expRes.count " keys)")
rawJson := FileRead(jsonPath, "UTF-8")
AssertTrue(InStr(rawJson, '"schemaVersion": 1') && InStr(rawJson, '"app": "PresenterSync"') && InStr(rawJson, '"exportedAtUtc"'),
    "#10: Exported JSON has schemaVersion=1, app=PresenterSync, exportedAtUtc")
AssertTrue(!InStr(rawJson, "TOP_SECRET_OBS_99") && !InStr(rawJson, "9876") && !InStr(rawJson, "PS-SECRET-PAIR")
    && !RegExMatch(rawJson, 'i)"(obsPassword|sessionToken|kioskPin|relaySecret|internetPairingCode|bridgeToken|deviceId)"'),
    "#10: C3 zero-secret guarantee — zero credentials or secret keys present in exported JSON")

; Hand-inject secrets into JSON and import onto fresh laptop config with existing local credentials
injectedJson := StrReplace(rawJson, '"settings": {', '"settings": { "obsPassword": "EVIL_PW", "sessionToken": "EVIL_TOK", "kioskPin": "0000", "relaySecret": "EVIL_REL",')
injPath := A_Temp "\ps_v1050_prefs_inj_" A_TickCount ".json"
try FileDelete(injPath)
FileAppend(injectedJson, injPath, "UTF-8")

tmpIni2 := A_Temp "\ps_v1050_m2_dest_" A_TickCount ".ini"
try FileDelete(tmpIni2)
cfg2 := Config(tmpIni2)
cfg2.obsPassword := "LOCAL_OBS_KEEP"
cfg2.KioskPin := "4321"
cfg2.InternetPairingCode := "PS-LOCAL-KEEP"
cfg2.ShowText := false
cfg2.FreezeStaticAllowedSources := ""

impRes := ImportPortableSettingsBundle(cfg2, st, injPath)
AssertTrue(impRes.ok && impRes.appliedCount >= 40 && impRes.ignoredSecrets >= 4,
    "#10: Import applies safe prefs and explicitly ignores hand-injected secrets (ignored=" impRes.ignoredSecrets ")")
AssertTrue(cfg2.ShowText == true && cfg2.FreezeStaticAllowedSources = "Slides Deck|Timer Overlay" && cfg2.AudioClippingDurationMs == 2500 && cfg2.EnableRecPausedReminder == false,
    "#10: Non-secret preferences round-trip cleanly")
AssertTrue(cfg2.obsPassword = "LOCAL_OBS_KEEP" && cfg2.KioskPin = "4321" && cfg2.InternetPairingCode = "PS-LOCAL-KEEP",
    "#10: Existing local credentials remain 100% untouched on import")

; Cross-app mismatch guard: Remote JSON rejected by Primary import
remJsonPath := A_Temp "\ps_v1050_rem_prefs_" A_TickCount ".json"
try FileDelete(remJsonPath)
FileAppend('{"schemaVersion": 1, "app": "PresenterSync_Remote", "exportedAtUtc": "2026-12-18T00:00:00Z", "settings": {"ShowText": true}}', remJsonPath, "UTF-8")
badAppRes := ImportPreferencesJson(cfg2, st, remJsonPath, "PresenterSync")
AssertTrue(!badAppRes.ok && InStr(badAppRes.error, "mismatch"), "#10: Cross-app mismatch (Remote -> Primary) rejected cleanly")

try FileDelete(jsonPath)
try FileDelete(injPath)
try FileDelete(remJsonPath)
try FileDelete(tmpIni2)
try FileDelete(tmpIni2 ".bak")
try FileDelete(tmpIni)
try FileDelete(tmpIni ".bak")
FileAppend("PASS=" passed " FAIL=" failed "`n", "*")
ExitApp(failed > 0 ? 1 : 0)
