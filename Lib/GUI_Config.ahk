; ==============================================================================
; Module: GUI_Config.ahk
; Description: UIConstants, Config & OverlayState classes, Settings GUIs, HUD layout & animations
; ==============================================================================

global g_IsTestMode := false

#Include "%A_LineFile%\..\Crypto.ahk"
#Include "%A_LineFile%\..\Gdip.ahk"
#Include "%A_LineFile%\..\QrCode.ahk"
#Include "%A_LineFile%\..\OBS_Network.ahk"
#Include "%A_LineFile%\..\HelpCenter.ahk"
#Include "%A_LineFile%\..\DiagnosticLogger.ahk"
#Include "%A_LineFile%\..\ConfigStore.ahk"
#Include "%A_LineFile%\..\WindowFit.ahk"

class UIConstants {
    static APP_VERSION := "10.6.4"

    ; --- Base HUD Dimensions & Ratios ---
    static BASE_WIDTH_TEXT := 168
    static BASE_WIDTH_ICON := 80
    static BASE_HEIGHT := 40
    static HUD_GAP := 6
    static MIN_HUD_GAP := 2
    static ROW_ZOOM_HEIGHT := 30
    static REC_HEIGHT := 34
    static ROW3_HEIGHT := 30
    static ROW4_HEIGHT := 26
    static ZOOM_CHAT_WIDTH_RATIO := 0.44
    static REC_WIDTH_RATIO := 0.56
    static STUDIO_WIDTH_RATIO := 0.38
    static STREAM_WIDTH_RATIO := 0.44
    static SCREEN_MARGIN_X := 20
    static SCREEN_MARGIN_Y := 20
    static SCREEN_MIN_PAD := 10
    static SNAP_THRESHOLD_PX := 14
    static MIN_TEXT_WIDTH := 8

    ; --- Typography & Control Offsets ---
    static MIC_ICON_SIZE := 18
    static MIC_TEXT_SIZE := 13
    static SUB_ICON_SIZE := 12
    static SUB_TEXT_SIZE := 8
    static STUDIO_ICON_SIZE_TEXT := 11
    static STUDIO_ICON_SIZE_ONLY := 12
    static STUDIO_TEXT_SIZE := 8
    static MINI_TEXT_SIZE := 9

    static MIC_ICON_W := 30
    static ICON_OFFSET_X := 18
    static MIC_TEXT_W := 96
    static TEXT_OFFSET_X := 56
    static REC_ICON_W := 18
    static REC_ICON_X := 8
    static CHAT_ICON_W := 18
    static CHAT_ICON_X := 8
    static ZOOMREC_ICON_W := 16
    static ZOOMREC_ICON_X := 7
    static STUDIO_ICON_W := 18
    static STUDIO_ICON_X := 8
    static STREAM_ICON_W := 16
    static STREAM_ICON_X := 7
    static BITRATE_ICON_W := 14
    static BITRATE_ICON_X := 6
    static VCAM_ICON_W := 16
    static VCAM_ICON_X := 7
    static SCENE_PAD_X := 6
    static LABEL_GAP_X := 6

    ; --- Animation & Timing Constants ---
    static FADE_STEPS := 10
    static FADE_SLEEP_MS := 10
    static POP_WIDTH_INC_TEXT := 1.5
    static POP_WIDTH_INC_ICON := 1.0
    static POP_HEIGHT_INC := 0.5
    static PULSE_STEP_AGGRESSIVE := 20
    static PULSE_STEP_NORMAL := 5
    static PULSE_INTERVAL_AGGRESSIVE := 15
    static PULSE_INTERVAL_NORMAL := 40
    static PULSE_MIN_RATIO_AGGRESSIVE := 0.2
    static PULSE_MIN_RATIO_NORMAL := 0.6
    static DRAG_SYNC_INTERVAL_MS := 16
    static PPT_DEBOUNCE_MS := 150
    static PUSH_TO_MUTE_HOLD_MS := 350
    static VOICE_METER_INTERVAL_MS := 50
    static MUTED_VOICE_THRESHOLD := 0.05
    static MUTED_VOICE_TRIGGER_MS := 1200
    static MUTED_VOICE_GAP_TOLERANCE_MS := 600
    static MUTED_VOICE_CLEAR_MS := 1500
    static MUTED_VOICE_POLL_MS := 250
    static STREAM_POLL_INTERVAL_MS := 1000
    static STREAM_CONGESTION_WARN := 0.40
    static DODGE_POLL_INTERVAL_MS := 80
    static DODGE_ALPHA := 45
    static ZOOM_POLL_INTERVAL_MS := 500
    static ZOOM_REC_GRACE_MS := 1500
    static SYNC_LOCK_TIMEOUT_MS := 1000
    static OBS_RECONNECT_MS := 5000
    static OBS_INIT_DELAY_MS := 100
    static TOOLTIP_DURATION_MS := 2000
    static MIC_LONG_PRESS_MS := 600
    static STUDIO_LONG_PRESS_MS := 600
    static REC_STOP_LONG_PRESS_MS := 900
    static STOP_RECORD_CONFIRM_WINDOW_MS := 3000
    static DEFAULT_SCENE_RESET_DELAY_MS := 150
    static GESTURE_LONG_PRESS_MS := 600
    static GESTURE_VERY_LONG_PRESS_MS := 1400
    static GESTURE_DOUBLE_TAP_MS := 250
    static CURRENT_GESTURE_CONFIG_VERSION := 2

    ; --- Opacity Presets & Corner Constants ---
    static OPACITY_SOLID := 255
    static OPACITY_FROSTED := 220
    static OPACITY_GHOST := 127
    static CORNER_RADIUS_DEFAULT := 8
    static CORNER_RADIUS_CRISP := 3.75
    static CORNER_RADIUS_SLEEK := 18

    ; --- Color Palette (RGB Strings & Hex Integers) ---
    static COLOR_LIVE := "22C55E"
    static COLOR_MUTED := "EF4444"
    static BORDER_LIVE := 0x5EC522
    static BORDER_MUTED := 0x4444EF
    static ICON_LIVE := "064E3B"
    static ICON_MUTED := "540808"

    static COLOR_REC_OFF := "374151"
    static BORDER_REC_OFF := 0x514137
    static ICON_REC_OFF := "9CA3AF"
    static COLOR_REC_ACTIVE := "DC2626"
    static BORDER_REC_ACTIVE := 0x2626DC
    static ICON_REC_ACTIVE := "7F1D1D"
    static COLOR_REC_PAUSED := "D97706"
    static BORDER_REC_PAUSED := 0x0677D9
    static ICON_REC_PAUSED := "78350F"

    static COLOR_STUDIO_OFF := "374151"
    static BORDER_STUDIO_OFF := 0x514137
    static ICON_STUDIO_OFF := "9CA3AF"
    static COLOR_STUDIO_ON := "7C3AED"
    static BORDER_STUDIO_ON := 0xED3A7C
    static ICON_STUDIO_ON := "4C1D95"

    static COLOR_FREEZE_ON := "0284C7"
    static BORDER_FREEZE_ON := 0xF8BD38
    static ICON_FREEZE_ON := "E0F2FE"
    static COLOR_FREEZE_OFF := "374151"
    static BORDER_FREEZE_OFF := 0x514137
    static ICON_FREEZE_OFF := "9CA3AF"
    static COLOR_FREEZE_UNAVAIL := "1E293B"
    static BORDER_FREEZE_UNAVAIL := 0x554133
    static ICON_FREEZE_UNAVAIL := "64748B"

    static COLOR_STREAM_OFF := "374151"
    static ICON_STREAM_OFF := "9CA3AF"
    static COLOR_STREAM_LIVE := "E11D48"
    static ICON_STREAM_LIVE := "881337"
    static COLOR_STREAM_WARN := "EA580C"
    static ICON_STREAM_WARN := "7C2D12"

    static COLOR_BITRATE_OFF := "374151"
    static ICON_BITRATE_OFF := "9CA3AF"
    static COLOR_BITRATE_HEALTHY := "107C10"
    static ICON_BITRATE_HEALTHY := "D1FAE5"
    static COLOR_BITRATE_DEGRADED := "D97706"
    static ICON_BITRATE_DEGRADED := "FEF3C7"
    static COLOR_BITRATE_CRITICAL := "C42B1C"
    static ICON_BITRATE_CRITICAL := "FEE2E2"

    static COLOR_VCAM_OFF := "374151"
    static ICON_VCAM_OFF := "9CA3AF"
    static COLOR_VCAM_ON := "0D9488"
    static ICON_VCAM_ON := "134E4A"

    static COLOR_SCENE := "1E293B"
    static BORDER_SCENE := 0x3B291E

    static COLOR_CHAT_CLEAR := "374151"
    static BORDER_CHAT_CLEAR := 0x514137
    static ICON_CHAT_CLEAR := "9CA3AF"
    static COLOR_CHAT_ALERT := "2563EB"
    static BORDER_CHAT_ALERT := 0xEB6325
    static ICON_CHAT_ALERT := "1E3A8A"

    ; --- Windows 11 Explorer / Fluent Theme Palette (Dark & Light) ---
    static DARK_BG := "202020"
    static DARK_SURFACE := "2C2C2C"
    static DARK_INPUT_BG := "2D2D2D"
    static DARK_TEXT := "FFFFFF"
    static DARK_TEXT_MUTED := "C5C5C5"
    static DARK_TEXT_DISABLED := "787878"
    static DARK_ACCENT := "60CDFF"

    static LIGHT_BG := "F3F3F3"
    static LIGHT_SURFACE := "FFFFFF"
    static LIGHT_INPUT_BG := "FBFBFB"
    static LIGHT_TEXT := "1A1A1A"
    static LIGHT_TEXT_MUTED := "5C5C5C"
    static LIGHT_TEXT_DISABLED := "9E9E9E"
    static LIGHT_ACCENT := "0067C0"

    static DARK_BG_BGR := 0x202020
    static DARK_SURFACE_BGR := 0x2C2C2C
    static DARK_TAB_ACTIVE_BGR := 0x2C2C2C
    static DARK_TAB_INACTIVE_BGR := 0x202020
    static DARK_INPUT_BG_BGR := 0x2D2D2D
    static DARK_INPUT_DISABLED_BGR := 0x242424
    static DARK_BORDER_BGR := 0x3D3D3D
    static DARK_BORDER_SUBTLE_BGR := 0x383838
    static DARK_BORDER_DISABLED_BGR := 0x303030
    static DARK_ACCENT_BGR := 0xFFCD60
    static DARK_TEXT_BGR := 0xFFFFFF
    static DARK_TEXT_MUTED_BGR := 0xC5C5C5
    static DARK_TEXT_DISABLED_BGR := 0x787878

    static LIGHT_BG_BGR := 0xF3F3F3
    static LIGHT_SURFACE_BGR := 0xFFFFFF
    static LIGHT_BORDER_BGR := 0xE5E5E5
    static LIGHT_TEXT_BGR := 0x1A1A1A
    static LIGHT_TEXT_MUTED_BGR := 0x5C5C5C
    static LIGHT_TEXT_DISABLED_BGR := 0x9E9E9E
    static LIGHT_ACCENT_BGR := 0xC06700

    static FLUENT_CORNER_RADIUS := 6.0
    static FLUENT_CARD_RADIUS := 8.0

    static RgbHexToBgrInt(rgbHex) {
        h := RegExReplace(Trim(String(rgbHex)), "^(#|0x)", "")
        if (StrLen(h) != 6)
            return 0
        return Integer("0x" SubStr(h, 5, 2) SubStr(h, 3, 2) SubStr(h, 1, 2))
    }

    static _MakePalette(liveBg, liveIc, muteBg, muteIc, recOffBg, recOffIc, recActBg, recActIc, recPauBg, recPauIc, stOffBg, stOffIc, stOnBg, stOnIc, scBg, scTxt, chClrBg, chClrIc, chAltBg, chAltIc, strmOffBg := "374151", strmOffIc := "9CA3AF", strmLiveBg := "E11D48", strmLiveIc := "881337", strmWarnBg := "EA580C", strmWarnIc := "7C2D12", vcOffBg := "374151", vcOffIc := "9CA3AF", vcOnBg := "0D9488", vcOnIc := "134E4A") {
        return {
            live: liveBg, muted: muteBg,
            borderLive: UIConstants.RgbHexToBgrInt(liveBg), borderMuted: UIConstants.RgbHexToBgrInt(muteBg),
            iconLive: liveIc, iconMuted: muteIc,
            recOff: recOffBg, recBorderOff: UIConstants.RgbHexToBgrInt(recOffBg), recIconOff: recOffIc,
            recActive: recActBg, recBorderActive: UIConstants.RgbHexToBgrInt(recActBg), recIconActive: recActIc,
            recPaused: recPauBg, recBorderPaused: UIConstants.RgbHexToBgrInt(recPauBg), recIconPaused: recPauIc,
            studioOff: stOffBg, studioBorderOff: UIConstants.RgbHexToBgrInt(stOffBg), studioIconOff: stOffIc,
            studioOn: stOnBg, studioBorderOn: UIConstants.RgbHexToBgrInt(stOnBg), studioIconOn: stOnIc,
            scene: scBg, sceneBorder: UIConstants.RgbHexToBgrInt(scBg), sceneText: scTxt,
            chatClear: chClrBg, chatBorderClear: UIConstants.RgbHexToBgrInt(chClrBg), chatIconClear: chClrIc,
            chatAlert: chAltBg, chatBorderAlert: UIConstants.RgbHexToBgrInt(chAltBg), chatIconAlert: chAltIc,
            streamOff: strmOffBg, streamBorderOff: UIConstants.RgbHexToBgrInt(strmOffBg), streamIconOff: strmOffIc,
            streamLive: strmLiveBg, streamBorderLive: UIConstants.RgbHexToBgrInt(strmLiveBg), streamIconLive: strmLiveIc,
            streamWarn: strmWarnBg, streamBorderWarn: UIConstants.RgbHexToBgrInt(strmWarnBg), streamIconWarn: strmWarnIc,
            vcamOff: vcOffBg, vcamBorderOff: UIConstants.RgbHexToBgrInt(vcOffBg), vcamIconOff: vcOffIc,
            vcamOn: vcOnBg, vcamBorderOn: UIConstants.RgbHexToBgrInt(vcOnBg), vcamIconOn: vcOnIc
        }
    }

    static GetColorPalette(presetName := "Standard", customLiveHex := "107C10", customMutedHex := "C42B1C") {
        switch NormalizeHudColorPreset(presetName) {
            case "Custom":
                cLive := NormalizeColorHex(customLiveHex, "107C10")
                cMuted := NormalizeColorHex(customMutedHex, "C42B1C")
                return UIConstants._MakePalette(
                    cLive, PickReadableIconHex(cLive),
                    cMuted, PickReadableIconHex(cMuted),
                    UIConstants.COLOR_REC_OFF, UIConstants.ICON_REC_OFF,
                    UIConstants.COLOR_REC_ACTIVE, UIConstants.ICON_REC_ACTIVE,
                    UIConstants.COLOR_REC_PAUSED, UIConstants.ICON_REC_PAUSED,
                    UIConstants.COLOR_STUDIO_OFF, UIConstants.ICON_STUDIO_OFF,
                    UIConstants.COLOR_STUDIO_ON, UIConstants.ICON_STUDIO_ON,
                    UIConstants.COLOR_SCENE, "FFFFFF",
                    UIConstants.COLOR_CHAT_CLEAR, UIConstants.ICON_CHAT_CLEAR,
                    UIConstants.COLOR_CHAT_ALERT, UIConstants.ICON_CHAT_ALERT,
                    UIConstants.COLOR_STREAM_OFF, UIConstants.ICON_STREAM_OFF,
                    UIConstants.COLOR_STREAM_LIVE, UIConstants.ICON_STREAM_LIVE,
                    UIConstants.COLOR_STREAM_WARN, UIConstants.ICON_STREAM_WARN,
                    UIConstants.COLOR_VCAM_OFF, UIConstants.ICON_VCAM_OFF,
                    UIConstants.COLOR_VCAM_ON, UIConstants.ICON_VCAM_ON
                )
            case "Colorblind Safe":
                return UIConstants._MakePalette(
                    "0072B2", "002A45", "D55E00", "4A1E00",
                    "374151", "9CA3AF", "D55E00", "4A1E00", "E69F00", "4A3200",
                    "374151", "9CA3AF", "CC79A7", "4A1D38",
                    "1E293B", "F8FAFC",
                    "374151", "9CA3AF", "56B4E9", "0C3B54",
                    "374151", "9CA3AF", "D55E00", "4A1E00", "E69F00", "4A3200",
                    "374151", "9CA3AF", "009E73", "003828"
                )
            case "OLED Stealth":
                return UIConstants._MakePalette(
                    "0F2E22", "34D399", "3B0D14", "FB7185",
                    "141417", "71717A", "3B0D14", "F87171", "2E1F05", "FBBF24",
                    "141417", "71717A", "23163D", "C084FC",
                    "09090B", "E4E4E7",
                    "141417", "71717A", "13233A", "60A5FA",
                    "141417", "71717A", "3B0D14", "FB7185", "381F06", "FDBA74",
                    "141417", "71717A", "0B2E2B", "2DD4BF"
                )
            case "Broadcast Tally":
                return UIConstants._MakePalette(
                    "16A34A", "052E16", "DC2626", "450A0A",
                    "1F2937", "9CA3AF", "B91C1C", "450A0A", "EA580C", "431407",
                    "1F2937", "9CA3AF", "6D28D9", "2E1065",
                    "111827", "F9FAFB",
                    "1F2937", "9CA3AF", "0284C7", "082F49",
                    "1F2937", "9CA3AF", "E11D48", "4C0519", "D97706", "451A03",
                    "1F2937", "9CA3AF", "0D9488", "042F2E"
                )
            case "Cyber Ocean":
                return UIConstants._MakePalette(
                    "06B6D4", "083344", "EC4899", "500724",
                    "1E293B", "94A3B8", "F43F5E", "4C0519", "F59E0B", "451A03",
                    "1E293B", "94A3B8", "6366F1", "1E1B4B",
                    "0F172A", "E0F2FE",
                    "1E293B", "94A3B8", "0EA5E9", "082F49",
                    "1E293B", "94A3B8", "EC4899", "500724", "F97316", "431407",
                    "1E293B", "94A3B8", "14B8A6", "042F2E"
                )
            default:
                return UIConstants._MakePalette(
                    UIConstants.COLOR_LIVE, UIConstants.ICON_LIVE,
                    UIConstants.COLOR_MUTED, UIConstants.ICON_MUTED,
                    UIConstants.COLOR_REC_OFF, UIConstants.ICON_REC_OFF,
                    UIConstants.COLOR_REC_ACTIVE, UIConstants.ICON_REC_ACTIVE,
                    UIConstants.COLOR_REC_PAUSED, UIConstants.ICON_REC_PAUSED,
                    UIConstants.COLOR_STUDIO_OFF, UIConstants.ICON_STUDIO_OFF,
                    UIConstants.COLOR_STUDIO_ON, UIConstants.ICON_STUDIO_ON,
                    UIConstants.COLOR_SCENE, "FFFFFF",
                    UIConstants.COLOR_CHAT_CLEAR, UIConstants.ICON_CHAT_CLEAR,
                    UIConstants.COLOR_CHAT_ALERT, UIConstants.ICON_CHAT_ALERT,
                    UIConstants.COLOR_STREAM_OFF, UIConstants.ICON_STREAM_OFF,
                    UIConstants.COLOR_STREAM_LIVE, UIConstants.ICON_STREAM_LIVE,
                    UIConstants.COLOR_STREAM_WARN, UIConstants.ICON_STREAM_WARN,
                    UIConstants.COLOR_VCAM_OFF, UIConstants.ICON_VCAM_OFF,
                    UIConstants.COLOR_VCAM_ON, UIConstants.ICON_VCAM_ON
                )
        }
    }
}

NormalizeColorHex(rawHex, fallback := "107C10") {
    clean := RegExReplace(Trim(String(rawHex)), "^(#|0x|0X)", "")
    if RegExMatch(clean, "^[0-9A-Fa-f]{6}$")
        return StrUpper(clean)
    fb := RegExReplace(Trim(String(fallback)), "^(#|0x|0X)", "")
    return RegExMatch(fb, "^[0-9A-Fa-f]{6}$") ? StrUpper(fb) : "107C10"
}

_SrgbLinearize(channel255) {
    chNorm := Float(channel255) / 255.0
    return (chNorm <= 0.03928) ? (chNorm / 12.92) : (((chNorm + 0.055) / 1.055) ** 2.4)
}

ColorRelativeLuminance(hexStr) {
    h := NormalizeColorHex(hexStr, "000000")
    r := _SrgbLinearize(Integer("0x" SubStr(h, 1, 2)))
    g := _SrgbLinearize(Integer("0x" SubStr(h, 3, 2)))
    b := _SrgbLinearize(Integer("0x" SubStr(h, 5, 2)))
    return 0.2126 * r + 0.7152 * g + 0.0722 * b
}

PickReadableIconHex(bgHex) {
    lumBg := ColorRelativeLuminance(bgHex)
    lumDark := 0.008568 ; Relative luminance of #111827
    contrastWhite := 1.05 / (lumBg + 0.05)
    contrastDark := (Max(lumBg, lumDark) + 0.05) / (Min(lumBg, lumDark) + 0.05)
    return (contrastDark > contrastWhite) ? "111827" : "FFFFFF"
}

GetHudColorPresetNames() {
    return ["Standard", "Colorblind Safe", "OLED Stealth", "Broadcast Tally", "Cyber Ocean", "Custom"]
}

NormalizeCornerStyle(rawVal, legacySleek := false) {
    s := StrLower(Trim(String(rawVal)))
    if (s = "pill" || s = "capsule" || s = "full")
        return "pill"
    if (s = "crisp" || s = "crisp (subtle)" || s = "subtle" || s = "sharp" || s = "square")
        return "crisp"
    if (s = "rounded" || s = "default" || s = "boxy")
        return "rounded"
    return legacySleek ? "pill" : "rounded"
}

GetCornerStyleDisplayName(styleVal) {
    s := NormalizeCornerStyle(styleVal)
    return (s = "pill") ? "Pill" : ((s = "crisp") ? "Crisp (Subtle)" : "Rounded")
}

NormalizeHudVisibilityMode(mode) {
    m := StrLower(Trim(String(mode)))
    if (m = "mutedoralert")
        return "MutedOrAlert"
    if (m = "cornertallydot")
        return "CornerTallyDot"
    return "Always"
}

NormalizeHudColorPreset(name) {
    cleaned := StrLower(Trim(String(name)))
    for pName in GetHudColorPresetNames() {
        if (StrLower(pName) = cleaned)
            return pName
    }
    return "Standard"
}

class AudioMeter {
    static IID_IAudioEndpointVolume := "{5CDF2C82-841E-4546-9722-0CF74078229A}"
    static _enum := ""
    static _meter := ""
    static _nextRetryTick := 0
    static _epVol := ""
    static _nextEpRetryTick := 0
    static _activeDeviceId := ""
    static _activeDeviceName := ""
    static _activeMatchKind := "default"
    static _targetObsDeviceId := ""
    static _targetFriendlyHint := ""
    static _routingMode := 1
    static _lastHotSwapCheckTick := 0
    static _mockOsMute := ""
    static _mockSetOsMuteFn := ""
    static _mockDeviceName := ""
    static _mockEnumDevices := ""
    static _mockDeviceMuteMap := ""

    static NormalizePeak(rawPeak) {
        p := Min(1.0, Max(0.0, Float(rawPeak)))
        return (p > 0.005) ? Min(1.0, Sqrt(p)) : 0.0
    }

    static Shutdown() {
        this._meter := ""
        this._epVol := ""
        this._enum := ""
        this._nextRetryTick := 0
        this._nextEpRetryTick := 0
        this._activeDeviceId := ""
        this._activeDeviceName := ""
        this._activeMatchKind := "default"
    }

    static SetTargetDeviceHint(obsDeviceId := "", friendlyHint := "", routingMode := 1) {
        cleanDevId := Trim(String(obsDeviceId))
        if (StrLower(cleanDevId) = "default")
            cleanDevId := ""
        cleanHint := Trim(String(friendlyHint))
        rm := Integer(routingMode)
        if (rm < 1 || rm > 3)
            rm := 1
        changed := (cleanDevId != this._targetObsDeviceId || cleanHint != this._targetFriendlyHint || rm != this._routingMode)
        this._targetObsDeviceId := cleanDevId
        this._targetFriendlyHint := cleanHint
        this._routingMode := rm
        if (changed) {
            this._meter := ""
            this._epVol := ""
            this._nextRetryTick := 0
            this._nextEpRetryTick := 0
            this._activeDeviceId := ""
            this._activeDeviceName := ""
            this._activeMatchKind := "default"
        }
        return changed
    }

    static _EnsureEnumerator() {
        if (!IsObject(this._enum))
            this._enum := ComObject("{BCDE0395-E52F-467C-8E3D-C4579291692E}", "{A95664D2-9614-4F35-A746-DE8DB63617E6}")
        return this._enum
    }

    static _GetDeviceId(devObj) {
        if (!IsObject(devObj))
            return ""
        pId := 0
        try ComCall(5, devObj, "Ptr*", &pId) ; IMMDevice::GetId
        if (pId) {
            idStr := StrGet(pId, "UTF-16")
            DllCall("ole32\CoTaskMemFree", "Ptr", pId)
            return idStr
        }
        return ""
    }

    static _GetDeviceFriendlyName(devObj) {
        if (!IsObject(devObj))
            return ""
        pStore := 0
        try ComCall(4, devObj, "UInt", 0, "Ptr*", &pStore) ; IMMDevice::OpenPropertyStore(STGM_READ)
        if (!pStore)
            return ""
        store := ComValue(13, pStore)
        pKey := Buffer(20, 0)
        if (DllCall("ole32\CLSIDFromString", "WStr", "{a45c254e-df1c-4efd-8020-67d146a850e0}", "Ptr", pKey, "Int") != 0)
            return ""
        NumPut("UInt", 14, pKey, 16) ; PKEY_Device_FriendlyName
        propVar := Buffer(24, 0)
        nameStr := ""
        try {
            hr := ComCall(5, store, "Ptr", pKey, "Ptr", propVar) ; IPropertyStore::GetValue
            if (hr == 0 && NumGet(propVar, 0, "UShort") == 31) { ; VT_LPWSTR
                pStr := NumGet(propVar, 8, "Ptr")
                if (pStr)
                    nameStr := Trim(StrGet(pStr, "UTF-16"))
            }
        } finally {
            try DllCall("ole32\PropVariantClear", "Ptr", propVar)
        }
        return nameStr
    }

    static EnumCaptureEndpoints() {
        if (IsObject(this._mockEnumDevices) && (this._mockEnumDevices is Array))
            return this._mockEnumDevices
        out := []
        try {
            enumObj := this._EnsureEnumerator()
            pColl := 0
            hr := ComCall(3, enumObj, "Int", 1, "UInt", 1, "Ptr*", &pColl) ; EnumAudioEndpoints(eCapture=1, DEVICE_STATE_ACTIVE=1)
            if (hr != 0 || !pColl)
                return out
            coll := ComValue(13, pColl)
            cnt := 0
            ComCall(3, coll, "UInt*", &cnt) ; IMMDeviceCollection::GetCount
            Loop cnt {
                pDev := 0
                try ComCall(4, coll, "UInt", A_Index - 1, "Ptr*", &pDev) ; Item
                if (!pDev)
                    continue
                dev := ComValue(13, pDev)
                idStr := this._GetDeviceId(dev)
                nmStr := this._GetDeviceFriendlyName(dev)
                if (idStr != "")
                    out.Push({ id: idStr, name: (nmStr != "" ? nmStr : idStr) })
            }
        } catch {
            this._enum := ""
        }
        return out
    }

    static _IsGenericObsMicName(nm) {
        s := StrLower(Trim(String(nm)))
        return (s = "" || s = "default" || RegExMatch(s, "^mic/aux(\s*\d+)?$") || RegExMatch(s, "^desktop audio(\s*\d+)?$"))
    }

    static _ResolveTargetDevice() {
        if (IsObject(this._mockEnumDevices) && (this._mockEnumDevices is Array)) {
            if (this._targetObsDeviceId != "") {
                for _, item in this._mockEnumDevices {
                    if (StrLower(item.id) = StrLower(this._targetObsDeviceId))
                        return { dev: "", id: item.id, name: item.name, matchedBy: "obs_device_id" }
                }
            }
            if (!this._IsGenericObsMicName(this._targetFriendlyHint)) {
                needle := StrLower(this._targetFriendlyHint)
                for _, item in this._mockEnumDevices {
                    hay := StrLower(item.name)
                    if (hay = needle || InStr(hay, needle) || InStr(needle, hay))
                        return { dev: "", id: item.id, name: item.name, matchedBy: "friendly_name" }
                }
            }
            if (this._mockEnumDevices.Length > 0)
                return { dev: "", id: this._mockEnumDevices[1].id, name: this._mockEnumDevices[1].name, matchedBy: "default" }
            return { dev: "", id: "", name: "", matchedBy: "none" }
        }
        try {
            enumObj := this._EnsureEnumerator()
            ; 1. Exact OBS WASAPI device_id match
            if (this._targetObsDeviceId != "") {
                pDev := 0
                try ComCall(5, enumObj, "WStr", this._targetObsDeviceId, "Ptr*", &pDev) ; GetDevice
                if (pDev) {
                    dev := ComValue(13, pDev)
                    stateFlags := 0
                    try ComCall(6, dev, "UInt*", &stateFlags) ; IMMDevice::GetState (1 = ACTIVE)
                    if (stateFlags == 1) {
                        nm := this._GetDeviceFriendlyName(dev)
                        return { dev: dev, id: this._targetObsDeviceId, name: (nm != "" ? nm : this._targetObsDeviceId), matchedBy: "obs_device_id" }
                    }
                }
            }
            ; 2. Friendly name match against active capture endpoints (skip generic "Mic/Aux")
            if (!this._IsGenericObsMicName(this._targetFriendlyHint)) {
                needle := StrLower(this._targetFriendlyHint)
                eps := this.EnumCaptureEndpoints()
                matchedEp := ""
                for _, ep in eps {
                    hay := StrLower(ep.name)
                    if (hay = needle || InStr(hay, needle) || InStr(needle, hay)) {
                        matchedEp := ep
                        break
                    }
                }
                if (IsObject(matchedEp)) {
                    pDev := 0
                    try ComCall(5, enumObj, "WStr", matchedEp.id, "Ptr*", &pDev)
                    if (pDev) {
                        dev := ComValue(13, pDev)
                        return { dev: dev, id: matchedEp.id, name: matchedEp.name, matchedBy: "friendly_name" }
                    }
                }
            }
            ; 3. Default capture endpoint fallback (OBS-primary Mode 1 prefers eConsole=0; Mode 2/3 prefers eCommunications=2)
            roles := (this._routingMode == 1) ? [0, 2] : [2, 0]
            for _, role in roles {
                pDev := 0
                try ComCall(4, enumObj, "Int", 1, "Int", role, "Ptr*", &pDev)
                if (pDev) {
                    dev := ComValue(13, pDev)
                    idStr := this._GetDeviceId(dev)
                    nm := this._GetDeviceFriendlyName(dev)
                    return { dev: dev, id: idStr, name: (nm != "" ? nm : "Default Microphone"), matchedBy: "default" }
                }
            }
        } catch {
            this._enum := ""
        }
        return { dev: "", id: "", name: "", matchedBy: "none" }
    }

    static GetDefaultCaptureDeviceId() {
        try {
            enumObj := this._EnsureEnumerator()
            roles := (this._routingMode == 1) ? [0, 2] : [2, 0]
            for _, role in roles {
                pDev := 0
                try ComCall(4, enumObj, "Int", 1, "Int", role, "Ptr*", &pDev)
                if (pDev) {
                    dev := ComValue(13, pDev)
                    idStr := this._GetDeviceId(dev)
                    if (idStr != "")
                        return idStr
                }
            }
        }
        return ""
    }

    static _IsCaptureDeviceActiveById(devId) {
        if (devId = "")
            return false
        enum := this._EnsureEnumerator()
        if (!IsObject(enum))
            return false
        try {
            pDev := 0
            ; IMMDeviceEnumerator::GetDevice (vtable index 5)
            hr := ComCall(5, enum, "WStr", devId, "Ptr*", &pDev)
            if (hr != 0 || !pDev)
                return false
            dev := ComValue(13, pDev)
            st := 0
            ; IMMDevice::GetState (vtable index 6): DEVICE_STATE_ACTIVE == 1
            hrSt := ComCall(6, dev, "UInt*", &st)
            return (hrSt == 0 && st == 1)
        } catch {
            return false
        }
    }

    static CheckHotSwapRebind(nowTick := "") {
        if (nowTick = "")
            nowTick := A_TickCount
        ; #5: Relax healthy hot-swap poll from 3s to 10s (COM errors still trigger immediate rebind)
        if (nowTick - this._lastHotSwapCheckTick < 10000)
            return false
        this._lastHotSwapCheckTick := nowTick
        if (IsObject(this._mockEnumDevices) && (this._mockEnumDevices is Array)) {
            res := this._ResolveTargetDevice()
            if (res.id != "" && this._activeDeviceId != "" && res.id != this._activeDeviceId) {
                this._activeDeviceId := res.id
                this._activeDeviceName := res.name
                this._activeMatchKind := res.matchedBy
                return true
            }
            if (res.id != "" && this._activeDeviceId = "") {
                this._activeDeviceId := res.id
                this._activeDeviceName := res.name
                this._activeMatchKind := res.matchedBy
            }
            return false
        }
        if (this._activeMatchKind = "obs_device_id" || this._activeMatchKind = "friendly_name") {
            if (this._activeDeviceId != "" && this._IsCaptureDeviceActiveById(this._activeDeviceId))
                return false
            eps := this.EnumCaptureEndpoints()
            stillActive := false
            for _, ep in eps {
                if (ep.id = this._activeDeviceId) {
                    stillActive := true
                    break
                }
            }
            if (!stillActive && this._activeDeviceId != "") {
                this.Shutdown()
                if (IsSet(DiagnosticLogger))
                    try DiagnosticLogger.RecordBreadcrumb("Audio", "CoreAudioTargetUnplugged", "rebind=fallback")
                return true
            }
            return false
        }
        curId := this.GetDefaultCaptureDeviceId()
        if (curId != "" && this._activeDeviceId != "" && curId != this._activeDeviceId) {
            this.Shutdown()
            this._activeDeviceId := curId
            if (IsSet(DiagnosticLogger))
                try DiagnosticLogger.RecordBreadcrumb("Audio", "CoreAudioHotSwapRebind", "newDev=" SubStr(curId, 1, 24))
            return true
        }
        if (curId != "" && this._activeDeviceId = "")
            this._activeDeviceId := curId
        return false
    }

    static Reset() {
        this.Shutdown()
    }

    static _ActivateCaptureInterface(iidStr, retryProp := "_nextEpRetryTick") {
        if (A_TickCount < this.%retryProp%)
            return ""
        try {
            resolved := this._ResolveTargetDevice()
            if (!IsObject(resolved) || !IsObject(resolved.dev)) {
                this.%retryProp% := A_TickCount + 5000
                return ""
            }
            dev := resolved.dev
            iidBuf := Buffer(16, 0)
            hrGuid := DllCall("ole32\CLSIDFromString", "WStr", iidStr, "Ptr", iidBuf, "Int")
            if (hrGuid != 0) {
                this.%retryProp% := A_TickCount + 5000
                return ""
            }
            pIface := 0
            ComCall(3, dev, "Ptr", iidBuf, "UInt", 23, "Ptr", 0, "Ptr*", &pIface)
            if (!pIface) {
                this.%retryProp% := A_TickCount + 5000
                return ""
            }
            this._activeDeviceId := resolved.id
            this._activeDeviceName := resolved.name
            this._activeMatchKind := resolved.matchedBy
            return ComValue(13, pIface)
        } catch {
            this._enum := ""
            this.%retryProp% := A_TickCount + 3000
            return ""
        }
    }

    static _EnsureEndpointVolume() {
        if (IsObject(this._epVol))
            return this._epVol
        epVol := this._ActivateCaptureInterface(this.IID_IAudioEndpointVolume, "_nextEpRetryTick")
        if (IsObject(epVol))
            this._epVol := epVol
        return this._epVol
    }

    static GetOsMicMute() {
        if (Type(this._mockOsMute) != "String" || this._mockOsMute != "") {
            m := this._mockOsMute
            if (m == -1 || m = "-1")
                return -1
            if (m = "0" || (Type(m) = "String" && StrLower(Trim(m)) = "false"))
                return false
            return !!m
        }
        if (IsObject(this._mockDeviceMuteMap) && (this._mockDeviceMuteMap is Map)) {
            res := this._ResolveTargetDevice()
            this._activeDeviceId := res.id
            this._activeDeviceName := res.name
            this._activeMatchKind := res.matchedBy
            if (res.id != "" && this._mockDeviceMuteMap.Has(res.id))
                return !!this._mockDeviceMuteMap[res.id]
            return -1
        }
        this.CheckHotSwapRebind()
        epVol := this._EnsureEndpointVolume()
        if (!IsObject(epVol))
            return -1
        try {
            isMuted := 0
            hr := ComCall(15, epVol, "Int*", &isMuted)
            if (hr != 0)
                return -1
            return !!isMuted
        } catch {
            this._epVol := ""
            this._enum := ""
            this._nextEpRetryTick := A_TickCount + 3000
            return -1
        }
    }

    static GetOsMicStateInfo() {
        m := this.GetOsMicMute()
        devName := (this._mockDeviceName != "") ? this._mockDeviceName : ((this._activeDeviceName != "") ? this._activeDeviceName : "Default Microphone")
        return {
            available: (m != -1),
            muted: (m == true),
            rawMute: m,
            deviceId: this._activeDeviceId,
            deviceName: devName,
            matchedBy: this._activeMatchKind
        }
    }

    static SetOsMicMute(muted) {
        target := !!muted
        if (IsObject(this._mockSetOsMuteFn)) {
            try return !!this._mockSetOsMuteFn.Call(target)
            catch
                return false
        }
        if (IsObject(this._mockDeviceMuteMap) && (this._mockDeviceMuteMap is Map)) {
            res := this._ResolveTargetDevice()
            if (res.id != "" && this._mockDeviceMuteMap.Has(res.id)) {
                this._mockDeviceMuteMap[res.id] := target
                return true
            }
            return false
        }
        epVol := this._EnsureEndpointVolume()
        if (!IsObject(epVol))
            return false
        try {
            hr := ComCall(14, epVol, "Int", target ? 1 : 0, "Ptr", 0)
            return (hr == 0)
        } catch {
            this._epVol := ""
            this._enum := ""
            this._nextEpRetryTick := A_TickCount + 3000
            return false
        }
    }

    static GetRawPeak() {
        this.CheckHotSwapRebind()
        try {
            if (!IsObject(this._meter)) {
                meter := this._ActivateCaptureInterface("{C02216F6-8C67-4B5B-9D00-D008E73E0064}", "_nextRetryTick")
                if (!IsObject(meter))
                    return -1.0
                this._meter := meter
            }
            peak := 0.0
            hr := ComCall(3, this._meter, "Float*", &peak)
            if (hr != 0)
                return -1.0
            return Max(0.0, Float(peak))
        } catch {
            this._meter := ""
            this._enum := ""
            this._nextRetryTick := A_TickCount + 3000
            return -1.0
        }
    }

    static GetPeak() {
        raw := this.GetRawPeak()
        return (raw >= 0.0) ? AudioMeter.NormalizePeak(raw) : 0.0
    }
}

class Theme {
    static OverrideMode := ""
    static OpenWindows := Map()
    static NamedWindows := Map()
    static HoverMap := Map()
    static PressMap := Map()
    static TabHoverMap := Map()
    static BoldFontCache := Map()
    static SuspendLockCount := 0
    static WasSuspendedBeforeDialogs := false
    static hUxtheme := 0
    static fnSetPreferredAppMode := 0
    static fnFlushMenuThemes := 0
    static _uxthemeLoaded := false
    static hkSubclassPtr := 0
    static tabSubclassPtr := 0
    static staticSubclassPtr := 0
    static btnSubclassPtr := 0
    static gbSubclassPtr := 0
    static hdrSubclassPtr := 0
    static parentSubclassPtr := 0
    static _subclassedHwnds := Map()
    static UiFont := "Segoe UI"
    static initialized := false
    static lastIsDark := -1

    static Init(mode := "") {
        this.EnsureInitialized()
        if (mode != "")
            this.SetMode(mode, false)
        this.ApplyMenuTheme()
    }

    static _AttachSubclass(hwnd, procProp, uId, dwRefData := 0) {
        if (!hwnd)
            return false
        pfn := this.%procProp%
        if (!pfn)
            return false
        if (DllCall("comctl32\SetWindowSubclass", "Ptr", hwnd, "Ptr", pfn, "Ptr", uId, "Ptr", dwRefData, "Int")) {
            this._subclassedHwnds[hwnd ":" uId] := { hwnd: hwnd, procProp: procProp, uId: uId }
            return true
        }
        return false
    }

    static _DetachSubclass(hwnd, procProp, uId) {
        key := hwnd ":" uId
        if (this._subclassedHwnds.Has(key))
            this._subclassedHwnds.Delete(key)
        pfn := this.%procProp%
        if (hwnd && pfn)
            try DllCall("comctl32\RemoveWindowSubclass", "Ptr", hwnd, "Ptr", pfn, "Ptr", uId)
    }

    static Shutdown() {
        for _, hBold in this.BoldFontCache {
            if (hBold)
                DllCall("DeleteObject", "Ptr", hBold)
        }
        this.BoldFontCache.Clear()
        try OnMessage(0x001A, WM_SETTINGCHANGE_Theme, 0)
        ; Detach every active Win32 subclass BEFORE CallbackFree to prevent 0xC000041D exit crashes
        for _, entry in this._subclassedHwnds {
            pfn := this.%entry.procProp%
            if (pfn && entry.hwnd && DllCall("user32\IsWindow", "Ptr", entry.hwnd, "Int"))
                try DllCall("comctl32\RemoveWindowSubclass", "Ptr", entry.hwnd, "Ptr", pfn, "Ptr", entry.uId)
        }
        this._subclassedHwnds.Clear()
        for _, propName in ["hkSubclassPtr", "tabSubclassPtr", "staticSubclassPtr", "btnSubclassPtr", "gbSubclassPtr", "hdrSubclassPtr", "parentSubclassPtr"] {
            if (this.%propName%) {
                try CallbackFree(this.%propName%)
                this.%propName% := 0
            }
        }
        if (this._uxthemeLoaded && this.hUxtheme) {
            DllCall("FreeLibrary", "Ptr", this.hUxtheme)
            this.hUxtheme := 0
            this._uxthemeLoaded := false
        }
        this.initialized := false
    }

    static AcquireSuspend() {
        if (this.SuspendLockCount == 0)
            this.WasSuspendedBeforeDialogs := A_IsSuspended
        this.SuspendLockCount += 1
        Suspend(True)
    }

    static ReleaseSuspend() {
        if (this.SuspendLockCount > 0) {
            this.SuspendLockCount -= 1
            if (this.SuspendLockCount == 0 && !this.WasSuspendedBeforeDialogs)
                Suspend(False)
        }
    }

    static FocusExistingWindow(winKey) {
        if (winKey != "" && this.NamedWindows.Has(winKey)) {
            existing := this.NamedWindows[winKey]
            try {
                if (IsObject(existing) && WinExist("ahk_id " existing.Hwnd)) {
                    WinActivate("ahk_id " existing.Hwnd)
                    return existing
                }
            }
            this.NamedWindows.Delete(winKey)
        }
        return ""
    }

    static UnregisterWindow(guiObj, winKey := "") {
        if (IsObject(guiObj) && this.OpenWindows.Has(guiObj.Hwnd))
            this.OpenWindows.Delete(guiObj.Hwnd)
        if (winKey != "" && this.NamedWindows.Has(winKey))
            this.NamedWindows.Delete(winKey)
    }

    static SetMode(mode, refresh := true) {
        m := StrLower(Trim(mode))
        if (m = "dark")
            this.OverrideMode := "dark"
        else if (m = "light")
            this.OverrideMode := "light"
        else
            this.OverrideMode := ""
        if (refresh && this.initialized)
            this.RefreshOpenWindows()
    }

    static EnsureInitialized() {
        if (this.initialized)
            return
        Gdip.Startup()
        osParts := StrSplit(A_OSVersion, ".")
        buildNum := (osParts.Length >= 3) ? Integer(osParts[3]) : 0
        this.UiFont := (buildNum >= 22000) ? "Segoe UI Variable Text" : "Segoe UI"
        this.hUxtheme := DllCall("GetModuleHandle", "Str", "uxtheme", "Ptr")
        if (!this.hUxtheme) {
            this.hUxtheme := DllCall("LoadLibrary", "Str", "uxtheme", "Ptr")
            this._uxthemeLoaded := (this.hUxtheme != 0)
        }
        if (this.hUxtheme) {
            this.fnSetPreferredAppMode := DllCall("GetProcAddress", "Ptr", this.hUxtheme, "Ptr", 135, "Ptr")
            this.fnFlushMenuThemes := DllCall("GetProcAddress", "Ptr", this.hUxtheme, "Ptr", 136, "Ptr")
        }
        ; Use standard callbacks (not "Fast") so DefSubclassProc passthroughs (WM_CLOSE/WM_SIZE/WM_COMMAND/OnEvent)
        ; never deadlock AHK's thread scheduler; leaf paint helpers use Critical("On") + non-pumping SendMessageW.
        this.hkSubclassPtr := CallbackCreate(HotkeyFluentSubclassProc)
        this.tabSubclassPtr := CallbackCreate(TabFluentSubclassProc)
        this.staticSubclassPtr := CallbackCreate(StaticFluentSubclassProc)
        this.btnSubclassPtr := CallbackCreate(ButtonFluentSubclassProc)
        this.gbSubclassPtr := CallbackCreate(GroupBoxFluentSubclassProc)
        this.hdrSubclassPtr := CallbackCreate(HeaderFluentSubclassProc)
        this.parentSubclassPtr := CallbackCreate(ParentDialogSubclassProc)
        OnMessage(0x001A, WM_SETTINGCHANGE_Theme)
        this.initialized := true
    }

    static GetFont(hwnd, boldOrWeight := false) {
        hFont := DllCall("user32\SendMessageW", "Ptr", hwnd, "UInt", 0x0031, "Ptr", 0, "Ptr", 0, "Ptr") ; WM_GETFONT
        if (!hFont)
            hFont := DllCall("GetStockObject", "Int", 17, "Ptr") ; DEFAULT_GUI_FONT
        lf := Buffer(92, 0)
        if (DllCall("GetObjectW", "Ptr", hFont, "Int", 92, "Ptr", lf) == 0)
            return hFont
        targetWeight := (boldOrWeight is Integer && boldOrWeight > 1) ? boldOrWeight : (boldOrWeight ? 600 : 400)
        targetFace := this.UiFont
        fontKey := NumGet(lf, 0, "Int") ":" targetWeight ":" targetFace
        if this.BoldFontCache.Has(fontKey)
            return this.BoldFontCache[fontKey]
        NumPut("Int", targetWeight, lf, 16) ; fwWeight
        NumPut("UChar", 0, lf, 20)          ; lfItalic = 0 (strictly non-italic)
        NumPut("UChar", 0, lf, 21)          ; lfUnderline = 0
        NumPut("UChar", 0, lf, 22)          ; lfStrikeOut = 0
        NumPut("UChar", 5, lf, 26)          ; lfQuality = 5 (CLEARTYPE_QUALITY)
        StrPut(targetFace, lf.Ptr + 28, 32, "UTF-16")
        hNewFont := DllCall("CreateFontIndirectW", "Ptr", lf, "Ptr")
        if (hNewFont) {
            this.BoldFontCache[fontKey] := hNewFont
            return hNewFont
        }
        return hFont
    }

    static IsHighContrastActive() {
        buf := Buffer(16, 0)
        NumPut("UInt", 16, buf, 0)
        try {
            if (DllCall("user32\SystemParametersInfoW", "UInt", 0x0042, "UInt", 16, "Ptr", buf.Ptr, "UInt", 0, "Int"))
                return !!(NumGet(buf, 4, "UInt") & 0x1)
        }
        return false
    }

    static IsDarkMode() {
        if (this.OverrideMode = "dark")
            return true
        if (this.OverrideMode = "light")
            return false
        try {
            appsLight := RegRead("HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize", "AppsUseLightTheme", 1)
            return (appsLight == 0)
        } catch {
            return false
        }
    }

    static ApplyMenuTheme(isDark := "") {
        this.EnsureInitialized()
        if (isDark = "")
            isDark := this.IsDarkMode()
        this.lastIsDark := isDark ? 1 : 0
        if (this.fnSetPreferredAppMode)
            DllCall(this.fnSetPreferredAppMode, "Int", isDark ? 2 : 3, "Int")
        if (this.fnFlushMenuThemes)
            DllCall(this.fnFlushMenuThemes)
    }

    static ApplyTitleBarTheme(hwnd, isDark) {
        useDark := isDark ? 1 : 0
        if (DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", hwnd, "Int", 20, "Int*", &useDark, "Int", 4) != 0)
            DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", hwnd, "Int", 19, "Int*", &useDark, "Int", 4)
        ; DWMWA_WINDOW_CORNER_PREFERENCE = 33 (2 = DWMWCP_ROUND)
        cornerPref := 2
        DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", hwnd, "Int", 33, "Int*", &cornerPref, "Int", 4)
        ; DWMWA_BORDER_COLOR = 34, DWMWA_CAPTION_COLOR = 35, DWMWA_TEXT_COLOR = 36
        brdColor := isDark ? UIConstants.DARK_BORDER_DISABLED_BGR : UIConstants.LIGHT_BORDER_BGR
        capColor := isDark ? UIConstants.DARK_BG_BGR : UIConstants.LIGHT_BG_BGR
        txtColor := isDark ? UIConstants.DARK_TEXT_BGR : UIConstants.LIGHT_TEXT_BGR
        DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", hwnd, "Int", 34, "UInt*", &brdColor, "Int", 4)
        DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", hwnd, "Int", 35, "UInt*", &capColor, "Int", 4)
        DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", hwnd, "Int", 36, "UInt*", &txtColor, "Int", 4)
    }

    static ApplyToWindow(guiObj, isDark := "", excludeFromCapture := "") {
        this.EnsureInitialized()
        if (isDark = "")
            isDark := this.IsDarkMode()
        this.ApplyMenuTheme(isDark)
        this.ApplyTitleBarTheme(guiObj.Hwnd, isDark)
        shouldExclude := (excludeFromCapture != "") ? !!excludeFromCapture : (IsSet(CaptureSafety) ? CaptureSafety.IsGlobalExcludeEnabled() : true)
        if (IsSet(ProtectWindowFromCapture))
            try ProtectWindowFromCapture(guiObj.Hwnd, shouldExclude)
        try {
            guiObj.Opt("+0x02000000") ; WS_CLIPCHILDREN prevents parent redraw from erasing themed children
            exSt := DllCall("user32\GetWindowLongPtr", "Ptr", guiObj.Hwnd, "Int", -20, "Ptr")
            if !(exSt & 0x00080000) ; Attach parent subclass to standard dialogs (swallows top-level WM_SETREDRAW DWM hide + dark-safe WM_ERASEBKGND)
                this._AttachSubclass(guiObj.Hwnd, "parentSubclassPtr", 7, 0)
        }
        try DllCall("uxtheme\SetWindowTheme", "Ptr", guiObj.Hwnd, "Str", isDark ? "DarkMode_Explorer" : "Explorer", "Ptr", 0)
        guiObj.BackColor := isDark ? UIConstants.DARK_BG : UIConstants.LIGHT_BG
        guiObj.SetFont("s10 w400 " (isDark ? "c" UIConstants.DARK_TEXT : "c" UIConstants.LIGHT_TEXT), this.UiFont)
        guiObj._isDark := isDark
        if (!guiObj.HasOwnProp("_themedCtrls"))
            guiObj._themedCtrls := []
        this.OpenWindows[guiObj.Hwnd] := guiObj
    }

    static RegisterControl(guiObj, ctrl, ctrlType := "", role := "") {
        ctrl._themeType := ctrlType
        ctrl._themeRole := role
        if (role = "tabButton" || role = "tabText")
            ctrl._inTab := true
        try ctrl.Opt("+0x04000000") ; WS_CLIPSIBLINGS prevents Tab2 & overlapping sibling controls from overpainting each other
        if (guiObj.HasOwnProp("_themedCtrls"))
            guiObj._themedCtrls.Push(ctrl)
        this.ApplyToControl(ctrl, ctrlType, guiObj.HasOwnProp("_isDark") ? guiObj._isDark : "", role)
    }

    static ApplyToControl(ctrl, ctrlType := "", isDark := "", role := "") {
        this.EnsureInitialized()
        if (!IsObject(ctrl))
            return
        if (isDark = "")
            isDark := this.IsDarkMode()
        if (ctrlType = "" && ctrl.HasOwnProp("_themeType"))
            ctrlType := ctrl._themeType
        if (role = "" && ctrl.HasOwnProp("_themeRole"))
            role := ctrl._themeRole

        if (ctrlType = "Button") {
            DllCall("uxtheme\SetWindowTheme", "Ptr", ctrl.Hwnd, "Str", isDark ? "DarkMode_Explorer" : "Explorer", "Ptr", 0)
            this._AttachSubclass(ctrl.Hwnd, "btnSubclassPtr", 4, 0)
            if DllCall("IsWindowVisible", "Ptr", ctrl.Hwnd)
                DllCall("InvalidateRect", "Ptr", ctrl.Hwnd, "Ptr", 0, "Int", 1)
        } else if (ctrlType = "Checkbox") {
            if (role = "tabText")
                ctrl.Opt(isDark ? ("+Background" UIConstants.DARK_SURFACE " c" UIConstants.DARK_TEXT) : ("+Background" UIConstants.LIGHT_SURFACE " c" UIConstants.LIGHT_TEXT))
            else
                ctrl.Opt(isDark ? ("+Background" UIConstants.DARK_BG " c" UIConstants.DARK_TEXT) : ("+Background" UIConstants.LIGHT_BG " c" UIConstants.LIGHT_TEXT))
            DllCall("uxtheme\SetWindowTheme", "Ptr", ctrl.Hwnd, "Str", isDark ? "DarkMode_Explorer" : "Explorer", "Ptr", 0)
        } else if (ctrlType = "Edit") {
            ctrl.Opt(isDark ? ("+Background" UIConstants.DARK_INPUT_BG " c" UIConstants.DARK_TEXT) : ("+Background" UIConstants.LIGHT_SURFACE " c" UIConstants.LIGHT_TEXT))
            try {
                edStyle := DllCall("GetWindowLong", "Ptr", ctrl.Hwnd, "Int", -16, "Int")
                if (edStyle & 0x0800) { ; ES_READONLY: avoid light-mode sunken 3D bevel in Dark Mode
                    if (isDark)
                        ctrl.Opt("-E0x200 +Border")
                    else
                        ctrl.Opt("+E0x200 -Border")
                }
            }
            DllCall("uxtheme\SetWindowTheme", "Ptr", ctrl.Hwnd, "Str", isDark ? "DarkMode_CFD" : "Explorer", "Ptr", 0)
            DllCall("InvalidateRect", "Ptr", ctrl.Hwnd, "Ptr", 0, "Int", 1)
        } else if (ctrlType = "ListBox" || ctrlType = "ListView") {
            ctrl.Opt(isDark ? ("+Background" UIConstants.DARK_INPUT_BG " c" UIConstants.DARK_TEXT) : ("+Background" UIConstants.LIGHT_SURFACE " c" UIConstants.LIGHT_TEXT))
            DllCall("uxtheme\SetWindowTheme", "Ptr", ctrl.Hwnd, "Str", isDark ? "DarkMode_Explorer" : "Explorer", "Ptr", 0)
            if (ctrlType = "ListView") {
                try SendMessage(0x1036, 0x00010000, 0x00010000, ctrl.Hwnd) ; LVS_EX_DOUBLEBUFFER
                try {
                    hHdr := SendMessage(0x101F, 0, 0, ctrl.Hwnd) ; LVM_GETHEADER
                    if (hHdr) {
                        DllCall("uxtheme\SetWindowTheme", "Ptr", hHdr, "Str", isDark ? "DarkMode_ItemsView" : "Explorer", "Ptr", 0)
                        this._AttachSubclass(hHdr, "hdrSubclassPtr", 6, ctrl.Hwnd)
                        DllCall("InvalidateRect", "Ptr", hHdr, "Ptr", 0, "Int", 1)
                    }
                }
            }
        } else if (ctrlType = "GroupBox") {
            try ctrl.Opt("+0x04000000") ; WS_CLIPSIBLINGS for clean layering behind sibling controls
            DllCall("uxtheme\SetWindowTheme", "Ptr", ctrl.Hwnd, "Str", "", "Str", "")
            DllCall("user32\SetWindowPos", "Ptr", ctrl.Hwnd, "Ptr", 1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x001B) ; HWND_BOTTOM | SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_NOREDRAW
            this._AttachSubclass(ctrl.Hwnd, "gbSubclassPtr", 5, 0)
            DllCall("InvalidateRect", "Ptr", ctrl.Hwnd, "Ptr", 0, "Int", 0)
        } else if (ctrlType = "Progress") {
            DllCall("uxtheme\SetWindowTheme", "Ptr", ctrl.Hwnd, "Str", "", "Str", "")
            try SendMessage(0x2001, 0, isDark ? UIConstants.DARK_INPUT_BG_BGR : UIConstants.LIGHT_BORDER_BGR, ctrl.Hwnd) ; PBM_SETBKCOLOR
            try SendMessage(0x0409, 0, isDark ? UIConstants.DARK_ACCENT_BGR : UIConstants.LIGHT_ACCENT_BGR, ctrl.Hwnd) ; PBM_SETBARCOLOR
            DllCall("InvalidateRect", "Ptr", ctrl.Hwnd, "Ptr", 0, "Int", 1)
        } else if (ctrlType = "DropDownList") {
            ctrl.Opt(isDark ? ("+Background" UIConstants.DARK_INPUT_BG " c" UIConstants.DARK_TEXT) : ("+Background" UIConstants.LIGHT_SURFACE " c" UIConstants.LIGHT_TEXT))
            DllCall("uxtheme\SetWindowTheme", "Ptr", ctrl.Hwnd, "Str", isDark ? "DarkMode_CFD" : "Explorer", "Ptr", 0)
            try {
                cbiSize := 40 + (3 * A_PtrSize)
                cbi := Buffer(cbiSize, 0)
                NumPut("UInt", cbiSize, cbi, 0)
                if (SendMessage(0x0164, 0, cbi.Ptr, ctrl.Hwnd)) { ; CB_GETCOMBOBOXINFO
                    hwndItem := NumGet(cbi, 40 + A_PtrSize, "Ptr")
                    if (hwndItem && hwndItem != ctrl.Hwnd)
                        DllCall("uxtheme\SetWindowTheme", "Ptr", hwndItem, "Str", isDark ? "DarkMode_CFD" : "Explorer", "Ptr", 0)
                    hwndList := NumGet(cbi, 40 + (2 * A_PtrSize), "Ptr")
                    if (hwndList)
                        DllCall("uxtheme\SetWindowTheme", "Ptr", hwndList, "Str", isDark ? "DarkMode_Explorer" : "Explorer", "Ptr", 0)
                }
            }
        } else if (ctrlType = "Hotkey") {
            this._AttachSubclass(ctrl.Hwnd, "hkSubclassPtr", 1, 0)
            DllCall("InvalidateRect", "Ptr", ctrl.Hwnd, "Ptr", 0, "Int", 1)
        } else if (ctrlType = "Tab") {
            try ctrl.Opt("-0x0200 +0x04000000") ; single row + WS_CLIPSIBLINGS so tab card never overpaints children
            this.RecalcTabHeaderSizes(ctrl)
            this.GetFont(ctrl.Hwnd, false)
            this.GetFont(ctrl.Hwnd, true)
            DllCall("SetWindowPos", "Ptr", ctrl.Hwnd, "Ptr", 1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x0013) ; HWND_BOTTOM | SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE
            this._AttachSubclass(ctrl.Hwnd, "tabSubclassPtr", 2, 0)
            DllCall("InvalidateRect", "Ptr", ctrl.Hwnd, "Ptr", 0, "Int", 0)
        } else if (ctrlType = "Text") {
            if (role = "accent") {
                ctrl.Opt(isDark ? ("+Background" UIConstants.DARK_BG " c" UIConstants.DARK_ACCENT) : ("+Background" UIConstants.LIGHT_BG " c" UIConstants.LIGHT_ACCENT))
            } else if (role = "tabText") {
                ctrl.Opt(isDark ? ("+Background" UIConstants.DARK_SURFACE " c" UIConstants.DARK_TEXT) : ("+Background" UIConstants.LIGHT_SURFACE " c" UIConstants.LIGHT_TEXT))
            } else if (role = "tabMuted") {
                ctrl.Opt(isDark ? ("+Background" UIConstants.DARK_SURFACE " c" UIConstants.DARK_TEXT_MUTED) : ("+Background" UIConstants.LIGHT_SURFACE " c" UIConstants.LIGHT_TEXT_MUTED))
            } else if (role = "tabWarning") {
                ctrl.Opt(isDark ? ("+Background" UIConstants.DARK_SURFACE " cF59E0B") : ("+Background" UIConstants.LIGHT_SURFACE " cB45309"))
            } else if (role = "warning") {
                ctrl.Opt(isDark ? ("+Background" UIConstants.DARK_BG " cF59E0B") : ("+Background" UIConstants.LIGHT_BG " cB45309"))
            } else if (role = "muted") {
                ctrl.Opt(isDark ? ("+Background" UIConstants.DARK_BG " c" UIConstants.DARK_TEXT_MUTED) : ("+Background" UIConstants.LIGHT_BG " c" UIConstants.LIGHT_TEXT_MUTED))
            } else {
                ctrl.Opt(isDark ? ("+Background" UIConstants.DARK_BG " c" UIConstants.DARK_TEXT) : ("+Background" UIConstants.LIGHT_BG " c" UIConstants.LIGHT_TEXT))
            }
            try WinSetStyle("+0x80", ctrl.Hwnd) ; SS_NOPREFIX so literal '&' renders cleanly
            this._AttachSubclass(ctrl.Hwnd, "staticSubclassPtr", 3, 0)
            DllCall("InvalidateRect", "Ptr", ctrl.Hwnd, "Ptr", 0, "Int", 1)
        }
    }

    static RecalcTabHeaderSizes(ctrl) {
        if (!IsObject(ctrl) || !ctrl.Hwnd)
            return false
        try ctrl.Opt("-0x0200")
        rc := Buffer(16, 0)
        if (!DllCall("GetClientRect", "Ptr", ctrl.Hwnd, "Ptr", rc))
            return false
        tw := NumGet(rc, 8, "Int")
        tabCount := DllCall("user32\SendMessageW", "Ptr", ctrl.Hwnd, "UInt", 0x1304, "Ptr", 0, "Ptr", 0, "Ptr") ; TCM_GETITEMCOUNT
        if (tabCount <= 0 || tw <= 0)
            return false
        dpi := 0
        try dpi := DllCall("user32\GetDpiForWindow", "Ptr", ctrl.Hwnd, "UInt")
        dpiScale := (dpi > 0 ? dpi : A_ScreenDPI) / 96.0
        itemH := Round(36 * dpiScale)
        itemW := Max(24, Floor((tw - 14) / tabCount))
        DllCall("user32\SendMessageW", "Ptr", ctrl.Hwnd, "UInt", 0x1329, "Ptr", 0, "Ptr", (itemH << 16) | (itemW & 0xFFFF), "Ptr") ; TCM_SETITEMSIZE
        Loop 24 {
            if (DllCall("user32\SendMessageW", "Ptr", ctrl.Hwnd, "UInt", 0x132C, "Ptr", 0, "Ptr", 0, "Ptr") <= 1 || itemW <= 24) ; TCM_GETROWCOUNT
                break
            itemW -= 2
            DllCall("user32\SendMessageW", "Ptr", ctrl.Hwnd, "UInt", 0x1329, "Ptr", 0, "Ptr", (itemH << 16) | (itemW & 0xFFFF), "Ptr")
        }
        DllCall("InvalidateRect", "Ptr", ctrl.Hwnd, "Ptr", 0, "Int", 1)
        return true
    }

    static EnforceContainerZOrder(guiObj) {
        if (!IsObject(guiObj) || !guiObj.Hwnd)
            return
        ; Keep container controls strictly behind all leaf sibling controls:
        ; Top -> Leaf controls -> GroupBox -> Tab/Tab2/Tab3 (Bottom).
        tabs := []
        try {
            for ctrl in guiObj {
                if (!ctrl.Hwnd)
                    continue
                if (ctrl.Type = "GroupBox")
                    DllCall("user32\SetWindowPos", "Ptr", ctrl.Hwnd, "Ptr", 1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x001B)
                else if (ctrl.Type = "Tab" || ctrl.Type = "Tab2" || ctrl.Type = "Tab3")
                    tabs.Push(ctrl.Hwnd)
            }
            for _, tHwnd in tabs
                DllCall("user32\SetWindowPos", "Ptr", tHwnd, "Ptr", 1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x001B)
        }
    }

    static RefreshWindow(guiObj, isDark := "") {
        if (!IsObject(guiObj) || !WinExist("ahk_id " guiObj.Hwnd))
            return
        if (isDark = "")
            isDark := this.IsDarkMode()
        this.ApplyToWindow(guiObj, isDark)
        if (guiObj.HasOwnProp("_themedCtrls")) {
            for ctrl in guiObj._themedCtrls {
                try this.ApplyToControl(ctrl, "", isDark)
            }
        }
        this.EnforceContainerZOrder(guiObj)
        if (guiObj.HasOwnProp("_onThemeRefresh") && guiObj._onThemeRefresh) {
            try guiObj._onThemeRefresh.Call()
        }
        DllCall("SetWindowPos", "Ptr", guiObj.Hwnd, "Ptr", 0, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x0037)
        DllCall("RedrawWindow", "Ptr", guiObj.Hwnd, "Ptr", 0, "Ptr", 0, "UInt", 0x0585)
    }

    static RefreshOpenWindows(isDark := "") {
        if (isDark = "")
            isDark := this.IsDarkMode()
        this.ApplyMenuTheme(isDark)
        stale := []
        for hwnd, guiObj in this.OpenWindows {
            if (IsObject(guiObj) && WinExist("ahk_id " hwnd))
                this.RefreshWindow(guiObj, isDark)
            else
                stale.Push(hwnd)
        }
        for hwnd in stale
            this.OpenWindows.Delete(hwnd)
    }
}

WM_SETTINGCHANGE_Theme(wParam, lParam, msg, hwnd) {
    curDark := Theme.IsDarkMode() ? 1 : 0
    if (curDark != Theme.lastIsDark)
        Theme.RefreshOpenWindows(curDark == 1)
}

FormatHkDisplayText(hkVal) {
    if (hkVal = "" || hkVal = "None")
        return "None"
    out := ""
    i := 1
    len := StrLen(hkVal)
    hasCtrl := false, hasShift := false, hasAlt := false, hasWin := false
    while (i < len) {
        ch := SubStr(hkVal, i, 1)
        if (ch = "^")
            hasCtrl := true
        else if (ch = "+")
            hasShift := true
        else if (ch = "!")
            hasAlt := true
        else if (ch = "#")
            hasWin := true
        else if (ch = "~" || ch = "$" || ch = "*") {
        } else {
            break
        }
        i += 1
    }
    keyPart := SubStr(hkVal, i)
    if (hasCtrl)
        out .= "Ctrl + "
    if (hasShift)
        out .= "Shift + "
    if (hasAlt)
        out .= "Alt + "
    if (hasWin)
        out .= "Win + "
    if (StrLen(keyPart) == 1)
        keyPart := StrUpper(keyPart)
    return out . keyPart
}

DrawFluentRoundedBox(pGraphics, x, y, w, h, radius, fillArgb, strokeArgb := 0, bottomAccentArgb := 0) {
    pPath := Gdip.CreateRoundedRectPath(x, y, w - 1.0, h - 1.0, radius)
    if (!pPath)
        return
    pFill := 0
    pPen := 0
    pAccPath := 0
    pAccFill := 0
    try {
        DllCall("gdiplus\GdipCreateSolidFill", "UInt", fillArgb, "Ptr*", &pFill)
        if (pFill)
            DllCall("gdiplus\GdipFillPath", "Ptr", pGraphics, "Ptr", pFill, "Ptr", pPath)
        if (strokeArgb != 0) {
            DllCall("gdiplus\GdipCreatePen1", "UInt", strokeArgb, "Float", 1.0, "Int", 2, "Ptr*", &pPen)
            if (pPen)
                DllCall("gdiplus\GdipDrawPath", "Ptr", pGraphics, "Ptr", pPen, "Ptr", pPath)
        }
        if (bottomAccentArgb != 0) {
            pAccPath := Gdip.CreateRoundedRectPath(x + 2.0, y + h - 3.0, w - 5.0, 2.0, 1.0)
            if (pAccPath) {
                DllCall("gdiplus\GdipCreateSolidFill", "UInt", bottomAccentArgb, "Ptr*", &pAccFill)
                if (pAccFill)
                    DllCall("gdiplus\GdipFillPath", "Ptr", pGraphics, "Ptr", pAccFill, "Ptr", pAccPath)
            }
        }
    } finally {
        if (pAccFill)
            DllCall("gdiplus\GdipDeleteBrush", "Ptr", pAccFill)
        if (pAccPath)
            DllCall("gdiplus\GdipDeletePath", "Ptr", pAccPath)
        if (pPen)
            DllCall("gdiplus\GdipDeletePen", "Ptr", pPen)
        if (pFill)
            DllCall("gdiplus\GdipDeleteBrush", "Ptr", pFill)
        DllCall("gdiplus\GdipDeletePath", "Ptr", pPath)
    }
}

DrawFluentControlText(hdc, textStr, x, y, w, h, hFont, textColorBgr, alignFlags := 0x0025) {
    if (textStr = "" || w <= 0 || h <= 0)
        return
    tRc := Buffer(16, 0)
    NumPut("Int", Integer(x), tRc, 0)
    NumPut("Int", Integer(y), tRc, 4)
    NumPut("Int", Integer(x + w), tRc, 8)
    NumPut("Int", Integer(y + h), tRc, 12)
    oldFont := hFont ? DllCall("SelectObject", "Ptr", hdc, "Ptr", hFont, "Ptr") : 0
    try {
        DllCall("SetBkMode", "Ptr", hdc, "Int", 1) ; TRANSPARENT
        DllCall("SetTextColor", "Ptr", hdc, "UInt", textColorBgr)
        DllCall("DrawTextW", "Ptr", hdc, "WStr", textStr, "Int", -1, "Ptr", tRc, "UInt", alignFlags)
    } finally {
        if (oldFont)
            DllCall("SelectObject", "Ptr", hdc, "Ptr", oldFont, "Ptr")
    }
}

_PaintButtonToDC(hwnd, hdc, pL := 0, pT := 0, pR := 0, pB := 0) {
    Critical("On")
    hdcMem := 0
    hbm := 0
    obm := 0
    hBrParent := 0
    pGraphics := 0
    try {
        if (!hdc)
            return 0
        rc := Buffer(16, 0)
        DllCall("GetClientRect", "Ptr", hwnd, "Ptr", rc)
        w := NumGet(rc, 8, "Int"), h := NumGet(rc, 12, "Int")
        if (w <= 0 || h <= 0)
            return 0

        hdcMem := DllCall("CreateCompatibleDC", "Ptr", hdc, "Ptr")
        hbm := DllCall("CreateCompatibleBitmap", "Ptr", hdc, "Int", Max(1, w), "Int", Max(1, h), "Ptr")
        if (!hdcMem || !hbm)
            return 0
        obm := DllCall("SelectObject", "Ptr", hdcMem, "Ptr", hbm, "Ptr")

        ctrl := GuiCtrlFromHwnd(hwnd)
        parentDark := (IsObject(ctrl) && IsObject(ctrl.Gui) && ctrl.Gui.HasOwnProp("_isDark")) ? ctrl.Gui._isDark : Theme.IsDarkMode()
        inTab := (IsObject(ctrl) && ctrl.HasOwnProp("_inTab") && ctrl._inTab)
        parentBgBgr := parentDark ? (inTab ? UIConstants.DARK_SURFACE_BGR : UIConstants.DARK_BG_BGR) : (inTab ? UIConstants.LIGHT_SURFACE_BGR : UIConstants.LIGHT_BG_BGR)

        hBrParent := DllCall("CreateSolidBrush", "UInt", parentBgBgr, "Ptr")
        if (hBrParent)
            DllCall("FillRect", "Ptr", hdcMem, "Ptr", rc, "Ptr", hBrParent)

        style := DllCall("GetWindowLong", "Ptr", hwnd, "Int", -16, "Int") ; GWL_STYLE
        isDefaultBtn := ((style & 0x0F) == 1) || (IsObject(ctrl) && ctrl.HasOwnProp("_themeRole") && (ctrl._themeRole = "accent" || ctrl._themeRole = "primary"))
        isEnabled := DllCall("IsWindowEnabled", "Ptr", hwnd)
        isHover := Theme.HoverMap.Get(hwnd, false)
        isPress := Theme.PressMap.Get(hwnd, false)

        if (parentDark) {
            if (!isEnabled) {
                fillArgb := 0xFF252525, strokeArgb := 0xFF333333, txtBgr := UIConstants.DARK_TEXT_DISABLED_BGR
            } else if (isDefaultBtn) {
                fillArgb := isPress ? 0xFF4CC2FF : (isHover ? 0xFF72D4FF : 0xFF60CDFF)
                strokeArgb := 0xFF72D4FF
                txtBgr := 0x140E0A
            } else {
                fillArgb := isPress ? 0xFF272727 : (isHover ? 0xFF3C3C3C : 0xFF333333)
                strokeArgb := isHover ? 0xFF565656 : 0xFF454545
                txtBgr := UIConstants.DARK_TEXT_BGR
            }
        } else {
            if (!isEnabled) {
                fillArgb := 0xFFF0F0F0, strokeArgb := 0xFFE0E0E0, txtBgr := UIConstants.LIGHT_TEXT_DISABLED_BGR
            } else if (isDefaultBtn) {
                fillArgb := isPress ? 0xFF005A9E : (isHover ? 0xFF1874C4 : 0xFF0067C0)
                strokeArgb := 0xFF005A9E
                txtBgr := 0xFFFFFF
            } else {
                fillArgb := isPress ? 0xFFEFEFEF : (isHover ? 0xFFF6F6F6 : 0xFFFBFBFB)
                strokeArgb := isHover ? 0xFFC8C8C8 : 0xFFDCDCDC
                txtBgr := UIConstants.LIGHT_TEXT_BGR
            }
        }

        DllCall("gdiplus\GdipCreateFromHDC", "Ptr", hdcMem, "Ptr*", &pGraphics)
        if (pGraphics) {
            DllCall("gdiplus\GdipSetSmoothingMode", "Ptr", pGraphics, "Int", 4)
            DrawFluentRoundedBox(pGraphics, 0, 0, w, h, UIConstants.FLUENT_CORNER_RADIUS, fillArgb, strokeArgb)
            DllCall("gdiplus\GdipDeleteGraphics", "Ptr", pGraphics)
            pGraphics := 0
        }

        btnTxt := IsObject(ctrl) ? StrReplace(ctrl.Text, "&&", "&") : ""
        hFont := Theme.GetFont(hwnd, 400)
        DrawFluentControlText(hdcMem, btnTxt, 4, 0, w - 8, h, hFont, txtBgr, 0x0825)

        if (pR > pL && pB > pT)
            DllCall("BitBlt", "Ptr", hdc, "Int", pL, "Int", pT, "Int", pR - pL, "Int", pB - pT, "Ptr", hdcMem, "Int", pL, "Int", pT, "UInt", 0x00CC0020)
        else
            DllCall("BitBlt", "Ptr", hdc, "Int", 0, "Int", 0, "Int", w, "Int", h, "Ptr", hdcMem, "Int", 0, "Int", 0, "UInt", 0x00CC0020)
        return 0
    } finally {
        if (pGraphics)
            DllCall("gdiplus\GdipDeleteGraphics", "Ptr", pGraphics)
        if (hBrParent)
            DllCall("DeleteObject", "Ptr", hBrParent)
        if (hdcMem && obm)
            DllCall("SelectObject", "Ptr", hdcMem, "Ptr", obm)
        if (hbm)
            DllCall("DeleteObject", "Ptr", hbm)
        if (hdcMem)
            DllCall("DeleteDC", "Ptr", hdcMem)
    }
}

ButtonFluentSubclassProc(hwnd, uMsg, wParam, lParam, uIdSubclass, dwRefData) {
    if (uMsg == 0x0082) { ; WM_NCDESTROY
        if Theme.HoverMap.Has(hwnd)
            Theme.HoverMap.Delete(hwnd)
        if Theme.PressMap.Has(hwnd)
            Theme.PressMap.Delete(hwnd)
        Theme._DetachSubclass(hwnd, "btnSubclassPtr", uIdSubclass)
        return DllCall("comctl32\DefSubclassProc", "Ptr", hwnd, "UInt", uMsg, "Ptr", wParam, "Ptr", lParam, "Ptr")
    }
    if (uMsg == 0x0014) ; WM_ERASEBKGND
        return 1
    if (uMsg == 0x0113) ; WM_TIMER (suppress uxtheme BufferedPaint fade timers)
        return 0
    if (uMsg == 0x0318 && wParam) ; WM_PRINTCLIENT
        return _PaintButtonToDC(hwnd, wParam)

    if (uMsg == 0x0200) { ; WM_MOUSEMOVE
        if (!Theme.HoverMap.Get(hwnd, false)) {
            Theme.HoverMap[hwnd] := true
            tme := Buffer(A_PtrSize == 8 ? 24 : 16, 0)
            NumPut("UInt", tme.Size, tme, 0)
            NumPut("UInt", 0x00000002, tme, 4) ; TME_LEAVE
            NumPut("Ptr", hwnd, tme, 8)
            DllCall("TrackMouseEvent", "Ptr", tme)
            DllCall("InvalidateRect", "Ptr", hwnd, "Ptr", 0, "Int", 0)
        }
    } else if (uMsg == 0x02A3) { ; WM_MOUSELEAVE
        Theme.HoverMap[hwnd] := false
        Theme.PressMap[hwnd] := false
        DllCall("InvalidateRect", "Ptr", hwnd, "Ptr", 0, "Int", 0)
    } else if (uMsg == 0x0201) { ; WM_LBUTTONDOWN
        Theme.PressMap[hwnd] := true
        DllCall("InvalidateRect", "Ptr", hwnd, "Ptr", 0, "Int", 0)
    } else if (uMsg == 0x0202) { ; WM_LBUTTONUP
        Theme.PressMap[hwnd] := false
        DllCall("InvalidateRect", "Ptr", hwnd, "Ptr", 0, "Int", 0)
    }

    if (uMsg == 0x000F) { ; WM_PAINT
        ps := Buffer(72, 0)
        hdc := DllCall("BeginPaint", "Ptr", hwnd, "Ptr", ps, "Ptr")
        try {
            if (hdc) {
                rcOff := A_PtrSize + 4
                pL := Max(0, NumGet(ps, rcOff, "Int"))
                pT := Max(0, NumGet(ps, rcOff + 4, "Int"))
                pR := NumGet(ps, rcOff + 8, "Int")
                pB := NumGet(ps, rcOff + 12, "Int")
                _PaintButtonToDC(hwnd, hdc, pL, pT, pR, pB)
            }
            return 0
        } finally {
            DllCall("EndPaint", "Ptr", hwnd, "Ptr", ps)
        }
    }

    res := DllCall("comctl32\DefSubclassProc", "Ptr", hwnd, "UInt", uMsg, "Ptr", wParam, "Ptr", lParam, "Ptr")
    if (uMsg == 0x0007 || uMsg == 0x0008 || uMsg == 0x000A || uMsg == 0x000C || uMsg == 0x00F3 || uMsg == 0x00F4) {
        if DllCall("IsWindowVisible", "Ptr", hwnd)
            DllCall("InvalidateRect", "Ptr", hwnd, "Ptr", 0, "Int", 0)
    }
    return res
}

_PaintHotkeyToDC(hwnd, hdc, pL := 0, pT := 0, pR := 0, pB := 0) {
    Critical("On")
    hdcMem := 0
    hbm := 0
    obm := 0
    hBrParent := 0
    pGraphics := 0
    try {
        if (!hdc)
            return 0
        rc := Buffer(16, 0)
        DllCall("GetClientRect", "Ptr", hwnd, "Ptr", rc)
        w := NumGet(rc, 8, "Int"), h := NumGet(rc, 12, "Int")
        if (w <= 0 || h <= 0)
            return 0

        hdcMem := DllCall("CreateCompatibleDC", "Ptr", hdc, "Ptr")
        hbm := DllCall("CreateCompatibleBitmap", "Ptr", hdc, "Int", Max(1, w), "Int", Max(1, h), "Ptr")
        if (!hdcMem || !hbm)
            return 0
        obm := DllCall("SelectObject", "Ptr", hdcMem, "Ptr", hbm, "Ptr")

        ctrl := GuiCtrlFromHwnd(hwnd)
        parentDark := (IsObject(ctrl) && IsObject(ctrl.Gui) && ctrl.Gui.HasOwnProp("_isDark")) ? ctrl.Gui._isDark : Theme.IsDarkMode()
        isEnabled := DllCall("IsWindowEnabled", "Ptr", hwnd)
        hasFocus := (DllCall("GetFocus", "Ptr") == hwnd)

        inTab := (IsObject(ctrl) && ctrl.HasOwnProp("_inTab") && ctrl._inTab)
        parentBgBgr := parentDark ? (inTab ? UIConstants.DARK_SURFACE_BGR : UIConstants.DARK_BG_BGR) : (inTab ? UIConstants.LIGHT_SURFACE_BGR : UIConstants.LIGHT_BG_BGR)
        hBrParent := DllCall("CreateSolidBrush", "UInt", parentBgBgr, "Ptr")
        if (hBrParent)
            DllCall("FillRect", "Ptr", hdcMem, "Ptr", rc, "Ptr", hBrParent)

        if (parentDark) {
            fillArgb := isEnabled ? 0xFF2D2D2D : 0xFF242424
            strokeArgb := hasFocus ? 0xFF505050 : (isEnabled ? 0xFF3D3D3D : 0xFF303030)
            accArgb := hasFocus ? 0xFF60CDFF : (isEnabled ? 0xFF686868 : 0)
            txtBgr := isEnabled ? UIConstants.DARK_TEXT_BGR : UIConstants.DARK_TEXT_DISABLED_BGR
        } else {
            fillArgb := isEnabled ? 0xFFFBFBFB : 0xFFF0F0F0
            strokeArgb := hasFocus ? 0xFFD0D0D0 : (isEnabled ? 0xFFE0E0E0 : 0xFFE8E8E8)
            accArgb := hasFocus ? 0xFF0067C0 : (isEnabled ? 0xFF8A8A8A : 0)
            txtBgr := isEnabled ? UIConstants.LIGHT_TEXT_BGR : UIConstants.LIGHT_TEXT_DISABLED_BGR
        }

        DllCall("gdiplus\GdipCreateFromHDC", "Ptr", hdcMem, "Ptr*", &pGraphics)
        if (pGraphics) {
            DllCall("gdiplus\GdipSetSmoothingMode", "Ptr", pGraphics, "Int", 4)
            DrawFluentRoundedBox(pGraphics, 0, 0, w, h, UIConstants.FLUENT_CORNER_RADIUS, fillArgb, strokeArgb, accArgb)
            DllCall("gdiplus\GdipDeleteGraphics", "Ptr", pGraphics)
            pGraphics := 0
        }

        dispTxt := IsObject(ctrl) ? FormatHkDisplayText(ctrl.Value) : "None"
        hFont := Theme.GetFont(hwnd, false)
        DrawFluentControlText(hdcMem, dispTxt, 8, 0, w - 16, h - 2, hFont, txtBgr, 0x0024)

        if (pR > pL && pB > pT)
            DllCall("BitBlt", "Ptr", hdc, "Int", pL, "Int", pT, "Int", pR - pL, "Int", pB - pT, "Ptr", hdcMem, "Int", pL, "Int", pT, "UInt", 0x00CC0020)
        else
            DllCall("BitBlt", "Ptr", hdc, "Int", 0, "Int", 0, "Int", w, "Int", h, "Ptr", hdcMem, "Int", 0, "Int", 0, "UInt", 0x00CC0020)
        return 0
    } finally {
        if (pGraphics)
            DllCall("gdiplus\GdipDeleteGraphics", "Ptr", pGraphics)
        if (hBrParent)
            DllCall("DeleteObject", "Ptr", hBrParent)
        if (hdcMem && obm)
            DllCall("SelectObject", "Ptr", hdcMem, "Ptr", obm)
        if (hbm)
            DllCall("DeleteObject", "Ptr", hbm)
        if (hdcMem)
            DllCall("DeleteDC", "Ptr", hdcMem)
    }
}

HotkeyFluentSubclassProc(hwnd, uMsg, wParam, lParam, uIdSubclass, dwRefData) {
    if (uMsg == 0x0082) { ; WM_NCDESTROY
        Theme._DetachSubclass(hwnd, "hkSubclassPtr", uIdSubclass)
        return DllCall("comctl32\DefSubclassProc", "Ptr", hwnd, "UInt", uMsg, "Ptr", wParam, "Ptr", lParam, "Ptr")
    }
    if (uMsg == 0x0014) ; WM_ERASEBKGND
        return 1
    if (uMsg == 0x0318 && wParam) ; WM_PRINTCLIENT
        return _PaintHotkeyToDC(hwnd, wParam)

    if (uMsg == 0x000F) { ; WM_PAINT
        ps := Buffer(72, 0)
        hdc := DllCall("BeginPaint", "Ptr", hwnd, "Ptr", ps, "Ptr")
        try {
            if (hdc) {
                rcOff := A_PtrSize + 4
                pL := Max(0, NumGet(ps, rcOff, "Int"))
                pT := Max(0, NumGet(ps, rcOff + 4, "Int"))
                pR := NumGet(ps, rcOff + 8, "Int")
                pB := NumGet(ps, rcOff + 12, "Int")
                _PaintHotkeyToDC(hwnd, hdc, pL, pT, pR, pB)
            }
            return 0
        } finally {
            DllCall("EndPaint", "Ptr", hwnd, "Ptr", ps)
        }
    }

    res := DllCall("comctl32\DefSubclassProc", "Ptr", hwnd, "UInt", uMsg, "Ptr", wParam, "Ptr", lParam, "Ptr")
    if (uMsg == 0x0007 || uMsg == 0x0008 || uMsg == 0x000A || uMsg == 0x0100 || uMsg == 0x0101 || uMsg == 0x0104 || uMsg == 0x0105 || uMsg == 0x0401)
        DllCall("InvalidateRect", "Ptr", hwnd, "Ptr", 0, "Int", 1)
    return res
}

_PaintTabToDC(hwnd, hdc, pL := 0, pT := 0, pR := 0, pB := 0) {
    Critical("On")
    hdcMem := 0
    hbm := 0
    obm := 0
    hBrBg := 0
    pGraphics := 0
    pPill := 0
    pPillBr := 0
    try {
        if (!hdc)
            return 0
        rc := Buffer(16, 0)
        DllCall("GetClientRect", "Ptr", hwnd, "Ptr", rc)
        w := NumGet(rc, 8, "Int"), h := NumGet(rc, 12, "Int")
        if (w <= 0 || h <= 0)
            return 0

        hdcMem := DllCall("CreateCompatibleDC", "Ptr", hdc, "Ptr")
        hbm := DllCall("CreateCompatibleBitmap", "Ptr", hdc, "Int", Max(1, w), "Int", Max(1, h), "Ptr")
        if (!hdcMem || !hbm)
            return 0
        obm := DllCall("SelectObject", "Ptr", hdcMem, "Ptr", hbm, "Ptr")

        ctrl := GuiCtrlFromHwnd(hwnd)
        parentDark := (IsObject(ctrl) && IsObject(ctrl.Gui) && ctrl.Gui.HasOwnProp("_isDark")) ? ctrl.Gui._isDark : Theme.IsDarkMode()
        bgBgr := parentDark ? UIConstants.DARK_BG_BGR : UIConstants.LIGHT_BG_BGR

        hBrBg := DllCall("CreateSolidBrush", "UInt", bgBgr, "Ptr")
        if (hBrBg)
            DllCall("FillRect", "Ptr", hdcMem, "Ptr", rc, "Ptr", hBrBg)

        ; Use non-pumping DefSubclassProc / SendMessageW inside paint to prevent re-entrant thread interruption
        tabCount := DllCall("comctl32\DefSubclassProc", "Ptr", hwnd, "UInt", 0x1304, "Ptr", 0, "Ptr", 0, "Ptr") ; TCM_GETITEMCOUNT
        curSel := DllCall("comctl32\DefSubclassProc", "Ptr", hwnd, "UInt", 0x130B, "Ptr", 0, "Ptr", 0, "Ptr")   ; TCM_GETCURSEL
        hoverIdx := Theme.TabHoverMap.Get(hwnd, -1)

        itemRc := Buffer(16, 0)
        panelTop := 38
        if (tabCount > 0) {
            DllCall("comctl32\DefSubclassProc", "Ptr", hwnd, "UInt", 0x130A, "Ptr", 0, "Ptr", itemRc.Ptr, "Ptr") ; TCM_GETITEMRECT
            panelTop := NumGet(itemRc, 12, "Int") + 4
        }

        cardFill := parentDark ? 0xFF2C2C2C : 0xFFFFFFFF
        cardStroke := parentDark ? 0xFF3D3D3D : 0xFFE5E5E5
        tabActiveFill := parentDark ? 0xFF2C2C2C : 0xFFFFFFFF
        tabActiveStroke := parentDark ? 0xFF454545 : 0xFFDCDCDC
        tabHoverFill := parentDark ? 0xFF282828 : 0xFFEAEAEA
        tabHoverStroke := parentDark ? 0xFF383838 : 0xFFE0E0E0
        accPillArgb := parentDark ? 0xFF60CDFF : 0xFF0067C0
        txtActiveBgr := parentDark ? UIConstants.DARK_TEXT_BGR : UIConstants.LIGHT_TEXT_BGR
        txtMutedBgr := parentDark ? UIConstants.DARK_TEXT_MUTED_BGR : UIConstants.LIGHT_TEXT_MUTED_BGR

        DllCall("gdiplus\GdipCreateFromHDC", "Ptr", hdcMem, "Ptr*", &pGraphics)
        if (pGraphics) {
            DllCall("gdiplus\GdipSetSmoothingMode", "Ptr", pGraphics, "Int", 4)

            ; Draw Windows 11 Explorer rounded card body
            DrawFluentRoundedBox(pGraphics, 0, panelTop, w, h - panelTop, UIConstants.FLUENT_CARD_RADIUS, cardFill, cardStroke)

            Loop tabCount {
                idx := A_Index - 1
                DllCall("comctl32\DefSubclassProc", "Ptr", hwnd, "UInt", 0x130A, "Ptr", idx, "Ptr", itemRc.Ptr, "Ptr")
                tx := NumGet(itemRc, 0, "Int") + 2
                ty := NumGet(itemRc, 4, "Int") + 1
                tw := (NumGet(itemRc, 8, "Int") - NumGet(itemRc, 0, "Int")) - 4
                th := (NumGet(itemRc, 12, "Int") - NumGet(itemRc, 4, "Int")) - 2
                isSel := (idx == curSel)

                if (isSel) {
                    DrawFluentRoundedBox(pGraphics, tx, ty, tw, th, UIConstants.FLUENT_CORNER_RADIUS, tabActiveFill, tabActiveStroke)
                    pillW := Max(20, Round(tw * 0.42))
                    pillX := tx + Round((tw - pillW) / 2)
                    pPill := Gdip.CreateRoundedRectPath(pillX, ty + th - 3.0, pillW, 3.0, 1.5)
                    if (pPill) {
                        DllCall("gdiplus\GdipCreateSolidFill", "UInt", accPillArgb, "Ptr*", &pPillBr)
                        if (pPillBr) {
                            DllCall("gdiplus\GdipFillPath", "Ptr", pGraphics, "Ptr", pPillBr, "Ptr", pPill)
                            DllCall("gdiplus\GdipDeleteBrush", "Ptr", pPillBr)
                            pPillBr := 0
                        }
                        DllCall("gdiplus\GdipDeletePath", "Ptr", pPill)
                        pPill := 0
                    }
                } else if (idx == hoverIdx) {
                    DrawFluentRoundedBox(pGraphics, tx, ty, tw, th, UIConstants.FLUENT_CORNER_RADIUS, tabHoverFill, tabHoverStroke)
                }
            }

            DllCall("gdiplus\GdipDeleteGraphics", "Ptr", pGraphics)
            pGraphics := 0
        }

        tabNames := (IsObject(ctrl) && ctrl.HasOwnProp("_tabNames")) ? ctrl._tabNames : []
        hFontReg := Theme.GetFont(hwnd, false)
        hFontBold := Theme.GetFont(hwnd, true)
        Loop tabCount {
            idx := A_Index - 1
            DllCall("comctl32\DefSubclassProc", "Ptr", hwnd, "UInt", 0x130A, "Ptr", idx, "Ptr", itemRc.Ptr, "Ptr")
            tx := NumGet(itemRc, 0, "Int") + 2
            ty := NumGet(itemRc, 4, "Int") + 1
            tw := (NumGet(itemRc, 8, "Int") - NumGet(itemRc, 0, "Int")) - 4
            th := (NumGet(itemRc, 12, "Int") - NumGet(itemRc, 4, "Int")) - 2
            isSel := (idx == curSel)
            lbl := (idx + 1 <= tabNames.Length) ? tabNames[idx + 1] : ("Tab " (idx + 1))
            DrawFluentControlText(hdcMem, lbl, tx + 2, ty, tw - 4, th - 1, isSel ? hFontBold : hFontReg, isSel ? txtActiveBgr : txtMutedBgr, 0x0825)
        }

        if (pR > pL && pB > pT)
            DllCall("BitBlt", "Ptr", hdc, "Int", pL, "Int", pT, "Int", pR - pL, "Int", pB - pT, "Ptr", hdcMem, "Int", pL, "Int", pT, "UInt", 0x00CC0020)
        else
            DllCall("BitBlt", "Ptr", hdc, "Int", 0, "Int", 0, "Int", w, "Int", h, "Ptr", hdcMem, "Int", 0, "Int", 0, "UInt", 0x00CC0020)
        return 0
    } finally {
        if (pPillBr)
            DllCall("gdiplus\GdipDeleteBrush", "Ptr", pPillBr)
        if (pPill)
            DllCall("gdiplus\GdipDeletePath", "Ptr", pPill)
        if (pGraphics)
            DllCall("gdiplus\GdipDeleteGraphics", "Ptr", pGraphics)
        if (hBrBg)
            DllCall("DeleteObject", "Ptr", hBrBg)
        if (hdcMem && obm)
            DllCall("SelectObject", "Ptr", hdcMem, "Ptr", obm)
        if (hbm)
            DllCall("DeleteObject", "Ptr", hbm)
        if (hdcMem)
            DllCall("DeleteDC", "Ptr", hdcMem)
    }
}

TabFluentSubclassProc(hwnd, uMsg, wParam, lParam, uIdSubclass, dwRefData) {
    if (uMsg == 0x0082) { ; WM_NCDESTROY
        if Theme.TabHoverMap.Has(hwnd)
            Theme.TabHoverMap.Delete(hwnd)
        Theme._DetachSubclass(hwnd, "tabSubclassPtr", uIdSubclass)
        return DllCall("comctl32\DefSubclassProc", "Ptr", hwnd, "UInt", uMsg, "Ptr", wParam, "Ptr", lParam, "Ptr")
    }
    if (uMsg == 0x0014) ; WM_ERASEBKGND
        return 1
    if (uMsg == 0x0318 && wParam) ; WM_PRINTCLIENT
        return _PaintTabToDC(hwnd, wParam)

    if (uMsg == 0x0200) { ; WM_MOUSEMOVE
        hti := Buffer(12, 0)
        mx := (lParam & 0xFFFF) - ((lParam & 0x8000) << 1)
        my := ((lParam >> 16) & 0xFFFF) - (((lParam >> 16) & 0x8000) << 1)
        NumPut("Int", mx, "Int", my, hti, 0)
        hitIdx := DllCall("comctl32\DefSubclassProc", "Ptr", hwnd, "UInt", 0x130D, "Ptr", 0, "Ptr", hti.Ptr, "Ptr") ; TCM_HITTEST
        prevHover := Theme.TabHoverMap.Get(hwnd, -1)
        if (hitIdx != prevHover) {
            Theme.TabHoverMap[hwnd] := hitIdx
            tme := Buffer(A_PtrSize == 8 ? 24 : 16, 0)
            NumPut("UInt", tme.Size, tme, 0)
            NumPut("UInt", 0x00000002, tme, 4) ; TME_LEAVE
            NumPut("Ptr", hwnd, tme, 8)
            DllCall("TrackMouseEvent", "Ptr", tme)
            hdrRc := Buffer(16, 0)
            DllCall("GetClientRect", "Ptr", hwnd, "Ptr", hdrRc)
            NumPut("Int", Round(46 * (A_ScreenDPI / 96.0)), hdrRc, 12)
            DllCall("InvalidateRect", "Ptr", hwnd, "Ptr", hdrRc, "Int", 0)
        }
    } else if (uMsg == 0x02A3) { ; WM_MOUSELEAVE
        if (Theme.TabHoverMap.Get(hwnd, -1) != -1) {
            Theme.TabHoverMap[hwnd] := -1
            hdrRc := Buffer(16, 0)
            DllCall("GetClientRect", "Ptr", hwnd, "Ptr", hdrRc)
            NumPut("Int", Round(46 * (A_ScreenDPI / 96.0)), hdrRc, 12)
            DllCall("InvalidateRect", "Ptr", hwnd, "Ptr", hdrRc, "Int", 0)
        }
    }

    if (uMsg == 0x000F) { ; WM_PAINT
        ps := Buffer(72, 0)
        hdc := DllCall("BeginPaint", "Ptr", hwnd, "Ptr", ps, "Ptr")
        try {
            if (hdc) {
                rcOff := A_PtrSize + 4
                pL := Max(0, NumGet(ps, rcOff, "Int"))
                pT := Max(0, NumGet(ps, rcOff + 4, "Int"))
                pR := NumGet(ps, rcOff + 8, "Int")
                pB := NumGet(ps, rcOff + 12, "Int")
                _PaintTabToDC(hwnd, hdc, pL, pT, pR, pB)
            }
            return 0
        } finally {
            DllCall("EndPaint", "Ptr", hwnd, "Ptr", ps)
        }
    }

    prevSel := -1
    if (uMsg == 0x0201 || uMsg == 0x130C || uMsg == 0x1330 || (uMsg == 0x0100 && (wParam == 0x25 || wParam == 0x27))) {
        prevSel := DllCall("comctl32\DefSubclassProc", "Ptr", hwnd, "UInt", 0x130B, "Ptr", 0, "Ptr", 0, "Ptr") ; TCM_GETCURSEL
    }

    ; Top-level WM_SETREDRAW from AHK's Tab2 SelectTab is neutralized by ParentDialogSubclassProc so WS_VISIBLE never drops.
    res := DllCall("comctl32\DefSubclassProc", "Ptr", hwnd, "UInt", uMsg, "Ptr", wParam, "Ptr", lParam, "Ptr")

    if (prevSel >= 0) {
        newSel := DllCall("comctl32\DefSubclassProc", "Ptr", hwnd, "UInt", 0x130B, "Ptr", 0, "Ptr", 0, "Ptr")
        if (newSel != prevSel) {
            if (DllCall("GetWindow", "Ptr", hwnd, "UInt", 2, "Ptr") != 0) ; only adjust if not already at HWND_BOTTOM
                DllCall("SetWindowPos", "Ptr", hwnd, "Ptr", 1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x001B) ; HWND_BOTTOM | SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_NOREDRAW
            ; Invalidate ONLY the tab control (non-erasing); sibling controls already received SW_HIDE/SW_SHOW invalidations.
            DllCall("InvalidateRect", "Ptr", hwnd, "Ptr", 0, "Int", 0)
        }
    }
    return res
}

_FillParentDialogBackground(hwnd, hdc) {
    Critical("On")
    guiObj := Theme.OpenWindows.Has(hwnd) ? Theme.OpenWindows[hwnd] : ""
    isDark := (IsObject(guiObj) && guiObj.HasOwnProp("_isDark")) ? guiObj._isDark : Theme.IsDarkMode()
    useSurface := false
    dcHwnd := DllCall("user32\WindowFromDC", "Ptr", hdc, "Ptr")
    if (dcHwnd && dcHwnd != hwnd) {
        cObj := GuiCtrlFromHwnd(dcHwnd)
        if (IsObject(cObj) && ((cObj.HasOwnProp("_inTab") && cObj._inTab) || (cObj.HasOwnProp("_themeRole") && (cObj._themeRole = "tabText" || cObj._themeRole = "tabMuted" || cObj._themeRole = "tabWarning"))))
            useSurface := true
    }
    ; Refinement #3: When WindowFromDC(hdc) == 0 (uxtheme buffered memory DC), fall back cleanly to themed dialog background fill.
    bgBgr := isDark ? (useSurface ? UIConstants.DARK_SURFACE_BGR : UIConstants.DARK_BG_BGR) : (useSurface ? UIConstants.LIGHT_SURFACE_BGR : UIConstants.LIGHT_BG_BGR)
    rc := Buffer(16, 0)
    if (DllCall("GetClipBox", "Ptr", hdc, "Ptr", rc, "Int") <= 1)
        DllCall("GetClientRect", "Ptr", hwnd, "Ptr", rc)
    hBr := DllCall("CreateSolidBrush", "UInt", bgBgr, "Ptr")
    if (hBr) {
        try DllCall("FillRect", "Ptr", hdc, "Ptr", rc, "Ptr", hBr)
        finally DllCall("DeleteObject", "Ptr", hBr)
    }
    return 1
}

ParentDialogSubclassProc(hwnd, uMsg, wParam, lParam, uIdSubclass, dwRefData) {
    if (uMsg == 0x0082) { ; WM_NCDESTROY
        Theme._DetachSubclass(hwnd, "parentSubclassPtr", uIdSubclass)
        return DllCall("comctl32\DefSubclassProc", "Ptr", hwnd, "UInt", uMsg, "Ptr", wParam, "Ptr", lParam, "Ptr")
    }
    if (uMsg == 0x000B) { ; WM_SETREDRAW
        ; On visible top-level windows under DWM, DefWindowProc(WM_SETREDRAW, FALSE) clears WS_VISIBLE (causing a full-window blink/WM_NCPAINT).
        ; Swallowing it on already-visible themed dialogs keeps WS_VISIBLE=1 continuously through AHK Tab2's SelectTab().
        if (DllCall("user32\IsWindowVisible", "Ptr", hwnd, "Int"))
            return 0
    }
    if ((uMsg == 0x0014 || uMsg == 0x0318) && wParam) ; WM_ERASEBKGND / WM_PRINTCLIENT
        return _FillParentDialogBackground(hwnd, wParam)
    return DllCall("comctl32\DefSubclassProc", "Ptr", hwnd, "UInt", uMsg, "Ptr", wParam, "Ptr", lParam, "Ptr")
}

StaticFluentSubclassProc(hwnd, uMsg, wParam, lParam, uIdSubclass, dwRefData) {
    if (uMsg == 0x0082) { ; WM_NCDESTROY
        Theme._DetachSubclass(hwnd, "staticSubclassPtr", uIdSubclass)
        return DllCall("comctl32\DefSubclassProc", "Ptr", hwnd, "UInt", uMsg, "Ptr", wParam, "Ptr", lParam, "Ptr")
    }
    if (uMsg == 0x000F && !DllCall("IsWindowEnabled", "Ptr", hwnd)) {
        Critical("On")
        ps := Buffer(72, 0)
        hdc := DllCall("BeginPaint", "Ptr", hwnd, "Ptr", ps, "Ptr")
        hBrBg := 0
        oldFont := 0
        try {
            if (!hdc)
                return 0
            rc := Buffer(16, 0)
            DllCall("GetClientRect", "Ptr", hwnd, "Ptr", rc)
            ctrl := GuiCtrlFromHwnd(hwnd)
            parentDark := (IsObject(ctrl) && IsObject(ctrl.Gui) && ctrl.Gui.HasOwnProp("_isDark")) ? ctrl.Gui._isDark : Theme.IsDarkMode()
            role := (IsObject(ctrl) && ctrl.HasOwnProp("_themeRole")) ? ctrl._themeRole : ""
            inTab := (role = "tabText" || role = "tabMuted" || role = "tabWarning")
            bgBgr := parentDark ? (inTab ? UIConstants.DARK_SURFACE_BGR : UIConstants.DARK_BG_BGR) : (inTab ? UIConstants.LIGHT_SURFACE_BGR : UIConstants.LIGHT_BG_BGR)
            hBrBg := DllCall("CreateSolidBrush", "UInt", bgBgr, "Ptr")
            if (hBrBg)
                DllCall("FillRect", "Ptr", hdc, "Ptr", rc, "Ptr", hBrBg)
            txt := IsObject(ctrl) ? ctrl.Text : ""
            style := DllCall("GetWindowLong", "Ptr", hwnd, "Int", -16, "Int")
            dtFlags := ((style & 0x0200) ? 0x0024 : 0x0010) | ((style & 0x01) ? 0x01 : ((style & 0x02) ? 0x02 : 0x00))
            if (style & 0x0080)
                dtFlags |= 0x0800
            hFont := DllCall("user32\SendMessageW", "Ptr", hwnd, "UInt", 0x0031, "Ptr", 0, "Ptr", 0, "Ptr")
            oldFont := hFont ? DllCall("SelectObject", "Ptr", hdc, "Ptr", hFont, "Ptr") : 0
            DllCall("SetBkMode", "Ptr", hdc, "Int", 1)
            DllCall("SetTextColor", "Ptr", hdc, "UInt", parentDark ? UIConstants.DARK_TEXT_DISABLED_BGR : UIConstants.LIGHT_TEXT_DISABLED_BGR)
            DllCall("DrawTextW", "Ptr", hdc, "WStr", txt, "Int", -1, "Ptr", rc, "UInt", dtFlags)
            return 0
        } finally {
            if (hdc && oldFont)
                DllCall("SelectObject", "Ptr", hdc, "Ptr", oldFont, "Ptr")
            if (hBrBg)
                DllCall("DeleteObject", "Ptr", hBrBg)
            DllCall("EndPaint", "Ptr", hwnd, "Ptr", ps)
        }
    }
    res := DllCall("comctl32\DefSubclassProc", "Ptr", hwnd, "UInt", uMsg, "Ptr", wParam, "Ptr", lParam, "Ptr")
    if (uMsg == 0x000A) ; WM_ENABLE
        DllCall("InvalidateRect", "Ptr", hwnd, "Ptr", 0, "Int", 1)
    return res
}

_PaintGroupBoxToDC(hwnd, hdc) {
    Critical("On")
    hBrBg := 0
    pGraphics := 0
    pPen := 0
    pPath := 0
    oldFont := 0
    try {
        if (!hdc)
            return 0
        rc := Buffer(16, 0)
        DllCall("GetClientRect", "Ptr", hwnd, "Ptr", rc)
        w := NumGet(rc, 8, "Int"), h := NumGet(rc, 12, "Int")
        if (w <= 2 || h <= 2)
            return 0
        ctrl := GuiCtrlFromHwnd(hwnd)
        parentDark := (IsObject(ctrl) && IsObject(ctrl.Gui) && ctrl.Gui.HasOwnProp("_isDark")) ? ctrl.Gui._isDark : Theme.IsDarkMode()
        inTab := (IsObject(ctrl) && ctrl.HasOwnProp("_inTab") && ctrl._inTab)
        bgBgr := parentDark ? (inTab ? UIConstants.DARK_SURFACE_BGR : UIConstants.DARK_BG_BGR) : (inTab ? UIConstants.LIGHT_SURFACE_BGR : UIConstants.LIGHT_BG_BGR)
        strokeArgb := parentDark ? 0xFF3D3D3D : 0xFFD4D4D4
        txtBgr := parentDark ? UIConstants.DARK_TEXT_MUTED_BGR : UIConstants.LIGHT_TEXT_MUTED_BGR

        ; Parent dialogs use WS_CLIPCHILDREN and exclude GroupBox rects from parent background fills.
        ; Because GroupBox sits below all leaf siblings in Z-order with WS_CLIPSIBLINGS, filling the
        ; GroupBox client rect paints only the open background around child controls (zero overpaint).
        hBrBg := DllCall("CreateSolidBrush", "UInt", bgBgr, "Ptr")
        if (hBrBg)
            DllCall("FillRect", "Ptr", hdc, "Ptr", rc, "Ptr", hBrBg)

        txt := IsObject(ctrl) ? StrReplace(ctrl.Text, "&&", "&") : ""
        hFont := Theme.GetFont(hwnd, 600)
        oldFont := hFont ? DllCall("SelectObject", "Ptr", hdc, "Ptr", hFont, "Ptr") : 0
        sz := Buffer(8, 0)
        txtW := 0, txtH := 16
        if (txt != "" && DllCall("GetTextExtentPoint32W", "Ptr", hdc, "WStr", txt, "Int", StrLen(txt), "Ptr", sz)) {
            txtW := NumGet(sz, 0, "Int")
            txtH := Max(12, NumGet(sz, 4, "Int"))
        }
        topY := Round(txtH / 2.0)

        DllCall("gdiplus\GdipCreateFromHDC", "Ptr", hdc, "Ptr*", &pGraphics)
        if (pGraphics) {
            DllCall("gdiplus\GdipSetSmoothingMode", "Ptr", pGraphics, "Int", 4)
            pPath := Gdip.CreateRoundedRectPath(0.5, topY + 0.5, Max(2.0, w - 1.5), Max(2.0, h - topY - 1.5), 6.0)
            if (pPath) {
                DllCall("gdiplus\GdipCreatePen1", "UInt", strokeArgb, "Float", 1.0, "Int", 2, "Ptr*", &pPen)
                if (pPen)
                    DllCall("gdiplus\GdipDrawPath", "Ptr", pGraphics, "Ptr", pPen, "Ptr", pPath)
            }
        }

        if (txt != "") {
            lblRc := Buffer(16, 0)
            padX := 10
            NumPut("Int", padX - 4, lblRc, 0)
            NumPut("Int", 0, lblRc, 4)
            NumPut("Int", Min(w - 6, padX + txtW + 4), lblRc, 8)
            NumPut("Int", txtH + 2, lblRc, 12)
            if (hBrBg)
                DllCall("FillRect", "Ptr", hdc, "Ptr", lblRc, "Ptr", hBrBg)
            tRc := Buffer(16, 0)
            NumPut("Int", padX, tRc, 0)
            NumPut("Int", 0, tRc, 4)
            NumPut("Int", Min(w - 8, padX + txtW + 2), tRc, 8)
            NumPut("Int", txtH + 2, tRc, 12)
            DllCall("SetBkMode", "Ptr", hdc, "Int", 1)
            DllCall("SetTextColor", "Ptr", hdc, "UInt", txtBgr)
            DllCall("DrawTextW", "Ptr", hdc, "WStr", txt, "Int", -1, "Ptr", tRc, "UInt", 0x0824)
        }
        return 0
    } finally {
        if (pPen)
            DllCall("gdiplus\GdipDeletePen", "Ptr", pPen)
        if (pPath)
            DllCall("gdiplus\GdipDeletePath", "Ptr", pPath)
        if (pGraphics)
            DllCall("gdiplus\GdipDeleteGraphics", "Ptr", pGraphics)
        if (hdc && oldFont)
            DllCall("SelectObject", "Ptr", hdc, "Ptr", oldFont, "Ptr")
        if (hBrBg)
            DllCall("DeleteObject", "Ptr", hBrBg)
    }
}

GroupBoxFluentSubclassProc(hwnd, uMsg, wParam, lParam, uIdSubclass, dwRefData) {
    if (uMsg == 0x0082) { ; WM_NCDESTROY
        Theme._DetachSubclass(hwnd, "gbSubclassPtr", uIdSubclass)
        return DllCall("comctl32\DefSubclassProc", "Ptr", hwnd, "UInt", uMsg, "Ptr", wParam, "Ptr", lParam, "Ptr")
    }
    if (uMsg == 0x0014) ; WM_ERASEBKGND
        return 1
    if (uMsg == 0x000C) { ; WM_SETTEXT — update caption without classic ButtonWndProc direct paint
        res := DllCall("user32\DefWindowProcW", "Ptr", hwnd, "UInt", uMsg, "Ptr", wParam, "Ptr", lParam, "Ptr")
        if (DllCall("user32\IsWindowVisible", "Ptr", hwnd, "Int"))
            DllCall("user32\InvalidateRect", "Ptr", hwnd, "Ptr", 0, "Int", 0)
        return res
    }
    if (uMsg == 0x0318 && wParam) ; WM_PRINTCLIENT
        return _PaintGroupBoxToDC(hwnd, wParam)
    if (uMsg == 0x000F) { ; WM_PAINT
        ps := Buffer(72, 0)
        hdc := DllCall("BeginPaint", "Ptr", hwnd, "Ptr", ps, "Ptr")
        try {
            if (hdc)
                _PaintGroupBoxToDC(hwnd, hdc)
            return 0
        } finally {
            DllCall("EndPaint", "Ptr", hwnd, "Ptr", ps)
        }
    }
    return DllCall("comctl32\DefSubclassProc", "Ptr", hwnd, "UInt", uMsg, "Ptr", wParam, "Ptr", lParam, "Ptr")
}

_PaintHeaderToDC(hwnd, hdc, dwRefData, pL := 0, pT := 0, pR := 0, pB := 0) {
    Critical("On")
    hdcMem := 0, hbm := 0, obm := 0, hBrBg := 0, hPen := 0, oldPen := 0
    try {
        if (!hdc)
            return 0
        rc := Buffer(16, 0)
        DllCall("GetClientRect", "Ptr", hwnd, "Ptr", rc)
        w := NumGet(rc, 8, "Int"), h := NumGet(rc, 12, "Int")
        if (w <= 0 || h <= 0)
            return 0
        hdcMem := DllCall("CreateCompatibleDC", "Ptr", hdc, "Ptr")
        hbm := DllCall("CreateCompatibleBitmap", "Ptr", hdc, "Int", w, "Int", h, "Ptr")
        if (!hdcMem || !hbm)
            return 0
        obm := DllCall("SelectObject", "Ptr", hdcMem, "Ptr", hbm, "Ptr")

        lvCtrl := dwRefData ? GuiCtrlFromHwnd(dwRefData) : ""
        parentDark := (IsObject(lvCtrl) && IsObject(lvCtrl.Gui) && lvCtrl.Gui.HasOwnProp("_isDark")) ? lvCtrl.Gui._isDark : Theme.IsDarkMode()
        bgBgr := parentDark ? UIConstants.DARK_SURFACE_BGR : UIConstants.LIGHT_BG_BGR
        sepBgr := parentDark ? UIConstants.DARK_BORDER_BGR : UIConstants.LIGHT_BORDER_BGR
        txtBgr := parentDark ? UIConstants.DARK_TEXT_BGR : UIConstants.LIGHT_TEXT_BGR

        hBrBg := DllCall("CreateSolidBrush", "UInt", bgBgr, "Ptr")
        if (hBrBg)
            DllCall("FillRect", "Ptr", hdcMem, "Ptr", rc, "Ptr", hBrBg)
        hPen := DllCall("CreatePen", "Int", 0, "Int", 1, "UInt", sepBgr, "Ptr")
        if (hPen)
            oldPen := DllCall("SelectObject", "Ptr", hdcMem, "Ptr", hPen, "Ptr")

        cnt := DllCall("comctl32\DefSubclassProc", "Ptr", hwnd, "UInt", 0x1200, "Ptr", 0, "Ptr", 0, "Ptr") ; HDM_GETITEMCOUNT
        hFont := Theme.GetFont(hwnd, 600)
        itemRc := Buffer(16, 0)
        txtBuf := Buffer(520, 0)
        hdiSize := (A_PtrSize == 8) ? 72 : 48
        hdi := Buffer(hdiSize, 0)
        Loop cnt {
            idx := A_Index - 1
            if (!DllCall("comctl32\DefSubclassProc", "Ptr", hwnd, "UInt", 0x1207, "Ptr", idx, "Ptr", itemRc.Ptr, "Ptr")) ; HDM_GETITEMRECT
                continue
            ix := NumGet(itemRc, 0, "Int"), iy := NumGet(itemRc, 4, "Int")
            ir := NumGet(itemRc, 8, "Int"), ib := NumGet(itemRc, 12, "Int")
            DllCall("RtlZeroMemory", "Ptr", hdi.Ptr, "UPtr", hdiSize)
            NumPut("UInt", 0x0002, hdi, 0) ; HDI_TEXT
            NumPut("Ptr", txtBuf.Ptr, hdi, 8)
            NumPut("Int", 256, hdi, 8 + (2 * A_PtrSize))
            lbl := DllCall("comctl32\DefSubclassProc", "Ptr", hwnd, "UInt", 0x120B, "Ptr", idx, "Ptr", hdi.Ptr, "Ptr") ? StrGet(txtBuf.Ptr, "UTF-16") : "" ; HDM_GETITEMW
            if (lbl != "")
                DrawFluentControlText(hdcMem, lbl, ix + 6, iy, Max(1, (ir - ix) - 10), Max(1, ib - iy), hFont, txtBgr, 0x0824)
            if (hPen) {
                DllCall("MoveToEx", "Ptr", hdcMem, "Int", ir - 1, "Int", iy + 3, "Ptr", 0)
                DllCall("LineTo", "Ptr", hdcMem, "Int", ir - 1, "Int", ib - 3)
            }
        }
        if (hPen) {
            DllCall("MoveToEx", "Ptr", hdcMem, "Int", 0, "Int", h - 1, "Ptr", 0)
            DllCall("LineTo", "Ptr", hdcMem, "Int", w, "Int", h - 1)
        }
        if (pR > pL && pB > pT)
            DllCall("BitBlt", "Ptr", hdc, "Int", pL, "Int", pT, "Int", pR - pL, "Int", pB - pT, "Ptr", hdcMem, "Int", pL, "Int", pT, "UInt", 0x00CC0020)
        else
            DllCall("BitBlt", "Ptr", hdc, "Int", 0, "Int", 0, "Int", w, "Int", h, "Ptr", hdcMem, "Int", 0, "Int", 0, "UInt", 0x00CC0020)
        return 0
    } finally {
        if (hdcMem && oldPen)
            DllCall("SelectObject", "Ptr", hdcMem, "Ptr", oldPen, "Ptr")
        if (hPen)
            DllCall("DeleteObject", "Ptr", hPen)
        if (hBrBg)
            DllCall("DeleteObject", "Ptr", hBrBg)
        if (hdcMem && obm)
            DllCall("SelectObject", "Ptr", hdcMem, "Ptr", obm)
        if (hbm)
            DllCall("DeleteObject", "Ptr", hbm)
        if (hdcMem)
            DllCall("DeleteDC", "Ptr", hdcMem)
    }
}

HeaderFluentSubclassProc(hwnd, uMsg, wParam, lParam, uIdSubclass, dwRefData) {
    if (uMsg == 0x0082) { ; WM_NCDESTROY
        Theme._DetachSubclass(hwnd, "hdrSubclassPtr", uIdSubclass)
        return DllCall("comctl32\DefSubclassProc", "Ptr", hwnd, "UInt", uMsg, "Ptr", wParam, "Ptr", lParam, "Ptr")
    }
    if (uMsg == 0x0014) ; WM_ERASEBKGND
        return 1
    if (uMsg == 0x0318 && wParam) ; WM_PRINTCLIENT
        return _PaintHeaderToDC(hwnd, wParam, dwRefData)
    if (uMsg == 0x000F) { ; WM_PAINT
        ps := Buffer(72, 0)
        hdc := DllCall("BeginPaint", "Ptr", hwnd, "Ptr", ps, "Ptr")
        try {
            if (hdc) {
                rcOff := A_PtrSize + 4
                pL := Max(0, NumGet(ps, rcOff, "Int"))
                pT := Max(0, NumGet(ps, rcOff + 4, "Int"))
                pR := NumGet(ps, rcOff + 8, "Int")
                pB := NumGet(ps, rcOff + 12, "Int")
                _PaintHeaderToDC(hwnd, hdc, dwRefData, pL, pT, pR, pB)
            }
            return 0
        } finally {
            DllCall("EndPaint", "Ptr", hwnd, "Ptr", ps)
        }
    }
    return DllCall("comctl32\DefSubclassProc", "Ptr", hwnd, "UInt", uMsg, "Ptr", wParam, "Ptr", lParam, "Ptr")
}

GenerateHostUuid() {
    b := Buffer(16, 0)
    ok := false
    try {
        if (DllCall("bcrypt\BCryptGenRandom", "Ptr", 0, "Ptr", b.Ptr, "UInt", 16, "UInt", 2, "Int") == 0)
            ok := true
    } catch {
        ok := false
    }
    if (!ok) {
        Loop 16
            NumPut("UChar", Random(0, 255), b, A_Index - 1)
    }
    NumPut("UChar", (NumGet(b, 6, "UChar") & 0x0F) | 0x40, b, 6)
    NumPut("UChar", (NumGet(b, 8, "UChar") & 0x3F) | 0x80, b, 8)
    hex := ""
    Loop 16
        hex .= Format("{:02x}", NumGet(b, A_Index - 1, "UChar"))
    return SubStr(hex, 1, 8) "-" SubStr(hex, 9, 4) "-" SubStr(hex, 13, 4) "-" SubStr(hex, 17, 4) "-" SubStr(hex, 21, 12)
}

#Include "%A_LineFile%\..\SessionTimeline.ahk"
#Include "%A_LineFile%\..\DualDeckSync.ahk"

class Config {
    ConfigFile := ""
    AudioRoutingMode := 0
    ObsMuteHotkey := "None"
    ObsTransitionHotkey := "None"
    ObsRecHotkey := "^F9"
    ObsPauseHotkey := "^F10"
    ZoomMuteHotkey := "!a"
    TeamsMuteHotkey := "^+m"
    MeetMuteHotkey := "^d"
    ConferencingApp := "Zoom"
    ZoomRecHotkey := "!r"
    ZoomPauseHotkey := "!p"
    UiaMuteKeywords := ""
    UiaUnmuteKeywords := ""
    obsPassword := ""
    targetMicName := "Mic/Aux"
    SecondaryAudioSources := ""

    EnablePPT := false
    EnableMicOnly := false
    EnablePointerTransition := false
    EnableWS := false
    EnableZoom := false

    ShowIndicator := true
    ShowPillMiniBadges := true
    ShowExtraHuds := false
    ShowZoomLayerHud := false
    ShowZoomChatHud := true
    ShowZoomRecHud := true
    ShowRow2RecChatHud := false
    ShowRow3StudioSceneHud := false
    ShowFreezeHud := false
    ShowSecondaryMicHud := false
    HudVisibilityMode := "Always"
    ThemeMode := "System"
    HudColorPreset := "Standard"
    CustomLiveHex := "107C10"
    CustomMutedHex := "C42B1C"
    StandbySceneName := "BRB"
    ExitBrbSafelyMuted := true
    BrbUnmuteCountdownSec := 0
    PanicSceneName := ""
    PanicStopVCam := true
    PanicPauseRecord := true
    BreakCountdownObsTextSource := ""
    CaptureDeviceId := ""
    RunOfShowMacros := ""
    ObsWsHost := "127.0.0.1"
    ObsWsPort := 4455
    EnableLanSelfUpdate := false
    KioskPin := ""
    ShowText := false
    MonoIcon := false
    CornerStyle := "rounded"
    SleekCorners := false
    AggressivePulse := false
    EnableAudioCue := false
    EnableMuteToast := false
    EnableVoiceWhileMutedAlert := true
    EnableCoreAudioFallback := true
    EnableOsMuteDriftWatchdog := true
    OsMicAlertMode := "Always"
    EnableForgottenRecordWatchdog := true
    AutoRecordOnStreamDrop := true
    ConfirmBeforeStopRecording := true
    ConfirmBeforeLiveCut := true
    AutoMuteOnLock := true
    AutoMuteOnMeetingEnd := false
    AutoMuteOnFirstObsConnect := false
    EnableLowDiskWatchdog := true
    EnableDeadMicWatchdog := true
    DeadMicThresholdSec := 35
    DeadMicFloorDbfs := -65
    EnableAudioClippingAlert := true
    AudioClippingThreshold := 0.98
    AudioClippingDurationMs := 2000
    AudioClippingCooldownMs := 30000
    EnableRecPausedReminder := true
    RecPausedReminderSec := 20
    EnableNotRecordingReminder := false
    NotRecordingReminderSec := 60
    EnableAlertNotifications := true
    FreezeMonitorEnabled := true
    FreezeMonitorMode := "Auto"
    FreezeCameraThresholdSec := 6
    FreezeSlidesThresholdMs := 2500
    FreezeStaticAllowedSources := ""
    ShowVoiceMeter := true
    ShowRecTimer := true
    ShowStreamHud := false
    EnableHudClickActions := true
    EnableMagneticSnap := true
    HudClickThrough := false
    HudAutoDodge := false
    ExcludeFromCapture := true
    ExcludeSecondaryFromCapture := true
    OpacityLevel := 220
    IndicatorScale := 1.0
    FirstRun := true
    IsMuted := false

    CatchArrows := true
    CatchPg := true
    CatchSpace := true
    CatchEnter := true
    CatchTab := true
    CatchEsc := true
    EnablePushToMute := false
    EnablePushToTalk := false

    PptHotkey := "^F12"
    WsHotkey := "!F12"
    ZoomHotkey := "^!F12"
    IndHotkey := "^+F12"
    ExitHotkey := "!+F12"
    SuspendHotkey := "^!+F12"
    RemoteInfoHotkey := "None"
    ResetSceneHotkey := ""
    FreezeFilterHotkey := ""
    MarkChapterHotkey := ""
    AutoMarkFaultChapters := true
    ChatSingleTapAction := "FocusConfApp"
    ChatDoubleTapAction := "Off"
    ChatLongPressAction := "Off"
    ChatVeryLongPressAction := "Off"
    ZoomRecSingleTapAction := "FocusConfApp"
    ZoomRecDoubleTapAction := "Off"
    ZoomRecLongPressAction := "Off"
    ZoomRecVeryLongPressAction := "Off"
    VCamSingleTapAction := "ToggleVCam"
    VCamDoubleTapAction := "Off"
    VCamLongPressAction := "Off"
    VCamVeryLongPressAction := "Off"
    StudioSingleTapAction := "Off"
    StudioDoubleTapAction := "Off"
    StudioLongPressAction := "ToggleStudioMode"
    StudioVeryLongPressAction := "Off"
    FreezeSingleTapAction := "Off"
    FreezeDoubleTapAction := "Off"
    FreezeLongPressAction := "ToggleFreezeFilter"
    FreezeVeryLongPressAction := "Off"
    StreamSingleTapAction := "ToggleStreamPopover"
    StreamDoubleTapAction := "Off"
    StreamLongPressAction := "Off"
    StreamVeryLongPressAction := "Off"
    BitrateSingleTapAction := "ToggleStreamPopover"
    BitrateDoubleTapAction := "Off"
    BitrateLongPressAction := "Off"
    BitrateVeryLongPressAction := "Off"
    SceneResetDelayMs := 150
    GestureConfigVersion := 0
    MicSingleTapAction := "ToggleMute"
    MicDoubleTapAction := "Off"
    MicLongPressAction := "Off"
    MicVeryLongPressAction := "Off"
    RecSingleTapAction := "Off"
    RecDoubleTapAction := "Off"
    RecLongPressAction := "PauseResumeRec"
    RecVeryLongPressAction := "StopRec"
    SceneSingleTapAction := "Off"
    SceneDoubleTapAction := "Off"
    SceneLongPressAction := "TransitionScene"
    SceneVeryLongPressAction := "ResetActiveScene"
    EnableRemoteConnections := true
    IncludeVirtualAdapters := false
    HwMuteHotkey := "b"
    HwTransitionHotkey := "None"

    RemoteNetworkMode := "LAN"
    InternetPairingCode := ""
    RelayBaseUrl := "https://ntfy.sh"
    QuickNudgePresets := "2 min left|Wrap up|Check Mic|Q&A"
    EnableRelayEncryption := true
    AllowLegacyPlaintextRelay := false
    SessionPairingCode := ""
    HostUuid := ""
    BridgePort := 4456
    DualDeckMode := "Off"
    DualDeckLinked := true
    DualDeckLabelA := "Deck A"
    DualDeckLabelB := "Deck B"
    DualDeckWindowA := ""
    DualDeckWindowB := ""
    DualDeckCatchBlackout := false
    DualDeckAllowFocusSwap := false
    DualDeckToggleHotkey := ""
    ActiveProfile := "Default"
    EnableAutoProfileSwitch := false
    AutoProfileRules := ""
    StartWithWindows := false
    AutoCheckUpdates := true
    UpdateChannel := "Stable"
    LastUpdateCheckEpoch := 0
    SkippedUpdateVersion := ""

    savedX := "Default"
    savedY := "Default"
    savedSecondaryX := "Default"
    savedSecondaryY := "Default"
    _lastBackupTick := 0
    _deferredWrites := Map()
    _deferredWriteTimerFn := ""

    __New(filePath := "") {
        this.ConfigFile := (filePath != "") ? filePath : ConfigStore.ResolveDataDir(A_ScriptDir) "\MicOverlay_Config.ini"
        ConfigStore.EnsureParentDir(this.ConfigFile)
        this.Load()
    }

    IsValidConfigFile(filePath := "") {
        p := (filePath != "") ? filePath : this.ConfigFile
        return ConfigStore.IsValidIniFile(p, "Settings")
    }

    BackupToFile(force := true) {
        if (this.ConfigFile = "")
            return false
        now := A_TickCount
        if (!force && this._lastBackupTick != 0 && (now - this._lastBackupTick) < 30000)
            return false
        if (ConfigStore.BackupIniFile(this.ConfigFile, "Settings")) {
            this._lastBackupTick := now
            return true
        }
        return false
    }

    Read(section, key, defaultVal := "") {
        k := section "`n" key
        if (this._deferredWrites.Has(k))
            raw := String(this._deferredWrites[k].val)
        else
            raw := IniRead(this.ConfigFile, section, key, defaultVal)
        if (ConfigStore.IsSecretKey(section, key))
            return ConfigStore.UnprotectSecret(raw, section "." key)
        return raw
    }

    Write(section, key, val) {
        k := section "`n" key
        if (this._deferredWrites.Has(k))
            this._deferredWrites.Delete(k)
        ConfigStore.EnsureParentDir(this.ConfigFile)
        writeVal := ConfigStore.IsSecretKey(section, key) ? ConfigStore.ProtectSecret(val) : val
        IniWrite(writeVal, this.ConfigFile, section, key)
        this.BackupToFile(false)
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
        ConfigStore.EnsureParentDir(this.ConfigFile)
        IniWrite(value ? 1 : 0, this.ConfigFile, section, key)
        this.BackupToFile(false)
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
        ConfigStore.EnsureParentDir(this.ConfigFile)
        written := 0
        for _, entry in pending {
            try {
                wVal := ConfigStore.IsSecretKey(entry.sec, entry.key) ? ConfigStore.ProtectSecret(entry.val) : entry.val
                IniWrite(wVal, this.ConfigFile, entry.sec, entry.key)
                written += 1
            }
        }
        if (written > 0)
            try this.BackupToFile(false)
        return written
    }

    Load() {
        ConfigStore.RecoverIniFromBackup(this.ConfigFile, "Settings")
        ConfigStore.MigrateIniSchema(this.ConfigFile, "Settings")
        this.AudioRoutingMode := this.ReadInt("Settings", "AudioRoutingMode", 0)
        if (this.AudioRoutingMode < 0 || this.AudioRoutingMode > 3)
            this.AudioRoutingMode := 0
        this.ObsMuteHotkey := this.Read("Settings", "ObsHotkey", "None")
        this.ObsTransitionHotkey := Trim(this.Read("Settings", "ObsTransitionHotkey", ""))
        if (this.ObsTransitionHotkey = "") {
            this.ObsTransitionHotkey := "None"
            this.Write("Settings", "ObsTransitionHotkey", this.ObsTransitionHotkey)
        }
        this.ObsRecHotkey := this.Read("Settings", "ObsRecHotkey", "")
        if (this.ObsRecHotkey = "") {
            this.ObsRecHotkey := "^F9"
            this.Write("Settings", "ObsRecHotkey", this.ObsRecHotkey)
        }
        this.ObsPauseHotkey := this.Read("Settings", "ObsPauseHotkey", "")
        if (this.ObsPauseHotkey = "") {
            this.ObsPauseHotkey := "^F10"
            this.Write("Settings", "ObsPauseHotkey", this.ObsPauseHotkey)
        }
        this.ZoomMuteHotkey := this.Read("Settings", "ZoomMuteHotkey", "!a")
        this.TeamsMuteHotkey := this.Read("Settings", "TeamsMuteHotkey", "^+m")
        this.MeetMuteHotkey := this.Read("Settings", "MeetMuteHotkey", "^d")
        this.ConferencingApp := NormalizeConferencingApp(this.Read("Settings", "ConferencingApp", "Zoom"))
        this.UiaMuteKeywords := Trim(this.Read("Settings", "UiaMuteKeywords", ""))
        this.UiaUnmuteKeywords := Trim(this.Read("Settings", "UiaUnmuteKeywords", ""))
        this.ZoomRecHotkey := this.Read("Settings", "ZoomRecHotkey", "")
        if (this.ZoomRecHotkey = "") {
            this.ZoomRecHotkey := "!r"
            this.Write("Settings", "ZoomRecHotkey", this.ZoomRecHotkey)
        }
        this.ZoomPauseHotkey := this.Read("Settings", "ZoomPauseHotkey", "")
        if (this.ZoomPauseHotkey = "") {
            this.ZoomPauseHotkey := "!p"
            this.Write("Settings", "ZoomPauseHotkey", this.ZoomPauseHotkey)
        }
        this.obsPassword := this.Read("Settings", "ObsPassword", "")
        this.targetMicName := Trim(this.Read("Settings", "TargetMicName", "Mic/Aux"))
        if (this.targetMicName = "")
            this.targetMicName := "Mic/Aux"
        this.SecondaryAudioSources := Trim(this.Read("Settings", "SecondaryAudioSources", ""))
        rawBrb := Trim(this.Read("Settings", "StandbySceneName", "BRB"))
        this.StandbySceneName := (rawBrb != "") ? rawBrb : "BRB"

        this.EnablePPT := this.ReadBool("Settings", "EnablePPT")
        this.EnableMicOnly := this.ReadBool("Settings", "EnableMicOnly")
        rawPtrTrans := Trim(this.Read("Settings", "EnablePointerTransition", ""))
        if (rawPtrTrans = "") {
            this.EnablePointerTransition := false
            this.WriteBool("Settings", "EnablePointerTransition", false)
        } else {
            this.EnablePointerTransition := this.ReadBool("Settings", "EnablePointerTransition", false)
        }
        if (this.EnablePPT && this.EnableMicOnly) {
            this.EnableMicOnly := false
            this.WriteBool("Settings", "EnableMicOnly", false)
        }
        this.EnableWS := this.ReadBool("Settings", "EnableWS")
        this.EnableZoom := this.ReadBool("Settings", "EnableZoom")

        ; OBS WebSocket and Conferencing (Zoom/Teams) tracking may now run simultaneously.

        this.ShowIndicator := this.ReadBool("Settings", "ShowIndicator", true)
        this.ShowPillMiniBadges := this.ReadBool("Settings", "ShowPillMiniBadges", true)
        this.ShowExtraHuds := this.ReadBool("Settings", "ShowExtraHuds", false)
        this.ShowZoomLayerHud := this.ReadBool("Settings", "ShowZoomLayerHud", false)
        this.ShowZoomChatHud := this.ReadBool("Settings", "ShowZoomChatHud", true)
        this.ShowZoomRecHud := this.ReadBool("Settings", "ShowZoomRecHud", true)
        this.ShowRow2RecChatHud := this.ReadBool("Settings", "ShowRow2RecChatHud", false)
        this.ShowRow3StudioSceneHud := this.ReadBool("Settings", "ShowRow3StudioSceneHud", false)
        this.ShowFreezeHud := this.ReadBool("Settings", "ShowFreezeHud", false)
        this.ShowSecondaryMicHud := this.ReadBool("Settings", "ShowSecondaryMicHud", false)
        this.HudVisibilityMode := NormalizeHudVisibilityMode(this.Read("Settings", "HudVisibilityMode", "Always"))
        rawTheme := StrLower(Trim(this.Read("Settings", "ThemeMode", "System")))
        this.ThemeMode := (rawTheme = "dark") ? "Dark" : ((rawTheme = "light") ? "Light" : "System")
        Theme.SetMode(this.ThemeMode)
        this.HudColorPreset := NormalizeHudColorPreset(this.Read("Settings", "HudColorPreset", "Standard"))
        this.CustomLiveHex := NormalizeColorHex(this.Read("Settings", "CustomLiveHex", "107C10"), "107C10")
        this.CustomMutedHex := NormalizeColorHex(this.Read("Settings", "CustomMutedHex", "C42B1C"), "C42B1C")
        this.ShowText := this.ReadBool("Settings", "ShowText")
        this.MonoIcon := this.ReadBool("Settings", "MonoIcon")
        rawCorner := Trim(this.Read("Settings", "CornerStyle", ""))
        legacySleek := this.ReadBool("Settings", "SleekCorners", 0)
        this.CornerStyle := NormalizeCornerStyle(rawCorner, legacySleek)
        this.SleekCorners := (this.CornerStyle = "pill")
        this._cornerStyleExplicit := true
        this.AggressivePulse := this.ReadBool("Settings", "AggressivePulse")
        this.EnableAudioCue := this.ReadBool("Settings", "EnableAudioCue", false)
        this.EnableMuteToast := this.ReadBool("Settings", "EnableMuteToast", false)
        this.EnableVoiceWhileMutedAlert := this.ReadBool("Settings", "EnableVoiceWhileMutedAlert", true)
        this.EnableCoreAudioFallback := this.ReadBool("Settings", "EnableCoreAudioFallback", true)
        this.EnableOsMuteDriftWatchdog := this.ReadBool("Settings", "EnableOsMuteDriftWatchdog", true)
        rawOsMode := StrLower(Trim(this.Read("Settings", "OsMicAlertMode", "Always")))
        this.OsMicAlertMode := (rawOsMode = "liveonly" || rawOsMode = "live_only" || rawOsMode = "live only") ? "LiveOnly" : "Always"
        this.EnableForgottenRecordWatchdog := this.ReadBool("Settings", "EnableForgottenRecordWatchdog", true)
        this.AutoRecordOnStreamDrop := this.ReadBool("Settings", "AutoRecordOnStreamDrop", true)
        this.ConfirmBeforeStopRecording := this.ReadBool("Settings", "ConfirmBeforeStopRecording", true)
        this.ExitBrbSafelyMuted := this.ReadBool("Settings", "ExitBrbSafelyMuted", true)
        this.BrbUnmuteCountdownSec := Max(0, Min(15, this.ReadInt("Settings", "BrbUnmuteCountdownSec", 0)))
        this.PanicSceneName := Trim(this.Read("Settings", "PanicSceneName", ""))
        this.PanicStopVCam := this.ReadBool("Settings", "PanicStopVCam", true)
        this.PanicPauseRecord := this.ReadBool("Settings", "PanicPauseRecord", true)
        this.BreakCountdownObsTextSource := Trim(this.Read("Settings", "BreakCountdownObsTextSource", ""))
        this.CaptureDeviceId := Trim(this.Read("Settings", "CaptureDeviceId", ""))
        this.RunOfShowMacros := Trim(this.Read("Settings", "RunOfShowMacros", ""))
        rawHost := Trim(this.Read("Settings", "ObsWsHost", "127.0.0.1"))
        this.ObsWsHost := (rawHost != "") ? rawHost : "127.0.0.1"
        this.ObsWsPort := Max(1, Min(65535, this.ReadInt("Settings", "ObsWsPort", 4455)))
        this.EnableLanSelfUpdate := this.ReadBool("Settings", "EnableLanSelfUpdate", false)
        this.KioskPin := Trim(this.Read("Settings", "KioskPin", ""))
        this.AutoMuteOnLock := this.ReadBool("Settings", "AutoMuteOnLock", true)
        this.AutoMuteOnMeetingEnd := this.ReadBool("Settings", "AutoMuteOnMeetingEnd", false)
        this.AutoMuteOnFirstObsConnect := this.ReadBool("Settings", "AutoMuteOnFirstObsConnect", false)
        this.EnableLowDiskWatchdog := this.ReadBool("Settings", "EnableLowDiskWatchdog", true)
        this.EnableDeadMicWatchdog := this.ReadBool("Settings", "EnableDeadMicWatchdog", true)
        this.DeadMicThresholdSec := Max(15, Min(120, this.ReadInt("Settings", "DeadMicThresholdSec", 35)))
        this.DeadMicFloorDbfs := Max(-80, Min(-40, this.ReadInt("Settings", "DeadMicFloorDbfs", -65)))
        this.EnableAudioClippingAlert := this.ReadBool("Settings", "EnableAudioClippingAlert", true)
        this.AudioClippingThreshold := Max(0.80, Min(1.00, this.ReadFloat("Settings", "AudioClippingThreshold", 0.98)))
        this.AudioClippingDurationMs := Max(500, Min(10000, this.ReadInt("Settings", "AudioClippingDurationMs", 2000)))
        this.AudioClippingCooldownMs := Max(5000, Min(120000, this.ReadInt("Settings", "AudioClippingCooldownMs", 30000)))
        this.EnableRecPausedReminder := this.ReadBool("Settings", "EnableRecPausedReminder", true)
        this.RecPausedReminderSec := Max(5, Min(300, this.ReadInt("Settings", "RecPausedReminderSec", 20)))
        this.EnableNotRecordingReminder := this.ReadBool("Settings", "EnableNotRecordingReminder", false)
        this.NotRecordingReminderSec := Max(15, Min(600, this.ReadInt("Settings", "NotRecordingReminderSec", 60)))
        this.EnableAlertNotifications := this.ReadBool("Settings", "EnableAlertNotifications", true)
        this.ShowVoiceMeter := this.ReadBool("Settings", "ShowVoiceMeter", true)
        this.ShowRecTimer := this.ReadBool("Settings", "ShowRecTimer", true)
        this.ShowStreamHud := this.ReadBool("Settings", "ShowStreamHud", false)
        this.EnableHudClickActions := this.ReadBool("Settings", "EnableHudClickActions", true)
        this.EnableMagneticSnap := this.ReadBool("Settings", "EnableMagneticSnap", true)
        this.HudClickThrough := this.ReadBool("Settings", "HudClickThrough", false)
        this.HudAutoDodge := this.ReadBool("Settings", "HudAutoDodge", false)
        this.ExcludeFromCapture := this.ReadBool("Settings", "ExcludeFromCapture", true)
        this.ExcludeSecondaryFromCapture := this.ReadBool("Settings", "ExcludeSecondaryFromCapture", true)
        this.OpacityLevel := this.ReadInt("Settings", "OpacityLevel", UIConstants.OPACITY_FROSTED)
        if (this.OpacityLevel < 1 || this.OpacityLevel > 255)
            this.OpacityLevel := UIConstants.OPACITY_FROSTED
        this.IndicatorScale := this.ReadFloat("Settings", "IndicatorScale", 1.0)
        if (this.IndicatorScale <= 0.0 || this.IndicatorScale > 10.0)
            this.IndicatorScale := 1.0
        this.FirstRun := this.ReadBool("Settings", "FirstRun", true)
        this.IsMuted := this.ReadBool("Settings", "IsMuted", false)

        this.CatchArrows := this.ReadBool("Pointer", "CatchArrows", true)
        this.CatchPg := this.ReadBool("Pointer", "CatchPg", true)
        this.CatchSpace := this.ReadBool("Pointer", "CatchSpace", true)
        this.CatchEnter := this.ReadBool("Pointer", "CatchEnter", true)
        this.CatchTab := this.ReadBool("Pointer", "CatchTab", true)
        this.CatchEsc := this.ReadBool("Pointer", "CatchEsc", true)
        this.EnablePushToMute := this.ReadBool("Pointer", "EnablePushToMute", false)
        this.EnablePushToTalk := this.ReadBool("Pointer", "EnablePushToTalk", false)
        if (this.EnablePushToTalk && this.EnablePushToMute) {
            this.EnablePushToMute := false
            this.WriteBool("Pointer", "EnablePushToMute", false)
        }

        this.PptHotkey := this.Read("Settings", "PptHotkey", "^F12")
        this.WsHotkey := this.Read("Settings", "WsHotkey", "!F12")
        this.ZoomHotkey := this.Read("Settings", "ZoomHotkey", "^!F12")
        this.IndHotkey := this.Read("Settings", "IndHotkey", "^+F12")
        this.ExitHotkey := this.Read("Settings", "ExitHotkey", "!+F12")
        this.RemoteInfoHotkey := this.Read("Settings", "RemoteInfoHotkey", "None")
        this.ResetSceneHotkey := Trim(this.Read("Settings", "ResetSceneHotkey", ""))
        if (StrLower(this.ResetSceneHotkey) = "none")
            this.ResetSceneHotkey := ""
        this.FreezeFilterHotkey := Trim(this.Read("Settings", "FreezeFilterHotkey", ""))
        if (StrLower(this.FreezeFilterHotkey) = "none")
            this.FreezeFilterHotkey := ""
        this.MarkChapterHotkey := Trim(this.Read("Settings", "MarkChapterHotkey", ""))
        if (StrLower(this.MarkChapterHotkey) = "none")
            this.MarkChapterHotkey := ""
        this.AutoMarkFaultChapters := this.ReadBool("Settings", "AutoMarkFaultChapters", true)
        this.EnableRemoteConnections := this.ReadBool("Settings", "EnableRemoteConnections", true)
        this.IncludeVirtualAdapters := this.ReadBool("Settings", "IncludeVirtualAdapters", false)
        this.SuspendHotkey := this.Read("Settings", "SuspendHotkey", "^!+F12")
        this.HwMuteHotkey := this.Read("Settings", "HwMuteHotkey", "b")
        this.HwTransitionHotkey := Trim(this.Read("Settings", "HwTransitionHotkey", ""))
        if (this.HwTransitionHotkey = "") {
            this.HwTransitionHotkey := "None"
            this.Write("Settings", "HwTransitionHotkey", this.HwTransitionHotkey)
        }

        rawNetMode := StrLower(Trim(this.Read("Settings", "RemoteNetworkMode", "LAN")))
        this.RemoteNetworkMode := (rawNetMode = "internet") ? "Internet" : "LAN"
        rawRelayUrl := Trim(this.Read("Settings", "RelayBaseUrl", "https://ntfy.sh"))
        this.QuickNudgePresets := this.Read("Settings", "QuickNudgePresets", "2 min left|Wrap up|Check Mic|Q&A")
        this.RelayBaseUrl := IsSet(NormalizeRelayBaseUrl) ? NormalizeRelayBaseUrl(rawRelayUrl) : (rawRelayUrl != "" ? RTrim(rawRelayUrl, "/") : "https://ntfy.sh")
        this.EnableRelayEncryption := this.ReadBool("Settings", "EnableRelayEncryption", true)
        this.AllowLegacyPlaintextRelay := this.ReadBool("Settings", "AllowLegacyPlaintextRelay", false)
        this.InternetPairingCode := Trim(this.Read("Settings", "InternetPairingCode", ""))
        if (this.InternetPairingCode = "") {
            this.InternetPairingCode := GenerateInternetPairingCode()
            this.Write("Settings", "InternetPairingCode", this.InternetPairingCode)
        }
        this.BridgePort := this.ReadInt("Settings", "BridgePort", 4456)
        if (this.BridgePort < 1 || this.BridgePort > 65535)
            this.BridgePort := 4456
        this.DualDeckMode := IsSet(DualDeckSync) ? DualDeckSync.NormalizeMode(this.Read("DualDeck", "DualDeckMode", "Off")) : Trim(this.Read("DualDeck", "DualDeckMode", "Off"))
        if (this.DualDeckMode = "")
            this.DualDeckMode := "Off"
        this.DualDeckLinked := this.ReadBool("DualDeck", "DualDeckLinked", true)
        lblA := Trim(this.Read("DualDeck", "DualDeckLabelA", "Deck A"))
        lblB := Trim(this.Read("DualDeck", "DualDeckLabelB", "Deck B"))
        this.DualDeckLabelA := (lblA != "") ? SubStr(lblA, 1, 24) : "Deck A"
        this.DualDeckLabelB := (lblB != "") ? SubStr(lblB, 1, 24) : "Deck B"
        this.DualDeckWindowA := Trim(this.Read("DualDeck", "DualDeckWindowA", ""))
        this.DualDeckWindowB := Trim(this.Read("DualDeck", "DualDeckWindowB", ""))
        this.DualDeckCatchBlackout := this.ReadBool("DualDeck", "DualDeckCatchBlackout", false)
        this.DualDeckAllowFocusSwap := this.ReadBool("DualDeck", "DualDeckAllowFocusSwap", false)
        ddHk := Trim(this.Read("DualDeck", "DualDeckToggleHotkey", ""))
        this.DualDeckToggleHotkey := (StrLower(ddHk) = "none") ? "" : ddHk
        this.SessionPairingCode := Trim(this.Read("Settings", "SessionPairingCode", ""))
        if (this.SessionPairingCode = "") {
            this.SessionPairingCode := GenerateSessionPairingCode()
            this.Write("Settings", "SessionPairingCode", this.SessionPairingCode)
        }
        this.HostUuid := Trim(this.Read("Settings", "HostUuid", ""))
        if (this.HostUuid = "") {
            this.HostUuid := GenerateHostUuid()
            this.Write("Settings", "HostUuid", this.HostUuid)
        }
        profName := this.NormalizeProfileName(this.Read("Settings", "ActiveProfile", "Default"))
        this.ActiveProfile := (profName != "") ? profName : "Default"
        this.EnableAutoProfileSwitch := this.ReadBool("Settings", "EnableAutoProfileSwitch", false)
        this.AutoProfileRules := Trim(this.Read("Settings", "AutoProfileRules", ""))
        this.StartWithWindows := this.ReadBool("Settings", "StartWithWindows", false)
        this.AutoCheckUpdates := this.ReadBool("Settings", "AutoCheckUpdates", true)
        this.UpdateChannel := (StrLower(Trim(this.Read("Settings", "UpdateChannel", "Stable"))) = "nightly") ? "Nightly" : "Stable"
        lastUpd := Trim(this.Read("Settings", "LastUpdateCheckEpoch", "0"))
        this.LastUpdateCheckEpoch := IsInteger(lastUpd) ? Integer(lastUpd) : 0
        this.SkippedUpdateVersion := Trim(this.Read("Settings", "SkippedUpdateVersion", ""))
        this.SceneResetDelayMs := Max(50, Min(1500, this.ReadInt("Settings", "SceneResetDelayMs", UIConstants.DEFAULT_SCENE_RESET_DELAY_MS)))
        this.FreezeMonitorEnabled := this.ReadBool("Settings", "FreezeMonitorEnabled", true)
        fModeRaw := StrLower(Trim(this.Read("Settings", "FreezeMonitorMode", "Auto")))
        this.FreezeMonitorMode := (fModeRaw = "camera") ? "Camera" : ((fModeRaw = "slides") ? "Slides" : ((fModeRaw = "off") ? "Off" : "Auto"))
        this.FreezeCameraThresholdSec := Max(4, Min(15, this.ReadInt("Settings", "FreezeCameraThresholdSec", 6)))
        this.FreezeSlidesThresholdMs := Max(2000, Min(10000, this.ReadInt("Settings", "FreezeSlidesThresholdMs", 2500)))
        this.FreezeStaticAllowedSources := Trim(this.Read("Settings", "FreezeStaticAllowedSources", ""))
        this._LoadOrMigrateGesturePrefs()

        this.savedX := this.Read("Position", "X", "Default")
        this.savedY := this.Read("Position", "Y", "Default")
        this.savedSecondaryX := this.Read("SecondaryPosition", "X", "Default")
        this.savedSecondaryY := this.Read("SecondaryPosition", "Y", "Default")
        if (FileExist(this.ConfigFile)) {
            if (Trim(IniRead(this.ConfigFile, "ConfigMeta", "SchemaVersion", "")) = "")
                try IniWrite(ConfigStore.CURRENT_SCHEMA_VERSION, this.ConfigFile, "ConfigMeta", "SchemaVersion")
        }
        this.BackupToFile(true)
    }

    _LoadOrMigrateGesturePrefs() {
        ver := this.ReadInt("Gestures", "GestureConfigVersion", 0)
        specs := GetAllPillGestureSpecs("primary")
        if (ver < UIConstants.CURRENT_GESTURE_CONFIG_VERSION) {
            this.GestureConfigVersion := UIConstants.CURRENT_GESTURE_CONFIG_VERSION
            this.Write("Gestures", "GestureConfigVersion", this.GestureConfigVersion)
            for _, sp in specs {
                d := GetDefaultPillGestureForKey(sp.key, "primary")
                for _, pair in [["SingleTapAction", d.single], ["DoubleTapAction", d.double], ["LongPressAction", d.long], ["VeryLongPressAction", d.veryLong]] {
                    prop := sp.prefix pair[1]
                    this.%prop% := pair[2]
                    this.Write("Gestures", prop, pair[2])
                }
            }
            return
        }
        this.GestureConfigVersion := ver
        for _, sp in specs {
            d := GetDefaultPillGestureForKey(sp.key, "primary")
            for _, pair in [["SingleTapAction", d.single], ["DoubleTapAction", d.double], ["LongPressAction", d.long], ["VeryLongPressAction", d.veryLong]] {
                prop := sp.prefix pair[1]
                this.%prop% := NormalizePillGestureAction(sp.key, this.Read("Gestures", prop, pair[2]), pair[2])
            }
        }
    }

    ResetAppearance() {
        this.ShowExtraHuds := false
        this.ShowZoomLayerHud := false
        this.ShowZoomChatHud := true
        this.ShowZoomRecHud := true
        this.ShowRow2RecChatHud := false
        this.ShowRow3StudioSceneHud := false
        this.ShowFreezeHud := false
        this.ShowSecondaryMicHud := false
        this.ThemeMode := "System"
        this.HudColorPreset := "Standard"
        this.CustomLiveHex := "107C10"
        this.CustomMutedHex := "C42B1C"
        this.ShowText := false
        this.MonoIcon := false
        this.CornerStyle := "rounded"
        this.SleekCorners := false
        this._cornerStyleExplicit := true
        this.AggressivePulse := false
        this.EnableAudioCue := false
        this.EnableMuteToast := false
        this.EnableVoiceWhileMutedAlert := true
        this.ShowVoiceMeter := true
        this.ShowRecTimer := true
        this.ShowStreamHud := false
        this.EnableHudClickActions := true
        this.EnableMagneticSnap := true
        this.HudClickThrough := false
        this.HudAutoDodge := false
        this.ExcludeFromCapture := true
        this.ExcludeSecondaryFromCapture := true
        this.OpacityLevel := UIConstants.OPACITY_FROSTED
        this.IndicatorScale := 1.0
        this.Write("Settings", "ShowExtraHuds", 0)
        this.Write("Settings", "ShowZoomLayerHud", 0)
        this.Write("Settings", "ShowZoomChatHud", 1)
        this.Write("Settings", "ShowZoomRecHud", 1)
        this.Write("Settings", "ShowRow2RecChatHud", 0)
        this.Write("Settings", "ShowRow3StudioSceneHud", 0)
        this.Write("Settings", "ShowFreezeHud", 0)
        this.Write("Settings", "ShowSecondaryMicHud", 0)
        this.Write("Settings", "ThemeMode", "System")
        this.Write("Settings", "HudColorPreset", "Standard")
        this.Write("Settings", "CustomLiveHex", "107C10")
        this.Write("Settings", "CustomMutedHex", "C42B1C")
        this.Write("Settings", "ShowText", 0)
        this.Write("Settings", "MonoIcon", 0)
        this.Write("Settings", "CornerStyle", "rounded")
        this.Write("Settings", "SleekCorners", 0)
        this.Write("Settings", "AggressivePulse", 0)
        this.Write("Settings", "EnableAudioCue", 0)
        this.Write("Settings", "EnableMuteToast", 0)
        this.Write("Settings", "EnableVoiceWhileMutedAlert", 1)
        this.Write("Settings", "ShowVoiceMeter", 1)
        this.Write("Settings", "ShowRecTimer", 1)
        this.Write("Settings", "ShowStreamHud", 0)
        this.Write("Settings", "EnableHudClickActions", 1)
        this.Write("Settings", "EnableMagneticSnap", 1)
        this.Write("Settings", "HudClickThrough", 0)
        this.Write("Settings", "HudAutoDodge", 0)
        this.Write("Settings", "ExcludeFromCapture", 1)
        this.Write("Settings", "ExcludeSecondaryFromCapture", 1)
        this.Write("Settings", "OpacityLevel", UIConstants.OPACITY_FROSTED)
        this.Write("Settings", "IndicatorScale", 1.0)
        Theme.SetMode("System")
    }

    ResetPosition() {
        this.savedX := "Default"
        this.savedY := "Default"
        this.Write("Position", "X", "Default")
        this.Write("Position", "Y", "Default")
    }

    ResetSecondaryPosition() {
        this.savedSecondaryX := "Default"
        this.savedSecondaryY := "Default"
        this.Write("SecondaryPosition", "X", "Default")
        this.Write("SecondaryPosition", "Y", "Default")
    }

    DeleteFile() {
        if FileExist(this.ConfigFile)
            try FileDelete(this.ConfigFile)
        if FileExist(this.ConfigFile ".bak")
            try FileDelete(this.ConfigFile ".bak")
    }

    NormalizeProfileName(name) {
        clean := Trim(String(name))
        clean := RegExReplace(clean, '[\|\[\]=`r`n`t]', "")
        return SubStr(Trim(clean), 1, 48)
    }

    GetProfileFieldSpecs() {
        return [
            { sec: "Settings", key: "AudioRoutingMode", prop: "AudioRoutingMode", kind: "int" },
            { sec: "Settings", key: "ObsHotkey", prop: "ObsMuteHotkey", kind: "str" },
            { sec: "Settings", key: "ObsTransitionHotkey", prop: "ObsTransitionHotkey", kind: "str" },
            { sec: "Settings", key: "ObsRecHotkey", prop: "ObsRecHotkey", kind: "str" },
            { sec: "Settings", key: "ObsPauseHotkey", prop: "ObsPauseHotkey", kind: "str" },
            { sec: "Settings", key: "ZoomMuteHotkey", prop: "ZoomMuteHotkey", kind: "str" },
            { sec: "Settings", key: "TeamsMuteHotkey", prop: "TeamsMuteHotkey", kind: "str" },
            { sec: "Settings", key: "MeetMuteHotkey", prop: "MeetMuteHotkey", kind: "str" },
            { sec: "Settings", key: "ConferencingApp", prop: "ConferencingApp", kind: "str" },
            { sec: "Settings", key: "UiaMuteKeywords", prop: "UiaMuteKeywords", kind: "str" },
            { sec: "Settings", key: "UiaUnmuteKeywords", prop: "UiaUnmuteKeywords", kind: "str" },
            { sec: "Settings", key: "ZoomRecHotkey", prop: "ZoomRecHotkey", kind: "str" },
            { sec: "Settings", key: "ZoomPauseHotkey", prop: "ZoomPauseHotkey", kind: "str" },
            { sec: "Settings", key: "TargetMicName", prop: "targetMicName", kind: "str" },
            { sec: "Settings", key: "SecondaryAudioSources", prop: "SecondaryAudioSources", kind: "str" },
            { sec: "Settings", key: "EnablePPT", prop: "EnablePPT", kind: "bool" },
            { sec: "Settings", key: "EnableMicOnly", prop: "EnableMicOnly", kind: "bool" },
            { sec: "Settings", key: "EnablePointerTransition", prop: "EnablePointerTransition", kind: "bool" },
            { sec: "Settings", key: "EnableWS", prop: "EnableWS", kind: "bool" },
            { sec: "Settings", key: "EnableZoom", prop: "EnableZoom", kind: "bool" },
            { sec: "Settings", key: "ShowIndicator", prop: "ShowIndicator", kind: "bool" },
            { sec: "Settings", key: "ShowPillMiniBadges", prop: "ShowPillMiniBadges", kind: "bool" },
            { sec: "Settings", key: "ShowExtraHuds", prop: "ShowExtraHuds", kind: "bool" },
            { sec: "Settings", key: "ShowZoomLayerHud", prop: "ShowZoomLayerHud", kind: "bool" },
            { sec: "Settings", key: "ShowZoomChatHud", prop: "ShowZoomChatHud", kind: "bool" },
            { sec: "Settings", key: "ShowZoomRecHud", prop: "ShowZoomRecHud", kind: "bool" },
            { sec: "Settings", key: "ShowRow2RecChatHud", prop: "ShowRow2RecChatHud", kind: "bool" },
            { sec: "Settings", key: "ShowRow3StudioSceneHud", prop: "ShowRow3StudioSceneHud", kind: "bool" },
            { sec: "Settings", key: "ShowFreezeHud", prop: "ShowFreezeHud", kind: "bool" },
            { sec: "Settings", key: "ShowSecondaryMicHud", prop: "ShowSecondaryMicHud", kind: "bool" },
            { sec: "Settings", key: "ThemeMode", prop: "ThemeMode", kind: "str" },
            { sec: "Settings", key: "HudColorPreset", prop: "HudColorPreset", kind: "str" },
            { sec: "Settings", key: "CustomLiveHex", prop: "CustomLiveHex", kind: "str" },
            { sec: "Settings", key: "CustomMutedHex", prop: "CustomMutedHex", kind: "str" },
            { sec: "Settings", key: "StandbySceneName", prop: "StandbySceneName", kind: "str" },
            { sec: "Settings", key: "ExitBrbSafelyMuted", prop: "ExitBrbSafelyMuted", kind: "bool" },
            { sec: "Settings", key: "BrbUnmuteCountdownSec", prop: "BrbUnmuteCountdownSec", kind: "int" },
            { sec: "Settings", key: "PanicSceneName", prop: "PanicSceneName", kind: "str" },
            { sec: "Settings", key: "PanicStopVCam", prop: "PanicStopVCam", kind: "bool" },
            { sec: "Settings", key: "PanicPauseRecord", prop: "PanicPauseRecord", kind: "bool" },
            { sec: "Settings", key: "BreakCountdownObsTextSource", prop: "BreakCountdownObsTextSource", kind: "str" },
            { sec: "Settings", key: "CaptureDeviceId", prop: "CaptureDeviceId", kind: "str" },
            { sec: "Settings", key: "RunOfShowMacros", prop: "RunOfShowMacros", kind: "str" },
            { sec: "Settings", key: "ObsWsHost", prop: "ObsWsHost", kind: "str" },
            { sec: "Settings", key: "ObsWsPort", prop: "ObsWsPort", kind: "int" },
            { sec: "Settings", key: "EnableLanSelfUpdate", prop: "EnableLanSelfUpdate", kind: "bool" },
            { sec: "Settings", key: "UpdateChannel", prop: "UpdateChannel", kind: "str" },
            { sec: "Settings", key: "KioskPin", prop: "KioskPin", kind: "str" },
            { sec: "Settings", key: "ShowText", prop: "ShowText", kind: "bool" },
            { sec: "Settings", key: "MonoIcon", prop: "MonoIcon", kind: "bool" },
            { sec: "Settings", key: "CornerStyle", prop: "CornerStyle", kind: "str" },
            { sec: "Settings", key: "SleekCorners", prop: "SleekCorners", kind: "bool" },
            { sec: "Settings", key: "AggressivePulse", prop: "AggressivePulse", kind: "bool" },
            { sec: "Settings", key: "EnableAudioCue", prop: "EnableAudioCue", kind: "bool" },
            { sec: "Settings", key: "EnableMuteToast", prop: "EnableMuteToast", kind: "bool" },
            { sec: "Settings", key: "EnableVoiceWhileMutedAlert", prop: "EnableVoiceWhileMutedAlert", kind: "bool" },
            { sec: "Settings", key: "EnableCoreAudioFallback", prop: "EnableCoreAudioFallback", kind: "bool" },
            { sec: "Settings", key: "EnableOsMuteDriftWatchdog", prop: "EnableOsMuteDriftWatchdog", kind: "bool" },
            { sec: "Settings", key: "OsMicAlertMode", prop: "OsMicAlertMode", kind: "str" },
            { sec: "Settings", key: "EnableForgottenRecordWatchdog", prop: "EnableForgottenRecordWatchdog", kind: "bool" },
            { sec: "Settings", key: "AutoRecordOnStreamDrop", prop: "AutoRecordOnStreamDrop", kind: "bool" },
            { sec: "Settings", key: "ConfirmBeforeStopRecording", prop: "ConfirmBeforeStopRecording", kind: "bool" },
            { sec: "Settings", key: "AutoMuteOnLock", prop: "AutoMuteOnLock", kind: "bool" },
            { sec: "Settings", key: "AutoMuteOnMeetingEnd", prop: "AutoMuteOnMeetingEnd", kind: "bool" },
            { sec: "Settings", key: "AutoMuteOnFirstObsConnect", prop: "AutoMuteOnFirstObsConnect", kind: "bool" },
            { sec: "Settings", key: "EnableLowDiskWatchdog", prop: "EnableLowDiskWatchdog", kind: "bool" },
            { sec: "Settings", key: "EnableDeadMicWatchdog", prop: "EnableDeadMicWatchdog", kind: "bool" },
            { sec: "Settings", key: "DeadMicThresholdSec", prop: "DeadMicThresholdSec", kind: "int" },
            { sec: "Settings", key: "DeadMicFloorDbfs", prop: "DeadMicFloorDbfs", kind: "int" },
            { sec: "Settings", key: "EnableAudioClippingAlert", prop: "EnableAudioClippingAlert", kind: "bool" },
            { sec: "Settings", key: "AudioClippingThreshold", prop: "AudioClippingThreshold", kind: "float" },
            { sec: "Settings", key: "AudioClippingDurationMs", prop: "AudioClippingDurationMs", kind: "int" },
            { sec: "Settings", key: "AudioClippingCooldownMs", prop: "AudioClippingCooldownMs", kind: "int" },
            { sec: "Settings", key: "EnableRecPausedReminder", prop: "EnableRecPausedReminder", kind: "bool" },
            { sec: "Settings", key: "RecPausedReminderSec", prop: "RecPausedReminderSec", kind: "int" },
            { sec: "Settings", key: "EnableNotRecordingReminder", prop: "EnableNotRecordingReminder", kind: "bool" },
            { sec: "Settings", key: "NotRecordingReminderSec", prop: "NotRecordingReminderSec", kind: "int" },
            { sec: "Settings", key: "EnableAlertNotifications", prop: "EnableAlertNotifications", kind: "bool" },
            { sec: "Settings", key: "ShowVoiceMeter", prop: "ShowVoiceMeter", kind: "bool" },
            { sec: "Settings", key: "ShowRecTimer", prop: "ShowRecTimer", kind: "bool" },
            { sec: "Settings", key: "ShowStreamHud", prop: "ShowStreamHud", kind: "bool" },
            { sec: "Settings", key: "EnableHudClickActions", prop: "EnableHudClickActions", kind: "bool" },
            { sec: "Settings", key: "EnableMagneticSnap", prop: "EnableMagneticSnap", kind: "bool" },
            { sec: "Settings", key: "HudClickThrough", prop: "HudClickThrough", kind: "bool" },
            { sec: "Settings", key: "HudAutoDodge", prop: "HudAutoDodge", kind: "bool" },
            { sec: "Settings", key: "ExcludeFromCapture", prop: "ExcludeFromCapture", kind: "bool" },
            { sec: "Settings", key: "ExcludeSecondaryFromCapture", prop: "ExcludeSecondaryFromCapture", kind: "bool" },
            { sec: "Settings", key: "OpacityLevel", prop: "OpacityLevel", kind: "int" },
            { sec: "Settings", key: "IndicatorScale", prop: "IndicatorScale", kind: "float" },
            { sec: "Settings", key: "RemoteNetworkMode", prop: "RemoteNetworkMode", kind: "str" },
            { sec: "Settings", key: "RelayBaseUrl", prop: "RelayBaseUrl", kind: "str" },
            { sec: "Settings", key: "QuickNudgePresets", prop: "QuickNudgePresets", kind: "str" },
            { sec: "Settings", key: "EnableRelayEncryption", prop: "EnableRelayEncryption", kind: "bool" },
            { sec: "Settings", key: "AllowLegacyPlaintextRelay", prop: "AllowLegacyPlaintextRelay", kind: "bool" },
            { sec: "Settings", key: "EnableRemoteConnections", prop: "EnableRemoteConnections", kind: "bool" },
            { sec: "Settings", key: "IncludeVirtualAdapters", prop: "IncludeVirtualAdapters", kind: "bool" },
            { sec: "Settings", key: "RemoteInfoHotkey", prop: "RemoteInfoHotkey", kind: "str" },
            { sec: "Settings", key: "ResetSceneHotkey", prop: "ResetSceneHotkey", kind: "str" },
            { sec: "Settings", key: "FreezeFilterHotkey", prop: "FreezeFilterHotkey", kind: "str" },
            { sec: "Settings", key: "MarkChapterHotkey", prop: "MarkChapterHotkey", kind: "str" },
            { sec: "Settings", key: "AutoMarkFaultChapters", prop: "AutoMarkFaultChapters", kind: "bool" },
            { sec: "Settings", key: "SceneResetDelayMs", prop: "SceneResetDelayMs", kind: "int" },
            { sec: "Settings", key: "FreezeMonitorEnabled", prop: "FreezeMonitorEnabled", kind: "bool" },
            { sec: "Settings", key: "FreezeMonitorMode", prop: "FreezeMonitorMode", kind: "str" },
            { sec: "Settings", key: "FreezeCameraThresholdSec", prop: "FreezeCameraThresholdSec", kind: "int" },
            { sec: "Settings", key: "FreezeSlidesThresholdMs", prop: "FreezeSlidesThresholdMs", kind: "int" },
            { sec: "Settings", key: "FreezeStaticAllowedSources", prop: "FreezeStaticAllowedSources", kind: "str" },
            { sec: "DualDeck", key: "DualDeckMode", prop: "DualDeckMode", kind: "str" },
            { sec: "DualDeck", key: "DualDeckLinked", prop: "DualDeckLinked", kind: "bool" },
            { sec: "DualDeck", key: "DualDeckLabelA", prop: "DualDeckLabelA", kind: "str" },
            { sec: "DualDeck", key: "DualDeckLabelB", prop: "DualDeckLabelB", kind: "str" },
            { sec: "DualDeck", key: "DualDeckWindowA", prop: "DualDeckWindowA", kind: "str" },
            { sec: "DualDeck", key: "DualDeckWindowB", prop: "DualDeckWindowB", kind: "str" },
            { sec: "DualDeck", key: "DualDeckCatchBlackout", prop: "DualDeckCatchBlackout", kind: "bool" },
            { sec: "DualDeck", key: "DualDeckAllowFocusSwap", prop: "DualDeckAllowFocusSwap", kind: "bool" },
            { sec: "DualDeck", key: "DualDeckToggleHotkey", prop: "DualDeckToggleHotkey", kind: "str" },
            { sec: "Gestures", key: "GestureConfigVersion", prop: "GestureConfigVersion", kind: "int" },
            { sec: "Gestures", key: "MicSingleTapAction", prop: "MicSingleTapAction", kind: "str" },
            { sec: "Gestures", key: "MicDoubleTapAction", prop: "MicDoubleTapAction", kind: "str" },
            { sec: "Gestures", key: "MicLongPressAction", prop: "MicLongPressAction", kind: "str" },
            { sec: "Gestures", key: "MicVeryLongPressAction", prop: "MicVeryLongPressAction", kind: "str" },
            { sec: "Gestures", key: "ChatSingleTapAction", prop: "ChatSingleTapAction", kind: "str" },
            { sec: "Gestures", key: "ChatDoubleTapAction", prop: "ChatDoubleTapAction", kind: "str" },
            { sec: "Gestures", key: "ChatLongPressAction", prop: "ChatLongPressAction", kind: "str" },
            { sec: "Gestures", key: "ChatVeryLongPressAction", prop: "ChatVeryLongPressAction", kind: "str" },
            { sec: "Gestures", key: "ZoomRecSingleTapAction", prop: "ZoomRecSingleTapAction", kind: "str" },
            { sec: "Gestures", key: "ZoomRecDoubleTapAction", prop: "ZoomRecDoubleTapAction", kind: "str" },
            { sec: "Gestures", key: "ZoomRecLongPressAction", prop: "ZoomRecLongPressAction", kind: "str" },
            { sec: "Gestures", key: "ZoomRecVeryLongPressAction", prop: "ZoomRecVeryLongPressAction", kind: "str" },
            { sec: "Gestures", key: "RecSingleTapAction", prop: "RecSingleTapAction", kind: "str" },
            { sec: "Gestures", key: "RecDoubleTapAction", prop: "RecDoubleTapAction", kind: "str" },
            { sec: "Gestures", key: "RecLongPressAction", prop: "RecLongPressAction", kind: "str" },
            { sec: "Gestures", key: "RecVeryLongPressAction", prop: "RecVeryLongPressAction", kind: "str" },
            { sec: "Gestures", key: "VCamSingleTapAction", prop: "VCamSingleTapAction", kind: "str" },
            { sec: "Gestures", key: "VCamDoubleTapAction", prop: "VCamDoubleTapAction", kind: "str" },
            { sec: "Gestures", key: "VCamLongPressAction", prop: "VCamLongPressAction", kind: "str" },
            { sec: "Gestures", key: "VCamVeryLongPressAction", prop: "VCamVeryLongPressAction", kind: "str" },
            { sec: "Gestures", key: "StudioSingleTapAction", prop: "StudioSingleTapAction", kind: "str" },
            { sec: "Gestures", key: "StudioDoubleTapAction", prop: "StudioDoubleTapAction", kind: "str" },
            { sec: "Gestures", key: "StudioLongPressAction", prop: "StudioLongPressAction", kind: "str" },
            { sec: "Gestures", key: "StudioVeryLongPressAction", prop: "StudioVeryLongPressAction", kind: "str" },
            { sec: "Gestures", key: "FreezeSingleTapAction", prop: "FreezeSingleTapAction", kind: "str" },
            { sec: "Gestures", key: "FreezeDoubleTapAction", prop: "FreezeDoubleTapAction", kind: "str" },
            { sec: "Gestures", key: "FreezeLongPressAction", prop: "FreezeLongPressAction", kind: "str" },
            { sec: "Gestures", key: "FreezeVeryLongPressAction", prop: "FreezeVeryLongPressAction", kind: "str" },
            { sec: "Gestures", key: "SceneSingleTapAction", prop: "SceneSingleTapAction", kind: "str" },
            { sec: "Gestures", key: "SceneDoubleTapAction", prop: "SceneDoubleTapAction", kind: "str" },
            { sec: "Gestures", key: "SceneLongPressAction", prop: "SceneLongPressAction", kind: "str" },
            { sec: "Gestures", key: "SceneVeryLongPressAction", prop: "SceneVeryLongPressAction", kind: "str" },
            { sec: "Gestures", key: "StreamSingleTapAction", prop: "StreamSingleTapAction", kind: "str" },
            { sec: "Gestures", key: "StreamDoubleTapAction", prop: "StreamDoubleTapAction", kind: "str" },
            { sec: "Gestures", key: "StreamLongPressAction", prop: "StreamLongPressAction", kind: "str" },
            { sec: "Gestures", key: "StreamVeryLongPressAction", prop: "StreamVeryLongPressAction", kind: "str" },
            { sec: "Gestures", key: "BitrateSingleTapAction", prop: "BitrateSingleTapAction", kind: "str" },
            { sec: "Gestures", key: "BitrateDoubleTapAction", prop: "BitrateDoubleTapAction", kind: "str" },
            { sec: "Gestures", key: "BitrateLongPressAction", prop: "BitrateLongPressAction", kind: "str" },
            { sec: "Gestures", key: "BitrateVeryLongPressAction", prop: "BitrateVeryLongPressAction", kind: "str" },
            { sec: "Settings", key: "HwMuteHotkey", prop: "HwMuteHotkey", kind: "str" },
            { sec: "Settings", key: "HwTransitionHotkey", prop: "HwTransitionHotkey", kind: "str" },
            { sec: "Pointer", key: "CatchArrows", prop: "CatchArrows", kind: "bool" },
            { sec: "Pointer", key: "CatchPg", prop: "CatchPg", kind: "bool" },
            { sec: "Pointer", key: "CatchSpace", prop: "CatchSpace", kind: "bool" },
            { sec: "Pointer", key: "CatchEnter", prop: "CatchEnter", kind: "bool" },
            { sec: "Pointer", key: "CatchTab", prop: "CatchTab", kind: "bool" },
            { sec: "Pointer", key: "CatchEsc", prop: "CatchEsc", kind: "bool" },
            { sec: "Pointer", key: "EnablePushToMute", prop: "EnablePushToMute", kind: "bool" },
            { sec: "Pointer", key: "EnablePushToTalk", prop: "EnablePushToTalk", kind: "bool" },
            { sec: "Position", key: "X", prop: "savedX", kind: "str" },
            { sec: "Position", key: "Y", prop: "savedY", kind: "str" }
        ]
    }

    GetProfileNames() {
        raw := Trim(this.Read("Profiles", "Names", "Default"))
        names := []
        seen := Map()
        for part in StrSplit(raw, "|") {
            clean := this.NormalizeProfileName(part)
            if (clean != "" && !seen.Has(StrLower(clean))) {
                seen[StrLower(clean)] := true
                names.Push(clean)
            }
        }
        if (!seen.Has("default"))
            names.InsertAt(1, "Default")
        return names
    }

    WriteProfileList(names) {
        joined := ""
        for idx, n in names
            joined .= (idx > 1 ? "|" : "") n
        this.Write("Profiles", "Names", joined)
    }

    WriteSnapshotToSection(sectionName) {
        this.FlushDeferredWrites()
        secEntries := Map("__Exists", "1")
        for spec in this.GetProfileFieldSpecs() {
            val := this.%spec.prop%
            if (spec.kind = "bool")
                val := val ? "1" : "0"
            kName := spec.sec "_" spec.key
            secEntries[kName] := ConfigStore.IsSecretKey(sectionName, kName) ? ConfigStore.ProtectSecret(val) : String(val)
        }
        if (ConfigStore.AtomicBatchWriteIni(this.ConfigFile, Map(sectionName, secEntries))) {
            this.BackupToFile(false)
            return
        }
        this.Write(sectionName, "__Exists", "1")
        for spec in this.GetProfileFieldSpecs() {
            val := this.%spec.prop%
            if (spec.kind = "bool")
                val := val ? "1" : "0"
            this.Write(sectionName, spec.sec "_" spec.key, val)
        }
    }

    SaveProfile(profileName) {
        clean := this.NormalizeProfileName(profileName)
        if (clean = "")
            return false
        if (StrLower(clean) != "default" && this.Read("Profile:Default", "__Exists", "") != "1") {
            baseCfg := Config(this.ConfigFile)
            baseCfg.WriteSnapshotToSection("Profile:Default")
        }

        names := this.GetProfileNames()
        canonical := clean
        found := false
        for idx, n in names {
            if (StrLower(n) = StrLower(clean)) {
                canonical := n
                found := true
                break
            }
        }
        if (!found)
            names.Push(canonical)
        this.WriteProfileList(names)
        this.WriteSnapshotToSection("Profile:" canonical)
        this.ActiveProfile := canonical
        this.Write("Settings", "ActiveProfile", canonical)
        return true
    }

    ApplyProfile(profileName, state := "") {
        clean := this.NormalizeProfileName(profileName)
        if (clean = "")
            return false
        canonical := ""
        for n in this.GetProfileNames() {
            if (StrLower(n) = StrLower(clean)) {
                canonical := n
                break
            }
        }
        if (canonical = "")
            return false

        secName := "Profile:" canonical
        hasSnapshot := (this.Read(secName, "__Exists", "") = "1")
        if (!hasSnapshot && StrLower(canonical) != "default")
            return false

        if (hasSnapshot) {
            this.FlushDeferredWrites()
            batchMap := Map()
            for spec in this.GetProfileFieldSpecs() {
                v := this.Read(secName, spec.sec "_" spec.key, "__MISSING__")
                if (v != "__MISSING__") {
                    if (!batchMap.Has(spec.sec))
                        batchMap[spec.sec] := Map()
                    batchMap[spec.sec][spec.key] := ConfigStore.IsSecretKey(spec.sec, spec.key) ? ConfigStore.ProtectSecret(v) : String(v)
                }
            }
            if (!batchMap.Has("Settings"))
                batchMap["Settings"] := Map()
            batchMap["Settings"]["ActiveProfile"] := canonical
            if (!ConfigStore.AtomicBatchWriteIni(this.ConfigFile, batchMap)) {
                for spec in this.GetProfileFieldSpecs() {
                    v := this.Read(secName, spec.sec "_" spec.key, "__MISSING__")
                    if (v != "__MISSING__")
                        this.Write(spec.sec, spec.key, v)
                }
                this.Write("Settings", "ActiveProfile", canonical)
            } else {
                this.BackupToFile(false)
            }
        } else {
            this.Write("Settings", "ActiveProfile", canonical)
        }

        this.Load()

        SyncTelemetryBackendsFromConfig(this, state)
        return true
    }

    DeleteProfile(profileName) {
        clean := this.NormalizeProfileName(profileName)
        if (clean = "" || StrLower(clean) = "default")
            return false
        names := this.GetProfileNames()
        kept := []
        removed := false
        targetName := ""
        for n in names {
            if (StrLower(n) = StrLower(clean)) {
                removed := true
                targetName := n
            } else {
                kept.Push(n)
            }
        }
        if (!removed)
            return false
        try IniDelete(this.ConfigFile, "Profile:" targetName)
        this.WriteProfileList(kept)
        if (StrLower(this.ActiveProfile) = StrLower(targetName)) {
            this.ActiveProfile := "Default"
            this.Write("Settings", "ActiveProfile", "Default")
        }
        return true
    }
}

ParseQuickNudgePresets(rawStr, maxCount := 6) {
    out := []
    seen := Map()
    for _, part in StrSplit(String(rawStr), ["|", ","]) {
        clean := Trim(part)
        if (clean != "" && !seen.Has(clean)) {
            seen[clean] := true
            out.Push(clean)
            if (out.Length >= maxCount)
                break
        }
    }
    if (out.Length == 0)
        return ["2 min left", "Wrap up", "Check Mic", "Q&A"]
    return out
}

class OverlayState {
    obsWs := ""
    obsConnected := false
    relayWs := ""
    relayConnected := false
    _activeRelayWsUrl := ""
    relayReplayGuard := ""
    _relayOutSeq := 0
    _relaySessionId := ""
    _relayPeerLegacy := false
    zoomConnected := false
    meetBgTabWarn := false
    detectedConfApp := ""
    slideIndex := 0
    slideTotal := 0
    slideTitle := ""
    slideNotes := ""
    hasEverConnectedObsThisRun := false
    wasInConfMeeting := false
    ipcMsgGui := ""
    IsSyncing := false
    syncSource := ""
    zoomLastMuted := -1
    zoomRecGraceUntil := 0
    zoomSawRecControl := false

    isMuted := false
    recState := 0
    recElapsedSec := 0
    obsRecState := 0
    obsRecElapsedSec := 0
    obsRecAnchorMs := 0
    obsRecAnchorTick := 0
    _recTimerRunning := false
    _streamTimerRunning := false
    confRecState := 0
    confRecElapsedSec := 0
    recSourceTag := ""
    stopRecConfirmUntil := 0
    studioModeActive := false
    currentSceneName := "Scene"
    previewSceneName := ""
    previousProgramScene := ""
    sceneList := []
    obsInputs := []
    obsAudioInputs := []
    refreshInputsFn := ""
    unreadChatCount := 0
    streamState := 0
    streamCongestion := 0.0
    streamSkippedFrames := 0
    streamPrevSkipped := 0
    streamTotalFrames := 0
    streamDurationMs := 0
    streamBitrateKbps := 0.0
    streamHealthState := "offline"
    _streamPrevBytes := -1
    _streamPrevTick := 0
    _streamPrevDurationMs := -1
    streamReconnecting := false
    vcamActive := false

    sceneMarqueeOffset := 0
    sceneMarqueePhase := "pause_start"
    sceneMarqueeTicks := 0
    sceneMarqueeMaxOffset := 0
    sceneMarqueeTextW := 0
    sceneMarqueeSpan := 0
    sceneMarqueeFontPt := 9.0
    sceneMarqueeTimerFn := ""
    sceneHoldProgress := 0.0
    sceneResetInProgress := false
    pendingSceneResetTarget := ""
    _activeScenePopupMenu := ""
    _activeVersionMismatchGui := ""
    _seenVersionMismatchKeys := ""
    sceneFreezeState := "ok"
    sceneFreezeSource := ""
    sceneFreezeReason := ""
    sceneFreezeSinceMs := 0
    freezeMonitorTimerFn := ""
    _freezeState := ""

    baseAlpha := 220
    currentAlpha := 220
    breathDir := -5
    animSeq := 0
    voicePeak := 0.0

    isDraggingHud := false
    activeDragHwnd := 0
    isAutoDodged := false

    dragTimerFn := ""
    breathTimerFn := ""
    autoDodgeTimerFn := ""
    voiceMeterTimerFn := ""
    mutedVoiceTimerFn := ""
    recTimerFn := ""
    presenterTimerFn := ""
    isStandby := false
    standbySnapshot := ""
    timerState := "stopped"
    timerPresetSec := 600
    timerRemainingSec := 600
    voiceWhileMuted := false
    mutedVoiceAboveSince := 0
    mutedVoiceQuietSince := 0
    osMicMuted := false
    osMicDeviceName := ""
    osMicDeviceId := ""
    osMicMatchKind := "default"
    osMicUnmuteFailedHw := false
    obsTargetMicDeviceId := ""
    _osMicAlertBannerGui := ""
    _osMicAlertBannerCtrls := ""
    _osMicAlertDismissedEpisode := false
    _osMicAlertDismissedWhileObsMuted := false
    _osMicAlertLastSeverity := ""
    _osMicAutoChapterLoggedEpisode := false
    _osMicVerifyTimerFn := ""
    micGlowPad := 0
    secondaryMicGlowPad := 0
    osMicMutedDrift := false
    lastOsDriftWarnTick := 0
    coreAudioWatchdogFn := ""
    recordDirectory := ""
    lowDiskMb := -1
    lowDiskWarnLevel := 0
    streamDropWarn := false
    deadMicWarn := false
    micNoSignalState := "ok"
    micNoSignalSinceMs := 0
    obsMicPeak := -1.0
    obsMicPeakTick := 0
    _obsMicPeakConsumed := true
    _lastObsMeterParseTick := 0
    _deadMicBannerGui := ""
    _deadMicDismissedEpisode := false
    activeBridgePort := 0
    safetyWatchdogFn := ""
    _forgotRecSinceTick := 0
    _lastForgotRecWarnTick := 0
    _streamDropSinceTick := 0
    _streamDropBackupTriggered := false
    _lastLowDiskPollTick := 0
    _lastLowDiskWarnTick := 0
    _deadMicSinceTick := 0
    _lastDeadMicWarnTick := 0
    pptNextFn := ""
    pptPrevFn := ""
    streamTimerFn := ""
    obsTimerFn := ""
    relayTimerFn := ""
    zoomTimerFn := ""
    releaseSyncTimerFn := ""
    rebuildTrayFn := ""
    refreshHelpFn := ""
    refreshHudFn := ""
    rebindHotkeysFn := ""
    triggerMuteFn := ""
    triggerTransitionFn := ""
    autoProfileTimerFn := ""
    _autoProfileBase := ""
    _autoProfileMatched := ""
    _autoProfileRuleProc := ""

    MicGui := ""
    SecondaryMicGui := ""
    ZoomRecGui := ""
    RecGui := ""
    ChatGui := ""
    StudioGui := ""
    SceneGui := ""
    StreamGui := ""
    BitrateGui := ""
    VCamGui := ""
    _streamPopoverGui := ""
    _streamPopoverRefs := ""
    _streamPopoverHook := ""

    isDraggingSecondaryHud := false
    secondaryIsAutoDodged := false
    secondaryCurrentAlpha := 220
    _breathStepAlpha := 220

    IconFont := ""

    baseWidth := 80
    baseHeight := 40
    hudGap := 6
    zoomRowHeight := 30
    zoomRecW := 92
    recHeight := 34
    recW := 40
    chatW := 34
    row3Height := 30
    studioW := 28
    sceneW := 46
    row4Height := 26
    streamW := 40
    bitrateW := 94
    vcamW := 34
    iconSize := 18
    textSize := 13
    subIconSize := 12
    subTextSize := 9
    miniTextSize := 9
    savedX := 0
    savedY := 0
    savedSecondaryX := 0
    savedSecondaryY := 0

    colors := {
        live: UIConstants.COLOR_LIVE,
        muted: UIConstants.COLOR_MUTED,
        borderLive: UIConstants.BORDER_LIVE,
        borderMuted: UIConstants.BORDER_MUTED,
        iconLive: UIConstants.ICON_LIVE,
        iconMuted: UIConstants.ICON_MUTED,
        recOff: UIConstants.COLOR_REC_OFF,
        recBorderOff: UIConstants.BORDER_REC_OFF,
        recIconOff: UIConstants.ICON_REC_OFF,
        recActive: UIConstants.COLOR_REC_ACTIVE,
        recBorderActive: UIConstants.BORDER_REC_ACTIVE,
        recIconActive: UIConstants.ICON_REC_ACTIVE,
        recPaused: UIConstants.COLOR_REC_PAUSED,
        recBorderPaused: UIConstants.BORDER_REC_PAUSED,
        recIconPaused: UIConstants.ICON_REC_PAUSED,
        studioOff: UIConstants.COLOR_STUDIO_OFF,
        studioBorderOff: UIConstants.BORDER_STUDIO_OFF,
        studioIconOff: UIConstants.ICON_STUDIO_OFF,
        studioOn: UIConstants.COLOR_STUDIO_ON,
        studioBorderOn: UIConstants.BORDER_STUDIO_ON,
        studioIconOn: UIConstants.ICON_STUDIO_ON,
        scene: UIConstants.COLOR_SCENE,
        sceneBorder: UIConstants.BORDER_SCENE,
        chatClear: UIConstants.COLOR_CHAT_CLEAR,
        chatBorderClear: UIConstants.BORDER_CHAT_CLEAR,
        chatIconClear: UIConstants.ICON_CHAT_CLEAR,
        chatAlert: UIConstants.COLOR_CHAT_ALERT,
        chatBorderAlert: UIConstants.BORDER_CHAT_ALERT,
        chatIconAlert: UIConstants.ICON_CHAT_ALERT,
        streamOff: UIConstants.COLOR_STREAM_OFF,
        streamBorderOff: UIConstants.RgbHexToBgrInt(UIConstants.COLOR_STREAM_OFF),
        streamIconOff: UIConstants.ICON_STREAM_OFF,
        streamLive: UIConstants.COLOR_STREAM_LIVE,
        streamBorderLive: UIConstants.RgbHexToBgrInt(UIConstants.COLOR_STREAM_LIVE),
        streamIconLive: UIConstants.ICON_STREAM_LIVE,
        streamWarn: UIConstants.COLOR_STREAM_WARN,
        streamBorderWarn: UIConstants.RgbHexToBgrInt(UIConstants.COLOR_STREAM_WARN),
        streamIconWarn: UIConstants.ICON_STREAM_WARN,
        vcamOff: UIConstants.COLOR_VCAM_OFF,
        vcamBorderOff: UIConstants.RgbHexToBgrInt(UIConstants.COLOR_VCAM_OFF),
        vcamIconOff: UIConstants.ICON_VCAM_OFF,
        vcamOn: UIConstants.COLOR_VCAM_ON,
        vcamBorderOn: UIConstants.RgbHexToBgrInt(UIConstants.COLOR_VCAM_ON),
        vcamIconOn: UIConstants.ICON_VCAM_ON,
        bitrateOff: UIConstants.COLOR_BITRATE_OFF,
        bitrateBorderOff: UIConstants.RgbHexToBgrInt(UIConstants.COLOR_BITRATE_OFF),
        bitrateIconOff: UIConstants.ICON_BITRATE_OFF,
        bitrateHealthy: UIConstants.COLOR_BITRATE_HEALTHY,
        bitrateBorderHealthy: UIConstants.RgbHexToBgrInt(UIConstants.COLOR_BITRATE_HEALTHY),
        bitrateIconHealthy: UIConstants.ICON_BITRATE_HEALTHY,
        bitrateDegraded: UIConstants.COLOR_BITRATE_DEGRADED,
        bitrateBorderDegraded: UIConstants.RgbHexToBgrInt(UIConstants.COLOR_BITRATE_DEGRADED),
        bitrateIconDegraded: UIConstants.ICON_BITRATE_DEGRADED,
        bitrateCritical: UIConstants.COLOR_BITRATE_CRITICAL,
        bitrateBorderCritical: UIConstants.RgbHexToBgrInt(UIConstants.COLOR_BITRATE_CRITICAL),
        bitrateIconCritical: UIConstants.ICON_BITRATE_CRITICAL
    }

    __New(cfg) {
        this.hudCfg := cfg
        this.isMuted := cfg.IsMuted
        this.baseAlpha := cfg.OpacityLevel
        this.currentAlpha := cfg.OpacityLevel
        this.secondaryCurrentAlpha := cfg.OpacityLevel
        this._breathStepAlpha := cfg.OpacityLevel
        this.micHoldProgress := 0.0
        this.secondaryMicHoldProgress := 0.0
        this.chatHoldProgress := 0.0
        this.zoomRecHoldProgress := 0.0
        this.recHoldProgress := 0.0
        this.vcamHoldProgress := 0.0
        this.studioHoldProgress := 0.0
        this.freezeHoldProgress := 0.0
        this.sceneHoldProgress := 0.0
        this.streamHoldProgress := 0.0
        this.bitrateHoldProgress := 0.0
        this.micHoldStage := 0
        this.secondaryMicHoldStage := 0
        this.chatHoldStage := 0
        this.zoomRecHoldStage := 0
        this.recHoldStage := 0
        this.vcamHoldStage := 0
        this.studioHoldStage := 0
        this.freezeHoldStage := 0
        this.sceneHoldStage := 0
        this.streamHoldStage := 0
        this.bitrateHoldStage := 0
        this._pillTapTimers := Map()
        this.sceneMarqueeLastTick := 0
        this.breathDir := cfg.AggressivePulse ? -UIConstants.PULSE_STEP_AGGRESSIVE : -UIConstants.PULSE_STEP_NORMAL

        osBuild := Integer(StrSplit(A_OSVersion, ".")[3])
        this.IconFont := (osBuild >= 22000) ? "Segoe Fluent Icons" : "Segoe MDL2 Assets"

        this.dragTimerFn := DragSyncTick.Bind(this)
        this.breathTimerFn := BreathingAnimation.Bind(cfg, this)
        this.voiceMeterTimerFn := VoiceMeterTick.Bind(cfg, this)
        this.mutedVoiceTimerFn := MutedVoiceMonitorTick.Bind(cfg, this)
        this.coreAudioWatchdogFn := CoreAudioWatchdogTick.Bind(cfg, this)
        this.safetyWatchdogFn := SafetyWatchdogTick.Bind(cfg, this)
        this.recTimerFn := RecTimerTick.Bind(cfg, this)
        this.presenterTimerFn := PresenterTimerTick.Bind(cfg, this)
        this.streamTimerFn := PollStreamStatus.Bind(cfg, this)
        this.autoDodgeTimerFn := AutoDodgeTick.Bind(cfg, this)
        this.obsTimerFn := ConnectToOBS.Bind(cfg, this)
        this.relayTimerFn := ConnectHostInternetRelay.Bind(cfg, this)
        this.sceneMarqueeTimerFn := SceneMarqueeTick.Bind(cfg, this)
        this.zoomTimerFn := ZoomStateMonitor.Bind(cfg, this)
        this.releaseSyncTimerFn := ReleaseSyncLock.Bind(this)
        this.refreshHudFn := RefreshHudAppearance.Bind(cfg, this)

        this.ComputeDimensions(cfg)
    }

    StopAllTimers() {
        static timerProps := [
            "dragTimerFn", "breathTimerFn", "_muteAnimTimerFn", "voiceMeterTimerFn", "mutedVoiceTimerFn",
            "coreAudioWatchdogFn", "safetyWatchdogFn", "recTimerFn", "presenterTimerFn",
            "streamTimerFn", "autoDodgeTimerFn", "obsTimerFn", "relayTimerFn",
            "sceneMarqueeTimerFn", "zoomTimerFn", "releaseSyncTimerFn", "autoProfileTimerFn",
            "_optimisticTimerFn", "_brbCountdownTimerFn", "sceneResetWatchdogFn", "zOrderWatchdogTimerFn",
            "sceneResetRestoreTimerFn", "sceneResetVerifyTimerFn", "freezeMonitorTimerFn"
        ]
        stopped := 0
        for _, prop in timerProps {
            if (this.HasOwnProp(prop) && IsObject(this.%prop%)) {
                try SetTimer(this.%prop%, 0)
                stopped += 1
            }
        }
        this._recTimerRunning := false
        this._streamTimerRunning := false
        if (IsSet(ShutdownSceneFreezeMonitor))
            try ShutdownSceneFreezeMonitor(this)
        if (IsSet(DismissMicNoSignalBanner))
            try DismissMicNoSignalBanner(this)
        if (IsSet(HidePrimaryVersionMismatchBanner))
            try HidePrimaryVersionMismatchBanner(this)
        if (IsSet(CancelPillTapTimers))
            try CancelPillTapTimers(this)
        if (IsSet(CloseStreamDetailsPopover))
            try CloseStreamDetailsPopover(this)
        return stopped
    }

    ComputeDimensions(cfg) {
        cLive := (IsObject(cfg) && cfg.HasOwnProp("CustomLiveHex")) ? cfg.CustomLiveHex : "107C10"
        cMuted := (IsObject(cfg) && cfg.HasOwnProp("CustomMutedHex")) ? cfg.CustomMutedHex : "C42B1C"
        this.colors := UIConstants.GetColorPalette(cfg.HasOwnProp("HudColorPreset") ? cfg.HudColorPreset : "Standard", cLive, cMuted)
        this.colors.bitrateOff := UIConstants.COLOR_BITRATE_OFF
        this.colors.bitrateBorderOff := UIConstants.RgbHexToBgrInt(UIConstants.COLOR_BITRATE_OFF)
        this.colors.bitrateIconOff := UIConstants.ICON_BITRATE_OFF
        this.colors.bitrateHealthy := UIConstants.COLOR_BITRATE_HEALTHY
        this.colors.bitrateBorderHealthy := UIConstants.RgbHexToBgrInt(UIConstants.COLOR_BITRATE_HEALTHY)
        this.colors.bitrateIconHealthy := UIConstants.ICON_BITRATE_HEALTHY
        this.colors.bitrateDegraded := UIConstants.COLOR_BITRATE_DEGRADED
        this.colors.bitrateBorderDegraded := UIConstants.RgbHexToBgrInt(UIConstants.COLOR_BITRATE_DEGRADED)
        this.colors.bitrateIconDegraded := UIConstants.ICON_BITRATE_DEGRADED
        this.colors.bitrateCritical := UIConstants.COLOR_BITRATE_CRITICAL
        this.colors.bitrateBorderCritical := UIConstants.RgbHexToBgrInt(UIConstants.COLOR_BITRATE_CRITICAL)
        this.colors.bitrateIconCritical := UIConstants.ICON_BITRATE_CRITICAL
        this.baseWidth := Round((cfg.ShowText ? UIConstants.BASE_WIDTH_TEXT : UIConstants.BASE_WIDTH_ICON) * cfg.IndicatorScale)
        this.baseHeight := Round(UIConstants.BASE_HEIGHT * cfg.IndicatorScale)
        this.hudGap := Max(UIConstants.MIN_HUD_GAP, Round(UIConstants.HUD_GAP * cfg.IndicatorScale))
        this.zoomRowHeight := Round(UIConstants.ROW_ZOOM_HEIGHT * cfg.IndicatorScale)
        this.recHeight := Round(UIConstants.REC_HEIGHT * cfg.IndicatorScale)
        this.row3Height := Round(UIConstants.ROW3_HEIGHT * cfg.IndicatorScale)
        this.row4Height := Round(UIConstants.ROW4_HEIGHT * cfg.IndicatorScale)

        this.iconSize := Max(1, Round(UIConstants.MIC_ICON_SIZE * cfg.IndicatorScale))
        this.textSize := Max(1, Round(UIConstants.MIC_TEXT_SIZE * cfg.IndicatorScale))
        this.subIconSize := Max(1, Round(UIConstants.SUB_ICON_SIZE * cfg.IndicatorScale))
        this.subTextSize := Max(1, Round(UIConstants.SUB_TEXT_SIZE * cfg.IndicatorScale))
        this.miniTextSize := Max(1, Round(UIConstants.MINI_TEXT_SIZE * cfg.IndicatorScale))

        ; Layer 2: Dedicated Zoom layer (ChatGui + ZoomRecGui)
        showZChat := (!IsObject(cfg) || !cfg.HasOwnProp("ShowZoomChatHud") || cfg.ShowZoomChatHud)
        showZRec := (!IsObject(cfg) || !cfg.HasOwnProp("ShowZoomRecHud") || cfg.ShowZoomRecHud)
        if (showZChat && !showZRec) {
            this.chatW := this.baseWidth
            this.zoomRecW := 0
        } else if (!showZChat && showZRec) {
            this.chatW := 0
            this.zoomRecW := this.baseWidth
        } else {
            minChatW := Round((this.baseWidth - this.hudGap) * UIConstants.ZOOM_CHAT_WIDTH_RATIO)
            this.chatW := minChatW
            this.zoomRecW := Max(UIConstants.MIN_TEXT_WIDTH, this.baseWidth - this.hudGap - this.chatW)
        }

        ; Layer 3: OBS Recording + Virtual Camera (RecGui + VCamGui)
        minRecW := Round((this.baseWidth - this.hudGap) * UIConstants.REC_WIDTH_RATIO)
        vcIconW := Round(UIConstants.VCAM_ICON_W * cfg.IndicatorScale)
        vcIconX := Round(UIConstants.VCAM_ICON_X * cfg.IndicatorScale)
        vcGap := Round(UIConstants.LABEL_GAP_X * cfg.IndicatorScale)
        minVCamW := cfg.ShowText ? (vcIconX + vcIconW + vcGap + Gdip.MeasureTextWidth("VCAM", "Segoe UI", this.subTextSize, 1) + vcIconX) : Round((this.baseWidth - this.hudGap) * (1.0 - UIConstants.REC_WIDTH_RATIO))
        if (cfg.ShowText && (!cfg.HasOwnProp("ShowRecTimer") || cfg.ShowRecTimer) && (this.obsRecState != 0 || this.recState != 0)) {
            rIconW := Round(UIConstants.REC_ICON_W * cfg.IndicatorScale)
            rIconX := Round(UIConstants.REC_ICON_X * cfg.IndicatorScale)
            rGap := Round(UIConstants.LABEL_GAP_X * cfg.IndicatorScale)
            obsSt := (this.obsRecState != 0) ? this.obsRecState : this.recState
            obsSec := (this.obsRecState != 0) ? this.obsRecElapsedSec : this.recElapsedSec
            rSampleTxt := ((obsSt == 2) ? "PAUSED " : "REC ") FormatElapsedShort(obsSec)
            reqRecW := rIconX + rIconW + rGap + Gdip.MeasureTextWidth(rSampleTxt, "Segoe UI", this.subTextSize, 1) + rIconX
            maxRecW := Max(minRecW, this.baseWidth - this.hudGap - minVCamW)
            this.recW := Min(maxRecW, Max(minRecW, reqRecW))
        } else {
            this.recW := Min(Max(minRecW, 1), Max(1, this.baseWidth - this.hudGap - minVCamW))
        }
        this.vcamW := Max(UIConstants.MIN_TEXT_WIDTH, this.baseWidth - this.hudGap - this.recW)

        ; Layer 4: Studio + Freeze Filter + Scene
        ;   Text Mode (168px flush):  [STD 32px] + 4 + [FRZ 44px] + 4 + [Scene 84px] = 168px exact
        ;   Icon-Only (80px 2-row):   Upper [STD 38px] + 4 + [FRZ 38px] = 80px above Lower [Scene 80px]
        showStdScn := (!IsObject(cfg) || !cfg.HasOwnProp("ShowRow3StudioSceneHud") || cfg.ShowRow3StudioSceneHud)
        showFrz := (IsObject(cfg) && cfg.HasOwnProp("ShowFreezeHud") && cfg.ShowFreezeHud)
        if (!this.HasOwnProp("FreezeGui"))
            this.FreezeGui := ""
        if (!this.HasOwnProp("freezeFilterAvailable"))
            this.freezeFilterAvailable := false
        if (!this.HasOwnProp("freezeFilterEnabled"))
            this.freezeFilterEnabled := false
        if (!this.HasOwnProp("freezeFilterSource"))
            this.freezeFilterSource := ""
        if (!this.HasOwnProp("freezeFilterName"))
            this.freezeFilterName := ""
        if (!this.HasOwnProp("freezeFilterTargets"))
            this.freezeFilterTargets := []
        if (!this.HasOwnProp("freezeHoldProgress"))
            this.freezeHoldProgress := 0.0
        if (!this.HasOwnProp("freezeHoldStage"))
            this.freezeHoldStage := 0

        this.row3SubGap := Max(UIConstants.MIN_HUD_GAP, Round(4 * cfg.IndicatorScale))
        this.row3OffsetX := 0
        this.row3TwoRow := false

        if (showStdScn && showFrz) {
            this.row3Gap := Max(UIConstants.MIN_HUD_GAP, Round(4 * cfg.IndicatorScale))
            if (cfg.ShowText) {
                this.studioW := Round(32 * cfg.IndicatorScale)
                this.freezeW := Round(44 * cfg.IndicatorScale)
                this.sceneW := Max(UIConstants.MIN_TEXT_WIDTH, this.baseWidth - 2 * this.row3Gap - this.studioW - this.freezeW)
            } else {
                this.row3TwoRow := true
                this.studioW := Round((this.baseWidth - this.row3Gap) / 2.0)
                this.freezeW := Max(UIConstants.MIN_TEXT_WIDTH, this.baseWidth - this.row3Gap - this.studioW)
                this.sceneW := this.baseWidth
            }
        } else if (showFrz && !showStdScn) {
            this.row3Gap := this.hudGap
            this.studioW := 0
            this.sceneW := 0
            this.freezeW := this.baseWidth
        } else {
            this.row3Gap := this.hudGap
            this.freezeW := 0
            minStudioW := Round((this.baseWidth - this.hudGap) * UIConstants.STUDIO_WIDTH_RATIO)
            if (cfg.ShowText) {
                stIconW := Round(UIConstants.STUDIO_ICON_W * cfg.IndicatorScale)
                stIconX := Round(UIConstants.STUDIO_ICON_X * cfg.IndicatorScale)
                stGap := Round(UIConstants.LABEL_GAP_X * cfg.IndicatorScale)
                stTextSize := Max(1, Round(UIConstants.STUDIO_TEXT_SIZE * cfg.IndicatorScale))
                reqStudioW := stIconX + stIconW + stGap + Gdip.MeasureTextWidth("STUDIO", "Segoe UI", stTextSize, 1) + stIconX
                this.studioW := Max(minStudioW, reqStudioW)
            } else {
                this.studioW := minStudioW
            }
            this.sceneW := Max(UIConstants.MIN_TEXT_WIDTH, this.baseWidth - this.hudGap - this.studioW)
        }

        ; Layer 5: Streaming + Live Bitrate (StreamGui + BitrateGui)
        minStreamW := Round((this.baseWidth - this.hudGap) * UIConstants.STREAM_WIDTH_RATIO)
        if (cfg.ShowText) {
            strmIconW := Round(UIConstants.STREAM_ICON_W * cfg.IndicatorScale)
            strmIconX := Round(UIConstants.STREAM_ICON_X * cfg.IndicatorScale)
            strmGap := Round(UIConstants.LABEL_GAP_X * cfg.IndicatorScale)
            strmSampleTxt := (this.streamState == 2) ? "WARN" : ((this.streamState == 1) ? "LIVE" : "OFF")
            reqStreamW := strmIconX + strmIconW + strmGap + Gdip.MeasureTextWidth(strmSampleTxt, "Segoe UI", this.subTextSize, 1) + strmIconX
            brIconW := Round(UIConstants.BITRATE_ICON_W * cfg.IndicatorScale)
            brIconX := Round(UIConstants.BITRATE_ICON_X * cfg.IndicatorScale)
            minBitrateW := brIconX + brIconW + strmGap + Gdip.MeasureTextWidth("8,888k", "Segoe UI", this.subTextSize, 1) + brIconX
            maxStreamW := Max(minStreamW, this.baseWidth - this.hudGap - minBitrateW)
            this.streamW := Min(maxStreamW, Max(minStreamW, reqStreamW))
        } else {
            this.streamW := minStreamW
        }
        this.bitrateW := Max(UIConstants.MIN_TEXT_WIDTH, this.baseWidth - this.hudGap - this.streamW)

        extraZoom := (cfg.ShowExtraHuds && (!cfg.HasOwnProp("ShowZoomLayerHud") || cfg.ShowZoomLayerHud) && (showZChat || showZRec))
        extraRow2 := (cfg.ShowExtraHuds && cfg.EnableWS && cfg.ShowRow2RecChatHud)
        extraRow3 := (cfg.ShowExtraHuds && cfg.EnableWS && cfg.ShowRow3StudioSceneHud)
        extraRow4 := (cfg.ShowExtraHuds && cfg.EnableWS && (!cfg.HasOwnProp("ShowStreamHud") || cfg.ShowStreamHud))
        if (IsSet(GetHudTierFlags)) {
            tierFlags := GetHudTierFlags(cfg)
            extraZoom := tierFlags.HasOwnProp("rowZoom") ? tierFlags.rowZoom : extraZoom
            extraRow2 := tierFlags.row2, extraRow3 := tierFlags.row3, extraRow4 := tierFlags.row4
        }
        maxRowW := this.baseWidth
        extraTopPad := (extraZoom ? (this.zoomRowHeight + this.hudGap) : 0) + (extraRow2 ? (this.recHeight + this.hudGap) : 0) + (extraRow3 ? (this.row3Height + this.hudGap) : 0) + (extraRow4 ? (this.row4Height + this.hudGap) : 0)

        rawX := cfg.savedX
        rawY := cfg.savedY
        if (rawX = "Default" || rawY = "Default" || !IsInteger(rawX) || !IsInteger(rawY)) {
            MonitorGetWorkArea(1, &Left, &Top, &Right, &Bottom)
            stackTopPad := UIConstants.SCREEN_MIN_PAD + extraTopPad
            this.savedX := Max(Left + UIConstants.SCREEN_MIN_PAD, Right - maxRowW - UIConstants.SCREEN_MARGIN_X)
            this.savedY := Max(Top + stackTopPad, Bottom - this.baseHeight - UIConstants.SCREEN_MARGIN_Y)
        } else {
            sx := Integer(rawX)
            sy := Integer(rawY)
            vLeft := SysGet(76), vTop := SysGet(77)
            vRight := vLeft + SysGet(78), vBottom := vTop + SysGet(79)
            this.savedX := Max(vLeft, Min(sx, vRight - maxRowW))
            this.savedY := Max(vTop + extraTopPad, Min(sy, vBottom - this.baseHeight))
        }
        ComputeSecondaryMicLayout(cfg, this)
    }
}

SetTrayCheck(itemText, enabled) {
    if (enabled)
        A_TrayMenu.Check(itemText)
    else
        A_TrayMenu.Uncheck(itemText)
}

GetTestAlertCatalog() {
    return [
        { label: "Feed Frozen",         category: "feed_health",     accent: "F59E0B", msg: "[TEST] Feed Frozen — Main Camera static frame detected" },
        { label: "Feed Corrupted",      category: "feed_health",     accent: "EF4444", msg: "[TEST] Feed Corrupted — Capture signal glitch detected" },
        { label: "System Mic Muted (OS)", category: "os_mic_muted",  accent: "D946EF", msg: "[TEST] System Microphone Muted (Windows/Hardware) — OBS & Zoom cannot hear your mic", primaryOnly: true },
        { label: "Mic Muted (Voice)",   category: "mic_muted_voice", accent: "F59E0B", msg: "[TEST] You're on mute — mic signal detected" },
        { label: "Dead-Air Mic",        category: "dead_air_mic",    accent: "EF4444", msg: "[TEST] No mic audio signal while unmuted" },
        { label: "Audio Clipping",      category: "audio_clipping",  accent: "EF4444", msg: "[TEST] Audio clipping detected — lower mic gain" },
        { label: "Recording Paused",    category: "rec_reminder",    accent: "F59E0B", msg: "[TEST] OBS Recording is still paused while speaking" },
        { label: "Stage Nudge",         category: "stage_nudges",    accent: "38BDF8", msg: "[TEST] Stage Nudge — 2 min left, wrap up cleanly" },
        { label: "Stage Timer Warning", category: "stage_timer",     accent: "F59E0B", msg: "[TEST] Stage Timer — 04:59 remaining" }
    ]
}

ResolveTestAlertSpec(alertLabel) {
    needle := StrLower(Trim(String(alertLabel)))
    cat := GetTestAlertCatalog()
    for _, item in cat {
        if (StrLower(item.label) = needle)
            return item
    }
    return cat[1]
}

_BundleJsonUnescape(s) {
    return IsSet(UnescapeJsonStr) ? UnescapeJsonStr(s) : s
}

_IsBundleSecretProp(prop) {
    pLow := StrLower(Trim(String(prop)))
    if (pLow = "")
        return true
    if (pLow = "obspassword" || pLow = "bridgetoken" || pLow = "sessiontoken" || pLow = "sessionpairingcode"
        || pLow = "internetpairingcode" || pLow = "kioskpin" || pLow = "relaysecret" || pLow = "pairingcode"
        || pLow = "deviceid" || pLow = "pairedhostuuid" || pLow = "hostuuid")
        return true
    return !!RegExMatch(pLow, "i)(password|token|secret|kioskpin|pairing|privatekey|deviceid|credential|cookie)")
}

ExportPreferencesJson(cfg, targetPath, appName := "PresenterSync", allowlistSpecs := "") {
    if (!IsObject(cfg) || targetPath = "")
        return { ok: false, path: targetPath, count: 0, error: "Invalid config or target path." }
    specs := IsObject(allowlistSpecs) ? allowlistSpecs : (cfg.HasMethod("GetProfileFieldSpecs") ? cfg.GetProfileFieldSpecs() : [])
    count := 0
    try {
        try FileDelete(targetPath)
        utc := FormatTime(A_NowUTC, "yyyy-MM-ddTHH:mm:ssZ")
        settingsJson := ""
        for spec in specs {
            ; Strict C3 double-check: explicit allowlist AND secret denylist (never exports any secret)
            if (_IsBundleSecretProp(spec.prop) || _IsBundleSecretProp(spec.key))
                continue
            if (!cfg.HasOwnProp(spec.prop))
                continue
            rawVal := cfg.%spec.prop%
            if (spec.kind = "bool")
                valToken := rawVal ? "true" : "false"
            else if (spec.kind = "int")
                valToken := String(IsInteger(rawVal) ? Integer(rawVal) : 0)
            else if (spec.kind = "float")
                valToken := String(IsNumber(rawVal) ? Number(rawVal) : 0.0)
            else
                valToken := '"' EscapeJsonStr(String(rawVal)) '"'
            settingsJson .= (count > 0 ? "," : "") . '`r`n    "' EscapeJsonStr(spec.prop) '": ' valToken
            count += 1
        }
        payload := '{"schemaVersion": 1, "schema": "PresenterSyncBundle_v1", "app": "' EscapeJsonStr(appName) '", "appVersion": "' EscapeJsonStr(UIConstants.APP_VERSION) '", "exportedAtUtc": "' utc '", "exportedUtc": "' utc '", "settings": {' settingsJson '`r`n  }`r`n}'
        FileAppend(payload, targetPath, "UTF-8")
        return { ok: true, path: targetPath, count: count, app: appName, error: "" }
    } catch as err {
        return { ok: false, path: targetPath, count: 0, error: err.Message }
    }
}

ImportPreferencesJson(cfg, state, sourcePath, expectedApp := "PresenterSync", allowlistSpecs := "") {
    if (!IsObject(cfg) || sourcePath = "" || !FileExist(sourcePath))
        return { ok: false, appliedCount: 0, ignoredSecrets: 0, error: "Preferences file not found." }
    specs := IsObject(allowlistSpecs) ? allowlistSpecs : (cfg.HasMethod("GetProfileFieldSpecs") ? cfg.GetProfileFieldSpecs() : [])
    applied := 0
    ignoredSecrets := 0
    try {
        raw := FileRead(sourcePath, "UTF-8")
        hasSchema := InStr(raw, '"schemaVersion"') || InStr(raw, "PresenterSyncBundle_v1")
        if (!hasSchema || !InStr(raw, '"settings"'))
            return { ok: false, appliedCount: 0, ignoredSecrets: 0, error: "Invalid preferences JSON schema." }
        if (RegExMatch(raw, '"app"\s*:\s*"([^"]+)"', &mApp)) {
            fileApp := Trim(mApp[1])
            if (fileApp != "" && StrLower(fileApp) != StrLower(expectedApp))
                return { ok: false, appliedCount: 0, ignoredSecrets: 0, error: "App mismatch: file is for '" fileApp "' (expected '" expectedApp "')." }
        }
        ; Count any hand-injected secret keys for audit telemetry (strictly ignored)
        for _, badKey in ["obsPassword", "sessionToken", "kioskPin", "relaySecret", "pairingCode", "internetPairingCode", "bridgeToken", "deviceId", "privateKey"] {
            if (RegExMatch(raw, 'i)"' badKey '"\s*:'))
                ignoredSecrets += 1
        }
        for spec in specs {
            if (_IsBundleSecretProp(spec.prop) || _IsBundleSecretProp(spec.key))
                continue
            patKey := '"' spec.prop '"\s*:\s*'
            if (spec.kind = "bool") {
                if (RegExMatch(raw, patKey '(true|false|1|0)', &m)) {
                    b := (m[1] = "true" || m[1] = "1")
                    cfg.%spec.prop% := b
                    cfg.WriteBool(spec.sec, spec.key, b)
                    applied += 1
                }
            } else if (spec.kind = "int") {
                if (RegExMatch(raw, patKey '(-?\d+)', &m)) {
                    iv := Integer(m[1])
                    cfg.%spec.prop% := iv
                    cfg.Write(spec.sec, spec.key, iv)
                    applied += 1
                }
            } else if (spec.kind = "float") {
                if (RegExMatch(raw, patKey '(-?\d+(?:\.\d+)?)', &m)) {
                    fv := Number(m[1])
                    cfg.%spec.prop% := fv
                    cfg.Write(spec.sec, spec.key, fv)
                    applied += 1
                }
            } else {
                if (RegExMatch(raw, patKey '"((?:[^"\\]|\\.)*)"', &m)) {
                    sv := _BundleJsonUnescape(m[1])
                    cfg.%spec.prop% := sv
                    cfg.Write(spec.sec, spec.key, sv)
                    applied += 1
                }
            }
        }
        if (cfg.HasMethod("BackupToFile"))
            try cfg.BackupToFile(true)
        if (IsObject(state)) {
            if (state.HasOwnProp("rebindHotkeysFn") && state.rebindHotkeysFn)
                try state.rebindHotkeysFn.Call()
            if (state.HasOwnProp("refreshHudFn") && state.refreshHudFn) {
                try state.refreshHudFn.Call()
            } else if (IsSet(RefreshHudAppearance) && (cfg is Config)) {
                try RefreshHudAppearance(cfg, state)
            }
            if (state.HasOwnProp("rebuildTrayFn") && state.rebuildTrayFn)
                try state.rebuildTrayFn.Call()
        }
        return { ok: true, appliedCount: applied, ignoredSecrets: ignoredSecrets, error: "" }
    } catch as err {
        return { ok: false, appliedCount: 0, ignoredSecrets: ignoredSecrets, error: err.Message }
    }
}

ExportPortableSettingsBundle(cfg, targetPath, includeSecrets := false) {
    if (!IsObject(cfg) || targetPath = "")
        return { ok: false, path: targetPath, count: 0, error: "Invalid config or target path." }
    isIni := (StrLower(SubStr(targetPath, -4)) = ".ini")
    if (!isIni)
        return ExportPreferencesJson(cfg, targetPath, "PresenterSync")
    specs := cfg.GetProfileFieldSpecs()
    count := 0
    try {
        try FileDelete(targetPath)
        IniWrite("PresenterSyncBundle_v1", targetPath, "Bundle", "Schema")
        IniWrite(UIConstants.APP_VERSION, targetPath, "Bundle", "AppVersion")
        for spec in specs {
            if (_IsBundleSecretProp(spec.prop) || _IsBundleSecretProp(spec.key))
                continue
            if (!cfg.HasOwnProp(spec.prop))
                continue
            val := cfg.%spec.prop%
            if (spec.kind = "bool")
                val := val ? 1 : 0
            IniWrite(String(val), targetPath, spec.sec, spec.key)
            count += 1
        }
        return { ok: true, path: targetPath, count: count, error: "" }
    } catch as err {
        return { ok: false, path: targetPath, count: 0, error: err.Message }
    }
}

ImportPortableSettingsBundle(cfg, state, sourcePath) {
    if (!IsObject(cfg) || sourcePath = "" || !FileExist(sourcePath))
        return { ok: false, appliedCount: 0, error: "Bundle file not found." }
    raw := FileRead(sourcePath, "UTF-8")
    isIni := (StrLower(SubStr(sourcePath, -4)) = ".ini") || RegExMatch(LTrim(raw), "^\[")
    if (!isIni)
        return ImportPreferencesJson(cfg, state, sourcePath, "PresenterSync")
    specs := cfg.GetProfileFieldSpecs()
    applied := 0
    try {
        for spec in specs {
            if (_IsBundleSecretProp(spec.prop) || _IsBundleSecretProp(spec.key))
                continue
            v := IniRead(sourcePath, spec.sec, spec.key, "__MISSING__")
            if (v = "__MISSING__")
                continue
            if (spec.kind = "bool") {
                b := (StrLower(Trim(v)) = "1" || StrLower(Trim(v)) = "true" || StrLower(Trim(v)) = "yes")
                cfg.%spec.prop% := b
                cfg.WriteBool(spec.sec, spec.key, b)
            } else if (spec.kind = "int") {
                if (!IsInteger(v))
                    continue
                iv := Integer(v)
                cfg.%spec.prop% := iv
                cfg.Write(spec.sec, spec.key, iv)
            } else if (spec.kind = "float") {
                if (!IsNumber(v))
                    continue
                fv := Number(v)
                cfg.%spec.prop% := fv
                cfg.Write(spec.sec, spec.key, fv)
            } else {
                cfg.%spec.prop% := v
                cfg.Write(spec.sec, spec.key, v)
            }
            applied += 1
        }
        try cfg.BackupToFile(true)
        if (IsObject(state)) {
            if (state.HasOwnProp("rebindHotkeysFn") && state.rebindHotkeysFn)
                try state.rebindHotkeysFn.Call()
            if (state.HasOwnProp("refreshHudFn") && state.refreshHudFn) {
                try state.refreshHudFn.Call()
            } else if (IsSet(RefreshHudAppearance) && (cfg is Config)) {
                try RefreshHudAppearance(cfg, state)
            }
            if (state.HasOwnProp("rebuildTrayFn") && state.rebuildTrayFn)
                try state.rebuildTrayFn.Call()
        }
        return { ok: true, appliedCount: applied, error: "" }
    } catch as err {
        return { ok: false, appliedCount: 0, error: err.Message }
    }
}

PromptKioskPinModal(promptText, title := "PresenterSync Kiosk Lock", allowEmpty := false, modalTestFn := "", isPassword := true, defaultVal := "") {
    if (IsObject(modalTestFn))
        return modalTestFn.Call(promptText, title, allowEmpty)
    if (IsSet(Theme) && Theme.HasMethod("AcquireSuspend"))
        Theme.AcquireSuspend()
    g := Gui("+AlwaysOnTop -MinimizeBox -MaximizeBox", title)
    g.MarginX := 18
    g.MarginY := 14
    if (IsSet(Theme) && Theme.HasMethod("ApplyToWindow"))
        Theme.ApplyToWindow(g)
    g.SetFont("s9 w600", IsSet(Theme) ? Theme.UiFont : "Segoe UI")
    lbl := g.Add("Text", "xm w300", promptText)
    if (IsSet(Theme) && Theme.HasMethod("RegisterControl"))
        Theme.RegisterControl(g, lbl, "Text")
    g.SetFont("s10 w400", IsSet(Theme) ? Theme.UiFont : "Segoe UI")
    edOpts := isPassword ? "xm y+8 w300 Password" : "xm y+8 w300"
    ed := g.Add("Edit", edOpts, defaultVal)
    if (IsSet(Theme) && Theme.HasMethod("RegisterControl"))
        Theme.RegisterControl(g, ed, "Edit")
    btnOk := g.Add("Button", "xm y+14 w144 h30 Default", "OK")
    btnCancel := g.Add("Button", "x+12 yp w144 h30", "Cancel")
    if (IsSet(Theme) && Theme.HasMethod("RegisterControl")) {
        Theme.RegisterControl(g, btnOk, "Button", "accent")
        Theme.RegisterControl(g, btnCancel, "Button")
    }
    res := { Result: "Cancel", Value: "" }
    done := false
    FinishPin(okFlag, *) {
        if (done)
            return
        done := true
        res := { Result: okFlag ? "OK" : "Cancel", Value: okFlag ? ed.Value : "" }
        try g.Destroy()
    }
    btnOk.OnEvent("Click", (*) => FinishPin(true))
    btnCancel.OnEvent("Click", (*) => FinishPin(false))
    g.OnEvent("Close", (*) => FinishPin(false))
    g.OnEvent("Escape", (*) => FinishPin(false))
    if (IsSet(ProtectWindowFromCapture)) {
        try ProtectWindowFromCapture(g.Hwnd)
    } else if (IsSet(ApplyWindowCaptureAffinity)) {
        try ApplyWindowCaptureAffinity(g.Hwnd)
    }
    if (IsSet(WindowFit))
        WindowFit.Show(g, "AutoSize Center")
    else
        g.Show("AutoSize Center")
    ed.Focus()
    WinWaitClose("ahk_id " g.Hwnd)
    if (IsSet(Theme) && Theme.HasMethod("ReleaseSuspend"))
        Theme.ReleaseSuspend()
    return res
}

PromptThemedTextModal(promptText, title := "PresenterSync", defaultVal := "", modalTestFn := "") {
    return PromptKioskPinModal(promptText, title, false, modalTestFn, false, defaultVal)
}

OpenSetClearKioskPinDialog(cfg, state := "", modalTestFn := "") {
    if (!IsObject(cfg))
        return false
    curPin := cfg.HasOwnProp("KioskPin") ? Trim(String(cfg.KioskPin)) : ""
    if (curPin != "") {
        vRes := PromptKioskPinModal("Enter current Kiosk PIN to modify or clear it:", "Verify Kiosk PIN", false, modalTestFn)
        if (!IsObject(vRes) || vRes.Result != "OK" || Trim(String(vRes.Value)) !== curPin) {
            if (IsSet(ShowCaptureSafeMicroToast))
                try ShowCaptureSafeMicroToast("Incorrect Kiosk PIN", 2000)
            return false
        }
    }
    nRes := PromptKioskPinModal("Enter new Kiosk PIN (leave blank to remove Kiosk Lock):", "Set / Clear Kiosk PIN", true, modalTestFn)
    if (!IsObject(nRes) || nRes.Result != "OK")
        return false
    newPin := Trim(String(nRes.Value))
    cfg.KioskPin := newPin
    try cfg.Write("Settings", "KioskPin", newPin)
    if (IsSet(ShowCaptureSafeMicroToast))
        try ShowCaptureSafeMicroToast(newPin = "" ? "Kiosk PIN cleared — Settings unlocked" : "Kiosk PIN saved (Settings locked)", 2500)
    return true
}

GetSceneResetDelayMs(cfg := "") {
    raw := (IsObject(cfg) && cfg.HasOwnProp("SceneResetDelayMs") && IsInteger(cfg.SceneResetDelayMs))
        ? Integer(cfg.SceneResetDelayMs)
        : UIConstants.DEFAULT_SCENE_RESET_DELAY_MS
    return Max(50, Min(1500, raw))
}

NormalizeSemVer(verStr) {
    s := LTrim(Trim(String(verStr)), "vV")
    if (s = "")
        return ""
    s := RegExReplace(s, "[-+].*$", "")
    parts := StrSplit(s, ".")
    if (parts.Length == 0 || !IsInteger(Trim(parts[1])))
        return ""
    maj := Max(0, Integer(Trim(parts[1])))
    min := (parts.Length >= 2 && IsInteger(Trim(parts[2]))) ? Max(0, Integer(Trim(parts[2]))) : 0
    pat := (parts.Length >= 3 && IsInteger(Trim(parts[3]))) ? Max(0, Integer(Trim(parts[3]))) : 0
    return maj "." min "." pat
}

CompareNormalizedSemVer(verA, verB) {
    nA := NormalizeSemVer(verA)
    nB := NormalizeSemVer(verB)
    if (nA = "" || nB = "")
        return 0
    pA := StrSplit(nA, "."), pB := StrSplit(nB, ".")
    Loop 3 {
        aNum := Integer(pA[A_Index]), bNum := Integer(pB[A_Index])
        if (aNum != bNum)
            return (aNum < bNum) ? -1 : 1
    }
    return 0
}

IsAppVersionMismatch(verA, verB) {
    nA := NormalizeSemVer(verA)
    nB := NormalizeSemVer(verB)
    if (nA = "" || nB = "")
        return false
    return (nA != nB)
}

GetAllPillGestureSpecs(surface := "primary") {
    surf := StrLower(Trim(String(surface)))
    if (surf = "remote") {
        return [
            { key: "mic", prefix: "Mic", label: "Mute Pill (Remote)", hint: "All gestures default to Off on Windows Remote (opt-in only). Drag always cancels hold." },
            { key: "scene", prefix: "Scene", label: "Scene Pill (Optional)", hint: "Reset Staged Preview Scene requires Studio Mode and skips live Program sources." }
        ]
    }
    return [
        { key: "mic", prefix: "Mic", label: "Layer 1: Mic / Mute Pill", hint: "Single Tap toggles mute (0ms when Double Tap is Off). Drag always cancels hold." },
        { key: "chat", prefix: "Chat", label: "Layer 2: Zoom Chat Pill", hint: "Focus conferencing window or clear unread chat count safely." },
        { key: "zoomrec", prefix: "ZoomRec", label: "Layer 2: Zoom Recording Pill", hint: "Reliable Zoom hooks only (Focus / Start-Stop / Pause Rec via active Zoom window)." },
        { key: "rec", prefix: "Rec", label: "Layer 3: OBS Recording Pill", hint: "Pause/Resume safely ignores when OBS is idle; keep Stop on Long/Really Long Press." },
        { key: "vcam", prefix: "VCam", label: "Layer 3: OBS Virtual Camera Pill", hint: "Toggle, start, or stop OBS Virtual Camera." },
        { key: "studio", prefix: "Studio", label: "Layer 4: Studio Mode Pill", hint: "Default 0.6s Long Press guards against accidental Studio Mode toggles." },
        { key: "freeze", prefix: "Freeze", label: "Layer 4: OBS Freeze Filter Pill", hint: "Default 0.6s Long Press toggles active Freeze Filter; mid-hold scene switch cancels." },
        { key: "scene", prefix: "Scene", label: "Layer 4: OBS Scene Pill", hint: "Reset Staged Preview Scene requires Studio Mode and skips live Program sources." },
        { key: "stream", prefix: "Stream", label: "Layer 5: OBS Stream Pill", hint: "Keep Single Tap on Stream Popover; place Start/Stop Stream on Long/Really Long Press." },
        { key: "bitrate", prefix: "Bitrate", label: "Layer 5: Live Bitrate Pill", hint: "Single Tap opens/closes the live Streaming Telemetry details popover." }
    ]
}

GetPillGesturePrefix(pillKind) {
    static mapPref := Map(
        "mic", "Mic",
        "chat", "Chat",
        "zoomrec", "ZoomRec",
        "rec", "Rec",
        "vcam", "VCam",
        "studio", "Studio",
        "freeze", "Freeze",
        "scene", "Scene",
        "stream", "Stream",
        "bitrate", "Bitrate"
    )
    pk := StrLower(Trim(String(pillKind)))
    return mapPref.Has(pk) ? mapPref[pk] : "Scene"
}

GetAllowedPillGestureActions(pillKind) {
    pk := StrLower(Trim(String(pillKind)))
    if (pk = "mic")
        return ["Off", "ToggleMute", "MuteOnly", "UnmuteOnly", "UnmuteOsMic", "ResetActiveScene"]
    if (pk = "chat")
        return ["Off", "FocusConfApp", "ClearUnreadChat", "OpenQuickMenu"]
    if (pk = "zoomrec")
        return ["Off", "FocusConfApp", "ToggleConfRec", "PauseConfRec", "OpenQuickMenu"]
    if (pk = "rec")
        return ["Off", "StartRec", "PauseResumeRec", "StopRec", "ToggleRec", "MarkEditPoint"]
    if (pk = "vcam")
        return ["Off", "ToggleVCam", "StartVCam", "StopVCam"]
    if (pk = "studio")
        return ["Off", "ToggleStudioMode", "EnableStudioMode", "DisableStudioMode"]
    if (pk = "freeze")
        return ["Off", "ToggleFreezeFilter", "EnableFreezeFilter", "DisableFreezeFilter"]
    if (pk = "stream")
        return ["Off", "ToggleStreamPopover", "StartStream", "StopStream"]
    if (pk = "bitrate")
        return ["Off", "ToggleStreamPopover"]
    return ["Off", "TransitionScene", "OpenSceneMenu", "ResetActiveScene", "ResetStagedScene"]
}

GetPillGestureDisplayLabel(actionId) {
    static labels := Map(
        "Off", "Off (Ignore)",
        "ToggleMute", "Toggle Mute",
        "MuteOnly", "Mute Mic Only",
        "UnmuteOnly", "Unmute Mic Only",
        "UnmuteOsMic", "Unmute System Mic (Windows)",
        "FocusConfApp", "Focus Conferencing Window",
        "ClearUnreadChat", "Clear Unread Chat Badge",
        "ToggleConfRec", "Toggle Zoom Recording (Alt+R)",
        "PauseConfRec", "Pause / Resume Zoom Rec (Alt+P)",
        "OpenQuickMenu", "Open Tray Quick Menu",
        "StartRec", "Start OBS Recording",
        "PauseResumeRec", "Pause / Resume Rec (Active Only)",
        "StopRec", "Stop OBS Recording",
        "ToggleRec", "Start / Pause Recording",
        "MarkEditPoint", "Mark Edit Point / Chapter",
        "ToggleVCam", "Toggle Virtual Camera",
        "StartVCam", "Start Virtual Camera",
        "StopVCam", "Stop Virtual Camera",
        "ToggleStudioMode", "Toggle Studio Mode",
        "EnableStudioMode", "Enable Studio Mode",
        "DisableStudioMode", "Disable Studio Mode",
        "TransitionScene", "Transition Scene",
        "OpenSceneMenu", "Open Scene Switcher",
        "ResetActiveScene", "Reset Active OBS Source",
        "ResetStagedScene", "Reset Staged Preview Scene",
        "ToggleFreezeFilter", "Toggle Freeze Filter",
        "EnableFreezeFilter", "Enable Freeze Filter",
        "DisableFreezeFilter", "Disable Freeze Filter",
        "ToggleStreamPopover", "Toggle Stream Telemetry Popover",
        "StartStream", "Start OBS Stream",
        "StopStream", "Stop OBS Stream"
    )
    return labels.Has(actionId) ? labels[actionId] : actionId
}

NormalizePillGestureAction(pillKind, rawVal, defaultVal := "Off") {
    clean := StrLower(Trim(String(rawVal)))
    if (clean = "" || clean = "none" || clean = "off" || clean = "ignore")
        return "Off"
    for _, act in GetAllowedPillGestureActions(pillKind) {
        if (StrLower(act) = clean)
            return act
    }
    return defaultVal
}

GetDefaultPillGestureForKey(pillKind, surface := "primary") {
    surf := StrLower(Trim(String(surface)))
    if (surf = "remote")
        return { single: "Off", double: "Off", long: "Off", veryLong: "Off" }
    pk := StrLower(Trim(String(pillKind)))
    if (pk = "mic")
        return { single: "ToggleMute", double: "Off", long: "Off", veryLong: "Off" }
    if (pk = "chat" || pk = "zoomrec")
        return { single: "FocusConfApp", double: "Off", long: "Off", veryLong: "Off" }
    if (pk = "rec")
        return { single: "Off", double: "Off", long: "PauseResumeRec", veryLong: "StopRec" }
    if (pk = "vcam")
        return { single: "ToggleVCam", double: "Off", long: "Off", veryLong: "Off" }
    if (pk = "studio")
        return { single: "Off", double: "Off", long: "ToggleStudioMode", veryLong: "Off" }
    if (pk = "freeze")
        return { single: "Off", double: "Off", long: "ToggleFreezeFilter", veryLong: "Off" }
    if (pk = "stream" || pk = "bitrate")
        return { single: "ToggleStreamPopover", double: "Off", long: "Off", veryLong: "Off" }
    return { single: "Off", double: "Off", long: "TransitionScene", veryLong: "ResetActiveScene" }
}

GetDefaultPillGestures(surface := "primary") {
    surf := StrLower(Trim(String(surface)))
    if (surf = "remote") {
        return Map(
            "MicSingleTapAction", "Off", "MicDoubleTapAction", "Off", "MicLongPressAction", "Off", "MicVeryLongPressAction", "Off",
            "RecSingleTapAction", "Off", "RecDoubleTapAction", "Off", "RecLongPressAction", "Off", "RecVeryLongPressAction", "Off",
            "SceneSingleTapAction", "Off", "SceneDoubleTapAction", "Off", "SceneLongPressAction", "Off", "SceneVeryLongPressAction", "Off"
        )
    }
    out := Map()
    for _, sp in GetAllPillGestureSpecs("primary") {
        d := GetDefaultPillGestureForKey(sp.key, "primary")
        out[sp.prefix "SingleTapAction"] := d.single
        out[sp.prefix "DoubleTapAction"] := d.double
        out[sp.prefix "LongPressAction"] := d.long
        out[sp.prefix "VeryLongPressAction"] := d.veryLong
    }
    return out
}

ResolvePillGestureMapping(cfg, pillKind, surface := "primary") {
    pk := StrLower(Trim(String(pillKind)))
    pref := GetPillGesturePrefix(pk)
    d := GetDefaultPillGestureForKey(pk, surface)
    return {
        single: (IsObject(cfg) && cfg.HasOwnProp(pref "SingleTapAction")) ? NormalizePillGestureAction(pk, cfg.%pref "SingleTapAction"%, d.single) : d.single,
        double: (IsObject(cfg) && cfg.HasOwnProp(pref "DoubleTapAction")) ? NormalizePillGestureAction(pk, cfg.%pref "DoubleTapAction"%, d.double) : d.double,
        long: (IsObject(cfg) && cfg.HasOwnProp(pref "LongPressAction")) ? NormalizePillGestureAction(pk, cfg.%pref "LongPressAction"%, d.long) : d.long,
        veryLong: (IsObject(cfg) && cfg.HasOwnProp(pref "VeryLongPressAction")) ? NormalizePillGestureAction(pk, cfg.%pref "VeryLongPressAction"%, d.veryLong) : d.veryLong
    }
}

ResolvePillGestureAction(cfg, pillKind, gestureKind, surface := "primary") {
    m := ResolvePillGestureMapping(cfg, pillKind, surface)
    gk := StrLower(Trim(String(gestureKind)))
    if (gk = "single" || gk = "singletap" || gk = "tap")
        return m.single
    if (gk = "double" || gk = "doubletap")
        return m.double
    if (gk = "long" || gk = "longpress")
        return m.long
    if (gk = "verylong" || gk = "very_long" || gk = "verylongpress")
        return m.veryLong
    return "Off"
}

CancelPillTapTimers(state, pillKey := "") {
    if (!IsObject(state) || !state.HasOwnProp("_pillTapTimers") || !(state._pillTapTimers is Map))
        return
    if (pillKey != "") {
        if (state._pillTapTimers.Has(pillKey)) {
            ent := state._pillTapTimers[pillKey]
            if (IsObject(ent) && ent.HasOwnProp("timerFn") && IsObject(ent.timerFn))
                try SetTimer(ent.timerFn, 0)
            state._pillTapTimers.Delete(pillKey)
        }
        return
    }
    for _, ent in state._pillTapTimers {
        if (IsObject(ent) && ent.HasOwnProp("timerFn") && IsObject(ent.timerFn))
            try SetTimer(ent.timerFn, 0)
    }
    state._pillTapTimers.Clear()
}
#Include "%A_LineFile%\..\CaptureSafety.ahk"
#Include "%A_LineFile%\..\HudRenderer.ahk"
#Include "%A_LineFile%\..\SetupWizard.ahk"
#Include "%A_LineFile%\..\ControlCenter.ahk"
#Include "%A_LineFile%\..\SelfUpdater.ahk"

