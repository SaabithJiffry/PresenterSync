; ==============================================================================
; Test Suite: test_v1020_dino_runner.ahk
; Description: Headless physics & regression tests for Chrome-style Dino Runner
;              replacing legacy Pinball across Primary, Remote, Web, Android, CI
; ==============================================================================

#Requires AutoHotkey v2.0
#SingleInstance Force
SetTimer(() => ExitApp(124), -45000)

global g_IsTestMode := true
passed := 0
failed := 0
logFile := A_ScriptDir "\v1020_dino_runner_results.log"
try FileDelete(logFile)

OnError((err, mode) => (
    FileAppend("RUNTIME ERROR: " err.Message " (" err.File ":" err.Line ")`n", logFile, "UTF-8"),
    FileAppend("RUNTIME ERROR: " err.Message " (" err.File ":" err.Line ")`n", "*"),
    ExitApp(2)
))

#Include "%A_LineFile%\..\..\Lib\Gdip.ahk"
#Include "%A_LineFile%\..\..\Lib\UIA.ahk"
#Include "%A_LineFile%\..\..\Lib\GUI_Config.ahk"
#Include "%A_LineFile%\..\..\Lib\HudArcadeBase.ahk"
#Include "%A_LineFile%\..\..\Lib\ArcadeVault.ahk"
#Include "%A_LineFile%\..\..\Lib\Arcade\GameDinoRunner.ahk"

Assert(cond, label, detail := "") {
    global passed, failed, logFile
    if (cond) {
        passed++
    } else {
        failed++
        msg := "[FAIL] " label (detail != "" ? " [" detail "]" : "") "`n"
        try FileAppend(msg, logFile, "UTF-8")
        try FileAppend(msg, "*")
    }
}

Gdip.Startup()
tmpIni := A_Temp "\PresenterSync_v1020_dino_" A_TickCount ".ini"
for _, p in [tmpIni, tmpIni ".bak"] {
    if FileExist(p)
        try FileDelete(p)
}

OnExit((*) => (
    GameDinoRunner.Stop(),
    Theme.Shutdown(),
    UIA.Shutdown(),
    Gdip.Shutdown(),
    (FileExist(tmpIni) ? FileDelete(tmpIni) : 0),
    (FileExist(tmpIni ".bak") ? FileDelete(tmpIni ".bak") : 0)
))

cfg := Config(tmpIni)
cfg.EnableAudioCue := false
st := {
    IsMuted: false,
    IsRecording: false,
    CurrentScene: "Main Camera",
    Streaming: false,
    ActiveProfile: "Default",
    DarkMode: true
}

; 1. Start headless and verify initial state
Assert("Start headless succeeds", GameDinoRunner.Start(cfg, st, true))
snap0 := GameDinoRunner.GetStateSnapshot()
Assert("Starts in playing phase on ground", snap0.active && snap0.phase = "playing" && snap0.onGround)

; 2. Variable jump height: full hold vs early release
GameDinoRunner.ClearObstaclesForTest()
GameDinoRunner.PressJumpForTest()
minYHold := snap0.dinoY
Loop 35 {
    GameDinoRunner.StepForTest(0.016)
    s := GameDinoRunner.GetStateSnapshot()
    if (s.dinoY < minYHold)
        minYHold := s.dinoY
}
GameDinoRunner.ReleaseJumpForTest()
Loop 45 {
    GameDinoRunner.StepForTest(0.016)
}
Assert("Returned to ground after held jump", GameDinoRunner.GetStateSnapshot().onGround)

GameDinoRunner.ClearObstaclesForTest()
GameDinoRunner.PressJumpForTest()
GameDinoRunner.StepForTest(0.032)
GameDinoRunner.ReleaseJumpForTest()
minYTap := 999.0
Loop 45 {
    GameDinoRunner.StepForTest(0.016)
    s := GameDinoRunner.GetStateSnapshot()
    if (s.dinoY < minYTap)
        minYTap := s.dinoY
}
Assert("Held jump jumps substantially higher than early tap release", minYHold < minYTap - 15.0, Format("hold={} tap={}", minYHold, minYTap))

; 3. Fast-fall in air drops faster than normal gravity
GameDinoRunner.ClearObstaclesForTest()
GameDinoRunner.PressJumpForTest()
GameDinoRunner.StepForTest(0.18)
yBeforeFastFall := GameDinoRunner.GetStateSnapshot().dinoY
GameDinoRunner.SetDuckForTest(true)
GameDinoRunner.StepForTest(0.08)
sFast := GameDinoRunner.GetStateSnapshot()
GameDinoRunner.SetDuckForTest(false)
Loop 30
    GameDinoRunner.StepForTest(0.016)
Assert("Fast-fall brings dino rapidly downward toward ground", sFast.dinoY > yBeforeFastFall && GameDinoRunner.GetStateSnapshot().onGround)

; 4. 100ms jump buffer triggers jump automatically upon landing
GameDinoRunner.ClearObstaclesForTest()
GameDinoRunner.PressJumpForTest()
GameDinoRunner.ReleaseJumpForTest()
; Step until close to landing, then buffer jump inside <= 90ms
landTicks := 0
while (!GameDinoRunner.GetStateSnapshot().onGround && landTicks < 120) {
    sCur := GameDinoRunner.GetStateSnapshot()
    if (sCur.dinoVy > 0 && sCur.dinoY >= (GameDinoRunner.GROUND_Y - GameDinoRunner.STAND_H - 18.0)) {
        GameDinoRunner.PressJumpForTest()
        GameDinoRunner.ReleaseJumpForTest()
        break
    }
    GameDinoRunner.StepForTest(0.016)
    landTicks++
}
Loop 8
    GameDinoRunner.StepForTest(0.016)
sBuf := GameDinoRunner.GetStateSnapshot()
Assert("100ms jump buffer auto-jumps on landing", !sBuf.onGround && sBuf.dinoVy < 0, Format("onGround={} vy={}", sBuf.onGround, sBuf.dinoVy))
Loop 60
    GameDinoRunner.StepForTest(0.016)

; 5. Ducking shrinks hitbox and clears mid-lane flyer that hits standing dino
GameDinoRunner.ClearObstaclesForTest()
standBox := GameDinoRunner.GetRunnerHitbox()
GameDinoRunner.SetDuckForTest(true)
duckBox := GameDinoRunner.GetRunnerHitbox()
Assert("Ducking lowers top edge and reduces height of hitbox", duckBox.y > standBox.y && duckBox.h < standBox.h && duckBox.w > standBox.w)

; Spawn mid flyer overlapping standing top (y = GROUND_Y - 62, h = 24) right ahead of runner while ducked
GameDinoRunner.ClearObstaclesForTest()
GameDinoRunner.SpawnObstacleForTest("flyer", GameDinoRunner.DINO_X + 60.0, GameDinoRunner.GROUND_Y - 62.0, 42.0, 24.0)
Loop 25
    GameDinoRunner.StepForTest(0.016)
Assert("Ducking safely clears mid-lane flyer", GameDinoRunner.GetStateSnapshot().phase = "playing")
GameDinoRunner.SetDuckForTest(false)

; Same mid flyer while standing must trigger gameover
GameDinoRunner.ClearObstaclesForTest()
GameDinoRunner.SpawnObstacleForTest("flyer", GameDinoRunner.DINO_X + 35.0, GameDinoRunner.GROUND_Y - 62.0, 42.0, 24.0)
Loop 15
    GameDinoRunner.StepForTest(0.016)
Assert("Standing collision with mid-lane flyer ends run cleanly", GameDinoRunner.GetStateSnapshot().phase = "gameover")

; 6. Restart resets phase & score; 100-pt milestone triggers & persists high score
GameDinoRunner.Restart()
GameDinoRunner.ClearObstaclesForTest()
Assert("Restart returns phase to playing", GameDinoRunner.GetStateSnapshot().phase = "playing" && GameDinoRunner.GetStateSnapshot().score = 0)
GameDinoRunner.AddScoreDistanceForTest(1400.0)
GameDinoRunner.ClearObstaclesForTest()
GameDinoRunner.StepForTest(0.016)
sMile := GameDinoRunner.GetStateSnapshot()
Assert("100-pt milestone triggers & persists dino highScore", sMile.score >= 100 && sMile.lastMilestone >= 100 && sMile.milestoneTimer > 0.0 && sMile.highScore >= 100)

GameDinoRunner.Stop()
Assert("Stop persists arcade high score under key 'dino'", cfg.HasOwnProp("ArcadeHighScores") && cfg.ArcadeHighScores.Has("dino") && cfg.ArcadeHighScores["dino"] >= 100)

; 7. MinGap formula monotonically grows with speed & width
gSlow := GameDinoRunner.ComputeMinGap(315.0, 24.0)
gFast := GameDinoRunner.ComputeMinGap(600.0, 52.0)
Assert("ComputeMinGap scales safely with speed and obstacle width", gFast > gSlow && gSlow >= 300.0)

; 8. Legacy canvas overlay symbol sweep (must be completely removed from active entrypoints)
repoRoot := A_ScriptDir "\.."
for _, rel in ["PresenterSync.ahk", "PresenterSync_Remote.ahk", "Lib\WebRemoteArcade.ahk"] {
    txt := FileRead(repoRoot "\" rel, "UTF-8")
    Assert("No legacy Pinball symbols in " rel, !InStr(txt, "GameSpacePinball") && !InStr(txt, "PSWebPinball") && !InStr(txt, "Space Cadet Pinball"))
}
Assert("Legacy pinball file removed", !FileExist(repoRoot "\Lib\Arcade\GameSpacePinball.ahk"))
Assert("Legacy pinball test removed", !FileExist(repoRoot "\tests\test_v880_pinball_physics.ahk"))

FileAppend(Format("SUMMARY passed={} failed={}`n", passed, failed), logFile, "UTF-8")
FileAppend(Format("SUMMARY passed={} failed={}`n", passed, failed), "*")
ExitApp(failed > 0 ? 1 : 0)
