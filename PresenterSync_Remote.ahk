; ==============================================================================
; Script: PresenterSync_Remote
; Description: Standalone companion client for Smart Boards & secondary devices.
;              Provides a single-pill remote mute HUD and transmits clicker
;              mute keystrokes back to OBS Studio over the local network.
; Version: 10.6.5
; Author: Saabith Jiffry
; License: MIT
; ==============================================================================

#Requires AutoHotkey v2.0
#SingleInstance Off
#MaxThreadsPerHotkey 3
;@Ahk2Exe-SetMainIcon assets\PresenterSyncRemote.ico
;@Ahk2Exe-SetProductName PresenterSync Remote
;@Ahk2Exe-SetDescription PresenterSync Remote - Smart Board Companion Client
;@Ahk2Exe-SetVersion 10.6.5.0
ProcessSetPriority "High"

#Include <WebSocket>
#Include <Crypto>
#Include <RemoteBridgeClient>
#Include <Gdip>
#Include <QrCode>
#Include <BridgePairReceiver>
#Include <OBS_Network>
#Include <GUI_Config>
#Include <WindowFit>
#Include <HudSnakeGame>
#Include <HudArcadeBase>
#Include <ArcadeVault>
#Include <Arcade\GameAsteroids>
#Include <Arcade\GamePaddlePack>
#Include <Arcade\GameClickerFlappy>
#Include <Arcade\GameGridMazePack>
#Include <Arcade\GameMissileDefense>
#Include <Arcade\GameBlockDrop>
#Include <Arcade\GameDinoRunner>

g_RemoteCli := ParseRemoteCliArgs(A_Args)
g_RemoteMutex := AcquireRemoteInstanceMutex(g_RemoteCli.instanceName)
if (g_RemoteMutex.alreadyExists) {
    TrayTip("PresenterSync Remote" (g_RemoteCli.instanceName != "" ? " [" g_RemoteCli.instanceName "]" : "") " is already running. Use -Instance <name> to run another remote.", "PresenterSync Remote", 2)
    Sleep(350)
    ExitApp(0)
}

global AppState := ""
DiagnosticLogger.Init("PresenterSync_Remote")

Gdip.Startup()
ProcessSelfUpdateStartupCleanup(A_Args)
ShutdownRemoteApp(*) {
    global AppState, AppConfig, g_RemoteMutex
    if (IsSet(AppState) && IsObject(AppState)) {
        if (AppState.HasOwnProp("wtsMsgGui") && IsObject(AppState.wtsMsgGui)) {
            try DllCall("Wtsapi32\WTSUnRegisterSessionNotification", "Ptr", AppState.wtsMsgGui.Hwnd)
            try AppState.wtsMsgGui.Destroy()
            AppState.wtsMsgGui := ""
        }
        try AppState.StopAllTimers()
        try CloseRemoteWebSocket(AppState, false)
    }
    if (IsSet(HideStageNudgeBanner))
        try HideStageNudgeBanner()
    if (IsSet(AppConfig) && IsObject(AppConfig) && AppConfig.HasMethod("FlushDeferredWrites"))
        try AppConfig.FlushDeferredWrites()
    try HudArcadeBase.StopActiveGame()
    try ReleaseRemoteInstanceMutex(g_RemoteMutex)
    try Theme.Shutdown()
    try Gdip.Shutdown()
}

RegisterSelfUpdateBeforeRelaunch(ShutdownRemoteApp)
OnExit(ShutdownRemoteApp)

if (!A_IsCompiled && FileExist(A_ScriptDir "\assets\PresenterSyncRemote.ico"))
    try TraySetIcon(A_ScriptDir "\assets\PresenterSyncRemote.ico")
A_IconTip := "PresenterSync Remote v" UIConstants.APP_VERSION (g_RemoteCli.instanceName != "" ? " [" g_RemoteCli.instanceName "]" : "")

; === CONFIGURATION & STATE ===
class RemoteConfig {
    ConfigFile := ""
    NetworkMode := "LAN"
    EnableRelayFallback := true
    InternetPairingCode := ""
    RelayBaseUrl := "https://ntfy.sh"
    QuickNudgePresets := "2 min left|Wrap up|Check Mic|Q&A"
    EnableRelayEncryption := true
    AllowLegacyPlaintextRelay := false
    HostAddress := "127.0.0.1"
    HostPort := "4455"
    BridgePort := "4456"
    SessionPairingCode := ""
    SessionToken := ""
    PairedHostUuid := ""
    DeviceId := ""
    InstanceName := ""
    ObsPassword := ""
    TargetMicName := "Mic/Aux"
    HeartbeatSeconds := 30

    HwMuteHotkey := "b"
    EnablePointerMute := true
    EnablePushToMute := false
    EnablePushToTalk := false
    PptHotkey := "^F12"
    ExitHotkey := "!+F12"

    ShowIndicator := true
    ThemeMode := "System"
    HudColorPreset := "Standard"
    CustomLiveHex := "107C10"
    CustomMutedHex := "C42B1C"
    ShowText := false
    MonoIcon := false
    CornerStyle := "rounded"
    SleekCorners := false
    AggressivePulse := false
    EnableAudioCue := false
    EnableMuteToast := false
    EnableVoiceWhileMutedAlert := true
    EnableAlertNotifications := true
    AlertMicMutedVoice := true
    AlertDeadAirMic := true
    AlertAudioClipping := true
    AlertRecReminder := true
    AlertFeedHealth := true
    AlertVersionMismatch := true
    AlertStageNudges := true
    AlertStageTimer := true
    EnableHudClickActions := true
    EnableMagneticSnap := true
    HudClickThrough := false
    HudAutoDodge := false
    LockHudPosition := false
    EnableIdleAutoDim := false
    ShowPillMiniBadges := true
    ExcludeFromCapture := true
    HudVisibilityMode := "Always"
    ShowSceneIndicator := false
    GroupSceneWithMicHud := true
    SlideTargetMode := "Host"
    DualDeckRole := "Off"
    DualDeckLabelA := "Deck A"
    DualDeckLabelB := "Deck B"
    DualDeckWindowA := ""
    DualDeckWindowB := ""
    DualDeckAllowFocusSwap := false
    KioskPin := ""
    ConfirmBeforeStopRecording := true
    ExitBrbSafelyMuted := true
    OpacityLevel := 220
    IndicatorScale := 1.0
    FirstRun := true
    IsMuted := false
    StartWithWindows := false
    AutoCheckUpdates := true
    UpdateChannel := "Stable"
    LastUpdateCheckEpoch := 0
    SkippedUpdateVersion := ""
    RemoteNextSlideKey := ""
    RemotePrevSlideKey := ""
    RemoteTransitionKey := ""
    ResetSceneHotkey := ""
    SceneResetDelayMs := 150
    GestureConfigVersion := 0
    MicSingleTapAction := "Off"
    MicDoubleTapAction := "Off"
    MicLongPressAction := "Off"
    MicVeryLongPressAction := "Off"
    RecSingleTapAction := "Off"
    RecDoubleTapAction := "Off"
    RecLongPressAction := "Off"
    RecVeryLongPressAction := "Off"
    SceneSingleTapAction := "Off"
    SceneDoubleTapAction := "Off"
    SceneLongPressAction := "Off"
    SceneVeryLongPressAction := "Off"

    savedX := "Default"
    savedY := "Default"
    savedXRatio := ""
    savedYRatio := ""
    sceneSavedX := "Default"
    sceneSavedY := "Default"
    sceneSavedXRatio := ""
    sceneSavedYRatio := ""
    _deferredWrites := Map()
    _deferredWriteTimerFn := ""

    __New(filePath := "") {
        global g_RemoteCli
        dataDir := IsSet(ConfigStore) ? ConfigStore.ResolveDataDir(A_ScriptDir) : A_ScriptDir
        if (filePath != "")
            this.ConfigFile := filePath
        else if (IsObject(g_RemoteCli) && g_RemoteCli.configPath != "")
            this.ConfigFile := g_RemoteCli.configPath
        else if (IsObject(g_RemoteCli) && g_RemoteCli.instanceName != "")
            this.ConfigFile := dataDir "\PresenterSync_Remote_" SanitizeInstanceFileSlug(g_RemoteCli.instanceName) ".ini"
        else
            this.ConfigFile := dataDir "\PresenterSync_Remote.ini"
        if (IsSet(ConfigStore))
            ConfigStore.EnsureParentDir(this.ConfigFile)
        this.Load()
    }

    Read(section, key, defaultVal := "") {
        k := section "`n" key
        if (this._deferredWrites.Has(k))
            raw := String(this._deferredWrites[k].val)
        else
            raw := IniRead(this.ConfigFile, section, key, defaultVal)
        if (IsSet(ConfigStore) && ConfigStore.IsSecretKey(section, key))
            return ConfigStore.UnprotectSecret(raw, section "." key)
        return raw
    }

    Write(section, key, val) {
        k := section "`n" key
        if (this._deferredWrites.Has(k))
            this._deferredWrites.Delete(k)
        writeVal := val
        if (IsSet(ConfigStore)) {
            ConfigStore.EnsureParentDir(this.ConfigFile)
            if (ConfigStore.IsSecretKey(section, key))
                writeVal := ConfigStore.ProtectSecret(val)
        }
        IniWrite(writeVal, this.ConfigFile, section, key)
        this._BackupDeferred(false)
    }

    _BackupDeferred(force := false) {
        static lastBak := 0
        if (!IsSet(ConfigStore))
            return false
        now := A_TickCount
        if (!force && lastBak != 0 && (now - lastBak) < 5000)
            return false
        if (ConfigStore.BackupIniFile(this.ConfigFile)) {
            lastBak := now
            return true
        }
        return false
    }

    ReadBool(section, key, defaultValue := 0) {
        k := section "`n" key
        value := this._deferredWrites.Has(k) ? this._deferredWrites[k].val : IniRead(this.ConfigFile, section, key, defaultValue)
        switch (StrLower(String(value))) {
            case "1", "true", "yes", "on":
                return true
            case "0", "false", "no", "off", "":
                return false
            default:
                try return !!Integer(value)
                catch
                    return !!defaultValue
        }
    }

    ReadInt(section, key, defaultValue := 0) {
        value := this.Read(section, key, defaultValue)
        try return Integer(value)
        catch
            return defaultValue
    }

    ReadFloat(section, key, defaultValue := 1.0) {
        value := this.Read(section, key, defaultValue)
        try return Float(value)
        catch
            return defaultValue
    }

    WriteBool(section, key, value) {
        k := section "`n" key
        if (this._deferredWrites.Has(k))
            this._deferredWrites.Delete(k)
        if (IsSet(ConfigStore))
            ConfigStore.EnsureParentDir(this.ConfigFile)
        IniWrite(value ? 1 : 0, this.ConfigFile, section, key)
        this._BackupDeferred(false)
    }

    WriteBoolDeferred(section, key, value, delayMs := 250) {
        k := section "`n" key
        this._deferredWrites[k] := { sec: section, key: key, val: (value ? 1 : 0) }
        if (!IsObject(this._deferredWriteTimerFn))
            this._deferredWriteTimerFn := ObjBindMethod(this, "FlushDeferredWrites")
        SetTimer(this._deferredWriteTimerFn, -Max(1, Integer(delayMs)))
    }

    FlushDeferredWrites() {
        if (IsObject(this._deferredWriteTimerFn))
            try SetTimer(this._deferredWriteTimerFn, 0)
        if (this._deferredWrites.Count == 0)
            return 0
        pending := this._deferredWrites
        this._deferredWrites := Map()
        if (IsSet(ConfigStore))
            ConfigStore.EnsureParentDir(this.ConfigFile)
        written := 0
        for _, entry in pending {
            try {
                wVal := (IsSet(ConfigStore) && ConfigStore.IsSecretKey(entry.sec, entry.key)) ? ConfigStore.ProtectSecret(entry.val) : entry.val
                IniWrite(wVal, this.ConfigFile, entry.sec, entry.key)
                written += 1
            }
        }
        if (written > 0)
            this._BackupDeferred(false)
        return written
    }

    Load() {
        global g_RemoteCli
        if (IsSet(ConfigStore)) {
            ConfigStore.RecoverIniFromBackup(this.ConfigFile)
            ConfigStore.MigrateIniSchema(this.ConfigFile, "Connection")
        }
        rawNetMode := StrLower(Trim(this.Read("Connection", "NetworkMode", "LAN")))
        this.NetworkMode := (rawNetMode = "internet") ? "Internet" : "LAN"
        this.EnableRelayFallback := this.ReadBool("Connection", "EnableRelayFallback", 1)
        this.InternetPairingCode := Trim(this.Read("Connection", "InternetPairingCode", ""))
        this.RelayBaseUrl := NormalizeRelayBaseUrl(this.Read("Connection", "RelayBaseUrl", "https://ntfy.sh"))
        this.EnableRelayEncryption := this.ReadBool("Connection", "EnableRelayEncryption", 1)
        this.AllowLegacyPlaintextRelay := this.ReadBool("Connection", "AllowLegacyPlaintextRelay", 0)
        this.HostAddress := this.Read("Connection", "HostAddress", "127.0.0.1")
        rawPort := Trim(this.Read("Connection", "HostPort", "4455"))
        this.HostPort := (IsInteger(rawPort) && Integer(rawPort) >= 1 && Integer(rawPort) <= 65535) ? String(Integer(rawPort)) : "4455"
        rawBPort := Trim(this.Read("Connection", "BridgePort", "4456"))
        this.BridgePort := (IsInteger(rawBPort) && Integer(rawBPort) >= 1 && Integer(rawBPort) <= 65535) ? String(Integer(rawBPort)) : "4456"
        this.SessionPairingCode := Trim(this.Read("Connection", "SessionPairingCode", ""))
        this.SessionToken := Trim(this.Read("Connection", "SessionToken", ""))
        this.PairedHostUuid := Trim(this.Read("Connection", "PairedHostUuid", ""))
        this.DeviceId := Trim(this.Read("Connection", "DeviceId", ""))
        if (this.DeviceId = "") {
            this.DeviceId := GenerateRemoteDeviceId("win")
            this.Write("Connection", "DeviceId", this.DeviceId)
        }
        cliInst := IsObject(g_RemoteCli) ? Trim(g_RemoteCli.instanceName) : ""
        this.InstanceName := (cliInst != "") ? cliInst : Trim(this.Read("Connection", "InstanceName", ""))
        this.ObsPassword := this.Read("Connection", "ObsPassword", "")
        this.DirectObsFallbackAllowed := this.ReadBool("Connection", "DirectObsFallbackAllowed", 1)
        this.TargetMicName := Trim(this.Read("Connection", "TargetMicName", "Mic/Aux"))
        if (this.TargetMicName = "")
            this.TargetMicName := "Mic/Aux"
        this.HeartbeatSeconds := this.ReadInt("Connection", "HeartbeatSeconds", 30)
        if (this.HeartbeatSeconds < 10 || this.HeartbeatSeconds > 3600)
            this.HeartbeatSeconds := 30

        this.HwMuteHotkey := this.Read("Pointer", "HwMuteHotkey", "b")
        this.EnablePointerMute := this.ReadBool("Pointer", "EnablePointerMute", 1)
        this.EnablePushToMute := this.ReadBool("Pointer", "EnablePushToMute", 0)
        this.EnablePushToTalk := this.ReadBool("Pointer", "EnablePushToTalk", 0)
        if (this.EnablePushToTalk && this.EnablePushToMute) {
            this.EnablePushToMute := false
            this.WriteBool("Pointer", "EnablePushToMute", 0)
        }

        this.PptHotkey := this.Read("Shortcuts", "PptHotkey", "^F12")
        if (this.PptHotkey = "")
            this.PptHotkey := "^F12"
        this.ExitHotkey := this.Read("Shortcuts", "ExitHotkey", "!+F12")
        if (this.ExitHotkey = "")
            this.ExitHotkey := "!+F12"
        this.RemoteNextSlideKey := this.Read("Shortcuts", "RemoteNextSlideKey", "")
        this.RemotePrevSlideKey := this.Read("Shortcuts", "RemotePrevSlideKey", "")
        this.RemoteTransitionKey := this.Read("Shortcuts", "RemoteTransitionKey", "")
        this.DualDeckRole := IsSet(DualDeckSync) ? DualDeckSync.NormalizeRole(this.Read("DualDeck", "DualDeckRole", "Off")) : Trim(this.Read("DualDeck", "DualDeckRole", "Off"))
        lblA := Trim(this.Read("DualDeck", "DualDeckLabelA", "Deck A"))
        lblB := Trim(this.Read("DualDeck", "DualDeckLabelB", "Deck B"))
        this.DualDeckLabelA := (lblA != "") ? SubStr(lblA, 1, 24) : "Deck A"
        this.DualDeckLabelB := (lblB != "") ? SubStr(lblB, 1, 24) : "Deck B"
        this.DualDeckWindowA := Trim(this.Read("DualDeck", "DualDeckWindowA", ""))
        this.DualDeckWindowB := Trim(this.Read("DualDeck", "DualDeckWindowB", ""))
        this.DualDeckAllowFocusSwap := this.ReadBool("DualDeck", "DualDeckAllowFocusSwap", 0)
        this.ResetSceneHotkey := Trim(this.Read("Shortcuts", "ResetSceneHotkey", ""))
        if (StrLower(this.ResetSceneHotkey) = "none")
            this.ResetSceneHotkey := ""

        this.ShowIndicator := this.ReadBool("Appearance", "ShowIndicator", 1)
        rawTheme := StrLower(Trim(this.Read("Appearance", "ThemeMode", "System")))
        this.ThemeMode := (rawTheme = "dark") ? "Dark" : ((rawTheme = "light") ? "Light" : "System")
        Theme.SetMode(this.ThemeMode)
        this.HudColorPreset := NormalizeHudColorPreset(this.Read("Appearance", "HudColorPreset", "Standard"))
        this.CustomLiveHex := NormalizeColorHex(this.Read("Appearance", "CustomLiveHex", "107C10"), "107C10")
        this.CustomMutedHex := NormalizeColorHex(this.Read("Appearance", "CustomMutedHex", "C42B1C"), "C42B1C")

        this.ShowText := this.ReadBool("Appearance", "ShowText", 0)
        this.MonoIcon := this.ReadBool("Appearance", "MonoIcon", 0)
        rawCorner := Trim(this.Read("Appearance", "CornerStyle", ""))
        legacySleek := this.ReadBool("Appearance", "SleekCorners", 0)
        this.CornerStyle := NormalizeCornerStyle(rawCorner, legacySleek)
        this.SleekCorners := (this.CornerStyle = "pill")
        this._cornerStyleExplicit := true
        this.AggressivePulse := this.ReadBool("Appearance", "AggressivePulse", 0)
        this.EnableAudioCue := this.ReadBool("Appearance", "EnableAudioCue", 0)
        this.EnableMuteToast := this.ReadBool("Appearance", "EnableMuteToast", 0)
        this.EnableVoiceWhileMutedAlert := this.ReadBool("Appearance", "EnableVoiceWhileMutedAlert", 1)
        this.EnableAlertNotifications := this.ReadBool("Alerts", "EnableAlertNotifications", 1)
        this.AlertMicMutedVoice := this.ReadBool("Alerts", "AlertMicMutedVoice", this.EnableVoiceWhileMutedAlert ? 1 : 0)
        this.AlertDeadAirMic := this.ReadBool("Alerts", "AlertDeadAirMic", 1)
        this.AlertAudioClipping := this.ReadBool("Alerts", "AlertAudioClipping", 1)
        this.AlertRecReminder := this.ReadBool("Alerts", "AlertRecReminder", 1)
        this.AlertFeedHealth := this.ReadBool("Alerts", "AlertFeedHealth", 1)
        this.AlertVersionMismatch := this.ReadBool("Alerts", "AlertVersionMismatch", 1)
        this.AlertStageNudges := this.ReadBool("Alerts", "AlertStageNudges", 1)
        this.AlertStageTimer := this.ReadBool("Alerts", "AlertStageTimer", 1)
        this.EnableHudClickActions := this.ReadBool("Appearance", "EnableHudClickActions", 1)
        this.EnableMagneticSnap := this.ReadBool("Appearance", "EnableMagneticSnap", 1)
        this.HudClickThrough := this.ReadBool("Appearance", "HudClickThrough", 0)
        this.HudAutoDodge := this.ReadBool("Appearance", "HudAutoDodge", 0)
        this.LockHudPosition := this.ReadBool("Appearance", "LockHudPosition", 0)
        this.EnableIdleAutoDim := this.ReadBool("Appearance", "EnableIdleAutoDim", 0)
        this.ShowPillMiniBadges := this.ReadBool("Appearance", "ShowPillMiniBadges", 1)
        this.ExcludeFromCapture := this.ReadBool("Appearance", "ExcludeFromCapture", 1)
        this.HudVisibilityMode := NormalizeHudVisibilityMode(this.Read("Appearance", "HudVisibilityMode", "Always"))
        this.ShowSceneIndicator := this.ReadBool("Appearance", "ShowSceneIndicator", 0)
        this.GroupSceneWithMicHud := this.ReadBool("Appearance", "GroupSceneWithMicHud", 1)
        this.KioskPin := Trim(this.Read("Settings", "KioskPin", ""))
        this.ConfirmBeforeStopRecording := this.ReadBool("Settings", "ConfirmBeforeStopRecording", 1)
        this.ExitBrbSafelyMuted := this.ReadBool("Settings", "ExitBrbSafelyMuted", 1)
        this.OpacityLevel := this.ReadInt("Appearance", "OpacityLevel", UIConstants.OPACITY_FROSTED)
        if (this.OpacityLevel < 1 || this.OpacityLevel > 255)
            this.OpacityLevel := UIConstants.OPACITY_FROSTED

        this.IndicatorScale := this.ReadFloat("Appearance", "IndicatorScale", 1.0)
        if (this.IndicatorScale <= 0.0 || this.IndicatorScale > 10.0)
            this.IndicatorScale := 1.0

        this.FirstRun := this.ReadBool("Settings", "FirstRun", 1)
        this.IsMuted := this.ReadBool("Settings", "IsMuted", 0)
        this.StartWithWindows := this.ReadBool("Settings", "StartWithWindows", 0)
        this.AutoCheckUpdates := this.ReadBool("Settings", "AutoCheckUpdates", 1)
        this.UpdateChannel := (StrLower(Trim(this.Read("Settings", "UpdateChannel", "Stable"))) = "nightly") ? "Nightly" : "Stable"
        lastUpd := Trim(this.Read("Settings", "LastUpdateCheckEpoch", "0"))
        this.LastUpdateCheckEpoch := IsInteger(lastUpd) ? Integer(lastUpd) : 0
        this.SkippedUpdateVersion := Trim(this.Read("Settings", "SkippedUpdateVersion", ""))
        this.SceneResetDelayMs := Max(50, Min(1500, this.ReadInt("Settings", "SceneResetDelayMs", UIConstants.DEFAULT_SCENE_RESET_DELAY_MS)))
        this._LoadOrMigrateRemoteGesturePrefs()

        this.savedX := this.Read("Position", "X", "Default")
        this.savedY := this.Read("Position", "Y", "Default")
        this.savedXRatio := this.Read("Position", "XRatio", "")
        this.savedYRatio := this.Read("Position", "YRatio", "")
        this.sceneSavedX := this.Read("ScenePosition", "X", "Default")
        this.sceneSavedY := this.Read("ScenePosition", "Y", "Default")
        this.sceneSavedXRatio := this.Read("ScenePosition", "XRatio", "")
        this.sceneSavedYRatio := this.Read("ScenePosition", "YRatio", "")
        if (IsSet(ConfigStore) && FileExist(this.ConfigFile)) {
            if (Trim(IniRead(this.ConfigFile, "ConfigMeta", "SchemaVersion", "")) = "")
                try IniWrite(ConfigStore.CURRENT_SCHEMA_VERSION, this.ConfigFile, "ConfigMeta", "SchemaVersion")
        }
        this._BackupDeferred(true)
    }

    _LoadOrMigrateRemoteGesturePrefs() {
        ver := this.ReadInt("Gestures", "GestureConfigVersion", 0)
        defs := GetDefaultPillGestures("remote")
        if (ver < UIConstants.CURRENT_GESTURE_CONFIG_VERSION) {
            this.GestureConfigVersion := UIConstants.CURRENT_GESTURE_CONFIG_VERSION
            this.ShowSceneIndicator := false
            this.WriteBool("Appearance", "ShowSceneIndicator", 0)
            this.Write("Gestures", "GestureConfigVersion", this.GestureConfigVersion)
            for k, defVal in defs {
                this.%k% := defVal
                this.Write("Gestures", k, defVal)
            }
            return
        }
        this.GestureConfigVersion := ver
        for k, defVal in defs {
            kind := InStr(k, "Mic") = 1 ? "mic" : (InStr(k, "Rec") = 1 ? "rec" : "scene")
            this.%k% := NormalizePillGestureAction(kind, this.Read("Gestures", k, defVal), defVal)
        }
    }

    ResetPosition() {
        this.savedX := "Default"
        this.savedY := "Default"
        this.savedXRatio := ""
        this.savedYRatio := ""
        this.Write("Position", "X", "Default")
        this.Write("Position", "Y", "Default")
        this.Write("Position", "XRatio", "")
        this.Write("Position", "YRatio", "")
    }

    ResetScenePosition() {
        this.sceneSavedX := "Default"
        this.sceneSavedY := "Default"
        this.sceneSavedXRatio := ""
        this.sceneSavedYRatio := ""
        this.Write("ScenePosition", "X", "Default")
        this.Write("ScenePosition", "Y", "Default")
        this.Write("ScenePosition", "XRatio", "")
        this.Write("ScenePosition", "YRatio", "")
    }

    ResetAppearance() {
        this.ShowText := false
        this.MonoIcon := false
        this.CornerStyle := "rounded"
        this.SleekCorners := false
        this._cornerStyleExplicit := true
        this.AggressivePulse := false
        this.EnableAudioCue := false
        this.EnableMuteToast := false
        this.EnableHudClickActions := true
        this.EnableMagneticSnap := true
        this.HudClickThrough := false
        this.HudAutoDodge := false
        this.LockHudPosition := false
        this.EnableIdleAutoDim := false
        this.ShowPillMiniBadges := true
        this.ExcludeFromCapture := true
        this.GroupSceneWithMicHud := true
        this.OpacityLevel := UIConstants.OPACITY_FROSTED
        this.IndicatorScale := 1.0
        this.ThemeMode := "System"
        this.HudColorPreset := "Standard"
        this.CustomLiveHex := "107C10"
        this.CustomMutedHex := "C42B1C"
        Theme.SetMode("System")

        this.WriteBool("Appearance", "ShowText", false)
        this.WriteBool("Appearance", "MonoIcon", false)
        this.Write("Appearance", "CornerStyle", "rounded")
        this.WriteBool("Appearance", "SleekCorners", false)
        this.WriteBool("Appearance", "AggressivePulse", false)
        this.WriteBool("Appearance", "EnableAudioCue", false)
        this.WriteBool("Appearance", "EnableMuteToast", false)
        this.WriteBool("Appearance", "EnableVoiceWhileMutedAlert", true)
        this.EnableAlertNotifications := true
        this.AlertMicMutedVoice := true
        this.AlertDeadAirMic := true
        this.AlertAudioClipping := true
        this.AlertRecReminder := true
        this.AlertFeedHealth := true
        this.AlertVersionMismatch := true
        this.AlertStageNudges := true
        this.AlertStageTimer := true
        this.WriteBool("Alerts", "EnableAlertNotifications", true)
        this.WriteBool("Alerts", "AlertMicMutedVoice", true)
        this.WriteBool("Alerts", "AlertDeadAirMic", true)
        this.WriteBool("Alerts", "AlertAudioClipping", true)
        this.WriteBool("Alerts", "AlertRecReminder", true)
        this.WriteBool("Alerts", "AlertFeedHealth", true)
        this.WriteBool("Alerts", "AlertVersionMismatch", true)
        this.WriteBool("Alerts", "AlertStageNudges", true)
        this.WriteBool("Alerts", "AlertStageTimer", true)
        this.WriteBool("Appearance", "EnableHudClickActions", true)
        this.WriteBool("Appearance", "EnableMagneticSnap", true)
        this.WriteBool("Appearance", "HudClickThrough", false)
        this.WriteBool("Appearance", "HudAutoDodge", false)
        this.WriteBool("Appearance", "LockHudPosition", false)
        this.WriteBool("Appearance", "EnableIdleAutoDim", false)
        this.WriteBool("Appearance", "ShowPillMiniBadges", true)
        this.WriteBool("Appearance", "ExcludeFromCapture", true)
        this.WriteBool("Appearance", "GroupSceneWithMicHud", true)
        this.Write("Appearance", "OpacityLevel", this.OpacityLevel)
        this.Write("Appearance", "IndicatorScale", this.IndicatorScale)
        this.Write("Appearance", "ThemeMode", this.ThemeMode)
        this.Write("Appearance", "HudColorPreset", this.HudColorPreset)
        this.Write("Appearance", "CustomLiveHex", this.CustomLiveHex)
        this.Write("Appearance", "CustomMutedHex", this.CustomMutedHex)
    }
}

class RemoteState {
    obsWs := ""
    obsConnected := false
    connStatus := "searching"
    _sawAuthChallenge := false
    activeHost := ""
    candidateIndex := 1
    candidates := []
    usingRelayFallback := false
    usingBridge := false
    usingDirectObsFallback := false
    relayReplayGuard := ""
    _relayOutSeq := 0
    _relaySessionId := ""
    _relayPeerLegacy := false
    _pendingWanBootstrap := ""
    _wanBootstrapRetryTimerFn := ""
    _wanReceivedFirstSync := false
    hostBootId := ""
    lastStateSeq := 0

    isMuted := false
    micHoldProgress := 0.0
    micHoldStage := 0
    sceneHoldStage := 0
    _pillTapTimers := Map()
    recState := 0
    obsRecState := 0
    confRecState := 0
    recSourceTag := ""
    unreadChatCount := 0
    recSeconds := 0
    stopRecConfirmUntil := 0
    streamDropWarn := false
    voiceWhileMuted := false
    osMicMutedDrift := false
    lowDiskWarnLevel := 0
    lowDiskMb := -1
    deadMicWarn := false
    audioClippingWarn := false
    recReminderState := "none"
    studioModeActive := false
    activeScene := "Scene"
    previewScene := ""
    previousProgramScene := ""
    scenes := []
    quickNudges := []
    isStandby := false
    standbyScene := "BRB"
    standbySnapshot := ""
    timerState := "stopped"
    timerRemainingSec := 600
    timerPresetSec := 600
    slideIndex := 0
    slideTotal := 0
    slideTitle := ""
    slideNotes := ""
    meetBgTabWarn := false
    quickDeckGui := ""
    quickDeckCtrls := ""
    _lastVoiceWarnTick := 0
    presenterTickFn := ""
    recTickFn := ""
    _bridgeHandshakeTimerFn := ""
    baseAlpha := 220
    currentAlpha := 220
    breathDir := -5
    animSeq := 0
    isDraggingHud := false
    isAutoDodged := false
    isIdleDimmed := false
    lastActivityTick := 0

    dragTimerFn := ""
    breathTimerFn := ""
    autoDodgeTimerFn := ""
    idleDimTimerFn := ""
    reconnectTimerFn := ""
    heartbeatTimerFn := ""
    lanRepromoteTimerFn := ""
    _pongWatchdogTimerFn := ""
    lastRxTick := -1
    rxSeq := 0
    connGen := 0
    _lastWakeReconnectTick := 0
    isSystemSuspending := false
    lanFailoverBudgetMs := 5500
    lanRepromoteIntervalMs := 8000
    discoverPort := 4457
    _lanCycleStartTick := 0
    _didUdpShiftFollow := false
    remoteDeckHotIfFn := ""
    rebuildTrayFn := ""
    syncTrayStatusFn := ""
    refreshHelpFn := ""
    refreshHudFn := ""
    _lastTrayStatusText := ""
    _trayMenuOpen := false
    _trayMenuCloseUntil := 0
    _pendingTrayRebuild := false
    pointerHotIfFn := ""
    activePointerKey := ""
    activeToggleMuteHk := ""
    activeExitHk := ""
    activeRemoteNextSlideHk := ""
    activeRemotePrevSlideHk := ""
    activeRemoteTransitionHk := ""
    onRemoteCloseSignal := ""

    MicGui := ""
    SceneGui := ""
    IconFont := ""

    baseWidth := 80
    baseHeight := 40
    hudGap := 6
    recHeight := 34
    recW := 40
    chatW := 34
    row3Height := 30
    studioW := 28
    sceneW := 152
    sceneH := 30
    miniTextSize := 9.0
    iconSize := 18
    textSize := 13
    savedX := 0
    savedY := 0
    sceneSavedX := 0
    sceneSavedY := 0
    _groupedSceneAbove := true
    sceneHoldProgress := 0.0
    sceneResetInProgress := false
    pendingSceneResetTarget := ""
    sceneResetWatchdogFn := ""
    sceneMarqueeOffset := 0.0
    sceneMarqueePhase := "pause_start"
    sceneMarqueeTicks := 0
    sceneMarqueeMaxOffset := 0.0
    sceneMarqueeTextW := 0.0
    sceneMarqueeSpan := 0.0
    sceneMarqueeFontPt := 8.5
    sceneMarqueeLastTick := 0
    sceneMarqueeTimerFn := ""
    _sceneMeasureCache := ""

    colors := {
        live: UIConstants.COLOR_LIVE,
        muted: UIConstants.COLOR_MUTED,
        borderLive: UIConstants.BORDER_LIVE,
        borderMuted: UIConstants.BORDER_MUTED,
        iconLive: UIConstants.ICON_LIVE,
        iconMuted: UIConstants.ICON_MUTED,
        scene: "1E2430",
        sceneBorder: "475569",
        sceneText: "F8FAFC"
    }

    __New(cfg) {
        this.isMuted := cfg.IsMuted
        this.baseAlpha := cfg.OpacityLevel
        this.currentAlpha := cfg.OpacityLevel
        this.breathDir := cfg.AggressivePulse ? -UIConstants.PULSE_STEP_AGGRESSIVE : -UIConstants.PULSE_STEP_NORMAL

        osBuild := Integer(StrSplit(A_OSVersion, ".")[3])
        this.IconFont := (osBuild >= 22000) ? "Segoe Fluent Icons" : "Segoe MDL2 Assets"

        this.breathTimerFn := BreathingAnimation.Bind(cfg, this)
        this.autoDodgeTimerFn := AutoDodgeTick.Bind(cfg, this)
        this.lastActivityTick := A_TickCount
        this.idleDimTimerFn := RemoteIdleDimTick.Bind(cfg, this)
        this.reconnectTimerFn := ConnectToRemoteOBS.Bind(cfg, this)
        this.heartbeatTimerFn := RemoteHeartbeatTick.Bind(cfg, this)
        this.lanRepromoteTimerFn := TryPromoteRemoteWanToLan.Bind(cfg, this)
        this.presenterTickFn := RemoteTimerTick.Bind(cfg, this)
        this.recTickFn := RemoteLocalRecTick.Bind(cfg, this)
        this.sceneMarqueeTimerFn := RemoteSceneMarqueeTick.Bind(cfg, this)
        this.pointerHotIfFn := CheckRemotePointerEnable.Bind(cfg)

        this.ComputeDimensions(cfg)
    }

    NotifyTrayStatus() {
        try {
            if (IsObject(this.syncTrayStatusFn))
                this.syncTrayStatusFn.Call()
            else if (IsObject(this.rebuildTrayFn))
                this.rebuildTrayFn.Call()
        }
    }

    StopAllTimers() {
        return StopAllRemoteTimers(this)
    }

    ComputeDimensions(cfg) {
        cLive := (IsObject(cfg) && cfg.HasOwnProp("CustomLiveHex")) ? cfg.CustomLiveHex : "107C10"
        cMuted := (IsObject(cfg) && cfg.HasOwnProp("CustomMutedHex")) ? cfg.CustomMutedHex : "C42B1C"
        this.colors := UIConstants.GetColorPalette(cfg.HasOwnProp("HudColorPreset") ? cfg.HudColorPreset : "Standard", cLive, cMuted)
        this.baseWidth := Round((cfg.ShowText ? UIConstants.BASE_WIDTH_TEXT : UIConstants.BASE_WIDTH_ICON) * cfg.IndicatorScale)
        this.baseHeight := Round(UIConstants.BASE_HEIGHT * cfg.IndicatorScale)
        this.sceneH := Round(UIConstants.ROW3_HEIGHT * cfg.IndicatorScale)
        this.sceneW := Max(112, Round(Max(UIConstants.BASE_WIDTH_TEXT, 148) * cfg.IndicatorScale))
        this.miniTextSize := Max(7.0, Round(UIConstants.MINI_TEXT_SIZE * cfg.IndicatorScale, 1))
        this.iconSize := Max(1, Round(UIConstants.MIC_ICON_SIZE * cfg.IndicatorScale))
        this.textSize := Max(1, Round(UIConstants.MIC_TEXT_SIZE * cfg.IndicatorScale))

        rawX := cfg.savedX
        rawY := cfg.savedY
        hasRatio := (cfg.HasOwnProp("savedXRatio") && cfg.HasOwnProp("savedYRatio")
            && cfg.savedXRatio != "" && cfg.savedYRatio != ""
            && IsNumber(cfg.savedXRatio) && IsNumber(cfg.savedYRatio))
        if (rawX = "Default" || rawY = "Default" || (!hasRatio && (!IsInteger(rawX) || !IsInteger(rawY)))) {
            MonitorGetWorkArea(1, &Left, &Top, &Right, &Bottom)
            this.savedX := Max(Left + UIConstants.SCREEN_MIN_PAD, Right - this.baseWidth - UIConstants.SCREEN_MARGIN_X)
            this.savedY := Max(Top + UIConstants.SCREEN_MIN_PAD, Bottom - this.baseHeight - UIConstants.SCREEN_MARGIN_Y)
        } else if (hasRatio) {
            vLeft := SysGet(76), vTop := SysGet(77)
            vRight := vLeft + SysGet(78), vBottom := vTop + SysGet(79)
            pos := ResolvePositionFromRatio(cfg.savedXRatio, cfg.savedYRatio, this.baseWidth, this.baseHeight, vLeft, vTop, vRight, vBottom)
            this.savedX := pos.x
            this.savedY := pos.y
        } else {
            sx := Integer(rawX), sy := Integer(rawY)
            if (IsSet(CaptureSafety)) {
                clamped := CaptureSafety.ClampRectToMonitors(sx, sy, this.baseWidth, this.baseHeight)
                this.savedX := clamped.x
                this.savedY := clamped.y
            } else {
                vLeft := SysGet(76), vTop := SysGet(77)
                vRight := vLeft + SysGet(78), vBottom := vTop + SysGet(79)
                this.savedX := Max(vLeft, Min(sx, vRight - this.baseWidth))
                this.savedY := Max(vTop, Min(sy, vBottom - this.baseHeight))
            }
        }

        isGrouped := cfg.HasOwnProp("GroupSceneWithMicHud") ? !!cfg.GroupSceneWithMicHud : true
        if (isGrouped && cfg.HasOwnProp("ShowSceneIndicator") && cfg.ShowSceneIndicator) {
            gl := LayoutGroupedRemoteHudGeometry(cfg, this, this.savedX, this.savedY)
            this.savedX := gl.micX
            this.savedY := gl.micY
            this.sceneSavedX := gl.sceneX
            this.sceneSavedY := gl.sceneY
            this._groupedSceneAbove := gl.sceneAbove
        } else {
            sRawX := cfg.HasOwnProp("sceneSavedX") ? cfg.sceneSavedX : "Default"
            sRawY := cfg.HasOwnProp("sceneSavedY") ? cfg.sceneSavedY : "Default"
            sHasRatio := (cfg.HasOwnProp("sceneSavedXRatio") && cfg.HasOwnProp("sceneSavedYRatio")
                && cfg.sceneSavedXRatio != "" && cfg.sceneSavedYRatio != ""
                && IsNumber(cfg.sceneSavedXRatio) && IsNumber(cfg.sceneSavedYRatio))
            if (sRawX = "Default" || sRawY = "Default" || (!sHasRatio && (!IsInteger(sRawX) || !IsInteger(sRawY)))) {
                wa := GetRemoteMonitorWorkArea(this.savedX, this.savedY, this.baseWidth, this.baseHeight)
                defX := this.savedX + Round((this.baseWidth - this.sceneW) / 2)
                defY := this.savedY - this.sceneH - this.hudGap
                if (defY < wa.top + 4)
                    defY := this.savedY + this.baseHeight + this.hudGap
                if (IsSet(CaptureSafety)) {
                    clSc := CaptureSafety.ClampRectToMonitors(defX, defY, this.sceneW, this.sceneH)
                    this.sceneSavedX := clSc.x
                    this.sceneSavedY := clSc.y
                } else {
                    this.sceneSavedX := Max(wa.left, Min(defX, wa.right - this.sceneW))
                    this.sceneSavedY := Max(wa.top, Min(defY, wa.bottom - this.sceneH))
                }
            } else if (sHasRatio) {
                vLeft := SysGet(76), vTop := SysGet(77)
                vRight := vLeft + SysGet(78), vBottom := vTop + SysGet(79)
                sPos := ResolvePositionFromRatio(cfg.sceneSavedXRatio, cfg.sceneSavedYRatio, this.sceneW, this.sceneH, vLeft, vTop, vRight, vBottom)
                this.sceneSavedX := sPos.x
                this.sceneSavedY := sPos.y
            } else {
                scX := Integer(sRawX), scY := Integer(sRawY)
                if (IsSet(CaptureSafety)) {
                    clSc := CaptureSafety.ClampRectToMonitors(scX, scY, this.sceneW, this.sceneH)
                    this.sceneSavedX := clSc.x
                    this.sceneSavedY := clSc.y
                } else {
                    vLeft := SysGet(76), vTop := SysGet(77)
                    vRight := vLeft + SysGet(78), vBottom := vTop + SysGet(79)
                    this.sceneSavedX := Max(vLeft, Min(scX, vRight - this.sceneW))
                    this.sceneSavedY := Max(vTop, Min(scY, vBottom - this.sceneH))
                }
            }
        }
    }
}

AppConfig := RemoteConfig()
if (IsSet(CaptureSafety)) {
    CaptureSafety.SetGlobalExclude(AppConfig.ExcludeFromCapture)
    CaptureSafety.ForcePrimaryMonitorPopups := true ; #3: Pin ALL Windows Remote alerts strictly to OS Main / Primary Display
    CaptureSafety.SetAlertsEnabled(AppConfig.EnableAlertNotifications)
}
Theme.Init(AppConfig.ThemeMode)
AppState := RemoteState(AppConfig)
DiagnosticLogger.BindContext(AppConfig, AppState)
AppState.rebuildTrayFn := BuildRemoteTrayMenu.Bind(AppConfig, AppState)
AppState.syncTrayStatusFn := SyncRemoteTrayStatus.Bind(AppConfig, AppState)
AppState.refreshHudFn := RefreshRemoteHudAppearance.Bind(AppConfig, AppState)

; === INITIALIZE HUD & HOTKEYS ===
InitRemoteHUD(AppConfig, AppState)
BuildRemoteTrayMenu(AppConfig, AppState)
RegisterRemotePointerHotkey(AppConfig, AppState)
RegisterRemoteAppHotkeys(AppConfig, AppState)
OnMessage(0x0218, OnRemotePowerBroadcast.Bind(AppConfig, AppState))
AppState.wtsMsgGui := Gui("-Caption +ToolWindow", "PresenterSync_RemoteWtsMsg")
try DllCall("Wtsapi32\WTSRegisterSessionNotification", "Ptr", AppState.wtsMsgGui.Hwnd, "UInt", 0)
OnMessage(0x02B1, (wParam, lParam, msg, hwnd) => HandleRemoteWtsSessionChange(wParam, AppConfig, AppState, VerifyOrReconnectRemote.Bind(AppConfig, AppState, "unlock")))
ArcadeVault.RegisterGame("snake", "HUD Snake", "!^+s", "Ctrl+Alt+Shift+S", (c, s) => HudSnake.Toggle(c, s), () => HudSnake.Stop())
ArcadeVault.RegisterGame("asteroids", "Asteroid Blaster", "!^+a", "Ctrl+Alt+Shift+A", (c, s) => GameAsteroids.Toggle(c, s), () => GameAsteroids.Stop())
ArcadeVault.RegisterGame("brick_breaker", "Brick Breaker", "!^+b", "Ctrl+Alt+Shift+B", (c, s) => GameBrickBreaker.Toggle(c, s), () => GameBrickBreaker.Stop())
ArcadeVault.RegisterGame("cyber_pong", "Cyber Pong", "!^+h", "Ctrl+Alt+Shift+H", (c, s) => GameCyberPong.Toggle(c, s), () => GameCyberPong.Stop())
ArcadeVault.RegisterGame("flappy", "Clicker Flappy / Wave", "!^+f", "Ctrl+Alt+Shift+F", (c, s) => GameClickerFlappy.Toggle(c, s), () => GameClickerFlappy.Stop())
ArcadeVault.RegisterGame("tron", "Neon Light Cycles (TRON)", "!^+t", "Ctrl+Alt+Shift+T", (c, s) => GameLightCycles.Toggle(c, s), () => GameLightCycles.Stop())
ArcadeVault.RegisterGame("pac_grid", "Neon Pac-Grid", "!^+c", "Ctrl+Alt+Shift+C", (c, s) => GamePacGrid.Toggle(c, s), () => GamePacGrid.Stop())
ArcadeVault.RegisterGame("missile_defense", "Missile Defense", "!^+m", "Ctrl+Alt+Shift+M", (c, s) => GameMissileDefense.Toggle(c, s), () => GameMissileDefense.Stop())
ArcadeVault.RegisterGame("block_drop", "Neon Block Drop", "!^+d", "Ctrl+Alt+Shift+D", (c, s) => GameBlockDrop.Toggle(c, s), () => GameBlockDrop.Stop())
ArcadeVault.RegisterGame("dino", "Dino Runner", "!^+r", "Ctrl+Alt+Shift+R", (c, s) => GameDinoRunner.Toggle(c, s), () => GameDinoRunner.Stop())
ArcadeVault.BindVaultHotkey(AppConfig, AppState)
StartBackgroundUpdateChecker(AppConfig, "PresenterSync_Remote.exe")

; === FIRST-RUN / CONNECTION PROMPT ===
if (g_RemoteCli.pairingUri != "") {
    parsedUri := ParseRemotePairingUri(g_RemoteCli.pairingUri)
    if IsObject(parsedUri) {
        AppConfig.NetworkMode := parsedUri.networkMode
        if (parsedUri.hostAddress != "")
            AppConfig.HostAddress := parsedUri.hostAddress
        AppConfig.HostPort := parsedUri.hostPort
        AppConfig.BridgePort := parsedUri.bridgePort
        if (parsedUri.HasOwnProp("hostUuid") && parsedUri.hostUuid != "") {
            isNewHost := (AppConfig.PairedHostUuid != "" && StrLower(Trim(AppConfig.PairedHostUuid)) != StrLower(Trim(parsedUri.hostUuid)))
            AppConfig.PairedHostUuid := parsedUri.hostUuid
            if (isNewHost && parsedUri.obsPassword = "") {
                AppConfig.ObsPassword := ""
                AppConfig.SessionToken := ""
                AppConfig.DirectObsFallbackAllowed := false
            }
        } else if (parsedUri.internetPairingCode != "" && AppConfig.InternetPairingCode != "" && StrUpper(Trim(parsedUri.internetPairingCode)) != StrUpper(Trim(AppConfig.InternetPairingCode)) && parsedUri.obsPassword = "") {
            AppConfig.ObsPassword := ""
            AppConfig.SessionToken := ""
            AppConfig.DirectObsFallbackAllowed := false
            AppConfig.PairedHostUuid := ""
        }
        if (parsedUri.sessionCode != "")
            AppConfig.SessionPairingCode := parsedUri.sessionCode
        if (parsedUri.obsPassword != "")
            AppConfig.ObsPassword := parsedUri.obsPassword
        if (parsedUri.targetMicName != "")
            AppConfig.TargetMicName := parsedUri.targetMicName
        if (parsedUri.internetPairingCode != "")
            AppConfig.InternetPairingCode := parsedUri.internetPairingCode
        if (parsedUri.HasOwnProp("hudColorPreset") && parsedUri.hudColorPreset != "") {
            AppConfig.HudColorPreset := NormalizeHudColorPreset(parsedUri.hudColorPreset)
            AppConfig.Write("Appearance", "HudColorPreset", AppConfig.HudColorPreset)
        }
        if (parsedUri.HasOwnProp("customLiveHex") && parsedUri.customLiveHex != "") {
            AppConfig.CustomLiveHex := NormalizeColorHex(parsedUri.customLiveHex, AppConfig.CustomLiveHex)
            AppConfig.Write("Appearance", "CustomLiveHex", AppConfig.CustomLiveHex)
        }
        if (parsedUri.HasOwnProp("customMutedHex") && parsedUri.customMutedHex != "") {
            AppConfig.CustomMutedHex := NormalizeColorHex(parsedUri.customMutedHex, AppConfig.CustomMutedHex)
            AppConfig.Write("Appearance", "CustomMutedHex", AppConfig.CustomMutedHex)
        }
        AppState.ComputeDimensions(AppConfig)
        ApplyMicAppearance(AppConfig, AppState)
        if (AppConfig.SessionPairingCode != "" && AppConfig.NetworkMode = "LAN") {
            uriPairRes := PairRemoteWithHostBridge(AppConfig.HostAddress, AppConfig.BridgePort, AppConfig.SessionPairingCode, AppConfig.DeviceId, GetRemoteDisplayDeviceName(AppConfig))
            if (uriPairRes.ok)
                ApplyBridgePairResultToConfig(AppConfig, uriPairRes)
        }
        AppConfig.FirstRun := false
        SaveRemoteConnectionSettingsToIni(AppConfig)
    }
}

if (AppConfig.FirstRun || (AppConfig.NetworkMode = "Internet" ? (AppConfig.InternetPairingCode = "") : (AppConfig.HostAddress = "" && AppConfig.SessionPairingCode = "" && AppConfig.SessionToken = ""))) {
    ShowRemoteConnectionUI(AppConfig, AppState, true)
} else {
    ; Start network connection
    SetTimer AppState.reconnectTimerFn, -100
}

; --- REMOTE NETWORKING ENGINE ---

GetRemoteEffectiveAlpha(state) {
    if (IsObject(state) && state.HasOwnProp("isAutoDodged") && state.isAutoDodged)
        return Min(state.baseAlpha, UIConstants.DODGE_ALPHA)
    if (IsObject(state) && state.HasOwnProp("isIdleDimmed") && state.isIdleDimmed)
        return Min(state.baseAlpha, 90)
    return state.baseAlpha
}

NotifyRemoteActivity(cfg, state) {
    if (!IsObject(state))
        return
    state.lastActivityTick := A_TickCount
    if (state.HasOwnProp("isIdleDimmed") && state.isIdleDimmed) {
        state.isIdleDimmed := false
        state.currentAlpha := GetRemoteEffectiveAlpha(state)
        if (state.HasOwnProp("MicGui") && IsGuiValid(state.MicGui))
            try Gdip.SetLayeredAlpha(state.MicGui.Hwnd, state.currentAlpha)
        if (state.HasOwnProp("SceneGui") && IsGuiValid(state.SceneGui) && _ShouldShowRemoteSceneHud(cfg, state))
            try Gdip.SetLayeredAlpha(state.SceneGui.Hwnd, state.currentAlpha)
    }
}

UpdateRemoteIdleDimTimer(cfg, state) {
    if (!IsObject(state) || !state.HasOwnProp("idleDimTimerFn") || !state.idleDimTimerFn)
        return
    needDim := (IsObject(cfg) && cfg.HasOwnProp("ShowIndicator") && cfg.ShowIndicator
        && cfg.HasOwnProp("EnableIdleAutoDim") && cfg.EnableIdleAutoDim
        && state.HasOwnProp("MicGui") && IsGuiValid(state.MicGui))
    SetTimer(state.idleDimTimerFn, needDim ? 1000 : 0)
    if (!needDim && state.HasOwnProp("isIdleDimmed") && state.isIdleDimmed) {
        state.isIdleDimmed := false
        state.currentAlpha := GetRemoteEffectiveAlpha(state)
        if (IsGuiValid(state.MicGui))
            try Gdip.SetLayeredAlpha(state.MicGui.Hwnd, state.currentAlpha)
        if (state.HasOwnProp("SceneGui") && IsGuiValid(state.SceneGui) && _ShouldShowRemoteSceneHud(cfg, state))
            try Gdip.SetLayeredAlpha(state.SceneGui.Hwnd, state.currentAlpha)
    }
}

RemoteIdleDimTick(cfg, state) {
    if (!IsObject(cfg) || !IsObject(state))
        return
    if (!cfg.HasOwnProp("EnableIdleAutoDim") || !cfg.EnableIdleAutoDim || !cfg.ShowIndicator)
        return
    if (!state.HasOwnProp("MicGui") || !IsGuiValid(state.MicGui) || state.isDraggingHud)
        return
    pt := Buffer(8, 0)
    if (DllCall("GetCursorPos", "Ptr", pt, "Int")) {
        mx := NumGet(pt, 0, "Int"), my := NumGet(pt, 4, "Int")
        overMic := (mx >= state.savedX && mx <= (state.savedX + state.baseWidth)
            && my >= state.savedY && my <= (state.savedY + state.baseHeight))
        overScene := (_ShouldShowRemoteSceneHud(cfg, state) && mx >= state.sceneSavedX && mx <= (state.sceneSavedX + state.sceneW)
            && my >= state.sceneSavedY && my <= (state.sceneSavedY + state.sceneH))
        if (overMic || overScene) {
            NotifyRemoteActivity(cfg, state)
            return
        }
    }
    if (!state.isIdleDimmed && (A_TickCount - state.lastActivityTick) >= 10000) {
        state.isIdleDimmed := true
        state.currentAlpha := GetRemoteEffectiveAlpha(state)
        try Gdip.SetLayeredAlpha(state.MicGui.Hwnd, state.currentAlpha)
        if (state.HasOwnProp("SceneGui") && IsGuiValid(state.SceneGui) && _ShouldShowRemoteSceneHud(cfg, state))
            try Gdip.SetLayeredAlpha(state.SceneGui.Hwnd, state.currentAlpha)
    }
}

RefreshRemoteMicHudAlpha(cfg, state) {
    if (!IsObject(state) || !state.HasOwnProp("MicGui") || !IsObject(state.MicGui))
        return
    state.currentAlpha := GetRemoteEffectiveAlpha(state)
    ApplyMicAppearance(cfg, state)
}

SyncRemoteBreathTimer(cfg, state) {
    if (!IsObject(cfg) || !IsObject(state) || !state.HasOwnProp("breathTimerFn") || !state.breathTimerFn)
        return
    if (state.isMuted && cfg.ShowIndicator && state.obsConnected) {
        state.breathDir := cfg.AggressivePulse ? -UIConstants.PULSE_STEP_AGGRESSIVE : -UIConstants.PULSE_STEP_NORMAL
        SetTimer state.breathTimerFn, (cfg.AggressivePulse ? UIConstants.PULSE_INTERVAL_AGGRESSIVE : UIConstants.PULSE_INTERVAL_NORMAL)
    } else {
        SetTimer state.breathTimerFn, 0
    }
}

HandleRemoteAuthFailure(cfg, state, ws, statusCode, trayMsg) {
    state.connStatus := statusCode
    state._sawAuthChallenge := false
    state.obsConnected := false
    state.usingBridge := false
    state.usingDirectObsFallback := false
    StopRemoteSessionTimers(state, true)
    CloseRemoteSocketRef(ws, state, true)
    RefreshRemoteMicHudAlpha(cfg, state)
    state.NotifyTrayStatus()
    if (trayMsg != "" && (!IsObject(cfg) || !cfg.HasOwnProp("EnableAlertNotifications") || cfg.EnableAlertNotifications))
        TrayTip(trayMsg, "PresenterSync Remote", 3)
}

ApplyRemoteRelayTelemetryPacket(cfg, state, telObj) {
    if (!IsObject(telObj))
        return
    SyncRemoteBridgeTelemetry(cfg, state, {
        recState: telObj.recState,
        recSeconds: telObj.recSeconds,
        streamDropWarn: telObj.streamDropWarn,
        voiceWhileMuted: telObj.voiceWhileMuted,
        osMicMutedDrift: telObj.HasOwnProp("osMicMutedDrift") ? !!telObj.osMicMutedDrift : state.osMicMutedDrift,
        lowDiskWarnLevel: telObj.HasOwnProp("lowDiskWarnLevel") ? Integer(telObj.lowDiskWarnLevel) : state.lowDiskWarnLevel,
        lowDiskMb: telObj.HasOwnProp("lowDiskMb") ? Integer(telObj.lowDiskMb) : state.lowDiskMb,
        deadMicWarn: telObj.HasOwnProp("deadMicWarn") ? !!telObj.deadMicWarn : state.deadMicWarn,
        audioClippingWarn: telObj.HasOwnProp("audioClippingWarn") ? !!telObj.audioClippingWarn : (state.HasOwnProp("audioClippingWarn") ? !!state.audioClippingWarn : false),
        recReminderState: telObj.HasOwnProp("recReminderState") ? String(telObj.recReminderState) : (state.HasOwnProp("recReminderState") ? String(state.recReminderState) : "none"),
        slideIndex: telObj.HasOwnProp("slideIndex") ? Max(0, Integer(telObj.slideIndex)) : state.slideIndex,
        slideTotal: telObj.HasOwnProp("slideTotal") ? Max(0, Integer(telObj.slideTotal)) : state.slideTotal,
        slideTitle: telObj.HasOwnProp("slideTitle") && telObj.slideTitle != "" ? String(telObj.slideTitle) : state.slideTitle,
        isStandby: telObj.isStandby,
        timerState: (telObj.timerState != "" ? telObj.timerState : state.timerState),
        timerRemainingSec: telObj.timerRemainingSec,
        timerPresetSec: telObj.timerPresetSec,
        activeScene: (telObj.activeScene != "" ? telObj.activeScene : state.activeScene),
        scenes: telObj.scenes,
        sceneFreezeState: telObj.HasOwnProp("sceneFreezeState") ? telObj.sceneFreezeState : "ok",
        sceneFreezeSource: telObj.HasOwnProp("sceneFreezeSource") ? telObj.sceneFreezeSource : "",
        sceneFreezeReason: telObj.HasOwnProp("sceneFreezeReason") ? telObj.sceneFreezeReason : "",
        sceneFreezeSinceMs: telObj.HasOwnProp("sceneFreezeSinceMs") ? Max(0, Integer(telObj.sceneFreezeSinceMs)) : 0,
        dualDeckEnabled: telObj.HasOwnProp("dualDeckEnabled") ? !!telObj.dualDeckEnabled : (state.HasOwnProp("dualDeckEnabled") ? !!state.dualDeckEnabled : false),
        dualDeckMode: telObj.HasOwnProp("dualDeckMode") ? String(telObj.dualDeckMode) : (state.HasOwnProp("dualDeckMode") ? String(state.dualDeckMode) : "Off"),
        dualDeckLinked: telObj.HasOwnProp("dualDeckLinked") ? !!telObj.dualDeckLinked : (state.HasOwnProp("dualDeckLinked") ? !!state.dualDeckLinked : true),
        dualDeckLabelA: telObj.HasOwnProp("dualDeckLabelA") ? String(telObj.dualDeckLabelA) : (state.HasOwnProp("dualDeckLabelA") ? String(state.dualDeckLabelA) : "Deck A"),
        dualDeckLabelB: telObj.HasOwnProp("dualDeckLabelB") ? String(telObj.dualDeckLabelB) : (state.HasOwnProp("dualDeckLabelB") ? String(state.dualDeckLabelB) : "Deck B"),
        dualDeckSlideA: telObj.HasOwnProp("dualDeckSlideA") ? Max(0, Integer(telObj.dualDeckSlideA)) : (state.HasOwnProp("dualDeckSlideA") ? Integer(state.dualDeckSlideA) : 0),
        dualDeckSlideB: telObj.HasOwnProp("dualDeckSlideB") ? Max(0, Integer(telObj.dualDeckSlideB)) : (state.HasOwnProp("dualDeckSlideB") ? Integer(state.dualDeckSlideB) : 0)
    })
    UpdateRemoteLocalRecTimer(state)
}

SendRemoteRelaySyncRequest(cfg, state) {
    topic := GetInternetRelayTopic(cfg.InternetPairingCode)
    mockWs := (state.HasOwnProp("relayMockWs") && IsObject(state.relayMockWs)) ? state.relayMockWs : ""
    return PublishInternetRelayPacket(topic, BuildOutboundRelayPacket(cfg, state, "remote", "sync_req", "0"), GetEffectiveRelayBaseUrl(cfg), mockWs)
}

ClearPendingRemoteWanBootstrap(state) {
    if (!IsObject(state))
        return
    if (state.HasOwnProp("_wanBootstrapRetryTimerFn") && IsObject(state._wanBootstrapRetryTimerFn)) {
        try SetTimer state._wanBootstrapRetryTimerFn, 0
        state._wanBootstrapRetryTimerFn := ""
    }
    if (state.HasOwnProp("_pendingWanBootstrap") && IsObject(state._pendingWanBootstrap)) {
        if (state._pendingWanBootstrap.HasOwnProp("keyPair") && IsObject(state._pendingWanBootstrap.keyPair))
            try state._pendingWanBootstrap.keyPair.Free()
        state._pendingWanBootstrap := ""
    }
}

SendRemoteRelayPairBootstrap(cfg, state) {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    if (cfg.HasOwnProp("EnableRelayEncryption") && !cfg.EnableRelayEncryption)
        return false
    pairCode := Trim(String(cfg.InternetPairingCode))
    sessCode := cfg.HasOwnProp("SessionPairingCode") ? Trim(String(cfg.SessionPairingCode)) : ""
    if (pairCode = "" || sessCode = "" || !IsSet(EcdhP256GenerateKeyPair))
        return false
    kp := EcdhP256GenerateKeyPair()
    if (!IsObject(kp) || kp.pubB64 = "")
        return false
    reqNonce := IsSet(GenerateRandomHex) ? GenerateRandomHex(16) : Format("{:08x}{:08x}", Random(1, 0x7FFFFFFF), A_TickCount)
    if (state.HasOwnProp("_pendingWanBootstrap") && IsObject(state._pendingWanBootstrap) && state._pendingWanBootstrap.HasOwnProp("keyPair") && IsObject(state._pendingWanBootstrap.keyPair))
        try state._pendingWanBootstrap.keyPair.Free()
    state._pendingWanBootstrap := { reqNonce: reqNonce, keyPair: kp, sentTick: A_TickCount }
    pktStr := FormatRelayPairBootstrapPacket(pairCode, sessCode, cfg.DeviceId, GetRemoteDisplayDeviceName(cfg), "Windows", state, "", reqNonce, kp.pubB64)
    if (pktStr = "") {
        ClearPendingRemoteWanBootstrap(state)
        return false
    }
    topic := GetInternetRelayTopic(pairCode)
    mockWs := (state.HasOwnProp("relayMockWs") && IsObject(state.relayMockWs)) ? state.relayMockWs : ""
    return PublishInternetRelayPacket(topic, pktStr, GetEffectiveRelayBaseUrl(cfg), mockWs)
}

ScheduleRemoteWanBootstrapFallback(cfg, state, connGen) {
    if (!IsObject(cfg) || !IsObject(state))
        return
    if (state.HasOwnProp("_wanBootstrapRetryTimerFn") && IsObject(state._wanBootstrapRetryTimerFn)) {
        try SetTimer state._wanBootstrapRetryTimerFn, 0
        state._wanBootstrapRetryTimerFn := ""
    }
    sessCode := cfg.HasOwnProp("SessionPairingCode") ? Trim(String(cfg.SessionPairingCode)) : ""
    if (sessCode = "" || (cfg.HasOwnProp("EnableRelayEncryption") && !cfg.EnableRelayEncryption))
        return
    fn := (*) => (
        (IsObject(state) && state.obsConnected && state.connGen == connGen
            && (!state.HasOwnProp("_wanReceivedFirstSync") || !state._wanReceivedFirstSync)
            && IsRemoteUsingInternetChannel(cfg, state))
        ? SendRemoteRelayPairBootstrap(cfg, state)
        : 0
    )
    state._wanBootstrapRetryTimerFn := fn
    SetTimer fn, -1500
}

ConnectToRemoteOBS(cfg, state) {
    if (state.obsConnected) {
        SetTimer state.reconnectTimerFn, 0
        SetTimer state.heartbeatTimerFn, 0
        CancelRemotePongWatchdog(state)
        CancelRemoteBridgeHandshakeWatchdog(state)
        if (state.HasOwnProp("lanRepromoteTimerFn") && IsObject(state.lanRepromoteTimerFn))
            SetTimer state.lanRepromoteTimerFn, 0
        return
    }
    StopRemoteSessionTimers(state, true)

    if ((state.HasOwnProp("_trayMenuOpen") && state._trayMenuOpen) || (state.HasOwnProp("_trayMenuCloseUntil") && A_TickCount < state._trayMenuCloseUntil)) {
        SetTimer state.reconnectTimerFn, -400
        return
    }

    state.connGen += 1
    state.connStatus := "searching"
    state._sawAuthChallenge := false
    state.activeHost := ""
    state.usingBridge := false
    state.usingDirectObsFallback := false
    CloseRemoteWebSocket(state, false)

    if (IsRemoteUsingInternetChannel(cfg, state)) {
        pairCode := Trim(cfg.InternetPairingCode)
        if (pairCode = "") {
            state.NotifyTrayStatus()
            return
        }
        topic := GetInternetRelayTopic(pairCode)
        relayBase := GetEffectiveRelayBaseUrl(cfg)
        wsUrl := BuildRelayWsUrl(relayBase, topic)
        if (wsUrl = "") {
            state.NotifyTrayStatus()
            return
        }
        state.relayReplayGuard := RelayReplayGuard()
        relayPrefix := (state.HasOwnProp("usingRelayFallback") && state.usingRelayFallback) ? "Relay Bridge (" : "Internet ("
        wsScheme := InStr(wsUrl, "ws://") == 1 ? "ws" : "wss"
        wsHost := RegExReplace(wsUrl, "i)^wss?://([^/:]+).*$", "$1")
        candidate := {
            host: wsHost,
            port: (wsScheme = "ws" ? "80" : "443"),
            scheme: wsScheme,
            path: "/" topic "/ws",
            url: wsUrl,
            raw: relayPrefix pairCode ")"
        }
        try {
            state.obsWs := WebSocket(wsUrl, {
                message: HandleRemoteObsMessage.Bind(cfg, state, candidate),
                close: HandleRemoteObsClose.Bind(cfg, state, candidate)
            }, true, "", 3500)
            state.obsConnected := true
            state.connStatus := "connected"
            state.activeHost := candidate.raw
            MarkRemoteRxActivity(state)
            keepAliveMs := Max(10000, cfg.HeartbeatSeconds * 1000)
            SetTimer state.heartbeatTimerFn, keepAliveMs
            if (state.HasOwnProp("usingRelayFallback") && state.usingRelayFallback
                && state.HasOwnProp("lanRepromoteTimerFn") && IsObject(state.lanRepromoteTimerFn)
                && (Trim(cfg.HostAddress) != "" || (cfg.HasOwnProp("PairedHostUuid") && Trim(cfg.PairedHostUuid) != ""))) {
                repromoteMs := state.HasOwnProp("lanRepromoteIntervalMs") ? Max(1500, Integer(state.lanRepromoteIntervalMs)) : 12000
                SetTimer state.lanRepromoteTimerFn, repromoteMs
            }
            RefreshRemoteMicHudAlpha(cfg, state)
            SyncRemoteBreathTimer(cfg, state)
            state._wanReceivedFirstSync := false
            if (cfg.ObsPassword = "" && cfg.HasOwnProp("SessionPairingCode") && Trim(cfg.SessionPairingCode) != "")
                SendRemoteRelayPairBootstrap(cfg, state)
            else if (cfg.HasOwnProp("SessionPairingCode") && Trim(cfg.SessionPairingCode) != "")
                ScheduleRemoteWanBootstrapFallback(cfg, state, state.connGen)
            SendRemoteRelaySyncRequest(cfg, state)
            state.NotifyTrayStatus()
        } catch {
            CloseRemoteWebSocket(state, false)
            state.obsConnected := false
            SetTimer state.breathTimerFn, 0
            RefreshRemoteMicHudAlpha(cfg, state)
            FailoverToNextCandidate(cfg, state)
        }
        return
    }

    if (!state.HasOwnProp("_lanCycleStartTick") || state._lanCycleStartTick <= 0 || state.candidateIndex <= 1) {
        state._lanCycleStartTick := A_TickCount
        state._didUdpShiftFollow := false
        state._didBridgePortSweep := false
    }
    if (state.candidates.Length == 0 || state.candidateIndex > state.candidates.Length) {
        state.candidates := BuildRemoteLanCandidateQueue(cfg)
        state.candidateIndex := 1
    }
    if (state.candidates.Length == 0) {
        FailoverToNextCandidate(cfg, state)
        return
    }

    candidate := state.candidates[state.candidateIndex]
    if (IsLoopbackHost(candidate.host) && !IsLocalTcpPortListening(candidate.port)) {
        SetTimer state.breathTimerFn, 0
        RefreshRemoteMicHudAlpha(cfg, state)
        FailoverToNextCandidate(cfg, state)
        return
    }
    wsUrl := (candidate.HasOwnProp("url") && candidate.url != "") ? candidate.url : ("ws://" candidate.host ":" candidate.port)
    isBridgeCand := candidate.HasOwnProp("isBridge") && candidate.isBridge
    bridgeTimeoutMs := IsSet(RemoteBridgeConstants) ? RemoteBridgeConstants.BRIDGE_CONNECT_TIMEOUT_MS : 1800

    try {
        state.obsWs := WebSocket(wsUrl, {
            message: HandleRemoteObsMessage.Bind(cfg, state, candidate),
            close: HandleRemoteObsClose.Bind(cfg, state, candidate)
        }, true, "", isBridgeCand ? bridgeTimeoutMs : 2000) ; 1,800ms Bridge connect timeout for fast Direct OBS :4455 fallback
        if (isBridgeCand) {
            reconcileJson := state.HasOwnProp("_pendingFallbackReconcile") ? state._pendingFallbackReconcile : ""
            if (!TrySendWsText(state.obsWs, BuildRemoteBridgeAuthJson(cfg, reconcileJson)))
                Throw Error("Failed to send Bridge auth payload")
            StartRemoteBridgeHandshakeWatchdog(cfg, state, candidate, state.connGen, bridgeTimeoutMs)
        }
    } catch {
        CancelRemoteBridgeHandshakeWatchdog(state)
        CloseRemoteWebSocket(state, false)
        SetTimer state.breathTimerFn, 0
        RefreshRemoteMicHudAlpha(cfg, state)
        FailoverToNextCandidate(cfg, state, candidate)
    }
}

ShouldStopLanFailoverForWan(elapsedMs, budgetMs := 5500, canFallbackToRelay := true) {
    return canFallbackToRelay && (elapsedMs >= Max(500, budgetMs))
}

TryPromoteRemoteWanToLan(cfg, state) {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    canPromoteFromRelay := (state.HasOwnProp("usingRelayFallback") && state.usingRelayFallback && cfg.NetworkMode != "Internet")
    canPromoteFromDirectObs := (state.HasOwnProp("usingDirectObsFallback") && state.usingDirectObsFallback && ((cfg.HasOwnProp("SessionPairingCode") && Trim(cfg.SessionPairingCode) != "") || (cfg.HasOwnProp("SessionToken") && Trim(cfg.SessionToken) != "")))
    if (!canPromoteFromRelay && !canPromoteFromDirectObs)
        return false
    if ((state.HasOwnProp("_trayMenuOpen") && state._trayMenuOpen) || (state.HasOwnProp("_trayMenuCloseUntil") && A_TickCount < state._trayMenuCloseUntil))
        return false

    dPort := state.HasOwnProp("discoverPort") ? Integer(state.discoverPort) : 4457
    if (cfg.HasOwnProp("PairedHostUuid") && Trim(cfg.PairedHostUuid) != "") {
        beacons := DiscoverPublicHostsUdp(dPort, 360)
        FollowPairedHostIpShift(cfg, beacons)
    }

    bPort := (cfg.HasOwnProp("BridgePort") && IsInteger(cfg.BridgePort)) ? String(Integer(cfg.BridgePort)) : "4456"
    expectedUuid := cfg.HasOwnProp("PairedHostUuid") ? Trim(cfg.PairedHostUuid) : ""
    anyHealthy := false
    matchedPort := ""
    eps := ParseCandidateEndpoints(cfg.HostAddress, cfg.HostPort)
    for _, ep in eps {
        probe := ProbeHostBridgeHealth(ep.host, bPort, expectedUuid, RemoteBridgeConstants.HEALTH_PROBE_TIMEOUT_MS)
        if (IsObject(probe) && probe.ok) {
            anyHealthy := true
            matchedPort := bPort
            break
        }
    }
    if (!anyHealthy && Integer(bPort) >= 4456 && Integer(bPort) <= 4465) {
        for _, ep in eps {
            sweep := SweepHostBridgeFallbackPort(ep.host, bPort, expectedUuid, RemoteBridgeConstants.HEALTH_PROBE_TIMEOUT_MS)
            if (IsObject(sweep) && sweep.ok) {
                anyHealthy := true
                matchedPort := sweep.port
                break
            }
        }
    }

    if (!anyHealthy) {
        StepBridgeRepromoteHysteresis(state, false, RemoteBridgeConstants.BRIDGE_REPROMOTE_REQUIRED_PROBES)
        return false
    }

    if (!StepBridgeRepromoteHysteresis(state, true, RemoteBridgeConstants.BRIDGE_REPROMOTE_REQUIRED_PROBES)) {
        if (state.HasOwnProp("lanRepromoteTimerFn") && IsObject(state.lanRepromoteTimerFn))
            SetTimer state.lanRepromoteTimerFn, 1500
        return false
    }

    if (matchedPort != "" && matchedPort != bPort) {
        cfg.BridgePort := matchedPort
        if (cfg.HasMethod("Write"))
            try cfg.Write("Connection", "BridgePort", matchedPort)
    }
    state._pendingFallbackReconcile := (state.HasOwnProp("usingDirectObsFallback") && state.usingDirectObsFallback)
        ? BuildRemoteFallbackStateJson(state)
        : ""
    if (state.HasOwnProp("lanRepromoteTimerFn") && IsObject(state.lanRepromoteTimerFn))
        SetTimer state.lanRepromoteTimerFn, 0
    state.usingRelayFallback := false
    state.usingDirectObsFallback := false
    state._lanCycleStartTick := 0
    state.candidates := BuildRemoteLanCandidateQueue(cfg)
    state.candidateIndex := 1
    CloseRemoteWebSocket(state, false)
    state.obsConnected := false
    state.NotifyTrayStatus()
    SetTimer state.reconnectTimerFn, -30
    return true
}

FailoverToNextCandidate(cfg, state, failedCandidate := "") {
    allowDirect := !cfg.HasOwnProp("DirectObsFallbackAllowed") || cfg.DirectObsFallbackAllowed
    if (IsObject(failedCandidate) && failedCandidate.HasOwnProp("isBridge") && failedCandidate.isBridge && allowDirect) {
        if (IsSet(DiagnosticLogger))
            try DiagnosticLogger.RecordBreadcrumb("Failover", "BridgeToDirectObsFallback", "Bridge " failedCandidate.raw " failed -> seeking Direct OBS :4455")
        ; If a matching Direct OBS :4455 candidate exists for the same host, jump directly to it on live Bridge crash
        if (state.HasOwnProp("candidates") && IsObject(state.candidates)) {
            Loop state.candidates.Length {
                idx := A_Index
                cand := state.candidates[idx]
                if (idx > state.candidateIndex && (!cand.HasOwnProp("isBridge") || !cand.isBridge) && StrLower(cand.host) == StrLower(failedCandidate.host)) {
                    state.candidateIndex := idx
                    SetTimer state.reconnectTimerFn, -30
                    state.NotifyTrayStatus()
                    return
                }
            }
        }
    }
    if (cfg.NetworkMode = "Internet") {
        state.usingRelayFallback := false
        if (state.HasOwnProp("lanRepromoteTimerFn") && IsObject(state.lanRepromoteTimerFn))
            SetTimer state.lanRepromoteTimerFn, 0
        SetTimer state.reconnectTimerFn, -2500
        state.NotifyTrayStatus()
        return
    }
    if (state.HasOwnProp("usingRelayFallback") && state.usingRelayFallback) {
        state.usingRelayFallback := false
        if (state.HasOwnProp("lanRepromoteTimerFn") && IsObject(state.lanRepromoteTimerFn))
            SetTimer state.lanRepromoteTimerFn, 0
        state.candidateIndex := 1
        state._lanCycleStartTick := 0
        SetTimer state.reconnectTimerFn, -2500
        state.NotifyTrayStatus()
        return
    }

    canFallback := ShouldRemoteFallbackToRelay(cfg, state)
    elapsedMs := (state.HasOwnProp("_lanCycleStartTick") && state._lanCycleStartTick > 0) ? (A_TickCount - state._lanCycleStartTick) : 0
    budgetMs := state.HasOwnProp("lanFailoverBudgetMs") ? Integer(state.lanFailoverBudgetMs) : 5500

    if (ShouldStopLanFailoverForWan(elapsedMs, budgetMs, canFallback)) {
        state.candidateIndex := 1
        state._lanCycleStartTick := 0
        state.usingRelayFallback := true
        SetTimer state.reconnectTimerFn, -50
        state.NotifyTrayStatus()
        return
    }

    state.candidateIndex += 1
    if (state.candidateIndex <= state.candidates.Length) {
        ; Probe next candidate immediately
        SetTimer state.reconnectTimerFn, -50
    } else {
        ; If we have a paired HostUuid, perform one fast UDP PS_DISCOVER_V1 scan before falling back to WAN
        if (cfg.HasOwnProp("PairedHostUuid") && Trim(cfg.PairedHostUuid) != ""
            && (!state.HasOwnProp("_didUdpShiftFollow") || !state._didUdpShiftFollow)) {
            state._didUdpShiftFollow := true
            dPort := state.HasOwnProp("discoverPort") ? Integer(state.discoverPort) : 4457
            beacons := DiscoverPublicHostsUdp(dPort, 360)
            shiftRes := FollowPairedHostIpShift(cfg, beacons)
            if (IsObject(shiftRes) && shiftRes.shifted) {
                state.candidates := BuildRemoteLanCandidateQueue(cfg)
                state.candidateIndex := 1
                SetTimer state.reconnectTimerFn, -30
                state.NotifyTrayStatus()
                return
            }
        }
        ; Sweep fallback Bridge TCP ports (4456, 4458..4465) once per LAN cycle when UDP broadcast is blocked
        hasBridgeCreds := (cfg.HasOwnProp("SessionPairingCode") && Trim(cfg.SessionPairingCode) != "")
            || (cfg.HasOwnProp("SessionToken") && Trim(cfg.SessionToken) != "")
        curBPort := (cfg.HasOwnProp("BridgePort") && IsInteger(cfg.BridgePort)) ? Integer(cfg.BridgePort) : 4456
        if (hasBridgeCreds && curBPort >= 4456 && curBPort <= 4465 && (!state.HasOwnProp("_didBridgePortSweep") || !state._didBridgePortSweep)) {
            state._didBridgePortSweep := true
            expUuid := cfg.HasOwnProp("PairedHostUuid") ? Trim(cfg.PairedHostUuid) : ""
            for _, ep in ParseCandidateEndpoints(cfg.HostAddress, cfg.HostPort) {
                sweepRes := SweepHostBridgeFallbackPort(ep.host, curBPort, expUuid, 450)
                if (IsObject(sweepRes) && sweepRes.ok && sweepRes.port != "" && sweepRes.port != String(curBPort)) {
                    cfg.BridgePort := sweepRes.port
                    if (cfg.HasMethod("Write"))
                        try cfg.Write("Connection", "BridgePort", sweepRes.port)
                    state.candidates := BuildRemoteLanCandidateQueue(cfg)
                    state.candidateIndex := 1
                    SetTimer state.reconnectTimerFn, -30
                    state.NotifyTrayStatus()
                    return
                }
            }
        }
        ; All LAN candidates exhausted: seamlessly bridge via Internet Relay if configured (e.g., Mode 2 Host without OBS)
        state.candidateIndex := 1
        state._lanCycleStartTick := 0
        if (canFallback) {
            state.usingRelayFallback := true
            SetTimer state.reconnectTimerFn, -100
        } else {
            SetTimer state.reconnectTimerFn, -2500
        }
    }
    state.NotifyTrayStatus()
}

HandleRemoteObsClose(cfg, state, candidate, ws, status, reason) {
    if (IsObject(ws) && ws.HasOwnProp("_psClosed") && ws._psClosed)
        return
    if IsObject(ws) {
        if (IsSet(SafeCloseWebSocketDeferred))
            SafeCloseWebSocketDeferred(ws, 40)
        else
            try ws.shutdown()
    }
    if (IsObject(ws) && IsObject(state.obsWs) && state.obsWs != ws)
        return
    if (state.obsWs == ws)
        state.obsWs := ""

    state.connGen += 1
    wasConnected := state.obsConnected
    ResetRemoteConnectionTelemetry(state, false)
    StopRemoteSessionTimers(state, false)
    state.animSeq += 1

    ; Visual feedback on HUD: Dim while disconnected
    if (!wasConnected && status == 4009) {
        isMissingPw := (cfg.ObsPassword = "" && (!state.HasOwnProp("_sawAuthChallenge") || state._sawAuthChallenge))
        HandleRemoteAuthFailure(cfg, state, "", isMissingPw ? "pw_required" : "auth_failed",
            isMissingPw ? "OBS WebSocket requires a password. Enter it in Change OBS Connection." : "OBS WebSocket authentication failed. Check password in Change OBS Connection.")
        return
    }

    state._sawAuthChallenge := false
    state.connStatus := "searching"
    RefreshRemoteMicHudAlpha(cfg, state)
    state.NotifyTrayStatus()

    FailoverToNextCandidate(cfg, state, candidate)
}

HandleRemoteObsMessage(cfg, state, candidate, ws, rawMsg) {
    if (IsObject(ws) && ws.HasOwnProp("_psClosed") && ws._psClosed)
        return
    if (IsObject(ws) && IsObject(state.obsWs) && ws != state.obsWs)
        return
    MarkRemoteRxActivity(state)
    CancelRemotePongWatchdog(state)
    msg := (Type(rawMsg) == "Buffer") ? StrGet(rawMsg, "UTF-8") : String(rawMsg)

    if (IsObject(candidate) && candidate.HasOwnProp("isBridge") && candidate.isBridge) {
        ev := ParseHostBridgeWsEvent(msg)
        if (!IsObject(ev))
            return
        if (ev.kind = "auth_ok") {
            if (ev.HasOwnProp("role") && ev.role != "") {
                state.remoteRole := ev.role
                UpdateRemoteTouchDeckUI(cfg, state)
            }
            SetTimer state.reconnectTimerFn, 0
            CancelRemoteBridgeHandshakeWatchdog(state)
            state._lanCycleStartTick := 0
            state._didBridgePortSweep := false
            state._pendingFallbackReconcile := ""
            if ((ev.HasOwnProp("hasObsFallback") && ev.hasObsFallback) || (ev.HasOwnProp("hasDirectObsPolicy") && ev.hasDirectObsPolicy))
                _ApplyRemoteObsFallbackCreds(cfg, ev)
            if (ev.HasOwnProp("hostBootId") && ev.hostBootId != "" && ev.hostBootId != state.hostBootId) {
                state.hostBootId := ev.hostBootId
                state.lastStateSeq := 0
            }
            if (ev.HasOwnProp("stateSeq") && ev.stateSeq > 0)
                state.lastStateSeq := ev.stateSeq
            if (ev.HasOwnProp("hostUuid") && ev.hostUuid != "" && (!cfg.HasOwnProp("PairedHostUuid") || cfg.PairedHostUuid != ev.hostUuid)) {
                cfg.PairedHostUuid := ev.hostUuid
                try cfg.Write("Connection", "PairedHostUuid", ev.hostUuid)
            }
            if (ev.HasOwnProp("sessionToken") && ev.sessionToken != "" && cfg.SessionToken != ev.sessionToken) {
                cfg.SessionToken := ev.sessionToken
                try cfg.Write("Connection", "SessionToken", ev.sessionToken)
            }
            state.obsConnected := true
            state.usingBridge := true
            state.usingDirectObsFallback := false
            state._sawAuthChallenge := false
            state.connStatus := "connected"
            state.activeHost := candidate.raw
            keepAliveMs := Max(10000, cfg.HeartbeatSeconds * 1000)
            SetTimer state.heartbeatTimerFn, keepAliveMs
            if (!state.HasOwnProp("presentationPulseTimerFn") || !IsObject(state.presentationPulseTimerFn))
                state.presentationPulseTimerFn := (*) => EmitRemotePresentationPulse(cfg, state, false)
            ; #11: Always run low-overhead coarse hash pulse on Bridge connections (even when SlideTargetMode=="Host") so touch/mouse Smartboard slide changes correlate cleanly
            if (!IsRemoteReadOnlyRole(cfg, state)) {
                try SetTimer(state.presentationPulseTimerFn, 2500)
            } else {
                try SetTimer(state.presentationPulseTimerFn, 0)
            }
            if (ev.hasMuted)
                _RBC_PersistRemoteMute(cfg, state, ev.isMuted)
            RefreshRemoteMicHudAlpha(cfg, state)
            SyncRemoteBreathTimer(cfg, state)
            state.NotifyTrayStatus()
            if (ev.HasOwnProp("appVersion") && ev.appVersion != "")
                EvaluateRemoteVersionMismatchPrompt(cfg, state, ev.appVersion)
        } else if (ev.kind = "auth_error") {
            CancelRemoteBridgeHandshakeWatchdog(state)
            reasonLow := StrLower(ev.reason)
            isExplicitRevoke := (InStr(reasonLow, "unpaired") || InStr(reasonLow, "revoked"))
            if (isExplicitRevoke) {
                cfg.SessionToken := ""
                cfg.ObsPassword := ""
                cfg.DirectObsFallbackAllowed := false
                try cfg.Write("Connection", "SessionToken", "")
                try cfg.Write("Connection", "ObsPassword", "")
                try cfg.WriteBool("Connection", "DirectObsFallbackAllowed", false)
            } else if (cfg.SessionToken != "" && cfg.SessionPairingCode != "") {
                cfg.SessionToken := ""
                try cfg.Write("Connection", "SessionToken", "")
                if (IsSet(DiagnosticLogger))
                    try DiagnosticLogger.RecordBreadcrumb("Remote", "BridgeStaleTokenFallback", "Retrying auth with saved SessionPairingCode")
                state._sawAuthChallenge := false
                state.obsConnected := false
                state.usingBridge := false
                SetTimer state.heartbeatTimerFn, 0
                CloseRemoteSocketRef(ws, state, true)
                SetTimer state.reconnectTimerFn, -100
                return
            }
            isMissingPw := (cfg.ObsPassword = "" && InStr(reasonLow, "password"))
            HandleRemoteAuthFailure(cfg, state, ws, isMissingPw ? "pw_required" : "auth_failed",
                "Host Bridge authentication failed (" (ev.reason != "" ? ev.reason : "Invalid code/token") "). Re-pair in Change OBS Connection.")
        } else if (ev.kind = "flash_pill") {
            if (!cfg.HasOwnProp("EnableAlertNotifications") || cfg.EnableAlertNotifications) {
                hwnd := (state.HasOwnProp("MicGui") && IsObject(state.MicGui)) ? state.MicGui.Hwnd : 0
                ShowCaptureSafeMicroToast("Host flashed this pill!", ev.HasOwnProp("durationMs") ? ev.durationMs : 1800, hwnd)
            }
        } else if (ev.kind = "mute_state" || ev.kind = "sync_resync") {
            CancelRemoteBridgeHandshakeWatchdog(state)
            if (ev.HasOwnProp("hostBootId") && ev.hostBootId != "" && ev.hostBootId != state.hostBootId) {
                state.hostBootId := ev.hostBootId
                state.lastStateSeq := 0
            }
            if (ev.kind = "mute_state" && ev.HasOwnProp("stateSeq") && ev.stateSeq > 0 && state.lastStateSeq > 0 && ev.stateSeq < state.lastStateSeq)
                return
            if (ev.HasOwnProp("stateSeq") && ev.stateSeq > 0)
                state.lastStateSeq := ev.stateSeq
            CancelRemoteOptimisticReconcile(state)
            if (ev.HasOwnProp("hostUuid") && ev.hostUuid != "" && (!cfg.HasOwnProp("PairedHostUuid") || cfg.PairedHostUuid != ev.hostUuid)) {
                cfg.PairedHostUuid := ev.hostUuid
                try cfg.Write("Connection", "PairedHostUuid", ev.hostUuid)
            }
            if (!state.obsConnected || state.connStatus != "connected") {
                state.obsConnected := true
                state.usingBridge := true
                state.usingDirectObsFallback := false
                state.connStatus := "connected"
                state.activeHost := candidate.raw
                RefreshRemoteMicHudAlpha(cfg, state)
                state.NotifyTrayStatus()
            }
            if (ev.HasOwnProp("role") && ev.role != "" && (!state.HasOwnProp("remoteRole") || state.remoteRole != ev.role)) {
                state.remoteRole := ev.role
                UpdateRemoteTouchDeckUI(cfg, state)
            }
            SyncRemoteMuteState(cfg, state, ev.isMuted, false)
            SyncRemoteBridgeTelemetry(cfg, state, ev)
            if (ev.HasOwnProp("appVersion") && ev.appVersion != "")
                EvaluateRemoteVersionMismatchPrompt(cfg, state, ev.appVersion)
        } else if (ev.kind = "slide_sync") {
            _HandleIncomingRemoteSlideSync(cfg, state, ev.action, ev.targetDeck, ev.slideIndex, ev.originDeviceId, ev.cmdId, ev.ttl)
        } else if (ev.kind = "obs_fallback_update") {
            if ((ev.HasOwnProp("hasObsFallback") && ev.hasObsFallback) || (ev.HasOwnProp("hasDirectObsPolicy") && ev.hasDirectObsPolicy))
                _ApplyRemoteObsFallbackCreds(cfg, ev)
        } else if (ev.kind = "test_alert") {
            tCat := (ev.HasOwnProp("category") && ev.category != "") ? String(ev.category) : "stage_nudges"
            if ((!state.HasOwnProp("suppressNudgeBanners") || !state.suppressNudgeBanners) && IsRemoteAlertCategoryAllowed(cfg, tCat)) {
                tMsg := (ev.HasOwnProp("message") && ev.message != "") ? String(ev.message) : "[TEST] Alert Preview"
                tAcc := (ev.HasOwnProp("accentHex") && ev.accentHex != "") ? String(ev.accentHex) : "F59E0B"
                tDur := (ev.HasOwnProp("durationMs") && IsInteger(ev.durationMs) && ev.durationMs > 0) ? Min(6000, Integer(ev.durationMs)) : 3000
                ShowStageNudgeBanner(tMsg, tAcc, tDur, "Test Sandbox")
            }
        } else if (ev.kind = "stage_nudge") {
            if ((!state.HasOwnProp("suppressNudgeBanners") || !state.suppressNudgeBanners) && IsRemoteAlertCategoryAllowed(cfg, "stage_nudges"))
                ShowStageNudgeBanner(ev.message, (ev.accentHex != "" ? ev.accentHex : "F59E0B"), 4500, ev.sender)
        } else if (ev.kind = "session_reset") {
            state.slideIndex := 0
            state.slideTotal := 0
            state.slideTitle := ""
            state.slideNotes := ""
            state.quickNudges := []
            state.activeScene := "Scene"
            state.previewScene := ""
            state.lastActionActor := ""
            UpdateRemoteTouchDeckUI(cfg, state)
            if (IsSet(ApplyRemoteSceneAppearance) && cfg.HasOwnProp("ShowSceneIndicator") && cfg.ShowSceneIndicator)
                try ApplyRemoteSceneAppearance(cfg, state)
            state.NotifyTrayStatus()
            if ((!state.HasOwnProp("suppressNudgeBanners") || !state.suppressNudgeBanners) && (!cfg.HasOwnProp("EnableAlertNotifications") || cfg.EnableAlertNotifications))
                ShowCaptureSafeMicroToast("Session Reset by Host", 2500)
        } else if (ev.kind = "nack") {
            wasOpt := (state.HasOwnProp("_optimisticMutePending") && state._optimisticMutePending)
            CancelRemoteOptimisticReconcile(state)
            if (wasOpt && IsObject(ws))
                try TrySendWsText(ws, BuildRemoteBridgeSyncReqJson(cfg))
            if (IsSet(DiagnosticLogger))
                try DiagnosticLogger.RecordBreadcrumb("Bridge", "CommandNack", ev.action " code=" ev.code " reason=" ev.reason)
            if ((!cfg.HasOwnProp("EnableAlertNotifications") || cfg.EnableAlertNotifications)
                && (ev.code = "forbidden" || ev.code = "panic_locked" || ev.code = "no_target_scene"
                || ev.code = "obs_offline" || ev.code = "role_denied" || ev.code = "input_paused" || ev.code = "confirm_required"))
                ShowCaptureSafeMicroToast("Host declined '" ev.action "': " (ev.reason != "" ? ev.reason : ev.code), 2800)
        } else if (ev.kind = "close_remote") {
            if (state.HasOwnProp("onRemoteCloseSignal") && IsObject(state.onRemoteCloseSignal))
                state.onRemoteCloseSignal.Call()
            else
                ExitApp()
        }
        return
    }

    if (!state.HasOwnProp("relayReplayGuard") || !IsObject(state.relayReplayGuard))
        state.relayReplayGuard := RelayReplayGuard()
    allowLegacy := (IsObject(cfg) && cfg.HasOwnProp("AllowLegacyPlaintextRelay") && cfg.AllowLegacyPlaintextRelay) ? true : false
    pkt := ParseRelayEnvelope(msg, cfg.InternetPairingCode, cfg.ObsPassword, state.relayReplayGuard, allowLegacy)

    if ((!IsObject(pkt) || !pkt.ok) && cfg.HasOwnProp("SessionPairingCode") && Trim(cfg.SessionPairingCode) != "" && InStr(msg, "PSGCM2|")) {
        pendingBoot := (state.HasOwnProp("_pendingWanBootstrap") && IsObject(state._pendingWanBootstrap)) ? state._pendingWanBootstrap : ""
        bootSecret := GetRelayBootstrapSecret(cfg.SessionPairingCode)
        if (bootSecret != "" && IsObject(pendingBoot) && pendingBoot.HasOwnProp("keyPair") && IsObject(pendingBoot.keyPair)) {
            if (!state.HasOwnProp("relayBootstrapReplayGuard") || !IsObject(state.relayBootstrapReplayGuard))
                state.relayBootstrapReplayGuard := RelayReplayGuard()
            bootPkt := ParseRelayEnvelope(msg, cfg.InternetPairingCode, bootSecret, state.relayBootstrapReplayGuard, false)
            if (IsObject(bootPkt) && bootPkt.ok && bootPkt.encrypted && bootPkt.src = "host" && bootPkt.cmd = "pair_bootstrap_reply") {
                expectedBootTok := GetInternetRelayAuthToken(cfg.InternetPairingCode, bootSecret)
                if (bootPkt.auth == expectedBootTok && bootPkt.targetDeviceId == cfg.DeviceId && bootPkt.reqNonce == pendingBoot.reqNonce && bootPkt.hostEphPub != "" && bootPkt.sealed != "") {
                    sharedHashB64 := EcdhP256DeriveSharedSha256B64(pendingBoot.keyPair, bootPkt.hostEphPub)
                    replySecret := GetRelayBootstrapReplySecret(bootSecret, pendingBoot.reqNonce, sharedHashB64)
                    innerPkt := (replySecret != "") ? ParseRelayEnvelope(bootPkt.sealed, cfg.InternetPairingCode, replySecret, "", false) : ""
                    expectedInnerTok := (replySecret != "") ? GetInternetRelayAuthToken(cfg.InternetPairingCode, replySecret) : ""
                    if (IsObject(innerPkt) && innerPkt.ok && innerPkt.encrypted && innerPkt.src = "host" && innerPkt.auth == expectedInnerTok && innerPkt.targetDeviceId == cfg.DeviceId && innerPkt.reqNonce == pendingBoot.reqNonce) {
                        ClearPendingRemoteWanBootstrap(state)
                        if (innerPkt.cmd = "pair_bootstrap_ok") {
                            allowFb := innerPkt.HasOwnProp("obsFallbackDirectAllowed") ? !!innerPkt.obsFallbackDirectAllowed : !!innerPkt.allowDirectObsFallback
                            cfg.DirectObsFallbackAllowed := allowFb
                            nextPw := (allowFb && innerPkt.HasOwnProp("obsFallbackPassword")) ? String(innerPkt.obsFallbackPassword) : ""
                            pwChanged := (nextPw !== cfg.ObsPassword)
                            cfg.ObsPassword := nextPw
                            if (innerPkt.HasOwnProp("obsFallbackPort") && innerPkt.obsFallbackPort >= 1 && innerPkt.obsFallbackPort <= 65535)
                                cfg.HostPort := String(Integer(innerPkt.obsFallbackPort))
                            if (innerPkt.HasOwnProp("obsFallbackTargetMic") && Trim(innerPkt.obsFallbackTargetMic) != "")
                                cfg.TargetMicName := Trim(innerPkt.obsFallbackTargetMic)
                            if (innerPkt.HasOwnProp("hostUuid") && innerPkt.hostUuid != "")
                                cfg.PairedHostUuid := innerPkt.hostUuid
                            SaveRemoteConnectionSettingsToIni(cfg)
                            if (IsSet(DiagnosticLogger))
                                try DiagnosticLogger.RecordBreadcrumb("Relay", "WanBootstrapSynced", "allowFb=" (allowFb ? 1 : 0))
                            if (IsObject(state.relayReplayGuard))
                                try state.relayReplayGuard.Reset()
                            if (allowFb && (pwChanged || !state.obsConnected || !state.HasOwnProp("_wanReceivedFirstSync") || !state._wanReceivedFirstSync))
                                SendRemoteRelaySyncRequest(cfg, state)
                            return
                        } else if (innerPkt.cmd = "pair_bootstrap_denied") {
                            if (innerPkt.bootstrapReason = "revoked") {
                                cfg.ObsPassword := ""
                                cfg.SessionToken := ""
                                cfg.DirectObsFallbackAllowed := false
                                SaveRemoteConnectionSettingsToIni(cfg)
                                HandleRemoteAuthFailure(cfg, state, ws, "revoked",
                                    "This Remote was revoked by Host. Unpair or generate a new code.")
                            } else if (innerPkt.bootstrapReason = "director_protected") {
                                HandleRemoteAuthFailure(cfg, state, ws, "director_protected",
                                    "Director ID cannot be claimed over WAN pairing code.")
                            } else {
                                HandleRemoteAuthFailure(cfg, state, ws, innerPkt.bootstrapReason,
                                    "Host declined WAN Relay pairing (" innerPkt.bootstrapReason ").")
                            }
                            return
                        }
                    }
                }
                return
            }
        }
    }

    if IsObject(pkt) {
        if (!pkt.ok) {
            if (IsSet(DiagnosticLogger))
                try DiagnosticLogger.RecordBreadcrumb("Relay", (pkt.HasOwnProp("clockSkewRejected") && pkt.clockSkewRejected) ? "ClockSkewRejected" : (pkt.replayRejected ? "ReplayRejected" : "DecryptRejected"), pkt.error)
            if (pkt.HasOwnProp("clockSkewRejected") && pkt.clockSkewRejected && (!IsSet(g_IsTestMode) || !g_IsTestMode)) {
                if (!state.HasOwnProp("_lastSkewWarnTick") || (A_TickCount - state._lastSkewWarnTick) >= 60000) {
                    state._lastSkewWarnTick := A_TickCount
                    if (!cfg.HasOwnProp("EnableAlertNotifications") || cfg.EnableAlertNotifications)
                        try TrayTip("WAN Relay message rejected (>5 min clock skew). Sync system clock on Host and Remote.", "PresenterSync Remote", 2)
                }
            }
            return
        }
        if (pkt.src != "host")
            return
        expectedTok := GetInternetRelayAuthToken(cfg.InternetPairingCode, cfg.ObsPassword)
        if (pkt.cmd = "auth_error" || pkt.auth != expectedTok) {
            HandleRemoteAuthFailure(cfg, state, ws, "auth_failed",
                "Internet Relay authentication failed. Check password in Change OBS Connection.")
            return
        }
        state._relayPeerLegacy := (allowLegacy && !pkt.encrypted)
        if (pkt.cmd = "state") {
            state._wanReceivedFirstSync := true
            if (state.HasOwnProp("_wanBootstrapRetryTimerFn") && IsObject(state._wanBootstrapRetryTimerFn)) {
                try SetTimer state._wanBootstrapRetryTimerFn, 0
                state._wanBootstrapRetryTimerFn := ""
            }
            if (!state.obsConnected || state.connStatus != "connected") {
                state.obsConnected := true
                state.connStatus := "connected"
                state.activeHost := candidate.raw
                RefreshRemoteMicHudAlpha(cfg, state)
                state.NotifyTrayStatus()
            }
            SyncRemoteMuteState(cfg, state, pkt.hasMutedField ? !!pkt.isMuted : (pkt.data = "1" || pkt.data = "true"))
            if (pkt.hasTelemetry)
                ApplyRemoteRelayTelemetryPacket(cfg, state, pkt)
            if (pkt.HasOwnProp("appVersion") && pkt.appVersion != "")
                EvaluateRemoteVersionMismatchPrompt(cfg, state, pkt.appVersion)
        } else if (pkt.cmd = "dir_state") {
            if (pkt.hasMutedField)
                SyncRemoteMuteState(cfg, state, !!pkt.isMuted)
            if (pkt.hasTelemetry) {
                ApplyRemoteRelayTelemetryPacket(cfg, state, pkt)
            } else {
                parsedDir := ParseDirStatePayload(pkt.data, state)
                if (IsObject(parsedDir))
                    ApplyRemoteRelayTelemetryPacket(cfg, state, parsedDir)
            }
            if (pkt.HasOwnProp("appVersion") && pkt.appVersion != "")
                EvaluateRemoteVersionMismatchPrompt(cfg, state, pkt.appVersion)
        } else if (pkt.cmd = "nudge") {
            nSep := InStr(pkt.data, ";")
            nSender := nSep > 0 ? SubStr(pkt.data, 1, nSep - 1) : "Host"
            nMsg := nSep > 0 ? SubStr(pkt.data, nSep + 1) : pkt.data
            if ((!state.HasOwnProp("suppressNudgeBanners") || !state.suppressNudgeBanners) && IsRemoteAlertCategoryAllowed(cfg, "stage_nudges"))
                ShowStageNudgeBanner(nMsg, "F59E0B", 4500, nSender)
        } else if (pkt.cmd = "slide_sync") {
            parts := StrSplit(String(pkt.data), ";")
            ssAct := (parts.Length >= 1 && parts[1] != "") ? StrLower(Trim(parts[1])) : "next"
            ssTgt := (parts.Length >= 2 && parts[2] != "") ? Trim(parts[2]) : "all"
            ssIdx := (parts.Length >= 3 && IsInteger(parts[3])) ? Integer(parts[3]) : 0
            ssOrg := (parts.Length >= 4) ? Trim(parts[4]) : ""
            ssCid := (parts.Length >= 5) ? Trim(parts[5]) : ""
            ssTtl := (parts.Length >= 6 && IsInteger(parts[6])) ? Integer(parts[6]) : 1
            _HandleIncomingRemoteSlideSync(cfg, state, ssAct, ssTgt, ssIdx, ssOrg, ssCid, ssTtl)
        } else if (pkt.cmd = "close_remote") {
            if (state.HasOwnProp("onRemoteCloseSignal") && IsObject(state.onRemoteCloseSignal))
                state.onRemoteCloseSignal.Call()
            else
                ExitApp()
        }
        return
    }
    if (IsRemoteUsingInternetChannel(cfg, state)) {
        if RegExMatch(msg, '"event"\s*:\s*"open"') {
            if (cfg.ObsPassword = "" && cfg.HasOwnProp("SessionPairingCode") && Trim(cfg.SessionPairingCode) != "")
                SendRemoteRelayPairBootstrap(cfg, state)
            SendRemoteRelaySyncRequest(cfg, state)
        }
        return
    }

    if (!RegExMatch(msg, '"op"\s*:\s*(\d+)', &matchOp))
        return
    opCode := Integer(matchOp[1])

    if (opCode == 0) {
        ; Op 0: Hello - Handle SHA256 base64 auth challenge if required
        authString := ""
        if (RegExMatch(msg, '"salt"\s*:\s*"([^"]+)"', &matchSalt) && RegExMatch(msg, '"challenge"\s*:\s*"([^"]+)"', &matchChallenge)) {
            state._sawAuthChallenge := true
            salt := matchSalt[1]
            challenge := matchChallenge[1]

            secret := HashSHA256_Base64(cfg.ObsPassword . salt)
            authResponse := HashSHA256_Base64(secret . challenge)
            authString := ',"authentication":"' authResponse '"'
        } else {
            state._sawAuthChallenge := false
        }

        ; Identify for standard events (excluding 20Hz volume meters)
        identifyJson := '{"op":1,"d":{"rpcVersion":1,"eventSubscriptions":2047' authString '}}'
        TrySendWsText(ws, identifyJson)
    }
    else if (opCode == 2) {
        ; Op 2: Identified - Direct OBS :4455 Connection and Auth Succeeded!
        SetTimer state.reconnectTimerFn, 0
        CancelRemoteBridgeHandshakeWatchdog(state)
        state.obsConnected := true
        state.usingBridge := false
        state.usingRelayFallback := false
        state.usingDirectObsFallback := true
        state._sawAuthChallenge := false
        state.connStatus := "connected"
        state.activeHost := candidate.raw
        if (IsSet(DiagnosticLogger))
            try DiagnosticLogger.RecordBreadcrumb("Failover", "DirectObsFallbackConnected", "host=" candidate.raw)

        ; Start keep-alive heartbeat timer (prevents Wi-Fi radio sleep / router conntrack drops)
        keepAliveMs := Max(10000, cfg.HeartbeatSeconds * 1000)
        SetTimer state.heartbeatTimerFn, keepAliveMs

        ; If Bridge pairing is configured, periodically probe Primary Host Bridge :4456 to auto-repromote when PresenterSync.exe restarts
        if (((cfg.HasOwnProp("SessionPairingCode") && Trim(cfg.SessionPairingCode) != "") || (cfg.HasOwnProp("SessionToken") && Trim(cfg.SessionToken) != ""))
            && state.HasOwnProp("lanRepromoteTimerFn") && IsObject(state.lanRepromoteTimerFn)) {
            repromoteMs := state.HasOwnProp("lanRepromoteIntervalMs") ? Max(1500, Integer(state.lanRepromoteIntervalMs)) : 12000
            SetTimer state.lanRepromoteTimerFn, repromoteMs
        }

        ; Restore base alpha & query initial mic mute + full Director state directly from OBS :4455
        if (IsSet(_RecoverOrphanSceneResetItems))
            _RecoverOrphanSceneResetItems(cfg, state)
        RefreshRemoteMicHudAlpha(cfg, state)
        escMic := EscapeJsonStr(cfg.TargetMicName)
        SendObsRequest(ws, "GetInputMute", "InitRemoteMute", '{"inputName":"' escMic '"}')
        SendObsRequest(ws, "GetRecordStatus", "InitRemoteRec")
        SendObsRequest(ws, "GetStreamStatus", "InitRemoteStream")
        SendObsRequest(ws, "GetStudioModeEnabled", "InitRemoteStudio")
        SendObsRequest(ws, "GetCurrentProgramScene", "InitRemoteScene")
        SendObsRequest(ws, "GetCurrentPreviewScene", "InitRemotePreviewScene")
        SendObsRequest(ws, "GetSceneList", "InitRemoteSceneList")

        state.NotifyTrayStatus()
    }
    else if (opCode == 5) {
        ; Op 5: Event payload from Direct OBS :4455
        if (RegExMatch(msg, '"eventType"\s*:\s*"InputMuteStateChanged"')) {
            if (RegExMatch(msg, '"inputName"\s*:\s*"((?:[^"\\]|\\.)*)"', &matchInput) && UnescapeJsonStr(matchInput[1]) == cfg.TargetMicName) {
                if (RegExMatch(msg, '"inputMuted"\s*:\s*(true|false)', &matchMuted)) {
                    if (state.connStatus = "mic_error") {
                        state.connStatus := "connected"
                        state.NotifyTrayStatus()
                    }
                    isMutedNow := (matchMuted[1] == "true")
                    SyncRemoteMuteState(cfg, state, isMutedNow)
                }
            }
        } else if (InStr(msg, '"eventType":"RecordStateChanged"') || InStr(msg, '"eventType": "RecordStateChanged"')) {
            if (RegExMatch(msg, '"outputState"\s*:\s*"([^"]+)"', &mRecOut)) {
                outSt := mRecOut[1]
                if (outSt = "OBS_WEBSOCKET_OUTPUT_STARTED" || outSt = "OBS_WEBSOCKET_OUTPUT_RESUMED") {
                    if (state.recState == 0)
                        AnchorRemoteRecClock(state, 0)
                    state.recState := 1
                    if (IsObject(ws))
                        SendObsRequest(ws, "GetRecordStatus", "InitRemoteRec")
                } else if (outSt = "OBS_WEBSOCKET_OUTPUT_PAUSED") {
                    state.recState := 2
                    if (IsObject(ws))
                        SendObsRequest(ws, "GetRecordStatus", "InitRemoteRec")
                } else if (outSt = "OBS_WEBSOCKET_OUTPUT_STOPPED") {
                    state.recState := 0
                    AnchorRemoteRecClock(state, 0)
                }
                UpdateRemoteLocalRecTimer(state)
                state.NotifyTrayStatus()
            }
        } else if (InStr(msg, '"eventType":"StreamStateChanged"') || InStr(msg, '"eventType": "StreamStateChanged"')) {
            state.streamDropWarn := (InStr(msg, "OBS_WEBSOCKET_OUTPUT_RECONNECTING") != 0)
            state.NotifyTrayStatus()
        } else if (InStr(msg, '"eventType":"StudioModeStateChanged"') || InStr(msg, '"eventType": "StudioModeStateChanged"')) {
            if (RegExMatch(msg, '"studioModeEnabled"\s*:\s*(true|false)', &mStudio)) {
                state.studioModeActive := (mStudio[1] == "true")
                if (state.studioModeActive && IsObject(ws))
                    SendObsRequest(ws, "GetCurrentPreviewScene", "InitRemotePreviewScene")
                if (cfg.HasOwnProp("ShowSceneIndicator") && cfg.ShowSceneIndicator && IsSet(ApplyRemoteSceneAppearance))
                    try ApplyRemoteSceneAppearance(cfg, state)
            }
        } else if (InStr(msg, '"eventType":"CurrentProgramSceneChanged"') || InStr(msg, '"eventType": "CurrentProgramSceneChanged"')) {
            if (RegExMatch(msg, '"sceneName"\s*:\s*"((?:[^"\\]|\\.)*)"', &mScene) || RegExMatch(msg, '"currentProgramSceneName"\s*:\s*"((?:[^"\\]|\\.)*)"', &mScene)) {
                newSc := UnescapeJsonStr(mScene[1])
                if (newSc != "" && state.activeScene != newSc) {
                    if (state.activeScene != "" && state.activeScene != "Scene")
                        state.previousProgramScene := state.activeScene
                    state.activeScene := newSc
                    if (cfg.HasOwnProp("ShowSceneIndicator") && cfg.ShowSceneIndicator && IsSet(ApplyRemoteSceneAppearance))
                        try ApplyRemoteSceneAppearance(cfg, state)
                    state.NotifyTrayStatus()
                }
            }
        } else if (InStr(msg, '"eventType":"CurrentPreviewSceneChanged"') || InStr(msg, '"eventType": "CurrentPreviewSceneChanged"')) {
            if (RegExMatch(msg, '"currentPreviewSceneName"\s*:\s*"((?:[^"\\]|\\.)*)"', &mPrev) || RegExMatch(msg, '"sceneName"\s*:\s*"((?:[^"\\]|\\.)*)"', &mPrev)) {
                state.previewScene := UnescapeJsonStr(mPrev[1])
                if (cfg.HasOwnProp("ShowSceneIndicator") && cfg.ShowSceneIndicator && IsSet(ApplyRemoteSceneAppearance))
                    try ApplyRemoteSceneAppearance(cfg, state)
            }
        } else if (InStr(msg, '"eventType":"SceneListChanged"') || InStr(msg, '"eventType": "SceneListChanged"')) {
            parsedScenes := ParseObsSceneList(msg)
            if (parsedScenes.Length > 0) {
                state.scenes := parsedScenes
                if (IsObject(state.rebuildTrayFn))
                    try state.rebuildTrayFn.Call()
            } else if (IsObject(ws)) {
                SendObsRequest(ws, "GetSceneList", "InitRemoteSceneList")
            }
        } else if (RegExMatch(msg, '"eventType"\s*:\s*"CustomEvent"')) {
            if (RegExMatch(msg, '"(?:command|presenterSyncAction)"\s*:\s*"CloseRemote"')) {
                if (state.HasOwnProp("onRemoteCloseSignal") && IsObject(state.onRemoteCloseSignal))
                    state.onRemoteCloseSignal.Call()
                else
                    ExitApp()
            }
        }
    }
    else if (opCode == 7) {
        ; Op 7: Request Response from Direct OBS :4455
        if (InStr(msg, '"requestId":"InitRemoteMute"') || InStr(msg, '"requestId": "InitRemoteMute"')) {
            if (RegExMatch(msg, '"result"\s*:\s*false')) {
                state.connStatus := "mic_error"
                SetTimer state.breathTimerFn, 0
                state.currentAlpha := GetRemoteEffectiveAlpha(state)
                ApplyMicAppearance(cfg, state)
                state.NotifyTrayStatus()
                if (!cfg.HasOwnProp("EnableAlertNotifications") || cfg.EnableAlertNotifications)
                    TrayTip("Audio source '" cfg.TargetMicName "' was not found in OBS Studio.", "PresenterSync Remote", 2)
            } else if (RegExMatch(msg, '"inputMuted"\s*:\s*(true|false)', &matchMuted)) {
                CancelRemoteOptimisticReconcile(state)
                state.connStatus := "connected"
                isMutedNow := (matchMuted[1] == "true")
                state.isMuted := isMutedNow
                cfg.IsMuted := isMutedNow
                cfg.WriteBool("Settings", "IsMuted", isMutedNow)
                state.currentAlpha := GetRemoteEffectiveAlpha(state)
                ApplyMicAppearance(cfg, state)
                if (state.isMuted && cfg.ShowIndicator) {
                    state.breathDir := cfg.AggressivePulse ? -UIConstants.PULSE_STEP_AGGRESSIVE : -UIConstants.PULSE_STEP_NORMAL
                    SetTimer state.breathTimerFn, (cfg.AggressivePulse ? UIConstants.PULSE_INTERVAL_AGGRESSIVE : UIConstants.PULSE_INTERVAL_NORMAL)
                } else {
                    SetTimer state.breathTimerFn, 0
                }
                state.NotifyTrayStatus()
            }
        }
        else if (InStr(msg, '"requestId":"RemoteClickerMute"') || InStr(msg, '"requestId": "RemoteClickerMute"')
            || InStr(msg, '"requestId":"RemoteClickerSetMute"') || InStr(msg, '"requestId": "RemoteClickerSetMute"')) {
            if (RegExMatch(msg, '"result"\s*:\s*false')) {
                if (state.connStatus != "mic_error") {
                    state.connStatus := "mic_error"
                    state.NotifyTrayStatus()
                }
                if (IsObject(cfg) && (!cfg.HasOwnProp("EnableAlertNotifications") || cfg.EnableAlertNotifications))
                    ShowCaptureSafeMicroToast("PresenterSync Remote: Audio source '" cfg.TargetMicName "' not found in OBS", 2500)
            } else if (state.connStatus = "mic_error" && RegExMatch(msg, '"result"\s*:\s*true')) {
                state.connStatus := "connected"
                state.NotifyTrayStatus()
            }
        }
        else if (InStr(msg, '"requestId":"InitRemoteRec"') || InStr(msg, '"requestId": "InitRemoteRec"')) {
            if (RegExMatch(msg, '"outputActive"\s*:\s*(true|false)', &mAct)) {
                act := (mAct[1] == "true")
                pau := (RegExMatch(msg, '"outputPaused"\s*:\s*(true|false)', &mPau) && mPau[1] == "true")
                if (RegExMatch(msg, '"outputDuration"\s*:\s*(\d+)', &mDur))
                    AnchorRemoteRecClock(state, Max(0, Integer(mDur[1]) // 1000))
                else if (!act)
                    AnchorRemoteRecClock(state, 0)
                state.recState := act ? (pau ? 2 : 1) : 0
                UpdateRemoteLocalRecTimer(state)
                state.NotifyTrayStatus()
            }
        }
        else if (InStr(msg, '"requestId":"InitRemoteStream"') || InStr(msg, '"requestId": "InitRemoteStream"')) {
            reconn := (RegExMatch(msg, '"outputReconnecting"\s*:\s*(true|false)', &mRecn) && mRecn[1] == "true")
            cong := (RegExMatch(msg, '"outputCongestion"\s*:\s*([0-9.]+)', &mCong)) ? Float(mCong[1]) : 0.0
            state.streamDropWarn := (reconn || cong >= UIConstants.STREAM_CONGESTION_WARN)
            state.NotifyTrayStatus()
        }
        else if (InStr(msg, '"requestId":"InitRemoteStudio"') || InStr(msg, '"requestId": "InitRemoteStudio"')) {
            if (RegExMatch(msg, '"studioModeEnabled"\s*:\s*(true|false)', &mSt)) {
                state.studioModeActive := (mSt[1] == "true")
                if (state.studioModeActive && IsObject(ws))
                    SendObsRequest(ws, "GetCurrentPreviewScene", "InitRemotePreviewScene")
            }
        }
        else if (InStr(msg, '"requestId":"InitRemoteScene"') || InStr(msg, '"requestId": "InitRemoteScene"')) {
            if (RegExMatch(msg, '"currentProgramSceneName"\s*:\s*"((?:[^"\\]|\\.)*)"', &mSc) || RegExMatch(msg, '"sceneName"\s*:\s*"((?:[^"\\]|\\.)*)"', &mSc)) {
                newSc := UnescapeJsonStr(mSc[1])
                if (newSc != "") {
                    if (state.activeScene != "" && state.activeScene != "Scene" && state.activeScene != newSc)
                        state.previousProgramScene := state.activeScene
                    state.activeScene := newSc
                    if (cfg.HasOwnProp("ShowSceneIndicator") && cfg.ShowSceneIndicator && IsSet(ApplyRemoteSceneAppearance))
                        try ApplyRemoteSceneAppearance(cfg, state)
                    state.NotifyTrayStatus()
                }
            }
        }
        else if (InStr(msg, '"requestId":"InitRemotePreviewScene"') || InStr(msg, '"requestId": "InitRemotePreviewScene"')) {
            if (RegExMatch(msg, '"currentPreviewSceneName"\s*:\s*"((?:[^"\\]|\\.)*)"', &mPrev) || RegExMatch(msg, '"sceneName"\s*:\s*"((?:[^"\\]|\\.)*)"', &mPrev)) {
                state.previewScene := UnescapeJsonStr(mPrev[1])
                if (cfg.HasOwnProp("ShowSceneIndicator") && cfg.ShowSceneIndicator && IsSet(ApplyRemoteSceneAppearance))
                    try ApplyRemoteSceneAppearance(cfg, state)
            }
        }
        else if (InStr(msg, '"requestId":"InitRemoteSceneList"') || InStr(msg, '"requestId": "InitRemoteSceneList"')) {
            parsedScenes := ParseObsSceneList(msg)
            if (parsedScenes.Length > 0) {
                state.scenes := parsedScenes
                if (IsObject(state.rebuildTrayFn)) {
                    try state.rebuildTrayFn.Call()
                } else {
                    state.NotifyTrayStatus()
                }
            }
        }
        else if (InStr(msg, '"requestId":"RemoteResetSceneList"') || InStr(msg, '"requestId": "RemoteResetSceneList"')) {
            if (IsSet(_HandleRemoteResetSceneItemList))
                _HandleRemoteResetSceneItemList(cfg, state, msg)
        }
        else if (RegExMatch(msg, '"requestId"\s*:\s*"(Reset(?:SceneCrawl|CheckDshow|VerifyDshow):[^"]+)"', &mRemRstId)) {
            if (IsSet(_HandleObsSceneResetMessage))
                _HandleObsSceneResetMessage(cfg, state, mRemRstId[1], msg)
        }
    }
}

StartRemoteBridgeHandshakeWatchdog(cfg, state, candidate, expectedGen, timeoutMs := 1800) {
    if (!IsObject(state))
        return
    CancelRemoteBridgeHandshakeWatchdog(state)
    state._bridgeHandshakeTimerFn := OnRemoteBridgeHandshakeTimeout.Bind(cfg, state, candidate, expectedGen)
    SetTimer state._bridgeHandshakeTimerFn, -Max(300, Integer(timeoutMs))
}

OnRemoteBridgeHandshakeTimeout(cfg, state, candidate, expectedGen) {
    if (!IsObject(state))
        return
    state._bridgeHandshakeTimerFn := ""
    if (state.connGen != expectedGen || (state.obsConnected && state.usingBridge))
        return
    if (IsSet(DiagnosticLogger))
        try DiagnosticLogger.RecordBreadcrumb("Failover", "BridgeConnectTimeout", "1800ms exceeded on " candidate.raw " -> falling back to Direct OBS :4455")
    CloseRemoteWebSocket(state, false)
    state.obsConnected := false
    state.usingBridge := false
    FailoverToNextCandidate(cfg, state, candidate)
}

ForceRemoteReconnectNow(cfg, state, reason := "wake") {
    if (!IsObject(cfg) || !IsObject(state))
        return
    if (IsSet(DiagnosticLogger))
        try DiagnosticLogger.RecordBreadcrumb("Remote", "ForceReconnectNow", "reason=" reason)
    StopRemoteSessionTimers(state, true)
    state.animSeq += 1
    state.connGen += 1
    state._lastWakeReconnectTick := A_TickCount

    CloseRemoteWebSocket(state, false)
    state.obsConnected := false
    state.usingBridge := false
    state.usingDirectObsFallback := false
    state.usingRelayFallback := false
    state.activeHost := ""
    state.connStatus := "searching"
    state.candidateIndex := 1
    state._lanCycleStartTick := 0
    RefreshRemoteMicHudAlpha(cfg, state)
    state.NotifyTrayStatus()
    SetTimer state.reconnectTimerFn, -30
}

OnRemotePongWatchdogTimeout(cfg, state, expectedGen, pingRxSeq, pingRxTick) {
    if (!IsObject(state))
        return
    state._pongWatchdogTimerFn := ""
    if (!state.obsConnected || state.connGen != expectedGen)
        return
    if (IsPongWatchdogExpired(state, pingRxSeq, pingRxTick)) {
        if (IsSet(DiagnosticLogger))
            try DiagnosticLogger.RecordBreadcrumb("Remote", "PongWatchdogTimeout", "idle=" (A_TickCount - state.lastRxTick) "ms")
        ForceRemoteReconnectNow(cfg, state, "pong_timeout")
    }
}

SendRemotePingWithWatchdog(cfg, state, channelKind := "bridge") {
    if (!state.obsConnected || !IsObject(state.obsWs))
        return false
    expectedGen := state.connGen
    pingRxSeq := state.rxSeq
    pingRxTick := state.lastRxTick
    ok := (channelKind = "bridge")
        ? TrySendWsText(state.obsWs, BuildRemoteBridgePingJson())
        : SendObsRequest(state.obsWs, "GetVersion", "KeepAlive")
    if (!ok) {
        ForceRemoteReconnectNow(cfg, state, "ping_send_failed")
        return false
    }
    CancelRemotePongWatchdog(state)
    state._pongWatchdogTimerFn := OnRemotePongWatchdogTimeout.Bind(cfg, state, expectedGen, pingRxSeq, pingRxTick)
    SetTimer state._pongWatchdogTimerFn, -RemoteBridgeConstants.PONG_TIMEOUT_MS
    return true
}

VerifyOrReconnectRemote(cfg, state, reason := "wake") {
    if (!IsObject(cfg) || !IsObject(state))
        return
    if (state.connStatus = "auth_failed" || state.connStatus = "pw_required")
        return
    if (!state.obsConnected || !IsObject(state.obsWs)) {
        if ((A_TickCount - state._lastWakeReconnectTick) >= 800)
            ForceRemoteReconnectNow(cfg, state, reason)
        return
    }
    if (ShouldForceWakeReconnect(state)) {
        ForceRemoteReconnectNow(cfg, state, reason "_stale")
        return
    }
    if (IsRemoteUsingBridgeChannel(cfg, state)) {
        SendRemotePingWithWatchdog(cfg, state, "bridge")
        TrySendWsText(state.obsWs, BuildRemoteBridgeSyncReqJson(cfg))
    } else if (IsRemoteUsingInternetChannel(cfg, state)) {
        SendRemoteRelaySyncRequest(cfg, state)
    } else {
        SendRemotePingWithWatchdog(cfg, state, "obs")
    }
}

HandleRemotePowerEvent(cfg, state, wParam, lParam := 0) {
    wp := Integer(wParam)
    return HandleRemotePowerBroadcast(wp, state, (st) => VerifyOrReconnectRemote(cfg, st, wp == 18 ? "power_resume_auto" : "power_resume"))
}

OnRemotePowerBroadcast(cfg, state, wParam, lParam, msg, hwnd) {
    HandleRemotePowerEvent(cfg, state, wParam, lParam)
    if (wParam == 7 || wParam == 18) ; PBT_APMRESUMESUSPEND / PBT_APMRESUMEAUTOMATIC
        SetTimer((*) => RemoteZOrderWatchdogTick(cfg, state, true), -350)
}

OnRemoteDisplayChange(cfg, state, wParam, lParam, msg, hwnd) {
    if (!IsObject(state) || !state.HasOwnProp("MicGui") || !IsObject(state.MicGui))
        return
    prevX := state.savedX
    prevY := state.savedY
    state.ComputeDimensions(cfg)
    if (IsSet(CaptureSafety)) {
        clamped := CaptureSafety.ClampRectToMonitors(state.savedX, state.savedY, state.baseWidth, state.baseHeight)
        state.savedX := clamped.x
        state.savedY := clamped.y
    } else {
        vLeft := SysGet(76), vTop := SysGet(77)
        vRight := vLeft + SysGet(78), vBottom := vTop + SysGet(79)
        clamped := ClampRemotePositionToBounds(state.savedX, state.savedY, state.baseWidth, state.baseHeight, vLeft, vTop, vRight, vBottom)
        state.savedX := clamped.x
        state.savedY := clamped.y
    }
    if (clamped.x != prevX || clamped.y != prevY) {
        try state.MicGui.Move(clamped.x, clamped.y, state.baseWidth, state.baseHeight)
        if (IsObject(cfg) && cfg.HasMethod("Write")) {
            cfg.savedX := clamped.x
            cfg.savedY := clamped.y
            try cfg.Write("Position", "X", clamped.x)
            try cfg.Write("Position", "Y", clamped.y)
        }
    }
    if (IsGroupedSceneMode(cfg, state)) {
        LayoutGroupedRemoteHud(cfg, state, state.savedX, state.savedY)
    } else if (state.HasOwnProp("SceneGui") && IsGuiValid(state.SceneGui)) {
        prevScX := state.sceneSavedX
        prevScY := state.sceneSavedY
        if (IsSet(CaptureSafety)) {
            clSc := CaptureSafety.ClampRectToMonitors(state.sceneSavedX, state.sceneSavedY, state.sceneW, state.sceneH)
        } else {
            vLeft := SysGet(76), vTop := SysGet(77)
            vRight := vLeft + SysGet(78), vBottom := vTop + SysGet(79)
            clSc := ClampRemotePositionToBounds(state.sceneSavedX, state.sceneSavedY, state.sceneW, state.sceneH, vLeft, vTop, vRight, vBottom)
        }
        state.sceneSavedX := clSc.x
        state.sceneSavedY := clSc.y
        if (clSc.x != prevScX || clSc.y != prevScY) {
            try state.SceneGui.Move(clSc.x, clSc.y, state.sceneW, state.sceneH)
            if (IsObject(cfg) && cfg.HasMethod("Write")) {
                cfg.sceneSavedX := clSc.x
                cfg.sceneSavedY := clSc.y
                try cfg.Write("ScenePosition", "X", clSc.x)
                try cfg.Write("ScenePosition", "Y", clSc.y)
            }
        }
    }
    ReclampRemoteAlertBannersToPrimary(state)
}

RemoteHeartbeatTick(cfg, state) {
    if (!state.obsConnected || !IsObject(state.obsWs))
        return
    if (IsRemoteUsingBridgeChannel(cfg, state)) {
        SendRemotePingWithWatchdog(cfg, state, "bridge")
        return
    }
    if (IsRemoteUsingInternetChannel(cfg, state)) {
        SendRemoteRelaySyncRequest(cfg, state)
        return
    }
    ; Lightweight request to keep TCP session alive + verify response within 2500ms
    SendRemotePingWithWatchdog(cfg, state, "obs")
}

CancelRemoteOptimisticReconcile(state) {
    if (!IsObject(state))
        return
    state._optimisticMutePending := false
    if (state.HasOwnProp("_optimisticTimerFn") && IsObject(state._optimisticTimerFn))
        try SetTimer(state._optimisticTimerFn, 0)
}

_ReconcileRemoteOptimisticMute(cfg, state) {
    if (!IsObject(state) || !state.HasOwnProp("_optimisticMutePending") || !state._optimisticMutePending)
        return
    state._optimisticMutePending := false
    if (!state.HasOwnProp("obsConnected") || !state.obsConnected)
        return
    if (IsRemoteUsingInternetChannel(cfg, state)) {
        SendRemoteRelaySyncRequest(cfg, state)
    } else if (IsRemoteUsingBridgeChannel(cfg, state) && IsObject(state.obsWs)) {
        TrySendWsText(state.obsWs, BuildRemoteBridgeSyncReqJson(cfg))
    } else if (IsObject(state.obsWs)) {
        escMic := EscapeJsonStr(cfg.TargetMicName)
        SendObsRequest(state.obsWs, "GetInputMute", "InitRemoteMute", '{"inputName":"' escMic '"}')
    }
}

ApplyRemoteOptimisticMute(cfg, state, targetMuted) {
    if (!IsObject(state))
        return
    state._optimisticMutePending := true
    SyncRemoteMuteState(cfg, state, !!targetMuted, true)
    if (!state.HasOwnProp("_optimisticTimerFn") || !IsObject(state._optimisticTimerFn))
        state._optimisticTimerFn := _ReconcileRemoteOptimisticMute.Bind(cfg, state)
    try SetTimer(state._optimisticTimerFn, -300)
}

SyncRemoteMuteState(cfg, state, newMuted, isOptimistic := false) {
    if (!isOptimistic)
        CancelRemoteOptimisticReconcile(state)
    if (state.isMuted != newMuted) {
        NotifyRemoteActivity(cfg, state)
        state.isMuted := newMuted
        cfg.IsMuted := newMuted
        if (!isOptimistic) {
            if (cfg.HasMethod("WriteBoolDeferred"))
                cfg.WriteBoolDeferred("Settings", "IsMuted", newMuted, 250)
            else
                cfg.WriteBool("Settings", "IsMuted", newMuted)
        }
        if (!newMuted)
            state.voiceWhileMuted := false
        PlayMuteAnimation(cfg, state)
        UpdateRemoteTouchDeckUI(cfg, state)
        if (cfg.HasOwnProp("HudVisibilityMode") && (cfg.HudVisibilityMode = "MutedOrAlert" || cfg.HudVisibilityMode = "CornerTallyDot"))
            RefreshRemoteHudAppearance(cfg, state)
        if (state.HasMethod("NotifyTrayStatus"))
            state.NotifyTrayStatus()
        if (!isOptimistic) {
            if (cfg.HasOwnProp("EnableAudioCue") && cfg.EnableAudioCue)
                PlayMuteAudioCue(newMuted)
            if (cfg.HasOwnProp("EnableMuteToast") && cfg.EnableMuteToast && (!cfg.HasOwnProp("EnableAlertNotifications") || cfg.EnableAlertNotifications))
                ShowMuteToast(newMuted)
        }
    } else if (!isOptimistic) {
        cfg.IsMuted := newMuted
        if (cfg.HasMethod("WriteBoolDeferred"))
            cfg.WriteBoolDeferred("Settings", "IsMuted", newMuted, 250)
        else
            cfg.WriteBool("Settings", "IsMuted", newMuted)
    }
}

RemoteLocalTimerTick(cfg, state) {
    return RemoteTimerTick(cfg, state)
}

SyncRemoteBridgeTelemetry(cfg, state, ev) {
    if (!IsObject(state) || !IsObject(ev))
        return
    prevRec := state.recState
    prevWarn := state.streamDropWarn
    prevVoiceWarn := state.voiceWhileMuted
    prevOsDrift := state.HasOwnProp("osMicMutedDrift") ? !!state.osMicMutedDrift : false
    prevDiskLvl := state.lowDiskWarnLevel
    prevDeadMic := state.deadMicWarn
    prevClipWarn := state.HasOwnProp("audioClippingWarn") ? !!state.audioClippingWarn : false
    prevRecRem := state.HasOwnProp("recReminderState") ? String(state.recReminderState) : "none"
    prevFreezeState := state.HasOwnProp("sceneFreezeState") ? String(state.sceneFreezeState) : "ok"
    state.lowDiskWarnLevel := (ev.HasOwnProp("lowDiskWarnLevel") && IsNumber(ev.lowDiskWarnLevel)) ? Integer(ev.lowDiskWarnLevel) : 0
    state.lowDiskMb := (ev.HasOwnProp("lowDiskMb") && IsNumber(ev.lowDiskMb)) ? Integer(ev.lowDiskMb) : -1
    state.deadMicWarn := ev.HasOwnProp("deadMicWarn") ? !!ev.deadMicWarn : false
    state.audioClippingWarn := ev.HasOwnProp("audioClippingWarn") ? !!ev.audioClippingWarn : false
    state.recReminderState := (ev.HasOwnProp("recReminderState") && ev.recReminderState != "") ? String(ev.recReminderState) : "none"
    if (state.audioClippingWarn && !prevClipWarn && !state.isMuted && IsRemoteAlertCategoryAllowed(cfg, "audio_clipping")) {
        if (!state.HasOwnProp("suppressNudgeBanners") || !state.suppressNudgeBanners)
            ShowStageNudgeBanner("Audio clipping detected on Host — lower mic gain", "EF4444", 4500, "Audio Guard")
    }
    if (state.recReminderState != prevRecRem && (state.recReminderState = "paused_speaking" || state.recReminderState = "not_recording") && IsRemoteAlertCategoryAllowed(cfg, "rec_reminder")) {
        if (!state.HasOwnProp("suppressNudgeBanners") || !state.suppressNudgeBanners) {
            remMsg := (state.recReminderState = "paused_speaking")
                ? "OBS Recording is still paused while speaking"
                : "OBS is not recording — start recording?"
            ShowStageNudgeBanner(remMsg, "F59E0B", 5000, "Rec Guard")
        }
    }
    if (state.lowDiskWarnLevel > prevDiskLvl && state.lowDiskWarnLevel > 0) {
        if (IsRemoteAlertCategoryAllowed(cfg, "feed_health"))
            ShowStageNudgeBanner("Low disk space on Host recording drive: " state.lowDiskMb " MB free", state.lowDiskWarnLevel >= 2 ? "EF4444" : "F59E0B", 5000, "Disk Guard")
    }
    state.osMicMutedDrift := ev.HasOwnProp("osMicMutedDrift") ? !!ev.osMicMutedDrift : false
    if (state.deadMicWarn && !state.osMicMutedDrift) {
        if (!prevDeadMic || (state.HasOwnProp("_remoteDeadMicBannerGui") && IsObject(state._remoteDeadMicBannerGui)))
            ShowRemoteDeadMicBanner(cfg, state)
    } else if (prevDeadMic || state.osMicMutedDrift) {
        HideRemoteDeadMicBanner(state)
    }
    if (state.osMicMutedDrift && !prevOsDrift) {
        if (IsRemoteAlertCategoryAllowed(cfg, "dead_air_mic"))
            ShowStageNudgeBanner("OS Mic Muted — Windows hardware/privacy switch is muting host mic while LIVE", "F59E0B", 5500, "Mic Guard")
    }
    prevStandby := state.HasOwnProp("isStandby") ? !!state.isStandby : false
    prevTimerSt := state.HasOwnProp("timerState") ? state.timerState : "stopped"
    prevTimerRem := state.HasOwnProp("timerRemainingSec") ? state.timerRemainingSec : 600
    prevTimerWarnTier := state.HasOwnProp("_stageTimerWarnTier") ? state._stageTimerWarnTier : 0
    prevScene := state.HasOwnProp("activeScene") ? state.activeScene : "Scene"

    state.recState := ev.HasOwnProp("recState") ? ev.recState : 0
    state.obsRecState := ev.HasOwnProp("obsRecState") ? Integer(ev.obsRecState) : 0
    state.confRecState := ev.HasOwnProp("confRecState") ? Integer(ev.confRecState) : 0
    state.recSourceTag := ev.HasOwnProp("recSourceTag") ? String(ev.recSourceTag) : ""
    state.unreadChatCount := ev.HasOwnProp("unreadChatCount") ? Max(0, Integer(ev.unreadChatCount)) : 0
    if (ev.HasOwnProp("studioModeActive"))
        state.studioModeActive := !!ev.studioModeActive
    if (ev.HasOwnProp("previewSceneName") && ev.previewSceneName != "")
        state.previewScene := String(ev.previewSceneName)
    if (ev.HasOwnProp("recSeconds"))
        AnchorRemoteRecClock(state, Max(0, Integer(ev.recSeconds)))
    else
        state.recSeconds := 0
    state.streamDropWarn := ev.HasOwnProp("streamDropWarn") ? !!ev.streamDropWarn : false
    state.voiceWhileMuted := (state.isMuted && ev.HasOwnProp("voiceWhileMuted")) ? !!ev.voiceWhileMuted : false
    if (ev.HasOwnProp("activeScene") && ev.activeScene != "")
        state.activeScene := ev.activeScene
    if (ev.HasOwnProp("scenes") && IsObject(ev.scenes) && ev.scenes.Length > 0)
        state.scenes := ev.scenes
    if (ev.HasOwnProp("quickNudges") && IsObject(ev.quickNudges) && ev.quickNudges.Length > 0)
        state.quickNudges := ev.quickNudges
    if (ev.HasOwnProp("isStandby"))
        state.isStandby := !!ev.isStandby
    if (ev.HasOwnProp("standbyScene") && ev.standbyScene != "")
        state.standbyScene := ev.standbyScene
    if (ev.HasOwnProp("timerState") && ev.timerState != "")
        state.timerState := ev.timerState
    if (ev.HasOwnProp("timerRemainingSec"))
        AnchorRemotePresenterClock(state, Integer(ev.timerRemainingSec))
    if (ev.HasOwnProp("timerPresetSec") && Integer(ev.timerPresetSec) > 0)
        state.timerPresetSec := Integer(ev.timerPresetSec)
    stTmrSt := (ev.HasOwnProp("stageTimerState") && ev.stageTimerState != "") ? StrLower(String(ev.stageTimerState)) : (state.timerState = "stopped" ? "idle" : StrLower(state.timerState))
    stTmrRemSec := (ev.HasOwnProp("stageTimerRemainingMs") && IsInteger(ev.stageTimerRemainingMs)) ? Round(Integer(ev.stageTimerRemainingMs) / 1000) : Integer(state.timerRemainingSec)
    if (stTmrSt = "idle" || stTmrSt = "stopped") {
        state._stageTimerWarnTier := 0
    } else if (stTmrSt = "running" || stTmrSt = "overtime") {
        newTier := (stTmrSt = "overtime" || stTmrRemSec <= 0) ? 3 : ((stTmrRemSec <= 60) ? 2 : ((stTmrRemSec <= 300) ? 1 : 0))
        if (newTier > prevTimerWarnTier && IsRemoteAlertCategoryAllowed(cfg, "stage_timer")) {
            state._stageTimerWarnTier := newTier
            if (!state.HasOwnProp("suppressNudgeBanners") || !state.suppressNudgeBanners) {
                tAcc := (newTier >= 2) ? "EF4444" : "F59E0B"
                tMsg := (newTier == 3) ? "Stage Timer Overtime — time is up!" : ((newTier == 2) ? "Stage Timer: <= 1:00 remaining" : "Stage Timer: <= 5:00 remaining")
                ShowStageNudgeBanner(tMsg, tAcc, 4000, "Stage Timer")
            }
        } else if (newTier < prevTimerWarnTier) {
            state._stageTimerWarnTier := newTier
        }
    }
    if (ev.HasOwnProp("slideIndex"))
        state.slideIndex := Max(0, Integer(ev.slideIndex))
    if (ev.HasOwnProp("slideTotal"))
        state.slideTotal := Max(0, Integer(ev.slideTotal))
    if (ev.HasOwnProp("slideTitle"))
        state.slideTitle := String(ev.slideTitle)
    if (ev.HasOwnProp("slideNotes"))
        state.slideNotes := String(ev.slideNotes)
    if (ev.HasOwnProp("meetBgTabWarn"))
        state.meetBgTabWarn := !!ev.meetBgTabWarn
    if (ev.HasOwnProp("sceneFreezeState") && ev.sceneFreezeState != "")
        state.sceneFreezeState := String(ev.sceneFreezeState)
    else if (!state.HasOwnProp("sceneFreezeState"))
        state.sceneFreezeState := "ok"
    if (ev.HasOwnProp("sceneFreezeSource"))
        state.sceneFreezeSource := String(ev.sceneFreezeSource)
    if (ev.HasOwnProp("sceneFreezeReason"))
        state.sceneFreezeReason := String(ev.sceneFreezeReason)
    if (ev.HasOwnProp("sceneFreezeSinceMs") && IsNumber(ev.sceneFreezeSinceMs))
        state.sceneFreezeSinceMs := Max(0, Integer(ev.sceneFreezeSinceMs))

    if (state.sceneFreezeState != "ok") {
        ShowRemoteFreezeBanner(cfg, state, state.sceneFreezeState, state.sceneFreezeSource, state.sceneFreezeReason)
    } else if (prevFreezeState != "ok") {
        HideRemoteFreezeBanner(state)
    }

    if (state.HasOwnProp("presenterTickFn") && IsObject(state.presenterTickFn)) {
        if (state.timerState = "running" || state.timerState = "overtime")
            SetTimer state.presenterTickFn, 1000
        else
            SetTimer state.presenterTickFn, 0
    }

    if (state.voiceWhileMuted && !prevVoiceWarn && IsRemoteAlertCategoryAllowed(cfg, "mic_muted_voice")) {
        if ((A_TickCount - state._lastVoiceWarnTick) >= 5000) {
            state._lastVoiceWarnTick := A_TickCount
            if (IsSet(ShowStageNudgeBanner) && (!state.HasOwnProp("suppressNudgeBanners") || !state.suppressNudgeBanners))
                ShowStageNudgeBanner("You're on mute — mic signal detected on Host!", "F59E0B", 3200, "Mic Alert")
            else
                ShowCaptureSafeMicroToast("⚠ You're on mute — mic signal detected on Host", 2800)
        }
    }

    if (prevScene != state.activeScene && cfg.HasOwnProp("ShowSceneIndicator") && cfg.ShowSceneIndicator && IsSet(ApplyRemoteSceneAppearance))
        try ApplyRemoteSceneAppearance(cfg, state)

    alertChanged := (prevWarn != state.streamDropWarn || prevVoiceWarn != state.voiceWhileMuted || prevOsDrift != state.osMicMutedDrift || prevDiskLvl != state.lowDiskWarnLevel || prevDeadMic != state.deadMicWarn)
    if (alertChanged && cfg.HasOwnProp("HudVisibilityMode") && (cfg.HudVisibilityMode = "MutedOrAlert" || cfg.HudVisibilityMode = "CornerTallyDot"))
        RefreshRemoteHudAppearance(cfg, state)

    changed := (prevRec != state.recState || prevDiskLvl != state.lowDiskWarnLevel || prevDeadMic != state.deadMicWarn || prevOsDrift != state.osMicMutedDrift || prevWarn != state.streamDropWarn || prevVoiceWarn != state.voiceWhileMuted
        || prevStandby != state.isStandby || prevTimerSt != state.timerState || prevTimerRem != state.timerRemainingSec
        || prevScene != state.activeScene || state.recState > 0)
    if (changed) {
        if (prevStandby != state.isStandby && IsObject(state.rebuildTrayFn)) {
            try state.rebuildTrayFn.Call()
        } else {
            state.NotifyTrayStatus()
        }
    }
}

_SendRemoteRelayAction(cfg, state, cmd, data := "1") {
    if (!IsRemoteUsingInternetChannel(cfg, state))
        return false
    topic := GetInternetRelayTopic(cfg.InternetPairingCode)
    mockWs := (state.HasOwnProp("relayMockWs") && IsObject(state.relayMockWs)) ? state.relayMockWs : ""
    return PublishInternetRelayPacket(topic, BuildOutboundRelayPacket(cfg, state, "remote", cmd, data), GetEffectiveRelayBaseUrl(cfg), mockWs)
}

_CaptureRemoteScreenLuma(targetW := 32, targetH := 18, rectOverride := "") {
    rc := IsObject(rectOverride) ? rectOverride : SelectRemotePresentationCaptureRect()
    hdcScreen := 0, hdcMem := 0, hbm := 0, obm := 0, pBits := 0
    try {
        hdcScreen := DllCall("GetDC", "Ptr", 0, "Ptr")
        if (!hdcScreen)
            return ""
        hdcMem := DllCall("CreateCompatibleDC", "Ptr", hdcScreen, "Ptr")
        if (!hdcMem)
            return ""
        bi := Buffer(40, 0)
        NumPut("UInt", 40, bi, 0), NumPut("Int", targetW, bi, 4), NumPut("Int", -targetH, bi, 8)
        NumPut("UShort", 1, bi, 12), NumPut("UShort", 32, bi, 14)
        hbm := DllCall("CreateDIBSection", "Ptr", hdcMem, "Ptr", bi, "UInt", 0, "Ptr*", &pBits, "Ptr", 0, "UInt", 0, "Ptr")
        if (!hbm || !pBits)
            return ""
        obm := DllCall("SelectObject", "Ptr", hdcMem, "Ptr", hbm, "Ptr")
        DllCall("SetStretchBltMode", "Ptr", hdcMem, "Int", 3)
        if (!DllCall("StretchBlt", "Ptr", hdcMem, "Int", 0, "Int", 0, "Int", targetW, "Int", targetH,
            "Ptr", hdcScreen, "Int", rc.x, "Int", rc.y, "Int", rc.w, "Int", rc.h, "UInt", 0x00CC0020))
            return ""
        count := targetW * targetH
        outBuf := Buffer(count, 0)
        Loop count {
            off := A_Index - 1
            px := NumGet(pBits + (off * 4), 0, "UInt")
            luma := (77 * ((px >> 16) & 0xFF) + 150 * ((px >> 8) & 0xFF) + 29 * (px & 0xFF)) >> 8
            NumPut("UChar", luma, outBuf, off)
        }
        return { samples: outBuf, rectKey: rc.x "," rc.y "," rc.w "," rc.h, isExtended: rc.HasOwnProp("isExtended") ? !!rc.isExtended : false }
    } finally {
        if (hdcMem && obm)
            try DllCall("SelectObject", "Ptr", hdcMem, "Ptr", obm)
        if (hbm)
            try DllCall("DeleteObject", "Ptr", hbm)
        if (hdcMem)
            try DllCall("DeleteDC", "Ptr", hdcMem)
        if (hdcScreen)
            try DllCall("ReleaseDC", "Ptr", 0, "Ptr", hdcScreen)
    }
}

_CaptureRemoteScreenHash(targetW := 32, targetH := 18) {
    samp := _CaptureRemoteScreenLuma(targetW, targetH)
    return (IsObject(samp) && samp.HasOwnProp("samples")) ? _HashRemoteLumaSamples(samp.samples) : ""
}

_IsRemotePresentingFullscreen() {
    try {
        if (WinExist("ahk_class screenClass"))
            return true
        fg := DllCall("user32\GetForegroundWindow", "Ptr")
        if (!fg)
            return false
        cls := WinGetClass("ahk_id " fg)
        if (cls = "screenClass" || cls = "PPTFrameClass")
            return true
        ttl := StrLower(WinGetTitle("ahk_id " fg))
        if (InStr(ttl, "powerpoint slide show") || InStr(ttl, "smart notebook") || InStr(ttl, "whiteboard") || InStr(ttl, "canva") || InStr(ttl, "google slides"))
            return true
        rc := Buffer(16, 0)
        if (DllCall("user32\GetWindowRect", "Ptr", fg, "Ptr", rc, "Int")) {
            w := NumGet(rc, 8, "Int") - NumGet(rc, 0, "Int")
            h := NumGet(rc, 12, "Int") - NumGet(rc, 4, "Int")
            if (w >= A_ScreenWidth && h >= A_ScreenHeight && cls != "Progman" && cls != "WorkerW" && cls != "Shell_TrayWnd")
                return true
        }
    }
    return false
}

EmitRemotePresentationPulse(cfg, state, slideAdvance := false) {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    if (!IsRemoteUsingBridgeChannel(cfg, state) || IsRemoteReadOnlyRole(cfg, state))
        return false
    isLocalSlide := cfg.HasOwnProp("SlideTargetMode") && cfg.SlideTargetMode = "Local"
    ; Avoid hashing unrelated producer desktop apps when SlideTargetMode == "Host" unless fullscreen presentation/Smartboard is active
    if (!slideAdvance && !isLocalSlide && !_IsRemotePresentingFullscreen())
        return false
    samp := _CaptureRemoteScreenLuma()
    sh := ""
    if (IsObject(samp) && samp.HasOwnProp("samples")) {
        delta := EvaluateRemotePresentationSampleDelta(state, samp.samples, samp.rectKey, 6.0)
        sh := delta.hash
        if (!slideAdvance) {
            if (!delta.changed && !delta.isBaseline)
                return false ; Zero false stimuli on minor jitter/multitasking
            if (sh != "" && state.HasOwnProp("_lastSentScreenHash") && state._lastSentScreenHash = sh)
                return false
        }
    } else if (!slideAdvance) {
        return false
    }
    if (sh != "")
        state._lastSentScreenHash := sh
    return TrySendWsText(state.obsWs, BuildRemotePresentationPulseJson(cfg, sh, slideAdvance, A_TickCount))
}

_HandleIncomingRemoteSlideSync(cfg, state, action, targetDeck := "all", slideIndex := 0, originDeviceId := "", cmdId := "", ttl := 1) {
    if (!IsObject(cfg) || !IsSet(DualDeckSync))
        return false
    myId := cfg.HasOwnProp("DeviceId") ? Trim(String(cfg.DeviceId)) : ""
    if (originDeviceId != "" && myId != "" && originDeviceId = myId)
        return false
    if (!DualDeckSync.MarkAndCheckSeenCmd(cmdId))
        return false
    role := cfg.HasOwnProp("DualDeckRole") ? DualDeckSync.NormalizeRole(cfg.DualDeckRole) : "Off"
    if (!DualDeckSync.ShouldRoleHandleTarget(role, targetDeck))
        return false
    okLocal := false
    if (role = "LocalDual") {
        tLow := StrLower(Trim(String(targetDeck)))
        if (tLow = "all" || tLow = "" || tLow = "a" || tLow = "decka")
            okLocal := DualDeckSync.DispatchToLocalSlot(cfg, state, "A", action, slideIndex).ok || okLocal
        if (tLow = "all" || tLow = "" || tLow = "b" || tLow = "deckb")
            okLocal := DualDeckSync.DispatchToLocalSlot(cfg, state, "B", action, slideIndex).ok || okLocal
    } else if (role = "DeckB") {
        ; Single-deck Remote laptop assigned DeckB typically runs 1 local presentation window (fallbackIdx=1)
        okLocal := DualDeckSync.DispatchToLocalSlot(cfg, state, "B", action, slideIndex, "", 1).ok
    } else {
        okLocal := DualDeckSync.DispatchToLocalSlot(cfg, state, "A", action, slideIndex, "", 1).ok
    }
    if (okLocal && IsObject(state))
        try EmitRemotePresentationPulse(cfg, state, true)
    return okLocal
}

SendRemoteBridgeDeckCommand(cfg, state, actionType) {
    static lastTransTick := 0
    actLow := StrLower(Trim(String(actionType)))
    if (IsRemoteReadOnlyRole(cfg, state)) {
        ShowCaptureSafeMicroToast("Read-only Tally-Only role cannot control host/OBS.", 2200)
        return false
    }
    ; Refinement #2: Bidirectional Remote-Origin Dual-Deck Sync (advance local + fan out upstream excluding self)
    if ((actLow = "ppt_next" || actLow = "ppt_prev") && IsObject(cfg) && IsSet(DualDeckSync) && cfg.HasOwnProp("DualDeckRole")) {
        if (DualDeckSync.IsSyntheticGuarded())
            return false
        ddRole := DualDeckSync.NormalizeRole(cfg.DualDeckRole)
        if (ddRole != "Off") {
            ddAct := (actLow = "ppt_prev") ? "prev" : "next"
            cid := DualDeckSync.NextCmdId("rem")
            DualDeckSync.MarkAndCheckSeenCmd(cid)
            if (ddRole = "LocalDual") {
                DualDeckSync.DispatchToLocalSlot(cfg, state, "A", ddAct, 0)
                DualDeckSync.DispatchToLocalSlot(cfg, state, "B", ddAct, 0)
            } else if (ddRole = "DeckB") {
                ; Single-deck Remote laptop assigned DeckB resolves its 1st local presentation window (fallbackIdx=1)
                DualDeckSync.DispatchToLocalSlot(cfg, state, "B", ddAct, 0, "", 1)
            } else {
                DualDeckSync.DispatchToLocalSlot(cfg, state, "A", ddAct, 0, "", 1)
            }
            try EmitRemotePresentationPulse(cfg, state, true)
            if (IsRemoteUsingInternetChannel(cfg, state)) {
                myDev := cfg.HasOwnProp("DeviceId") ? cfg.DeviceId : "remote"
                _SendRemoteRelayAction(cfg, state, "slide_sync", ddAct ";all;0;" myDev ";" cid ";1")
            } else if (IsRemoteUsingBridgeChannel(cfg, state)) {
                TrySendWsText(state.obsWs, BuildRemoteSlideSyncJson(cfg, ddAct, "all", 0, cid, 1))
            }
            return true
        }
    }
    if ((actLow = "ppt_next" || actLow = "ppt_prev") && IsObject(cfg) && cfg.HasOwnProp("SlideTargetMode") && cfg.SlideTargetMode = "Local") {
        res := TryDispatchFallbackSlideKey(actLow = "ppt_prev" ? "prev" : "next")
        if (res.handled)
            try EmitRemotePresentationPulse(cfg, state, true)
        return res.handled
    }
    if (actLow = "transition_scene") {
        now := A_TickCount
        if (lastTransTick != 0 && (now - lastTransTick < 35))
            return false
        lastTransTick := now
    }
    if (actLow = "toggle_record" || actLow = "stop_record") {
        if (!TryConfirmRemoteStopRecording(cfg, state))
            return false
    }
    if (IsRemoteUsingInternetChannel(cfg, state))
        return _SendRemoteRelayAction(cfg, state, actionType, "1")
    if (IsRemoteUsingBridgeChannel(cfg, state)) {
        payload := BuildRemoteBridgeDeckJson(cfg, actionType)
        return TrySendWsText(state.obsWs, payload)
    }
    if (IsRemoteDirectObsReady(cfg, state)) {
        if (actLow = "toggle_record")
            return SendObsRequest(state.obsWs, "ToggleRecord", "RemoteToggleRec")
        if (actLow = "pause_record") {
            ok := SendObsRequest(state.obsWs, "ToggleRecordPause", "RemotePauseRec")
            if (ok && (state.recState == 1 || state.recState == 2)) {
                state.recState := (state.recState == 1) ? 2 : 1
                UpdateRemoteLocalRecTimer(state)
                state.NotifyTrayStatus()
            }
            return ok
        }
        if (actLow = "split_record")
            return SendObsRequest(state.obsWs, "SplitRecordFile", "RemoteSplitRec")
        if (actLow = "toggle_standby")
            return ExecuteRemoteLocalStandbyToggle(cfg, state)
        if (actLow = "transition_scene")
            return ExecuteRemoteDirectObsTransition(cfg, state)
    }
    TrayTip("Director commands require an active Primary Host Bridge, Direct OBS, or Relay connection.", "PresenterSync Remote", 2)
    return false
}

SendRemoteSwitchScene(cfg, state, sceneName) {
    if (IsRemoteReadOnlyRole(cfg, state)) {
        ShowCaptureSafeMicroToast("Read-only Tally-Only role cannot switch scenes.", 2200)
        return false
    }
    clean := Trim(String(sceneName))
    if (clean = "")
        return false
    if (IsRemoteUsingInternetChannel(cfg, state))
        return _SendRemoteRelayAction(cfg, state, "switch_scene", clean)
    if (IsRemoteUsingBridgeChannel(cfg, state))
        return TrySendWsText(state.obsWs, BuildRemoteBridgeSceneJson(cfg, clean))
    if (IsObject(state) && state.obsConnected && IsObject(state.obsWs)) {
        ok := SendObsRequest(state.obsWs, "SetCurrentProgramScene", "RemoteSwitchScene", '{"sceneName":"' EscapeJsonStr(clean) '"}')
        if (ok)
            CommitRemoteSceneChange(state, clean, true)
        return ok
    }
    return false
}

SendRemoteTransitionScene(cfg, state) {
    return SendRemoteBridgeDeckCommand(cfg, state, "transition_scene")
}

_ClearRemoteSceneResetWatchdog(state) {
    if (IsObject(state) && state.HasOwnProp("sceneResetWatchdogFn") && IsObject(state.sceneResetWatchdogFn)) {
        try SetTimer(state.sceneResetWatchdogFn, 0)
        state.sceneResetWatchdogFn := ""
    }
}

_OnRemoteSceneResetWatchdog(state) {
    if (!IsObject(state))
        return
    state.sceneResetWatchdogFn := ""
    state.sceneResetInProgress := false
    state.pendingSceneResetTarget := ""
}

_CompleteRemoteResetSceneItems(cfg, state, targetScene, itemIds) {
    _ClearRemoteSceneResetWatchdog(state)
    if (IsObject(state) && state.obsConnected && IsObject(state.obsWs)) {
        for _, itemId in itemIds
            SendObsRequest(state.obsWs, "SetSceneItemEnabled", "RemoteResetSetItem", '{"sceneName":"' EscapeJsonStr(targetScene) '","sceneItemId":' Integer(itemId) ',"sceneItemEnabled":true}')
    }
    if (IsObject(state)) {
        state.sceneResetInProgress := false
        state.pendingSceneResetTarget := ""
    }
    if (!IsObject(state) || !state.HasOwnProp("suppressNudgeBanners") || !state.suppressNudgeBanners)
        ShowCaptureSafeMicroToast("Scene Sources Reset: " targetScene, 2200)
}

_HandleRemoteResetSceneItemList(cfg, state, rawMsg) {
    if (!IsObject(state) || !state.HasOwnProp("sceneResetInProgress") || !state.sceneResetInProgress)
        return false
    targetScene := (state.HasOwnProp("pendingSceneResetTarget") && state.pendingSceneResetTarget != "")
        ? Trim(String(state.pendingSceneResetTarget))
        : (state.HasOwnProp("activeScene") ? Trim(String(state.activeScene)) : "")
    parsed := JsonCodec.Parse(rawMsg, &parseErr)
    dObj := (IsObject(parsed) && (parsed is Map) && parsed.Has("d") && (parsed["d"] is Map)) ? parsed["d"] : ""
    statusOk := (IsObject(dObj) && dObj.Has("requestStatus") && (dObj["requestStatus"] is Map) && dObj["requestStatus"].Has("result"))
        ? !!dObj["requestStatus"]["result"]
        : true
    enabledIds := []
    if (statusOk && targetScene != "" && IsObject(dObj) && dObj.Has("responseData") && (dObj["responseData"] is Map)) {
        rd := dObj["responseData"]
        if (rd.Has("sceneItems") && (rd["sceneItems"] is Array)) {
            for _, item in rd["sceneItems"] {
                if (IsObject(item) && (item is Map) && item.Has("sceneItemId") && item.Has("sceneItemEnabled") && !!item["sceneItemEnabled"]) {
                    try enabledIds.Push(Integer(item["sceneItemId"]))
                }
            }
        }
    }
    if (!statusOk || targetScene = "" || enabledIds.Length = 0) {
        _ClearRemoteSceneResetWatchdog(state)
        state.sceneResetInProgress := false
        state.pendingSceneResetTarget := ""
        if (statusOk && enabledIds.Length = 0 && (!state.HasOwnProp("suppressNudgeBanners") || !state.suppressNudgeBanners))
            ShowCaptureSafeMicroToast("No active scene sources to reset", 2000)
        return false
    }
    for _, itemId in enabledIds
        SendObsRequest(state.obsWs, "SetSceneItemEnabled", "RemoteResetSetItem", '{"sceneName":"' EscapeJsonStr(targetScene) '","sceneItemId":' Integer(itemId) ',"sceneItemEnabled":false}')
    doneFn := _CompleteRemoteResetSceneItems.Bind(cfg, state, targetScene, enabledIds)
    delayMs := IsSet(GetSceneResetDelayMs) ? GetSceneResetDelayMs(cfg) : 150
    try SetTimer(doneFn, -delayMs)
    return true
}

SendRemoteResetActiveScene(cfg, state) {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    if (IsRemoteReadOnlyRole(cfg, state)) {
        ShowCaptureSafeMicroToast("Read-only Tally role cannot reset OBS sources.", 2200)
        return false
    }
    if (state.HasOwnProp("obsSceneResetFn") && IsObject(state.obsSceneResetFn)) {
        res := state.obsSceneResetFn.Call()
        return (res != false)
    }
    if (IsRemoteUsingInternetChannel(cfg, state))
        return _SendRemoteRelayAction(cfg, state, "reset_active_scene", "1")
    if (IsRemoteUsingBridgeChannel(cfg, state))
        return TrySendWsText(state.obsWs, BuildRemoteBridgeDeckJson(cfg, "reset_active_scene"))
    if (IsRemoteDirectObsReady(cfg, state)) {
        if (state.HasOwnProp("sceneResetInProgress") && state.sceneResetInProgress)
            return false
        targetScene := state.HasOwnProp("activeScene") ? Trim(String(state.activeScene)) : ""
        if (targetScene = "" || targetScene = "Scene")
            return false
        return _StartRecursiveObsSceneReset(cfg, state, targetScene, true)
    }
    ShowCaptureSafeMicroToast("Reset Scene requires an active Bridge or Direct OBS connection.", 2200)
    return false
}

SendRemoteResetStagedScene(cfg, state) {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    if (IsRemoteReadOnlyRole(cfg, state)) {
        ShowCaptureSafeMicroToast("Read-only Tally role cannot reset OBS sources.", 2200)
        return false
    }
    studioOn := state.HasOwnProp("studioModeActive") && state.studioModeActive
    prevSc := state.HasOwnProp("previewScene") ? Trim(String(state.previewScene)) : (state.HasOwnProp("previewSceneName") ? Trim(String(state.previewSceneName)) : "")
    progSc := state.HasOwnProp("activeScene") ? Trim(String(state.activeScene)) : ""
    if (!studioOn || prevSc = "" || StrLower(prevSc) = StrLower(progSc)) {
        ShowCaptureSafeMicroToast("Enable Studio Mode with a different Preview scene to reset staged sources", 2600)
        return false
    }
    if (IsRemoteUsingInternetChannel(cfg, state))
        return _SendRemoteRelayAction(cfg, state, "reset_staged_scene", "1")
    if (IsRemoteUsingBridgeChannel(cfg, state))
        return TrySendWsText(state.obsWs, BuildRemoteBridgeDeckJson(cfg, "reset_staged_scene"))
    if (IsRemoteDirectObsReady(cfg, state)) {
        if (state.HasOwnProp("sceneResetInProgress") && state.sceneResetInProgress)
            return false
        return _StartRecursiveObsSceneReset(cfg, state, prevSc, true, progSc)
    }
    ShowCaptureSafeMicroToast("Reset Staged Scene requires an active Bridge or Direct OBS connection.", 2200)
    return false
}

_ShouldShowRemoteSceneHud(cfg, state) {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    if (!cfg.HasOwnProp("ShowIndicator") || !cfg.ShowIndicator)
        return false
    if (!cfg.HasOwnProp("ShowSceneIndicator") || !cfg.ShowSceneIndicator)
        return false
    if (IsSet(HudSnake) && HudSnake.IsActive)
        return false
    if (ShouldHideForMutedOrAlertMode(cfg, state) || IsCornerTallyDotActive(cfg, state))
        return false
    return true
}

ApplyRemoteSceneAppearance(cfg, state, fromMarqueeTick := false) {
    if (!IsObject(state) || !state.HasOwnProp("SceneGui") || !IsGuiValid(state.SceneGui))
        return false
    sceneTxt := (state.HasOwnProp("activeScene") && Trim(String(state.activeScene)) != "") ? Trim(String(state.activeScene)) : "Scene"
    scPad := Round(UIConstants.SCENE_PAD_X * cfg.IndicatorScale)
    availW := Max(UIConstants.MIN_TEXT_WIDTH, state.sceneW - 2 * scPad)
    fitFontPt := state.HasOwnProp("miniTextSize") ? Float(state.miniTextSize) : 9.0
    minFontPt := Max(6.5, Round(7.5 * cfg.IndicatorScale, 1))
    cacheKey := sceneTxt "|" cfg.IndicatorScale "|" availW "|" fitFontPt
    if (state.HasOwnProp("_sceneMeasureCache") && IsObject(state._sceneMeasureCache) && state._sceneMeasureCache.key == cacheKey) {
        cachedM := state._sceneMeasureCache
        fullW := cachedM.fullW
        fitFontPt := cachedM.fitFontPt
        marqueeFontPt := cachedM.marqueeFontPt
        nameW := cachedM.nameW
        dotChar := cachedM.dotChar
        dotW := cachedM.dotW
    } else {
        fullW := Gdip.MeasureTextWidthFloat(sceneTxt, "Segoe UI", fitFontPt, 1, false)
        while (fullW > Float(availW) && fitFontPt > minFontPt) {
            fitFontPt := Max(minFontPt, Round(fitFontPt - 0.5, 1))
            fullW := Gdip.MeasureTextWidthFloat(sceneTxt, "Segoe UI", fitFontPt, 1, false)
        }
        marqueeFontPt := Max(7.0, Round(8.0 * cfg.IndicatorScale, 1))
        nameW := (fullW > Float(availW)) ? Gdip.MeasureTextWidthFloat(sceneTxt, "Segoe UI", marqueeFontPt, 1, false) : fullW
        dotChar := Chr(0x2022)
        dotW := (fullW > Float(availW)) ? Gdip.MeasureTextWidthFloat(dotChar, "Segoe UI", marqueeFontPt, 1, false) : 0.0
        state._sceneMeasureCache := {
            key: cacheKey,
            fullW: fullW,
            fitFontPt: fitFontPt,
            marqueeFontPt: marqueeFontPt,
            nameW: nameW,
            dotChar: dotChar,
            dotW: dotW
        }
    }

    scTextHex := (IsObject(state.colors) && state.colors.HasOwnProp("sceneText")) ? state.colors.sceneText : "F8FAFC"
    scBgHex := (IsObject(state.colors) && state.colors.HasOwnProp("scene")) ? state.colors.scene : "1E2430"
    scBrd := (IsObject(state.colors) && state.colors.HasOwnProp("sceneBorder")) ? state.colors.sceneBorder : "475569"
    sceneTextArgb := Gdip.HexToArgb(scTextHex)

    if (fullW <= Float(availW)) {
        if (state.HasOwnProp("sceneMarqueeTimerFn") && IsObject(state.sceneMarqueeTimerFn))
            try SetTimer(state.sceneMarqueeTimerFn, 0)
        state.sceneMarqueeMaxOffset := 0.0
        state.sceneMarqueeOffset := 0.0
        labelCfg := {
            text: sceneTxt,
            size: fitFontPt,
            bold: true,
            color: sceneTextArgb,
            x: scPad,
            w: availW,
            align: 1,
            autoFit: true
        }
    } else {
        sepGapPx := 28.0 * Float(cfg.IndicatorScale)
        singleSpan := nameW + sepGapPx
        state.sceneMarqueeFontPt := marqueeFontPt
        state.sceneMarqueeTextW := nameW
        state.sceneMarqueeSepGap := sepGapPx
        state.sceneMarqueeSpan := singleSpan
        state.sceneMarqueeMaxOffset := Max(0.0, nameW - Float(availW))
        if (!fromMarqueeTick) {
            state.sceneMarqueeOffset := 0.0
            state.sceneMarqueePhase := "pause_start"
            state.sceneMarqueeTicks := 0
            state.sceneMarqueeLastTick := 0
            if (_ShouldShowRemoteSceneHud(cfg, state) && state.HasOwnProp("sceneMarqueeTimerFn") && IsObject(state.sceneMarqueeTimerFn))
                try SetTimer(state.sceneMarqueeTimerFn, 25)
        }
        x1 := Float(scPad) - Float(state.sceneMarqueeOffset)
        xDot := x1 + nameW + (sepGapPx - dotW) / 2.0
        x2 := x1 + singleSpan
        labelCfg := {
            size: marqueeFontPt,
            bold: true,
            color: sceneTextArgb,
            align: 0,
            autoFit: false,
            clipX: scPad,
            clipW: availW,
            draws: [
                { text: sceneTxt, x: x1, w: nameW + 8.0 },
                { text: dotChar, x: xDot, w: dotW + 8.0 },
                { text: sceneTxt, x: x2, w: nameW + 8.0 }
            ]
        }
    }
    sceneHold := state.HasOwnProp("sceneHoldProgress") ? Float(state.sceneHoldProgress) : 0.0
    scStage := state.HasOwnProp("sceneHoldStage") ? Integer(state.sceneHoldStage) : 0
    scHoldCol := (scStage == 1) ? 0xFFF59E0B : 0xFF06B6D4
    alpha := GetRemoteEffectiveAlpha(state)
    return Gdip.RenderPill(state.SceneGui.Hwnd, state.sceneSavedX, state.sceneSavedY, state.sceneW, state.sceneH, Gdip.HexToArgb(scBgHex), Gdip.BgrToArgb(scBrd), alpha, GetCornerRadius(cfg, state.sceneH), "", labelCfg, 0.0, 0, sceneHold, scHoldCol)
}

RemoteSceneMarqueeTick(cfg, state) {
    if (!IsObject(state) || !state.HasOwnProp("SceneGui") || !IsGuiValid(state.SceneGui) || !_ShouldShowRemoteSceneHud(cfg, state) || state.sceneMarqueeMaxOffset <= 0) {
        if (IsObject(state) && state.HasOwnProp("sceneMarqueeTimerFn") && IsObject(state.sceneMarqueeTimerFn))
            try SetTimer(state.sceneMarqueeTimerFn, 0)
        return
    }
    if (state.isDraggingHud)
        return
    if (state.sceneMarqueePhase = "pause_start") {
        state.sceneMarqueeTicks += 1
        if (state.sceneMarqueeTicks < 60)
            return
        state.sceneMarqueeTicks := 0
        state.sceneMarqueePhase := "scroll"
        state.sceneMarqueeLastTick := A_TickCount
        return
    }
    nowTick := A_TickCount
    dt := (state.HasOwnProp("sceneMarqueeLastTick") && state.sceneMarqueeLastTick > 0) ? Min(120, Max(1, nowTick - state.sceneMarqueeLastTick)) : 25
    state.sceneMarqueeLastTick := nowTick
    stepPx := (36.0 * Float(cfg.IndicatorScale)) * (dt / 1000.0)
    state.sceneMarqueeOffset += stepPx
    spanPx := (state.HasOwnProp("sceneMarqueeSpan") && state.sceneMarqueeSpan > 0) ? state.sceneMarqueeSpan : (state.sceneMarqueeMaxOffset + 40.0)
    if (state.sceneMarqueeOffset >= spanPx) {
        state.sceneMarqueeOffset := 0.0
        state.sceneMarqueePhase := "pause_start"
        state.sceneMarqueeTicks := 0
        state.sceneMarqueeLastTick := 0
    }
    ApplyRemoteSceneAppearance(cfg, state, true)
}

ShowRemoteSceneSwitcherMenu(cfg, state, showNow := true) {
    scMenu := Menu()
    isRo := IsRemoteReadOnlyRole(cfg, state)
    curSc := (IsObject(state) && state.HasOwnProp("activeScene")) ? state.activeScene : ""
    if (IsObject(state) && state.HasOwnProp("scenes") && IsObject(state.scenes) && state.scenes.Length > 0) {
        for scItem in state.scenes {
            dispSc := StrReplace(scItem, "&", "&&")
            _AddRemoteCheckedMenuItem(scMenu, dispSc, ((s, *) => SendRemoteSwitchScene(cfg, state, s)).Bind(scItem), curSc == scItem)
            if (isRo)
                try scMenu.Disable(dispSc)
        }
    } else {
        scMenu.Add("No OBS scenes loaded yet", (*) => 0)
        scMenu.Disable("No OBS scenes loaded yet")
    }
    scMenu.Add()
    scMenu.Add("Transition (Preview <-> Program)", (*) => SendRemoteTransitionScene(cfg, state))
    scMenu.Add("Reset Active Program Scene", (*) => SendRemoteResetActiveScene(cfg, state))
    if (isRo) {
        try scMenu.Disable("Transition (Preview <-> Program)")
        try scMenu.Disable("Reset Active Program Scene")
    }
    scMenu.Add()
    _AddRemoteCheckedMenuItem(scMenu, "Alert Notifications", (*) => ToggleRemoteAlertNotifications(cfg, state), !cfg.HasOwnProp("EnableAlertNotifications") || cfg.EnableAlertNotifications)
    scMenu.Add("Hide Active Scene Indicator", ToggleRemoteSceneIndicator.Bind(cfg, state))
    if (IsObject(state))
        state._activeRemoteScenePopupMenu := scMenu
    if (showNow && (!IsSet(g_IsTestMode) || !g_IsTestMode))
        scMenu.Show()
}

HideRemoteVersionMismatchBanner(state := "", *) {
    if (!IsObject(state))
        return
    if (state.HasOwnProp("_remoteVersionBannerGui") && IsObject(state._remoteVersionBannerGui)) {
        try state._remoteVersionBannerGui.Destroy()
        state._remoteVersionBannerGui := ""
    }
}

EvaluateRemoteVersionMismatchPrompt(cfg, state, hostVer) {
    if (!IsObject(state))
        return false
    if (!IsRemoteAlertCategoryAllowed(cfg, "version_mismatch")) {
        HideRemoteVersionMismatchBanner(state)
        return false
    }
    cleanHost := Trim(String(hostVer))
    if (cleanHost = "")
        return false
    state.primaryAppVersion := cleanHost
    if (!IsSet(IsAppVersionMismatch) || !IsAppVersionMismatch(cleanHost, UIConstants.APP_VERSION)) {
        HideRemoteVersionMismatchBanner(state)
        return false
    }
    nHost := NormalizeSemVer(cleanHost)
    nLocal := NormalizeSemVer(UIConstants.APP_VERSION)
    pairKey := nHost "|" nLocal
    if (state.HasOwnProp("_dismissedVersionMismatchKey") && state._dismissedVersionMismatchKey = pairKey)
        return false
    if (IsSet(g_IsTestMode) && g_IsTestMode)
        return true
    if (state.HasOwnProp("_shownVersionMismatchKey") && state._shownVersionMismatchKey = pairKey
        && state.HasOwnProp("_remoteVersionBannerGui") && IsObject(state._remoteVersionBannerGui)) {
        if (IsSet(VirtualDesktopHelper))
            try VirtualDesktopHelper.EnsureWindowOnCurrentDesktop(state._remoteVersionBannerGui.Hwnd)
        return true
    }
    HideRemoteVersionMismatchBanner(state)
    state._shownVersionMismatchKey := pairKey
    msgTxt := "Primary v" nHost " <-> Remote v" nLocal " — Update recommended for full compatibility."
    vGui := ""
    try {
        vGui := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000", "PresenterSyncRemoteVersionMismatch")
        if (IsSet(ApplyWindowCaptureAffinity))
            ApplyWindowCaptureAffinity(vGui.Hwnd)
        isDark := IsSet(Theme) ? Theme.IsDarkMode() : true
        vGui._isDark := isDark
        vGui.BackColor := isDark ? "1E293B" : "FFFFFF"
        lay := IsSet(CaptureSafety) ? CaptureSafety.GetStandardBannerLayout() : { cardW: 480, accentW: 4, padX: 16, textW: 450 }
        vGui.MarginX := 14, vGui.MarginY := 10
        accentBar := vGui.Add("Progress", "x0 y0 w" lay.accentW " h96 Background38BDF8 c38BDF8", 100)
        vGui.SetFont("s9 w700", IsSet(Theme) ? Theme.UiFont : "Segoe UI")
        vGui.Add("Text", "x" lay.padX " y8 w" lay.textW " +0x80 c38BDF8", "VERSION MISMATCH")
        vGui.SetFont("s9.5 w400", IsSet(Theme) ? Theme.UiFont : "Segoe UI")
        vGui.Add("Text", "x" lay.padX " y+3 w" lay.textW " +0x80 c" (isDark ? "F8FAFC" : "0F172A"), msgTxt)
        btnUpd := vGui.Add("Button", "x" lay.padX " y+8 w140 h26", "Check for Updates")
        btnUpd.OnEvent("Click", (*) => (
            HideRemoteVersionMismatchBanner(state),
            IsSet(CheckForUpdates) ? CheckForUpdates(UIConstants.APP_VERSION, "", false, "PresenterSync_Remote.exe", cfg) : false
        ))
        btnDis := vGui.Add("Button", "x+8 yp w165 h26", "Dismiss for this session")
        btnDis.OnEvent("Click", (*) => (
            state._dismissedVersionMismatchKey := pairKey,
            HideRemoteVersionMismatchBanner(state)
        ))
        if (IsSet(Theme)) {
            Theme.RegisterControl(vGui, btnUpd, "Button")
            Theme.RegisterControl(vGui, btnDis, "Button")
        }
        if (IsSet(CaptureSafety))
            CaptureSafety.FinalizeBannerCard(vGui, accentBar, lay.cardW)
        else
            vGui.Show("AutoSize NoActivate Hide")
        if (IsSet(ClampPopupToPrimaryMonitorWorkArea)) {
            ClampPopupToPrimaryMonitorWorkArea(vGui.Hwnd, 24, true)
            DllCall("user32\ShowWindow", "Ptr", vGui.Hwnd, "Int", 4)
            DllCall("user32\SetWindowPos", "Ptr", vGui.Hwnd, "Ptr", -1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x0213)
        } else {
            vGui.GetPos(, , &gw, &gh)
            wa := IsSet(GetPrimaryMonitorWorkArea) ? GetPrimaryMonitorWorkArea() : { left: 0, top: 0, right: A_ScreenWidth, bottom: A_ScreenHeight }
            vGui.Show("x" (wa.left + Round(((wa.right - wa.left) - gw) / 2)) " y" (wa.bottom - gh - 24) " NoActivate")
            WinSetAlwaysOnTop(1, "ahk_id " vGui.Hwnd)
        }
        state._remoteVersionBannerGui := vGui
        return true
    } catch {
        if (IsObject(vGui))
            try vGui.Destroy()
        return false
    }
}

GetRemotePreferenceAllowlistSpecs() {
    return [
        { sec: "Appearance", key: "ShowIndicator", prop: "ShowIndicator", kind: "bool" },
        { sec: "Appearance", key: "ShowSceneIndicator", prop: "ShowSceneIndicator", kind: "bool" },
        { sec: "Appearance", key: "ShowFreezeIndicator", prop: "ShowFreezeIndicator", kind: "bool" },
        { sec: "Appearance", key: "GroupSceneWithMicHud", prop: "GroupSceneWithMicHud", kind: "bool" },
        { sec: "Appearance", key: "ShowText", prop: "ShowText", kind: "bool" },
        { sec: "Appearance", key: "MonoIcon", prop: "MonoIcon", kind: "bool" },
        { sec: "Appearance", key: "CornerStyle", prop: "CornerStyle", kind: "str" },
        { sec: "Appearance", key: "SleekCorners", prop: "SleekCorners", kind: "bool" },
        { sec: "Appearance", key: "AggressivePulse", prop: "AggressivePulse", kind: "bool" },
        { sec: "Appearance", key: "EnableAudioCue", prop: "EnableAudioCue", kind: "bool" },
        { sec: "Appearance", key: "EnableMuteToast", prop: "EnableMuteToast", kind: "bool" },
        { sec: "Appearance", key: "EnableVoiceWhileMutedAlert", prop: "EnableVoiceWhileMutedAlert", kind: "bool" },
        { sec: "Appearance", key: "EnableHudClickActions", prop: "EnableHudClickActions", kind: "bool" },
        { sec: "Appearance", key: "EnableMagneticSnap", prop: "EnableMagneticSnap", kind: "bool" },
        { sec: "Appearance", key: "HudClickThrough", prop: "HudClickThrough", kind: "bool" },
        { sec: "Appearance", key: "HudAutoDodge", prop: "HudAutoDodge", kind: "bool" },
        { sec: "Appearance", key: "ExcludeFromCapture", prop: "ExcludeFromCapture", kind: "bool" },
        { sec: "Appearance", key: "OpacityLevel", prop: "OpacityLevel", kind: "int" },
        { sec: "Appearance", key: "IndicatorScale", prop: "IndicatorScale", kind: "float" },
        { sec: "Appearance", key: "ThemeMode", prop: "ThemeMode", kind: "str" },
        { sec: "Appearance", key: "HudColorPreset", prop: "HudColorPreset", kind: "str" },
        { sec: "Appearance", key: "CustomLiveHex", prop: "CustomLiveHex", kind: "str" },
        { sec: "Appearance", key: "CustomMutedHex", prop: "CustomMutedHex", kind: "str" },
        { sec: "Appearance", key: "HudVisibilityMode", prop: "HudVisibilityMode", kind: "str" },
        { sec: "Alerts", key: "EnableAlertNotifications", prop: "EnableAlertNotifications", kind: "bool" },
        { sec: "Alerts", key: "AlertMicMutedVoice", prop: "AlertMicMutedVoice", kind: "bool" },
        { sec: "Alerts", key: "AlertDeadAirMic", prop: "AlertDeadAirMic", kind: "bool" },
        { sec: "Alerts", key: "AlertAudioClipping", prop: "AlertAudioClipping", kind: "bool" },
        { sec: "Alerts", key: "AlertRecReminder", prop: "AlertRecReminder", kind: "bool" },
        { sec: "Alerts", key: "AlertFeedHealth", prop: "AlertFeedHealth", kind: "bool" },
        { sec: "Alerts", key: "AlertVersionMismatch", prop: "AlertVersionMismatch", kind: "bool" },
        { sec: "Alerts", key: "AlertStageNudges", prop: "AlertStageNudges", kind: "bool" },
        { sec: "Alerts", key: "AlertStageTimer", prop: "AlertStageTimer", kind: "bool" },
        { sec: "Pointer", key: "EnableClickerSync", prop: "EnableClickerSync", kind: "bool" },
        { sec: "Pointer", key: "ClickerMuteKey", prop: "ClickerMuteKey", kind: "str" },
        { sec: "Pointer", key: "EnablePushToMute", prop: "EnablePushToMute", kind: "bool" },
        { sec: "Pointer", key: "EnablePushToTalk", prop: "EnablePushToTalk", kind: "bool" },
        { sec: "Pointer", key: "ClickerTransitionKey", prop: "ClickerTransitionKey", kind: "str" },
        { sec: "Settings", key: "ResetSceneHotkey", prop: "ResetSceneHotkey", kind: "str" },
        { sec: "Settings", key: "FreezeFilterHotkey", prop: "FreezeFilterHotkey", kind: "str" },
        { sec: "Settings", key: "SceneResetDelayMs", prop: "SceneResetDelayMs", kind: "int" },
        { sec: "Settings", key: "UpdateChannel", prop: "UpdateChannel", kind: "str" },
        { sec: "Gestures", key: "MicSingleTapAction", prop: "MicSingleTapAction", kind: "str" },
        { sec: "Gestures", key: "MicDoubleTapAction", prop: "MicDoubleTapAction", kind: "str" },
        { sec: "Gestures", key: "MicLongPressAction", prop: "MicLongPressAction", kind: "str" },
        { sec: "Gestures", key: "MicVeryLongPressAction", prop: "MicVeryLongPressAction", kind: "str" },
        { sec: "Gestures", key: "SceneSingleTapAction", prop: "SceneSingleTapAction", kind: "str" },
        { sec: "Gestures", key: "SceneDoubleTapAction", prop: "SceneDoubleTapAction", kind: "str" },
        { sec: "Gestures", key: "SceneLongPressAction", prop: "SceneLongPressAction", kind: "str" },
        { sec: "Gestures", key: "SceneVeryLongPressAction", prop: "SceneVeryLongPressAction", kind: "str" },
        { sec: "Gestures", key: "FreezeSingleTapAction", prop: "FreezeSingleTapAction", kind: "str" },
        { sec: "Gestures", key: "FreezeDoubleTapAction", prop: "FreezeDoubleTapAction", kind: "str" },
        { sec: "Gestures", key: "FreezeLongPressAction", prop: "FreezeLongPressAction", kind: "str" },
        { sec: "Gestures", key: "FreezeVeryLongPressAction", prop: "FreezeVeryLongPressAction", kind: "str" },
        { sec: "Gestures", key: "LongPressDurationMs", prop: "LongPressDurationMs", kind: "int" },
        { sec: "Gestures", key: "VeryLongPressDurationMs", prop: "VeryLongPressDurationMs", kind: "int" }
    ]
}

ExportRemotePreferencesJson(cfg, targetPath) {
    return ExportPreferencesJson(cfg, targetPath, "PresenterSync_Remote", GetRemotePreferenceAllowlistSpecs())
}

ImportRemotePreferencesJson(cfg, state, sourcePath) {
    res := ImportPreferencesJson(cfg, state, sourcePath, "PresenterSync_Remote", GetRemotePreferenceAllowlistSpecs())
    if (res.ok && IsObject(state)) {
        try RefreshRemoteHudAppearance(cfg, state)
        try BuildRemoteTrayMenu(cfg, state)
    }
    return res
}

ToggleRemoteAlertNotifications(cfg, state, newVal := "") {
    if (!IsObject(cfg))
        return false
    nextOn := (newVal = "") ? !(cfg.HasOwnProp("EnableAlertNotifications") ? !!cfg.EnableAlertNotifications : true) : !!newVal
    cfg.EnableAlertNotifications := nextOn
    if (cfg.HasMethod("WriteBool"))
        cfg.WriteBool("Alerts", "EnableAlertNotifications", nextOn)
    if (IsSet(CaptureSafety))
        CaptureSafety.SetAlertsEnabled(nextOn)
    if (!nextOn && IsObject(state)) {
        HideRemoteFreezeBanner(state)
        HideRemoteDeadMicBanner(state)
        HideRemoteVersionMismatchBanner(state)
        if (IsSet(HideStageNudgeBanner))
            HideStageNudgeBanner()
        if (IsSet(HideCaptureSafeMicroToast))
            HideCaptureSafeMicroToast()
    }
    if (IsObject(state) && state.HasOwnProp("rebuildTrayFn") && state.rebuildTrayFn) {
        try state.rebuildTrayFn.Call()
    } else if (IsObject(state)) {
        try BuildRemoteTrayMenu(cfg, state)
    }
    return nextOn
}

ReclampRemoteAlertBannersToPrimary(state) {
    if (!IsObject(state) || !IsSet(ClampPopupToPrimaryMonitorWorkArea))
        return 0
    reclamped := 0
    if (IsSet(ReflowAlertBannerStack))
        reclamped += ReflowAlertBannerStack(state, true)
    if (state.HasOwnProp("_remoteVersionBannerGui") && IsObject(state._remoteVersionBannerGui) && DllCall("user32\IsWindow", "Ptr", state._remoteVersionBannerGui.Hwnd, "Int")) {
        if (ClampPopupToPrimaryMonitorWorkArea(state._remoteVersionBannerGui.Hwnd, 24, true))
            reclamped += 1
    }
    if (IsSet(CaptureSafety) && CaptureSafety.ReclampMicroToastToPrimary())
        reclamped += 1
    return reclamped
}

IsRemoteAlertCategoryAllowed(cfg, category) {
    if (!IsObject(cfg))
        return true
    if (cfg.HasOwnProp("EnableAlertNotifications") && !cfg.EnableAlertNotifications)
        return false
    cat := StrLower(Trim(String(category)))
    switch cat {
        case "mic_muted_voice":
            return (!cfg.HasOwnProp("AlertMicMutedVoice") || cfg.AlertMicMutedVoice) && (!cfg.HasOwnProp("EnableVoiceWhileMutedAlert") || cfg.EnableVoiceWhileMutedAlert)
        case "dead_air_mic":
            return !cfg.HasOwnProp("AlertDeadAirMic") || cfg.AlertDeadAirMic
        case "audio_clipping":
            return !cfg.HasOwnProp("AlertAudioClipping") || cfg.AlertAudioClipping
        case "rec_reminder":
            return !cfg.HasOwnProp("AlertRecReminder") || cfg.AlertRecReminder
        case "stage_timer":
            return !cfg.HasOwnProp("AlertStageTimer") || cfg.AlertStageTimer
        case "feed_health":
            return !cfg.HasOwnProp("AlertFeedHealth") || cfg.AlertFeedHealth
        case "version_mismatch":
            return !cfg.HasOwnProp("AlertVersionMismatch") || cfg.AlertVersionMismatch
        case "stage_nudges":
            return !cfg.HasOwnProp("AlertStageNudges") || cfg.AlertStageNudges
        default:
            return true
    }
}

HideRemoteFreezeBanner(state := "", *) {
    if (!IsObject(state))
        return
    if (state.HasOwnProp("_remoteFreezeBannerGui") && IsObject(state._remoteFreezeBannerGui)) {
        if (IsSet(Theme))
            try Theme.UnregisterWindow(state._remoteFreezeBannerGui)
        try state._remoteFreezeBannerGui.Destroy()
        state._remoteFreezeBannerGui := ""
    }
    if (IsSet(UnregisterAlertBanner))
        try UnregisterAlertBanner("remote_freeze", state, true)
}

ShowRemoteFreezeBanner(cfg, state, alertState, sourceName := "", reason := "") {
    if (!IsObject(state) || !IsRemoteAlertCategoryAllowed(cfg, "feed_health")) {
        HideRemoteFreezeBanner(state)
        return false
    }
    if (IsSet(g_IsTestMode) && g_IsTestMode)
        return true
    fKey := alertState "|" sourceName "|" reason
    if (state.HasOwnProp("_dismissedRemoteFreezeKey") && state._dismissedRemoteFreezeKey = fKey)
        return false
    if (state.HasOwnProp("_remoteFreezeBannerGui") && IsObject(state._remoteFreezeBannerGui)) {
        if (WinExist("ahk_id " state._remoteFreezeBannerGui.Hwnd) && state._remoteFreezeBannerGui.HasOwnProp("_freezeKey") && state._remoteFreezeBannerGui._freezeKey = fKey) {
            if (IsSet(VirtualDesktopHelper))
                try VirtualDesktopHelper.EnsureWindowOnCurrentDesktop(state._remoteFreezeBannerGui.Hwnd)
            try DllCall("user32\SetWindowPos", "Ptr", state._remoteFreezeBannerGui.Hwnd, "Ptr", -1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x0213)
            return true
        }
        HideRemoteFreezeBanner(state)
    }
    isLost := (alertState = "disconnected")
    isCorrupt := (alertState = "corrupted")
    titleText := isLost ? "SIGNAL LOST" : (isCorrupt ? "FEED CORRUPTED" : "FEED FROZEN")
    accHex := isLost ? "EF4444" : (isCorrupt ? "E11D48" : "F59E0B")
    bodyText := (sourceName != "" ? sourceName : "Active Scene") " — " (reason != "" ? StrReplace(reason, "_", " ") : "Source feed interrupted")
    fGui := ""
    try {
        fGui := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000", "PresenterSyncRemoteFreezeBanner")
        if (IsSet(ApplyWindowCaptureAffinity))
            ApplyWindowCaptureAffinity(fGui.Hwnd)
        fGui._freezeKey := fKey
        isDark := IsSet(Theme) ? Theme.IsDarkMode() : true
        fGui._isDark := isDark
        fGui.BackColor := isDark ? "1E293B" : "FFFFFF"
        lay := IsSet(CaptureSafety) ? CaptureSafety.GetStandardBannerLayout() : { cardW: 480, accentW: 4, padX: 16, textW: 450 }
        fGui.MarginX := 14, fGui.MarginY := 10
        accentBar := fGui.Add("Progress", "x0 y0 w" lay.accentW " h96 Background" accHex " c" accHex, 100)
        fGui.SetFont("s9 w700", IsSet(Theme) ? Theme.UiFont : "Segoe UI")
        fGui.Add("Text", "x" lay.padX " y8 w" lay.textW " +0x80 c" accHex, titleText)
        fGui.SetFont("s10 w600", IsSet(Theme) ? Theme.UiFont : "Segoe UI")
        fGui.Add("Text", "x" lay.padX " y+2 w" lay.textW " +0x80 c" (isDark ? "F8FAFC" : "0F172A"), bodyText)
        btnDis := fGui.Add("Button", "x" lay.padX " y+8 w96 h26", "Dismiss")
        btnDis.OnEvent("Click", (*) => (state._dismissedRemoteFreezeKey := fKey, HideRemoteFreezeBanner(state)))
        if (IsSet(Theme))
            Theme.RegisterControl(fGui, btnDis, "Button")
        if (IsSet(CaptureSafety))
            CaptureSafety.FinalizeBannerCard(fGui, accentBar, lay.cardW)
        else
            fGui.Show("AutoSize NoActivate Hide")
        if (IsSet(RegisterAlertBanner))
            RegisterAlertBanner("remote_freeze", fGui.Hwnd, state, 30, true)
        else if (IsSet(ClampPopupToPrimaryMonitorWorkArea))
            ClampPopupToPrimaryMonitorWorkArea(fGui.Hwnd, 84, false)
        else {
            fGui.GetPos(, , &gw, &gh)
            wa := IsSet(GetPrimaryMonitorWorkArea) ? GetPrimaryMonitorWorkArea() : { left: 0, top: 0, right: A_ScreenWidth, bottom: A_ScreenHeight }
            fGui.Show("x" (wa.left + Round(((wa.right - wa.left) - gw) / 2)) " y" (wa.top + 84) " NoActivate")
        }
        DllCall("user32\ShowWindow", "Ptr", fGui.Hwnd, "Int", 4)
        DllCall("user32\SetWindowPos", "Ptr", fGui.Hwnd, "Ptr", -1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x0213)
        if (IsSet(CaptureSafety))
            CaptureSafety.ReclampMicroToastToPrimary()
        state._remoteFreezeBannerGui := fGui
        return true
    } catch {
        if (IsObject(fGui))
            try fGui.Destroy()
        return false
    }
}

HideRemoteDeadMicBanner(state := "", *) {
    if (!IsObject(state))
        return
    if (state.HasOwnProp("_remoteDeadMicBannerGui") && IsObject(state._remoteDeadMicBannerGui)) {
        if (IsSet(Theme))
            try Theme.UnregisterWindow(state._remoteDeadMicBannerGui)
        try state._remoteDeadMicBannerGui.Destroy()
        state._remoteDeadMicBannerGui := ""
    }
    if (IsSet(UnregisterAlertBanner))
        try UnregisterAlertBanner("remote_dead_mic", state, true)
}

ShowRemoteDeadMicBanner(cfg, state) {
    if (!IsObject(state) || !IsRemoteAlertCategoryAllowed(cfg, "dead_air_mic")) {
        HideRemoteDeadMicBanner(state)
        return false
    }
    if (IsSet(g_IsTestMode) && g_IsTestMode)
        return true
    if (state.HasOwnProp("_remoteDeadMicBannerGui") && IsObject(state._remoteDeadMicBannerGui)) {
        if (WinExist("ahk_id " state._remoteDeadMicBannerGui.Hwnd)) {
            if (IsSet(VirtualDesktopHelper))
                try VirtualDesktopHelper.EnsureWindowOnCurrentDesktop(state._remoteDeadMicBannerGui.Hwnd)
            try DllCall("user32\SetWindowPos", "Ptr", state._remoteDeadMicBannerGui.Hwnd, "Ptr", -1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x0213)
            return true
        }
        HideRemoteDeadMicBanner(state)
    }
    bGui := ""
    try {
        bGui := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000", "PresenterSyncRemoteDeadMicBanner")
        if (IsSet(ApplyWindowCaptureAffinity))
            ApplyWindowCaptureAffinity(bGui.Hwnd)
        isDark := IsSet(Theme) ? Theme.IsDarkMode() : true
        bGui._isDark := isDark
        bGui.BackColor := isDark ? "1E293B" : "FFFFFF"
        lay := IsSet(CaptureSafety) ? CaptureSafety.GetStandardBannerLayout() : { cardW: 480, accentW: 4, padX: 16, textW: 450 }
        bGui.MarginX := 14, bGui.MarginY := 10
        accentBar := bGui.Add("Progress", "x0 y0 w" lay.accentW " h96 BackgroundEF4444 cEF4444", 100)
        bGui.SetFont("s9 w700", IsSet(Theme) ? Theme.UiFont : "Segoe UI")
        bGui.Add("Text", "x" lay.padX " y8 w" lay.textW " +0x80 cEF4444", "NO MIC AUDIO SIGNAL")
        bGui.SetFont("s10 w600", IsSet(Theme) ? Theme.UiFont : "Segoe UI")
        bGui.Add("Text", "x" lay.padX " y+2 w" lay.textW " +0x80 c" (isDark ? "F8FAFC" : "0F172A"), "Host mic is unmuted but no audio signal detected — check mic or transmitter")
        btnDis := bGui.Add("Button", "x" lay.padX " y+8 w96 h26", "Dismiss")
        btnDis.OnEvent("Click", (*) => HideRemoteDeadMicBanner(state))
        if (IsSet(Theme))
            Theme.RegisterControl(bGui, btnDis, "Button")
        if (IsSet(CaptureSafety))
            CaptureSafety.FinalizeBannerCard(bGui, accentBar, lay.cardW)
        else
            bGui.Show("AutoSize NoActivate Hide")
        if (IsSet(RegisterAlertBanner))
            RegisterAlertBanner("remote_dead_mic", bGui.Hwnd, state, 40, true)
        else if (IsSet(ClampPopupToPrimaryMonitorWorkArea))
            ClampPopupToPrimaryMonitorWorkArea(bGui.Hwnd, 148, false)
        else {
            bGui.GetPos(, , &gw, &gh)
            wa := IsSet(GetPrimaryMonitorWorkArea) ? GetPrimaryMonitorWorkArea() : { left: 0, top: 0, right: A_ScreenWidth, bottom: A_ScreenHeight }
            bGui.Show("x" (wa.left + Round(((wa.right - wa.left) - gw) / 2)) " y" (wa.top + 148) " NoActivate")
        }
        DllCall("user32\ShowWindow", "Ptr", bGui.Hwnd, "Int", 4)
        DllCall("user32\SetWindowPos", "Ptr", bGui.Hwnd, "Ptr", -1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x0213)
        if (IsSet(CaptureSafety))
            CaptureSafety.ReclampMicroToastToPrimary()
        state._remoteDeadMicBannerGui := bGui
        return true
    } catch {
        if (IsObject(bGui))
            try bGui.Destroy()
        return false
    }
}

EnsureRemoteOverlaysOnCurrentDesktop(cfg, state) {
    if (!IsObject(state) || !IsSet(VirtualDesktopHelper))
        return 0
    migrated := 0
    for _, prop in ["MicGui", "SceneGui", "_remoteFreezeBannerGui", "_remoteDeadMicBannerGui", "_remoteVersionBannerGui"] {
        if (state.HasOwnProp(prop) && IsObject(state.%prop%) && DllCall("user32\IsWindow", "Ptr", state.%prop%.Hwnd, "Int")) {
            if (VirtualDesktopHelper.EnsureWindowOnCurrentDesktop(state.%prop%.Hwnd))
                migrated += 1
        }
    }
    global g_StageNudgeGui
    if (IsSet(g_StageNudgeGui) && IsObject(g_StageNudgeGui) && DllCall("user32\IsWindow", "Ptr", g_StageNudgeGui.Hwnd, "Int")) {
        if (VirtualDesktopHelper.EnsureWindowOnCurrentDesktop(g_StageNudgeGui.Hwnd))
            migrated += 1
    }
    return migrated
}

RemoteZOrderWatchdogTick(cfg, state, forceReassert := false, *) {
    if (!IsObject(state))
        return 0
    EnsureRemoteOverlaysOnCurrentDesktop(cfg, state)
    reasserted := 0
    if (IsSet(CaptureSafety)) {
        for _, prop in ["MicGui", "SceneGui", "_remoteFreezeBannerGui", "_remoteDeadMicBannerGui", "_remoteVersionBannerGui"] {
            if (state.HasOwnProp(prop) && IsObject(state.%prop%) && DllCall("user32\IsWindow", "Ptr", state.%prop%.Hwnd, "Int")) {
                if (CaptureSafety.EnsureTopmostNoActivate(state.%prop%.Hwnd, forceReassert))
                    reasserted += 1
            }
        }
        global g_StageNudgeGui
        if (IsSet(g_StageNudgeGui) && IsObject(g_StageNudgeGui) && DllCall("user32\IsWindow", "Ptr", g_StageNudgeGui.Hwnd, "Int"))
            CaptureSafety.EnsureTopmostNoActivate(g_StageNudgeGui.Hwnd, forceReassert)
    }
    return reasserted
}

; #10 1-Click Remote HUD Pill Recovery — recreates ONLY floating HUD HWNDs without dropping Bridge/Relay/OBS connection
RestartRemoteHudPills(cfg, state, *) {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    Gdip.Startup()
    for _, prop in ["MicGui", "SceneGui"] {
        if (state.HasOwnProp(prop) && IsObject(state.%prop%)) {
            try state.%prop%.Destroy()
            state.%prop% := ""
        }
    }
    state.ComputeDimensions(cfg)
    if (IsSet(CaptureSafety)) {
        clamped := CaptureSafety.ClampRectToMonitors(state.savedX, state.savedY, state.baseWidth, state.baseHeight)
        state.savedX := clamped.x
        state.savedY := clamped.y
        cfg.SavedX := clamped.x
        cfg.SavedY := clamped.y
        scClamped := CaptureSafety.ClampRectToMonitors(state.sceneSavedX, state.sceneSavedY, state.sceneW, state.sceneH)
        state.sceneSavedX := scClamped.x
        state.sceneSavedY := scClamped.y
        cfg.SceneSavedX := scClamped.x
        cfg.SceneSavedY := scClamped.y
    }
    hudTitle := "PresenterSync Remote HUD" (cfg.HasOwnProp("InstanceName") && cfg.InstanceName != "" ? " [" cfg.InstanceName "]" : "")
    excl := cfg.HasOwnProp("ExcludeFromCapture") ? cfg.ExcludeFromCapture : true
    state.MicGui := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000 +E0x80000 -DPIScale", hudTitle)
    ApplyWindowCaptureAffinity(state.MicGui.Hwnd, excl)
    state.SceneGui := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000 +E0x80000 -DPIScale", hudTitle " [Scene]")
    ApplyWindowCaptureAffinity(state.SceneGui.Hwnd, excl)
    RefreshRemoteHudAppearance(cfg, state)
    RemoteZOrderWatchdogTick(cfg, state, true)
    return true
}

SendRemoteTimerCommand(cfg, state, action, durationSec := 0) {
    if (IsRemoteReadOnlyRole(cfg, state)) {
        ShowCaptureSafeMicroToast("Read-only Tally-Only role cannot control timer.", 2200)
        return false
    }
    if (IsRemoteUsingInternetChannel(cfg, state))
        return _SendRemoteRelayAction(cfg, state, action, String(Integer(durationSec)))
    if (IsRemoteUsingBridgeChannel(cfg, state))
        return TrySendWsText(state.obsWs, BuildRemoteBridgeTimerJson(cfg, action, durationSec))
    if (IsRemoteDirectObsReady(cfg, state))
        return ExecuteRemoteLocalTimerCommand(cfg, state, action, durationSec)
    TrayTip("Presenter timer requires a Primary Host Bridge, Direct OBS, or Relay connection.", "PresenterSync Remote", 2)
    return false
}

SendRemoteStageNudge(cfg, state, message) {
    if (IsRemoteReadOnlyRole(cfg, state)) {
        ShowCaptureSafeMicroToast("Read-only Tally-Only role cannot send stage nudges.", 2200)
        return false
    }
    clean := Trim(String(message))
    if (clean = "")
        return false
    if (IsRemoteUsingInternetChannel(cfg, state))
        return _SendRemoteRelayAction(cfg, state, "stage_nudge", StrReplace(StrReplace(GetRemoteDisplayDeviceName(cfg), "|", "/"), ";", ",") ";" StrReplace(StrReplace(clean, "|", "/"), ";", ","))
    if (!IsRemoteUsingBridgeChannel(cfg, state)) {
        TrayTip("Stage nudges require a Primary Host Bridge or Relay connection.", "PresenterSync Remote", 2)
        return false
    }
    return TrySendWsText(state.obsWs, BuildRemoteBridgeNudgeJson(cfg, clean))
}

; --- REMOTE CLICKER MUTE TRANSMISSION ---

RemoveToolTip() {
    HideCaptureSafeMicroToast()
}

DockRemoteHudFlushCorner(cfg, state, corner := "BR") {
    return SnapHudToCorner(cfg, state, corner, 0)
}

GetRemoteHudPixelReadout(cfg, state) {
    return GetHudPixelReadout(cfg, state)
}

IsRemoteTypingFocusActive() {
    try {
        fc := ControlGetFocus("A")
        if (fc) {
            cls := ControlGetClassNN(fc)
            if (RegExMatch(cls, "i)^(Edit|RichEdit|Scintilla|ComboBox|TEdit|TMemo)"))
                return true
        }
    }
    try {
        fgHwnd := DllCall("user32\GetForegroundWindow", "Ptr")
        if (fgHwnd) {
            tid := DllCall("user32\GetWindowThreadProcessId", "Ptr", fgHwnd, "Ptr", 0, "UInt")
            gti := Buffer(72, 0)
            NumPut("UInt", 72, gti, 0)
            if (DllCall("user32\GetGUIThreadInfo", "UInt", tid, "Ptr", gti.Ptr, "Int")) {
                flags := NumGet(gti, 4, "UInt")
                if (flags & 0x1) ; GUI_CARETBLINKING
                    return true
            }
        }
    }
    return false
}

OnRemoteClickerMute(cfg, state, thisHotkeyOrFromHud := "", *) {
    if (!cfg.EnablePointerMute)
        return

    fromHudClick := (thisHotkeyOrFromHud == true)
    if (!fromHudClick && StrLower(Trim(String(cfg.HwMuteHotkey))) = "b" && IsRemoteTypingFocusActive()) {
        try Send("{Blind}b")
        return
    }
    if (IsRemoteReadOnlyRole(cfg, state)) {
        ShowCaptureSafeMicroToast("Read-only Tally-Only role cannot mute/unmute.", 2200)
        return
    }
    static lastTick := 0
    static inHold := false
    if (inHold)
        return
    now := A_TickCount
    if (!fromHudClick && lastTick != 0 && (now - lastTick < 35)) ; 35ms hardware bounce shield; 0ms for HUD clicks
        return
    lastTick := now

    if (!state.obsConnected || !IsObject(state.obsWs)) {
        ShowCaptureSafeMicroToast("PresenterSync Remote: Not connected to OBS host", 2000)
        return
    }

    if (!fromHudClick && cfg.HasOwnProp("EnablePushToTalk") && cfg.EnablePushToTalk) {
        inHold := true
        try {
            ExecutePushToTalkHoldCycle(cfg, state, (m) => DispatchRemoteSetMute(cfg, state, m), cfg.HwMuteHotkey, state.HasOwnProp("keyWaitFn") ? state.keyWaitFn : "")
            lastTick := A_TickCount
        } finally {
            inHold := false
        }
    } else if (DispatchRemoteMuteToggle(cfg, state)) {
        if (!fromHudClick && cfg.HasOwnProp("EnablePushToMute") && cfg.EnablePushToMute) {
            inHold := true
            try {
                if (WaitPushToMuteRelease(cfg, cfg.HwMuteHotkey, state.HasOwnProp("keyWaitFn") ? state.keyWaitFn : "")) {
                    DispatchRemoteMuteToggle(cfg, state)
                    lastTick := A_TickCount
                }
            } finally {
                inHold := false
            }
        }
    }
}

CheckRemotePointerEnable(cfg, ThisHotkey) {
    return cfg.EnablePointerMute && (Theme.OpenWindows.Count == 0 || !Theme.OpenWindows.Has(WinExist("A")))
}

_SetRemoteHotkeyState(hk, enabled, handler := "", hotIfFn := "") {
    clean := Trim(String(hk))
    if (clean = "" || StrLower(clean) = "none")
        return false
    ok := false
    try {
        if (IsObject(hotIfFn))
            HotIf hotIfFn
        if (enabled && IsObject(handler))
            Hotkey clean, handler, "On"
        else
            Hotkey clean, "Off"
        ok := true
    } catch {
        ok := false
    } finally {
        if (IsObject(hotIfFn))
            HotIf
    }
    return ok
}

RegisterRemotePointerHotkey(cfg, state) {
    UnregisterRemotePointerHotkey(cfg, state)
    if (!cfg.EnablePointerMute)
        return
    if (_SetRemoteHotkeyState(cfg.HwMuteHotkey, true, OnRemoteClickerMute.Bind(cfg, state), state.pointerHotIfFn))
        state.activePointerKey := cfg.HwMuteHotkey
}

UnregisterRemotePointerHotkey(cfg, state) {
    keyToClear := (state.activePointerKey != "") ? state.activePointerKey : cfg.HwMuteHotkey
    _SetRemoteHotkeyState(keyToClear, false, "", state.pointerHotIfFn)
    state.activePointerKey := ""
}

ExitRemoteApp(*) {
    ExitApp()
}

RegisterRemoteAppHotkeys(cfg, state) {
    UnregisterRemoteAppHotkeys(cfg, state)
    if (!state.HasOwnProp("remoteDeckHotIfFn") || !IsObject(state.remoteDeckHotIfFn))
        state.remoteDeckHotIfFn := (*) => !HudArcadeBase.IsAnyGameActive() && (Theme.OpenWindows.Count == 0 || !Theme.OpenWindows.Has(WinExist("A")))
    if (_SetRemoteHotkeyState(cfg.PptHotkey, true, ToggleRemotePointerMute.Bind(cfg, state)))
        state.activeToggleMuteHk := cfg.PptHotkey
    if (_SetRemoteHotkeyState(cfg.ExitHotkey, true, ExitRemoteApp))
        state.activeExitHk := cfg.ExitHotkey
    for _, spec in [
        ["RemoteNextSlideKey", "activeRemoteNextSlideHk", "ppt_next", true],
        ["RemotePrevSlideKey", "activeRemotePrevSlideHk", "ppt_prev", true],
        ["RemoteTransitionKey", "activeRemoteTransitionHk", "transition_scene", false]
    ] {
        cfgProp := spec[1], stateProp := spec[2], act := spec[3], useHook := spec[4]
        hkVal := cfg.HasOwnProp(cfgProp) ? Trim(String(cfg.%cfgProp%)) : ""
        if (hkVal != "" && StrLower(hkVal) != "none") {
            regHk := (useHook && SubStr(hkVal, 1, 1) != "$") ? ("$" hkVal) : hkVal
            if (_SetRemoteHotkeyState(regHk, true, ((a, *) => SendRemoteBridgeDeckCommand(cfg, state, a)).Bind(act), state.remoteDeckHotIfFn))
                state.%stateProp% := regHk
        }
    }
    rsVal := cfg.HasOwnProp("ResetSceneHotkey") ? cfg.ResetSceneHotkey : ""
    if (_SetRemoteHotkeyState(rsVal, true, (*) => DispatchRemoteResetSceneHotkey(cfg, state, SendRemoteResetActiveScene), state.remoteDeckHotIfFn))
        state.activeRemoteResetSceneHk := rsVal
}

UnregisterRemoteAppHotkeys(cfg, state) {
    for _, spec in [
        ["PptHotkey", "activeToggleMuteHk", ""],
        ["ExitHotkey", "activeExitHk", ""],
        ["RemoteNextSlideKey", "activeRemoteNextSlideHk", "deck"],
        ["RemotePrevSlideKey", "activeRemotePrevSlideHk", "deck"],
        ["RemoteTransitionKey", "activeRemoteTransitionHk", "deck"],
        ["ResetSceneHotkey", "activeRemoteResetSceneHk", "deck"]
    ] {
        cfgProp := spec[1], stateProp := spec[2], scope := spec[3]
        hkVal := (state.HasOwnProp(stateProp) && state.%stateProp% != "") ? state.%stateProp% : (cfg.HasOwnProp(cfgProp) ? cfg.%cfgProp% : "")
        cond := (scope = "deck" && state.HasOwnProp("remoteDeckHotIfFn") && IsObject(state.remoteDeckHotIfFn)) ? state.remoteDeckHotIfFn : ""
        _SetRemoteHotkeyState(hkVal, false, "", cond)
        state.%stateProp% := ""
    }
}

; --- SINGLE-PILL & GROUPED HUD CREATION & DRAGGING ---

GetRemoteMonitorWorkArea(x, y, w := 0, h := 0) {
    cx := Integer(x) + Round(w / 2)
    cy := Integer(y) + Round(h / 2)
    cnt := MonitorGetCount()
    Loop cnt {
        try {
            MonitorGetWorkArea(A_Index, &wl, &wt, &wr, &wb)
            if (cx >= wl && cx <= wr && cy >= wt && cy <= wb)
                return {left: wl, top: wt, right: wr, bottom: wb}
        }
    }
    bestIdx := 1
    bestDist := 0x7FFFFFFF
    Loop cnt {
        try {
            MonitorGetWorkArea(A_Index, &wl, &wt, &wr, &wb)
            mx := Round((wl + wr) / 2), my := Round((wt + wb) / 2)
            d := Abs(cx - mx) + Abs(cy - my)
            if (d < bestDist) {
                bestDist := d
                bestIdx := A_Index
            }
        }
    }
    try {
        MonitorGetWorkArea(bestIdx, &wl, &wt, &wr, &wb)
        return {left: wl, top: wt, right: wr, bottom: wb}
    }
    return {left: 0, top: 0, right: A_ScreenWidth, bottom: A_ScreenHeight}
}

IsGroupedSceneMode(cfg, state) {
    return IsObject(cfg) && IsObject(state)
        && (!cfg.HasOwnProp("GroupSceneWithMicHud") || cfg.GroupSceneWithMicHud)
        && _ShouldShowRemoteSceneHud(cfg, state)
        && cfg.HasOwnProp("ShowIndicator") && cfg.ShowIndicator
}

LayoutGroupedRemoteHudGeometry(cfg, state, anchorX, anchorY, dragHwnd := 0) {
    micW := state.baseWidth, micH := state.baseHeight
    scW := state.sceneW, scH := state.sceneH, gap := state.hudGap
    mx := Integer(anchorX), my := Integer(anchorY)
    if (dragHwnd && state.HasOwnProp("SceneGui") && IsObject(state.SceneGui) && dragHwnd == state.SceneGui.Hwnd) {
        wasAbove := state.HasOwnProp("_groupedSceneAbove") ? !!state._groupedSceneAbove : true
        mx := mx - Round((micW - scW) / 2)
        my := wasAbove ? (my + scH + gap) : (my - micH - gap)
    }
    wa := GetRemoteMonitorWorkArea(mx, my, micW, micH)
    stackW := Max(micW, scW)
    stackH := micH + gap + scH
    ; Auto-flip Scene Pill below Mic Pill when near top 18% or insufficient headroom above Mic
    topFlipY := wa.top + Round((wa.bottom - wa.top) * 0.18)
    micMinY := wa.top
    micMaxY := Max(wa.top, wa.bottom - micH)
    my := Max(micMinY, Min(my, micMaxY))
    sceneAbove := (my > topFlipY) && ((my - scH - gap) >= wa.top)
    if (sceneAbove) {
        sceneY := my - scH - gap
        topBound := sceneY
        if (topBound < wa.top) {
            my += (wa.top - topBound)
            sceneY := my - scH - gap
        }
    } else {
        sceneY := my + micH + gap
        botBound := sceneY + scH
        if (botBound > wa.bottom) {
            shift := botBound - wa.bottom
            my := Max(wa.top, my - shift)
            sceneY := my + micH + gap
        }
    }
    micXOff := Round((stackW - micW) / 2)
    stackX := mx - micXOff
    stackX := Max(wa.left, Min(stackX, Max(wa.left, wa.right - stackW)))
    micX := stackX + micXOff
    sceneX := micX + Round((micW - scW) / 2)
    return {
        micX: micX, micY: my, micW: micW, micH: micH,
        sceneX: sceneX, sceneY: sceneY, sceneW: scW, sceneH: scH,
        stackX: stackX, stackY: sceneAbove ? sceneY : my,
        stackW: stackW, stackH: stackH,
        sceneAbove: sceneAbove, wa: wa
    }
}

LayoutGroupedRemoteHud(cfg, state, anchorX := "", anchorY := "", dragHwnd := 0) {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    ax := (anchorX = "") ? state.savedX : anchorX
    ay := (anchorY = "") ? state.savedY : anchorY
    gl := LayoutGroupedRemoteHudGeometry(cfg, state, ax, ay, dragHwnd)
    state.savedX := gl.micX
    state.savedY := gl.micY
    state.sceneSavedX := gl.sceneX
    state.sceneSavedY := gl.sceneY
    state._groupedSceneAbove := gl.sceneAbove
    if (IsGuiValid(state.MicGui) && IsGuiValid(state.SceneGui)) {
        hdwp := DllCall("BeginDeferWindowPos", "Int", 2, "Ptr")
        if (hdwp) {
            flags := 0x0015 ; SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE
            hdwp := DllCall("DeferWindowPos", "Ptr", hdwp, "Ptr", state.MicGui.Hwnd, "Ptr", 0, "Int", gl.micX, "Int", gl.micY, "Int", 0, "Int", 0, "UInt", flags, "Ptr")
            if (hdwp)
                hdwp := DllCall("DeferWindowPos", "Ptr", hdwp, "Ptr", state.SceneGui.Hwnd, "Ptr", 0, "Int", gl.sceneX, "Int", gl.sceneY, "Int", 0, "Int", 0, "UInt", flags, "Ptr")
            if (hdwp)
                DllCall("EndDeferWindowPos", "Ptr", hdwp, "Int")
            else {
                try state.MicGui.Move(gl.micX, gl.micY, gl.micW, gl.micH)
                try state.SceneGui.Move(gl.sceneX, gl.sceneY, gl.sceneW, gl.sceneH)
            }
        } else {
            try state.MicGui.Move(gl.micX, gl.micY, gl.micW, gl.micH)
            try state.SceneGui.Move(gl.sceneX, gl.sceneY, gl.sceneW, gl.sceneH)
        }
    }
    return gl
}

InitRemoteHUD(cfg, state) {
    state.ComputeDimensions(cfg)
    state.currentAlpha := GetRemoteEffectiveAlpha(state)

    ; Create standalone layered GDI+ windows for Mic HUD and optional Scene HUD (+E0x08000000 WS_EX_NOACTIVATE)
    hudTitle := "PresenterSync Remote HUD" (cfg.HasOwnProp("InstanceName") && cfg.InstanceName != "" ? " [" cfg.InstanceName "]" : "")
    excl := cfg.HasOwnProp("ExcludeFromCapture") ? cfg.ExcludeFromCapture : true
    state.MicGui := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000 +E0x80000 -DPIScale", hudTitle)
    ApplyWindowCaptureAffinity(state.MicGui.Hwnd, excl)

    state.SceneGui := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000 +E0x80000 -DPIScale", hudTitle " [Scene]")
    ApplyWindowCaptureAffinity(state.SceneGui.Hwnd, excl)

    RefreshRemoteHudAppearance(cfg, state)
    if (!state.HasOwnProp("zOrderWatchdogTimerFn") || !IsObject(state.zOrderWatchdogTimerFn))
        state.zOrderWatchdogTimerFn := RemoteZOrderWatchdogTick.Bind(cfg, state, false)
    if (!IsSet(g_IsTestMode) || !g_IsTestMode)
        try SetTimer(state.zOrderWatchdogTimerFn, 750)

    OnMessage(0x0201, WM_REMOTE_LBUTTONDOWN.Bind(cfg, state))
    OnMessage(0x0203, (wP, lP, m, h) => (IsObject(state.MicGui) && h == state.MicGui.Hwnd) || (IsObject(state.SceneGui) && h == state.SceneGui.Hwnd) ? WM_REMOTE_LBUTTONDOWN(cfg, state, wP, lP, m, h) : 0)
    OnMessage(0x0205, WM_REMOTE_RBUTTONUP.Bind(cfg, state))
    OnMessage(0x0208, (wP, lP, m, h) => (IsObject(state.MicGui) && h == state.MicGui.Hwnd) || (IsObject(state.SceneGui) && h == state.SceneGui.Hwnd) ? ShowRemoteTouchDeckGUI(cfg, state) : 0)
    OnMessage(0x02E0, WM_REMOTE_DPICHANGED.Bind(cfg, state))
    OnMessage(0x007E, OnRemoteDisplayChange.Bind(cfg, state))
    OnMessage(0x0211, OnRemoteMenuLoop.Bind(state, true))
    OnMessage(0x0212, OnRemoteMenuLoop.Bind(state, false))
}

ExecuteRemotePillGestureAction(cfg, state, pillKey, actionName, gestureKind := "") {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    act := String(actionName)
    if (act = "" || act = "Off")
        return false
    if (IsRemoteReadOnlyRole(cfg, state)) {
        ShowCaptureSafeMicroToast("Read-only Tally role cannot control OBS or Mute.", 2000)
        return false
    }
    if (act = "ToggleMute") {
        HandleRemoteHudClick(cfg, state)
        return true
    }
    if (act = "MuteOnly" || act = "UnmuteOnly") {
        if (!cfg.EnablePointerMute) {
            ShowCaptureSafeMicroToast("PresenterSync Remote: Pointer mute control is OFF", 1500)
            return false
        }
        DispatchRemoteSetMute(cfg, state, (act = "MuteOnly"))
        return true
    }
    isRecActive := (state.HasOwnProp("obsRecState") && state.obsRecState != 0) || (state.HasOwnProp("recState") && state.recState != 0)
    if (act = "StartRec")
        return isRecActive ? false : SendRemoteBridgeDeckCommand(cfg, state, "toggle_record")
    if (act = "PauseResumeRec")
        return isRecActive ? SendRemoteBridgeDeckCommand(cfg, state, "pause_record") : false
    if (act = "StopRec")
        return isRecActive ? SendRemoteBridgeDeckCommand(cfg, state, "stop_record") : false
    if (act = "ToggleRec")
        return isRecActive ? SendRemoteBridgeDeckCommand(cfg, state, "pause_record") : SendRemoteBridgeDeckCommand(cfg, state, "toggle_record")
    if (act = "TransitionScene")
        return SendRemoteTransitionScene(cfg, state)
    if (act = "OpenSceneMenu") {
        SetTimer((*) => ShowRemoteSceneSwitcherMenu(cfg, state), -1)
        return true
    }
    if (act = "ResetActiveScene")
        return SendRemoteResetActiveScene(cfg, state)
    if (act = "ResetStagedScene")
        return SendRemoteResetStagedScene(cfg, state)
    return false
}

WM_REMOTE_LBUTTONDOWN(cfg, state, wParam, lParam, msg, hwnd) {
    isMic := (IsObject(state.MicGui) && hwnd == state.MicGui.Hwnd)
    isScene := (IsObject(state.SceneGui) && hwnd == state.SceneGui.Hwnd)
    if (!isMic && !isScene)
        return

    NotifyRemoteActivity(cfg, state)
    prevX := isScene ? state.sceneSavedX : state.savedX
    prevY := isScene ? state.sceneSavedY : state.savedY
    pillW := isScene ? state.sceneW : state.baseWidth
    pillH := isScene ? state.sceneH : state.baseHeight
    prevMouseMode := A_CoordModeMouse
    CoordMode("Mouse", "Screen")
    MouseGetPos(&startMX, &startMY)
    downTick := A_TickCount

    dragInitiated := false
    if (!cfg.HasOwnProp("EnableHudClickActions") || cfg.EnableHudClickActions) {
        if (isScene) {
            scMap := ResolvePillGestureMapping(cfg, "scene", "remote")
            startProgSc := state.HasOwnProp("activeScene") ? state.activeScene : ""
            startPrevSc := state.HasOwnProp("previewScene") ? state.previewScene : ""
            UpdateRemoteSceneHold(p, stg := 0) {
                curH := state.HasOwnProp("sceneHoldProgress") ? Float(state.sceneHoldProgress) : 0.0
                curS := state.HasOwnProp("sceneHoldStage") ? state.sceneHoldStage : 0
                if (p != curH || stg != curS) {
                    state.sceneHoldProgress := p
                    state.sceneHoldStage := stg
                    ApplyRemoteSceneAppearance(cfg, state, true)
                }
            }
            scRemCancelFn := () => ((state.HasOwnProp("activeScene") && state.activeScene != startProgSc) || (state.HasOwnProp("previewScene") && state.previewScene != startPrevSc))
            scRes := WaitTwoStagePillGesture(startMX, startMY, downTick, scMap, UpdateRemoteSceneHold, UIConstants.GESTURE_LONG_PRESS_MS, UIConstants.GESTURE_VERY_LONG_PRESS_MS, 320, 4, scRemCancelFn)
            if (scRes.verdict = "long" || scRes.verdict = "very_long") {
                CoordMode("Mouse", prevMouseMode)
                act := (scRes.verdict = "very_long") ? scMap.veryLong : scMap.long
                ExecuteRemotePillGestureAction(cfg, state, "scene", act, scRes.verdict)
                return
            }
            if (scRes.verdict = "tap") {
                CoordMode("Mouse", prevMouseMode)
                DispatchPillTapWithDoubleTap(state, "scene", scMap.single, scMap.double, (a, gk) => ExecuteRemotePillGestureAction(cfg, state, "scene", a, gk))
                return
            }
            if (scRes.verdict = "cancel" || (cfg.HasOwnProp("LockHudPosition") && cfg.LockHudPosition)) {
                CoordMode("Mouse", prevMouseMode)
                return
            }
            dragInitiated := true
        } else {
            micMap := ResolvePillGestureMapping(cfg, "mic", "remote")
            UpdateRemoteMicHold(p, stg := 0) {
                curS := state.HasOwnProp("micHoldStage") ? state.micHoldStage : 0
                if (p != state.micHoldProgress || stg != curS) {
                    state.micHoldProgress := p
                    state.micHoldStage := stg
                    ApplyMicAppearance(cfg, state)
                }
            }
            micRes := WaitTwoStagePillGesture(startMX, startMY, downTick, micMap, UpdateRemoteMicHold, UIConstants.GESTURE_LONG_PRESS_MS, UIConstants.GESTURE_VERY_LONG_PRESS_MS)
            if (micRes.verdict = "long" || micRes.verdict = "very_long") {
                CoordMode("Mouse", prevMouseMode)
                act := (micRes.verdict = "very_long") ? micMap.veryLong : micMap.long
                ExecuteRemotePillGestureAction(cfg, state, "mic", act, micRes.verdict)
                return
            }
            if (micRes.verdict = "tap") {
                CoordMode("Mouse", prevMouseMode)
                DispatchPillTapWithDoubleTap(state, "mic", micMap.single, micMap.double, (a, gk) => ExecuteRemotePillGestureAction(cfg, state, "mic", a, gk))
                return
            }
            if (micRes.verdict = "cancel" || (cfg.HasOwnProp("LockHudPosition") && cfg.LockHudPosition)) {
                CoordMode("Mouse", prevMouseMode)
                return
            }
            dragInitiated := true
        }
    }

    if (cfg.HasOwnProp("LockHudPosition") && cfg.LockHudPosition) {
        KeyWait "LButton"
        MouseGetPos(&endMX, &endMY)
        CoordMode("Mouse", prevMouseMode)
        isShortClick := (Abs(endMX - startMX) <= 6 && Abs(endMY - startMY) <= 6 && (A_TickCount - downTick) < 400)
        if (isShortClick) {
            if (isScene) {
                if (!cfg.HasOwnProp("EnableHudClickActions") || cfg.EnableHudClickActions) {
                    scMap := ResolvePillGestureMapping(cfg, "scene", "remote")
                    DispatchPillTapWithDoubleTap(state, "scene", scMap.single, scMap.double, (a, gk) => ExecuteRemotePillGestureAction(cfg, state, "scene", a, gk))
                }
            } else if (!cfg.HasOwnProp("EnableHudClickActions") || cfg.EnableHudClickActions) {
                micMap := ResolvePillGestureMapping(cfg, "mic", "remote")
                DispatchPillTapWithDoubleTap(state, "mic", micMap.single, micMap.double, (a, gk) => ExecuteRemotePillGestureAction(cfg, state, "mic", a, gk))
            }
        }
        return
    }

    state.animSeq += 1
    SetTimer state.breathTimerFn, 0
    state.isDraggingHud := true
    groupedDrag := IsGroupedSceneMode(cfg, state) && IsGuiValid(state.MicGui) && IsGuiValid(state.SceneGui)
    if (groupedDrag) {
        CoordMode("Mouse", "Screen")
        prevLX := startMX, prevLY := startMY
        WinGetPos(&winInitX, &winInitY,,, "ahk_id " hwnd)
        dragOffX := startMX - winInitX
        dragOffY := startMY - winInitY
        while GetKeyState("LButton", "P") {
            MouseGetPos(&curMX, &curMY)
            if (curMX != prevLX || curMY != prevLY) {
                prevLX := curMX, prevLY := curMY
                LayoutGroupedRemoteHud(cfg, state, curMX - dragOffX, curMY - dragOffY, hwnd)
            }
            Sleep(12)
        }
    } else {
        PostMessage(0xA1, 2,,, "ahk_id " hwnd) ; Native Windows drag (HTCAPTION)
        KeyWait "LButton"
    }
    state.isDraggingHud := false

    MouseGetPos(&endMX, &endMY)
    CoordMode("Mouse", prevMouseMode)
    isShortClick := (Abs(endMX - startMX) <= 3 && Abs(endMY - startMY) <= 3 && (A_TickCount - downTick) < 400)

    if (isShortClick) {
        if (groupedDrag) {
            state.savedX := isScene ? state.savedX : prevX
            state.savedY := isScene ? state.savedY : prevY
            LayoutGroupedRemoteHud(cfg, state, state.savedX, state.savedY)
        } else if (isScene) {
            state.sceneSavedX := prevX
            state.sceneSavedY := prevY
            state.SceneGui.Move(prevX, prevY, pillW, pillH)
        } else {
            state.savedX := prevX
            state.savedY := prevY
            state.MicGui.Move(prevX, prevY, pillW, pillH)
        }
    } else if (groupedDrag) {
        gl := LayoutGroupedRemoteHudGeometry(cfg, state, state.savedX, state.savedY)
        if (!cfg.HasOwnProp("EnableMagneticSnap") || cfg.EnableMagneticSnap) {
            snap := ComputeMagneticSnap(gl.stackX, gl.stackY, gl.stackW, gl.stackH, 0, UIConstants.SNAP_THRESHOLD_PX, GetCandidateSnapWindowRects(state))
            micOffX := Round((gl.stackW - state.baseWidth) / 2)
            snappedMicX := snap.x + micOffX
            snappedMicY := gl.sceneAbove ? (snap.y + state.sceneH + state.hudGap) : snap.y
            LayoutGroupedRemoteHud(cfg, state, snappedMicX, snappedMicY)
        } else {
            LayoutGroupedRemoteHud(cfg, state, gl.micX, gl.micY)
        }
        cfg.savedX := state.savedX, cfg.savedY := state.savedY
        cfg.sceneSavedX := state.sceneSavedX, cfg.sceneSavedY := state.sceneSavedY
        cfg.Write("Position", "X", state.savedX)
        cfg.Write("Position", "Y", state.savedY)
        cfg.Write("ScenePosition", "X", state.sceneSavedX)
        cfg.Write("ScenePosition", "Y", state.sceneSavedY)
        vLeft := SysGet(76), vTop := SysGet(77)
        vRight := vLeft + SysGet(78), vBottom := vTop + SysGet(79)
        ratio := ComputePositionRatio(state.savedX, state.savedY, vLeft, vTop, vRight, vBottom)
        cfg.savedXRatio := ratio.xRatio, cfg.savedYRatio := ratio.yRatio
        cfg.Write("Position", "XRatio", ratio.xRatio)
        cfg.Write("Position", "YRatio", ratio.yRatio)
        sRatio := ComputePositionRatio(state.sceneSavedX, state.sceneSavedY, vLeft, vTop, vRight, vBottom)
        cfg.sceneSavedXRatio := sRatio.xRatio, cfg.sceneSavedYRatio := sRatio.yRatio
        cfg.Write("ScenePosition", "XRatio", sRatio.xRatio)
        cfg.Write("ScenePosition", "YRatio", sRatio.yRatio)
    } else {
        WinGetPos(&X, &Y,,, "ahk_id " hwnd)
        if (!cfg.HasOwnProp("EnableMagneticSnap") || cfg.EnableMagneticSnap) {
            snap := ComputeMagneticSnap(X, Y, pillW, pillH, 0, UIConstants.SNAP_THRESHOLD_PX, GetCandidateSnapWindowRects(state))
            X := snap.x, Y := snap.y
        }
        if (isScene) {
            state.sceneSavedX := X
            state.sceneSavedY := Y
            state.SceneGui.Move(X, Y, pillW, pillH)
            if (X != prevX || Y != prevY) {
                cfg.sceneSavedX := X
                cfg.sceneSavedY := Y
                cfg.Write("ScenePosition", "X", X)
                cfg.Write("ScenePosition", "Y", Y)
                vLeft := SysGet(76), vTop := SysGet(77)
                vRight := vLeft + SysGet(78), vBottom := vTop + SysGet(79)
                sRatio := ComputePositionRatio(X, Y, vLeft, vTop, vRight, vBottom)
                cfg.sceneSavedXRatio := sRatio.xRatio
                cfg.sceneSavedYRatio := sRatio.yRatio
                cfg.Write("ScenePosition", "XRatio", sRatio.xRatio)
                cfg.Write("ScenePosition", "YRatio", sRatio.yRatio)
            }
        } else {
            state.savedX := X
            state.savedY := Y
            state.MicGui.Move(X, Y, pillW, pillH)
            if (X != prevX || Y != prevY) {
                cfg.savedX := X
                cfg.savedY := Y
                cfg.Write("Position", "X", X)
                cfg.Write("Position", "Y", Y)
                vLeft := SysGet(76), vTop := SysGet(77)
                vRight := vLeft + SysGet(78), vBottom := vTop + SysGet(79)
                ratio := ComputePositionRatio(X, Y, vLeft, vTop, vRight, vBottom)
                cfg.savedXRatio := ratio.xRatio
                cfg.savedYRatio := ratio.yRatio
                cfg.Write("Position", "XRatio", ratio.xRatio)
                cfg.Write("Position", "YRatio", ratio.yRatio)
            }
        }
    }
    state.currentAlpha := GetRemoteEffectiveAlpha(state)
    if (groupedDrag) {
        ApplyMicAppearance(cfg, state)
        ApplyRemoteSceneAppearance(cfg, state)
    } else if (isScene)
        ApplyRemoteSceneAppearance(cfg, state)
    else
        ApplyMicAppearance(cfg, state)
    ApplyHudClickThroughStyle(cfg, state)
    if (cfg.ShowIndicator && !ShouldHideForMutedOrAlertMode(cfg, state) && state.obsConnected && state.isMuted)
        SetTimer state.breathTimerFn, (cfg.AggressivePulse ? UIConstants.PULSE_INTERVAL_AGGRESSIVE : UIConstants.PULSE_INTERVAL_NORMAL)

    if (isShortClick && !dragInitiated) {
        if (isScene) {
            if (!cfg.HasOwnProp("EnableHudClickActions") || cfg.EnableHudClickActions)
                SendRemoteTransitionScene(cfg, state)
        } else
            HandleRemoteHudClick(cfg, state)
    }
}

HandleRemoteHudClick(cfg, state) {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    if (cfg.HasOwnProp("EnableHudClickActions") && !cfg.EnableHudClickActions)
        return false
    if (!cfg.EnablePointerMute) {
        ShowCaptureSafeMicroToast("PresenterSync Remote: Pointer mute control is OFF", 1500)
        return false
    }
    OnRemoteClickerMute(cfg, state, true)
    return true
}

WM_REMOTE_RBUTTONUP(cfg, state, wParam, lParam, msg, hwnd) {
    if (IsObject(state.SceneGui) && hwnd == state.SceneGui.Hwnd) {
        NotifyRemoteActivity(cfg, state)
        SetTimer((*) => ShowRemoteSceneSwitcherMenu(cfg, state), -1)
        return
    }
    if (IsObject(state.MicGui) && hwnd == state.MicGui.Hwnd) {
        NotifyRemoteActivity(cfg, state)
        SetTimer((*) => A_TrayMenu.Show(), -1)
    }
}

OnRemoteMenuLoop(state, isEnter, wParam, lParam, msg, hwnd) {
    if (!IsObject(state))
        return
    if (isEnter) {
        state._trayMenuOpen := true
        state._trayMenuCloseUntil := 0
    } else {
        state._trayMenuOpen := false
        state._trayMenuCloseUntil := A_TickCount + 300
        if (state.HasOwnProp("_pendingTrayRebuild") && state._pendingTrayRebuild) {
            state._pendingTrayRebuild := false
            if (IsObject(state.rebuildTrayFn))
                SetTimer state.rebuildTrayFn, -350
        }
    }
}

WM_REMOTE_DPICHANGED(cfg, state, wParam, lParam, msg, hwnd) {
    isMic := (IsObject(state.MicGui) && hwnd == state.MicGui.Hwnd)
    isScene := (IsObject(state.SceneGui) && hwnd == state.SceneGui.Hwnd)
    if (!isMic && !isScene)
        return
    newLeft := NumGet(lParam, 0, "Int")
    newTop := NumGet(lParam, 4, "Int")
    excl := cfg.HasOwnProp("ExcludeFromCapture") ? cfg.ExcludeFromCapture : true
    if (IsGroupedSceneMode(cfg, state)) {
        LayoutGroupedRemoteHud(cfg, state, newLeft, newTop, hwnd)
        ApplyMicAppearance(cfg, state)
        ApplyRemoteSceneAppearance(cfg, state)
        if (IsGuiValid(state.MicGui))
            ApplyWindowCaptureAffinity(state.MicGui.Hwnd, excl)
        if (IsGuiValid(state.SceneGui))
            ApplyWindowCaptureAffinity(state.SceneGui.Hwnd, excl)
        return
    }
    if (isScene) {
        state.sceneSavedX := newLeft
        state.sceneSavedY := newTop
        state.SceneGui.Move(newLeft, newTop, state.sceneW, state.sceneH)
        ApplyRemoteSceneAppearance(cfg, state)
        ApplyWindowCaptureAffinity(state.SceneGui.Hwnd, excl)
    } else {
        state.savedX := newLeft
        state.savedY := newTop
        state.MicGui.Move(newLeft, newTop, state.baseWidth, state.baseHeight)
        ApplyMicAppearance(cfg, state)
        ApplyWindowCaptureAffinity(state.MicGui.Hwnd, excl)
    }
}

RefreshRemoteHudAppearance(cfg, state) {
    state.animSeq += 1
    state.baseAlpha := cfg.OpacityLevel
    state.breathDir := cfg.AggressivePulse ? -UIConstants.PULSE_STEP_AGGRESSIVE : -UIConstants.PULSE_STEP_NORMAL
    state.ComputeDimensions(cfg)
    state.currentAlpha := GetRemoteEffectiveAlpha(state)

    hideMutedAlert := ShouldHideForMutedOrAlertMode(cfg, state)
    tallyDotMode := IsCornerTallyDotActive(cfg, state)
    showMic := cfg.ShowIndicator && !hideMutedAlert
    if (showMic && IsObject(state.MicGui)) {
        ApplyMicAppearance(cfg, state)
        if (tallyDotMode) {
            dotSz := Max(16, Round(20 * cfg.IndicatorScale))
            state.MicGui.Move(state.savedX, state.savedY, dotSz, dotSz)
            state.MicGui.Show(Format("NoActivate x{} y{} w{} h{}", state.savedX, state.savedY, dotSz, dotSz))
        } else {
            state.MicGui.Move(state.savedX, state.savedY, state.baseWidth, state.baseHeight)
            state.MicGui.Show(Format("NoActivate x{} y{} w{} h{}", state.savedX, state.savedY, state.baseWidth, state.baseHeight))
        }
        SyncRemoteBreathTimer(cfg, state)
    } else {
        if (IsObject(state.MicGui))
            state.MicGui.Hide()
        SetTimer state.breathTimerFn, 0
    }

    if (IsObject(state.SceneGui)) {
        if (_ShouldShowRemoteSceneHud(cfg, state)) {
            ApplyRemoteSceneAppearance(cfg, state)
            state.SceneGui.Move(state.sceneSavedX, state.sceneSavedY, state.sceneW, state.sceneH)
            state.SceneGui.Show(Format("NoActivate x{} y{} w{} h{}", state.sceneSavedX, state.sceneSavedY, state.sceneW, state.sceneH))
        } else {
            if (state.HasOwnProp("sceneMarqueeTimerFn") && IsObject(state.sceneMarqueeTimerFn))
                try SetTimer(state.sceneMarqueeTimerFn, 0)
            state.SceneGui.Hide()
        }
    }

    ApplyHudClickThroughStyle(cfg, state)
    excl := cfg.HasOwnProp("ExcludeFromCapture") ? !!cfg.ExcludeFromCapture : true
    if (IsSet(CaptureSafety)) {
        CaptureSafety.SyncGlobalCaptureExclusion(excl, state, cfg)
    } else {
        if (IsObject(state.MicGui))
            ApplyWindowCaptureAffinity(state.MicGui.Hwnd, excl)
        if (IsObject(state.SceneGui))
            ApplyWindowCaptureAffinity(state.SceneGui.Hwnd, excl)
        if (state.HasOwnProp("quickDeckGui") && IsObject(state.quickDeckGui)) {
            try if (WinExist("ahk_id " state.quickDeckGui.Hwnd))
                ApplyWindowCaptureAffinity(state.quickDeckGui.Hwnd, excl)
        }
    }
    UpdateAutoDodgeTimer(cfg, state)
    UpdateRemoteIdleDimTimer(cfg, state)
    UpdateRemoteTouchDeckUI(cfg, state)
}

UpdateRemoteTouchDeckUI(cfg, state) {
    if (!IsObject(state) || !state.HasOwnProp("quickDeckGui") || !IsObject(state.quickDeckGui))
        return
    try {
        if (!WinExist("ahk_id " state.quickDeckGui.Hwnd))
            return
    } catch {
        return
    }
    ctrls := state.quickDeckCtrls
    if (!IsObject(ctrls))
        return

    modeLbl := GetRemoteConnectionModeLabel(state)
    activeRole := (state.HasOwnProp("remoteRole") && state.remoteRole != "") ? state.remoteRole : ""
    usingBr := state.HasOwnProp("usingBridge") && !!state.usingBridge
    roleBadge := (usingBr && activeRole != "") ? ("  [" activeRole "]") : ""
    scName := (state.HasOwnProp("activeScene") && state.activeScene != "") ? state.activeScene : "Scene"
    recSrcPrefix := (state.HasOwnProp("recSourceTag") && state.recSourceTag != "" && state.recState != 0) ? (StrUpper(state.recSourceTag) " ") : ""
    recBadge := (state.recState == 1) ? (recSrcPrefix "REC " FormatElapsedShort(state.recSeconds)) : ((state.recState == 2) ? (recSrcPrefix "PAUSED " FormatElapsedShort(state.recSeconds)) : "REC OFF")
    chatCnt := (state.HasOwnProp("unreadChatCount") && IsInteger(state.unreadChatCount)) ? Max(0, Integer(state.unreadChatCount)) : 0
    if (chatCnt > 0)
        recBadge .= " | CHAT: " chatCnt
    if (state.HasOwnProp("streamDropWarn") && state.streamDropWarn)
        recBadge .= " | STREAM WARN"
    ctrls.lblHeader.Value := modeLbl roleBadge "  |  Scene: " scName "  |  " recBadge

    ctrls.btnMute.Text := state.isMuted ? "UNMUTE MIC (Currently MUTED)" : "MUTE MIC (Currently LIVE)"

    sIdx := state.HasOwnProp("slideIndex") ? Integer(state.slideIndex) : 0
    sTot := state.HasOwnProp("slideTotal") ? Integer(state.slideTotal) : 0
    sTitle := (state.HasOwnProp("slideTitle") && state.slideTitle != "") ? (" - " state.slideTitle) : ""
    ctrls.lblSlide.Value := (sIdx > 0) ? ("Slide " sIdx (sTot > 0 ? (" / " sTot) : "") sTitle) : "Slide: (No active slideshow)"

    tState := state.HasOwnProp("timerState") ? state.timerState : "stopped"
    tRem := state.HasOwnProp("timerRemainingSec") ? Integer(state.timerRemainingSec) : 600
    ctrls.lblTimer.Value := "Timer: " FormatCountdownClock(tRem) " (" tState ")"
    ctrls.btnTimerPause.Text := (tState = "paused") ? "Resume" : "Pause"
    ctrls.btnStandby.Text := (state.HasOwnProp("isStandby") && state.isStandby) ? "Exit BRB" : "Standby (BRB)"

    isTallyOnly := (usingBr && activeRole = "Tally-Only")
    canDirector := (!usingBr || activeRole = "" || activeRole = "Director")
    ctrls.btnMute.Enabled := !isTallyOnly
    ctrls.btnTimerPause.Enabled := !isTallyOnly
    ctrls.btnStandby.Enabled := (!isTallyOnly && canDirector)
    for _, cname in ["btnTrans", "btnResetScene", "btnPrevSlide", "btnNextSlide", "btnStartSlide", "btnT5", "btnT10", "btnT15", "btnTimerReset", "edNudge", "btnSendNudge"] {
        if (ctrls.HasOwnProp(cname) && IsObject(ctrls.%cname%))
            ctrls.%cname%.Enabled := !isTallyOnly
    }
    if (ctrls.HasOwnProp("nudgeBtns") && IsObject(ctrls.nudgeBtns)) {
        for _, nb in ctrls.nudgeBtns
            nb.Enabled := !isTallyOnly
    }

    Loop 6 {
        btn := ctrls.sceneBtns[A_Index]
        if (IsObject(state.scenes) && A_Index <= state.scenes.Length) {
            sn := String(state.scenes[A_Index])
            btn.Text := (sn == scName) ? ("[*] " sn) : sn
            btn.Visible := true
            btn.Enabled := !isTallyOnly
        } else {
            btn.Visible := false
            btn.Enabled := false
        }
    }
}

CreateThemedRemoteDialog(winKey, title, marginX := 18, marginY := 16, suspendHotkeys := false) {
    existing := Theme.FocusExistingWindow(winKey)
    if (IsObject(existing))
        return { existing: existing, gui: "" }
    if (suspendHotkeys)
        Theme.AcquireSuspend()
    g := Gui("+AlwaysOnTop -MinimizeBox -MaximizeBox", title)
    g._closed := false
    if (marginX >= 0)
        g.MarginX := marginX
    if (marginY >= 0)
        g.MarginY := marginY
    Theme.ApplyToWindow(g)
    Theme.NamedWindows[winKey] := g
    return { existing: "", gui: g }
}

AddThemedCtrl(guiObj, ctrlType, opts, textOrItems := "", themeType := "", variant := "") {
    ctrl := (textOrItems != "" || IsObject(textOrItems))
        ? guiObj.Add(ctrlType, opts, textOrItems)
        : guiObj.Add(ctrlType, opts)
    tType := (themeType != "") ? themeType : ctrlType
    if (variant != "")
        Theme.RegisterControl(guiObj, ctrl, tType, variant)
    else
        Theme.RegisterControl(guiObj, ctrl, tType)
    return ctrl
}

BindRemoteDialogClose(guiObj, winKey, releaseSuspend := false, extraCleanupFn := "", cancelBtn := "") {
    CloseFn(*) {
        if (guiObj.HasOwnProp("_closed") && guiObj._closed)
            return
        guiObj._closed := true
        if (IsObject(extraCleanupFn))
            try extraCleanupFn.Call()
        Theme.UnregisterWindow(guiObj, winKey)
        if (releaseSuspend)
            Theme.ReleaseSuspend()
        guiObj.Destroy()
        global AppConfig, AppState
        if (IsSet(AppConfig) && IsSet(AppState) && IsObject(AppState))
            SetTimer((*) => RemoteZOrderWatchdogTick(AppConfig, AppState, true), -60)
    }
    if (IsObject(cancelBtn))
        cancelBtn.OnEvent("Click", CloseFn)
    guiObj.OnEvent("Close", CloseFn)
    guiObj.OnEvent("Escape", CloseFn)
    return CloseFn
}

ShowRemoteTouchDeckGUI(cfg, state, *) {
    winKey := "PresenterSync Remote Quick Deck"
    dlgRes := CreateThemedRemoteDialog(winKey, winKey, 14, 12, false)
    if (IsObject(dlgRes.existing)) {
        UpdateRemoteTouchDeckUI(cfg, state)
        return dlgRes.existing
    }
    deckGui := dlgRes.gui
    try WinSetExStyle("+0x08000000", "ahk_id " deckGui.Hwnd) ; WS_EX_NOACTIVATE (focus-free Quick Deck 2.0)
    ApplyWindowCaptureAffinity(deckGui.Hwnd, (IsObject(cfg) && cfg.HasOwnProp("ExcludeFromCapture")) ? cfg.ExcludeFromCapture : true)

    deckGui.SetFont("s10 w700", Theme.UiFont)
    lblHeader := AddThemedCtrl(deckGui, "Text", "x14 y14 w592 h26", "Connecting...")

    deckGui.SetFont("s11 w700", Theme.UiFont)
    btnMute := AddThemedCtrl(deckGui, "Button", "x14 y50 w290 h52", "MUTE / UNMUTE", "Button", "accent")
    btnTrans := AddThemedCtrl(deckGui, "Button", "x316 y50 w290 h52", "OBS TRANSITION (Preview <-> Program)")
    btnMute.OnEvent("Click", (*) => (OnRemoteClickerMute(cfg, state, true), UpdateRemoteTouchDeckUI(cfg, state)))
    btnTrans.OnEvent("Click", (*) => SendRemoteBridgeDeckCommand(cfg, state, "transition_scene"))

    deckGui.SetFont("s9 w600", Theme.UiFont)
    lblSlide := AddThemedCtrl(deckGui, "Text", "x14 y114 w592 h22", "Slide: (No active slideshow)", "Text", "muted")

    btnPrevSlide := AddThemedCtrl(deckGui, "Button", "x14 y142 w190 h42", "Prev Slide")
    btnNextSlide := AddThemedCtrl(deckGui, "Button", "x215 y142 w190 h42", "Next Slide")
    btnStartSlide := AddThemedCtrl(deckGui, "Button", "x416 y142 w190 h42", "Start Slideshow (F5)")
    btnPrevSlide.OnEvent("Click", (*) => SendRemoteBridgeDeckCommand(cfg, state, "ppt_prev"))
    btnNextSlide.OnEvent("Click", (*) => SendRemoteBridgeDeckCommand(cfg, state, "ppt_next"))
    btnStartSlide.OnEvent("Click", (*) => SendRemoteBridgeDeckCommand(cfg, state, "slide_start"))

    AddThemedCtrl(deckGui, "Text", "x14 y198 w592 h20", "Scene Switcher:")

    sceneBtns := []
    Loop 6 {
        idx := A_Index
        bx := 14 + (idx - 1) * 100
        sBtn := AddThemedCtrl(deckGui, "Button", "x" bx " y222 w94 h42 Hidden", "Scene " idx)
        sBtn.OnEvent("Click", ((i, *) => (
            (IsObject(state.scenes) && i <= state.scenes.Length) ? SendRemoteSwitchScene(cfg, state, state.scenes[i]) : 0
        )).Bind(idx))
        sceneBtns.Push(sBtn)
    }

    lblTimer := AddThemedCtrl(deckGui, "Text", "x14 y278 w592 h22", "Timer: 10:00 (stopped)")

    btnStandby := AddThemedCtrl(deckGui, "Button", "x14 y304 w116 h42", "Standby (BRB)")
    btnT5 := AddThemedCtrl(deckGui, "Button", "x138 y304 w82 h42", "+5m")
    btnT10 := AddThemedCtrl(deckGui, "Button", "x228 y304 w82 h42", "+10m")
    btnT15 := AddThemedCtrl(deckGui, "Button", "x318 y304 w82 h42", "+15m")
    btnTimerPause := AddThemedCtrl(deckGui, "Button", "x408 y304 w104 h42", "Pause")
    btnTimerReset := AddThemedCtrl(deckGui, "Button", "x520 y304 w86 h42", "Reset")
    btnStandby.OnEvent("Click", (*) => (SendRemoteBridgeDeckCommand(cfg, state, "toggle_standby"), UpdateRemoteTouchDeckUI(cfg, state)))
    btnT5.OnEvent("Click", (*) => SendRemoteTimerCommand(cfg, state, "timer_start", 300))
    btnT10.OnEvent("Click", (*) => SendRemoteTimerCommand(cfg, state, "timer_start", 600))
    btnT15.OnEvent("Click", (*) => SendRemoteTimerCommand(cfg, state, "timer_start", 900))
    btnTimerPause.OnEvent("Click", (*) => SendRemoteTimerCommand(cfg, state, (state.timerState = "paused") ? "timer_start" : "timer_pause", 0))
    btnTimerReset.OnEvent("Click", (*) => SendRemoteTimerCommand(cfg, state, "timer_reset", state.timerPresetSec))

    nudgeBtns := []
    for idx, nudgeTxt in ["2 min left", "Wrap up", "Check Mic"] {
        nx := (idx == 1) ? 14 : ((idx == 2) ? 215 : 416)
        nBtn := AddThemedCtrl(deckGui, "Button", "x" nx " y360 w190 h40", nudgeTxt)
        nBtn.OnEvent("Click", ((t, *) => SendRemoteStageNudge(cfg, state, t)).Bind(nudgeTxt))
        nudgeBtns.Push(nBtn)
    }

    edNudge := AddThemedCtrl(deckGui, "Edit", "x14 y412 w444 h40", "")
    btnSendNudge := AddThemedCtrl(deckGui, "Button", "x468 y412 w138 h40", "Send Nudge")
    btnSendNudge.OnEvent("Click", (*) => (
        (Trim(edNudge.Value) != "") ? (SendRemoteStageNudge(cfg, state, Trim(edNudge.Value)), edNudge.Value := "") : 0
    ))

    btnResetScene := AddThemedCtrl(deckGui, "Button", "x14 y466 w190 h40", "Reset Scene")
    btnResetScene.OnEvent("Click", (*) => SendRemoteResetActiveScene(cfg, state))
    btnCloseDeck := AddThemedCtrl(deckGui, "Button", "x486 y466 w120 h40", "Close")
    BindRemoteDialogClose(deckGui, winKey, false, (*) => (
        IsObject(state) ? (state.quickDeckGui := "", state.quickDeckCtrls := "") : 0
    ), btnCloseDeck)

    if (IsObject(state)) {
        state.quickDeckGui := deckGui
        state.quickDeckCtrls := {
            lblHeader: lblHeader,
            btnMute: btnMute,
            btnTrans: btnTrans,
            btnResetScene: btnResetScene,
            lblSlide: lblSlide,
            btnPrevSlide: btnPrevSlide,
            btnNextSlide: btnNextSlide,
            btnStartSlide: btnStartSlide,
            lblTimer: lblTimer,
            btnT5: btnT5,
            btnT10: btnT10,
            btnT15: btnT15,
            btnTimerPause: btnTimerPause,
            btnTimerReset: btnTimerReset,
            btnStandby: btnStandby,
            nudgeBtns: nudgeBtns,
            edNudge: edNudge,
            btnSendNudge: btnSendNudge,
            sceneBtns: sceneBtns
        }
    }
    UpdateRemoteTouchDeckUI(cfg, state)
    WindowFit.RegisterAnchor(deckGui, lblHeader, {W: 1})
    WindowFit.RegisterAnchor(deckGui, btnMute, {FX: 0.0, FW: 0.5})
    WindowFit.RegisterAnchor(deckGui, btnTrans, {FX: 0.5, FW: 0.5})
    WindowFit.RegisterAnchor(deckGui, lblSlide, {W: 1})
    WindowFit.RegisterAnchor(deckGui, btnPrevSlide, {FX: 0.0, FW: 0.333})
    WindowFit.RegisterAnchor(deckGui, btnNextSlide, {FX: 0.333, FW: 0.334})
    WindowFit.RegisterAnchor(deckGui, btnStartSlide, {FX: 0.667, FW: 0.333})
    for idx, sb in sceneBtns
        WindowFit.RegisterAnchor(deckGui, sb, {FX: (idx - 1) / 6.0, FW: 1.0 / 6.0})
    WindowFit.RegisterAnchor(deckGui, lblTimer, {W: 1})
    WindowFit.RegisterAnchor(deckGui, btnStandby, {FX: 0.0, FW: 0.20})
    WindowFit.RegisterAnchor(deckGui, btnT5, {FX: 0.20, FW: 0.14})
    WindowFit.RegisterAnchor(deckGui, btnT10, {FX: 0.34, FW: 0.14})
    WindowFit.RegisterAnchor(deckGui, btnT15, {FX: 0.48, FW: 0.14})
    WindowFit.RegisterAnchor(deckGui, btnTimerPause, {FX: 0.62, FW: 0.20})
    WindowFit.RegisterAnchor(deckGui, btnTimerReset, {FX: 0.82, FW: 0.18})
    for idx, nb in nudgeBtns
        WindowFit.RegisterAnchor(deckGui, nb, {FX: (idx - 1) / 3.0, FW: 1.0 / 3.0})
    WindowFit.RegisterAnchor(deckGui, edNudge, {W: 1})
    WindowFit.RegisterAnchor(deckGui, btnSendNudge, {R: 1})
    WindowFit.RegisterAnchor(deckGui, btnResetScene, {B: 1})
    WindowFit.RegisterAnchor(deckGui, btnCloseDeck, {R: 1, B: 1})
    if (!IsSet(g_IsTestMode) || !g_IsTestMode)
        WindowFit.Show(deckGui, "w620 h520")
    return deckGui
}

; --- TRAY MENU & COSMETIC ACTIONS ---

GetRemoteTrayStatusText(state) {
    if (state.connStatus = "pw_required")
        return "🔒 OBS Password Required (Check Connection)"
    else if (state.connStatus = "auth_failed")
        return "✕ Auth Failed (Check Password)"
    else if (state.obsConnected && state.connStatus = "mic_error")
        return "⚠ Connected (Mic Not Found): " state.activeHost
    else if (state.obsConnected) {
        isDirectObs := (state.HasOwnProp("usingDirectObsFallback") && state.usingDirectObsFallback)
        txt := isDirectObs ? FormatRemoteDirectObsStatus(state.activeHost) : ("● Connected: " state.activeHost)
        if (state.HasOwnProp("isStandby") && state.isStandby)
            txt .= " | STANDBY"
        recSrcPrefix := (state.HasOwnProp("recSourceTag") && state.recSourceTag != "") ? (StrUpper(state.recSourceTag) " ") : ""
        if (state.recState == 1)
            txt .= " | " recSrcPrefix "REC " FormatElapsedShort(state.recSeconds)
        else if (state.recState == 2)
            txt .= " | " recSrcPrefix "PAUSED " FormatElapsedShort(state.recSeconds)
        if (state.HasOwnProp("unreadChatCount") && Integer(state.unreadChatCount) > 0)
            txt .= " | CHAT: " Integer(state.unreadChatCount)
        if (state.HasOwnProp("timerState") && state.timerState != "stopped")
            txt .= " | " (state.timerState = "overtime" ? "OT " : "TMR ") FormatCountdownClock(state.timerRemainingSec)
        if (state.streamDropWarn)
            txt .= " | ⚠ STREAM WARN"
        if (state.osMicMutedDrift)
            txt .= " | OS MIC MUTED"
        if (state.lowDiskWarnLevel > 0)
            txt .= (state.lowDiskWarnLevel >= 2 ? " | LOW DISK CRITICAL " : " | LOW DISK ") state.lowDiskMb "MB"
        if (state.deadMicWarn)
            txt .= " | DEAD MIC"
        if (state.voiceWhileMuted && state.isMuted)
            txt .= " | ⚠ MIC SIGNAL"
        return txt
    }
    return "○ Searching for OBS Host..."
}

SyncRemoteTrayStatus(cfg, state) {
    instTag := (IsObject(cfg) && cfg.HasOwnProp("InstanceName") && cfg.InstanceName != "") ? (" [" cfg.InstanceName "]") : ""
    fbTag := (IsObject(state) && state.HasOwnProp("usingDirectObsFallback") && state.usingDirectObsFallback) ? " | Fallback: DIRECT OBS :4455" : ""
    A_IconTip := "PresenterSync Remote v" UIConstants.APP_VERSION instTag fbTag
    UpdateRemoteTouchDeckUI(cfg, state)
    newStatus := GetRemoteTrayStatusText(state)
    if (state.HasOwnProp("_lastTrayStatusText") && state._lastTrayStatusText == newStatus)
        return
    state._lastTrayStatusText := newStatus
    if (IsObject(state) && state.HasOwnProp("refreshHelpFn") && state.refreshHelpFn)
        try state.refreshHelpFn.Call()
    ; Rename status row 1 in-place so A_TrayMenu handles/submenus & command IDs stay intact
    try {
        A_TrayMenu.Rename("1&", newStatus)
        A_TrayMenu.Disable("1&")
        return
    }
    BuildRemoteTrayMenu(cfg, state)
}

_AddRemoteCheckedMenuItem(menuObj, label, handler, isChecked := false) {
    menuObj.Add(label, handler)
    if (isChecked)
        menuObj.Check(label)
}

BuildRemoteTrayMenu(cfg, state) {
    if (IsObject(state) && state.HasOwnProp("_trayMenuOpen") && state._trayMenuOpen) {
        state._pendingTrayRebuild := true
        return
    }
    if (IsObject(state))
        state._pendingTrayRebuild := false
    Theme.ApplyMenuTheme()
    A_TrayMenu.Delete()

    ; 1. STATUS LINE & ESSENTIALS (8-ITEM TOP LEVEL)
    statusText := GetRemoteTrayStatusText(state)
    if (IsObject(state))
        state._lastTrayStatusText := statusText
    A_TrayMenu.Add(statusText, (*) => 0)
    A_TrayMenu.Disable(statusText)
    A_TrayMenu.Add()

    A_TrayMenu.Add("Connection && Pairing Settings...", (*) => ShowRemoteConnectionUI(cfg, state, false))
    try A_TrayMenu.Default := "Connection && Pairing Settings..."
    try A_TrayMenu.ClickCount := 1
    A_TrayMenu.Add("Pair via Android Phone (QR)...", (*) => ShowRemoteBridgePairDialog(cfg, state, (*) => ResetAndReconnectRemoteSession(cfg, state)))
    A_TrayMenu.Add("Import Pairing QR Image...", (*) => _ImportQrFromWizard("", "", cfg, state))
    A_TrayMenu.Add("Open Quick Deck...", (*) => ShowRemoteTouchDeckGUI(cfg, state))
    _AddRemoteCheckedMenuItem(A_TrayMenu, "Show Mute Indicator", ToggleRemoteIndicator.Bind(cfg, state), cfg.ShowIndicator)
    _AddRemoteCheckedMenuItem(A_TrayMenu, "Alert Notifications", (*) => ToggleRemoteAlertNotifications(cfg, state), (!cfg.HasOwnProp("EnableAlertNotifications") || cfg.EnableAlertNotifications))
    A_TrayMenu.Add("Bring HUD to Front / Restart Pill", RestartRemoteHudPills.Bind(cfg, state))
    A_TrayMenu.Add()

    ; 2. HOST DECK CONTROL
    DeckMenu := Menu()
    DeckMenu.Add("Next Slide (Host PowerPoint)", (*) => SendRemoteBridgeDeckCommand(cfg, state, "ppt_next"))
    DeckMenu.Add("Previous Slide (Host PowerPoint)", (*) => SendRemoteBridgeDeckCommand(cfg, state, "ppt_prev"))
    DeckMenu.Add()
    DeckSceneMenu := Menu()
    if (IsObject(state) && state.HasOwnProp("scenes") && IsObject(state.scenes) && state.scenes.Length > 0) {
        for scItem in state.scenes {
            dispSc := StrReplace(scItem, "&", "&&")
            _AddRemoteCheckedMenuItem(DeckSceneMenu, dispSc, ((s, *) => SendRemoteSwitchScene(cfg, state, s)).Bind(scItem), state.HasOwnProp("activeScene") && state.activeScene == scItem)
        }
    } else {
        DeckSceneMenu.Add("Connect Primary Bridge for scenes", (*) => 0)
        DeckSceneMenu.Disable("Connect Primary Bridge for scenes")
    }
    DeckMenu.Add("Transition OBS Scene (Preview <-> Program)", (*) => SendRemoteBridgeDeckCommand(cfg, state, "transition_scene"))
    DeckMenu.Add("Switch Host Scene", DeckSceneMenu)
    _AddRemoteCheckedMenuItem(DeckMenu, "Toggle Standby / `"BRB`" Curtain", (*) => SendRemoteBridgeDeckCommand(cfg, state, "toggle_standby"), IsObject(state) && state.HasOwnProp("isStandby") && state.isStandby)
    DeckMenu.Add("Start / Stop Host Recording", (*) => SendRemoteBridgeDeckCommand(cfg, state, "toggle_record"))
    DeckMenu.Add("Pause / Resume Host Recording", (*) => SendRemoteBridgeDeckCommand(cfg, state, "pause_record"))
    DeckMenu.Add("Split Host Recording Chapter", (*) => SendRemoteBridgeDeckCommand(cfg, state, "split_record"))
    DeckMenu.Add()
    DeckMenu.Add("Presenter Countdown Timer", BuildSharedPresenterTimerSubmenu(state, (sec, *) => SendRemoteTimerCommand(cfg, state, "timer_start", sec), (*) => SendRemoteTimerCommand(cfg, state, "timer_pause", 0), (sec, *) => SendRemoteTimerCommand(cfg, state, "timer_reset", sec)))
    DeckMenu.Add("Send Stage Nudge to Host...", (*) => PromptSendStageNudgeUI((msg) => SendRemoteStageNudge(cfg, state, msg)))
    deckLabel := (IsObject(state) && state.HasOwnProp("usingDirectObsFallback") && state.usingDirectObsFallback) ? "Host Deck Control (DIRECT OBS :4455)" : "Host Deck Control (Bridge)"
    A_TrayMenu.Add(deckLabel, DeckMenu)

    ; 3. HUD & APPEARANCE (CATEGORIZED SUBMENUS)
    AppearanceMenu := Menu()

    StyleMenu := Menu()
    BuildSharedAppearanceSubmenus(StyleMenu, cfg, state, SetRemoteOpacity.Bind(cfg, state), SetRemoteScale.Bind(cfg, state), SetRemoteTheme.Bind(cfg, state))
    StyleMenu.Add()
    _AddRemoteCheckedMenuItem(StyleMenu, "Show Text Label", ToggleRemoteText.Bind(cfg, state), cfg.ShowText)
    _AddRemoteCheckedMenuItem(StyleMenu, "Use Monochromatic Icon", ToggleRemoteMono.Bind(cfg, state), cfg.MonoIcon)
    CornerMenu := Menu()
    curCorner := NormalizeCornerStyle(cfg.HasOwnProp("CornerStyle") ? cfg.CornerStyle : "", cfg.HasOwnProp("SleekCorners") ? cfg.SleekCorners : false)
    for _, cOpt in [{ label: "Pill", val: "pill" }, { label: "Rounded", val: "rounded" }, { label: "Crisp (Subtle)", val: "crisp" }]
        _AddRemoteCheckedMenuItem(CornerMenu, cOpt.label, SetRemoteCornerStyle.Bind(cfg, state, cOpt.val), curCorner = cOpt.val)
    StyleMenu.Add("Corner Style", CornerMenu)
    _AddRemoteCheckedMenuItem(StyleMenu, "Show Pill Mini-Badges (Timer / BRB / REC)", (*) => ToggleHudOptionAndRebuild(cfg, state, "ShowPillMiniBadges", "Appearance", RefreshRemoteHudAppearance, BuildRemoteTrayMenu), cfg.ShowPillMiniBadges)
    AppearanceMenu.Add("Visual Style && Sizing", StyleMenu)

    AlertsMenu := Menu()
    _AddRemoteCheckedMenuItem(AlertsMenu, "Enable Alert Notifications (Pop-ups)", (*) => ToggleRemoteAlertNotifications(cfg, state), (!cfg.HasOwnProp("EnableAlertNotifications") || cfg.EnableAlertNotifications))
    AlertsMenu.Add()
    _AddRemoteCheckedMenuItem(AlertsMenu, "Aggressive Mute Pulse", ToggleRemotePulse.Bind(cfg, state), cfg.AggressivePulse)
    _AddRemoteCheckedMenuItem(AlertsMenu, "Mute Audio Cue (Beep)", ToggleAudioCue.Bind(cfg, state), cfg.EnableAudioCue)
    _AddRemoteCheckedMenuItem(AlertsMenu, "Mute Status Toast", ToggleMuteToast.Bind(cfg, state), cfg.EnableMuteToast)
    _AddRemoteCheckedMenuItem(AlertsMenu, "Voice-While-Muted Alert", (*) => (
        cfg.EnableVoiceWhileMutedAlert := !cfg.EnableVoiceWhileMutedAlert,
        cfg.AlertMicMutedVoice := cfg.EnableVoiceWhileMutedAlert,
        cfg.WriteBool("Appearance", "EnableVoiceWhileMutedAlert", cfg.EnableVoiceWhileMutedAlert),
        cfg.WriteBool("Alerts", "AlertMicMutedVoice", cfg.AlertMicMutedVoice),
        BuildRemoteTrayMenu(cfg, state)
    ), cfg.EnableVoiceWhileMutedAlert)
    AppearanceMenu.Add("Alerts && Feedback", AlertsMenu)

    BehaviorMenu := Menu()
    _AddRemoteCheckedMenuItem(BehaviorMenu, "Interactive HUD Click Actions", (*) => ToggleBoolSetting(cfg, state, "EnableHudClickActions"), cfg.EnableHudClickActions)
    _AddRemoteCheckedMenuItem(BehaviorMenu, "Magnetic Edge/Window Snap", ToggleMagneticSnap.Bind(cfg, state), cfg.EnableMagneticSnap)
    _AddRemoteCheckedMenuItem(BehaviorMenu, "Click-Through HUD (Hold Alt)", ToggleHudClickThrough.Bind(cfg, state), cfg.HudClickThrough)
    _AddRemoteCheckedMenuItem(BehaviorMenu, "Auto-Dodge HUD on Hover", ToggleHudAutoDodge.Bind(cfg, state), cfg.HudAutoDodge)
    _AddRemoteCheckedMenuItem(BehaviorMenu, "Auto-Dim HUD When Idle (10s)", (*) => ToggleHudOptionAndRebuild(cfg, state, "EnableIdleAutoDim", "Appearance", RefreshRemoteHudAppearance, BuildRemoteTrayMenu), cfg.EnableIdleAutoDim)
    _AddRemoteCheckedMenuItem(BehaviorMenu, "Lock Pill Position", (*) => ToggleHudOptionAndRebuild(cfg, state, "LockHudPosition", "Appearance", RefreshRemoteHudAppearance, BuildRemoteTrayMenu), cfg.LockHudPosition)
    _AddRemoteCheckedMenuItem(BehaviorMenu, "Exclude HUDs && Windows from Screen Capture", (*) => ToggleHudOptionAndRebuild(cfg, state, "ExcludeFromCapture", "Appearance", RefreshRemoteHudAppearance, BuildRemoteTrayMenu), cfg.ExcludeFromCapture)
    BehaviorMenu.Add("Configure HUD Gestures && Reset Delay...", (*) => ShowHudGestureSettingsUI(cfg, state, "remote"))
    VisModeMenu := Menu()
    for _, vMode in ["Always", "MutedOrAlert", "CornerTallyDot"]
        _AddRemoteCheckedMenuItem(VisModeMenu, vMode, ((m, *) => (cfg.HudVisibilityMode := m, cfg.Write("Appearance", "HudVisibilityMode", m), RefreshRemoteHudAppearance(cfg, state), BuildRemoteTrayMenu(cfg, state))).Bind(vMode), (cfg.HasOwnProp("HudVisibilityMode") && cfg.HudVisibilityMode = vMode))
    BehaviorMenu.Add("HUD Visibility Mode", VisModeMenu)
    AppearanceMenu.Add("Behavior && Capture Safety", BehaviorMenu)

    SnapCornerMenu := Menu()
    SnapCornerMenu.Add("Top-Left", (*) => SnapHudToCorner(cfg, state, "TL", 0))
    SnapCornerMenu.Add("Top-Right", (*) => SnapHudToCorner(cfg, state, "TR", 0))
    SnapCornerMenu.Add("Bottom-Left", (*) => SnapHudToCorner(cfg, state, "BL", 0))
    SnapCornerMenu.Add("Bottom-Right", (*) => SnapHudToCorner(cfg, state, "BR", 0))
    AppearanceMenu.Add("Snap HUD to Corner", SnapCornerMenu)

    AppearanceMenu.Add()
    AppearanceMenu.Add("Disable All Extra HUDs", (*) => DisableRemoteExtraHudsLive(cfg, state))
    if ((!cfg.HasOwnProp("ShowSceneIndicator") || !cfg.ShowSceneIndicator) && (!cfg.HasOwnProp("ShowPillMiniBadges") || !cfg.ShowPillMiniBadges))
        try AppearanceMenu.Disable("Disable All Extra HUDs")
    _AddRemoteCheckedMenuItem(AppearanceMenu, "Show Active Scene Indicator", ToggleRemoteSceneIndicator.Bind(cfg, state), cfg.HasOwnProp("ShowSceneIndicator") && cfg.ShowSceneIndicator)
    _AddRemoteCheckedMenuItem(AppearanceMenu, "Group Scene with Mic HUD", ToggleRemoteGroupSceneHud.Bind(cfg, state), !cfg.HasOwnProp("GroupSceneWithMicHud") || cfg.GroupSceneWithMicHud)
    AppearanceMenu.Add("Reset Indicator Position", ResetRemotePositionAction.Bind(cfg, state))
    AppearanceMenu.Add("Reset Scene Indicator Position", ResetRemoteScenePositionAction.Bind(cfg, state))
    AppearanceMenu.Add("Restore Default Appearance", ResetRemoteAppearanceAction.Bind(cfg, state))
    A_TrayMenu.Add("HUD && Appearance", AppearanceMenu)

    ; 4. POINTER & CONNECTION
    PtrConnMenu := Menu()
    PointerMenu := Menu()
    _AddRemoteCheckedMenuItem(PointerMenu, "Enable Pointer Mute", ToggleRemotePointerMute.Bind(cfg, state), cfg.EnablePointerMute)
    _AddRemoteCheckedMenuItem(PointerMenu, "Enable Cough / Push-to-Mute (Hold)", TogglePushToMute.Bind(cfg, state), cfg.EnablePushToMute)
    _AddRemoteCheckedMenuItem(PointerMenu, "Enable Push-to-Talk (Hold to Unmute)", TogglePushToTalk.Bind(cfg, state), cfg.HasOwnProp("EnablePushToTalk") && cfg.EnablePushToTalk)
    PointerMenu.Add("Change Pointer Mute Button...", (*) => ChangeRemotePointerKeyUI(cfg, state))
    PointerMenu.Add("Launch Clicker Tester...", (*) => ShowPointerTester())
    PtrConnMenu.Add("Pointer Controls", PointerMenu)

    ProfilesMenu := Menu()
    savedProfs := LoadSavedHostProfiles(cfg)
    if (savedProfs.Length == 0) {
        ProfilesMenu.Add("(No Saved Profiles)", (*) => 0)
        ProfilesMenu.Disable("(No Saved Profiles)")
    } else {
        for _, prof in savedProfs {
            pNm := prof.name
            ProfilesMenu.Add(pNm " (" (prof.host != "" ? prof.host : prof.networkMode) ")", ((nm, *) => (ApplyHostProfile(cfg, state, nm), BuildRemoteTrayMenu(cfg, state))).Bind(pNm))
        }
    }
    PtrConnMenu.Add("Switch Room / Profile", ProfilesMenu)
    PtrConnMenu.Add()
    PtrConnMenu.Add("Change Host / OBS Connection...", (*) => ShowRemoteConnectionUI(cfg, state, false))
    PtrConnMenu.Add("Set / Clear Kiosk PIN...", (*) => OpenSetClearKioskPinDialog(cfg, state))
    PtrConnMenu.Add("Change App Shortcuts...", (*) => ChangeRemoteAppHotkeysUI(cfg, state))
    PtrConnMenu.Add("Create Desktop Shortcut for Instance...", (*) => ShowCreateRemoteShortcutUI(cfg, state))
    _AddRemoteCheckedMenuItem(PtrConnMenu, "Start with Windows", ToggleStartWithWindows.Bind(cfg, state), cfg.StartWithWindows)
    A_TrayMenu.Add("Pointer && Connection", PtrConnMenu)

    ; 5. HELP & DIAGNOSTICS
    HelpMenu := Menu()
    HelpMenu.Add("Help && Setup Guide...", (*) => ShowRemoteHelpUI(cfg, state))
    HelpMenu.Add("First-Run Setup Wizard...", (*) => ShowRemoteFirstRunWizard(cfg, state))
    HelpMenu.Add("Run 5-Step Connection Tracer...", (*) => ShowRemoteTracerSummary(cfg, state))
    HelpMenu.Add()
    HelpMenu.Add("View Error && Diagnostic Log...", (*) => DiagnosticLogger.ShowLogViewerWindow(cfg, state))
    HelpMenu.Add("Export Sanitized Diagnostics...", (*) => ExportRemoteSanitizedDiagnostics(cfg, state))
    HelpMenu.Add()
    HelpMenu.Add("Check for Updates...", (*) => CheckForUpdates(UIConstants.APP_VERSION, "", false, "PresenterSync_Remote.exe", cfg))
    HelpMenu.Add("About PresenterSync Remote...", (*) => ShowRemoteAboutUI(cfg, state))
    A_TrayMenu.Add("Help && Diagnostics", HelpMenu)

    ; 6. SAFETY & EXIT
    A_TrayMenu.Add()
    _AddRemoteCheckedMenuItem(A_TrayMenu, "Suspend All Hotkeys", ToggleRemoteSuspend, Theme.SuspendLockCount > 0 ? Theme.WasSuspendedBeforeDialogs : A_IsSuspended)
    A_TrayMenu.Add("Exit PresenterSync Remote", ExitRemoteApp)

    if (IsObject(state) && state.HasOwnProp("refreshHelpFn") && state.refreshHelpFn)
        try state.refreshHelpFn.Call()
}

ToggleRemoteIndicator(cfg, state, *) => ToggleHudOptionAndRebuild(cfg, state, "ShowIndicator", "Appearance", RefreshRemoteHudAppearance, BuildRemoteTrayMenu)
ToggleRemoteSceneIndicator(cfg, state, *) => ToggleHudOptionAndRebuild(cfg, state, "ShowSceneIndicator", "Appearance", RefreshRemoteHudAppearance, BuildRemoteTrayMenu)
ToggleRemoteGroupSceneHud(cfg, state, *) => ToggleHudOptionAndRebuild(cfg, state, "GroupSceneWithMicHud", "Appearance", RefreshRemoteHudAppearance, BuildRemoteTrayMenu)
ToggleRemoteText(cfg, state, *) => ToggleHudOptionAndRebuild(cfg, state, "ShowText", "Appearance", RefreshRemoteHudAppearance, BuildRemoteTrayMenu)
ToggleRemoteMono(cfg, state, *) => ToggleHudOptionAndRebuild(cfg, state, "MonoIcon", "Appearance", RefreshRemoteHudAppearance, BuildRemoteTrayMenu)
SetRemoteCornerStyle(cfg, state, styleVal, *) {
    cs := NormalizeCornerStyle(styleVal)
    cfg.CornerStyle := cs
    cfg.SleekCorners := (cs = "pill")
    cfg._cornerStyleExplicit := true
    cfg.Write("Appearance", "CornerStyle", cs)
    cfg.WriteBool("Appearance", "SleekCorners", cfg.SleekCorners)
    RefreshRemoteHudAppearance(cfg, state)
    BuildRemoteTrayMenu(cfg, state)
}
ToggleRemoteCorners(cfg, state, *) => SetRemoteCornerStyle(cfg, state, (cfg.HasOwnProp("CornerStyle") && cfg.CornerStyle = "pill") ? "rounded" : "pill")
ToggleRemotePulse(cfg, state, *) => ToggleHudOptionAndRebuild(cfg, state, "AggressivePulse", "Appearance", RefreshRemoteHudAppearance, BuildRemoteTrayMenu)
SetRemoteOpacity(cfg, state, val, *) => SetHudOpacityAndRebuild(cfg, state, val, "Appearance", RefreshRemoteHudAppearance, BuildRemoteTrayMenu, GetRemoteEffectiveAlpha)

SetRemoteScale(cfg, state, val, *) {
    cfg.IndicatorScale := val
    cfg.Write("Appearance", "IndicatorScale", val)
    RefreshRemoteHudAppearance(cfg, state)
    BuildRemoteTrayMenu(cfg, state)
}

SetRemoteTheme(cfg, state, themeMenu, mode, *) {
    SetThemeMode(cfg, themeMenu, mode)
    Theme.ApplyMenuTheme()
    BuildRemoteTrayMenu(cfg, state)
}

ShowCreateRemoteShortcutUI(cfg, state := "", *) {
    dlgRes := CreateThemedRemoteDialog("Create Remote Instance Shortcut", "Create Remote Instance Shortcut", 20, 16, true)
    if IsObject(dlgRes.existing)
        return dlgRes.existing
    dlg := dlgRes.gui

    dlg.SetFont("s10 w600", Theme.UiFont)
    AddThemedCtrl(dlg, "Text", "xm w360", "Quick-Launch Desktop Shortcut")
    dlg.SetFont("s9 w400", Theme.UiFont)
    AddThemedCtrl(dlg, "Text", "xm w360 h32 y+4", "Creates a Desktop .lnk launching PresenterSync Remote for a dedicated Smart Board or classroom instance.", "Text", "muted")

    curInst := (IsObject(cfg) && cfg.HasOwnProp("InstanceName")) ? cfg.InstanceName : ""
    dlg.SetFont("s9 w600", Theme.UiFont)
    AddThemedCtrl(dlg, "Text", "xm w360 y+10", "Instance Name (Optional, e.g. SmartBoard-101):")
    dlg.SetFont("s9 w400", Theme.UiFont)
    edInst := AddThemedCtrl(dlg, "Edit", "xm w360 y+4", curInst)
    DllCall("SendMessage", "Ptr", edInst.Hwnd, "UInt", 0x1501, "Ptr", 1, "WStr", "SmartBoard-Room101 (leave blank for Default)")

    dlg.SetFont("s9 w600", Theme.UiFont)
    AddThemedCtrl(dlg, "Text", "xm w360 y+10", "Desktop Shortcut Filename:")
    dlg.SetFont("s9 w400", Theme.UiFont)
    defaultLnkName := RegExReplace(GetDefaultRemoteShortcutFilename(curInst), "i)\.lnk$", "")
    edLnkName := AddThemedCtrl(dlg, "Edit", "xm w360 y+4", defaultLnkName)

    chkPinIni := AddThemedCtrl(dlg, "Checkbox", "xm w360 y+10", "Include explicit -Config INI path in shortcut")

    initSpec := BuildRemoteShortcutLaunchSpec(curInst, "")
    lblPreview := AddThemedCtrl(dlg, "Text", "xm w360 h34 y+8", "Args: " (initSpec.args != "" ? initSpec.args : "(default instance)"), "Text", "muted")

    userEditedLnk := false
    UpdatePreview(*) {
        instNow := Trim(edInst.Value)
        if (!userEditedLnk)
            edLnkName.Value := RegExReplace(GetDefaultRemoteShortcutFilename(instNow), "i)\.lnk$", "")
        cfgArg := (chkPinIni.Value && IsObject(cfg) && cfg.HasOwnProp("ConfigFile")) ? cfg.ConfigFile : ""
        spec := BuildRemoteShortcutLaunchSpec(instNow, cfgArg)
        lblPreview.Value := "Args: " (spec.args != "" ? spec.args : "(default instance)")
    }
    edInst.OnEvent("Change", UpdatePreview)
    edLnkName.OnEvent("Change", (*) => (userEditedLnk := true))
    chkPinIni.OnEvent("Click", UpdatePreview)

    btnCreate := AddThemedCtrl(dlg, "Button", "xm w174 h32 y+14 Default", "Create Shortcut", "Button", "accent")
    btnCancel := AddThemedCtrl(dlg, "Button", "x+12 yp w174 h32", "Cancel")
    CloseDlg := BindRemoteDialogClose(dlg, "Create Remote Instance Shortcut", true, "", btnCancel)

    OnCreateClick(*) {
        res := CreateRemoteInstanceDesktopShortcut(cfg, Trim(edInst.Value), "", Trim(edLnkName.Value), !!chkPinIni.Value)
        if (res.ok) {
            CloseDlg()
            TrayTip("Created Desktop shortcut: " res.lnkPath, "PresenterSync Remote", 1)
        } else {
            dlg.Opt("+OwnDialogs")
            MsgBox("Failed to create Desktop shortcut:`n`n" res.error, "Shortcut Error", "Icon!")
        }
    }

    btnCreate.OnEvent("Click", OnCreateClick)
    WindowFit.Show(dlg)
    return dlg
}

ResetRemotePositionAction(cfg, state, *) {
    cfg.ResetPosition()
    RefreshRemoteHudAppearance(cfg, state)
    if (IsObject(state) && state.HasOwnProp("refreshHelpFn") && state.refreshHelpFn)
        try state.refreshHelpFn.Call()
}

ResetRemoteScenePositionAction(cfg, state, *) {
    cfg.ResetScenePosition()
    RefreshRemoteHudAppearance(cfg, state)
    if (IsObject(state) && state.HasOwnProp("refreshHelpFn") && state.refreshHelpFn)
        try state.refreshHelpFn.Call()
}

ResetRemoteAppearanceAction(cfg, state, *) {
    cfg.ResetAppearance()
    RefreshRemoteHudAppearance(cfg, state)
    BuildRemoteTrayMenu(cfg, state)
}

DisableRemoteExtraHudsLive(cfg, state, *) {
    if (!IsObject(cfg))
        return false
    cfg.ShowSceneIndicator := false
    cfg.ShowPillMiniBadges := false
    try cfg.WriteBool("Appearance", "ShowSceneIndicator", false)
    try cfg.WriteBool("Appearance", "ShowPillMiniBadges", false)
    RefreshRemoteHudAppearance(cfg, state)
    BuildRemoteTrayMenu(cfg, state)
    ShowCaptureSafeMicroToast("Extra HUDs: Disabled (Core Mic HUD active)", UIConstants.TOOLTIP_DURATION_MS)
    return true
}

ToggleRemotePointerMute(cfg, state, *) {
    HideCaptureSafeMicroToast()
    cfg.EnablePointerMute := !cfg.EnablePointerMute
    cfg.WriteBool("Pointer", "EnablePointerMute", cfg.EnablePointerMute)
    if (cfg.EnablePointerMute) {
        RegisterRemotePointerHotkey(cfg, state)
        ShowCaptureSafeMicroToast("Pointer Mute Control: ON", UIConstants.TOOLTIP_DURATION_MS)
    } else {
        UnregisterRemotePointerHotkey(cfg, state)
        ShowCaptureSafeMicroToast("Pointer Mute Control: OFF", UIConstants.TOOLTIP_DURATION_MS)
    }
    BuildRemoteTrayMenu(cfg, state)
    RemoveToolTip()
}

ToggleRemoteSuspend(*) {
    if (Theme.SuspendLockCount > 0) {
        Theme.WasSuspendedBeforeDialogs := !Theme.WasSuspendedBeforeDialogs
        if (Theme.WasSuspendedBeforeDialogs)
            A_TrayMenu.Check("Suspend All Hotkeys")
        else
            A_TrayMenu.Uncheck("Suspend All Hotkeys")
        TrayTip(Theme.WasSuspendedBeforeDialogs ? "Hotkeys will remain suspended after dialog closes." : "Hotkeys will resume after dialog closes.", "PresenterSync Remote", 1)
        return
    }
    Suspend(-1)
    Theme.WasSuspendedBeforeDialogs := A_IsSuspended
    if A_IsSuspended {
        A_TrayMenu.Check("Suspend All Hotkeys")
        TrayTip("All hotkeys suspended.", "PresenterSync Remote", 1)
    } else {
        A_TrayMenu.Uncheck("Suspend All Hotkeys")
        TrayTip("Hotkeys active.", "PresenterSync Remote", 1)
    }
}

; --- SETTINGS DIALOGS ---

ChangeRemotePointerKeyUI(cfg, state, *) {
    return OpenPointerKeyCaptureDialog(cfg.HwMuteHotkey, "Save & Apply", (val) => (
        UnregisterRemotePointerHotkey(cfg, state),
        cfg.HwMuteHotkey := val,
        cfg.Write("Pointer", "HwMuteHotkey", val),
        RegisterRemotePointerHotkey(cfg, state),
        BuildRemoteTrayMenu(cfg, state),
        TrayTip(cfg.EnablePointerMute ? ("Mute button registered: " val) : ("Mute button saved (Pointer Mute disabled): " val), "Pointer Mute", 1)
    ))
}

ChangeRemoteAppHotkeysUI(cfg, state, *) {
    SaveRemoteAppHk(values, ctrls, dlg) {
        UnregisterRemoteAppHotkeys(cfg, state)
        cfg.PptHotkey := values["ppt"]
        cfg.ExitHotkey := values["exit"]
        cfg.RemoteNextSlideKey := values["nextSlide"]
        cfg.RemotePrevSlideKey := values["prevSlide"]
        cfg.RemoteTransitionKey := values["transition"]
        rsRaw := Trim(values["resetScene"])
        cfg.ResetSceneHotkey := (StrLower(rsRaw) = "none") ? "" : rsRaw
        cfg.Write("Shortcuts", "PptHotkey", cfg.PptHotkey)
        cfg.Write("Shortcuts", "ExitHotkey", cfg.ExitHotkey)
        cfg.Write("Shortcuts", "RemoteNextSlideKey", cfg.RemoteNextSlideKey)
        cfg.Write("Shortcuts", "RemotePrevSlideKey", cfg.RemotePrevSlideKey)
        cfg.Write("Shortcuts", "RemoteTransitionKey", cfg.RemoteTransitionKey)
        cfg.Write("Shortcuts", "ResetSceneHotkey", cfg.ResetSceneHotkey)
        if dlg.HasOwnProp("_releaseState")
            dlg._releaseState.Call()
        dlg.Destroy()
        RegisterRemoteAppHotkeys(cfg, state)
        BuildRemoteTrayMenu(cfg, state)
        TrayTip("Remote app shortcuts updated (" FormatHK(cfg.PptHotkey) " / " FormatHK(cfg.ExitHotkey) ").", "PresenterSync Remote", 1)
    }

    elements := [
        {type: "Text", opts: "xm w190 h25 +0x200", text: "Toggle Pointer Mute:"},
        {type: "Shortcut", id: "ppt", opts: "x+10 yp w280 h25", value: cfg.PptHotkey, required: true, errorMsg: "Shortcuts cannot be left blank.", captureTitle: "Capture Toggle Pointer Mute", anchor: {W: 1}, btnAnchor: {R: 1}},
        {type: "Text", opts: "xm y+8 w190 h25 +0x200", text: "Exit PresenterSync Remote:"},
        {type: "Shortcut", id: "exit", opts: "x+10 yp w280 h25", value: cfg.ExitHotkey, required: true, errorMsg: "Shortcuts cannot be left blank.", captureTitle: "Capture Exit Remote", anchor: {W: 1}, btnAnchor: {R: 1}},
        {type: "Text", opts: "xm y+12 w190 h25 +0x200", text: "Next Slide (Optional):"},
        {type: "Shortcut", id: "nextSlide", opts: "x+10 yp w280 h25", value: cfg.RemoteNextSlideKey, captureTitle: "Capture Next Slide", anchor: {W: 1}, btnAnchor: {R: 1}},
        {type: "Text", opts: "xm y+8 w190 h25 +0x200", text: "Previous Slide (Optional):"},
        {type: "Shortcut", id: "prevSlide", opts: "x+10 yp w280 h25", value: cfg.RemotePrevSlideKey, captureTitle: "Capture Previous Slide", anchor: {W: 1}, btnAnchor: {R: 1}},
        {type: "Text", opts: "xm y+8 w190 h25 +0x200", text: "OBS Transition (Optional):"},
        {type: "Shortcut", id: "transition", opts: "x+10 yp w280 h25", value: cfg.RemoteTransitionKey, captureTitle: "Capture Remote OBS Transition", anchor: {W: 1}, btnAnchor: {R: 1}},
        {type: "Text", opts: "xm y+8 w190 h25 +0x200", text: "Reset Active OBS Source:"},
        {type: "Shortcut", id: "resetScene", opts: "x+10 yp w280 h25", value: cfg.ResetSceneHotkey, captureTitle: "Capture Reset Active Source", anchor: {W: 1}, btnAnchor: {R: 1}}
    ]

    return BuildSettingsWindow("Edit Remote App Shortcuts", elements, SaveRemoteAppHk, {
        saveBtnText: "Save & Apply",
        saveBtnOpts: "xm w480 h32 Default y+16",
        saveBtnAnchor: {W: 1, B: 1}
    })
}

ExportRemoteSanitizedDiagnostics(cfg, state := "", *) {
    logDir := IsSet(DiagnosticLogger) ? DiagnosticLogger.LogDir : (A_ScriptDir "\logs")
    if (!DirExist(logDir))
        DirCreate(logDir)
    outPath := logDir "\PresenterSync_Remote_Diagnostics_" FormatTime(A_Now, "yyyyMMdd_HHmmss") ".txt"
    secrets := IsSet(DiagnosticLogger) ? DiagnosticLogger._CollectSecrets(cfg) : []
    if (IsObject(cfg)) {
        for _, prop in ["ObsPassword", "BridgeToken", "SessionToken", "SessionPairingCode", "InternetPairingCode", "KioskPin"] {
            if (cfg.HasOwnProp(prop) && cfg.%prop% != "")
                secrets.Push(String(cfg.%prop%))
        }
    }
    report := "=== PresenterSync Remote Sanitized Diagnostics ===`r`n"
        . "Timestamp: " FormatTime(A_Now, "yyyy-MM-dd HH:mm:ss") "`r`n"
        . "Version: " (IsSet(UIConstants) ? UIConstants.APP_VERSION : "") "`r`n"
        . "AHK: " A_AhkVersion " | OS: " A_OSVersion "`r`n"
    if (IsSet(DiagnosticLogger)) {
        report .= "`r`n--- Settings Snapshot ---`r`n" DiagnosticLogger._FormatSettingsSnapshot(cfg) "`r`n"
            . "`r`n--- State Snapshot ---`r`n" DiagnosticLogger._FormatStateSnapshot(state) "`r`n"
            . "`r`n--- Recent Log Tail ---`r`n" DiagnosticLogger.GetRecentLogTail(24000) "`r`n"
        report := DiagnosticLogger._ScrubSecrets(report, secrets)
    }
    try FileDelete(outPath)
    FileAppend(report, outPath, "UTF-8")
    A_Clipboard := outPath
    TrayTip("Sanitized diagnostics exported to:`n" outPath "`n(Path copied to clipboard)", "PresenterSync Remote", 1)
    return outPath
}

BuildRemoteHelpStatusLine(cfg, state) {
    connState := (state.connStatus = "pw_required") ? "OBS Password Required (Set in Connection)"
        : ((state.connStatus = "auth_failed") ? "Auth Failed (Check Password)"
        : ((state.obsConnected && state.connStatus = "mic_error") ? ("Connected - Mic '" cfg.TargetMicName "' Not Found")
        : (state.obsConnected ? ("Connected to " state.activeHost) : "Searching / Disconnected")))
    clickerText := FormatHK(cfg.HwMuteHotkey) (cfg.EnablePointerMute ? "" : " (Disabled)")
    hostText := IsRemoteUsingInternetChannel(cfg, state)
        ? (((state.HasOwnProp("usingRelayFallback") && state.usingRelayFallback) ? "Relay Bridge (" : "Internet (") (cfg.InternetPairingCode != "" ? cfg.InternetPairingCode : "Not Set") ")")
        : (IsRemoteUsingBridgeChannel(cfg, state)
            ? ("Host Bridge (" (cfg.SessionPairingCode != "" ? cfg.SessionPairingCode " @ " : "") state.activeHost ")")
            : ((cfg.HostAddress != "" ? cfg.HostAddress : "(Not Set)") ":" cfg.HostPort))
    rsText := (cfg.HasOwnProp("ResetSceneHotkey") && Trim(cfg.ResetSceneHotkey) != "" && StrLower(Trim(cfg.ResetSceneHotkey)) != "none") ? FormatHK(cfg.ResetSceneHotkey) : "Unassigned"
    scText := "Toggle Mute: " FormatHK(cfg.PptHotkey) "  |  Reset Source: " rsText "  |  Exit: " FormatHK(cfg.ExitHotkey)
    return "Current Status: " connState "  |  Clicker Key: " clickerText "  |  Host: " hostText "  |  " scText
}

ShowRemoteHelpUI(cfg, state, *) {
    dlgRes := CreateThemedRemoteDialog("RemoteHelpWindow", "PresenterSync Remote v" UIConstants.APP_VERSION " - Setup & Help Guide", -1, -1, false)
    if IsObject(dlgRes.existing) {
        if (IsObject(state) && state.HasOwnProp("refreshHelpFn") && state.refreshHelpFn)
            try state.refreshHelpFn.Call()
        return dlgRes.existing
    }
    helpGui := dlgRes.gui

    ; --- Persistent Top Search Bar ---
    helpGui.SetFont("s9 w600 norm", Theme.UiFont)
    AddThemedCtrl(helpGui, "Text", "x14 y15 w84 h22", "Search Help:")
    helpGui.SetFont("s9 w400 norm", Theme.UiFont)
    edRemSearch := AddThemedCtrl(helpGui, "Edit", "x102 y12 w416 h26")
    DllCall("SendMessage", "Ptr", edRemSearch.Hwnd, "UInt", 0x1501, "Ptr", 1, "WStr", "Search Dual-Deck, Scenarios B-E, NDI, QR Bridge, Gestures, Alerts, Capture...")
    btnRemClear := AddThemedCtrl(helpGui, "Button", "x526 y12 w68 h26", "Clear")
    AddThemedCtrl(helpGui, "Text", "x602 y15 w124 h22 Right", "Type to search", "Text", "muted")

    tabNames := ["Mic & Scene HUD", "Setup Guide", "Help Search"]
    helpGui.SetFont("s9 w600 norm", Theme.UiFont)
    tabs := helpGui.Add("Tab2", "x14 y48 w712 h436 +0x0400 -0x0200", tabNames)
    tabs._tabNames := tabNames
    Theme.RegisterControl(helpGui, tabs, "Tab")

    ; --- TAB 1: REMOTE GROUPED MIC & SCENE HUD ANATOMY ---
    tabs.UseTab(1)
    helpGui.SetFont("s10 w700 norm", Theme.UiFont)
    AddThemedCtrl(helpGui, "Text", "x30 y94 w680 h22", "Interactive Remote Grouped Mic & Scene HUD Guide - Click any callout [1]-[4]:", "Text", "tabText")
    helpGui.SetFont("s9 w400 norm", Theme.UiFont)

    remAnatomy := GetRemoteHudAnatomyItems()
    selectedRemIdx := 1
    picRemHud := helpGui.Add("Picture", "x30 y120 w680 h194", "HBITMAP:" BuildRemoteHudDiagramBitmap(cfg, selectedRemIdx, 680, 194))

    remBtns := []
    for i, item in remAnatomy {
        bx := 30 + (i - 1) * 172
        remBtns.Push(AddThemedCtrl(helpGui, "Button", Format("x{} y322 w164 h28", bx), StrReplace(item.tag, "&", "&&"), "Button", "tabButton"))
    }

    edRemHudDetail := AddHelpGuideEdit(helpGui, 30, 356, 680, 114, "")
    SelectRemHudItem(idx, redraw := true) {
        if (idx < 1 || idx > remAnatomy.Length)
            return
        selectedRemIdx := idx
        it := remAnatomy[idx]
        edRemHudDetail.Value := it.tag "  " it.pillTitle "`r`n"
            . "SUMMARY: " it.summary "`r`n`r`n"
            . "STATES:`r`n" it.states "`r`n`r`n"
            . "HOW TO USE:`r`n" it.actions "`r`n`r`n"
            . "WHERE TO CONFIGURE:`r`n" it.configWhere
        if (redraw && WinExist("ahk_id " helpGui.Hwnd))
            ApplyDiagramBitmap(picRemHud, BuildRemoteHudDiagramBitmap(cfg, selectedRemIdx, 680, 194))
    }
    SelectRemHudItem(selectedRemIdx, false)

    for idx, bCtrl in remBtns {
        localIdx := idx
        bCtrl.OnEvent("Click", ((k, *) => SelectRemHudItem(k, true)).Bind(localIdx))
    }

    OnRemoteDiagramClick(ctrl, *) {
        pt := Buffer(8, 0), rc := Buffer(16, 0)
        DllCall("GetCursorPos", "Ptr", pt)
        DllCall("ScreenToClient", "Ptr", ctrl.Hwnd, "Ptr", pt)
        DllCall("GetClientRect", "Ptr", ctrl.Hwnd, "Ptr", rc)
        cw := Max(1, NumGet(rc, 8, "Int")), ch := Max(1, NumGet(rc, 12, "Int"))
        relX := NumGet(pt, 0, "Int") * (680.0 / cw)
        relY := NumGet(pt, 4, "Int") * (194.0 / ch)
        hitId := HitTestRemoteHudDiagram(relX, relY)
        if (hitId >= 1 && hitId <= 4)
            SelectRemHudItem(hitId, true)
    }
    picRemHud.OnEvent("Click", OnRemoteDiagramClick)

    ; --- TAB 2: SETUP GUIDE & CONNECTION STATUS ---
    tabs.UseTab(2)
    statusCtrl := helpGui.Add("Text", "x30 y94 w680 h36", BuildRemoteHelpStatusLine(cfg, state))
    Theme.RegisterControl(helpGui, statusCtrl, "Text", "tabMuted")

    RefreshRemoteHelp(*) {
        if WinExist("ahk_id " helpGui.Hwnd) {
            statusCtrl.Value := BuildRemoteHelpStatusLine(cfg, state)
            if (helpGui.HasOwnProp("_onThemeRefresh") && helpGui._onThemeRefresh)
                try helpGui._onThemeRefresh.Call()
        }
    }
    if IsObject(state)
        state.refreshHelpFn := RefreshRemoteHelp

    AddHelpGuideEdit(helpGui, 30, 136, 680, 334, GetRemoteSetupGuideText())

    ; --- TAB 3: SEARCHABLE REMOTE TRAY & HELP TOPICS ---
    tabs.UseTab(3)
    helpGui.SetFont("s10 w700 norm", Theme.UiFont)
    Theme.RegisterControl(helpGui, helpGui.Add("Text", "x30 y94 w470 h22", "Remote Tray Menus, LAN/WAN Relay & HUD Reference:"), "Text", "tabText")
    helpGui.SetFont("s9 w400 norm", Theme.UiFont)
    lblRemCount := helpGui.Add("Text", "x510 y94 w200 h22 Right", "")
    Theme.RegisterControl(helpGui, lblRemCount, "Text", "tabMuted")

    ddlRemScope := helpGui.Add("DropDownList", "x30 y122 w230 Choose1", ["All Remote Help", "HUD", "Tray", "Remote", "Features", "Shortcuts"])
    Theme.RegisterControl(helpGui, ddlRemScope, "DropDownList")
    btnQuickConn := helpGui.Add("Button", "x272 y121 w138 h26", "Connection")
    btnQuickPtr := helpGui.Add("Button", "x420 y121 w138 h26", "Mute / Cough")
    btnQuickHud := helpGui.Add("Button", "x568 y121 w142 h26", "HUD Look")
    for bq in [btnQuickConn, btnQuickPtr, btnQuickHud]
        Theme.RegisterControl(helpGui, bq, "Button", "tabButton")

    lbRemItems := helpGui.Add("ListBox", "x30 y156 w270 h314 +0x0100")
    Theme.RegisterControl(helpGui, lbRemItems, "ListBox")
    edRemTopicDetail := AddHelpGuideEdit(helpGui, 312, 156, 398, 274, "")
    btnRemTryTopic := AddThemedCtrl(helpGui, "Button", "x312 y436 w398 h34", "Open Connection & Pairing...", "Button", "tabButton")

    remResults := []
    ShowRemSearchSelection(*) {
        idx := lbRemItems.Value
        if (idx >= 1 && idx <= remResults.Length) {
            cur := remResults[idx]
            edRemTopicDetail.Value := BuildHelpEntryDetailText(cur)
            act := (cur.HasOwnProp("jumpAction") && cur.jumpAction != "") ? cur.jumpAction : "rem:conn"
            btnRemTryTopic.Text := IsSet(GetHelpJumpActionLabel) ? GetHelpJumpActionLabel(act, true) : "Open Connection & Pairing..."
        } else {
            edRemTopicDetail.Value := "No Remote help topics matched '" edRemSearch.Value "'. Clear the filter or try 'dual deck', 'scenario', 'ndi', 'qr', 'gestures', 'alerts', 'capture', 'cough', or 'tray'."
        }
    }
    btnRemTryTopic.OnEvent("Click", (*) => (
        idx := lbRemItems.Value,
        act := (idx >= 1 && idx <= remResults.Length && remResults[idx].HasOwnProp("jumpAction") && remResults[idx].jumpAction != "") ? remResults[idx].jumpAction : "rem:conn",
        IsSet(ExecuteHelpJumpAction) ? ExecuteHelpJumpAction(act, cfg, state, true) : ShowRemoteConnectionUI(cfg, state, false)
    ))

    RunRemoteHelpSearch(*) {
        catArg := (ddlRemScope.Text = "All Remote Help") ? "All" : ddlRemScope.Text
        remResults := SearchHelpEntries(edRemSearch.Value, catArg, true)
        lblRemCount.Value := remResults.Length (remResults.Length = 1 ? " match" : " matches")
        PopulateHelpListBox(lbRemItems, remResults, true)
        ShowRemSearchSelection()
    }

    OnRemoteSearchChange(*) {
        if (Trim(edRemSearch.Value) != "" && tabs.Value != 3)
            tabs.Choose(3)
        RunRemoteHelpSearch()
    }
    edRemSearch.OnEvent("Change", OnRemoteSearchChange)
    ddlRemScope.OnEvent("Change", RunRemoteHelpSearch)
    lbRemItems.OnEvent("Change", ShowRemSearchSelection)
    btnRemClear.OnEvent("Click", (*) => (edRemSearch.Value := "", ddlRemScope.Choose(1), RunRemoteHelpSearch()))
    btnQuickConn.OnEvent("Click", (*) => (edRemSearch.Value := "connect", ddlRemScope.Choose(1), RunRemoteHelpSearch()))
    btnQuickPtr.OnEvent("Click", (*) => (edRemSearch.Value := "cough", ddlRemScope.Choose(1), RunRemoteHelpSearch()))
    btnQuickHud.OnEvent("Click", (*) => (edRemSearch.Value := "appearance", ddlRemScope.Choose(1), RunRemoteHelpSearch()))
    RunRemoteHelpSearch()

    tabs.UseTab()

    helpGui._onThemeRefresh := (*) => (
        WinExist("ahk_id " helpGui.Hwnd) ? ApplyDiagramBitmap(picRemHud, BuildRemoteHudDiagramBitmap(cfg, selectedRemIdx, 680, 194)) : 0
    )

    helpGui.SetFont("s9 w400 norm", Theme.UiFont)
    btnConn := AddThemedCtrl(helpGui, "Button", "x14 y494 w172 h34", "Change Connection...", "Button", "accent")
    btnKey := AddThemedCtrl(helpGui, "Button", "x198 y494 w164 h34", "Change Mute Key...")
    btnSc := AddThemedCtrl(helpGui, "Button", "x374 y494 w174 h34", "Edit App Shortcuts...")
    btnClose := AddThemedCtrl(helpGui, "Button", "x590 y494 w136 h34 Default", "Close")

    btnConn.OnEvent("Click", (*) => ShowRemoteConnectionUI(cfg, state, false))
    btnKey.OnEvent("Click", (*) => ChangeRemotePointerKeyUI(cfg, state))
    btnSc.OnEvent("Click", (*) => ChangeRemoteAppHotkeysUI(cfg, state))
    BindRemoteDialogClose(helpGui, "RemoteHelpWindow", false, (*) => (
        (IsObject(state) && state.HasOwnProp("refreshHelpFn")) ? (state.refreshHelpFn := "") : 0,
        helpGui._onThemeRefresh := ""
    ), btnClose)

    WindowFit.RegisterAnchor(helpGui, edRemSearch, {W: 1})
    WindowFit.RegisterAnchor(helpGui, btnRemClear, {R: 1})
    WindowFit.RegisterAnchor(helpGui, tabs, {W: 1, H: 1})
    WindowFit.RegisterAnchor(helpGui, btnConn, {FX: 0.0, FW: 0.25, B: 1})
    WindowFit.RegisterAnchor(helpGui, btnKey, {FX: 0.25, FW: 0.25, B: 1})
    WindowFit.RegisterAnchor(helpGui, btnSc, {FX: 0.50, FW: 0.25, B: 1})
    WindowFit.RegisterAnchor(helpGui, btnClose, {FX: 0.75, FW: 0.25, B: 1})
    WindowFit.Show(helpGui, "w740 h540 Center")
    btnClose.Focus()
    return helpGui
}

RunRemoteConnectionTracer(host, port := 4456, state := "") {
    steps := []
    h := Trim(String(host))
    isBridge := (IsObject(state) && state.HasOwnProp("usingBridge") && state.usingBridge)
    isConn := (IsObject(state) && state.HasOwnProp("connStatus") && state.connStatus = "connected")
    isObs := (IsObject(state) && state.HasOwnProp("obsConnected") && state.obsConnected)
    steps.Push({ step: "1. Host / mDNS", ok: (h != ""), detail: (h != "") ? h : "No host configured" })
    steps.Push({ step: "2. UDP :4457 Discovery", ok: true, detail: "LAN broadcast listener ready" })
    tcpOk := (h = "127.0.0.1" || h = "localhost") ? IsLocalTcpPortListening(port) : (isBridge && isConn)
    steps.Push({ step: "3. Bridge TCP :" port, ok: tcpOk, detail: tcpOk ? "Port reachable" : "Not reachable / check firewall" })
    authOk := isConn && (isBridge || isObs)
    roleRaw := (IsObject(state) && state.HasOwnProp("remoteRole") && state.remoteRole != "") ? state.remoteRole : ((IsObject(state) && state.HasOwnProp("activeRole") && state.activeRole != "") ? state.activeRole : "")
    roleLbl := (roleRaw != "") ? (" (" roleRaw ")") : ""
    steps.Push({ step: "4. Auth & Role", ok: authOk, detail: authOk ? ("Authenticated" roleLbl) : "Pending pairing code" })
    obsOk := isObs
    steps.Push({ step: "5. OBS / Mic", ok: obsOk, detail: obsOk ? "OBS connected" : "OBS offline or bridged" })
    return steps
}

ShowRemoteTracerSummary(cfg, state := "", *) {
    h := IsObject(cfg) && cfg.HasOwnProp("HostAddress") ? cfg.HostAddress : ""
    bp := (IsObject(cfg) && cfg.HasOwnProp("BridgePort") && IsInteger(cfg.BridgePort)) ? Integer(cfg.BridgePort) : 4456
    steps := RunRemoteConnectionTracer(h, bp, state)
    out := ""
    for _, st in steps
        out .= (st.ok ? "[OK] " : "[WAIT] ") st.step ": " st.detail "`r`n"
    ShowCaptureSafeMicroToast(Trim(out, "`r`n"), 5500)
}

ShowRemoteFirstRunWizard(cfg, state := "", *) {
    dlgRes := CreateThemedRemoteDialog("RemoteFirstRunWizard", "PresenterSync Remote - Quick Start", 18, 14, false)
    if IsObject(dlgRes.existing)
        return dlgRes.existing
    dlg := dlgRes.gui
    dlg.SetFont("s11 w700", Theme.UiFont)
    Theme.RegisterControl(dlg, dlg.Add("Text", "xm w420", "3-Step Remote Setup"), "Text")
    dlg.SetFont("s9 w400", Theme.UiFont)
    Theme.RegisterControl(dlg, dlg.Add("Text", "xm y+10 w420", "1. Pair in seconds via Android Phone (QR), QR Image, or LAN/WAN Connection Settings."), "Text")
    Theme.RegisterControl(dlg, dlg.Add("Text", "xm y+6 w420", "2. Drag the floating Mic Pill anywhere — even onto Monitor 2."), "Text")
    Theme.RegisterControl(dlg, dlg.Add("Text", "xm y+6 w420", "3. Right-click or middle-click the Pill for Quick Deck & Slide controls."), "Text")
    btnConn := dlg.Add("Button", "xm y+14 w142 h30 Default", "Open Connection Setup")
    btnImportWizQr := dlg.Add("Button", "x+6 yp w122 h30", "Import QR Image...")
    btnPairPhoneWiz := dlg.Add("Button", "x+6 yp w144 h30", "Pair via Android Phone")
    btnOk := dlg.Add("Button", "xm y+8 w420 h28", "Done")
    Theme.RegisterControl(dlg, btnConn, "Button", "accent")
    Theme.RegisterControl(dlg, btnImportWizQr, "Button")
    Theme.RegisterControl(dlg, btnPairPhoneWiz, "Button")
    Theme.RegisterControl(dlg, btnOk, "Button")
    CloseWizard := BindRemoteDialogClose(dlg, "RemoteFirstRunWizard", false, "", btnOk)
    btnConn.OnEvent("Click", (*) => (CloseWizard(), ShowRemoteConnectionUI(cfg, state, false)))
    btnImportWizQr.OnEvent("Click", (*) => _ImportQrFromWizard(dlg, CloseWizard, cfg, state))
    btnPairPhoneWiz.OnEvent("Click", (*) => ShowRemoteBridgePairDialog(cfg, state, (*) => (
        CloseWizard(),
        ResetAndReconnectRemoteSession(cfg, state)
    )))
    WindowFit.RegisterAnchor(dlg, btnConn, {FX: 0.0, FW: 0.34, B: 1})
    WindowFit.RegisterAnchor(dlg, btnImportWizQr, {FX: 0.34, FW: 0.30, B: 1})
    WindowFit.RegisterAnchor(dlg, btnPairPhoneWiz, {FX: 0.64, FW: 0.36, B: 1})
    WindowFit.RegisterAnchor(dlg, btnOk, {W: 1, B: 1})
    WindowFit.Show(dlg, "AutoSize Center")
    return dlg
}

_ImportQrFromWizard(dlg, closeFn, cfg, state) {
    imgPath := FileSelect(1, "", "Select PresenterSync Pairing QR Image", "Images (*.png; *.jpg; *.jpeg; *.bmp)")
    if (imgPath = "")
        return
    dec := QrCode.DecodeFromFile(imgPath)
    if (!dec.ok || dec.text = "") {
        MsgBox("Could not find a readable PresenterSync QR code inside:`n" imgPath "`n`n(" (dec.HasOwnProp("error") ? dec.error : "Decode error") ")", "QR Import Failed", "Icon!")
        return
    }
    parsed := ParsePairingUri(dec.text)
    if (!parsed.ok) {
        MsgBox("Decoded QR code is not a recognized PresenterSync pairing link or code:`n`n" SubStr(dec.text, 1, 140), "Unrecognized QR Payload", "Icon!")
        return
    }
    wantInternet := (parsed.HasOwnProp("mode") && parsed.mode = "internet") || (parsed.host = "" && parsed.wanCode != "")
    newUuid := (parsed.HasOwnProp("hostUuid") && Trim(parsed.hostUuid) != "") ? Trim(parsed.hostUuid) : ""
    isNewHostTarget := (newUuid != "" && cfg.PairedHostUuid != "" && StrLower(Trim(cfg.PairedHostUuid)) != StrLower(newUuid))
        || (newUuid = "" && parsed.wanCode != "" && cfg.InternetPairingCode != "" && StrUpper(Trim(parsed.wanCode)) != StrUpper(Trim(cfg.InternetPairingCode)))
        || (newUuid = "" && parsed.host != "" && cfg.HostAddress != "" && StrLower(Trim(parsed.host)) != StrLower(Trim(cfg.HostAddress)))
    if (isNewHostTarget && (!parsed.HasOwnProp("obsPass") || parsed.obsPass = "")) {
        cfg.ObsPassword := ""
        cfg.SessionToken := ""
        cfg.DirectObsFallbackAllowed := false
    }
    if (newUuid != "")
        cfg.PairedHostUuid := newUuid
    else if (isNewHostTarget)
        cfg.PairedHostUuid := ""
    cfg.NetworkMode := wantInternet ? "Internet" : "LAN"
    if (parsed.host != "")
        cfg.HostAddress := parsed.host
    if (IsInteger(parsed.bridgePort) && Integer(parsed.bridgePort) > 0)
        cfg.BridgePort := String(Integer(parsed.bridgePort))
    if (IsInteger(parsed.obsPort) && Integer(parsed.obsPort) > 0)
        cfg.HostPort := String(Integer(parsed.obsPort))
    if (parsed.code != "")
        cfg.SessionPairingCode := parsed.code
    if (parsed.wanCode != "")
        cfg.InternetPairingCode := parsed.wanCode
    if (parsed.HasOwnProp("relayBaseUrl") && parsed.relayBaseUrl != "")
        cfg.RelayBaseUrl := NormalizeRelayBaseUrl(parsed.relayBaseUrl)
    if (parsed.HasOwnProp("obsPass") && parsed.obsPass != "")
        cfg.ObsPassword := parsed.obsPass
    cfg.FirstRun := false

    canWanAutoBootstrap := (parsed.code != "" && cfg.EnableRelayEncryption)
    needsPw := wantInternet && parsed.HasOwnProp("requiresRelayPassword") && parsed.requiresRelayPassword && cfg.ObsPassword = "" && !canWanAutoBootstrap
    if (!wantInternet && parsed.code != "") {
        autoPair := PairRemoteWithHostBridge(cfg.HostAddress, cfg.BridgePort, parsed.code, cfg.DeviceId, GetRemoteDisplayDeviceName(cfg))
        if (autoPair.ok) {
            if (autoPair.HasOwnProp("hostsCsv") && autoPair.hostsCsv != "")
                cfg.HostAddress := autoPair.hostsCsv
            cfg.SessionToken := autoPair.sessionToken
            allowDirect := autoPair.HasOwnProp("allowDirectObsFallback") ? !!autoPair.allowDirectObsFallback : false
            cfg.DirectObsFallbackAllowed := allowDirect
            cfg.ObsPassword := (allowDirect && autoPair.HasOwnProp("obsPassword") && autoPair.obsPassword != "") ? autoPair.obsPassword : ""
            if (autoPair.HasOwnProp("hostUuid") && autoPair.hostUuid != "")
                cfg.PairedHostUuid := autoPair.hostUuid
            SaveRemoteConnectionSettingsToIni(cfg)
            if IsObject(closeFn)
                closeFn()
            ResetAndReconnectRemoteSession(cfg, state)
            TrayTip("Paired via QR image and connecting...", "QR Imported", 1)
            return
        }
    }
    SaveRemoteConnectionSettingsToIni(cfg)
    if IsObject(closeFn)
        closeFn()
    if (!needsPw && wantInternet && cfg.InternetPairingCode != "" && (cfg.ObsPassword != "" || canWanAutoBootstrap)) {
        ResetAndReconnectRemoteSession(cfg, state)
        TrayTip("Cross-network WAN QR imported and connecting...", "QR Imported", 1)
        return
    }
    ShowRemoteConnectionUI(cfg, state, false)
    if (needsPw)
        TrayTip("Cross-network QR imported — enter your Relay Password in Connection Setup and click Save & Reconnect.", "QR Imported", 1)
    else
        TrayTip("Pairing QR imported! Review fields and click Save & Reconnect.", "QR Imported", 1)
}

StopActiveRemoteBridgePairReceiver(state := "") {
    if (IsObject(state) && state.HasOwnProp("_activeBridgePairSession") && IsObject(state._activeBridgePairSession)) {
        try state._activeBridgePairSession.Stop("stopped")
        state._activeBridgePairSession := ""
    }
}

ResetAndReconnectRemoteSession(cfg, state) {
    if (!IsObject(cfg) || !IsObject(state))
        return
    StopRemoteSessionTimers(state, true)
    state.animSeq += 1
    state.connGen += 1
    CloseRemoteWebSocket(state, false)
    state.obsConnected := false
    state.usingBridge := false
    state.usingDirectObsFallback := false
    state.connStatus := "searching"
    state.activeHost := ""
    state.candidateIndex := 1
    state.usingRelayFallback := false
    state.candidates := []
    RefreshRemoteMicHudAlpha(cfg, state)
    state.NotifyTrayStatus()
    SetTimer state.reconnectTimerFn, -20
}

ShowRemoteBridgePairDialog(cfg, state, onAppliedFn := "") {
    existing := Theme.FocusExistingWindow("RemoteBridgePairDialog")
    if (IsObject(existing))
        return existing
    StopActiveRemoteBridgePairReceiver(state)
    sess := BridgePairReceiverSession()
    if (IsObject(state))
        state._activeBridgePairSession := sess

    bDlgRes := CreateThemedRemoteDialog("RemoteBridgePairDialog", "Pair via Android Phone", 16, 12, false)
    if (IsObject(bDlgRes.existing))
        return bDlgRes.existing
    bDlg := bDlgRes.gui
    try ApplyWindowCaptureAffinity(bDlg.Hwnd)
    bDlg._hBmp := 0
    bDlg._cntFn := ""
    bDlg._closed := false

    CleanupBridgeDlg(reason := "cancelled", *) {
        if (bDlg._closed)
            return
        bDlg._closed := true
        if (IsObject(bDlg._cntFn)) {
            try SetTimer(bDlg._cntFn, 0)
            bDlg._cntFn := ""
        }
        try sess.Stop(reason)
        if (IsObject(state) && state.HasOwnProp("_activeBridgePairSession") && state._activeBridgePairSession == sess)
            state._activeBridgePairSession := ""
        if (bDlg._hBmp) {
            try DllCall("DeleteObject", "Ptr", bDlg._hBmp)
            bDlg._hBmp := 0
        }
        Theme.UnregisterWindow(bDlg, "RemoteBridgePairDialog")
        bDlg.Destroy()
    }

    onReceivedPayload(sanitized) {
        if (bDlg._closed)
            return
        applyRes := ApplyBridgeRelayHandoffToRemote(cfg, sanitized,
            (host, bPort, code, devId) => PairRemoteWithHostBridge(host, bPort, code, devId, GetRemoteDisplayDeviceName(cfg)))
        SaveRemoteConnectionSettingsToIni(cfg)
        CleanupBridgeDlg("consumed")
        if (IsObject(onAppliedFn))
            try onAppliedFn.Call(cfg, sanitized, applyRes)
    }

    onSessionClosed(reason) {
        if (!bDlg._closed && reason = "expired") {
            try SetTimer((*) => CleanupBridgeDlg("expired"), -1)
        }
    }

    started := sess.Start(onReceivedPayload, onSessionClosed, 120)
    if (!started.ok) {
        Theme.UnregisterWindow(bDlg, "RemoteBridgePairDialog")
        bDlg.Destroy()
        if (IsObject(state))
            state._activeBridgePairSession := ""
        MsgBox("Could not start local pairing receiver: " started.error "`n`nUse Import QR Image or Manual Setup instead.", "Bridge Receiver Error", "Icon!")
        return ""
    }

    ipListTxt := ""
    for idx, ip in started.ips
        ipListTxt .= (idx > 1 ? ", " : "") ip

    bDlg.SetFont("s10.5 w700", Theme.UiFont)
    lblBridgeTitle := bDlg.Add("Text", "xm w360 Center", "Scan from PresenterSync on Android")
    Theme.RegisterControl(bDlg, lblBridgeTitle, "Text")
    bDlg.SetFont("s9 w400", Theme.UiFont)
    lblBridgeSub := bDlg.Add("Text", "xm y+4 w360 Center", "In Android Connection Settings -> Pair a Windows Remote, scan this QR:")
    Theme.RegisterControl(bDlg, lblBridgeSub, "Text", "muted")

    qrRes := QrCode.BuildHBitmap(started.uri, 220)
    picBridgeQr := ""
    if (IsObject(qrRes) && qrRes.hBitmap) {
        bDlg._hBmp := qrRes.hBitmap
        picBridgeQr := bDlg.Add("Picture", "x" (16 + 70) " y+10 w220 h220", "HBITMAP:*" bDlg._hBmp)
    }
    bDlg.SetFont("s9 w600", Theme.UiFont)
    lblTimer := bDlg.Add("Text", "xm y+10 w360 Center", "Listening on " ipListTxt " :" started.port " • Expires in 120s")
    Theme.RegisterControl(bDlg, lblTimer, "Text")
    bDlg.SetFont("s8.5 w400", Theme.UiFont)
    lblHint := bDlg.Add("Text", "xm y+4 w360 Center", "Single-use 128-bit nonce. If blocked by Windows Firewall or guest Wi-Fi, use Import QR Image or Manual Code.")
    Theme.RegisterControl(bDlg, lblHint, "Text", "muted")
    btnCancel := bDlg.Add("Button", "xm y+10 w360 h28", "Cancel")
    Theme.RegisterControl(bDlg, btnCancel, "Button")

    updateTick(*) {
        if (bDlg._closed || !sess.running) {
            if (IsObject(bDlg._cntFn))
                try SetTimer(bDlg._cntFn, 0)
            return
        }
        rem := sess.RemainingSeconds()
        lblTimer.Value := "Listening on " ipListTxt " :" started.port " • Expires in " rem "s"
        if (rem <= 0)
            CleanupBridgeDlg("expired")
    }
    bDlg._cntFn := updateTick
    SetTimer(updateTick, 1000)

    btnCancel.OnEvent("Click", (*) => CleanupBridgeDlg("cancelled"))
    bDlg.OnEvent("Close", (*) => CleanupBridgeDlg("cancelled"))
    bDlg.OnEvent("Escape", (*) => CleanupBridgeDlg("cancelled"))
    WindowFit.RegisterAnchor(bDlg, lblBridgeTitle, {W: 1})
    WindowFit.RegisterAnchor(bDlg, lblBridgeSub, {W: 1})
    if (IsObject(picBridgeQr))
        WindowFit.RegisterAnchor(bDlg, picBridgeQr, {CX: 1})
    WindowFit.RegisterAnchor(bDlg, lblTimer, {W: 1})
    WindowFit.RegisterAnchor(bDlg, lblHint, {W: 1})
    WindowFit.RegisterAnchor(bDlg, btnCancel, {W: 1, B: 1})
    WindowFit.Show(bDlg, "AutoSize Center CaptureSafe")
    return bDlg
}

ShowRemoteAboutUI(cfg := "", state := "", *) {
    dlgRes := CreateThemedRemoteDialog("AboutRemoteWindow", "About PresenterSync Remote", 18, 16, false)
    if IsObject(dlgRes.existing)
        return dlgRes.existing
    aboutGui := dlgRes.gui

    iconSource := A_IsCompiled ? A_ScriptFullPath : (FileExist(A_ScriptDir "\assets\PresenterSyncRemote.ico") ? A_ScriptDir "\assets\PresenterSyncRemote.ico" : A_ScriptDir "\..\assets\PresenterSyncRemote.ico")
    picAbout := ""
    if FileExist(iconSource)
        picAbout := aboutGui.Add("Picture", "x203 y16 w64 h64", iconSource)

    aboutGui.SetFont("s16 w700 norm", Theme.UiFont)
    lblAboutTitle := AddThemedCtrl(aboutGui, "Text", "x20 y88 w430 h30 Center", "PresenterSync Remote")

    aboutGui.SetFont("s10 w700 norm", Theme.UiFont)
    lblAboutVer := AddThemedCtrl(aboutGui, "Text", "x20 y120 w430 h20 Center", "Version " UIConstants.APP_VERSION "  -  Remote Companion Edition", "Text", "accent")

    aboutGui.SetFont("s9 w400 norm", Theme.UiFont)
    lblAboutSub := AddThemedCtrl(aboutGui, "Text", "x20 y142 w430 h20 Center", "Grouped Mic + Scene Companion for Smart Boards & Secondary PCs", "Text", "muted")

    aboutGui.SetFont("s9 w600 norm", Theme.UiFont)
    lblAboutAuth := AddThemedCtrl(aboutGui, "Text", "x20 y164 w430 h18 Center", "Created by Saabith Jiffry")

    aboutGui.SetFont("s9 w700 norm", Theme.UiFont)
    lblAboutCaps := AddThemedCtrl(aboutGui, "Text", "x20 y192 w430 h18", "Included Remote Companion Capabilities & Scope:")

    aboutGui.SetFont("s9 w400 norm", Theme.UiFont)
    remCapsText := "Streamlined companion engineered for Smart Boards & secondary PCs.`r`n`r`n"
        . "WHAT REMOTE INCLUDES:`r`n"
        . "• Grouped Mic & Scene HUD: LIVE/MUTED core Mic pill (optional Scene HUD + 1-click Disable All Extra HUDs), 4-Gesture Indicator Selector (amber/cyan hold rings + drag safety), Staged Scene Reset, Virtual Desktop visibility, and 1-click Bring HUD to Front / Restart Pill.`r`n"
        . "• Multi-Monitor Safety & Universal Privacy: Single-monitor alert clamping (zero extended-display bleed), Master + 7 per-category Alert toggles (incl. Audio Clipping & Recording Reminders), optional Stage Countdown Timer banner, Test Alert Sandbox, automatic fullscreen-slide topmost watchdog, and live Universal 'Exclude HUDs & Windows from Screen Capture' toggle.`r`n"
        . "• 1-Click QR, Bridge & Failover Parity: Single-click Tray open, Android-as-Bridge QR pairing, Gallery QR import, Classroom UDP :4457 scan, AES-256-GCM WAN Relay, Direct OBS :4455 failover w/ :4456 auto-repromotion, Touch Quick Deck, Synced Stage Timer, Stage Nudge, and Feed Corrupted / Dead-Air / Clipping banners.`r`n"
        . "• Dual-Deck Sync Role Routing: Assign Deck A / Deck B / All / Local Dual (POWERPNT.EXE /x or browser/PDF) with bidirectional slide_sync echo-loop shielding and NDI-over-Gigabit LAN readiness.`r`n"
        . "• Clicker, Portable JSON, RBAC & Always-Interactive Updater: Cough Hold (>= 350ms), Push-to-Talk, Zero-Secret JSON Settings Export/Import, RBAC guardrails, 0.25x-5.0x scale, Dark/Light/System themes & Always-Interactive Dual-Channel Stable/Nightly SHA-256 updater."
    edAboutCaps := AddHelpGuideEdit(aboutGui, 20, 214, 430, 214, remCapsText)

    aboutGui.SetFont("s9 w400 norm", Theme.UiFont)
    isNightlyChan := (IsObject(cfg) && cfg.HasOwnProp("UpdateChannel") && StrLower(cfg.UpdateChannel) = "nightly")
    lblUpdChan := AddThemedCtrl(aboutGui, "Text", "x20 y438 w106 h22", "Update Channel:")
    ddlUpdChan := aboutGui.Add("DropDownList", "x130 y435 w150 Choose" (isNightlyChan ? 2 : 1), ["Stable Release", "Nightly Release"])
    Theme.RegisterControl(aboutGui, ddlUpdChan, "DropDownList")
    lblNightlyWarn := aboutGui.Add("Text", "x20 y464 w430 h28" (isNightlyChan ? "" : " Hidden"), "Warning: Nightly builds come from latest main (dist/), are not finalized stable releases, and features may be unstable.")
    lblNightlyWarn.SetFont("s8 w600 norm", Theme.UiFont)
    Theme.RegisterControl(aboutGui, lblNightlyWarn, "Text", "warning")
    _OnRemoteChannelChanged(*) {
        isN := (ddlUpdChan.Value == 2)
        lblNightlyWarn.Visible := isN
        if IsObject(cfg) {
            cfg.UpdateChannel := isN ? "Nightly" : "Stable"
            try cfg.Write("Settings", "UpdateChannel", cfg.UpdateChannel)
        }
    }
    ddlUpdChan.OnEvent("Change", _OnRemoteChannelChanged)

    aboutGui.SetFont("s9 w400 norm", Theme.UiFont)
    gitBtn := AddThemedCtrl(aboutGui, "Button", "x20 y496 w208 h30", "GitHub Repo")
    gitBtn.OnEvent("Click", (*) => Run("https://github.com/SaabithJiffry/PresenterSync/"))

    updBtn := AddThemedCtrl(aboutGui, "Button", "x242 y496 w208 h30", "Check / Refresh Updates")
    updBtn.OnEvent("Click", (*) => CheckForUpdates(UIConstants.APP_VERSION, "", false, "PresenterSync_Remote.exe", cfg))

    helpBtn := AddThemedCtrl(aboutGui, "Button", "x20 y534 w208 h30", "Open Help Guide")
    closeBtn := AddThemedCtrl(aboutGui, "Button", "x242 y534 w208 h30 Default", "Close")
    CloseAbout := BindRemoteDialogClose(aboutGui, "AboutRemoteWindow", false, "", closeBtn)
    if IsObject(cfg)
        helpBtn.OnEvent("Click", (*) => (CloseAbout(), ShowRemoteHelpUI(cfg, state)))
    else
        helpBtn.Enabled := false

    vaultExtraH := 0
    if (IsSet(ArcadeVault) && IsObject(cfg))
        vaultExtraH := ArcadeVault.AttachAboutVaultSection(aboutGui, cfg, state, 20, 570, 430, true)

    if (IsObject(picAbout))
        WindowFit.RegisterAnchor(aboutGui, picAbout, {CX: 1})
    WindowFit.RegisterAnchor(aboutGui, lblAboutTitle, {W: 1})
    WindowFit.RegisterAnchor(aboutGui, lblAboutVer, {W: 1})
    WindowFit.RegisterAnchor(aboutGui, lblAboutSub, {W: 1})
    WindowFit.RegisterAnchor(aboutGui, lblAboutAuth, {W: 1})
    WindowFit.RegisterAnchor(aboutGui, lblAboutCaps, {W: 1})
    WindowFit.RegisterAnchor(aboutGui, edAboutCaps, {W: 1, H: 1})
    WindowFit.RegisterAnchor(aboutGui, lblUpdChan, {B: 1})
    WindowFit.RegisterAnchor(aboutGui, ddlUpdChan, {B: 1})
    WindowFit.RegisterAnchor(aboutGui, lblNightlyWarn, {W: 1, B: 1})
    WindowFit.RegisterAnchor(aboutGui, gitBtn, {FX: 0.0, FW: 0.5, B: 1})
    WindowFit.RegisterAnchor(aboutGui, updBtn, {FX: 0.5, FW: 0.5, B: 1})
    WindowFit.RegisterAnchor(aboutGui, helpBtn, {FX: 0.0, FW: 0.5, B: 1})
    WindowFit.RegisterAnchor(aboutGui, closeBtn, {FX: 0.5, FW: 0.5, B: 1})
    WindowFit.Show(aboutGui, "w470 h" (580 + vaultExtraH) " Center")
    closeBtn.Focus()
    return aboutGui
}

ShowRemoteConnectionUI(cfg, state, isInitialBoot := false) {
    if (!isInitialBoot && IsObject(cfg) && cfg.HasOwnProp("KioskPin") && Trim(cfg.KioskPin) != "") {
        ib := PromptKioskPinModal("Enter Kiosk PIN to unlock Remote Connection Settings:", "PresenterSync Kiosk Lock")
        if (ib.Result != "OK" || Trim(ib.Value) !== Trim(cfg.KioskPin)) {
            ShowCaptureSafeMicroToast("Incorrect Kiosk PIN", 2000)
            return ""
        }
    }
    dlgRes := CreateThemedRemoteDialog("OBS Remote Connection", "OBS Remote Connection", 20, 16, true)
    if IsObject(dlgRes.existing)
        return dlgRes.existing
    dlg := dlgRes.gui
    dlg._testSeq := 0
    dlg._testWs := ""
    dlg._testTimer := ""

    dlg.SetFont("s10 w600", Theme.UiFont)
    AddThemedCtrl(dlg, "Text", "xm w360", "Quick Pair (Recommended)")
    dlg.SetFont("s9 w400", Theme.UiFont)
    AddThemedCtrl(dlg, "Text", "xm w360 y+4", "In Android Remote -> Connection Settings -> Pair a Windows Remote, then scan:", "Text", "muted")
    btnPairPhone := dlg.Add("Button", "xm y+6 w360 h28", "Pair via Android Phone (QR Handoff)")
    Theme.RegisterControl(dlg, btnPairPhone, "Button", "accent")
    btnImportQr := dlg.Add("Button", "xm y+6 w176 h26", "Import QR Image...")
    btnPasteUri := dlg.Add("Button", "x+8 yp w176 h26", "Paste Pairing URI")
    Theme.RegisterControl(dlg, btnImportQr, "Button")
    Theme.RegisterControl(dlg, btnPasteUri, "Button")

    ; Prominent Master Alert Notifications Switch (Main Display Only; synced live with Tray & Pill menu)
    dlg.SetFont("s9 w600", Theme.UiFont)
    AddThemedCtrl(dlg, "Text", "xm w360 y+10", "Alert Notifications (Main Display Only):")
    dlg.SetFont("s9 w400", Theme.UiFont)
    masterAlertsOn := !cfg.HasOwnProp("EnableAlertNotifications") || cfg.EnableAlertNotifications
    chkAlertsMaster := AddThemedCtrl(dlg, "Checkbox", "xm w360 y+4" (masterAlertsOn ? " Checked" : ""), "Enable Alert Notifications (Pop-ups; never hides Mute pill)")
    chkAlertMutedVoice := AddThemedCtrl(dlg, "Checkbox", "xm w176 y+4" ((!cfg.HasOwnProp("AlertMicMutedVoice") || cfg.AlertMicMutedVoice) ? " Checked" : ""), "Mic Muted Voice")
    chkAlertDeadAir := AddThemedCtrl(dlg, "Checkbox", "x+8 yp w176" ((!cfg.HasOwnProp("AlertDeadAirMic") || cfg.AlertDeadAirMic) ? " Checked" : ""), "Dead-Air / No Signal")
    chkAlertFeed := AddThemedCtrl(dlg, "Checkbox", "xm w176 y+4" ((!cfg.HasOwnProp("AlertFeedHealth") || cfg.AlertFeedHealth) ? " Checked" : ""), "Feed Frozen / Lost")
    chkAlertVer := AddThemedCtrl(dlg, "Checkbox", "x+8 yp w176" ((!cfg.HasOwnProp("AlertVersionMismatch") || cfg.AlertVersionMismatch) ? " Checked" : ""), "Version Mismatch")
    chkAlertNudges := AddThemedCtrl(dlg, "Checkbox", "xm w176 y+4" ((!cfg.HasOwnProp("AlertStageNudges") || cfg.AlertStageNudges) ? " Checked" : ""), "Manual Stage Nudges")
    chkAlertClipping := AddThemedCtrl(dlg, "Checkbox", "x+8 yp w176" ((!cfg.HasOwnProp("AlertAudioClipping") || cfg.AlertAudioClipping) ? " Checked" : ""), "Audio Clipping (0 dBFS)")
    chkAlertRecRem := AddThemedCtrl(dlg, "Checkbox", "xm w176 y+4" ((!cfg.HasOwnProp("AlertRecReminder") || cfg.AlertRecReminder) ? " Checked" : ""), "Rec Paused / Not Rec")
    chkAlertStageTmr := AddThemedCtrl(dlg, "Checkbox", "x+8 yp w176" ((!cfg.HasOwnProp("AlertStageTimer") || cfg.AlertStageTimer) ? " Checked" : ""), "Stage Timer Warnings")
    UpdateAlertChecks(*) {
        en := !!chkAlertsMaster.Value
        for _, cBox in [chkAlertMutedVoice, chkAlertDeadAir, chkAlertFeed, chkAlertVer, chkAlertNudges, chkAlertClipping, chkAlertRecRem, chkAlertStageTmr]
            cBox.Enabled := en
    }
    OnMasterAlertsToggle(*) {
        ToggleRemoteAlertNotifications(cfg, state, !!chkAlertsMaster.Value)
        UpdateAlertChecks()
    }
    chkAlertsMaster.OnEvent("Click", OnMasterAlertsToggle)
    UpdateAlertChecks()

    AddThemedCtrl(dlg, "Text", "xm w360 y+10 Center", "— Or Configure Manual LAN / WAN Details —", "Text", "muted")

    dlg.SetFont("s9 w600", Theme.UiFont)
    AddThemedCtrl(dlg, "Text", "xm w360 y+8", "Saved Host Profiles (Room Switching):")
    dlg.SetFont("s9 w400", Theme.UiFont)
    ddlProfiles := AddThemedCtrl(dlg, "DropDownList", "xm w210", [])
    btnSaveProf := AddThemedCtrl(dlg, "Button", "x+6 yp w72 h24", "Save Profile")
    btnDelProf := AddThemedCtrl(dlg, "Button", "x+6 yp w66 h24", "Delete")

    RefreshProfilesCombo(selectName := "") {
        ddlProfiles.Delete()
        names := []
        for _, p in LoadSavedHostProfiles(cfg)
            names.Push(p.name)
        if (names.Length > 0) {
            ddlProfiles.Add(names)
            if (selectName != "") {
                for idx, nm in names {
                    if (nm = selectName) {
                        ddlProfiles.Choose(idx)
                        break
                    }
                }
            }
        }
    }
    RefreshProfilesCombo()

    dlg.SetFont("s9 w600", Theme.UiFont)
    AddThemedCtrl(dlg, "Text", "xm w360 y+10", "Network Mode:")
    dlg.SetFont("s9 w400", Theme.UiFont)
    netChoice := (cfg.NetworkMode = "Internet") ? 2 : 1
    ddlNetMode := AddThemedCtrl(dlg, "DropDownList", "xm w360 Choose" netChoice, [
        "1: Same Router / Local Wi-Fi or Ethernet (LAN - Default)",
        "2: Different Networks / Over the Internet (WAN Relay)"
    ])

    dlg.SetFont("s9 w600", Theme.UiFont)
    lblSession := AddThemedCtrl(dlg, "Text", "xm w360 y+10", "Host Bridge Session Code (Multi-Remote / Auto-Find):")
    dlg.SetFont("s9 w400", Theme.UiFont)
    editSession := AddThemedCtrl(dlg, "Edit", "xm w170", cfg.SessionPairingCode)
    DllCall("SendMessage", "Ptr", editSession.Hwnd, "UInt", 0x1501, "Ptr", 1, "WStr", "e.g. K7M-9P2")
    editBridgePort := AddThemedCtrl(dlg, "Edit", "x+8 yp w54", cfg.BridgePort)
    btnPairCode := AddThemedCtrl(dlg, "Button", "x+8 yp w120 h24", "Pair by Code")
    dlg._pairedToken := cfg.SessionToken
    dlg._pairedCode := cfg.SessionPairingCode
    dlg._pairedHostUuid := cfg.HasOwnProp("PairedHostUuid") ? cfg.PairedHostUuid : ""
    dlg._pairedDirectObsAllowed := cfg.HasOwnProp("DirectObsFallbackAllowed") ? !!cfg.DirectObsFallbackAllowed : true

    dlg.SetFont("s9 w600", Theme.UiFont)
    lblPair := AddThemedCtrl(dlg, "Text", "xm w360 y+10", "Internet Pairing Code (Optional Fallback / WAN):")
    dlg.SetFont("s9 w400", Theme.UiFont)
    editPair := AddThemedCtrl(dlg, "Edit", "xm w360", cfg.InternetPairingCode)

    dlg.SetFont("s9 w600", Theme.UiFont)
    lblRelayUrl := AddThemedCtrl(dlg, "Text", "xm w360 y+8", "Relay Server URL (ntfy, default https://ntfy.sh):")
    dlg.SetFont("s9 w400", Theme.UiFont)
    editRelayUrl := AddThemedCtrl(dlg, "Edit", "xm w360", GetEffectiveRelayBaseUrl(cfg))
    DllCall("SendMessage", "Ptr", editRelayUrl.Hwnd, "UInt", 0x1501, "Ptr", 1, "WStr", "https://ntfy.sh")

    dlg.SetFont("s9 w600", Theme.UiFont)
    lblHost := AddThemedCtrl(dlg, "Text", "xm w360 y+8", "LAN Host Address (e.g. STUDIO-PC.local, 192.168.1.50):")
    dlg.SetFont("s9 w400", Theme.UiFont)
    editHost := AddThemedCtrl(dlg, "Edit", "xm w270", cfg.HostAddress)
    btnScanLan := AddThemedCtrl(dlg, "Button", "x+8 yp w82 h24", "Scan LAN")

    lblPort := AddThemedCtrl(dlg, "Text", "xm w360 y+8", "OBS WebSocket Port:")
    editPort := AddThemedCtrl(dlg, "Edit", "xm w360", cfg.HostPort)

    AddThemedCtrl(dlg, "Text", "xm w360 y+8", "OBS WebSocket Password (Optional):")
    editPw := AddThemedCtrl(dlg, "Edit", "xm w360 Password", cfg.ObsPassword)

    AddThemedCtrl(dlg, "Text", "xm w360 y+8", "Exact Audio Source Name:")
    editMic := AddThemedCtrl(dlg, "Edit", "xm w360", cfg.TargetMicName)

    ; #6 Test Alerts & Preview HUD Sandbox (isolated 3s [TEST] banner respecting alert toggles)
    AddThemedCtrl(dlg, "Text", "xm w360 y+8", "Test Alerts Sandbox (3s isolated preview):")
    remTestAlerts := ["Feed Frozen", "Feed Corrupted", "Mic Muted (Voice)", "Dead-Air Mic", "Audio Clipping", "Recording Paused", "Stage Nudge", "Stage Timer Warning"]
    ddlRemTestAlert := AddThemedCtrl(dlg, "DropDownList", "xm w210 y+3 Choose1", remTestAlerts)
    btnRemTestAlert := AddThemedCtrl(dlg, "Button", "x+8 yp-1 w142 h26", "Send Test Alert (3s)")
    OnRemSendTestAlert(*) {
        spec := ResolveTestAlertSpec(ddlRemTestAlert.Text)
        if (!cfg.EnableAlertNotifications || !IsRemoteAlertCategoryAllowed(cfg, spec.category)) {
            statusTxt.Value := "Alert Notifications disabled for '" spec.label "' (no pop-up shown)"
            return
        }
        ShowStageNudgeBanner(spec.msg, spec.accent, 3000, "Test Sandbox")
    }
    btnRemTestAlert.OnEvent("Click", OnRemSendTestAlert)

    ; Universal Screen-Capture Exclusion Toggle (live-synced across HUDs + ALL Remote windows)
    exclCapOn := (!cfg.HasOwnProp("ExcludeFromCapture") || cfg.ExcludeFromCapture)
    chkExcludeCapture := AddThemedCtrl(dlg, "Checkbox", "xm w360 y+8" (exclCapOn ? " Checked" : ""), "Exclude HUDs && Windows from Screen Capture")
    lblExcludeHint := AddThemedCtrl(dlg, "Text", "xm w360 y+2", "Disable to make floating HUDs and all Remote windows visible to OBS/Zoom/screen recording.", "Text", "muted")
    OnRemoteExcludeToggle(*) {
        cfg.ExcludeFromCapture := !!chkExcludeCapture.Value
        try cfg.WriteBool("Appearance", "ExcludeFromCapture", cfg.ExcludeFromCapture)
        if (IsSet(CaptureSafety)) {
            CaptureSafety.SyncGlobalCaptureExclusion(cfg.ExcludeFromCapture, state, cfg)
            CaptureSafety.SetAlertsEnabled(cfg.EnableAlertNotifications)
        }
        try BuildRemoteTrayMenu(cfg, state)
    }
    chkExcludeCapture.OnEvent("Click", OnRemoteExcludeToggle)

    UpdateModeFields(*) {
        isInternet := (ddlNetMode.Value == 2)
        for _, ctrl in [lblSession, editSession, editBridgePort, btnPairCode, lblHost, editHost, btnScanLan, lblPort, editPort]
            ctrl.Enabled := !isInternet
        lblPair.Enabled := true
        editPair.Enabled := true
    }
    ddlNetMode.OnEvent("Change", UpdateModeFields)
    UpdateModeFields()

    ; #10 C3-Safe Portable Preferences Export / Import (JSON, zero secrets)
    btnRemExportPrefs := AddThemedCtrl(dlg, "Button", "xm w176 h26 y+8", "Export Prefs (JSON)...")
    btnRemImportPrefs := AddThemedCtrl(dlg, "Button", "x+8 yp w176 h26", "Import Prefs (JSON)...")
    btnRemExportPrefs.OnEvent("Click", (*) => (
        (!IsSet(g_IsTestMode) || !g_IsTestMode) ? _RunRemoteExportPrefsUI(cfg) : 0
    ))
    btnRemImportPrefs.OnEvent("Click", (*) => (
        (!IsSet(g_IsTestMode) || !g_IsTestMode) ? _RunRemoteImportPrefsUI(cfg, state) : 0
    ))

    ddRoles := ["Off", "DeckA", "DeckB", "All", "LocalDual"]
    ddRoleLabels := ["Off (Single)", "Deck A", "Deck B", "All Remotes", "Local Dual (2 Displays)"]
    ddRoleIdx := 1
    curRemRole := (IsSet(DualDeckSync) && cfg.HasOwnProp("DualDeckRole")) ? DualDeckSync.NormalizeRole(cfg.DualDeckRole) : "Off"
    for rIdx, rv in ddRoles {
        if (rv = curRemRole)
            ddRoleIdx := rIdx
    }
    AddThemedCtrl(dlg, "Text", "xm y+10 w110 h22 +0x200", "Dual-Deck Role:", "Text")
    ddlDualDeckRole := AddThemedCtrl(dlg, "DropDownList", "x+6 yp w244 Choose" ddRoleIdx, ddRoleLabels, "DropDownList")
    AddThemedCtrl(dlg, "Text", "xm y+4 w360", "Tip: Use 'Local Dual' for 2 local decks (POWERPNT.EXE /x).", "Text", "muted")

    remCornerLabels := ["Pill", "Rounded", "Crisp (Subtle)"]
    remCornerValues := ["pill", "rounded", "crisp"]
    curRemCorner := NormalizeCornerStyle(cfg.HasOwnProp("CornerStyle") ? cfg.CornerStyle : "", cfg.HasOwnProp("SleekCorners") ? cfg.SleekCorners : false)
    remCornerIdx := (curRemCorner = "pill") ? 1 : ((curRemCorner = "crisp") ? 3 : 2)
    AddThemedCtrl(dlg, "Text", "xm y+8 w110 h22 +0x200", "Corner Style:", "Text")
    ddlRemCornerStyle := AddThemedCtrl(dlg, "DropDownList", "x+6 yp w244 Choose" remCornerIdx, remCornerLabels, "DropDownList")
    ddlRemCornerStyle.OnEvent("Change", (*) => SetRemoteCornerStyle(cfg, state, remCornerValues[Max(1, Min(remCornerValues.Length, ddlRemCornerStyle.Value))]))

    statusTxt := AddThemedCtrl(dlg, "Text", "xm w360 y+10 Center", "Status: Ready to pair, test, or connect", "Text", "muted")

    ApplyPairResultToDialog(pairRes) {
        if (pairRes.HasOwnProp("hostsCsv") && pairRes.hostsCsv != "")
            editHost.Value := pairRes.hostsCsv
        editBridgePort.Value := pairRes.bridgePort
        if (pairRes.obsPort != "")
            editPort.Value := pairRes.obsPort
        editPw.Value := pairRes.HasOwnProp("obsPassword") ? pairRes.obsPassword : ""
        if (pairRes.targetMicName != "")
            editMic.Value := pairRes.targetMicName
        if (pairRes.internetPairingCode != "")
            editPair.Value := pairRes.internetPairingCode
        editSession.Value := pairRes.sessionCode
        dlg._pairedToken := pairRes.sessionToken
        dlg._pairedCode := pairRes.sessionCode
        dlg._pairedDirectObsAllowed := pairRes.HasOwnProp("allowDirectObsFallback") ? !!pairRes.allowDirectObsFallback : false
        if (pairRes.HasOwnProp("hostUuid") && pairRes.hostUuid != "")
            dlg._pairedHostUuid := pairRes.hostUuid
    }

    ApplyDiscoveredBeacon(b) {
        editHost.Value := b.senderIp
        editBridgePort.Value := b.bridgePort
        editPort.Value := b.obsPort
        dlg._pairedHostUuid := b.hostUuid
        ddlNetMode.Choose(1)
        UpdateModeFields()
        statusTxt.Value := "✓ Selected " b.deviceName " • :" b.bridgePort " (" b.senderIp ")"
    }

    ScanClassroomAction(*) {
        btnScanLan.Enabled := false
        statusTxt.Value := "Scanning classroom LAN (:4457)..."
        beacons := DiscoverPublicHostsUdp(4457, 650)
        btnScanLan.Enabled := true
        if (beacons.Length == 0) {
            statusTxt.Value := "No classroom hosts found on LAN (:4457). Enter IP or Pair by Code."
            return
        }
        if (beacons.Length == 1) {
            ApplyDiscoveredBeacon(beacons[1])
            return
        }
        pickMenu := Menu()
        for _, b in beacons {
            picked := b
            pickMenu.Add(picked.deviceName " • :" picked.bridgePort " (" picked.senderIp ")", ((item, *) => ApplyDiscoveredBeacon(item)).Bind(picked))
        }
        pickMenu.Show()
        statusTxt.Value := "Found " beacons.Length " host(s) on classroom LAN"
    }
    btnScanLan.OnEvent("Click", ScanClassroomAction)

    PairByCodeAction(*) {
        bpIn := Trim(editBridgePort.Value)
        if (!IsInteger(bpIn) || Integer(bpIn) < 1 || Integer(bpIn) > 65535)
            bpIn := "4456"
        btnPairCode.Enabled := false
        statusTxt.Value := "Discovering Primary Host & pairing..."
        codePairRes := PairRemoteWithHostBridge(Trim(editHost.Value), bpIn, Trim(editSession.Value), cfg.DeviceId, GetRemoteDisplayDeviceName(cfg))
        btnPairCode.Enabled := true
        if (!codePairRes.ok) {
            statusTxt.Value := "✕ " codePairRes.error
            return
        }
        ApplyPairResultToDialog(codePairRes)
        ddlNetMode.Choose(1)
        UpdateModeFields()
        statusTxt.Value := "✓ Paired to " (codePairRes.hostName != "" ? codePairRes.hostName : codePairRes.host) " (" codePairRes.host ":" codePairRes.bridgePort ")!"
    }
    btnPairCode.OnEvent("Click", PairByCodeAction)

    btnTest := dlg.Add("Button", "xm w176 h28 y+8", "Test Conn")
    btnGuide := dlg.Add("Button", "x+8 yp w176 h28", "Pairing Guide")
    Theme.RegisterControl(dlg, btnTest, "Button")
    Theme.RegisterControl(dlg, btnGuide, "Button")

    OnProfileSelected(*) {
        profSel := ddlProfiles.Text
        for _, p in LoadSavedHostProfiles(cfg) {
            if (p.name = profSel) {
                editHost.Value := p.host
                editBridgePort.Value := p.bridgePort
                editPort.Value := p.obsPort
                editSession.Value := p.code
                editPair.Value := p.wanCode
                editPw.Value := p.obsPass
                ddlNetMode.Choose(p.networkMode = "Internet" ? 2 : 1)
                UpdateModeFields()
                statusTxt.Value := "Loaded profile '" p.name "'"
                break
            }
        }
    }
    ddlProfiles.OnEvent("Change", OnProfileSelected)

    SaveProfileAction(*) {
        defName := Trim(editHost.Value) != "" ? Trim(editHost.Value) : "Room 1"
        ib := PromptThemedTextModal("Enter a name for this host profile (e.g. Lecture Hall A):", "Save Host Profile", defName)
        if (!IsObject(ib) || ib.Result != "OK" || Trim(ib.Value) = "")
            return
        ok := SaveHostProfile(cfg, Trim(ib.Value), {
            host: Trim(editHost.Value),
            bridgePort: Trim(editBridgePort.Value),
            obsPort: Trim(editPort.Value),
            code: Trim(editSession.Value),
            wanCode: Trim(editPair.Value),
            obsPass: editPw.Value,
            networkMode: (ddlNetMode.Value == 2 ? "Internet" : "LAN")
        })
        if (ok) {
            RefreshProfilesCombo(Trim(ib.Value))
            try BuildRemoteTrayMenu(cfg, state)
            statusTxt.Value := "✓ Saved profile '" Trim(ib.Value) "'"
        }
    }
    btnSaveProf.OnEvent("Click", SaveProfileAction)

    DeleteProfileAction(*) {
        sel := Trim(ddlProfiles.Text)
        if (sel = "")
            return
        if (DeleteHostProfile(cfg, sel)) {
            RefreshProfilesCombo()
            try BuildRemoteTrayMenu(cfg, state)
            statusTxt.Value := "Deleted profile '" sel "'"
        }
    }
    btnDelProf.OnEvent("Click", DeleteProfileAction)

    ApplyParsedQrPayload(parsed, srcLabel := "pairing URI", autoConnectIfReady := false) {
        newUuid := (parsed.HasOwnProp("hostUuid") && Trim(parsed.hostUuid) != "") ? Trim(parsed.hostUuid) : ""
        curWan := Trim(editPair.Value)
        curHost := Trim(editHost.Value)
        isNewHost := (newUuid != "" && cfg.PairedHostUuid != "" && StrLower(Trim(cfg.PairedHostUuid)) != StrLower(newUuid))
            || (newUuid = "" && parsed.wanCode != "" && curWan != "" && StrUpper(Trim(parsed.wanCode)) != StrUpper(curWan))
            || (newUuid = "" && parsed.host != "" && curHost != "" && StrLower(Trim(parsed.host)) != StrLower(curHost))
        if (isNewHost && (!parsed.HasOwnProp("obsPass") || parsed.obsPass = "")) {
            editPw.Value := ""
            dlg._pairedToken := ""
            dlg._pairedDirectObsAllowed := false
        }
        if (newUuid != "")
            dlg._pairedHostUuid := newUuid
        else if (isNewHost)
            dlg._pairedHostUuid := ""
        if (parsed.host != "")
            editHost.Value := parsed.host
        editBridgePort.Value := parsed.bridgePort
        editPort.Value := parsed.obsPort
        if (parsed.code != "")
            editSession.Value := parsed.code
        if (parsed.obsPass != "")
            editPw.Value := parsed.obsPass
        if (parsed.wanCode != "")
            editPair.Value := parsed.wanCode
        if (parsed.HasOwnProp("relayBaseUrl") && parsed.relayBaseUrl != "")
            editRelayUrl.Value := parsed.relayBaseUrl
        wantInternet := (parsed.HasOwnProp("mode") && parsed.mode = "internet") || (parsed.host = "" && parsed.wanCode != "")
        ddlNetMode.Choose(wantInternet ? 2 : 1)
        UpdateModeFields()
        canWanAutoBootstrap := (Trim(editSession.Value) != "" && cfg.EnableRelayEncryption)
        needsPw := (wantInternet && parsed.HasOwnProp("requiresRelayPassword") && parsed.requiresRelayPassword && editPw.Value = "" && !canWanAutoBootstrap)
        rpwHint := needsPw ? " — Enter Host OBS Password for encrypted WAN Relay!" : ""
        statusTxt.Value := "✓ Imported " srcLabel " (" (wantInternet && parsed.wanCode != "" ? ("WAN " parsed.wanCode) : (parsed.host != "" ? parsed.host ":" parsed.bridgePort : parsed.wanCode)) ")" rpwHint
        if (needsPw) {
            try editPw.Focus()
        } else if (autoConnectIfReady && ((wantInternet && Trim(editPair.Value) != "" && (editPw.Value != "" || canWanAutoBootstrap)) || (!wantInternet && (Trim(editSession.Value) != "" || Trim(editHost.Value) != "")))) {
            SaveAndConnect()
        }
    }

    PastePairingUriAction(*) {
        parsed := ParsePairingUri(A_Clipboard)
        if (!parsed.ok) {
            statusTxt.Value := "✕ " parsed.error
            return
        }
        ApplyParsedQrPayload(parsed, "pairing URI")
    }

    ImportQrImageAction(*) {
        imgPath := FileSelect(1, "", "Select PresenterSync Pairing QR Image", "Images (*.png; *.jpg; *.jpeg; *.bmp)")
        if (imgPath = "")
            return
        dec := QrCode.DecodeFromFile(imgPath)
        if (!dec.ok) {
            statusTxt.Value := "✕ QR decode failed: " dec.error
            return
        }
        parsed := ParsePairingUri(dec.text)
        if (!parsed.ok) {
            statusTxt.Value := "✕ " parsed.error
            return
        }
        ApplyParsedQrPayload(parsed, "QR image", true)
    }
    btnPasteUri.OnEvent("Click", PastePairingUriAction)
    btnImportQr.OnEvent("Click", ImportQrImageAction)
    _ApplyPhoneBridgeHandoff(hCfg, sanitized, applyRes) {
        if (!dlg._closed && WinExist("ahk_id " dlg.Hwnd)) {
            editHost.Value := hCfg.HostAddress
            editBridgePort.Value := hCfg.BridgePort
            editPort.Value := hCfg.HostPort
            editSession.Value := hCfg.SessionPairingCode
            editPair.Value := hCfg.InternetPairingCode
            editRelayUrl.Value := hCfg.RelayBaseUrl
            editMic.Value := hCfg.TargetMicName
            editPw.Value := hCfg.ObsPassword
            ddlNetMode.Choose(hCfg.NetworkMode = "Internet" ? 2 : 1)
            dlg._pairedToken := hCfg.SessionToken
            dlg._pairedCode := hCfg.SessionPairingCode
            dlg._pairedHostUuid := hCfg.PairedHostUuid
            dlg._pairedDirectObsAllowed := !!hCfg.DirectObsFallbackAllowed
            UpdateModeFields()
            statusTxt.Value := "✓ Handoff received from Android! Reconnecting..."
            CleanupDialog(false)
        }
        ResetAndReconnectRemoteSession(cfg, state)
    }
    btnPairPhone.OnEvent("Click", (*) => ShowRemoteBridgePairDialog(cfg, state, _ApplyPhoneBridgeHandoff))

    btnTest.OnEvent("Click", (*) => TestConnectionAction(dlg, btnTest, editHost.Value, editPort.Value, editPw.Value, statusTxt, (ddlNetMode.Value == 2 ? "Internet" : "LAN"), editPair.Value, editRelayUrl.Value, editBridgePort.Value))
    btnGuide.OnEvent("Click", (*) => ShowRemoteHelpUI(cfg, state))

    btnSave := dlg.Add("Button", "xm w360 h32 y+12 Default", isInitialBoot ? "Connect & Start" : "Save & Reconnect")
    Theme.RegisterControl(dlg, btnSave, "Button", "accent")

    CleanupDialog(exitIfInitial := false, *) {
        if (dlg._closed)
            return
        dlg._closed := true
        dlg._testSeq += 1
        if IsObject(dlg._testTimer) {
            SetTimer dlg._testTimer, 0
            dlg._testTimer := ""
        }
        if IsObject(dlg._testWs) {
            SafeCloseWebSocketDeferred(dlg._testWs)
            dlg._testWs := ""
        }
        Theme.UnregisterWindow(dlg, "OBS Remote Connection")
        Theme.ReleaseSuspend()
        dlg.Destroy()
        if (exitIfInitial)
            ExitApp()
    }

    SaveAndConnect(*) {
        selMode := (ddlNetMode.Value == 2) ? "Internet" : "LAN"
        sessVal := Trim(editSession.Value)
        bpVal := Trim(editBridgePort.Value)
        if (!IsInteger(bpVal) || Integer(bpVal) < 1 || Integer(bpVal) > 65535)
            bpVal := "4456"
        pairVal := Trim(editPair.Value)
        h := Trim(editHost.Value)
        p := Trim(editPort.Value)
        m := Trim(editMic.Value)

        if (m = "") {
            dlg.Opt("+OwnDialogs")
            MsgBox("Exact Audio Source Name cannot be empty.", "Error", "Icon!")
            return
        }
        if (selMode = "Internet") {
            if (pairVal = "") {
                dlg.Opt("+OwnDialogs")
                MsgBox("Please enter the Internet Pairing Code from your Primary Host (Settings -> Remote Companion Info).", "Error", "Icon!")
                return
            }
            if (h = "")
                h := "127.0.0.1"
            if (!IsInteger(p) || Integer(p) < 1 || Integer(p) > 65535)
                p := "4455"
        } else {
            if (sessVal != "" && (h = "" || NormalizePairingCode(sessVal) != NormalizePairingCode(dlg._pairedCode) || dlg._pairedToken = "")) {
                statusTxt.Value := "Pairing with Primary Host (" sessVal ")..."
                autoPair := PairRemoteWithHostBridge(h, bpVal, sessVal, cfg.DeviceId, GetRemoteDisplayDeviceName(cfg))
                if (autoPair.ok) {
                    ApplyPairResultToDialog(autoPair)
                    h := Trim(editHost.Value)
                    bpVal := Trim(editBridgePort.Value)
                    p := Trim(editPort.Value)
                    m := Trim(editMic.Value)
                    pairVal := Trim(editPair.Value)
                    sessVal := Trim(editSession.Value)
                } else if (h = "") {
                    dlg.Opt("+OwnDialogs")
                    MsgBox("Session Code pairing failed: " autoPair.error "`n`nVerify the code from Primary Host -> Remote Companion Info, or enter a LAN Host Address.", "Pairing Failed", "Icon!")
                    return
                }
            }
            if (h = "" || p = "") {
                dlg.Opt("+OwnDialogs")
                MsgBox("Please enter a Host Bridge Session Code or LAN Host Address.", "Error", "Icon!")
                return
            }
            if (!IsInteger(p) || Integer(p) < 1 || Integer(p) > 65535) {
                dlg.Opt("+OwnDialogs")
                MsgBox("OBS WebSocket Port must be a number between 1 and 65535.", "Error", "Icon!")
                return
            }
        }

        cfg.NetworkMode := selMode
        cfg.SessionPairingCode := sessVal
        cfg.BridgePort := String(Integer(bpVal))
        cfg.SessionToken := (sessVal = "") ? "" : ((NormalizePairingCode(sessVal) = NormalizePairingCode(dlg._pairedCode)) ? dlg._pairedToken : "")
        cfg.DirectObsFallbackAllowed := (sessVal = "") ? true : ((NormalizePairingCode(sessVal) = NormalizePairingCode(dlg._pairedCode)) ? !!dlg._pairedDirectObsAllowed : false)
        cfg.PairedHostUuid := dlg._pairedHostUuid
        cfg.InternetPairingCode := pairVal
        cfg.RelayBaseUrl := NormalizeRelayBaseUrl(editRelayUrl.Value)
        cfg.HostAddress := h
        cfg.HostPort := String(Integer(p))
        cfg.ObsPassword := editPw.Value
        cfg.TargetMicName := m
        cfg.FirstRun := false
        cfg.EnableAlertNotifications := !!chkAlertsMaster.Value
        cfg.AlertMicMutedVoice := !!chkAlertMutedVoice.Value
        cfg.EnableVoiceWhileMutedAlert := cfg.AlertMicMutedVoice
        cfg.AlertDeadAirMic := !!chkAlertDeadAir.Value
        cfg.AlertAudioClipping := !!chkAlertClipping.Value
        cfg.AlertRecReminder := !!chkAlertRecRem.Value
        cfg.AlertFeedHealth := !!chkAlertFeed.Value
        cfg.AlertVersionMismatch := !!chkAlertVer.Value
        cfg.AlertStageNudges := !!chkAlertNudges.Value
        cfg.AlertStageTimer := !!chkAlertStageTmr.Value
        cfg.ExcludeFromCapture := !!chkExcludeCapture.Value
        cfg.WriteBool("Appearance", "ExcludeFromCapture", cfg.ExcludeFromCapture)
        cfg.DualDeckRole := ddRoles[Max(1, Min(ddRoles.Length, ddlDualDeckRole.Value))]
        cfg.Write("DualDeck", "DualDeckRole", cfg.DualDeckRole)
        selCorner := remCornerValues[Max(1, Min(remCornerValues.Length, ddlRemCornerStyle.Value))]
        cfg.CornerStyle := selCorner
        cfg.SleekCorners := (selCorner = "pill")
        cfg._cornerStyleExplicit := true
        cfg.Write("Appearance", "CornerStyle", selCorner)
        cfg.WriteBool("Appearance", "SleekCorners", cfg.SleekCorners)
        if (IsSet(CaptureSafety)) {
            CaptureSafety.SyncGlobalCaptureExclusion(cfg.ExcludeFromCapture, state, cfg)
            CaptureSafety.SetAlertsEnabled(cfg.EnableAlertNotifications)
        }
        cfg.WriteBool("Alerts", "EnableAlertNotifications", cfg.EnableAlertNotifications)
        cfg.WriteBool("Alerts", "AlertMicMutedVoice", cfg.AlertMicMutedVoice)
        cfg.WriteBool("Appearance", "EnableVoiceWhileMutedAlert", cfg.EnableVoiceWhileMutedAlert)
        cfg.WriteBool("Alerts", "AlertDeadAirMic", cfg.AlertDeadAirMic)
        cfg.WriteBool("Alerts", "AlertAudioClipping", cfg.AlertAudioClipping)
        cfg.WriteBool("Alerts", "AlertRecReminder", cfg.AlertRecReminder)
        cfg.WriteBool("Alerts", "AlertFeedHealth", cfg.AlertFeedHealth)
        cfg.WriteBool("Alerts", "AlertVersionMismatch", cfg.AlertVersionMismatch)
        cfg.WriteBool("Alerts", "AlertStageNudges", cfg.AlertStageNudges)
        cfg.WriteBool("Alerts", "AlertStageTimer", cfg.AlertStageTimer)
        if (!cfg.EnableAlertNotifications) {
            HideRemoteFreezeBanner(state)
            HideRemoteDeadMicBanner(state)
            HideRemoteVersionMismatchBanner(state)
            HideStageNudgeBanner()
        }

        SaveRemoteConnectionSettingsToIni(cfg)

        CleanupDialog(false)

        ; Disconnect existing and trigger fresh failover connection
        ResetAndReconnectRemoteSession(cfg, state)
    }

    btnSave.OnEvent("Click", SaveAndConnect)

    dlg.OnEvent("Close", (*) => CleanupDialog(isInitialBoot))
    dlg.OnEvent("Escape", (*) => CleanupDialog(isInitialBoot))

    WindowFit.RegisterAnchor(dlg, btnPairPhone, {W: 1})
    WindowFit.RegisterAnchor(dlg, btnImportQr, {FX: 0.0, FW: 0.5})
    WindowFit.RegisterAnchor(dlg, btnPasteUri, {FX: 0.5, FW: 0.5})
    WindowFit.RegisterAnchor(dlg, ddlProfiles, {W: 1})
    WindowFit.RegisterAnchor(dlg, btnSaveProf, {R: 1})
    WindowFit.RegisterAnchor(dlg, btnDelProf, {R: 1})
    WindowFit.RegisterAnchor(dlg, ddlNetMode, {W: 1})
    WindowFit.RegisterAnchor(dlg, editSession, {W: 1})
    WindowFit.RegisterAnchor(dlg, editBridgePort, {R: 1})
    WindowFit.RegisterAnchor(dlg, btnPairCode, {R: 1})
    WindowFit.RegisterAnchor(dlg, editPair, {W: 1})
    WindowFit.RegisterAnchor(dlg, editRelayUrl, {W: 1})
    WindowFit.RegisterAnchor(dlg, editHost, {W: 1})
    WindowFit.RegisterAnchor(dlg, btnScanLan, {R: 1})
    WindowFit.RegisterAnchor(dlg, editPort, {W: 1})
    WindowFit.RegisterAnchor(dlg, editPw, {W: 1})
    WindowFit.RegisterAnchor(dlg, editMic, {W: 1})
    WindowFit.RegisterAnchor(dlg, chkAlertsMaster, {W: 1})
    WindowFit.RegisterAnchor(dlg, chkAlertMutedVoice, {FX: 0.0, FW: 0.5})
    WindowFit.RegisterAnchor(dlg, chkAlertDeadAir, {FX: 0.5, FW: 0.5})
    WindowFit.RegisterAnchor(dlg, chkAlertFeed, {FX: 0.0, FW: 0.5})
    WindowFit.RegisterAnchor(dlg, chkAlertVer, {FX: 0.5, FW: 0.5})
    WindowFit.RegisterAnchor(dlg, chkAlertNudges, {FX: 0.0, FW: 0.5})
    WindowFit.RegisterAnchor(dlg, chkAlertClipping, {FX: 0.5, FW: 0.5})
    WindowFit.RegisterAnchor(dlg, chkAlertRecRem, {FX: 0.0, FW: 0.5})
    WindowFit.RegisterAnchor(dlg, chkAlertStageTmr, {FX: 0.5, FW: 0.5})
    WindowFit.RegisterAnchor(dlg, ddlRemTestAlert, {W: 1})
    WindowFit.RegisterAnchor(dlg, btnRemTestAlert, {R: 1})
    WindowFit.RegisterAnchor(dlg, chkExcludeCapture, {W: 1})
    WindowFit.RegisterAnchor(dlg, lblExcludeHint, {W: 1})
    WindowFit.RegisterAnchor(dlg, btnRemExportPrefs, {FX: 0.0, FW: 0.5})
    WindowFit.RegisterAnchor(dlg, btnRemImportPrefs, {FX: 0.5, FW: 0.5})
    WindowFit.RegisterAnchor(dlg, ddlDualDeckRole, {W: 1})
    WindowFit.RegisterAnchor(dlg, ddlRemCornerStyle, {W: 1})
    WindowFit.RegisterAnchor(dlg, statusTxt, {W: 1})
    WindowFit.RegisterAnchor(dlg, btnTest, {FX: 0.0, FW: 0.5})
    WindowFit.RegisterAnchor(dlg, btnGuide, {FX: 0.5, FW: 0.5})
    WindowFit.RegisterAnchor(dlg, btnSave, {W: 1, B: 1})
    WindowFit.Show(dlg, "AutoSize Center")
    return dlg
}

_RunRemoteExportPrefsUI(cfg) {
    target := FileSelect("S16", A_ScriptDir "\PresenterSync_Remote_Prefs.json", "Export Remote Preferences (JSON)", "Preferences JSON (*.json)")
    if (target = "")
        return
    res := ExportRemotePreferencesJson(cfg, target)
    if (res.ok)
        TrayTip("Exported " res.count " Remote preferences (zero secrets) to:`n" res.path, "PresenterSync Remote", 1)
    else
        MsgBox("Export failed: " res.error, "PresenterSync Remote", 16)
}

_RunRemoteImportPrefsUI(cfg, state) {
    src := FileSelect(3, A_ScriptDir, "Import Remote Preferences (JSON)", "Preferences JSON (*.json)")
    if (src = "")
        return
    ans := MsgBox("Import non-secret Remote preferences from:`n" src "`n`nYour local pairing tokens and OBS password will remain untouched. Continue?", "Import Remote Preferences", 36)
    if (ans != "Yes")
        return
    res := ImportRemotePreferencesJson(cfg, state, src)
    if (res.ok)
        TrayTip("Imported " res.appliedCount " Remote preferences (local secrets preserved).", "PresenterSync Remote", 1)
    else
        MsgBox("Import failed: " res.error, "PresenterSync Remote", 16)
}

TestConnectionAction(dlg, btnTest, hostStr, portStr, pwStr, statusLabel, netMode := "LAN", pairingCode := "", relayBaseUrl := "https://ntfy.sh", bridgePortStr := "4456") {
    if (dlg._closed || !WinExist("ahk_id " dlg.Hwnd))
        return

    dlg._testSeq += 1
    mySeq := dlg._testSeq
    if IsObject(dlg._testTimer) {
        SetTimer dlg._testTimer, 0
        dlg._testTimer := ""
    }
    if IsObject(dlg._testWs) {
        SafeCloseWebSocketDeferred(dlg._testWs)
        dlg._testWs := ""
    }

    IsCancelled() {
        return dlg._closed || dlg._testSeq != mySeq || !WinExist("ahk_id " dlg.Hwnd)
    }

    ClearProbeTimer() {
        if IsObject(dlg._testTimer) {
            SetTimer dlg._testTimer, 0
            dlg._testTimer := ""
        }
    }

    FinishTest(msg) {
        ClearProbeTimer()
        if IsObject(dlg._testWs) {
            SafeCloseWebSocketDeferred(dlg._testWs)
            dlg._testWs := ""
        }
        if (IsCancelled())
            return
        statusLabel.Value := msg
        btnTest.Enabled := true
    }

    if (StrLower(Trim(netMode)) = "internet") {
        pairClean := Trim(pairingCode)
        if (pairClean = "") {
            statusLabel.Value := "Error: Please enter your Internet Pairing Code."
            return
        }
        btnTest.Enabled := false
        normRelayBase := NormalizeRelayBaseUrl(relayBaseUrl)
        statusLabel.Value := "Testing Internet Relay (" pairClean ")..."
        topic := GetInternetRelayTopic(pairClean)
        wsUrl := BuildRelayWsUrl(normRelayBase, topic)
        expectedTok := GetInternetRelayAuthToken(pairClean, pwStr)

        OnRelayTimeout() {
            FinishTest("✓ Connected to Internet Relay (" pairClean ") - Waiting for Host response")
        }

        OnRelayTestMsg(ws, raw) {
            if (IsCancelled() || (IsObject(dlg._testWs) && ws != dlg._testWs)) {
                SafeCloseWebSocketDeferred(ws)
                return
            }
            msg := (Type(raw) == "Buffer") ? StrGet(raw, "UTF-8") : String(raw)
            pkt := ParseRelayEnvelope(msg, pairClean, pwStr, "", true)
            if (IsObject(pkt)) {
                if (!pkt.ok) {
                    if (pkt.authError)
                        FinishTest("✕ Auth/Encryption mismatch on Internet Relay (Check OBS Password)")
                    return
                }
                if (pkt.src = "host") {
                    if (pkt.cmd = "auth_error" || pkt.auth != expectedTok) {
                        FinishTest("✕ Auth failed on Internet Relay (Check OBS Password)")
                    } else if (pkt.cmd = "state") {
                        FinishTest("✓ Connected to Primary Host via Internet Relay (" pairClean ")!")
                    }
                }
            }
        }

        OnRelayTestClose(ws, st, re) {
            if (IsCancelled() || (IsObject(dlg._testWs) && ws != dlg._testWs))
                return
            FinishTest("✕ Internet Relay connection closed (Check internet access)")
        }

        try {
            dlg._testTimer := OnRelayTimeout
            SetTimer dlg._testTimer, -2500
            dlg._testWs := WebSocket(wsUrl, {
                message: OnRelayTestMsg,
                close: OnRelayTestClose
            }, true, "", 3000)
            syncPkt := FormatEncryptedRelayPacket("remote", "sync_req", "0", pairClean, pwStr)
            if (syncPkt = "")
                syncPkt := FormatRelayPacket("remote", "sync_req", "0", expectedTok)
            PublishInternetRelayPacket(topic, syncPkt, normRelayBase)
        } catch {
            FinishTest("✕ Could not reach Internet Relay (Check internet / HTTPS firewall)")
        }
        return
    }

    portClean := Trim(portStr)
    if (!IsInteger(portClean) || Integer(portClean) < 1 || Integer(portClean) > 65535) {
        statusLabel.Value := "Error: Port must be between 1 and 65535."
        return
    }

    if (Trim(hostStr) = "") {
        statusLabel.Value := "Error: No valid host address provided."
        return
    }

    endpoints := ParseCandidateEndpoints(hostStr, portClean)
    if (endpoints.Length == 0) {
        statusLabel.Value := "Error: No valid host address provided."
        return
    }

    currentIndex := 1
    testSuccess := false
    btnTest.Enabled := false
    firstTarget := endpoints[1]
    bpClean := Trim(String(bridgePortStr))
    bpNum := (IsInteger(bpClean) && Integer(bpClean) >= 1 && Integer(bpClean) <= 65535) ? Integer(bpClean) : 4456
    dualRes := ProbeRemoteDualEndpoints(firstTarget.host, bpNum, Integer(portClean))

    TryNextCandidate() {
        ClearProbeTimer()
        if (IsCancelled() || testSuccess)
            return
        if (currentIndex > endpoints.Length) {
            FinishTest("✕ " dualRes.summary " (Check IP, Port & Firewall)")
            return
        }

        target := endpoints[currentIndex]
        statusLabel.Value := "Testing " target.raw " (" currentIndex "/" endpoints.Length ") | " dualRes.summary
        SetTimer RunCurrentProbe, -15

        OnCandidateTimeout() {
            if (IsCancelled() || testSuccess)
                return
            if IsObject(dlg._testWs) {
                SafeCloseWebSocketDeferred(dlg._testWs)
                dlg._testWs := ""
            }
            currentIndex += 1
            TryNextCandidate()
        }

        RunCurrentProbe() {
            if (IsCancelled() || testSuccess)
                return
            probeWs := ""

            OnTestMsg(ws, raw) {
                if (IsCancelled() || (IsObject(dlg._testWs) && ws != dlg._testWs)) {
                    SafeCloseWebSocketDeferred(ws)
                    return
                }
                msg := (Type(raw) == "Buffer") ? StrGet(raw, "UTF-8") : String(raw)
                if RegExMatch(msg, '"op"\s*:\s*0') {
                    authStr := ""
                    if (RegExMatch(msg, '"salt"\s*:\s*"([^"]+)"', &mSalt) && RegExMatch(msg, '"challenge"\s*:\s*"([^"]+)"', &mChal)) {
                        secret := HashSHA256_Base64(pwStr . mSalt[1])
                        authResponse := HashSHA256_Base64(secret . mChal[1])
                        authStr := ',"authentication":"' authResponse '"'
                    }
                    TrySendWsText(ws, '{"op":1,"d":{"rpcVersion":1,"eventSubscriptions":0' authStr '}}')
                } else if RegExMatch(msg, '"op"\s*:\s*2') {
                    testSuccess := true
                    FinishTest("✓ Connected to " target.raw " | " dualRes.summary)
                }
            }

            OnTestClose(ws, st, re) {
                if (IsCancelled() || testSuccess || (IsObject(dlg._testWs) && ws != dlg._testWs))
                    return
                ClearProbeTimer()
                if IsObject(dlg._testWs) {
                    SafeCloseWebSocketDeferred(dlg._testWs)
                    dlg._testWs := ""
                }
                if (st == 4009) {
                    FinishTest("✕ Auth failed on " target.raw " (Wrong OBS password)")
                    return
                }
                currentIndex += 1
                TryNextCandidate()
            }

            if ((!target.HasOwnProp("url") || target.url = "") && target.HasOwnProp("host") && target.HasOwnProp("port")
                && IsLoopbackHost(target.host) && !IsLocalTcpPortListening(target.port)) {
                currentIndex += 1
                TryNextCandidate()
                return
            }

            try {
                dlg._testTimer := OnCandidateTimeout
                SetTimer dlg._testTimer, -3000
                wsProbeUrl := (target.HasOwnProp("url") && target.url != "") ? target.url : ("ws://" target.host ":" target.port)
                probeWs := WebSocket(wsProbeUrl, {
                    message: OnTestMsg,
                    close: OnTestClose
                }, true, "", 2000)
                if (IsCancelled()) {
                    SafeCloseWebSocketDeferred(probeWs)
                    return
                }
                dlg._testWs := probeWs
            } catch {
                ClearProbeTimer()
                if (IsObject(probeWs))
                    SafeCloseWebSocketDeferred(probeWs)
                if (IsObject(dlg._testWs))
                    SafeCloseWebSocketDeferred(dlg._testWs)
                dlg._testWs := ""
                if (IsCancelled())
                    return
                currentIndex += 1
                TryNextCandidate()
            }
        }
    }

    TryNextCandidate()
}
