#Requires AutoHotkey v2.0
#SingleInstance Force

global g_IsTestMode := true
#Include "%A_LineFile%\..\..\Lib\Gdip.ahk"
#Include "%A_LineFile%\..\..\Lib\DiagnosticLogger.ahk"
#Include "%A_LineFile%\..\..\Lib\DualDeckSync.ahk"
#Include "%A_LineFile%\..\..\Lib\SceneFreezeMonitor.ahk"
#Include "%A_LineFile%\..\..\Lib\GUI_Config.ahk"
#Include "%A_LineFile%\..\..\Lib\WindowFit.ahk"
#Include "%A_LineFile%\..\..\Lib\HudRenderer.ahk"
#Include "%A_LineFile%\..\..\Lib\OBS_Network.ahk"
#Include "%A_LineFile%\..\..\Lib\HelpCenter.ahk"
#Include "%A_LineFile%\..\..\Lib\ControlCenter.ahk"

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

class MockSlideView {
    CurrentShowPosition := 1
    State := 1
    calls := []
    failMsg := ""
    Next() {
        if (this.failMsg != "")
            throw Error(this.failMsg)
        this.CurrentShowPosition += 1
        this.calls.Push("next")
    }
    Previous() {
        if (this.failMsg != "")
            throw Error(this.failMsg)
        this.CurrentShowPosition := Max(1, this.CurrentShowPosition - 1)
        this.calls.Push("prev")
    }
    GotoSlide(n) {
        if (this.failMsg != "")
            throw Error(this.failMsg)
        this.CurrentShowPosition := Integer(n)
        this.calls.Push("goto:" n)
    }
}

class MockSlideShowWin {
    View := ""
    __New() {
        this.View := MockSlideView()
    }
}

tmpIni := A_Temp "\PresenterSync_v1060_dd_core_" A_TickCount ".ini"
tmpJson := A_Temp "\PresenterSync_v1060_dd_bundle_" A_TickCount ".json"
try FileDelete(tmpIni)
try FileDelete(tmpJson)

cfg := Config(tmpIni)
state := OverlayState(cfg)
state.hudCfg := cfg
Theme.Init("Dark")

; 1. Default safety & normalization
AssertEq(DualDeckSync.NormalizeMode(cfg.DualDeckMode), "Off", "Default DualDeckMode is Off")
AssertEq(DualDeckSync.IsEnabled(cfg), false, "DualDeckSync disabled by default")
AssertEq(DualDeckSync.GetLabel(cfg, "A"), "Deck A", "Default Label A is generic 'Deck A'")
AssertEq(DualDeckSync.GetLabel(cfg, "B"), "Deck B", "Default Label B is generic 'Deck B'")
AssertEq(DualDeckSync.NormalizeMode("Hybrid (Local + Broadcast)"), "Hybrid", "NormalizeMode handles Hybrid label")
AssertEq(DualDeckSync.NormalizeRole("Deck B"), "DeckB", "NormalizeRole handles Deck B")

; 2. Key mapping & B blackout conflict guard
AssertEq(DualDeckSync.MapKeyToAction("{Right}"), "next", "Right maps to next")
AssertEq(DualDeckSync.MapKeyToAction("{PgDn}"), "next", "PgDn maps to next")
AssertEq(DualDeckSync.MapKeyToAction("{Space}"), "next", "Space maps to next")
AssertEq(DualDeckSync.MapKeyToAction("{Left}"), "prev", "Left maps to prev")
AssertEq(DualDeckSync.MapKeyToAction("{PgUp}"), "prev", "PgUp maps to prev")
AssertEq(DualDeckSync.MapKeyToAction("{Up}"), "prev", "Up maps to prev")
AssertEq(DualDeckSync.MapKeyToAction("b"), "blackout", "b maps to blackout")
cfg.HwMuteHotkey := "b"
AssertEq(DualDeckSync.HasBlackoutConflict(cfg), true, "Conflict detected when HwMuteHotkey == 'b'")
cfg.HwMuteHotkey := "F8"
AssertEq(DualDeckSync.HasBlackoutConflict(cfg), false, "No conflict when HwMuteHotkey != 'b'")

; 3. Multi-instance mock COM LocalDual dispatch + Link/Unlink + Nudge + GotoSlide + Resync
cfg.DualDeckMode := "LocalDual"
cfg.DualDeckLinked := true
cfg.DualDeckLabelA := "English"
cfg.DualDeckLabelB := "Sinhala"
winA := MockSlideShowWin()
winB := MockSlideShowWin()
DualDeckSync.ResetLoopShield()

res1 := DualDeckSync.DispatchAction(cfg, state, "next", "all", { mockA: winA, mockB: winB })
AssertEq(res1.localOk, true, "LocalDual linked next succeeds")
AssertEq(winA.View.CurrentShowPosition, 2, "Deck A advanced to slide 2")
AssertEq(winB.View.CurrentShowPosition, 2, "Deck B advanced to slide 2")
AssertEq(state.dualDeckSlideA, 2, "state.dualDeckSlideA updated")
AssertEq(state.dualDeckSlideB, 2, "state.dualDeckSlideB updated")

; Blackout toggle (ppSlideShowRunning=1 -> ppSlideShowBlackScreen=3)
DualDeckSync.DispatchAction(cfg, state, "blackout", "all", { mockA: winA, mockB: winB })
AssertEq(winA.View.State, 3, "Deck A toggled to blackout (3)")
AssertEq(winB.View.State, 3, "Deck B toggled to blackout (3)")
DualDeckSync.DispatchAction(cfg, state, "blackout", "all", { mockA: winA, mockB: winB })
AssertEq(winA.View.State, 1, "Deck A restored to running (1)")

; Unlinked: advancing "all" moves Deck A only; Deck B holds
DualDeckSync.ToggleLinked(cfg, state, false)
DualDeckSync.DispatchAction(cfg, state, "next", "all", { mockA: winA, mockB: winB })
AssertEq(winA.View.CurrentShowPosition, 3, "Unlinked: Deck A advanced to 3")
AssertEq(winB.View.CurrentShowPosition, 2, "Unlinked: Deck B held at 2")

; Selective nudge on Deck B + GotoSlide on both
DualDeckSync.DispatchAction(cfg, state, "next", "B", { mockA: winA, mockB: winB })
AssertEq(winB.View.CurrentShowPosition, 3, "Selective nudge B advanced Deck B to 3")
DualDeckSync.DispatchAction(cfg, state, "goto", "all", { slideIndex: 7, mockA: winA, mockB: winB })
AssertEq(winA.View.CurrentShowPosition, 7, "GotoSlide moved Deck A to 7")
AssertEq(winB.View.CurrentShowPosition, 7, "GotoSlide moved Deck B to 7")

; 4. COM busy/disconnected graceful degradation (0x80010001 / 0x800706BA)
winA.View.failMsg := "0x80010001 Call was rejected by callee"
resErr := DualDeckSync.DispatchToLocalSlot(cfg, state, "A", "next", 0, winA)
AssertEq(resErr.ok, false, "COM 0x80010001 handled gracefully without throwing")
winA.View.failMsg := "0x800706BA The RPC server is unavailable"
resRpc := DualDeckSync.DispatchToLocalSlot(cfg, state, "A", "prev", 0, winA)
AssertEq(resRpc.ok, false, "COM 0x800706BA handled gracefully without throwing")
winA.View.failMsg := ""

; 5. SceneFreezeMonitor slide stimulus hook
fst := EnsureFreezeState(state)
prevStim := fst.HasOwnProp("lastStimulusTick") ? fst.lastStimulusTick : 0
DualDeckSync.DispatchAction(cfg, state, "next", "all", { mockA: winA, mockB: winB })
AssertTrue(fst.slideAdvanceTicks.Length >= 1, "DualDeckSync notifies SceneFreezeMonitor on slide advance")

; 6. #10 Portable Preferences JSON export/import roundtrip (C3 zero secrets)
cfg.obsPassword := "TOP_SECRET_DO_NOT_EXPORT"
cfg.DualDeckMode := "Hybrid"
cfg.DualDeckLabelA := "English"
cfg.DualDeckLabelB := "Sinhala"
cfg.DualDeckCatchBlackout := true
expRes := ExportPreferencesJson(cfg, tmpJson, "PresenterSync")
AssertEq(expRes.ok, true, "ExportPreferencesJson succeeds")
rawJson := FileRead(tmpJson, "UTF-8")
AssertTrue(!InStr(rawJson, "TOP_SECRET_DO_NOT_EXPORT"), "C3: Exported JSON never leaks obsPassword")
AssertTrue(InStr(rawJson, '"DualDeckMode": "Hybrid"'), "Exported JSON includes DualDeckMode")
AssertTrue(InStr(rawJson, '"DualDeckLabelA": "English"'), "Exported JSON includes DualDeckLabelA")

cfg.DualDeckMode := "Off"
cfg.DualDeckLabelA := "Deck A"
impRes := ImportPreferencesJson(cfg, state, tmpJson, "PresenterSync")
AssertEq(impRes.ok, true, "ImportPreferencesJson succeeds")
AssertEq(cfg.DualDeckMode, "Hybrid", "Imported DualDeckMode restored")
AssertEq(cfg.DualDeckLabelA, "English", "Imported DualDeckLabelA restored")
AssertEq(cfg.obsPassword, "TOP_SECRET_DO_NOT_EXPORT", "Local obsPassword untouched by import")

; 7. Control Center Tab 3 exact 51-checkbox preservation (chkSleek replaced by CornerStyle dropdown) + Quick Search + Setup dialog
cc := ShowControlCenterWindow(cfg, state, 3)
AssertTrue(IsObject(cc) && WinExist("ahk_id " cc.Hwnd), "ControlCenter opens on Tab 3 (Pointer)")
ccChkTabCount := 0
for c in cc {
    if (c.HasOwnProp("_themeType") && c.HasOwnProp("_themeRole") && c._themeType = "Checkbox" && c._themeRole = "tabText")
        ccChkTabCount += 1
}
AssertEq(ccChkTabCount, 51, "ControlCenter preserves exact 51 tab checkboxes (test_master_suite parity)")
searchHits := FilterControlCenterSearchIndex("dual deck sinhala")
AssertTrue(searchHits.Length >= 1 && searchHits[1].tab == 3, "ControlCenter Quick Search finds Dual-Deck on Tab 3")
WinClose("ahk_id " cc.Hwnd)

ddDlg := ShowDualDeckSetupUI(cfg, state)
AssertTrue(IsObject(ddDlg) && WinExist("ahk_id " ddDlg.Hwnd), "ShowDualDeckSetupUI opens cleanly via WindowFit")
WinClose("ahk_id " ddDlg.Hwnd)

; 8. AHK v2 COM wrapper + C5 zero-leak scan on DualDeckSync.ahk
AssertEq(DualDeckSync.GetPowerPointSlideShowWindowFromHwnd(0), "", "GetPowerPointSlideShowWindowFromHwnd(0) returns empty string safely")
ddSrc := FileRead(A_ScriptDir "\..\Lib\DualDeckSync.ahk", "UTF-8")
AssertTrue(InStr(ddSrc, "ComValue(9, pDisp)") > 0 && !InStr(ddSrc, "ComObjFromPtr"), "DualDeckSync uses valid AHK v2 ComValue(9, pDisp) wrapper")
c5Pat := "i)(d:\\Programs|C:\\Users|presentersync-standards|\.agents/|implementation_plan|tasks_v10)"
AssertTrue(!RegExMatch(ddSrc, c5Pat), "C5 clean: DualDeckSync.ahk has zero forbidden disclosures")

Theme.Shutdown()
Gdip.Shutdown()
try FileDelete(tmpIni)
try FileDelete(tmpJson)
try FileAppend("PASS=" passed " FAIL=" failed "`n", "*")
ExitApp(failed > 0 ? 1 : 0)
