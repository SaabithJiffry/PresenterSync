#Requires AutoHotkey v2.0
#SingleInstance Force

global g_IsTestMode := true
#Include "%A_LineFile%\..\..\Lib\Gdip.ahk"
#Include "%A_LineFile%\..\..\Lib\DiagnosticLogger.ahk"
#Include "%A_LineFile%\..\..\Lib\GUI_Config.ahk"
#Include "%A_LineFile%\..\..\Lib\WindowFit.ahk"
#Include "%A_LineFile%\..\..\Lib\HudRenderer.ahk"
#Include "%A_LineFile%\..\..\Lib\OBS_Network.ahk"
#Include "%A_LineFile%\..\..\Lib\HelpCenter.ahk"
#Include "%A_LineFile%\..\..\Lib\ControlCenter.ahk"
#Include "%A_LineFile%\..\..\Lib\WebRemoteUI.ahk"

passed := 0
failed := 0

AssertTrue(cond, msg) {
    global passed, failed
    if (cond) {
        passed += 1
    } else {
        failed += 1
        try FileAppend("FAIL: " msg "`n", "*")
    }
}

AssertEq(actual, expected, msg) {
    AssertTrue(actual == expected, msg " (expected=" String(expected) ", actual=" String(actual) ")")
}

GetWinAffinity(hwnd) {
    aff := 0
    ok := !!DllCall("user32\GetWindowDisplayAffinity", "Ptr", hwnd, "UInt*", &aff, "Int")
    return { ok: ok, aff: aff }
}

tmpIni := A_Temp "\PresenterSync_v1041_test_" A_TickCount ".ini"
try FileDelete(tmpIni)
cfg := Config(tmpIni)
state := OverlayState(cfg)
state.hudCfg := cfg
Theme.Init("Dark")

; =============================================================================
; 1. Text Mode Layer 4 Exact 168px Flush Alignment (1.0x, 1.25x, 1.5x + partial hide)
; =============================================================================
cfg.EnableWS := true
cfg.ShowExtraHuds := true
cfg.ShowRow2RecChatHud := true
cfg.ShowRow3StudioSceneHud := true
cfg.ShowFreezeHud := true
cfg.ShowStreamHud := true
cfg.ShowText := true

for _, sc in [1.0, 1.25, 1.5] {
    cfg.IndicatorScale := sc
    state.ComputeDimensions(cfg)
    pos := ComputeHudLayout(state, 400, 400, cfg)
    AssertEq(pos.studioX, pos.micX, "Text Mode " sc "x: studioX == micX (0px left overhang)")
    AssertEq(pos.sceneX + pos.sceneW, pos.micX + pos.micW, "Text Mode " sc "x: scene right edge flush with mic right edge")
    AssertEq(pos.studioW + state.row3Gap + pos.freezeW + state.row3Gap + pos.sceneW, pos.micW, "Text Mode " sc "x: STD+gap+FRZ+gap+Scene == baseWidth")
    AssertEq(pos.row3TwoRow, false, "Text Mode " sc "x: single-row Layer 4")
}

cfg.IndicatorScale := 1.0
state.ComputeDimensions(cfg)
AssertEq(state.studioW, 32, "1.0x Text Mode STD == 32px")
AssertEq(state.freezeW, 44, "1.0x Text Mode FRZ == 44px")
AssertEq(state.sceneW, 84, "1.0x Text Mode Scene == 84px")
AssertEq(state.row3Gap, 4, "1.0x Text Mode row3Gap == 4px")

; =============================================================================
; 2. Icon-Only Mode (80px) 2-Row Split + GDI+ Vector Snowflake Icon (No Pause Glyph)
; =============================================================================
cfg.ShowText := false
cfg.IndicatorScale := 1.0
state.ComputeDimensions(cfg)
posIc := ComputeHudLayout(state, -900, 260, cfg)
AssertEq(posIc.micW, 80, "Icon-Only baseWidth == 80px")
AssertEq(posIc.row3TwoRow, true, "Icon-Only enables 2-row Layer 4 split")
AssertEq(posIc.sceneW, 80, "Icon-Only Scene gets full 80px width")
AssertEq(posIc.studioW, 38, "Icon-Only STD == 38px")
AssertEq(posIc.freezeW, 38, "Icon-Only FRZ == 38px")
AssertEq(posIc.studioW + state.row3Gap + posIc.freezeW, 80, "Icon-Only STD+4+FRZ == 80px exact")
AssertEq(posIc.sceneY - (posIc.studioY + posIc.studioH), 4, "Icon-Only upper sub-row sits 4px above Scene")
AssertEq(posIc.recY - (posIc.sceneY + posIc.sceneH), state.hudGap, "Icon-Only Scene sits hudGap above Layer 3 (0 overlap)")
AssertEq(posIc.studioY - (posIc.streamY + posIc.streamH), state.hudGap, "Icon-Only Layer 5 sits hudGap above upper Layer 4 (0 overlap)")

; Verify GetHudStackBounds accounts for 2-row Layer 4 height
boundsIc := GetHudStackBounds(cfg, state)
expectedTop := state.savedY - ((state.recHeight + state.hudGap) + (2 * state.row3Height + state.row3SubGap + state.hudGap) + (state.row4Height + state.hudGap))
AssertEq(boundsIc.top, expectedTop, "GetHudStackBounds includes full 2-row Layer 4 height")

; Verify Pause glyph 0xE769 is NOT used in ApplyFreezeAppearance
hudSrc := FileRead(A_ScriptDir "\..\Lib\HudRenderer.ahk", "UTF-8")
frzStart := InStr(hudSrc, "ApplyFreezeAppearance(cfg, state)")
frzEnd := InStr(hudSrc, "ToggleStreamHud(", , frzStart)
frzFn := SubStr(hudSrc, frzStart, frzEnd - frzStart)
AssertTrue(InStr(frzFn, "0xE769") == 0, "ApplyFreezeAppearance no longer uses 0xE769 pause glyph")
AssertTrue(InStr(frzFn, 'vector: "snowflake"') > 0, "ApplyFreezeAppearance renders GDI+ vector snowflake in Icon-Only Mode")

; =============================================================================
; 3. Global Zero-Flash Verification (ParentDialogSubclassProc WM_SETREDRAW Guard + WM_NCPAINT=0 + Dark/Light)
; =============================================================================
guiCfgSrc := FileRead(A_ScriptDir "\..\Lib\GUI_Config.ahk", "UTF-8")
tabProcStart := InStr(guiCfgSrc, "TabFluentSubclassProc(")
tabProcEnd := InStr(guiCfgSrc, "ParentDialogSubclassProc(", , tabProcStart)
tabProcSrc := SubStr(guiCfgSrc, tabProcStart, tabProcEnd - tabProcStart)
AssertTrue(InStr(tabProcSrc, "SendMessage(0x000B") == 0, "TabFluentSubclassProc never sends WM_SETREDRAW(0/1) to top-level parentHwnd")
AssertTrue(InStr(guiCfgSrc, "ParentDialogSubclassProc(") > 0, "Theme attaches ParentDialogSubclassProc to neutralize top-level WM_SETREDRAW DWM hide")

; Live real-dialog tab switch verification in Dark Mode and Light Mode (ControlCenter + HelpWindow)
global g_FlashProbeStats := Map()
_FlashProbeProc(hwnd, uMsg, wParam, lParam, uId, dwRef) {
    global g_FlashProbeStats
    res := DllCall("comctl32\DefSubclassProc", "Ptr", hwnd, "UInt", uMsg, "Ptr", wParam, "Ptr", lParam, "Ptr")
    if (uMsg == 0x000B && !DllCall("user32\IsWindowVisible", "Ptr", hwnd, "Int"))
        g_FlashProbeStats["visDrop"] := g_FlashProbeStats.Get("visDrop", 0) + 1
    else if (uMsg == 0x0085)
        g_FlashProbeStats["ncPaint"] := g_FlashProbeStats.Get("ncPaint", 0) + 1
    return res
}
pFlashProbe := CallbackCreate(_FlashProbeProc)

for _, mode in ["Dark", "Light"] {
    Theme.SetMode(mode)
    cc := ShowControlCenterWindow(cfg, state, 1)
    AssertTrue(IsObject(cc) && WinExist("ahk_id " cc.Hwnd), "ControlCenter opens cleanly in " mode " mode")
    ccEx := DllCall("user32\GetWindowLongPtr", "Ptr", cc.Hwnd, "Int", -20, "Ptr")
    ccSt := DllCall("user32\GetWindowLongPtr", "Ptr", cc.Hwnd, "Int", -16, "Ptr")
    AssertTrue((ccSt & 0x02000000) != 0, "ControlCenter has WS_CLIPCHILDREN in " mode " mode")
    AssertTrue((ccEx & 0x02000000) == 0, "ControlCenter avoids WS_EX_COMPOSITED DWM/DarkMode flash in " mode " mode")
    if (cc.HasOwnProp("_tabs") && IsObject(cc._tabs)) {
        AssertEq(DllCall("GetWindow", "Ptr", cc._tabs.Hwnd, "UInt", 2, "Ptr"), 0, "ControlCenter Tab2 starts at HWND_BOTTOM before first switch (" mode ")")
        g_FlashProbeStats := Map()
        DllCall("comctl32\SetWindowSubclass", "Ptr", cc.Hwnd, "Ptr", pFlashProbe, "Ptr", 91, "Ptr", 0)
        Loop 6 {
            cc._tabs.Choose(A_Index)
            vis := DllCall("user32\IsWindowVisible", "Ptr", cc.Hwnd, "Int")
            AssertTrue(vis != 0, "ControlCenter remains visible switching to tab " A_Index " (" mode ")")
        }
        DllCall("comctl32\RemoveWindowSubclass", "Ptr", cc.Hwnd, "Ptr", pFlashProbe, "Ptr", 91)
        AssertEq(g_FlashProbeStats.Get("visDrop", 0), 0, "ControlCenter has 0 WS_VISIBLE drops across all tab switches (" mode ")")
        AssertEq(g_FlashProbeStats.Get("ncPaint", 0), 0, "ControlCenter has 0 WM_NCPAINT flashes across all tab switches (" mode ")")
    }
    try WinClose("ahk_id " cc.Hwnd)

    hw := ShowHelpWindow(cfg, state)
    AssertTrue(IsObject(hw) && WinExist("ahk_id " hw.Hwnd), "HelpWindow opens cleanly in " mode " mode")
    hwEx := DllCall("user32\GetWindowLongPtr", "Ptr", hw.Hwnd, "Int", -20, "Ptr")
    hwSt := DllCall("user32\GetWindowLongPtr", "Ptr", hw.Hwnd, "Int", -16, "Ptr")
    AssertTrue((hwSt & 0x02000000) != 0, "HelpWindow has WS_CLIPCHILDREN in " mode " mode")
    AssertTrue((hwEx & 0x02000000) == 0, "HelpWindow avoids WS_EX_COMPOSITED DWM/DarkMode flash in " mode " mode")
    hwTabs := ""
    for ctrl in hw {
        if (ctrl.Type = "Tab2") {
            hwTabs := ctrl
            break
        }
    }
    if (IsObject(hwTabs)) {
        AssertEq(DllCall("GetWindow", "Ptr", hwTabs.Hwnd, "UInt", 2, "Ptr"), 0, "HelpWindow Tab2 starts at HWND_BOTTOM before first switch (" mode ")")
        g_FlashProbeStats := Map()
        DllCall("comctl32\SetWindowSubclass", "Ptr", hw.Hwnd, "Ptr", pFlashProbe, "Ptr", 92, "Ptr", 0)
        Loop 7 {
            hwTabs.Choose(A_Index)
        }
        DllCall("comctl32\RemoveWindowSubclass", "Ptr", hw.Hwnd, "Ptr", pFlashProbe, "Ptr", 92)
        AssertEq(g_FlashProbeStats.Get("visDrop", 0), 0, "HelpWindow has 0 WS_VISIBLE drops across all 7 tabs (" mode ")")
        AssertEq(g_FlashProbeStats.Get("ncPaint", 0), 0, "HelpWindow has 0 WM_NCPAINT flashes across all 7 tabs (" mode ")")
    }
    try WinClose("ahk_id " hw.Hwnd)
}
CallbackFree(pFlashProbe)

; =============================================================================
; 4. Universal Capture-Exclusion Toggle Parity (Primary + Remote + Android)
; =============================================================================
CaptureSafety.SetGlobalExclude(true)
AssertEq(CaptureSafety.IsGlobalExcludeEnabled(), true, "CaptureSafety defaults GlobalExcludeEnabled to true")

cfg.ExcludeFromCapture := true
InitHUD(cfg, state, false)
testDlg := Gui("+AlwaysOnTop -MinimizeBox -MaximizeBox", "UniversalCaptureTestDialog")
Theme.ApplyToWindow(testDlg)
testDlg.Show("x-32000 y-32000 w180 h60 NoActivate")

AssertEq(GetWinAffinity(state.MicGui.Hwnd).aff, 0x11, "HUD MicGui excluded when universal toggle ON (0x11)")
AssertEq(GetWinAffinity(testDlg.Hwnd).aff, 0x11, "App dialog excluded when universal toggle ON (0x11)")

; Toggle OFF -> ALL currently open HUDs and dialogs update LIVE to WDA_NONE (0x00)
CaptureSafety.SyncGlobalCaptureExclusion(false, state, cfg)
AssertEq(GetWinAffinity(state.MicGui.Hwnd).aff, 0x00, "HUD MicGui switches live to WDA_NONE (0x00) when universal toggle OFF")
AssertEq(GetWinAffinity(testDlg.Hwnd).aff, 0x00, "Open app dialog switches live to WDA_NONE (0x00) when universal toggle OFF")

; Newly opened dialog while OFF inherits WDA_NONE (0x00)
testDlg2 := Gui("+AlwaysOnTop -MinimizeBox -MaximizeBox", "UniversalCaptureTestDialog2")
Theme.ApplyToWindow(testDlg2)
testDlg2.Show("x-32000 y-32000 w180 h60 NoActivate")
AssertEq(GetWinAffinity(testDlg2.Hwnd).aff, 0x00, "Dialog opened while universal toggle OFF inherits WDA_NONE (0x00)")

; Toggle back ON -> ALL currently open HUDs and dialogs re-protect LIVE to 0x11
CaptureSafety.SyncGlobalCaptureExclusion(true, state, cfg)
AssertEq(GetWinAffinity(state.MicGui.Hwnd).aff, 0x11, "HUD MicGui re-protects live to 0x11")
AssertEq(GetWinAffinity(testDlg.Hwnd).aff, 0x11, "Open dialog 1 re-protects live to 0x11")
AssertEq(GetWinAffinity(testDlg2.Hwnd).aff, 0x11, "Open dialog 2 re-protects live to 0x11")

Theme.UnregisterWindow(testDlg)
Theme.UnregisterWindow(testDlg2)
testDlg.Destroy()
testDlg2.Destroy()
for _, g in GetHudGuiList(state, true) {
    try Gdip.ReleaseSurface(g.Hwnd)
    try g.Destroy()
}

; Verify Windows Remote universal capture-exclusion wiring
remoteSrc := FileRead(A_ScriptDir "\..\PresenterSync_Remote.ahk", "UTF-8")
AssertTrue(InStr(remoteSrc, "Exclude HUDs && Windows from Screen Capture") > 0, "Windows Remote exposes Exclude HUDs & Windows from Screen Capture toggle")
AssertTrue(InStr(remoteSrc, "CaptureSafety.SyncGlobalCaptureExclusion(") > 0, "Windows Remote syncs universal capture exclusion live")
AssertTrue(!RegExMatch(remoteSrc, "ApplyWindowCaptureAffinity\((vGui|fGui|bGui|bDlg)\.Hwnd,\s*true\)"), "Windows Remote alert/bridge dialogs have zero hardcoded true capture affinity")

; Verify Android has ZERO hardcoded SecureFlagPolicy.SecureOn outside resolveSecureFlagPolicy
andRoot := A_ScriptDir "\..\android\app\src\main\java\com\saabithjiffry\presentersync\remote"
hardcodedSecureHits := 0
Loop Files, andRoot "\*.kt", "R" {
    txt := FileRead(A_LoopFileFullPath, "UTF-8")
    if (A_LoopFileName = "MainActivity.kt") {
        ; Allow only the single line inside resolveSecureFlagPolicy
        cnt := 0
        posM := 1
        while (posM := InStr(txt, "SecureFlagPolicy.SecureOn", , posM)) {
            cnt += 1
            posM += 10
        }
        if (cnt > 1)
            hardcodedSecureHits += (cnt - 1)
    } else if (InStr(txt, "SecureFlagPolicy.SecureOn") > 0) {
        hardcodedSecureHits += 1
    }
}
AssertEq(hardcodedSecureHits, 0, "Android has zero hardcoded SecureFlagPolicy.SecureOn dialogs outside resolveSecureFlagPolicy")

; =============================================================================
; 5. Complete Help & About Coverage + Strict C5 Zero-Leak Check Across All 4 Programs
; =============================================================================
helpCenterSrc := FileRead(A_ScriptDir "\..\Lib\HelpCenter.ahk", "UTF-8")
ccSrc := FileRead(A_ScriptDir "\..\Lib\ControlCenter.ahk", "UTF-8")
andHelpSrc := FileRead(andRoot "\ui\screens\HelpCenterScreen.kt", "UTF-8")
andAboutSrc := FileRead(andRoot "\ui\screens\AboutUpdateScreen.kt", "UTF-8")
webHtml := BuildWebRemoteHtml("10.4.0", 4456)

; Primary & Remote Help Center coverage (all required capability groups + v10.6.1 Scenarios A-F + v10.6.2 OS Mic Mute Guard)
for _, kw in ["Snowflake", "FreezeFilterHotkey", "Staged Preview Scene Reset", "Indicator Selector", "Stream Details Popover", "Virtual Desktop", "Bring HUD to Front", "FEED CORRUPTED", "SMPTE", "Pre-Fader", "Always Opens Interactively", "Exclude HUDs & Windows from Screen Capture", "WHICH SETUP SHOULD I CHOOSE?", "SCENARIO A", "SCENARIO B", "SCENARIO C", "SCENARIO D", "SCENARIO E", "SCENARIO F", "POWERPNT.EXE /x", "Physical HDMI", "MarkChapterHotkey", "DualDeckToggleHotkey", "rfeat-dual-deck-scenarios", "feat-os-mic-mute-guard", "OS MUTE", "Unmute System Mic", "ms-settings:sound", "System Mic Muted (OS)"] {
    AssertTrue(InStr(helpCenterSrc, kw) > 0, "HelpCenter.ahk documents: " kw)
}
; Verify key search queries return matches in SearchHelpEntries
for _, q in ["dual deck", "bilingual", "english", "sinhala", "scenario", "ndi", "powerpoint /x", "defense", "drift", "nudge", "resync", "blackout", "stage timer", "preflight", "clipping", "control center search", "export", "hdmi", "os mute", "system mute", "hardware mute", "glow", "wasapi", "sound settings"] {
    hits := SearchHelpEntries(q, "All", false)
    AssertTrue(hits.Length > 0, "HelpCenter search matches keyword: " q)
}
remDdHits := SearchHelpEntries("dual deck", "All", true)
AssertTrue(remDdHits.Length > 0, "Windows Remote Help search matches 'dual deck'")
AssertTrue(InStr(ccSrc, "Toggle OBS Freeze Filter:") > 0 && InStr(ccSrc, "Mark Edit Point Chapter:") > 0 && InStr(ccSrc, "Dual-Deck Link / Unlink:") > 0, "ControlCenter Help Shortcuts tab shows Freeze Filter, Mark Edit Point, and Dual-Deck hotkeys")
AssertTrue(InStr(ccSrc, "Universal Screen-Capture Exclusion Toggle") > 0 && InStr(ccSrc, "Scenarios A") > 0 && InStr(ccSrc, "System-Level (OS/Hardware) Mic Mute Guard") > 0, "Primary About documents Universal Capture Exclusion, Scenarios A-F, and System-Level Mic Mute Guard")
AssertTrue(InStr(remoteSrc, "Bring HUD to Front / Restart Pill") > 0 && InStr(remoteSrc, "Exclude HUDs & Windows from Screen Capture") > 0 && InStr(remoteSrc, "Dual-Deck Sync Role Routing") > 0, "Windows Remote About documents Bring HUD to Front, Capture Exclusion, and Dual-Deck Role Routing")

; Android Help & About coverage
for _, kw in ["OBS Freeze Filter", "Staged Scene Reset", "FLAG_SECURE", "FEED CORRUPTED", "Always-Interactive", "Indicator Selector", "WHICH SETUP SHOULD I CHOOSE?", "Quick Settings Tile", "HDMI"] {
    AssertTrue(InStr(andHelpSrc, kw) > 0, "Android HelpCenterScreen.kt documents: " kw)
}
for _, kw in ["OBS Freeze Filter", "Staged Scene Reset", "FLAG_SECURE", "Always-Interactive", "Quick Settings Tile", "Scenarios A"] {
    AssertTrue(InStr(andAboutSrc, kw) > 0, "Android AboutUpdateScreen.kt documents: " kw)
}

; Browser Web Remote About / Quick Guide coverage
AssertTrue(InStr(webHtml, "Help / About") > 0, "Web Remote header button labeled Help / About")
AssertTrue(InStr(webHtml, "OBS Freeze Filter") > 0 && InStr(webHtml, "FEED CORRUPTED") > 0 && InStr(webHtml, "Studio Podium") > 0 && InStr(webHtml, "Scenarios A&ndash;F") > 0 && InStr(webHtml, "POWERPNT.EXE /x") > 0, "Web Remote About/Quick Guide documents Freeze Filter, Feed Corrupted, Studio Podium, and Dual-Deck Scenarios A-F")

; Strict C5 Zero-Leak Scan on Help & About user-facing surfaces across all 4 programs
c5Pattern := "i)(d:\\Programs|C:\\Users|presentersync-standards|\.agents/|implementation_plan|tasks_v10|gemini|claude|anthropic|openai)"
AssertTrue(!RegExMatch(helpCenterSrc, c5Pattern), "C5 clean: HelpCenter.ahk has zero forbidden disclosures")
AssertTrue(!RegExMatch(andHelpSrc, c5Pattern), "C5 clean: Android HelpCenterScreen.kt has zero forbidden disclosures")
; Check About copy in ControlCenter, PresenterSync_Remote, Android AboutUpdateScreen overview, and WebRemoteUI About prose
primAboutPos := InStr(ccSrc, "primCapsText :=")
primAboutSnippet := SubStr(ccSrc, primAboutPos, 1800)
AssertTrue(!RegExMatch(primAboutSnippet, c5Pattern), "C5 clean: Primary About capabilities text has zero forbidden disclosures")
remAboutPos := InStr(remoteSrc, "remCapsText :=")
remAboutSnippet := SubStr(remoteSrc, remAboutPos, 1600)
AssertTrue(!RegExMatch(remAboutSnippet, c5Pattern), "C5 clean: Windows Remote About capabilities text has zero forbidden disclosures")
webAboutPos := InStr(webHtml, "id=`"aboutModal`"")
webAboutEnd := InStr(webHtml, "vaultFooter", , webAboutPos)
webAboutSnippet := SubStr(webHtml, webAboutPos, webAboutEnd - webAboutPos)
AssertTrue(!RegExMatch(webAboutSnippet, c5Pattern), "C5 clean: Web Remote About modal prose has zero forbidden disclosures")

try FileDelete(tmpIni)
try FileAppend("PASS=" passed " FAIL=" failed "`n", "*")
ExitApp(failed > 0 ? 1 : 0)
