#Requires AutoHotkey v2.0
; ============================================================================
; OperatorConsole.ahk - M8.1 Non-Suspending Primary Live Operator Console
; - Dockable, capture-excluded (ProtectWindowFromCapture), work-area-clamped
;   (WindowFit.Show), and NEVER calls Theme.AcquireSuspend() so hotkeys and
;   HUDs stay 100% live while operating.
; ============================================================================

class OperatorConsole {
    static _gui := ""
    static _cfg := ""
    static _state := ""
    static _timerFn := ""
    static _ctrls := Map()
    static _rosterIds := []
    static _lastRosterFp := ""
    static _lastSceneFp := Map()

    static IsOpen() {
        return IsObject(this._gui) && this._gui.Hwnd && WinExist("ahk_id " this._gui.Hwnd)
    }

    static Toggle(cfg, state) {
        if (this.IsOpen()) {
            this.Close()
            return false
        }
        return this.Show(cfg, state)
    }

    static Close(*) {
        if (IsObject(this._timerFn))
            try SetTimer(this._timerFn, 0)
        if (IsObject(this._gui)) {
            if (IsSet(Theme))
                try Theme.UnregisterWindow(this._gui, "PresenterSync - Live Operator Console")
            try this._gui.Destroy()
        }
        this._gui := ""
        this._ctrls := Map()
        this._rosterIds := []
        this._lastRosterFp := ""
        this._lastSceneFp := Map()
    }

    static Show(cfg, state) {
        this._cfg := cfg
        this._state := state
        if (this.IsOpen()) {
            try this._gui.Show()
            this.Refresh()
            return true
        }

        g := Gui("+Resize +MaximizeBox +MinSize540x420", "PresenterSync - Live Operator Console")
        g.MarginX := 12
        g.MarginY := 10
        if (IsSet(Theme)) {
            Theme.ApplyToWindow(g)
            Theme.NamedWindows["PresenterSync - Live Operator Console"] := g
        }
        uiFont := IsSet(Theme) ? Theme.UiFont : "Segoe UI"
        g.SetFont("s9", uiFont)
        this._gui := g
        c := Map()
        this._ctrls := c

        ; 1. Broadcast Telemetry Strip
        g.SetFont("s10 Bold", uiFont)
        c["hdrStatus"] := g.AddText("x12 y10 w504 h20", "MIC: --  |  REC: IDLE  |  STREAM: OFF  |  OBS: --")
        g.SetFont("s9 Norm", uiFont)
        c["obsStats"] := g.AddText("x12 y32 w504 h18", "OBS Stats: -- fps | Render -- ms | Skipped 0")
        c["btnUnmuteOsMic"] := g.AddButton("x522 y12 w130 h30 Disabled", "OS Mic: OK")
        c["btnUnmuteOsMic"].OnEvent("Click", (*) => (
            (IsSet(UnmuteOsMicFromPrimary) ? UnmuteOsMicFromPrimary(this._cfg, this._state) : (IsSet(AudioMeter) && AudioMeter.HasMethod("SetOsMicMute") ? AudioMeter.SetOsMicMute(false) : 0)),
            this.Refresh()
        ))

        ; 2. Scene & Transition Row (y60..122)
        gbScenes := g.AddGroupBox("x12 y60 w640 h62", "Scenes & Studio Transition")
        lblProg := g.AddText("x24 y87 w56 h20", "Program:")
        c["progDrop"] := g.AddDropDownList("x84 y83 w138")
        lblPrev := g.AddText("x230 y87 w52 h20", "Preview:")
        c["prevDrop"] := g.AddDropDownList("x286 y83 w138")
        c["btnTrans"] := g.AddButton("x434 y82 w96 h26", "Transition")
        c["btnResetScene"] := g.AddButton("x536 y82 w104 h26", "Reset Scene")
        c["btnTrans"].OnEvent("Click", (*) => (IsSet(TriggerObsSceneTransition) ? TriggerObsSceneTransition(this._cfg, this._state, true) : 0, this.Refresh()))
        c["btnResetScene"].OnEvent("Click", (*) => (IsSet(ExecuteHostResetActiveScene) ? ExecuteHostResetActiveScene(this._cfg, this._state) : 0, this.Refresh()))
        c["progDrop"].OnEvent("Change", (ctrl, *) => (ctrl.Text != "" && IsSet(ExecuteHostSwitchScene) ? ExecuteHostSwitchScene(this._cfg, this._state, ctrl.Text) : 0, this.Refresh()))
        c["prevDrop"].OnEvent("Change", (ctrl, *) => (ctrl.Text != "" && IsSet(ExecuteHostSetPreviewScene) ? ExecuteHostSetPreviewScene(this._cfg, this._state, ctrl.Text) : 0, this.Refresh()))

        ; 2b. Dual-Deck Synchronized Slide Control Strip (y132..218, non-suspending)
        gbDual := g.AddGroupBox("x12 y132 w640 h86", "Dual-Deck Sync: OFF")
        c["gbDual"] := gbDual
        c["lblDeckA"] := g.AddText("x24 y157 w136 h20", "Deck A (--)")
        c["btnDeckAPrev"] := g.AddButton("x164 y154 w34 h24", "-1")
        c["btnDeckANext"] := g.AddButton("x202 y154 w34 h24", "+1")
        c["lblDeckB"] := g.AddText("x252 y157 w136 h20", "Deck B (--)")
        c["btnDeckBPrev"] := g.AddButton("x392 y154 w34 h24", "-1")
        c["btnDeckBNext"] := g.AddButton("x430 y154 w34 h24", "+1")
        c["btnDualLink"] := g.AddButton("x546 y154 w94 h24", "Unlink")
        c["btnDeckAPrev"].OnEvent("Click", (*) => (IsSet(DualDeckSync) ? DualDeckSync.NudgeDeck(this._cfg, this._state, "A", "prev") : 0, this.Refresh()))
        c["btnDeckANext"].OnEvent("Click", (*) => (IsSet(DualDeckSync) ? DualDeckSync.NudgeDeck(this._cfg, this._state, "A", "next") : 0, this.Refresh()))
        c["btnDeckBPrev"].OnEvent("Click", (*) => (IsSet(DualDeckSync) ? DualDeckSync.NudgeDeck(this._cfg, this._state, "B", "prev") : 0, this.Refresh()))
        c["btnDeckBNext"].OnEvent("Click", (*) => (IsSet(DualDeckSync) ? DualDeckSync.NudgeDeck(this._cfg, this._state, "B", "next") : 0, this.Refresh()))
        c["btnDualLink"].OnEvent("Click", (*) => (IsSet(DualDeckSync) ? DualDeckSync.ToggleLinked(this._cfg, this._state) : 0, this.Refresh()))
        lblSlideJump := g.AddText("x24 y187 w54 h20", "Slide #:")
        c["edDualSlide"] := g.AddEdit("x82 y184 w48 h24 Number", "1")
        c["btnDualGoto"] := g.AddButton("x138 y184 w82 h24", "Goto All")
        c["btnDualResync"] := g.AddButton("x228 y184 w110 h24", "Resync B->A")
        c["btnDualBlackout"] := g.AddButton("x346 y184 w104 h24", "Blackout (B)")
        c["btnDualGoto"].OnEvent("Click", (*) => (
            _sn := IsInteger(c["edDualSlide"].Value) ? Integer(c["edDualSlide"].Value) : 0,
            (IsSet(DualDeckSync) && _sn > 0 ? DualDeckSync.GotoSlideAll(this._cfg, this._state, _sn) : 0),
            this.Refresh()
        ))
        c["btnDualResync"].OnEvent("Click", (*) => (
            _rr := IsSet(DualDeckSync) ? DualDeckSync.ResyncBToA(this._cfg, this._state) : { ok: false, message: "" },
            (IsSet(ShowCaptureSafeMicroToast) && _rr.HasOwnProp("message") && _rr.message != "" ? ShowCaptureSafeMicroToast(_rr.message, 2000) : 0),
            this.Refresh()
        ))
        c["btnDualBlackout"].OnEvent("Click", (*) => (IsSet(DualDeckSync) ? DualDeckSync.DispatchLocalOrigin(this._cfg, this._state, "blackout", "all") : 0, this.Refresh()))

        ; 3. Audio, Synced Stage Timer, BRB & Panic Row (y228..322)
        gbLive := g.AddGroupBox("x12 y228 w640 h94", "Live Controls, Stage Timer & Safety")
        c["btnMic"] := g.AddButton("x24 y250 w100 h28", "Toggle Mic")
        c["btnMic"].OnEvent("Click", (*) => (IsSet(ExecuteHostRemoteToggleMute) ? ExecuteHostRemoteToggleMute(this._cfg, this._state) : 0, this.Refresh()))
        c["btnRec"] := g.AddButton("x130 y250 w88 h28", "Rec / Stop")
        c["btnRec"].OnEvent("Click", (*) => (IsSet(ExecuteHostToggleRecord) ? ExecuteHostToggleRecord(this._cfg, this._state) : 0, this.Refresh()))
        c["btnBrb"] := g.AddButton("x224 y250 w72 h28", "BRB")
        c["btnBrb"].OnEvent("Click", (*) => (IsSet(ExecuteHostToggleStandby) ? ExecuteHostToggleStandby(this._cfg, this._state) : 0, this.Refresh()))
        c["btnPanic"] := g.AddButton("x302 y250 w82 h28", "PANIC")
        c["btnPanic"].OnEvent("Click", (*) => (IsSet(ExecuteHostEmergencyPanic) ? ExecuteHostEmergencyPanic(this._cfg, this._state) : 0, this.Refresh()))
        g.SetFont("s10 Bold", uiFont)
        c["tmrLbl"] := g.AddText("x396 y255 w142 h20", "10:00 (idl)")
        g.SetFont("s9 Norm", uiFont)
        c["btnTmr"] := g.AddButton("x544 y250 w96 h28", "Start/Pause")
        c["btnTmr"].OnEvent("Click", (*) => (IsSet(PauseHostPresenterTimer) ? PauseHostPresenterTimer(this._cfg, this._state) : 0, this.Refresh()))
        ; Stage Timer Presets & Controls Row (15m / 30m / Custom / +5m / Reset / Show Overtime)
        c["btnTmr15"] := g.AddButton("x24 y286 w48 h24", "15m")
        c["btnTmr15"].OnEvent("Click", (*) => (IsSet(StartHostPresenterTimer) ? StartHostPresenterTimer(this._cfg, this._state, 900) : 0, this.Refresh()))
        c["btnTmr30"] := g.AddButton("x77 y286 w48 h24", "30m")
        c["btnTmr30"].OnEvent("Click", (*) => (IsSet(StartHostPresenterTimer) ? StartHostPresenterTimer(this._cfg, this._state, 1800) : 0, this.Refresh()))
        lblTmrMin := g.AddText("x133 y289 w50 h20", "Custom:")
        c["edTmrMin"] := g.AddEdit("x186 y286 w40 h24 Number", "20")
        c["btnTmrSet"] := g.AddButton("x230 y286 w44 h24", "Set")
        c["btnTmrSet"].OnEvent("Click", (*) => (
            _mins := IsInteger(c["edTmrMin"].Value) ? Max(1, Min(240, Integer(c["edTmrMin"].Value))) : 20,
            (IsSet(StartHostPresenterTimer) ? StartHostPresenterTimer(this._cfg, this._state, _mins * 60) : 0),
            this.Refresh()
        ))
        c["btnTmrAdd5"] := g.AddButton("x282 y286 w48 h24", "+5m")
        c["btnTmrAdd5"].OnEvent("Click", (*) => (IsSet(AddHostPresenterTimerSeconds) ? AddHostPresenterTimerSeconds(this._cfg, this._state, 300) : 0, this.Refresh()))
        c["btnTmrReset"] := g.AddButton("x336 y286 w58 h24", "Reset")
        c["btnTmrReset"].OnEvent("Click", (*) => (IsSet(ResetHostPresenterTimer) ? ResetHostPresenterTimer(this._cfg, this._state, 0) : 0, this.Refresh()))
        showOtInit := (!IsObject(state) || !state.HasOwnProp("stageTimerShowOvertime") || state.stageTimerShowOvertime)
        c["chkTmrOt"] := g.AddCheckbox("x404 y288 w140 h20" (showOtInit ? " Checked" : ""), "Show Overtime")
        c["chkTmrOt"].OnEvent("Click", (ctrl, *) => (IsSet(SetHostStageTimerOptions) ? SetHostStageTimerOptions(this._cfg, this._state, "__KEEP__", !!ctrl.Value) : 0, this.Refresh()))

        ; 4. Stage Intercom & Quick Nudges (y332..440)
        gbNudge := g.AddGroupBox("x12 y332 w640 h108", "Stage Intercom & Quick Nudges")
        c["nudgeIn"] := g.AddEdit("x24 y355 w492 h24")
        c["btnNudge"] := g.AddButton("x524 y354 w116 h26", "Send Nudge")
        c["btnNudge"].OnEvent("Click", (*) => this._SendNudge())
        c["inbox"] := g.AddEdit("x24 y386 w616 h44 ReadOnly -WantReturn", "")

        ; 5. Device Roster (y450..596)
        gbRoster := g.AddGroupBox("x12 y450 w640 h146", "Connected Remotes & Role Roster")
        c["gbRoster"] := gbRoster
        c["roster"] := g.AddListView("x24 y472 w616 h82 Grid -Multi", ["Device", "Role", "Trust", "OBS FB", "Battery / Net", "State"])
        try {
            c["roster"].ModifyCol(1, 130)
            c["roster"].ModifyCol(2, 74)
            c["roster"].ModifyCol(3, 108)
            c["roster"].ModifyCol(4, 54)
            c["roster"].ModifyCol(5, 165)
            c["roster"].ModifyCol(6, 64)
        }
        c["btnFlash"] := g.AddButton("x24 y562 w96 h26", "Flash Pill")
        c["btnPauseDev"] := g.AddButton("x128 y562 w106 h26", "Pause Input")
        c["btnRole"] := g.AddButton("x242 y562 w116 h26", "Cycle Role")
        c["btnObsFb"] := g.AddButton("x366 y562 w140 h26", "Toggle OBS Fallback")
        c["btnFlash"].OnEvent("Click", (*) => this._RosterAction("flash"))
        c["btnPauseDev"].OnEvent("Click", (*) => this._RosterAction("pause"))
        c["btnRole"].OnEvent("Click", (*) => this._RosterAction("role"))
        c["btnObsFb"].OnEvent("Click", (*) => this._RosterAction("obsfb"))

        ; Footer (y608..636)
        c["btnPreFlight"] := g.AddButton("x12 y608 w106 h28", "Pre-Flight")
        c["btnPreFlight"].OnEvent("Click", (*) => (IsSet(ShowPreFlightReadinessDialog) ? ShowPreFlightReadinessDialog(this._cfg, this._state) : 0))
        c["btnBookmark"] := g.AddButton("x124 y608 w124 h28", "Mark Edit Point")
        c["btnBookmark"].OnEvent("Click", (*) => (IsSet(ExecuteHostMarkEditPoint) ? ExecuteHostMarkEditPoint(this._cfg, this._state, "Edit Point", "Operator", false) : (IsSet(SessionTimeline) ? SessionTimeline.AddBookmark("Live Bookmark", this._state, "Operator") : 0), this.Refresh()))
        c["btnFocusConf"] := g.AddButton("x254 y608 w124 h28", "Focus Meet/Zoom")
        c["btnFocusConf"].OnEvent("Click", (*) => (IsSet(FocusConferencingWindow) ? FocusConferencingWindow(this._cfg) : 0))
        c["btnTurnover"] := g.AddButton("x384 y608 w174 h28", "End Session / Next Class")
        c["btnTurnover"].OnEvent("Click", (*) => (IsSet(ExecuteHostSessionTurnover) ? ExecuteHostSessionTurnover(this._cfg, this._state, true) : 0, this.Refresh()))
        c["btnClose"] := g.AddButton("x564 y608 w88 h28", "Close")
        c["btnClose"].OnEvent("Click", (*) => this.Close())

        if (IsSet(Theme)) {
            for _, gb in [gbScenes, gbDual, gbLive, gbNudge, gbRoster]
                Theme.RegisterControl(g, gb, "GroupBox")
            Theme.RegisterControl(g, c["hdrStatus"], "Text")
            Theme.RegisterControl(g, c["obsStats"], "Text", "muted")
            Theme.RegisterControl(g, lblProg, "Text")
            Theme.RegisterControl(g, lblPrev, "Text")
            Theme.RegisterControl(g, c["lblDeckA"], "Text")
            Theme.RegisterControl(g, c["lblDeckB"], "Text")
            Theme.RegisterControl(g, lblSlideJump, "Text")
            Theme.RegisterControl(g, c["edDualSlide"], "Edit")
            Theme.RegisterControl(g, c["tmrLbl"], "Text")
            Theme.RegisterControl(g, lblTmrMin, "Text")
            Theme.RegisterControl(g, c["edTmrMin"], "Edit")
            Theme.RegisterControl(g, c["chkTmrOt"], "Checkbox")
            Theme.RegisterControl(g, c["progDrop"], "DropDownList")
            Theme.RegisterControl(g, c["prevDrop"], "DropDownList")
            Theme.RegisterControl(g, c["nudgeIn"], "Edit")
            Theme.RegisterControl(g, c["inbox"], "Edit")
            Theme.RegisterControl(g, c["roster"], "ListView")
            for _, bk in ["btnUnmuteOsMic", "btnTrans", "btnResetScene", "btnDeckAPrev", "btnDeckANext", "btnDeckBPrev", "btnDeckBNext", "btnDualLink", "btnDualGoto", "btnDualResync", "btnDualBlackout", "btnMic", "btnRec", "btnBrb", "btnPanic", "btnTmr", "btnTmr15", "btnTmr30", "btnTmrSet", "btnTmrAdd5", "btnTmrReset", "btnNudge", "btnFlash", "btnPauseDev", "btnRole", "btnObsFb", "btnPreFlight", "btnBookmark", "btnFocusConf", "btnTurnover", "btnClose"]
                Theme.RegisterControl(g, c[bk], "Button")
            Theme.EnforceContainerZOrder(g)
        }

        if (IsSet(WindowFit)) {
            WindowFit.RegisterAnchor(g, c["hdrStatus"], {W: 1})
            WindowFit.RegisterAnchor(g, c["obsStats"], {W: 1})
            WindowFit.RegisterAnchor(g, c["btnUnmuteOsMic"], {R: 1})
            WindowFit.RegisterAnchor(g, gbScenes, {W: 1})
            WindowFit.RegisterAnchor(g, c["btnTrans"], {R: 1})
            WindowFit.RegisterAnchor(g, c["btnResetScene"], {R: 1})
            WindowFit.RegisterAnchor(g, gbDual, {W: 1})
            WindowFit.RegisterAnchor(g, c["btnDualLink"], {R: 1})
            WindowFit.RegisterAnchor(g, gbLive, {W: 1})
            WindowFit.RegisterAnchor(g, c["btnTmr"], {R: 1})
            WindowFit.RegisterAnchor(g, gbNudge, {W: 1})
            WindowFit.RegisterAnchor(g, c["nudgeIn"], {W: 1})
            WindowFit.RegisterAnchor(g, c["btnNudge"], {R: 1})
            WindowFit.RegisterAnchor(g, c["inbox"], {W: 1})
            WindowFit.RegisterAnchor(g, gbRoster, {W: 1, H: 1})
            WindowFit.RegisterAnchor(g, c["roster"], {W: 1, H: 1})
            WindowFit.RegisterAnchor(g, c["btnFlash"], {B: 1})
            WindowFit.RegisterAnchor(g, c["btnPauseDev"], {B: 1})
            WindowFit.RegisterAnchor(g, c["btnRole"], {B: 1})
            WindowFit.RegisterAnchor(g, c["btnObsFb"], {B: 1})
            WindowFit.RegisterAnchor(g, c["btnPreFlight"], {FX: 0.0, FW: 0.17, B: 1})
            WindowFit.RegisterAnchor(g, c["btnBookmark"], {FX: 0.17, FW: 0.20, B: 1})
            WindowFit.RegisterAnchor(g, c["btnFocusConf"], {FX: 0.37, FW: 0.20, B: 1})
            WindowFit.RegisterAnchor(g, c["btnTurnover"], {FX: 0.57, FW: 0.28, B: 1})
            WindowFit.RegisterAnchor(g, c["btnClose"], {FX: 0.85, FW: 0.15, B: 1})
        }

        g.OnEvent("Close", (*) => (this.Close(), 0))
        g.OnEvent("Escape", (*) => this.Close())
        if (IsSet(ProtectWindowFromCapture))
            try ProtectWindowFromCapture(g.Hwnd)

        if (IsSet(WindowFit))
            WindowFit.Show(g, "AutoSize Center")
        else
            g.Show("AutoSize Center")

        this.Refresh()
        this._timerFn := this.Refresh.Bind(this)
        SetTimer(this._timerFn, 1000)
        return true
    }

    static _SendNudge() {
        if (!this._ctrls.Has("nudgeIn"))
            return
        txt := Trim(this._ctrls["nudgeIn"].Value)
        if (txt != "" && IsSet(BroadcastHostStageNudge)) {
            BroadcastHostStageNudge(this._cfg, this._state, txt, "Operator")
            this._ctrls["nudgeIn"].Value := ""
            this.Refresh()
        }
    }

    static _RosterAction(kind) {
        global g_HostCompanionBridge
        if (!IsSet(g_HostCompanionBridge) || !IsObject(g_HostCompanionBridge) || !this._ctrls.Has("roster"))
            return
        lv := this._ctrls["roster"]
        row := lv.GetNext(0, "Focused")
        if (row <= 0)
            row := lv.GetNext(0)
        if (row <= 0)
            return
        targetId := (row <= this._rosterIds.Length) ? this._rosterIds[row] : ""
        if (targetId = "" || !g_HostCompanionBridge.pairedDevices.Has(targetId)) {
            devName := lv.GetText(row, 1)
            targetId := ""
            for devId, d in g_HostCompanionBridge.pairedDevices {
                lbl := (d.HasOwnProp("deviceName") && d.deviceName != "") ? d.deviceName : ((d.HasOwnProp("name") && d.name != "") ? d.name : devId)
                if (lbl = devName || devId = devName) {
                    targetId := devId
                    break
                }
            }
        }
        if (targetId = "" || !g_HostCompanionBridge.pairedDevices.Has(targetId))
            return
        if (kind = "flash")
            g_HostCompanionBridge.FlashDevicePill(targetId)
        else if (kind = "pause") {
            cur := g_HostCompanionBridge.pairedDevices[targetId].HasOwnProp("paused") ? !!g_HostCompanionBridge.pairedDevices[targetId].paused : false
            g_HostCompanionBridge.SetDevicePaused(targetId, !cur)
        } else if (kind = "role") {
            curR := g_HostCompanionBridge.pairedDevices[targetId].HasOwnProp("role") ? g_HostCompanionBridge.pairedDevices[targetId].role : "Presenter"
            nxt := (curR = "Tally-Only") ? "Presenter" : ((curR = "Presenter") ? "Director" : "Tally-Only")
            g_HostCompanionBridge.SetDeviceRole(targetId, nxt)
        } else if (kind = "obsfb") {
            curFb := g_HostCompanionBridge.pairedDevices[targetId].HasOwnProp("allowDirectObsFallback") ? !!g_HostCompanionBridge.pairedDevices[targetId].allowDirectObsFallback : false
            g_HostCompanionBridge.SetDeviceDirectObsFallback(targetId, !curFb)
        }
        this._lastRosterFp := ""
        this.Refresh()
    }

    static Refresh(*) {
        if (!this.IsOpen() || !IsObject(this._state))
            return
        st := this._state
        c := this._ctrls
        micTxt := (st.HasOwnProp("isMuted") && st.isMuted) ? "MUTED" : "LIVE"
        osMuted := (st.HasOwnProp("osMicMuted") && st.osMicMuted) || (st.HasOwnProp("osMicMutedDrift") && st.osMicMutedDrift)
        osTag := osMuted ? " [OS MUTE!]" : ""
        recTxt := (st.HasOwnProp("recState") && st.recState == 1) ? "REC" : ((st.HasOwnProp("recState") && st.recState == 2) ? "PAUSED" : "IDLE")
        strmTxt := (st.HasOwnProp("streamState") && st.streamState == 1) ? "LIVE" : ((st.HasOwnProp("streamState") && st.streamState == 2) ? "RECONN" : "OFF")
        obsTxt := (st.HasOwnProp("obsConnected") && st.obsConnected) ? "CONN" : "OFFLINE"
        c["hdrStatus"].Text := "MIC: " micTxt osTag "  |  REC: " recTxt "  |  STREAM: " strmTxt "  |  OBS: " obsTxt (st.HasOwnProp("isStandby") && st.isStandby ? "  [BRB]" : "") (st.HasOwnProp("isPanic") && st.isPanic ? "  [PANIC]" : "")
        if (osMuted)
            c["hdrStatus"].Opt((st.HasOwnProp("isMuted") && st.isMuted) ? "cF59E0B" : "cEF4444")
        else
            c["hdrStatus"].Opt("c" ((IsSet(Theme) && Theme.IsDarkMode()) ? UIConstants.DARK_TEXT : UIConstants.LIGHT_TEXT))
        if (c.Has("btnUnmuteOsMic")) {
            wantBtnTxt := osMuted ? "Unmute OS Mic" : "OS Mic: OK"
            if (c["btnUnmuteOsMic"].Text != wantBtnTxt)
                c["btnUnmuteOsMic"].Text := wantBtnTxt
            c["btnUnmuteOsMic"].Enabled := osMuted
        }

        fps := st.HasOwnProp("obsActiveFps") ? Round(Float(st.obsActiveFps), 1) : 0.0
        avgMs := st.HasOwnProp("obsAvgRenderMs") ? Round(Float(st.obsAvgRenderMs), 1) : 0.0
        rSk := st.HasOwnProp("obsRenderSkipped") ? Integer(st.obsRenderSkipped) : 0
        oSk := st.HasOwnProp("obsOutputSkipped") ? Integer(st.obsOutputSkipped) : 0
        c["obsStats"].Text := "OBS Stats: " fps " fps | Render " avgMs " ms | Skipped " (rSk + oSk)

        tRem := st.HasOwnProp("timerRemainingSec") ? Integer(st.timerRemainingSec) : 600
        tSt := st.HasOwnProp("timerState") ? st.timerState : "stopped"
        if (IsSet(FormatCountdownClock)) {
            dispT := (tSt = "overtime" || tRem < 0) ? ("+" FormatCountdownClock(Abs(tRem))) : FormatCountdownClock(tRem)
            c["tmrLbl"].Text := dispT " (" (tSt = "stopped" ? "idl" : SubStr(tSt, 1, 3)) ")"
            if (tSt = "overtime" || (tSt = "running" && tRem <= 60))
                c["tmrLbl"].Opt("cEF4444")
            else if (tSt = "running" && tRem <= 300)
                c["tmrLbl"].Opt("cF59E0B")
            else
                c["tmrLbl"].Opt("c" ((IsSet(Theme) && Theme.IsDarkMode()) ? UIConstants.DARK_TEXT : UIConstants.LIGHT_TEXT))
        }
        c["btnTmr"].Text := (tSt = "running" || tSt = "overtime") ? "Pause" : (tSt = "paused" ? "Resume" : "Start")

        if (IsSet(DualDeckSync) && c.Has("gbDual") && IsObject(this._cfg)) {
            ddOn := DualDeckSync.IsEnabled(this._cfg)
            ddLnk := DualDeckSync.IsLinked(this._cfg)
            ddMode := DualDeckSync.NormalizeMode(this._cfg.HasOwnProp("DualDeckMode") ? this._cfg.DualDeckMode : "Off")
            ddTitle := ddOn ? ("Dual-Deck Sync: " (ddLnk ? "LINKED" : "UNLINKED") " (" ddMode ")") : "Dual-Deck Sync: OFF (Configure in Control Center)"
            if (c["gbDual"].Text != ddTitle)
                try c["gbDual"].Text := ddTitle
            sA := st.HasOwnProp("dualDeckSlideA") && Integer(st.dualDeckSlideA) > 0 ? ("S" Integer(st.dualDeckSlideA)) : "--"
            sB := st.HasOwnProp("dualDeckSlideB") && Integer(st.dualDeckSlideB) > 0 ? ("S" Integer(st.dualDeckSlideB)) : "--"
            c["lblDeckA"].Text := DualDeckSync.GetLabel(this._cfg, "A") " (" sA ")"
            c["lblDeckB"].Text := DualDeckSync.GetLabel(this._cfg, "B") " (" sB ")"
            c["btnDualLink"].Text := ddLnk ? "Unlink" : "Link"
            for _, dk in ["btnDeckAPrev", "btnDeckANext", "btnDeckBPrev", "btnDeckBNext", "btnDualLink", "btnDualGoto", "btnDualResync", "btnDualBlackout"]
                try c[dk].Enabled := ddOn
        }

        if (st.HasOwnProp("sceneList") && IsObject(st.sceneList) && st.sceneList.Length > 0) {
            curProg := st.HasOwnProp("currentSceneName") ? st.currentSceneName : ""
            curPrev := st.HasOwnProp("previewSceneName") ? st.previewSceneName : ""
            this._SyncSceneDrop(c["progDrop"], st.sceneList, curProg, "prog")
            this._SyncSceneDrop(c["prevDrop"], st.sceneList, curPrev, "prev")
        }

        if (IsSet(GetStageNudgeHistory)) {
            hist := GetStageNudgeHistory()
            lines := ""
            for idx, item in hist {
                if (idx > 3)
                    break
                lines .= (idx > 1 ? "`r`n" : "") "[" item.sender "] " item.message
            }
            if (lines != c["inbox"].Value)
                c["inbox"].Value := lines
        }

        global g_HostCompanionBridge
        if (IsSet(g_HostCompanionBridge) && IsObject(g_HostCompanionBridge)) {
            lv := c["roster"]
            fp := ""
            rows := []
            hasLowBat := false
            for devId, d in g_HostCompanionBridge.pairedDevices {
                lbl := (d.HasOwnProp("deviceName") && d.deviceName != "") ? d.deviceName : ((d.HasOwnProp("name") && d.name != "") ? d.name : devId)
                role := d.HasOwnProp("role") ? d.role : "Presenter"
                trust := d.HasOwnProp("trustTier") ? d.trustTier : "Guest"
                fb := (d.HasOwnProp("allowDirectObsFallback") && d.allowDirectObsFallback) ? "Yes" : "No"
                health := this.FormatDeviceHealthCell(d)
                if (this.IsLowBatteryUnplugged(d))
                    hasLowBat := true
                paused := (d.HasOwnProp("paused") && d.paused) ? "Paused" : "Active"
                fp .= devId "|" lbl "|" role "|" trust "|" fb "|" health "|" paused "`n"
                rows.Push({ id: devId, lbl: lbl, role: role, trust: trust, fb: fb, health: health, paused: paused })
            }
            if (c.Has("gbRoster")) {
                rosterTitle := hasLowBat ? "Connected Remotes & Role Roster  —  ⚠ Low Podium Battery" : "Connected Remotes & Role Roster"
                try {
                    if (c["gbRoster"].Text != rosterTitle)
                        c["gbRoster"].Text := rosterTitle
                }
            }
            if (fp != this._lastRosterFp) {
                selRow := lv.GetNext(0, "Focused")
                if (selRow <= 0)
                    selRow := lv.GetNext(0)
                selDevId := (selRow > 0 && selRow <= this._rosterIds.Length) ? this._rosterIds[selRow] : ""
                lv.Delete()
                this._rosterIds := []
                newSelRow := 0
                for idx, r in rows {
                    lv.Add("", r.lbl, r.role, r.trust, r.fb, r.health, r.paused)
                    this._rosterIds.Push(r.id)
                    if (selDevId != "" && r.id = selDevId)
                        newSelRow := idx
                }
                if (newSelRow > 0)
                    try lv.Modify(newSelRow, "Select Focus Vis")
                this._lastRosterFp := fp
            }
        }
    }

    static IsLowBatteryUnplugged(dev) {
        if (!IsObject(dev))
            return false
        bat := dev.HasOwnProp("batteryPct") ? Integer(dev.batteryPct) : -1
        chg := dev.HasOwnProp("isCharging") ? !!dev.isCharging : false
        return (bat >= 0 && bat < 15 && !chg)
    }

    static FormatDeviceHealthCell(dev) {
        if (!IsObject(dev))
            return "—"
        bat := dev.HasOwnProp("batteryPct") ? Integer(dev.batteryPct) : -1
        chg := dev.HasOwnProp("isCharging") ? !!dev.isCharging : false
        net := dev.HasOwnProp("networkType") ? Trim(String(dev.networkType)) : ""
        batPart := ""
        if (bat >= 0 && bat <= 100) {
            if (chg)
                batPart := bat "% ⚡"
            else if (bat < 15)
                batPart := "⚠ " bat "%"
            else
                batPart := bat "%"
        }
        if (batPart != "" && net != "")
            return batPart " • " net
        if (batPart != "")
            return batPart
        if (net != "")
            return net
        return "—"
    }

    static _SyncSceneDrop(ctrl, scenes, selected, key := "prog") {
        try {
            fp := ""
            for idx, s in scenes
                fp .= (idx > 1 ? "|" : "") s
            if (!this._lastSceneFp.Has(key) || this._lastSceneFp[key] != fp) {
                ctrl.Delete()
                ctrl.Add(scenes)
                this._lastSceneFp[key] := fp
            }
            if (selected != "" && !SendMessage(0x0157, 0, 0, ctrl.Hwnd)) {
                if (ctrl.Text != selected)
                    ctrl.Text := selected
            }
        }
    }
}
