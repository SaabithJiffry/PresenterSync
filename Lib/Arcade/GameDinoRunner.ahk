; ==============================================================================
; Module: GameDinoRunner.ahk
; Description: Endless runner overlay module (Ctrl+Alt+Shift+R, "dino").
;              Variable-height jump, jump buffer (100ms), coyote time (80ms),
;              duck / fast-fall, fair gap formula, inset forgiving hitboxes,
;              flying obstacles, 100-pt milestone chime/flash, and "dino" score.
; ==============================================================================

#Include "%A_LineFile%\..\..\HudArcadeBase.ahk"

class GameDinoRunner {
    static IsActive := false
    static Phase := "idle" ; "idle" | "playing" | "paused" | "gameover"
    static WORLD_W := 720.0
    static WORLD_H := 260.0
    static GROUND_Y := 214.0
    static DINO_X := 76.0
    static STAND_W := 40.0
    static STAND_H := 48.0
    static DUCK_W := 54.0
    static DUCK_H := 26.0
    static JUMP_VY := -640.0
    static GRAVITY := 1950.0
    static CUTOFF_GRAV_MUL := 2.6
    static FAST_FALL_GRAV_MUL := 3.4
    static COYOTE_SEC := 0.080
    static JUMP_BUFFER_SEC := 0.100
    static BASE_SPEED := 315.0
    static MAX_SPEED := 680.0
    static HITBOX_INSET_X := 6.0
    static HITBOX_INSET_Y := 5.0

    static _surf := ""
    static _cfg := ""
    static _state := ""
    static _savedPolling := ""
    static _boundHotkeys := []
    static _tickFn := ""
    static _lastUs := 0.0
    static _headless := false

    static _dinoY := 166.0 ; top of stand box (GROUND_Y - STAND_H)
    static _dinoVy := 0.0
    static _onGround := true
    static _jumpHeld := false
    static _duckHeld := false
    static _coyoteTimer := 0.0
    static _jumpBufferTimer := 0.0
    static _legTimer := 0.0
    static _legFrame := 0

    static _speed := 315.0
    static _distance := 0.0
    static _score := 0
    static _highScore := 0
    static _lastMilestone := 0
    static _milestoneTimer := 0.0
    static _milestoneText := ""
    static _nextGapDist := 260.0
    static _distSinceSpawn := 0.0
    static _groundOffset := 0.0

    static _obstacles := []
    static _clouds := []
    static _stars := []

    static Toggle(cfg, state) {
        if (this.IsActive)
            this.Stop()
        else
            this.Start(cfg, state)
        return true
    }

    static Start(cfg, state, headless := false) {
        if (this.IsActive)
            return false
        this._cfg := cfg
        this._state := state
        this._headless := !!headless
        this._surf := HudArcadeBase.CreateSurface({
            interactiveMouse: false,
            title: "PresenterSyncDinoRunner",
            headless: this._headless
        })
        if (!IsObject(this._surf))
            return false

        this.IsActive := true
        HudArcadeBase.RegisterActiveGame(this, "dino")
        this._highScore := HudArcadeBase.LoadHighScore(cfg, "dino")
        this._ResetMatch()

        if (!this._headless) {
            this._savedPolling := HudArcadeBase.PauseHostPolling(state)
            HudArcadeBase.BeginHighResTimer()
            this._BindKeys(cfg)
            this._lastUs := HudArcadeBase.NowUs()
            this._tickFn := this._FrameTick.Bind(this)
            SetTimer(this._tickFn, 16)
            this._RenderFrame()
        }
        return true
    }

    static Stop() {
        if (!this.IsActive)
            return
        this.IsActive := false
        this.Phase := "idle"
        this._jumpHeld := false
        this._duckHeld := false
        if (IsObject(this._tickFn)) {
            try SetTimer(this._tickFn, 0)
            this._tickFn := ""
        }
        if (!this._headless) {
            HudArcadeBase.UnbindKeys(this._boundHotkeys)
            HudArcadeBase.EndHighResTimer()
            HudArcadeBase.RestoreHostPolling(this._cfg, this._state, this._savedPolling)
        }
        HudArcadeBase.DestroySurface(this._surf)
        this._surf := ""
        HudArcadeBase.ClearActiveGame("dino")
    }

    static _BindKeys(cfg) {
        condFn := (*) => GameDinoRunner.IsActive
        bindings := [
            { key: "$Space", fn: (*) => GameDinoRunner.OnJumpKeyDown() },
            { key: "$Space up", fn: (*) => GameDinoRunner.OnJumpKeyUp() },
            { key: "$Up", fn: (*) => GameDinoRunner.OnJumpKeyDown() },
            { key: "$Up up", fn: (*) => GameDinoRunner.OnJumpKeyUp() },
            { key: "$w", fn: (*) => GameDinoRunner.OnJumpKeyDown() },
            { key: "$w up", fn: (*) => GameDinoRunner.OnJumpKeyUp() },
            { key: "$Down", fn: (*) => GameDinoRunner.SetDuck(true) },
            { key: "$Down up", fn: (*) => GameDinoRunner.SetDuck(false) },
            { key: "$s", fn: (*) => GameDinoRunner.SetDuck(true) },
            { key: "$s up", fn: (*) => GameDinoRunner.SetDuck(false) },
            { key: "$p", fn: (*) => GameDinoRunner.TogglePause() },
            { key: "$r", fn: (*) => GameDinoRunner.Restart() },
            { key: "$Escape", fn: (*) => GameDinoRunner.Stop() }
        ]
        HudArcadeBase.BindKeysSafe(cfg, bindings, this._boundHotkeys, condFn)
    }

    static _ResetMatch() {
        this.Phase := "playing"
        this._dinoY := this.GROUND_Y - this.STAND_H
        this._dinoVy := 0.0
        this._onGround := true
        this._jumpHeld := false
        this._duckHeld := false
        this._coyoteTimer := this.COYOTE_SEC
        this._jumpBufferTimer := 0.0
        this._legTimer := 0.0
        this._legFrame := 0
        this._speed := this.BASE_SPEED
        this._distance := 0.0
        this._score := 0
        this._lastMilestone := 0
        this._milestoneTimer := 0.0
        this._milestoneText := ""
        this._obstacles := []
        this._distSinceSpawn := 0.0
        this._nextGapDist := 260.0
        this._groundOffset := 0.0
        this._clouds := [
            { x: 140.0, y: 54.0, w: 54.0 },
            { x: 390.0, y: 38.0, w: 68.0 },
            { x: 610.0, y: 66.0, w: 48.0 }
        ]
        this._stars := [
            { x: 95.0, y: 30.0 },
            { x: 250.0, y: 46.0 },
            { x: 470.0, y: 26.0 },
            { x: 640.0, y: 44.0 }
        ]
    }

    static Restart() {
        if (!this.IsActive)
            return
        this._ResetMatch()
    }

    static TogglePause() {
        if (!this.IsActive || this.Phase = "gameover")
            return
        this.Phase := (this.Phase = "paused") ? "playing" : "paused"
    }

    static OnJumpKeyDown() {
        if (!this.IsActive)
            return
        if (this.Phase = "gameover") {
            this._ResetMatch()
            return
        }
        if (this.Phase = "paused") {
            this.Phase := "playing"
            return
        }
        this._jumpHeld := true
        this._jumpBufferTimer := this.JUMP_BUFFER_SEC
        this._TryConsumeJump()
    }

    static OnJumpKeyUp() {
        this._jumpHeld := false
    }

    static SetDuck(down) {
        this._duckHeld := !!down
    }

    static ComputeMinGap(speed, obstacleW := 28.0) {
        return Float(speed) * 0.48 + Float(obstacleW) + 140.0
    }

    static _TryConsumeJump() {
        if (this._jumpBufferTimer > 0.0 && (this._onGround || this._coyoteTimer > 0.0)) {
            this._dinoVy := this.JUMP_VY
            this._onGround := false
            this._coyoteTimer := 0.0
            this._jumpBufferTimer := 0.0
            return true
        }
        return false
    }

    static GetRunnerHitbox() {
        isCrouch := this._onGround && this._duckHeld
        w := isCrouch ? this.DUCK_W : this.STAND_W
        h := isCrouch ? this.DUCK_H : this.STAND_H
        topY := isCrouch ? (this.GROUND_Y - this.DUCK_H) : this._dinoY
        return {
            x: this.DINO_X + this.HITBOX_INSET_X,
            y: topY + this.HITBOX_INSET_Y,
            w: Max(4.0, w - this.HITBOX_INSET_X * 2.0),
            h: Max(4.0, h - this.HITBOX_INSET_Y * 2.0)
        }
    }

    static _SpawnNextObstacle() {
        canFly := (this._score >= 150)
        pick := canFly ? Random(1, 5) : Random(1, 3)
        obs := ""
        if (pick == 1) {
            obs := { kind: "cactus_s", x: this.WORLD_W + 24.0, y: this.GROUND_Y - 36.0, w: 24.0, h: 36.0, flap: 0.0 }
        } else if (pick == 2) {
            obs := { kind: "cactus_t", x: this.WORLD_W + 24.0, y: this.GROUND_Y - 50.0, w: 28.0, h: 50.0, flap: 0.0 }
        } else if (pick == 3) {
            obs := { kind: "cactus_c", x: this.WORLD_W + 24.0, y: this.GROUND_Y - 40.0, w: 52.0, h: 40.0, flap: 0.0 }
        } else {
            ; Flyer lanes: low (jump), mid (duck under), high (safe under)
            lane := Random(1, 3)
            fy := (lane == 1) ? (this.GROUND_Y - 34.0) : ((lane == 2) ? (this.GROUND_Y - 62.0) : (this.GROUND_Y - 94.0))
            obs := { kind: "flyer", x: this.WORLD_W + 24.0, y: fy, w: 42.0, h: 24.0, flap: 0.0 }
        }
        this._obstacles.Push(obs)
        minGap := this.ComputeMinGap(this._speed, obs.w)
        this._nextGapDist := minGap + Random(0, 180)
        this._distSinceSpawn := 0.0
    }

    static _Step(dt) {
        if (this.Phase != "playing")
            return
        d := Min(0.05, Max(0.0005, Float(dt)))

        if (this._milestoneTimer > 0.0)
            this._milestoneTimer := Max(0.0, this._milestoneTimer - d)

        if (this._jumpBufferTimer > 0.0)
            this._jumpBufferTimer := Max(0.0, this._jumpBufferTimer - d)

        if (this._onGround) {
            this._coyoteTimer := this.COYOTE_SEC
            this._legTimer += d
            if (this._legTimer >= 0.095) {
                this._legTimer := 0.0
                this._legFrame := 1 - this._legFrame
            }
        } else {
            this._coyoteTimer := Max(0.0, this._coyoteTimer - d)
        }

        this._TryConsumeJump()

        if (!this._onGround) {
            gMul := 1.0
            if (this._duckHeld)
                gMul := this.FAST_FALL_GRAV_MUL
            else if (!this._jumpHeld && this._dinoVy < 0.0)
                gMul := this.CUTOFF_GRAV_MUL
            this._dinoVy += this.GRAVITY * gMul * d
            if (this._duckHeld && this._dinoVy < 340.0)
                this._dinoVy := Max(this._dinoVy, 340.0)
            this._dinoY += this._dinoVy * d
            standTop := this.GROUND_Y - this.STAND_H
            if (this._dinoY >= standTop) {
                this._dinoY := standTop
                this._dinoVy := 0.0
                this._onGround := true
                this._coyoteTimer := this.COYOTE_SEC
                this._TryConsumeJump()
            }
        }

        dx := this._speed * d
        this._distance += dx
        this._distSinceSpawn += dx
        this._groundOffset := Mod(this._groundOffset + dx, 48.0)

        newScore := Floor(this._distance / 14.0)
        if (newScore > this._score) {
            this._score := newScore
            if (this._score > this._highScore)
                this._highScore := this._score
            ms := (this._score // 100) * 100
            if (ms >= 100 && ms > this._lastMilestone) {
                this._lastMilestone := ms
                this._milestoneText := Format("{:05}", ms) " MILESTONE!"
                this._milestoneTimer := 1.15
                if (!this._headless && IsObject(this._cfg) && (!this._cfg.HasOwnProp("EnableAudioCue") || this._cfg.EnableAudioCue)) {
                    try SoundBeep(880, 45)
                }
            }
        }
        this._speed := Min(this.MAX_SPEED, this.BASE_SPEED + (Float(this._score) * 0.35))

        for _, cl in this._clouds {
            cl.x -= dx * 0.18
            if (cl.x + cl.w < -20.0)
                cl.x := this.WORLD_W + 40.0
        }
        for _, st in this._stars {
            st.x -= dx * 0.06
            if (st.x < -10.0)
                st.x := this.WORLD_W + 20.0
        }

        if (!this._headless && this._distSinceSpawn >= this._nextGapDist)
            this._SpawnNextObstacle()

        hb := this.GetRunnerHitbox()
        i := this._obstacles.Length
        while (i >= 1) {
            ob := this._obstacles[i]
            ob.x -= dx
            ob.flap += d * 8.0
            if (ob.x + ob.w < -40.0) {
                this._obstacles.RemoveAt(i)
                i--
                continue
            }
            ox := ob.x + this.HITBOX_INSET_X
            oy := ob.y + this.HITBOX_INSET_Y
            ow := Max(4.0, ob.w - this.HITBOX_INSET_X * 2.0)
            oh := Max(4.0, ob.h - this.HITBOX_INSET_Y * 2.0)
            if (hb.x < ox + ow && hb.x + hb.w > ox && hb.y < oy + oh && hb.y + hb.h > oy) {
                this.Phase := "gameover"
                if (this._score >= this._highScore)
                    HudArcadeBase.SaveHighScore(this._cfg, "dino", this._highScore)
                break
            }
            i--
        }
    }

    static _FrameTick(*) {
        if (!this.IsActive)
            return
        nowUs := HudArcadeBase.NowUs()
        dt := (nowUs - this._lastUs) / 1000000.0
        this._lastUs := nowUs
        this._Step(dt)
        this._RenderFrame()
    }

    static _RenderFrame() {
        if (this._headless || !IsObject(this._surf) || !this._surf.pGraphics)
            return
        g := this._surf.pGraphics
        W := Float(this._surf.W)
        H := Float(this._surf.H)
        HudArcadeBase.BeginFrame(this._surf)

        isDark := HudArcadeBase.ResolveDarkMode(this._cfg)
        micMuted := HudArcadeBase.ResolveMicMuted(this._state)
        stats := Format("Score {:05}   •   Best {:05}   •   {:.1f}x", this._score, this._highScore, this._speed / this.BASE_SPEED)
        hint := "Space/Up: Jump (Hold=High)   •   Down/S: Duck/Fast-Fall   •   P: Pause   •   Esc: Exit"
        HudArcadeBase.DrawScoreboardPill(g, W, "DINO RUNNER", stats, hint, isDark, micMuted)

        sc := Min((W - 48.0) / this.WORLD_W, (H - 132.0) / this.WORLD_H)
        sc := Max(0.65, Min(1.55, sc))
        cw := this.WORLD_W * sc
        ch := this.WORLD_H * sc
        ox := (W - cw) / 2.0
        oy := 92.0 + Max(0.0, (H - 110.0 - ch) / 2.0)

        bgCol := isDark ? 0xEE0B1220 : 0xF5F8FAFC
        brdCol := (this._milestoneTimer > 0.0) ? 0xFF10B981 : (isDark ? 0xAA38BDF8 : 0xFF0284C7)
        fgMain := isDark ? 0xFFE2E8F0 : 0xFF0F172A
        fgAccent := isDark ? 0xFF38BDF8 : 0xFF0284C7
        cactusCol := isDark ? 0xFF22C55E : 0xFF15803D
        flyerCol := isDark ? 0xFFF59E0B : 0xFFD97706
        groundCol := isDark ? 0xFF64748B : 0xFF475569

        HudArcadeBase.FillRoundedRect(g, ox, oy, cw, ch, 16.0, bgCol)
        HudArcadeBase.StrokeRoundedRect(g, ox, oy, cw, ch, 16.0, brdCol, 2.0)

        ; Stars & parallax clouds
        for _, st in this._stars
            HudArcadeBase.FillRect(g, ox + st.x * sc, oy + st.y * sc, 2.5 * sc, 2.5 * sc, isDark ? 0x5594A3B8 : 0x3364748B)
        for _, cl in this._clouds
            HudArcadeBase.FillRoundedRect(g, ox + cl.x * sc, oy + cl.y * sc, cl.w * sc, 14.0 * sc, 6.0 * sc, isDark ? 0x2294A3B8 : 0x22475569)

        ; Ground baseline & scrolling ticks
        gy := oy + this.GROUND_Y * sc
        HudArcadeBase.DrawLine(g, ox + 16.0 * sc, gy, ox + (this.WORLD_W - 16.0) * sc, gy, groundCol, 2.0 * sc)
        tx := -this._groundOffset
        while (tx < this.WORLD_W - 24.0) {
            if (tx >= 16.0)
                HudArcadeBase.DrawLine(g, ox + tx * sc, gy + 6.0 * sc, ox + (tx + 12.0) * sc, gy + 6.0 * sc, groundCol, 1.4 * sc)
            tx += 48.0
        }

        ; Obstacles
        for _, ob in this._obstacles {
            rx := ox + ob.x * sc
            ry := oy + ob.y * sc
            rw := ob.w * sc
            rh := ob.h * sc
            if (ob.kind = "flyer") {
                wingUp := (Sin(ob.flap) >= 0)
                HudArcadeBase.FillRoundedRect(g, rx + 4 * sc, ry + 7 * sc, rw - 8 * sc, 10 * sc, 4 * sc, flyerCol)
                wy := wingUp ? ry : (ry + 12 * sc)
                HudArcadeBase.FillRoundedRect(g, rx + 12 * sc, wy, 14 * sc, 9 * sc, 3 * sc, 0xFFFDE047)
            } else {
                HudArcadeBase.FillRoundedRect(g, rx + rw * 0.28, ry, rw * 0.44, rh, 4 * sc, cactusCol)
                HudArcadeBase.FillRoundedRect(g, rx, ry + rh * 0.28, rw * 0.28, rh * 0.32, 3 * sc, cactusCol)
                HudArcadeBase.FillRoundedRect(g, rx + rw * 0.72, ry + rh * 0.18, rw * 0.28, rh * 0.34, 3 * sc, cactusCol)
            }
        }

        ; Animated runner silhouette (stand / crouch / jump / gameover)
        isCrouch := this._onGround && this._duckHeld
        dx := ox + this.DINO_X * sc
        if (isCrouch) {
            dy := oy + (this.GROUND_Y - this.DUCK_H) * sc
            HudArcadeBase.FillRoundedRect(g, dx, dy + 4 * sc, 44 * sc, 18 * sc, 5 * sc, fgAccent)
            HudArcadeBase.FillRoundedRect(g, dx + 32 * sc, dy, 22 * sc, 14 * sc, 4 * sc, fgMain)
            HudArcadeBase.FillRect(g, dx + 46 * sc, dy + 4 * sc, 3.5 * sc, 3.5 * sc, bgCol)
        } else {
            dy := oy + this._dinoY * sc
            ; Tail & torso + head
            HudArcadeBase.FillRoundedRect(g, dx, dy + 18 * sc, 12 * sc, 10 * sc, 3 * sc, fgAccent)
            HudArcadeBase.FillRoundedRect(g, dx + 8 * sc, dy + 14 * sc, 22 * sc, 24 * sc, 6 * sc, fgAccent)
            HudArcadeBase.FillRoundedRect(g, dx + 18 * sc, dy, 22 * sc, 18 * sc, 5 * sc, fgMain)
            eyeCol := (this.Phase = "gameover") ? 0xFFEF4444 : bgCol
            HudArcadeBase.FillRect(g, dx + 31 * sc, dy + 5 * sc, 4 * sc, 4 * sc, eyeCol)
            ; Animated stride legs
            lH := (this._onGround && this._legFrame == 0) ? 10 * sc : 13 * sc
            rH := (this._onGround && this._legFrame == 1) ? 10 * sc : 13 * sc
            HudArcadeBase.FillRect(g, dx + 11 * sc, dy + 35 * sc, 5 * sc, lH, fgMain)
            HudArcadeBase.FillRect(g, dx + 22 * sc, dy + 35 * sc, 5 * sc, rH, fgMain)
        }

        if (this._milestoneTimer > 0.0) {
            Gdip.DrawText(g, this._milestoneText, "Segoe UI", 12.0, 1, 0xFF10B981, ox, oy + 14.0 * sc, cw, 28.0 * sc, 1, 1, 0, true)
        }

        if (this.Phase = "paused") {
            HudArcadeBase.DrawOverlayCard(g, W, H, "PAUSED", Format("Score: {:05}   •   Best: {:05}", this._score, this._highScore), "Press Space/Up/P to Resume   •   Esc: Exit", 0xFF38BDF8, isDark)
        } else if (this.Phase = "gameover") {
            HudArcadeBase.DrawOverlayCard(g, W, H, "GAME OVER", Format("Score: {:05}   •   Best: {:05}", this._score, this._highScore), "Press Space or R to Play Again   •   Esc: Exit", 0xFFEF4444, isDark)
        }

        alpha := (IsObject(this._cfg) && this._cfg.HasOwnProp("OpacityLevel")) ? this._cfg.OpacityLevel : 235
        HudArcadeBase.PresentFrame(this._surf, alpha)
    }

    ; --- Headless Test Helpers ---
    static StepForTest(dtSec) {
        rem := Float(dtSec)
        while (rem > 0.0) {
            step := Min(0.016, rem)
            this._Step(step)
            rem -= step
        }
    }

    static PressJumpForTest() => this.OnJumpKeyDown()
    static ReleaseJumpForTest() => this.OnJumpKeyUp()
    static SetDuckForTest(down) => this.SetDuck(down)

    static SpawnObstacleForTest(kind, x, y := -1, w := 28.0, h := 40.0) {
        oy := (y >= 0) ? Float(y) : (this.GROUND_Y - Float(h))
        this._obstacles.Push({ kind: String(kind), x: Float(x), y: oy, w: Float(w), h: Float(h), flap: 0.0 })
        return true
    }

    static ClearObstaclesForTest() {
        this._obstacles := []
    }

    static AddScoreDistanceForTest(dist) {
        this._distance += Float(dist)
    }

    static GetStateSnapshot() {
        return {
            active: this.IsActive,
            phase: this.Phase,
            score: this._score,
            highScore: this._highScore,
            speed: this._speed,
            dinoY: this._dinoY,
            dinoVy: this._dinoVy,
            onGround: this._onGround,
            duckHeld: this._duckHeld,
            hitbox: this.GetRunnerHitbox(),
            milestoneTimer: this._milestoneTimer,
            lastMilestone: this._lastMilestone,
            obstacleCount: this._obstacles.Length
        }
    }
}
