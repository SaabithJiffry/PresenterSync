#Requires AutoHotkey v2.0
#SingleInstance Force

OnError((err, mode) => (FileAppend("RUNTIME ERROR: " err.Message " (" err.File ":" err.Line ")`n", "*"), ExitApp(2)))

#Include ..\Lib\OBS_Network.ahk
#Include ..\Lib\GUI_Config.ahk
#Include ..\Lib\HostBridge.ahk
#Include ..\Lib\HudRenderer.ahk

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

; 1. Normalized SemVer helpers
AssertTrue(NormalizeSemVer("v10.2.0") = "10.2.0", "NormalizeSemVer strips v prefix")
AssertTrue(NormalizeSemVer("10.1.1-nightly.4") = "10.1.1", "NormalizeSemVer strips prerelease suffix")
AssertTrue(CompareNormalizedSemVer("10.1.1", "10.2.0") == -1, "CompareNormalizedSemVer orders 10.1.1 < 10.2.0")
AssertTrue(CompareNormalizedSemVer("10.2.0", "10.2.0") == 0, "CompareNormalizedSemVer equal matches 0")
AssertTrue(IsAppVersionMismatch("10.1.1", "10.2.0"), "IsAppVersionMismatch flags 10.1.1 vs 10.2.0")
AssertTrue(IsAppVersionMismatch("10.2.0", "10.2.1"), "IsAppVersionMismatch flags patch mismatch 10.2.0 vs 10.2.1")
AssertTrue(!IsAppVersionMismatch("v10.2.0", "10.2.0"), "IsAppVersionMismatch ignores identical normalized versions")
AssertTrue(!IsAppVersionMismatch("", "10.2.0"), "IsAppVersionMismatch ignores empty version")

; 2. HostCompanionBridge CheckVersionSkew detects exact SemVer skew without blocking v2 auth
skewPatch := HostCompanionBridge.CheckVersionSkew("10.2.1", 2)
AssertTrue(skewPatch.skewed, "CheckVersionSkew flags patch difference against current APP_VERSION")
skewOld := HostCompanionBridge.CheckVersionSkew("10.1.1", 2)
AssertTrue(skewOld.skewed, "CheckVersionSkew flags 10.1.1 vs 10.2.0")
skewMatch := HostCompanionBridge.CheckVersionSkew(UIConstants.APP_VERSION, 2)
AssertTrue(!skewMatch.skewed, "CheckVersionSkew reports not skewed for matching version")

; 3. Primary once-per-(deviceId + version) mismatch prompt dedup
stPrompt := { _seenVersionMismatchKeys: "" }
AssertTrue(RecordVersionMismatchPromptOnce(stPrompt, "dev-1", "10.1.1", "10.2.0"), "First mismatch for dev-1 v10.1.1 triggers prompt")
AssertTrue(!RecordVersionMismatchPromptOnce(stPrompt, "dev-1", "10.1.1", "10.2.0"), "Duplicate mismatch for dev-1 v10.1.1 is deduped within session")
AssertTrue(RecordVersionMismatchPromptOnce(stPrompt, "dev-2", "10.1.1", "10.2.0"), "Different device dev-2 triggers prompt independently")
AssertTrue(RecordVersionMismatchPromptOnce(stPrompt, "dev-1", "10.1.2", "10.2.0"), "Upgraded version for dev-1 re-triggers prompt cleanly")

; 4. Relay payload emits appVersion
cfg := { EnableWS: false, targetMicName: "Mic/Aux", InternetPairingCode: "ABC123", currentSceneName: "Main" }
stRelay := { isMuted: false, isStandby: false, recState: 0, recSeconds: 0, currentSceneName: "Main", sceneList: ["Main", "Slides"] }
relayJson := FormatRelayStatePayload(cfg, stRelay)
AssertTrue(InStr(relayJson, '"appVersion":"' UIConstants.APP_VERSION '"'), "FormatRelayStatePayload emits appVersion")

; 5. ShowSceneSwitcherPopup roots Menu on state._activeScenePopupMenu and routes selection through ExecuteHostSwitchScene
switchSpy := { target: "" }
stMenu := {
    obsConnected: true,
    currentSceneName: "Main",
    sceneList: ["Main", "Slides", "Closing"],
    _activeScenePopupMenu: "",
    obsSceneSwitchFn: (sc) => (switchSpy.target := sc, true)
}
cfgMenu := {
    EnableWS: false,
    targetMicName: "Mic/Aux",
    ShowIndicator: false,
    ShowExtraHuds: false,
    ShowRow2RecChatHud: false,
    ShowRow3StudioSceneHud: false,
    ShowZoomLayerHud: false,
    ShowStreamHud: false,
    ShowText: true,
    IndicatorScale: 1.0,
    StandbySceneName: "BRB",
    IsDarkMode: false
}
scenesOut := ShowSceneSwitcherPopup(cfgMenu, stMenu, false)
AssertTrue(IsObject(stMenu._activeScenePopupMenu) && (stMenu._activeScenePopupMenu is Menu), "ShowSceneSwitcherPopup roots active Menu on state._activeScenePopupMenu")
AssertTrue(scenesOut.Length == 3 && scenesOut[2] = "Slides", "ShowSceneSwitcherPopup populates scenes list cleanly")
okSwitch := SelectObsSceneFromPopup(cfgMenu, stMenu, "Slides")
AssertTrue(okSwitch && switchSpy.target = "Slides" && stMenu.currentSceneName = "Slides", "SelectObsSceneFromPopup routes cleanly through ExecuteHostSwitchScene")
stMenu._activeScenePopupMenu := ""
try Theme.Shutdown()

FileAppend("SUMMARY: PASS=" pass " FAIL=" fail "`n", "*")
ExitApp(fail > 0 ? 1 : 0)
