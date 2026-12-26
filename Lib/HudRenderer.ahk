; ==============================================================================
; Module: HudRenderer.ahk
; Description: Layered GDI+ HUD rendering, Secondary Mic Pill, Animations, Snap & Auto-Dodge
; ==============================================================================
; --- HUD STATE SYNCHRONIZATION & APPEARANCE ---
GetCornerRadius(cfg, h) {
    sc := (IsObject(cfg) && cfg.HasOwnProp("IndicatorScale") && cfg.IndicatorScale > 0) ? Float(cfg.IndicatorScale) : 1.0
    halfH := Max(1.0, Float(h) / 2.0)
    style := "rounded"
    if (IsObject(cfg)) {
        hasExplicit := cfg.HasOwnProp("_cornerStyleExplicit") && cfg._cornerStyleExplicit
        if (cfg.HasOwnProp("CornerStyle") && Trim(String(cfg.CornerStyle)) != "") {
            style := NormalizeCornerStyle(cfg.CornerStyle)
            if (style = "rounded" && cfg.HasOwnProp("SleekCorners") && cfg.SleekCorners && !hasExplicit)
                style := "pill"
        } else if (cfg.HasOwnProp("SleekCorners") && cfg.SleekCorners) {
            style := "pill"
        }
    }
    if (style = "pill")
        return halfH
    if (style = "crisp")
        return Min(UIConstants.CORNER_RADIUS_CRISP * sc, Float(h) * 0.105, halfH)
    return Min(UIConstants.CORNER_RADIUS_DEFAULT * sc, Float(h) * 0.23, halfH)
}

IsHudSuppressed(cfg) {
    return !IsObject(cfg) || !cfg.ShowIndicator || (IsSet(HudSnake) && HudSnake.IsActive)
}

HasActiveHudAlert(state) {
    if (!IsObject(state))
        return false
    return (state.HasOwnProp("voiceWhileMuted") && state.voiceWhileMuted)
        || (state.HasOwnProp("deadMicWarn") && state.deadMicWarn)
        || (state.HasOwnProp("osMicMuted") && state.osMicMuted)
        || (state.HasOwnProp("osMicMutedDrift") && state.osMicMutedDrift)
        || (state.HasOwnProp("streamDropWarn") && state.streamDropWarn)
        || (state.HasOwnProp("lowDiskWarnLevel") && state.lowDiskWarnLevel > 0)
}

IsPrimaryOsMicGlowActive(cfg, state) {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    if (state.HasOwnProp("activeHost"))
        return false
    if (cfg.HasOwnProp("EnableOsMuteDriftWatchdog") && !cfg.EnableOsMuteDriftWatchdog)
        return false
    return !!(state.HasOwnProp("osMicMuted") && state.osMicMuted)
}

GetMicGlowPad(cfg, state) {
    return 0 ; Single-layer translucent glass OS MUTE pill keeps exact 168px / 80px flush geometry (0px canvas bloat)
}

_ResolveOsMicGlassStyle(cfg, state, obsMuted := false) {
    preset := (IsObject(cfg) && cfg.HasOwnProp("HudColorPreset")) ? NormalizeHudColorPreset(cfg.HudColorPreset) : "Standard"
    mono := (IsObject(cfg) && cfg.HasOwnProp("MonoIcon")) ? !!cfg.MonoIcon : false
    ; Pure native borderless frosted-glass fills (zero custom colored outline rim) + high-contrast ink
    if (preset = "OLED Stealth") {
        bgRgb := obsMuted ? "351015" : "452408"
        inkHex := obsMuted ? "FECACA" : "FEF3C7"
    } else {
        bgRgb := obsMuted ? "7F1D1D" : "F59E0B"
        inkHex := obsMuted ? (mono ? "FECACA" : "FFFFFF") : "271204"
    }
    return {
        bgRgb: bgRgb,
        borderArgb: Gdip.HexToArgb(bgRgb),
        osRimColor: 0,
        inkHex: inkHex,
        dividerArgb: Gdip.HexToArgb(inkHex, 0x54),
        statusText: obsMuted ? "MUTED" : "LIVE",
        osMarker: "OS",
        labelText: obsMuted ? "MUTED · OS" : "LIVE · OS",
        iconLabel: obsMuted ? "OS" : "OS!"
    }
}

_ComputeOsMicPillLayout(w, h, sc, showText := true, baseWidth := 0) {
    pillW := (baseWidth > 0) ? baseWidth : w
    offsetX := Round((w - pillW) / 2)
    if (showText) {
        leftPad := Max(6, Round(14 * sc))
        rightPad := Max(6, Round(14 * sc))
        iconX := offsetX + leftPad
        iconW := Max(16, Round(24 * sc))
        osW := Max(18, Round(26 * sc))
        osX := offsetX + pillW - rightPad - osW
        divGap := Max(3, Round(6 * sc))
        divX := osX - divGap
        divH := Max(8.0, Round(h * 0.44))
        divY := Round((h - divH) / 2.0)
        divW := Max(1.0, Round(1.0 * sc, 1))
        statusX := iconX + iconW + Max(3, Round(6 * sc))
        statusW := Max(24, (divX - divGap) - statusX)
        return {
            iconX: iconX, iconW: iconW,
            statusX: statusX, statusW: statusW,
            divX: divX, divY: divY, divH: divH, divW: divW,
            osX: osX, osW: osW
        }
    }
    leftPad := Max(4, Round(10 * sc))
    rightPad := Max(4, Round(8 * sc))
    iconX := offsetX + leftPad
    iconW := Max(16, Round(26 * sc))
    osW := Max(18, Round(28 * sc))
    osX := offsetX + pillW - rightPad - osW
    return {
        iconX: iconX, iconW: iconW,
        statusX: 0, statusW: 0,
        divX: 0, divY: 0, divH: 0, divW: 0,
        osX: osX, osW: osW
    }
}

_ResolveOsMicLabelPtSize(basePtSize, isIconOnly := false) {
    ; Fixed shared pt size so BOTH 'LIVE' / 'MUTED' (and 'OS!' / 'OS') render at the exact same font size
    return isIconOnly ? Max(1.0, Round(Float(basePtSize), 2)) : Max(1.0, Round(Float(basePtSize) * 0.84, 2))
}

ShouldHideForMutedOrAlertMode(cfg, state) {
    if (!IsObject(cfg) || !cfg.HasOwnProp("HudVisibilityMode"))
        return false
    if (cfg.HudVisibilityMode != "MutedOrAlert")
        return false
    if (IsObject(state) && (state.isMuted || HasActiveHudAlert(state)))
        return false
    return true
}

IsCornerTallyDotActive(cfg, state) {
    if (!IsObject(cfg) || !cfg.HasOwnProp("HudVisibilityMode"))
        return false
    if (cfg.HudVisibilityMode != "CornerTallyDot")
        return false
    if (IsObject(state) && (state.isMuted || HasActiveHudAlert(state)))
        return false
    return true
}

SnapHudToCorner(cfg, state, corner := "BR", margin := 0) {
    if (!IsObject(cfg) || !IsObject(state))
        return { x: 0, y: 0, w: 0, h: 0 }
    w := (state.HasOwnProp("baseWidth") && state.baseWidth > 0) ? state.baseWidth : UIConstants.BASE_WIDTH_ICON
    h := (state.HasOwnProp("baseHeight") && state.baseHeight > 0) ? state.baseHeight : UIConstants.BASE_HEIGHT
    curX := state.HasOwnProp("savedX") ? Integer(state.savedX) : 0
    curY := state.HasOwnProp("savedY") ? Integer(state.savedY) : 0
    mons := IsSet(CaptureSafety) ? CaptureSafety.GetMonitorWorkAreas() : [{ left: 0, top: 0, right: A_ScreenWidth, bottom: A_ScreenHeight }]
    targetMon := mons[1]
    bestDist := 1e15
    cx := curX + (w / 2.0), cy := curY + (h / 2.0)
    for _, m in mons {
        if (curX + w > m.left && curX < m.right && curY + h > m.top && curY < m.bottom) {
            targetMon := m
            break
        }
        d := ((cx - (m.left + m.right) / 2.0) ** 2) + ((cy - (m.top + m.bottom) / 2.0) ** 2)
        if (d < bestDist) {
            bestDist := d
            targetMon := m
        }
    }
    mgn := Max(0, Integer(margin))
    c := StrUpper(Trim(String(corner)))
    nx := (c = "TL" || c = "BL") ? (targetMon.left + mgn) : (targetMon.right - w - mgn)
    ny := (c = "TL" || c = "TR") ? (targetMon.top + mgn) : (targetMon.bottom - h - mgn)
    if (IsCornerTallyDotActive(cfg, state)) {
        dotSz := Max(16, Round(20 * cfg.IndicatorScale))
        nx := (c = "TL" || c = "BL") ? (targetMon.left + mgn) : (targetMon.right - dotSz - mgn)
        ny := (c = "TL" || c = "TR") ? (targetMon.top + mgn) : (targetMon.bottom - dotSz - mgn)
    }
    state.savedX := nx
    state.savedY := ny
    cfg.savedX := nx
    cfg.savedY := ny
    vLeft := SysGet(76), vTop := SysGet(77)
    vRight := vLeft + SysGet(78), vBottom := vTop + SysGet(79)
    vW := Max(1, Number(vRight) - Number(vLeft))
    vH := Max(1, Number(vBottom) - Number(vTop))
    xRatio := Round(Max(0.0, Min(1.0, (Number(nx) - Number(vLeft)) / vW)), 6)
    yRatio := Round(Max(0.0, Min(1.0, (Number(ny) - Number(vTop)) / vH)), 6)
    cfg.savedXRatio := xRatio
    cfg.savedYRatio := yRatio
    try cfg.Write("Position", "X", String(nx))
    try cfg.Write("Position", "Y", String(ny))
    try cfg.Write("Position", "SavedX", String(nx))
    try cfg.Write("Position", "SavedY", String(ny))
    try cfg.Write("Position", "XRatio", String(xRatio))
    try cfg.Write("Position", "YRatio", String(yRatio))
    if (state.HasOwnProp("MicGui") && IsGuiValid(state.MicGui)) {
        if (state.HasOwnProp("RecGui"))
            UpdateHudLayout(state, nx, ny)
        else {
            gPad := GetMicGlowPad(cfg, state)
            try state.MicGui.Move(nx - gPad, ny - gPad, w + 2 * gPad, h + 2 * gPad)
        }
        ApplyMicAppearance(cfg, state)
    }
    return { x: nx, y: ny, w: w, h: h }
}

GetHudPixelReadout(cfg, state) {
    if (!IsObject(state))
        return "0×0 px @ (0, 0)"
    w := (state.HasOwnProp("baseWidth") && state.baseWidth > 0) ? state.baseWidth : UIConstants.BASE_WIDTH_ICON
    h := (state.HasOwnProp("baseHeight") && state.baseHeight > 0) ? state.baseHeight : UIConstants.BASE_HEIGHT
    x := state.HasOwnProp("savedX") ? Integer(state.savedX) : 0
    y := state.HasOwnProp("savedY") ? Integer(state.savedY) : 0
    return Format("{}×{} px @ ({}, {})", w, h, x, y)
}

IsSecondaryHudSuppressed(cfg) {
    return !IsObject(cfg) || !cfg.HasOwnProp("ShowSecondaryMicHud") || !cfg.ShowSecondaryMicHud || (IsSet(HudSnake) && HudSnake.IsActive)
}

IsAnyMicHudVisible(cfg) {
    return !IsHudSuppressed(cfg) || !IsSecondaryHudSuppressed(cfg)
}

ComputeSecondaryMicLayout(cfg, state) {
    defaultW := (IsObject(cfg) && cfg.HasOwnProp("ShowText") && cfg.ShowText) ? UIConstants.BASE_WIDTH_TEXT : UIConstants.BASE_WIDTH_ICON
    w := (IsObject(state) && state.HasOwnProp("baseWidth") && state.baseWidth > 0) ? state.baseWidth : defaultW
    h := (IsObject(state) && state.HasOwnProp("baseHeight") && state.baseHeight > 0) ? state.baseHeight : UIConstants.BASE_HEIGHT
    rawX := (IsObject(cfg) && cfg.HasOwnProp("savedSecondaryX")) ? cfg.savedSecondaryX : "Default"
    rawY := (IsObject(cfg) && cfg.HasOwnProp("savedSecondaryY")) ? cfg.savedSecondaryY : "Default"

    vLeft := SysGet(76), vTop := SysGet(77)
    vRight := vLeft + SysGet(78), vBottom := vTop + SysGet(79)
    if (vRight <= vLeft)
        vRight := vLeft + 1920
    if (vBottom <= vTop)
        vBottom := vTop + 1080

    if (rawX != "Default" && rawY != "Default" && IsInteger(rawX) && IsInteger(rawY)) {
        if (IsSet(CaptureSafety)) {
            clamped := CaptureSafety.ClampRectToMonitors(Integer(rawX), Integer(rawY), w, h)
            sx := clamped.x, sy := clamped.y
        } else {
            sx := Max(vLeft, Min(Integer(rawX), vRight - w))
            sy := Max(vTop, Min(Integer(rawY), vBottom - h))
        }
    } else {
        MonitorGetWorkArea(1, &Left, &Top, &Right, &Bottom)
        primX := (IsObject(state) && state.HasOwnProp("savedX")) ? Integer(state.savedX) : (Right - w - UIConstants.SCREEN_MARGIN_X)
        primY := (IsObject(state) && state.HasOwnProp("savedY")) ? Integer(state.savedY) : (Bottom - h - UIConstants.SCREEN_MARGIN_Y)
        gapX := 18
        candLeft := primX - w - gapX
        candRight := primX + w + gapX
        if (candLeft >= Left + UIConstants.SCREEN_MIN_PAD) {
            sx := candLeft
            sy := Max(Top + UIConstants.SCREEN_MIN_PAD, Min(primY, Bottom - h - UIConstants.SCREEN_MIN_PAD))
        } else if (candRight + w <= Right - UIConstants.SCREEN_MIN_PAD) {
            sx := candRight
            sy := Max(Top + UIConstants.SCREEN_MIN_PAD, Min(primY, Bottom - h - UIConstants.SCREEN_MIN_PAD))
        } else {
            sx := Left + UIConstants.SCREEN_MIN_PAD
            sy := Top + UIConstants.SCREEN_MIN_PAD
        }
    }
    if (IsObject(state)) {
        state.savedSecondaryX := sx
        state.savedSecondaryY := sy
    }
    return { x: sx, y: sy, w: w, h: h }
}

_RenderMicPillSurface(hwnd, x, y, w, h, cfg, state, alpha, overrideMuted := "", holdProgress := 0.0) {
    if (!hwnd || !IsObject(cfg) || !IsObject(state))
        return false

    mutedState := (overrideMuted != "") ? overrideMuted : state.isMuted
    isRemoteOffline := (overrideMuted == "" && state.HasOwnProp("activeHost") && state.HasOwnProp("obsConnected") && !state.obsConnected)

    if (isRemoteOffline) {
        connSt := state.HasOwnProp("connStatus") ? state.connStatus : ""
        isPwReq := (connSt = "pw_required")
        isAuthErr := (connSt = "auth_failed")
        bgRgb := isPwReq ? "452809" : (isAuthErr ? "450A0A" : state.colors.recOff)
        brdBgr := isPwReq ? UIConstants.RgbHexToBgrInt("F59E0B") : (isAuthErr ? state.colors.borderMuted : state.colors.recBorderOff)
        icHex := cfg.MonoIcon ? state.colors.recIconOff : (isPwReq ? "FCD34D" : (isAuthErr ? "FCA5A5" : "E5E7EB"))
        glyph := isPwReq ? Chr(0xE72E) : (isAuthErr ? Chr(0xE783) : Chr(0xF781))
        lbl := isPwReq ? "PW REQ" : (isAuthErr ? "AUTH ERR" : "OFFLINE")
    } else {
        bgRgb := mutedState ? state.colors.muted : state.colors.live
        brdBgr := mutedState ? state.colors.borderMuted : state.colors.borderLive
        if (IsSet(GetRemotePillAlertBorderArgb) && GetRemotePillAlertBorderArgb(cfg, state) != 0)
            brdBgr := UIConstants.RgbHexToBgrInt("F59E0B")
        useCustomContrast := (cfg.HasOwnProp("HudColorPreset") && NormalizeHudColorPreset(cfg.HudColorPreset) = "Custom")
        icHex := cfg.MonoIcon ? (mutedState ? state.colors.iconMuted : state.colors.iconLive) : (useCustomContrast ? PickReadableIconHex(bgRgb) : "FFFFFF")
        glyph := mutedState ? Chr(0xF781) : Chr(0xE720)
        lbl := mutedState ? "MUTED" : "LIVE"
        if (IsSet(BuildRemotePillBadgeText)) {
            badgeTxt := BuildRemotePillBadgeText(cfg, state)
            if (badgeTxt != "")
                lbl .= " " badgeTxt
        }
    }
    contentArgb := Gdip.HexToArgb(icHex)
    tallyDot := (overrideMuted == "" && Float(holdProgress) <= 0.001 && !isRemoteOffline && !mutedState && IsCornerTallyDotActive(cfg, state))
    if (tallyDot) {
        dotSz := Max(16, Round(20 * cfg.IndicatorScale))
        dotAlpha := Min(255, Max(alpha, 210))
        if (state.HasOwnProp("MicGui") && IsObject(state.MicGui) && hwnd == state.MicGui.Hwnd)
            state.micGlowPad := 0
        else if (state.HasOwnProp("SecondaryMicGui") && IsObject(state.SecondaryMicGui) && hwnd == state.SecondaryMicGui.Hwnd)
            state.secondaryMicGlowPad := 0
        return Gdip.RenderPill(hwnd, x, y, dotSz, dotSz, Gdip.HexToArgb(bgRgb), Gdip.BgrToArgb(brdBgr), dotAlpha, dotSz / 2.0, "", "", 0.0, 0, 0.0, 0)
    }

    osMutedActive := (!isRemoteOffline && IsPrimaryOsMicGlowActive(cfg, state))
    if (state.HasOwnProp("MicGui") && IsObject(state.MicGui) && hwnd == state.MicGui.Hwnd)
        state.micGlowPad := 0
    else if (state.HasOwnProp("SecondaryMicGui") && IsObject(state.SecondaryMicGui) && hwnd == state.SecondaryMicGui.Hwnd)
        state.secondaryMicGlowPad := 0

    borderArgb := Gdip.BgrToArgb(brdBgr)
    osIconOnlyLabel := "OS"
    if (osMutedActive) {
        osStyle := _ResolveOsMicGlassStyle(cfg, state, mutedState)
        bgRgb := osStyle.bgRgb
        borderArgb := osStyle.borderArgb
        icHex := osStyle.inkHex
        contentArgb := Gdip.HexToArgb(icHex)
        glyph := Chr(0xF781)
        lbl := osStyle.labelText
        osIconOnlyLabel := osStyle.iconLabel
    }

    sc := cfg.IndicatorScale
    if (osMutedActive && cfg.ShowText) {
        lay := _ComputeOsMicPillLayout(w, h, sc, true, state.baseWidth)
        iconCfg := {text: glyph, font: state.IconFont, size: state.iconSize, color: contentArgb, x: lay.iconX, w: lay.iconW}
        lblSize := _ResolveOsMicLabelPtSize(state.textSize, false)
        labelCfg := {
            size: lblSize,
            bold: true,
            color: contentArgb,
            align: 1,
            autoFit: false,
            draws: [
                { text: osStyle.statusText, x: lay.statusX, w: lay.statusW, align: 1, autoFit: true },
                { text: osStyle.osMarker, x: lay.osX, w: lay.osW, align: 2, autoFit: true }
            ],
            dividers: [
                { x: lay.divX, y: lay.divY, h: lay.divH, color: osStyle.dividerArgb, width: lay.divW }
            ]
        }
    } else if (cfg.ShowText) {
        offsetX := Round((w - state.baseWidth) / 2)
        iconW := Round(UIConstants.MIC_ICON_W * sc)
        iconX := offsetX + Round(UIConstants.ICON_OFFSET_X * sc)
        textW := Round(UIConstants.MIC_TEXT_W * sc)
        textX := offsetX + Round(UIConstants.TEXT_OFFSET_X * sc)
        iconCfg := {text: glyph, font: state.IconFont, size: state.iconSize, color: contentArgb, x: iconX, w: iconW}
        labelCfg := {text: lbl, size: state.textSize, bold: true, color: contentArgb, x: textX, w: textW, align: 0, autoFit: true}
    } else if (osMutedActive) {
        lay := _ComputeOsMicPillLayout(w, h, sc, false, state.baseWidth)
        iconCfg := {text: glyph, font: state.IconFont, size: Max(1, Round(state.iconSize * 0.88)), color: contentArgb, x: lay.iconX, w: lay.iconW}
        labelCfg := {text: osIconOnlyLabel, size: _ResolveOsMicLabelPtSize(8.5 * sc, true), bold: true, color: contentArgb, x: lay.osX, w: lay.osW, align: 0, autoFit: true}
    } else {
        iconCfg := {text: glyph, font: state.IconFont, size: state.iconSize, color: contentArgb, x: 0, w: w}
        labelCfg := ""
    }

    meterLevel := (!mutedState && !osMutedActive && !isRemoteOffline && cfg.HasOwnProp("ShowVoiceMeter") && cfg.ShowVoiceMeter && state.HasOwnProp("voicePeak")) ? state.voicePeak : 0.0
    meterArgb := cfg.MonoIcon ? Gdip.HexToArgb(icHex, 216) : 0xD8FFFFFF
    isSecMicHwnd := (state.HasOwnProp("SecondaryMicGui") && IsObject(state.SecondaryMicGui) && hwnd == state.SecondaryMicGui.Hwnd)
    holdStage := isSecMicHwnd ? (state.HasOwnProp("secondaryMicHoldStage") ? Integer(state.secondaryMicHoldStage) : 0) : (state.HasOwnProp("micHoldStage") ? Integer(state.micHoldStage) : 0)
    holdArgb := (holdStage == 1) ? 0xFFF59E0B : ((holdStage == 2) ? (mutedState ? 0xFF22C55E : 0xFFEF4444) : (mutedState ? 0xFF22C55E : 0xFFEF4444))
    return Gdip.RenderPill(hwnd, x, y, w, h, Gdip.HexToArgb(bgRgb), borderArgb, alpha, GetCornerRadius(cfg, h), iconCfg, labelCfg, meterLevel, meterArgb, holdProgress, holdArgb)
}

ApplySecondaryMicAppearance(cfg, state, customX := "", customY := "", customW := "", customH := "", customAlpha := "", overrideMuted := "") {
    if (!IsObject(state) || !state.HasOwnProp("SecondaryMicGui") || !IsGuiValid(state.SecondaryMicGui))
        return false

    secPos := ComputeSecondaryMicLayout(cfg, state)
    sx := (customX != "") ? customX : secPos.x
    sy := (customY != "") ? customY : secPos.y
    sw := (customW != "") ? customW : secPos.w
    sh := (customH != "") ? customH : secPos.h
    defAlpha := state.HasOwnProp("secondaryCurrentAlpha") ? state.secondaryCurrentAlpha : state.currentAlpha
    sAlpha := (customAlpha != "") ? customAlpha : defAlpha
    secHold := state.HasOwnProp("secondaryMicHoldProgress") ? Float(state.secondaryMicHoldProgress) : 0.0
    return _RenderMicPillSurface(state.SecondaryMicGui.Hwnd, sx, sy, sw, sh, cfg, state, sAlpha, overrideMuted, secHold)
}

ApplyMicAppearance(cfg, state, customX := "", customY := "", customW := "", customH := "", customAlpha := "", overrideMuted := "") {
    if (!IsObject(state) || !state.HasOwnProp("MicGui") || !IsGuiValid(state.MicGui))
        return false

    pos := ComputeHudLayout(state, state.savedX, state.savedY)
    x := (customX != "") ? customX : pos.micX
    y := (customY != "") ? customY : pos.micY
    w := (customW != "") ? customW : pos.micW
    h := (customH != "") ? customH : pos.micH
    alpha := (customAlpha != "") ? customAlpha : state.currentAlpha
    micHold := state.HasOwnProp("micHoldProgress") ? Float(state.micHoldProgress) : 0.0
    isOff := (overrideMuted == "" && state.HasOwnProp("activeHost") && state.HasOwnProp("obsConnected") && !state.obsConnected)
    if (customW = "" && overrideMuted == "" && micHold <= 0.001 && !isOff && !state.isMuted && IsCornerTallyDotActive(cfg, state)) {
        dotSz := Max(16, Round(20 * cfg.IndicatorScale))
        w := dotSz
        h := dotSz
    }
    ok := _RenderMicPillSurface(state.MicGui.Hwnd, x, y, w, h, cfg, state, alpha, overrideMuted, micHold)

    if (customX = "" && customW = "" && !IsSecondaryHudSuppressed(cfg) && state.HasOwnProp("SecondaryMicGui") && IsGuiValid(state.SecondaryMicGui)) {
        secAlpha := (customAlpha != "") ? customAlpha : (state.HasOwnProp("secondaryCurrentAlpha") ? state.secondaryCurrentAlpha : alpha)
        ApplySecondaryMicAppearance(cfg, state, "", "", "", "", secAlpha, overrideMuted)
    }
    return ok
}

SyncChatState(cfg, state, newCount) {
    if (state.unreadChatCount != newCount) {
        state.unreadChatCount := newCount
        if (!IsHudSuppressed(cfg) && cfg.ShowExtraHuds)
            ApplyChatAppearance(cfg, state)
        _NotifyHostTelemetryChanged(cfg, state)
    }
}

ApplyChatAppearance(cfg, state) {
    if (!IsObject(state) || !state.HasOwnProp("ChatGui") || !IsGuiValid(state.ChatGui))
        return false

    pos := ComputeHudLayout(state, state.savedX, state.savedY)
    if (pos.chatW <= 0)
        return false
    hasUnread := (state.unreadChatCount > 0)
    bg := hasUnread ? state.colors.chatAlert : state.colors.chatClear
    brd := hasUnread ? state.colors.chatBorderAlert : state.colors.chatBorderClear
    ic := cfg.MonoIcon ? (hasUnread ? state.colors.chatIconAlert : state.colors.chatIconClear) : (hasUnread ? "FFFFFF" : "D1D5DB")
    contentArgb := Gdip.HexToArgb(ic)

    if (cfg.ShowText) {
        cIconW := Round(UIConstants.CHAT_ICON_W * cfg.IndicatorScale)
        cIconX := Round(UIConstants.CHAT_ICON_X * cfg.IndicatorScale)
        cTextX := cIconX + cIconW + Round(UIConstants.LABEL_GAP_X * cfg.IndicatorScale)
        cTextW := Max(UIConstants.MIN_TEXT_WIDTH, pos.chatW - cTextX - cIconX)
        lbl := hasUnread ? (state.unreadChatCount " NEW") : "CHAT"
        iconCfg := {text: Chr(0xE8BD), font: state.IconFont, size: state.subIconSize, color: contentArgb, x: cIconX, w: cIconW}
        labelCfg := {text: lbl, size: state.subTextSize, bold: true, color: contentArgb, x: cTextX, w: cTextW, align: 0, autoFit: true}
    } else if (hasUnread) {
        iconCfg := ""
        labelCfg := {text: String(state.unreadChatCount), size: state.subTextSize, bold: true, color: contentArgb, x: 0, w: pos.chatW, align: 1}
    } else {
        iconCfg := {text: Chr(0xE8BD), font: state.IconFont, size: state.subIconSize, color: contentArgb, x: 0, w: pos.chatW}
        labelCfg := ""
    }

    chatHold := state.HasOwnProp("chatHoldProgress") ? Float(state.chatHoldProgress) : 0.0
    chatStage := state.HasOwnProp("chatHoldStage") ? Integer(state.chatHoldStage) : 0
    chatHoldCol := (chatStage >= 2) ? 0xFF38BDF8 : 0xFFF59E0B
    return Gdip.RenderPill(state.ChatGui.Hwnd, pos.chatX, pos.chatY, pos.chatW, pos.chatH, Gdip.HexToArgb(bg), Gdip.BgrToArgb(brd), state.baseAlpha, GetCornerRadius(cfg, pos.chatH), iconCfg, labelCfg, 0.0, 0, chatHold, chatHoldCol)
}

ApplyZoomRecAppearance(cfg, state) {
    if (!IsObject(state) || !state.HasOwnProp("ZoomRecGui") || !IsGuiValid(state.ZoomRecGui))
        return false

    pos := ComputeHudLayout(state, state.savedX, state.savedY)
    if (pos.zoomRecW <= 0)
        return false
    confSt := state.HasOwnProp("confRecState") ? Integer(state.confRecState) : 0
    confSec := state.HasOwnProp("confRecElapsedSec") ? Integer(state.confRecElapsedSec) : 0
    showTimer := (!cfg.HasOwnProp("ShowRecTimer") || cfg.ShowRecTimer)
    if (confSt == 1) {
        bg := state.colors.recActive, brd := state.colors.recBorderActive, ic := cfg.MonoIcon ? state.colors.recIconActive : "FFFFFF"
        glyph := Chr(0xE7C8)
        lbl := showTimer ? ("Z-REC " FormatElapsedShort(confSec)) : "Z-REC"
    } else if (confSt == 2) {
        bg := state.colors.recPaused, brd := state.colors.recBorderPaused, ic := cfg.MonoIcon ? state.colors.recIconPaused : "FFFFFF"
        glyph := Chr(0xE769)
        lbl := showTimer ? ("Z-PAUSE " FormatElapsedShort(confSec)) : "Z-PAUSE"
    } else {
        bg := state.colors.recOff, brd := state.colors.recBorderOff, ic := cfg.MonoIcon ? state.colors.recIconOff : "D1D5DB"
        glyph := Chr(0xE714), lbl := "Z-REC"
    }
    contentArgb := Gdip.HexToArgb(ic)

    if (cfg.ShowText) {
        zIconW := Round(UIConstants.ZOOMREC_ICON_W * cfg.IndicatorScale)
        zIconX := Round(UIConstants.ZOOMREC_ICON_X * cfg.IndicatorScale)
        zGap := Round(UIConstants.LABEL_GAP_X * cfg.IndicatorScale)
        zTextX := zIconX + zIconW + zGap
        zTextW := Max(UIConstants.MIN_TEXT_WIDTH, pos.zoomRecW - zTextX - zIconX)
        iconCfg := {text: glyph, font: state.IconFont, size: state.subIconSize, color: contentArgb, x: zIconX, w: zIconW}
        labelCfg := {text: lbl, size: state.subTextSize, bold: true, color: contentArgb, x: zTextX, w: zTextW, align: 0, autoFit: true}
    } else {
        iconCfg := {text: glyph, font: state.IconFont, size: state.subIconSize, color: contentArgb, x: 0, w: pos.zoomRecW}
        labelCfg := ""
    }

    zoomRecHold := state.HasOwnProp("zoomRecHoldProgress") ? Float(state.zoomRecHoldProgress) : 0.0
    zoomRecStage := state.HasOwnProp("zoomRecHoldStage") ? Integer(state.zoomRecHoldStage) : 0
    zoomRecHoldCol := (zoomRecStage >= 2) ? 0xFFEF4444 : 0xFFF59E0B
    return Gdip.RenderPill(state.ZoomRecGui.Hwnd, pos.zoomRecX, pos.zoomRecY, pos.zoomRecW, pos.zoomRecH, Gdip.HexToArgb(bg), Gdip.BgrToArgb(brd), state.baseAlpha, GetCornerRadius(cfg, pos.zoomRecH), iconCfg, labelCfg, 0.0, 0, zoomRecHold, zoomRecHoldCol)
}

SyncStudioState(cfg, state, isEnabled) {
    if (state.studioModeActive != isEnabled) {
        state.studioModeActive := isEnabled
        if (!IsHudSuppressed(cfg) && cfg.ShowExtraHuds)
            ApplyStudioAppearance(cfg, state)
    }
}

_LerpArgb(argbA, argbB, t) {
    k := Min(1.0, Max(0.0, Float(t)))
    a1 := (argbA >> 24) & 0xFF, r1 := (argbA >> 16) & 0xFF, g1 := (argbA >> 8) & 0xFF, b1 := argbA & 0xFF
    a2 := (argbB >> 24) & 0xFF, r2 := (argbB >> 16) & 0xFF, g2 := (argbB >> 8) & 0xFF, b2 := argbB & 0xFF
    a := Integer(Round(a1 + (a2 - a1) * k)) & 0xFF
    r := Integer(Round(r1 + (r2 - r1) * k)) & 0xFF
    g := Integer(Round(g1 + (g2 - g1) * k)) & 0xFF
    b := Integer(Round(b1 + (b2 - b1) * k)) & 0xFF
    return (a << 24) | (r << 16) | (g << 8) | b
}

ApplyStudioAppearance(cfg, state) {
    if (!IsObject(state) || !state.HasOwnProp("StudioGui") || !IsGuiValid(state.StudioGui))
        return false

    pos := ComputeHudLayout(state, state.savedX, state.savedY)
    bg := state.studioModeActive ? state.colors.studioOn : state.colors.studioOff
    brd := state.studioModeActive ? state.colors.studioBorderOn : state.colors.studioBorderOff
    ic := cfg.MonoIcon ? (state.studioModeActive ? state.colors.studioIconOn : state.colors.studioIconOff) : (state.studioModeActive ? "FFFFFF" : "D1D5DB")
    contentArgb := Gdip.HexToArgb(ic)

    if (cfg.ShowText) {
        compactStd := state.HasOwnProp("freezeW") && state.freezeW > 0
        stTextSize := Max(1, Round(UIConstants.STUDIO_TEXT_SIZE * cfg.IndicatorScale))
        if (compactStd) {
            iconCfg := ""
            labelCfg := {text: "STD", size: stTextSize, bold: true, color: contentArgb, x: 2, w: Max(1, pos.studioW - 4), align: 1, autoFit: true}
        } else {
            stIconW := Round(UIConstants.STUDIO_ICON_W * cfg.IndicatorScale)
            stIconX := Round(UIConstants.STUDIO_ICON_X * cfg.IndicatorScale)
            stGap := Round(UIConstants.LABEL_GAP_X * cfg.IndicatorScale)
            stTextX := stIconX + stIconW + stGap
            stTextW := Max(UIConstants.MIN_TEXT_WIDTH, state.studioW - stTextX - stIconX)
            stIconSize := Max(1, Round(UIConstants.STUDIO_ICON_SIZE_TEXT * cfg.IndicatorScale))
            iconCfg := {text: Chr(0xE7F4), font: state.IconFont, size: stIconSize, color: contentArgb, x: stIconX, w: stIconW}
            labelCfg := {text: "STUDIO", size: stTextSize, bold: true, color: contentArgb, x: stTextX, w: stTextW, align: 0}
        }
    } else {
        stIconSize := Max(1, Round(UIConstants.STUDIO_ICON_SIZE_ONLY * cfg.IndicatorScale))
        iconCfg := {text: Chr(0xE7F4), font: state.IconFont, size: stIconSize, color: contentArgb, x: 0, w: pos.studioW}
        labelCfg := ""
    }

    studioHold := state.HasOwnProp("studioHoldProgress") ? Float(state.studioHoldProgress) : 0.0
    studioStage := state.HasOwnProp("studioHoldStage") ? Integer(state.studioHoldStage) : 0
    studioHoldCol := (studioStage == 1) ? 0xFFF59E0B : 0xFFA78BFA
    return Gdip.RenderPill(state.StudioGui.Hwnd, pos.studioX, pos.studioY, pos.studioW, pos.studioH, Gdip.HexToArgb(bg), Gdip.BgrToArgb(brd), state.baseAlpha, GetCornerRadius(cfg, pos.studioH), iconCfg, labelCfg, 0.0, 0, studioHold, studioHoldCol)
}

ApplyFreezeAppearance(cfg, state) {
    if (!IsObject(state) || !state.HasOwnProp("FreezeGui") || !IsGuiValid(state.FreezeGui))
        return false
    pos := ComputeHudLayout(state, state.savedX, state.savedY, cfg)
    if (!pos.HasOwnProp("freezeW") || pos.freezeW <= 0)
        return false
    avail := state.HasOwnProp("freezeFilterAvailable") && state.freezeFilterAvailable
    isFrozen := avail && state.HasOwnProp("freezeFilterEnabled") && state.freezeFilterEnabled
    if (isFrozen) {
        bg := UIConstants.COLOR_FREEZE_ON
        brd := UIConstants.BORDER_FREEZE_ON
        ic := cfg.MonoIcon ? UIConstants.ICON_FREEZE_ON : (cfg.ShowText ? "FFFFFF" : "E0F2FE")
        lbl := "FROZEN"
        alpha := state.baseAlpha
    } else if (avail) {
        bg := UIConstants.COLOR_FREEZE_OFF
        brd := UIConstants.BORDER_FREEZE_OFF
        ic := cfg.MonoIcon ? UIConstants.ICON_FREEZE_OFF : "CBD5E1"
        lbl := "FRZ"
        alpha := state.baseAlpha
    } else {
        bg := UIConstants.COLOR_FREEZE_UNAVAIL
        brd := UIConstants.BORDER_FREEZE_UNAVAIL
        ic := UIConstants.ICON_FREEZE_UNAVAIL
        lbl := "NO FRZ"
        alpha := Min(state.baseAlpha, 165)
    }
    contentArgb := Gdip.HexToArgb(ic)
    if (cfg.ShowText) {
        frzTextSize := Max(1, Round(UIConstants.STUDIO_TEXT_SIZE * cfg.IndicatorScale))
        iconCfg := ""
        labelCfg := {text: lbl, size: frzTextSize, bold: true, color: contentArgb, x: 2, w: Max(1, pos.freezeW - 4), align: 1, autoFit: true}
    } else {
        sfRadius := Max(4.0, Min(Float(pos.freezeW), Float(pos.freezeH)) * 0.30)
        iconCfg := {vector: "snowflake", color: contentArgb, x: 0, w: pos.freezeW, radius: sfRadius, strokeW: Max(1.2, Min(3.0, sfRadius * 0.175))}
        labelCfg := ""
    }
    frzHold := avail && state.HasOwnProp("freezeHoldProgress") ? Float(state.freezeHoldProgress) : 0.0
    frzStage := state.HasOwnProp("freezeHoldStage") ? Integer(state.freezeHoldStage) : 0
    ringArgb := (frzStage >= 2) ? 0xFF38BDF8 : 0xFFF59E0B
    return Gdip.RenderPill(state.FreezeGui.Hwnd, pos.freezeX, pos.freezeY, pos.freezeW, pos.freezeH, Gdip.HexToArgb(bg), Gdip.BgrToArgb(brd), alpha, GetCornerRadius(cfg, pos.freezeH), iconCfg, labelCfg, 0.0, 0, frzHold, ringArgb)
}

ToggleStreamHud(cfg, state := "", *) {
    ToggleBoolSetting(cfg, state, "ShowStreamHud")
    if (cfg.HasOwnProp("ShowStreamHud") && cfg.ShowStreamHud && (!cfg.HasOwnProp("ShowExtraHuds") || !cfg.ShowExtraHuds)) {
        cfg.ShowExtraHuds := true
        try cfg.WriteBool("Settings", "ShowExtraHuds", true)
    }
    if (IsObject(state) && state.HasOwnProp("refreshHudFn") && state.refreshHudFn)
        try state.refreshHudFn.Call()
}

DisableAllExtraHuds(cfg, state := "", rebuildTrayFn := "", *) {
    if (!IsObject(cfg))
        return false
    for _, k in ["ShowExtraHuds", "ShowZoomLayerHud", "ShowRow2RecChatHud", "ShowRow3StudioSceneHud", "ShowFreezeHud", "ShowStreamHud", "ShowSecondaryMicHud"] {
        if (cfg.HasOwnProp(k))
            cfg.%k% := false
        try cfg.WriteBool("Settings", k, false)
    }
    if (IsObject(state)) {
        if (state.HasOwnProp("refreshHudFn") && IsObject(state.refreshHudFn)) {
            try state.refreshHudFn.Call()
        } else {
            try RefreshHudAppearance(cfg, state)
        }
    }
    if (IsObject(rebuildTrayFn))
        try rebuildTrayFn.Call(cfg, state)
    return true
}

_NotifyHostTelemetryChanged(cfg, state, includeRelayDirector := false) {
    if (IsSet(HostBridgeBroadcastMuteState))
        try HostBridgeBroadcastMuteState(cfg, state)
    if (includeRelayDirector && IsSet(BroadcastHostRelayDirectorState))
        try BroadcastHostRelayDirectorState(cfg, state)
}

_EmitWatchdogAlert(cfg, state, diagCat, diagEvt, diagDetail, timelineMsg, bannerMsg, accentHex := "F59E0B", durationMs := 5500, sender := "Safety Guard") {
    if (IsSet(DiagnosticLogger))
        try DiagnosticLogger.RecordBreadcrumb(diagCat, diagEvt, diagDetail)
    if (IsSet(SessionTimeline) && (cfg is Config))
        try SessionTimeline.Record("Alert", timelineMsg, state)
    if (IsSet(ShowStageNudgeBanner) && (!state.HasOwnProp("suppressNudgeBanners") || !state.suppressNudgeBanners))
        ShowStageNudgeBanner(bannerMsg, accentHex, durationMs, sender)
}

DismissAllPrimaryAlertBanners(state := "") {
    if (IsSet(HideStageNudgeBanner))
        try HideStageNudgeBanner()
    if (IsSet(HideCaptureSafeMicroToast))
        try HideCaptureSafeMicroToast()
    if (IsObject(state)) {
        try DismissOsMicMutedBanner(state)
        try DismissMicNoSignalBanner(state)
        try DismissRecReminderBanner(state)
        if (IsSet(HideSceneFreezeBanner))
            try HideSceneFreezeBanner(state)
        try HidePrimaryVersionMismatchBanner(state)
    }
}

TogglePrimaryAlertNotifications(cfg, state := "", newVal := "") {
    if (!IsObject(cfg))
        return false
    nextOn := (newVal = "") ? !(cfg.HasOwnProp("EnableAlertNotifications") ? !!cfg.EnableAlertNotifications : true) : !!newVal
    cfg.EnableAlertNotifications := nextOn
    if (cfg.HasMethod("WriteBool"))
        cfg.WriteBool("Settings", "EnableAlertNotifications", nextOn)
    if (IsSet(CaptureSafety))
        CaptureSafety.SetAlertsEnabled(nextOn)
    if (!nextOn)
        DismissAllPrimaryAlertBanners(state)
    if (IsObject(state)) {
        if (state.HasOwnProp("rebuildTrayFn") && state.rebuildTrayFn)
            try state.rebuildTrayFn.Call()
        if (state.HasOwnProp("refreshHelpFn") && state.refreshHelpFn)
            try state.refreshHelpFn.Call()
    }
    return nextOn
}

; Strictly isolated [TEST] alert sandbox: uses the real capture-safe, Virtual-Desktop-aware,
; single-monitor-clamped banner pipeline (3s auto-dismiss) without mutating OBS/HUD/Timeline state.
TriggerTestAlertSandbox(cfg, state, alertLabel := "Feed Frozen", forwardToRemotes := true) {
    spec := ResolveTestAlertSpec(alertLabel)
    isPrimOnly := spec.HasOwnProp("primaryOnly") && spec.primaryOnly
    shown := false
    alertsAllowed := (!IsSet(CaptureSafety) || CaptureSafety.AreAlertsEnabled(cfg))
    if (alertsAllowed && (!IsObject(state) || !state.HasOwnProp("suppressNudgeBanners") || !state.suppressNudgeBanners)) {
        if (spec.category = "os_mic_muted" && IsSet(ShowOsMicMutedBanner)) {
            shown := !!ShowOsMicMutedBanner(cfg, state, true)
        } else if (IsSet(ShowStageNudgeBanner)) {
            ShowStageNudgeBanner(spec.msg, spec.accent, 3000, "Test Sandbox")
            shown := true
        }
    }
    forwarded := 0
    if (!isPrimOnly && forwardToRemotes && IsSet(HostBridgeBroadcastTestAlert))
        try forwarded := HostBridgeBroadcastTestAlert(spec.category, spec.msg, spec.accent, 3000)
    return { ok: true, isTest: true, shown: shown, forwarded: forwarded, category: spec.category, message: spec.msg, accent: spec.accent, durationMs: 3000 }
}

_GetHudGuiPropNames(includeSecondary := true) {
    return includeSecondary
        ? ["MicGui", "SecondaryMicGui", "ChatGui", "ZoomRecGui", "RecGui", "VCamGui", "StudioGui", "FreezeGui", "SceneGui", "StreamGui", "BitrateGui"]
        : ["MicGui", "ChatGui", "ZoomRecGui", "RecGui", "VCamGui", "StudioGui", "FreezeGui", "SceneGui", "StreamGui", "BitrateGui"]
}

_FormatBitratePillLabel(kbps, healthState := "healthy", isReconn := false) {
    if (healthState = "offline")
        return "-- kbps"
    if (isReconn)
        return "RECONN"
    kInt := Max(0, Integer(Round(Float(kbps))))
    if (kInt >= 1000)
        return Format("{},{:03} kbps", kInt // 1000, Mod(kInt, 1000))
    return kInt " kbps"
}

SyncStreamState(cfg, state, newState, congestion := 0.0, skippedFrames := -1, reconnecting := false, outputBytes := -1, outputDurationMs := -1, totalFrames := -1, nowTick := "") {
    prevState := state.HasOwnProp("streamState") ? state.streamState : 0
    prevHealth := state.HasOwnProp("streamHealthState") ? state.streamHealthState : "offline"
    prevKbps := state.HasOwnProp("streamBitrateKbps") ? Float(state.streamBitrateKbps) : 0.0
    if (nowTick = "")
        nowTick := A_TickCount

    if (newState == 0) {
        effectiveState := 0
        state.streamCongestion := 0.0
        state.streamSkippedFrames := 0
        state.streamPrevSkipped := 0
        state.streamTotalFrames := 0
        state.streamDurationMs := 0
        state.streamBitrateKbps := 0.0
        state.streamHealthState := "offline"
        state._streamPrevBytes := -1
        state._streamPrevTick := 0
        state._streamPrevDurationMs := -1
        state._streamSamples := []
        state._streamZeroStreak := 0
        state.streamReconnecting := false
    } else {
        state.streamCongestion := Max(0.0, Float(congestion))
        deltaSkip := (prevState != 0 && skippedFrames >= 0) ? Max(0, Integer(skippedFrames) - state.streamPrevSkipped) : 0
        if (skippedFrames >= 0) {
            state.streamSkippedFrames := Integer(skippedFrames)
            state.streamPrevSkipped := Integer(skippedFrames)
        }
        if (totalFrames >= 0)
            state.streamTotalFrames := Integer(totalFrames)
        if (outputDurationMs >= 0)
            state.streamDurationMs := Integer(outputDurationMs)
        state.streamReconnecting := !!reconnecting
        if (!state.HasOwnProp("_streamSamples") || !(state._streamSamples is Array))
            state._streamSamples := []
        if (!state.HasOwnProp("_streamZeroStreak"))
            state._streamZeroStreak := 0

        ; Reset sliding window cleanly on fresh stream start or reconnect recovery
        if (prevState == 0 || state.streamReconnecting) {
            if (state.streamReconnecting)
                state.streamBitrateKbps := 0.0
            state._streamPrevBytes := (outputBytes >= 0) ? Integer(outputBytes) : -1
            state._streamPrevTick := Integer(nowTick)
            state._streamPrevDurationMs := Integer(outputDurationMs)
            state._streamZeroStreak := 0
            state._streamSamples := []
            if (outputBytes >= 0 && !state.streamReconnecting)
                state._streamSamples.Push({ t: Integer(nowTick), d: Integer(outputDurationMs), b: Integer(outputBytes) })
        } else if (outputBytes >= 0) {
            curB := Integer(outputBytes)
            curT := Integer(nowTick)
            curD := Integer(outputDurationMs)
            prevB := state.HasOwnProp("_streamPrevBytes") ? Integer(state._streamPrevBytes) : -1
            if (prevB > curB) {
                ; Counter restarted (stream restarted / encoder reset)
                state.streamBitrateKbps := 0.0
                state._streamZeroStreak := 0
                state._streamSamples := [{ t: curT, d: curD, b: curB }]
            } else {
                if (state._streamSamples.Length == 0 && prevB >= 0 && state.HasOwnProp("_streamPrevTick") && state._streamPrevTick > 0) {
                    prevDurSeed := state.HasOwnProp("_streamPrevDurationMs") ? Integer(state._streamPrevDurationMs) : -1
                    state._streamSamples.Push({ t: Integer(state._streamPrevTick), d: prevDurSeed, b: prevB })
                }
                state._streamSamples.Push({ t: curT, d: curD, b: curB })
                ; Trim samples older than ~2.2s while always retaining >= 2 samples (1.5s-2.0s OBS-parity sliding window)
                while (state._streamSamples.Length > 2) {
                    nxt := state._streamSamples[2]
                    nxtSpan := (curD >= 0 && nxt.d >= 0 && curD > nxt.d) ? (curD - nxt.d) : (curT - nxt.t)
                    if (nxtSpan >= 1500)
                        state._streamSamples.RemoveAt(1)
                    else
                        break
                }
                if (state._streamSamples.Length >= 2) {
                    oldest := state._streamSamples[1]
                    dtMs := (curD >= 0 && oldest.d >= 0 && curD > oldest.d)
                        ? (curD - oldest.d)
                        : (curT - oldest.t)
                    bytesDelta := curB - oldest.b
                    if (dtMs >= 200 && bytesDelta >= 0) {
                        if (bytesDelta == 0) {
                            state._streamZeroStreak += 1
                            if (state._streamZeroStreak >= 2 || dtMs >= 1800)
                                state.streamBitrateKbps := 0.0
                        } else {
                            state._streamZeroStreak := 0
                            ; Exact OBS Studio decimal kbps formula: deltaBytes * 8 / 1000 / elapsedSec == deltaBytes * 8 / elapsedMs
                            state.streamBitrateKbps := (Float(bytesDelta) * 8.0) / Float(dtMs)
                        }
                    }
                }
            }
            state._streamPrevBytes := curB
            state._streamPrevTick := curT
            state._streamPrevDurationMs := curD
        }

        totF := state.HasOwnProp("streamTotalFrames") ? Integer(state.streamTotalFrames) : 0
        skpF := state.HasOwnProp("streamSkippedFrames") ? Integer(state.streamSkippedFrames) : 0
        durM := state.HasOwnProp("streamDurationMs") ? Integer(state.streamDurationMs) : 0
        curK := state.HasOwnProp("streamBitrateKbps") ? Float(state.streamBitrateKbps) : 0.0
        zeroStreak := state.HasOwnProp("_streamZeroStreak") ? Integer(state._streamZeroStreak) : 0
        skipPct := (totF > 0) ? ((Float(skpF) * 100.0) / Float(totF)) : 0.0

        isCrit := state.streamReconnecting
            || (state.streamCongestion >= 0.7)
            || (skipPct >= 5.0)
            || (durM >= 5000 && curK <= 0.0 && outputBytes >= 0 && zeroStreak >= 2)
        isDegr := !isCrit && (state.streamCongestion >= UIConstants.STREAM_CONGESTION_WARN || deltaSkip > 0 || skipPct >= 1.0)
        state.streamHealthState := isCrit ? "critical" : (isDegr ? "degraded" : "healthy")
        isWarn := (newState == 2) || isCrit || isDegr
        effectiveState := isWarn ? 2 : 1
    }

    stateChanged := (prevState != effectiveState)
    healthChanged := (prevHealth != state.streamHealthState)
    kbpsChanged := (Round(prevKbps) != Round(state.streamBitrateKbps))
    state.streamState := effectiveState
    if (state.HasOwnProp("streamTimerFn") && state.streamTimerFn) {
        if (effectiveState != 0 && cfg.EnableWS && state.obsConnected) {
            if (!state.HasOwnProp("_streamTimerRunning") || !state._streamTimerRunning) {
                state._streamTimerRunning := true
                SetTimer(state.streamTimerFn, UIConstants.STREAM_POLL_INTERVAL_MS)
            }
        } else {
            state._streamTimerRunning := false
            SetTimer(state.streamTimerFn, 0)
        }
    }
    if (effectiveState == 0 && state.HasOwnProp("obsConnected") && !state.obsConnected)
        CloseStreamDetailsPopover(state)

    prevWarn := (prevState == 2)
    currWarn := (effectiveState == 2)
    state.streamDropWarn := currWarn
    if (prevWarn != currWarn || healthChanged || stateChanged) {
        _NotifyHostTelemetryChanged(cfg, state, true)
        if (prevWarn != currWarn && cfg.HasOwnProp("HudVisibilityMode") && (cfg.HudVisibilityMode = "MutedOrAlert" || cfg.HudVisibilityMode = "CornerTallyDot") && IsSet(UpdateHudVisibility))
            try UpdateHudVisibility(cfg, state)
    }

    if (stateChanged || healthChanged || kbpsChanged) {
        oldW := state.streamW
        if (stateChanged)
            state.ComputeDimensions(cfg)
        if (!IsHudSuppressed(cfg) && cfg.ShowExtraHuds && cfg.EnableWS && (!cfg.HasOwnProp("ShowStreamHud") || cfg.ShowStreamHud)) {
            if (state.streamW != oldW && !state.isDraggingHud) {
                UpdateHudLayout(state, state.savedX, state.savedY)
            }
            if (stateChanged)
                ApplyStreamAppearance(cfg, state)
            ApplyBitrateAppearance(cfg, state)
        }
    }
    UpdateStreamDetailsPopover(cfg, state)
}

ApplyStreamAppearance(cfg, state) {
    if (!IsGuiValid(state.StreamGui))
        return false

    pos := ComputeHudLayout(state, state.savedX, state.savedY)
    if (state.streamState == 2) {
        bg := state.colors.streamWarn, brd := state.colors.streamBorderWarn, ic := cfg.MonoIcon ? state.colors.streamIconWarn : "FFFFFF"
        glyph := Chr(0xE7BA), lbl := "WARN"
    } else if (state.streamState == 1) {
        bg := state.colors.streamLive, brd := state.colors.streamBorderLive, ic := cfg.MonoIcon ? state.colors.streamIconLive : "FFFFFF"
        glyph := Chr(0xE93E), lbl := "LIVE"
    } else {
        bg := state.colors.streamOff, brd := state.colors.streamBorderOff, ic := cfg.MonoIcon ? state.colors.streamIconOff : "D1D5DB"
        glyph := Chr(0xE93E), lbl := "OFF"
    }
    contentArgb := Gdip.HexToArgb(ic)

    if (cfg.ShowText) {
        sIconW := Round(UIConstants.STREAM_ICON_W * cfg.IndicatorScale)
        sIconX := Round(UIConstants.STREAM_ICON_X * cfg.IndicatorScale)
        sGap := Round(UIConstants.LABEL_GAP_X * cfg.IndicatorScale)
        sTextX := sIconX + sIconW + sGap
        sTextW := Max(UIConstants.MIN_TEXT_WIDTH, state.streamW - sTextX - sIconX)
        iconCfg := {text: glyph, font: state.IconFont, size: state.subIconSize, color: contentArgb, x: sIconX, w: sIconW}
        labelCfg := {text: lbl, size: state.subTextSize, bold: true, color: contentArgb, x: sTextX, w: sTextW, align: 0, autoFit: true}
    } else {
        iconCfg := {text: glyph, font: state.IconFont, size: state.subIconSize, color: contentArgb, x: 0, w: pos.streamW}
        labelCfg := ""
    }

    streamHold := state.HasOwnProp("streamHoldProgress") ? Float(state.streamHoldProgress) : 0.0
    streamStage := state.HasOwnProp("streamHoldStage") ? Integer(state.streamHoldStage) : 0
    streamHoldCol := (streamStage >= 2) ? 0xFFEF4444 : 0xFFF59E0B
    return Gdip.RenderPill(state.StreamGui.Hwnd, pos.streamX, pos.streamY, pos.streamW, pos.streamH, Gdip.HexToArgb(bg), Gdip.BgrToArgb(brd), state.baseAlpha, GetCornerRadius(cfg, pos.streamH), iconCfg, labelCfg, 0.0, 0, streamHold, streamHoldCol)
}

ApplyBitrateAppearance(cfg, state) {
    if (!IsObject(state) || !state.HasOwnProp("BitrateGui") || !IsGuiValid(state.BitrateGui))
        return false

    pos := ComputeHudLayout(state, state.savedX, state.savedY)
    hState := state.HasOwnProp("streamHealthState") ? state.streamHealthState : "offline"
    reconn := state.HasOwnProp("streamReconnecting") && state.streamReconnecting
    kbps := state.HasOwnProp("streamBitrateKbps") ? Float(state.streamBitrateKbps) : 0.0

    if (hState = "critical") {
        bg := state.colors.bitrateCritical, brd := state.colors.bitrateBorderCritical, ic := cfg.MonoIcon ? state.colors.bitrateIconCritical : "FFFFFF"
    } else if (hState = "degraded") {
        bg := state.colors.bitrateDegraded, brd := state.colors.bitrateBorderDegraded, ic := cfg.MonoIcon ? state.colors.bitrateIconDegraded : "FFFFFF"
    } else if (hState = "healthy") {
        bg := state.colors.bitrateHealthy, brd := state.colors.bitrateBorderHealthy, ic := cfg.MonoIcon ? state.colors.bitrateIconHealthy : "FFFFFF"
    } else {
        bg := state.colors.bitrateOff, brd := state.colors.bitrateBorderOff, ic := cfg.MonoIcon ? state.colors.bitrateIconOff : "D1D5DB"
    }
    contentArgb := Gdip.HexToArgb(ic)

    if (cfg.ShowText) {
        bIconW := Round(UIConstants.BITRATE_ICON_W * cfg.IndicatorScale)
        bIconX := Round(UIConstants.BITRATE_ICON_X * cfg.IndicatorScale)
        bGap := Round(UIConstants.LABEL_GAP_X * cfg.IndicatorScale)
        bTextX := bIconX + bIconW + bGap
        bTextW := Max(UIConstants.MIN_TEXT_WIDTH, pos.bitrateW - bTextX - bIconX)
        lbl := _FormatBitratePillLabel(kbps, hState, reconn)
        iconCfg := {text: Chr(0xE9D9), font: state.IconFont, size: Max(1, Round(state.subIconSize * 0.92)), color: contentArgb, x: bIconX, w: bIconW}
        labelCfg := {text: lbl, size: state.subTextSize, bold: true, color: contentArgb, x: bTextX, w: bTextW, align: 0, autoFit: true}
    } else {
        shortLbl := (hState = "offline") ? "--" : (reconn ? "!" : (Round(kbps / 1000.0, 1) "M"))
        iconCfg := ""
        labelCfg := {text: shortLbl, size: Max(1, Round(state.subTextSize * 0.95)), bold: true, color: contentArgb, x: 0, w: pos.bitrateW, align: 1, autoFit: true}
    }

    bitrateHold := state.HasOwnProp("bitrateHoldProgress") ? Float(state.bitrateHoldProgress) : 0.0
    bitrateStage := state.HasOwnProp("bitrateHoldStage") ? Integer(state.bitrateHoldStage) : 0
    bitrateHoldCol := (bitrateStage >= 2) ? 0xFF38BDF8 : 0xFFF59E0B
    return Gdip.RenderPill(state.BitrateGui.Hwnd, pos.bitrateX, pos.bitrateY, pos.bitrateW, pos.bitrateH, Gdip.HexToArgb(bg), Gdip.BgrToArgb(brd), state.baseAlpha, GetCornerRadius(cfg, pos.bitrateH), iconCfg, labelCfg, 0.0, 0, bitrateHold, bitrateHoldCol)
}

SyncVCamState(cfg, state, isActive) {
    active := !!isActive
    if (state.vcamActive != active) {
        state.vcamActive := active
        if (!IsHudSuppressed(cfg) && cfg.ShowExtraHuds && cfg.EnableWS && (!cfg.HasOwnProp("ShowRow2RecChatHud") || cfg.ShowRow2RecChatHud))
            ApplyVCamAppearance(cfg, state)
    }
}

ApplyVCamAppearance(cfg, state) {
    if (!IsGuiValid(state.VCamGui))
        return false

    pos := ComputeHudLayout(state, state.savedX, state.savedY)
    if (state.vcamActive) {
        bg := state.colors.vcamOn, brd := state.colors.vcamBorderOn, ic := cfg.MonoIcon ? state.colors.vcamIconOn : "FFFFFF"
    } else {
        bg := state.colors.vcamOff, brd := state.colors.vcamBorderOff, ic := cfg.MonoIcon ? state.colors.vcamIconOff : "D1D5DB"
    }
    contentArgb := Gdip.HexToArgb(ic)

    if (cfg.ShowText) {
        vIconW := Round(UIConstants.VCAM_ICON_W * cfg.IndicatorScale)
        vIconX := Round(UIConstants.VCAM_ICON_X * cfg.IndicatorScale)
        vGap := Round(UIConstants.LABEL_GAP_X * cfg.IndicatorScale)
        vTextX := vIconX + vIconW + vGap
        vTextW := Max(UIConstants.MIN_TEXT_WIDTH, state.vcamW - vTextX - vIconX)
        iconCfg := {text: Chr(0xE714), font: state.IconFont, size: state.subIconSize, color: contentArgb, x: vIconX, w: vIconW}
        labelCfg := {text: "VCAM", size: state.subTextSize, bold: true, color: contentArgb, x: vTextX, w: vTextW, align: 0, autoFit: true}
    } else {
        iconCfg := {text: Chr(0xE714), font: state.IconFont, size: state.subIconSize, color: contentArgb, x: 0, w: pos.vcamW}
        labelCfg := ""
    }

    vcamHold := state.HasOwnProp("vcamHoldProgress") ? Float(state.vcamHoldProgress) : 0.0
    vcamStage := state.HasOwnProp("vcamHoldStage") ? Integer(state.vcamHoldStage) : 0
    vcamHoldCol := (vcamStage >= 2) ? 0xFF38BDF8 : 0xFFF59E0B
    return Gdip.RenderPill(state.VCamGui.Hwnd, pos.vcamX, pos.vcamY, pos.vcamW, pos.vcamH, Gdip.HexToArgb(bg), Gdip.BgrToArgb(brd), state.baseAlpha, GetCornerRadius(cfg, pos.vcamH), iconCfg, labelCfg, 0.0, 0, vcamHold, vcamHoldCol)
}

RenderAllHudPills(cfg, state) {
    ApplyMicAppearance(cfg, state)
    ApplyChatAppearance(cfg, state)
    ApplyZoomRecAppearance(cfg, state)
    ApplyRecAppearance(cfg, state)
    ApplyVCamAppearance(cfg, state)
    ApplyStudioAppearance(cfg, state)
    ApplyFreezeAppearance(cfg, state)
    ApplySceneAppearance(cfg, state)
    ApplyStreamAppearance(cfg, state)
    ApplyBitrateAppearance(cfg, state)
}

SyncSceneState(cfg, state, sceneName) {
    if (sceneName != "" && state.currentSceneName != sceneName) {
        if (state.HasOwnProp("sceneMarqueeTimerFn") && state.sceneMarqueeTimerFn)
            SetTimer(state.sceneMarqueeTimerFn, 0)
        if (state.HasOwnProp("currentSceneName") && state.currentSceneName != "")
            state.previousProgramScene := state.currentSceneName
        state.currentSceneName := sceneName
        state.sceneMarqueeOffset := 0
        state.sceneMarqueePhase := "pause_start"
        state.sceneMarqueeTicks := 0
        if (state.HasMethod("ComputeDimensions"))
            state.ComputeDimensions(cfg)
        if (!IsHudSuppressed(cfg) && cfg.ShowExtraHuds && (!state.HasOwnProp("isDraggingHud") || !state.isDraggingHud) && state.HasOwnProp("SceneGui") && IsGuiValid(state.SceneGui)) {
            UpdateHudLayout(state, state.savedX, state.savedY)
            ApplySceneAppearance(cfg, state)
        }
        _NotifyHostTelemetryChanged(cfg, state, true)
        if (IsSet(SessionTimeline) && (cfg is Config))
            SessionTimeline.Record("Scene", "Scene -> " sceneName, state, (state.HasOwnProp("obsConnected") && state.obsConnected) ? "OBS Program" : "", -1, "", true)
        if state.HasOwnProp("refreshHelpFn") && state.refreshHelpFn
            try state.refreshHelpFn.Call()
    }
}

ApplySceneAppearance(cfg, state, fromMarqueeTick := false) {
    if (!IsObject(state) || !state.HasOwnProp("SceneGui") || !IsGuiValid(state.SceneGui))
        return false

    pos := ComputeHudLayout(state, state.savedX, state.savedY)
    scPad := Round(UIConstants.SCENE_PAD_X * cfg.IndicatorScale)
    availW := Max(UIConstants.MIN_TEXT_WIDTH, pos.sceneW - 2 * scPad)

    fitFontPt := Float(state.miniTextSize)
    minFontPt := Max(6.5, Round(7.5 * cfg.IndicatorScale, 1))
    cacheKey := state.currentSceneName "|" cfg.IndicatorScale "|" availW "|" fitFontPt
    if (state.HasOwnProp("_sceneMeasureCache") && IsObject(state._sceneMeasureCache) && state._sceneMeasureCache.key == cacheKey) {
        cachedM := state._sceneMeasureCache
        fullW := cachedM.fullW
        fitFontPt := cachedM.fitFontPt
        marqueeFontPt := cachedM.marqueeFontPt
        nameW := cachedM.nameW
        dotChar := cachedM.dotChar
        dotW := cachedM.dotW
    } else {
        fullW := Gdip.MeasureTextWidthFloat(state.currentSceneName, "Segoe UI", fitFontPt, 1, false)
        while (fullW > Float(availW) && fitFontPt > minFontPt) {
            fitFontPt := Max(minFontPt, Round(fitFontPt - 0.5, 1))
            fullW := Gdip.MeasureTextWidthFloat(state.currentSceneName, "Segoe UI", fitFontPt, 1, false)
        }
        marqueeFontPt := Max(7.0, Round(8.0 * cfg.IndicatorScale, 1))
        nameW := (fullW > Float(availW)) ? Gdip.MeasureTextWidthFloat(state.currentSceneName, "Segoe UI", marqueeFontPt, 1, false) : fullW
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

    sceneTextArgb := Gdip.HexToArgb(state.colors.HasOwnProp("sceneText") ? state.colors.sceneText : "FFFFFF")
    if (fullW <= Float(availW)) {
        if (state.HasOwnProp("sceneMarqueeTimerFn") && state.sceneMarqueeTimerFn)
            SetTimer(state.sceneMarqueeTimerFn, 0)
        state.sceneMarqueeMaxOffset := 0.0
        state.sceneMarqueeOffset := 0.0
        labelCfg := {
            text: state.currentSceneName,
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
            if (!IsHudSuppressed(cfg) && cfg.ShowExtraHuds && cfg.EnableWS && state.HasOwnProp("sceneMarqueeTimerFn") && state.sceneMarqueeTimerFn)
                SetTimer(state.sceneMarqueeTimerFn, 25)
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
                { text: state.currentSceneName, x: x1, w: nameW + 8.0 },
                { text: dotChar, x: xDot, w: dotW + 8.0 },
                { text: state.currentSceneName, x: x2, w: nameW + 8.0 }
            ]
        }
    }
    sceneHold := state.HasOwnProp("sceneHoldProgress") ? Float(state.sceneHoldProgress) : 0.0
    sceneStage := state.HasOwnProp("sceneHoldStage") ? Integer(state.sceneHoldStage) : 0
    scHoldCol := (sceneStage == 1) ? 0xFFF59E0B : 0xFF06B6D4
    return Gdip.RenderPill(state.SceneGui.Hwnd, pos.sceneX, pos.sceneY, pos.sceneW, pos.sceneH, Gdip.HexToArgb(state.colors.scene), Gdip.BgrToArgb(state.colors.sceneBorder), state.baseAlpha, GetCornerRadius(cfg, pos.sceneH), "", labelCfg, 0.0, 0, sceneHold, scHoldCol)
}

SceneMarqueeTick(cfg, state) {
    if (!IsObject(state.SceneGui) || !cfg.ShowIndicator || !cfg.ShowExtraHuds || !cfg.EnableWS || state.sceneMarqueeMaxOffset <= 0) {
        if (state.HasOwnProp("sceneMarqueeTimerFn") && state.sceneMarqueeTimerFn)
            SetTimer(state.sceneMarqueeTimerFn, 0)
        return
    }
    if (state.isDraggingHud)
        return

    ; Initial 1.5s pause (60 x 25ms) after a scene change, then calm 16*scale px/s loop.
    if (state.sceneMarqueePhase = "pause_start") {
        state.sceneMarqueeTicks += 1
        if (state.sceneMarqueeTicks < 60)
            return
        state.sceneMarqueeTicks := 0
        state.sceneMarqueePhase := "scroll_left"
        state.sceneMarqueeLastTick := A_TickCount
        return
    }
    nowTick := A_TickCount
    dtMs := (state.HasOwnProp("sceneMarqueeLastTick") && state.sceneMarqueeLastTick > 0) ? (nowTick - state.sceneMarqueeLastTick) : 0
    state.sceneMarqueeLastTick := nowTick
    dtSec := (dtMs > 0) ? Min(0.05, dtMs / 1000.0) : 0.025
    stepPx := 16.0 * Float(cfg.IndicatorScale) * dtSec
    singleSpan := (state.HasOwnProp("sceneMarqueeSpan") && state.sceneMarqueeSpan > 0) ? Float(state.sceneMarqueeSpan) : Max(1.0, Float(state.sceneMarqueeTextW) + 28.0 * Float(cfg.IndicatorScale))
    state.sceneMarqueeOffset := Mod(Float(state.sceneMarqueeOffset) + stepPx, singleSpan)
    ApplySceneAppearance(cfg, state, true)
}

FormatElapsedShort(sec) {
    s := Max(0, Integer(sec))
    hrs := s // 3600
    mins := Mod(s, 3600) // 60
    secs := Mod(s, 60)
    if (hrs > 0)
        return Format("{}:{:02}:{:02}", hrs, mins, secs)
    return Format("{:02}:{:02}", mins, secs)
}

RecTimerTick(cfg, state) {
    if (!IsObject(state) || state.recState != 1) {
        if (IsObject(state)) {
            state._recTimerRunning := false
            if (state.HasOwnProp("recTimerFn") && state.recTimerFn)
                SetTimer(state.recTimerFn, 0)
        }
        return
    }
    if (state.HasOwnProp("obsRecState") && state.obsRecState == 1) {
        if (state.HasOwnProp("obsRecAnchorTick") && state.obsRecAnchorTick > 0)
            state.obsRecElapsedSec := Max(0, Integer((state.obsRecAnchorMs + (A_TickCount - state.obsRecAnchorTick)) // 1000))
        else
            state.obsRecElapsedSec += 1
    }
    if (state.HasOwnProp("confRecState") && state.confRecState == 1)
        state.confRecElapsedSec += 1

    activeMax := 0
    if (state.HasOwnProp("obsRecState") && state.obsRecState == state.recState)
        activeMax := Max(activeMax, state.obsRecElapsedSec)
    if (state.HasOwnProp("confRecState") && state.confRecState == state.recState)
        activeMax := Max(activeMax, state.confRecElapsedSec)
    state.recElapsedSec := activeMax

    state._recPollCounter := (state.HasOwnProp("_recPollCounter") ? state._recPollCounter : 0) + 1
    if (Mod(state._recPollCounter, 15) == 0 && state.HasOwnProp("obsConnected") && state.obsConnected && state.HasOwnProp("obsWs") && IsObject(state.obsWs)) {
        if (state.HasOwnProp("obsRecState") && state.obsRecState == 1)
            SendObsRequest(state.obsWs, "GetRecordStatus", "PollRecStatus")
        SendObsRequest(state.obsWs, "GetStats", "PollObsStats")
    }

    if (Mod(state.recElapsedSec, 5) == 0)
        _NotifyHostTelemetryChanged(cfg, state, true)
    if (cfg.ShowIndicator && cfg.ShowExtraHuds && (!cfg.HasOwnProp("ShowRecTimer") || cfg.ShowRecTimer) && !state.isDraggingHud) {
        if (IsGuiValid(state.ZoomRecGui) && state.HasOwnProp("confRecState") && state.confRecState == 1)
            ApplyZoomRecAppearance(cfg, state)
        if (IsGuiValid(state.RecGui)) {
            if (cfg.ShowText) {
                oldW := state.recW
                state.ComputeDimensions(cfg)
                if (state.recW != oldW) {
                    UpdateHudLayout(state, state.savedX, state.savedY)
                    ApplyVCamAppearance(cfg, state)
                }
            }
            ApplyRecAppearance(cfg, state)
        }
    }
}

ToggleRecTimer(cfg, state := "", *) {
    ToggleBoolSetting(cfg, state, "ShowRecTimer")
    if (IsObject(state) && state.HasOwnProp("refreshHudFn") && state.refreshHudFn)
        try state.refreshHudFn.Call()
}

GetRecLabelPrefix(cfg, state) {
    ; "OBS " / "ZM " / "BOTH " when OBS and conferencing tracking are both enabled and ShowText is on.
    if (!IsObject(cfg) || !IsObject(state) || !state.HasOwnProp("recSourceTag") || state.recSourceTag = "")
        return ""
    if (!cfg.HasOwnProp("ShowText") || !cfg.ShowText)
        return ""
    if (!(cfg.HasOwnProp("EnableWS") && cfg.EnableWS && cfg.HasOwnProp("EnableZoom") && cfg.EnableZoom))
        return ""
    return state.recSourceTag " "
}

GetRecBreakdownText(state) {
    static names := Map(0, "idle", 1, "REC", 2, "PAUSED")
    if (!IsObject(state) || !state.HasOwnProp("obsRecState"))
        return ""
    return Format("Recording: OBS {} {} | Conferencing {} {}"
        , names[state.obsRecState], FormatElapsedShort(state.obsRecElapsedSec)
        , names[state.confRecState], FormatElapsedShort(state.confRecElapsedSec))
}

SyncRecState(cfg, state, newState, initialDurationMs := -1, source := "obs") {
    ; source: "obs" (OBS WebSocket recording) or "conf" (Zoom/Teams UIA recording).
    ; state.recState is the unified state: Recording if any source records, else Paused if any paused.
    if (!IsObject(state))
        return false
    isConf := (source = "conf")
    prevState := state.HasOwnProp("recState") ? state.recState : 0
    prevTag := state.HasOwnProp("recSourceTag") ? state.recSourceTag : ""
    prevSrcState := isConf ? (state.HasOwnProp("confRecState") ? state.confRecState : 0) : (state.HasOwnProp("obsRecState") ? state.obsRecState : 0)
    durProvided := (initialDurationMs >= 0)

    srcElapsed := isConf ? (state.HasOwnProp("confRecElapsedSec") ? state.confRecElapsedSec : 0) : (state.HasOwnProp("obsRecElapsedSec") ? state.obsRecElapsedSec : 0)
    if (durProvided)
        srcElapsed := Max(0, Integer(initialDurationMs // 1000))
    else if (newState == 0)
        srcElapsed := 0
    else if (prevSrcState == 0 && newState == 1)
        srcElapsed := 0
    if (isConf) {
        state.confRecState := newState
        state.confRecElapsedSec := srcElapsed
        if (!state.HasOwnProp("obsRecState"))
            state.obsRecState := 0
        if (!state.HasOwnProp("obsRecElapsedSec"))
            state.obsRecElapsedSec := 0
    } else {
        if (durProvided) {
            state.obsRecAnchorMs := Integer(initialDurationMs)
            state.obsRecAnchorTick := A_TickCount
        } else if (newState == 0) {
            state.obsRecAnchorMs := 0
            state.obsRecAnchorTick := 0
        } else if (newState == 1 && prevSrcState != 1) {
            state.obsRecAnchorMs := srcElapsed * 1000
            state.obsRecAnchorTick := A_TickCount
        } else if (newState == 2 && prevSrcState == 1 && state.HasOwnProp("obsRecAnchorTick") && state.obsRecAnchorTick > 0) {
            state.obsRecAnchorMs := Max(0, state.obsRecAnchorMs + (A_TickCount - state.obsRecAnchorTick))
            state.obsRecAnchorTick := 0
            srcElapsed := Integer(state.obsRecAnchorMs // 1000)
        }
        state.obsRecState := newState
        state.obsRecElapsedSec := srcElapsed
        if (!state.HasOwnProp("confRecState"))
            state.confRecState := 0
        if (!state.HasOwnProp("confRecElapsedSec"))
            state.confRecElapsedSec := 0
    }

    obsSt := state.obsRecState, confSt := state.confRecState
    unified := (obsSt == 1 || confSt == 1) ? 1 : ((obsSt == 2 || confSt == 2) ? 2 : 0)
    state.recSourceTag := (obsSt > 0 && confSt > 0) ? "BOTH" : (obsSt > 0 ? "OBS" : (confSt > 0 ? "ZM" : ""))

    activeMax := 0
    if (obsSt == unified)
        activeMax := Max(activeMax, state.obsRecElapsedSec)
    if (confSt == unified)
        activeMax := Max(activeMax, state.confRecElapsedSec)
    otherSrcState := isConf ? obsSt : confSt
    stateChanged := (prevState != unified)
    tagChanged := (prevTag != state.recSourceTag)
    if (unified == 0) {
        state.recElapsedSec := 0
    } else if (durProvided) {
        state.recElapsedSec := activeMax
    } else if (prevState == 0 && unified == 1) {
        state.recElapsedSec := 0
    } else if (newState == 0 && otherSrcState > 0) {
        state.recElapsedSec := activeMax
    }
    newState := unified
    state.recState := newState
    if (state.HasOwnProp("recTimerFn") && state.recTimerFn) {
        if (newState == 1) {
            ; #6: Guard against re-arming an already-running 1000ms timer (500ms Zoom polls previously reset the countdown forever!)
            if (!state.HasOwnProp("_recTimerRunning") || !state._recTimerRunning) {
                state._recTimerRunning := true
                SetTimer(state.recTimerFn, 1000)
            }
        } else {
            state._recTimerRunning := false
            SetTimer(state.recTimerFn, 0)
        }
    }

    if (stateChanged || durProvided || tagChanged) {
        if (stateChanged && IsSet(SessionTimeline) && (cfg is Config)) {
            recEvt := (newState == 1) ? ((prevState == 2) ? "Recording Resumed" : "Recording Started")
                : ((newState == 2) ? "Recording Paused" : "Recording Stopped")
            SessionTimeline.Record("Recording", recEvt, state, "", -1, "", true)
        }
        _NotifyHostTelemetryChanged(cfg, state, true)
        oldW := state.HasOwnProp("recW") ? state.recW : 0
        if (state.HasMethod("ComputeDimensions"))
            state.ComputeDimensions(cfg)
        if (IsObject(state.HasOwnProp("_zoomTimerUpdate")) || true) {
            if (!IsHudSuppressed(cfg) && cfg.ShowExtraHuds && state.HasOwnProp("ZoomRecGui") && IsGuiValid(state.ZoomRecGui))
                ApplyZoomRecAppearance(cfg, state)
        }
        if (!IsHudSuppressed(cfg) && cfg.ShowExtraHuds && state.HasOwnProp("RecGui") && IsGuiValid(state.RecGui)) {
            if (state.HasOwnProp("recW") && state.recW != oldW && (!state.HasOwnProp("isDraggingHud") || !state.isDraggingHud)) {
                UpdateHudLayout(state, state.savedX, state.savedY)
                ApplyVCamAppearance(cfg, state)
            }
            ApplyRecAppearance(cfg, state)
        }
    }
}

ApplyRecAppearance(cfg, state) {
    if (!IsGuiValid(state.RecGui))
        return false

    pos := ComputeHudLayout(state, state.savedX, state.savedY)
    showTimer := (!cfg.HasOwnProp("ShowRecTimer") || cfg.ShowRecTimer) && state.HasOwnProp("obsRecElapsedSec")
    obsSt := state.HasOwnProp("obsRecState") ? state.obsRecState : state.recState
    obsSec := state.HasOwnProp("obsRecElapsedSec") ? state.obsRecElapsedSec : state.recElapsedSec
    if (obsSt == 1) {
        bg := state.colors.recActive, brd := state.colors.recBorderActive, ic := cfg.MonoIcon ? state.colors.recIconActive : "FFFFFF"
        glyph := Chr(0xE7C8)
        lbl := showTimer ? ("REC " FormatElapsedShort(obsSec)) : "REC"
    } else if (obsSt == 2) {
        bg := state.colors.recPaused, brd := state.colors.recBorderPaused, ic := cfg.MonoIcon ? state.colors.recIconPaused : "FFFFFF"
        glyph := Chr(0xE769)
        lbl := showTimer ? ("PAUSED " FormatElapsedShort(obsSec)) : "PAUSED"
    } else {
        bg := state.colors.recOff, brd := state.colors.recBorderOff, ic := cfg.MonoIcon ? state.colors.recIconOff : "D1D5DB"
        glyph := Chr(0xE71A), lbl := "NOT REC"
    }
    if (cfg.ShowText) {
        if (state.HasOwnProp("isPanic") && state.isPanic)
            lbl .= " [PANIC]"
        else if (state.HasOwnProp("isStandby") && state.isStandby)
            lbl .= " [BRB]"
        if (state.HasOwnProp("timerState") && (state.timerState = "running" || state.timerState = "overtime") && state.HasOwnProp("timerRemainingSec"))
            lbl .= " T:" FormatElapsedShort(Max(0, Integer(state.timerRemainingSec)))
    }
    contentArgb := Gdip.HexToArgb(ic)

    if (cfg.ShowText) {
        rIconW := Round(UIConstants.REC_ICON_W * cfg.IndicatorScale)
        rIconX := Round(UIConstants.REC_ICON_X * cfg.IndicatorScale)
        rTextX := rIconX + rIconW + Round(UIConstants.LABEL_GAP_X * cfg.IndicatorScale)
        rTextW := Max(UIConstants.MIN_TEXT_WIDTH, state.recW - rTextX - rIconX)
        iconCfg := {text: glyph, font: state.IconFont, size: state.subIconSize, color: contentArgb, x: rIconX, w: rIconW}
        labelCfg := {text: lbl, size: state.subTextSize, bold: true, color: contentArgb, x: rTextX, w: rTextW, align: 0, autoFit: true}
    } else {
        iconCfg := {text: glyph, font: state.IconFont, size: state.subIconSize, color: contentArgb, x: 0, w: pos.recW}
        labelCfg := ""
    }

    recHold := state.HasOwnProp("recHoldProgress") ? Float(state.recHoldProgress) : 0.0
    recStage := state.HasOwnProp("recHoldStage") ? Integer(state.recHoldStage) : 0
    holdCol := (recStage == 1) ? 0xFFF59E0B : ((recStage == 2) ? 0xFFEF4444 : ((recHold > 0.001) ? _LerpArgb(0xFFF59E0B, 0xFFEF4444, recHold) : 0))
    return Gdip.RenderPill(state.RecGui.Hwnd, pos.recX, pos.recY, pos.recW, pos.recH, Gdip.HexToArgb(bg), Gdip.BgrToArgb(brd), state.baseAlpha, GetCornerRadius(cfg, pos.recH), iconCfg, labelCfg, 0.0, 0, recHold, holdCol)
}

GetMuteAudioCueTones(isMuted) {
    return isMuted
        ? { f1: 880, d1: 65, f2: 520, d2: 95 }
        : { f1: 520, d1: 65, f2: 880, d2: 95 }
}

_BuildDualToneWavBuffer(f1, d1Ms, f2, d2Ms, sampleRate := 22050, amp := 0.24) {
    n1 := Max(1, Round(sampleRate * d1Ms / 1000.0))
    nGap := Max(0, Round(sampleRate * 8 / 1000.0))
    n2 := Max(1, Round(sampleRate * d2Ms / 1000.0))
    totalSamples := n1 + nGap + n2
    dataBytes := totalSamples * 2
    buf := Buffer(44 + dataBytes, 0)

    ; Standard 44-byte RIFF/WAVE 16-bit mono PCM header
    NumPut("UInt", 0x46464952, buf, 0)         ; "RIFF"
    NumPut("UInt", 36 + dataBytes, buf, 4)
    NumPut("UInt", 0x45564157, buf, 8)         ; "WAVE"
    NumPut("UInt", 0x20746D66, buf, 12)        ; "fmt "
    NumPut("UInt", 16, buf, 16)
    NumPut("UShort", 1, buf, 20)               ; PCM
    NumPut("UShort", 1, buf, 22)               ; Mono
    NumPut("UInt", sampleRate, buf, 24)
    NumPut("UInt", sampleRate * 2, buf, 28)
    NumPut("UShort", 2, buf, 32)
    NumPut("UShort", 16, buf, 34)
    NumPut("UInt", 0x61746164, buf, 36)        ; "data"
    NumPut("UInt", dataBytes, buf, 40)

    rampSamples := Max(1, Round(sampleRate * 0.005))
    twoPi := 6.283185307179586
    maxVal := 32767.0 * amp

    Loop n1 {
        i := A_Index - 1
        env := Min(1.0, (i + 1) / rampSamples, (n1 - i) / rampSamples)
        smp := Max(-32767, Min(32767, Round(maxVal * env * Sin(twoPi * f1 * i / sampleRate))))
        NumPut("Short", smp, buf, 44 + (i * 2))
    }
    off2 := n1 + nGap
    Loop n2 {
        j := A_Index - 1
        env := Min(1.0, (j + 1) / rampSamples, (n2 - j) / rampSamples)
        smp := Max(-32767, Min(32767, Round(maxVal * env * Sin(twoPi * f2 * j / sampleRate))))
        NumPut("Short", smp, buf, 44 + ((off2 + j) * 2))
    }
    return buf
}

_ClearHudToolTip() {
    if (IsSet(HideCaptureSafeMicroToast))
        HideCaptureSafeMicroToast()
}

PlayMuteAudioCue(isMuted, async := true) {
    static wavMuted := ""
    static wavLive := ""
    if (isMuted) {
        if (!IsObject(wavMuted)) {
            tM := GetMuteAudioCueTones(true)
            wavMuted := _BuildDualToneWavBuffer(tM.f1, tM.d1, tM.f2, tM.d2)
        }
        wavBuf := wavMuted
    } else {
        if (!IsObject(wavLive)) {
            tL := GetMuteAudioCueTones(false)
            wavLive := _BuildDualToneWavBuffer(tL.f1, tL.d1, tL.f2, tL.d2)
        }
        wavBuf := wavLive
    }
    if (IsSet(g_IsTestMode) && g_IsTestMode)
        return true
    flags := async ? 0x00000007 : 0x00000006 ; SND_MEMORY | SND_NODEFAULT | (SND_ASYNC or SND_SYNC)
    try return !!DllCall("winmm\PlaySoundW", "Ptr", wavBuf.Ptr, "Ptr", 0, "UInt", flags, "Int")
    catch
        return false
}

ShowMuteToast(isMuted) {
    if (IsSet(ShowCaptureSafeMicroToast))
        ShowCaptureSafeMicroToast(isMuted ? "Mic: MUTED" : "Mic: LIVE", UIConstants.TOOLTIP_DURATION_MS)
}

ToggleBoolSetting(cfg, state, propName, remoteSection := "Appearance", primarySection := "Settings") {
    val := !cfg.%propName%
    cfg.%propName% := val
    section := (cfg is Config) ? primarySection : remoteSection
    cfg.WriteBool(section, propName, val)
    if (IsObject(state)) {
        if (state.HasOwnProp("rebuildTrayFn") && state.rebuildTrayFn)
            try state.rebuildTrayFn.Call()
        if (state.HasOwnProp("refreshHelpFn") && state.refreshHelpFn)
            try state.refreshHelpFn.Call()
    }
}

ToggleAudioCue(cfg, state := "", *) {
    ToggleBoolSetting(cfg, state, "EnableAudioCue")
}

ToggleMuteToast(cfg, state := "", *) {
    ToggleBoolSetting(cfg, state, "EnableMuteToast")
}

TogglePushToMute(cfg, state := "", *) {
    ToggleBoolSetting(cfg, state, "EnablePushToMute", "Pointer", "Pointer")
    if (cfg.EnablePushToMute && cfg.HasOwnProp("EnablePushToTalk") && cfg.EnablePushToTalk) {
        cfg.EnablePushToTalk := false
        cfg.WriteBool("Pointer", "EnablePushToTalk", false)
        if (IsObject(state)) {
            if (state.HasOwnProp("rebuildTrayFn") && state.rebuildTrayFn)
                try state.rebuildTrayFn.Call()
            if (state.HasOwnProp("refreshHelpFn") && state.refreshHelpFn)
                try state.refreshHelpFn.Call()
        }
    }
}

TogglePushToTalk(cfg, state := "", *) {
    ToggleBoolSetting(cfg, state, "EnablePushToTalk", "Pointer", "Pointer")
    if (cfg.EnablePushToTalk && cfg.HasOwnProp("EnablePushToMute") && cfg.EnablePushToMute) {
        cfg.EnablePushToMute := false
        cfg.WriteBool("Pointer", "EnablePushToMute", false)
        if (IsObject(state)) {
            if (state.HasOwnProp("rebuildTrayFn") && state.rebuildTrayFn)
                try state.rebuildTrayFn.Call()
            if (state.HasOwnProp("refreshHelpFn") && state.refreshHelpFn)
                try state.refreshHelpFn.Call()
        }
    }
}

FormatCountdownClock(sec) {
    s := Integer(sec)
    neg := (s < 0)
    absS := Abs(s)
    hrs := absS // 3600
    mins := Mod(absS, 3600) // 60
    secs := Mod(absS, 60)
    core := (hrs > 0) ? Format("{}:{:02}:{:02}", hrs, mins, secs) : Format("{:02}:{:02}", mins, secs)
    return neg ? ("-" core) : core
}

global g_StageNudgeGui := ""
global g_StageNudgeHideFn := ""

global g_StageNudgeQueue := []
global g_StageNudgeHistory := []
global g_StageNudgeActivePriority := 0
global g_StageNudgeActiveMsg := ""

GetStageNudgeHistory() {
    global g_StageNudgeHistory
    out := []
    for _, item in g_StageNudgeHistory
        out.Push(item)
    return out
}

HideStageNudgeBanner(advanceQueue := true, *) {
    global g_StageNudgeGui, g_StageNudgeHideFn, g_StageNudgeActivePriority, g_StageNudgeActiveMsg, g_StageNudgeQueue
    if (IsObject(g_StageNudgeHideFn)) {
        try SetTimer(g_StageNudgeHideFn, 0)
        g_StageNudgeHideFn := ""
    }
    if (IsObject(g_StageNudgeGui)) {
        try g_StageNudgeGui.Destroy()
    }
    g_StageNudgeGui := ""
    g_StageNudgeActivePriority := 0
    g_StageNudgeActiveMsg := ""
    if (IsSet(UnregisterAlertBanner)) {
        global AppState
        try UnregisterAlertBanner("stage_nudge", IsSet(AppState) ? AppState : "")
    }
    if (advanceQueue && g_StageNudgeQueue.Length > 0) {
        bestIdx := 1
        for idx, qItem in g_StageNudgeQueue {
            if (qItem.priority > g_StageNudgeQueue[bestIdx].priority) {
                bestIdx := idx
                break
            }
        }
        nxt := g_StageNudgeQueue.RemoveAt(bestIdx)
        _RenderStageNudgeBannerNow(nxt.message, nxt.accentHex, nxt.durationMs, nxt.sender, nxt.priority)
    }
}

ShowStageNudgeBanner(message, accentHex := "F59E0B", durationMs := 4500, sender := "", priority := -1) {
    global g_StageNudgeGui, g_StageNudgeQueue, g_StageNudgeHistory, g_StageNudgeActivePriority
    msgText := Trim(String(message))
    if (msgText = "")
        return false
    senderTxt := Trim(String(sender))
    accClean := NormalizeColorHex(accentHex, "F59E0B")
    prio := (priority >= 0) ? Integer(priority)
        : ((accClean = "EF4444" || accClean = "DC2626" || InStr(senderTxt, "Alert") || InStr(senderTxt, "Watchdog")) ? 1 : 0)

    g_StageNudgeHistory.Push({ message: msgText, sender: senderTxt, accentHex: accClean, priority: prio, tick: A_TickCount })
    if (g_StageNudgeHistory.Length > 10)
        g_StageNudgeHistory.RemoveAt(1)

    ; Never let a normal manual nudge clobber an active CRITICAL alert
    if (IsObject(g_StageNudgeGui) && g_StageNudgeActivePriority > prio) {
        if (g_StageNudgeQueue.Length < 16)
            g_StageNudgeQueue.Push({ message: msgText, accentHex: accClean, durationMs: durationMs, sender: senderTxt, priority: prio })
        return true
    }

    HideStageNudgeBanner(false)
    return _RenderStageNudgeBannerNow(msgText, accClean, durationMs, senderTxt, prio)
}

GetActiveMonitorWorkArea(state := "") {
    monCount := 1
    try monCount := MonitorGetCount()
    primMon := 1
    try primMon := MonitorGetPrimary()

    _findMonitorForPoint(px, py) {
        Loop monCount {
            mL := 0, mT := 0, mR := 0, mB := 0
            try MonitorGet(A_Index, &mL, &mT, &mR, &mB)
            if (px >= mL && px < mR && py >= mT && py < mB)
                return A_Index
        }
        return 0
    }

    chosenMon := 0
    try {
        fgHwnd := WinExist("A")
        if (fgHwnd) {
            fx := 0, fy := 0, fw := 0, fh := 0
            WinGetPos(&fx, &fy, &fw, &fh, "ahk_id " fgHwnd)
            if (fw > 0 && fh > 0)
                chosenMon := _findMonitorForPoint(fx + (fw // 2), fy + (fh // 2))
        }
    }
    if (!chosenMon) {
        try {
            pt := Buffer(8, 0)
            if (DllCall("GetCursorPos", "Ptr", pt)) {
                cx := NumGet(pt, 0, "Int")
                cy := NumGet(pt, 4, "Int")
                chosenMon := _findMonitorForPoint(cx, cy)
            }
        }
    }
    if (!chosenMon && IsObject(state)) {
        try {
            if (state.HasOwnProp("MicGui") && IsObject(state.MicGui) && WinExist("ahk_id " state.MicGui.Hwnd)) {
                hx := 0, hy := 0, hw := 0, hh := 0
                state.MicGui.GetPos(&hx, &hy, &hw, &hh)
                chosenMon := _findMonitorForPoint(hx + (hw // 2), hy + (hh // 2))
            }
        }
    }
    if (!chosenMon)
        chosenMon := primMon

    wL := 0, wT := 0, wR := A_ScreenWidth, wB := A_ScreenHeight
    try MonitorGetWorkArea(chosenMon, &wL, &wT, &wR, &wB)
    return { left: wL, top: wT, right: wR, bottom: wB, monIndex: chosenMon }
}

_RenderStageNudgeBannerNow(msgText, accentHex := "F59E0B", durationMs := 4500, senderTxt := "", prio := 0) {
    global g_StageNudgeGui, g_StageNudgeHideFn, g_StageNudgeActivePriority, g_StageNudgeActiveMsg
    if (IsSet(CaptureSafety) && !CaptureSafety.AlertsEnabled) {
        if (IsSet(HideStageNudgeBanner))
            try HideStageNudgeBanner()
        return false
    }
    fullText := (senderTxt != "") ? (senderTxt ": " msgText) : msgText
    g_StageNudgeActivePriority := prio
    g_StageNudgeActiveMsg := msgText

    nGui := ""
    try {
        nGui := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x20 +E0x08000000", "PresenterSyncStageBanner")
        ApplyWindowCaptureAffinity(nGui.Hwnd)
        isDark := IsSet(Theme) ? Theme.IsDarkMode() : true
        bgHex := isDark ? "1E293B" : "FFFFFF"
        fgHex := isDark ? "F8FAFC" : "0F172A"
        accHex := NormalizeColorHex(accentHex, "F59E0B")
        lay := IsSet(CaptureSafety) ? CaptureSafety.GetStandardBannerLayout() : { cardW: 480, accentW: 4, padX: 16, textW: 450 }
        nGui.BackColor := bgHex
        nGui.MarginX := 14
        nGui.MarginY := 10
        accentBar := nGui.Add("Progress", "x0 y0 w" lay.accentW " h80 Background" accHex " c" accHex, 100)
        nGui.SetFont("s9 w700", Theme.UiFont)
        nGui.Add("Text", "x" lay.padX " y8 w" lay.textW " +0x80 c" accHex, "STAGE NUDGE")
        nGui.SetFont("s10.5 w600", Theme.UiFont)
        nGui.Add("Text", "x" lay.padX " y+2 w" lay.textW " +0x80 c" fgHex, fullText)
        if (IsSet(CaptureSafety))
            CaptureSafety.FinalizeBannerCard(nGui, accentBar, lay.cardW)
        else
            nGui.Show("AutoSize NoActivate Hide")
        global AppState
        anchorSt := IsSet(AppState) ? AppState : ""
        if (IsSet(RegisterAlertBanner)) {
            RegisterAlertBanner("stage_nudge", nGui.Hwnd, anchorSt, 10, true)
            DllCall("user32\ShowWindow", "Ptr", nGui.Hwnd, "Int", 4) ; SW_SHOWNOACTIVATE
            DllCall("user32\SetWindowPos", "Ptr", nGui.Hwnd, "Ptr", -1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x0213)
            if (IsSet(CaptureSafety))
                CaptureSafety.ReclampMicroToastToPrimary()
        } else if (IsSet(ClampPopupToPrimaryMonitorWorkArea)) {
            ClampPopupToPrimaryMonitorWorkArea(nGui.Hwnd, 22, false)
            DllCall("user32\ShowWindow", "Ptr", nGui.Hwnd, "Int", 4) ; SW_SHOWNOACTIVATE
            DllCall("user32\SetWindowPos", "Ptr", nGui.Hwnd, "Ptr", -1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x0213)
        } else {
            nGui.GetPos(,, &gw, &gh)
            wa := IsSet(GetPrimaryMonitorWorkArea) ? GetPrimaryMonitorWorkArea() : { left: 0, top: 0, right: A_ScreenWidth, bottom: A_ScreenHeight }
            xPos := wa.left + Round(((wa.right - wa.left) - gw) / 2)
            yPos := wa.top + 22
            nGui.Show("x" xPos " y" yPos " NoActivate")
            WinSetAlwaysOnTop(1, "ahk_id " nGui.Hwnd)
        }
        g_StageNudgeGui := nGui
        if (durationMs > 0) {
            g_StageNudgeHideFn := HideStageNudgeBanner
            SetTimer(g_StageNudgeHideFn, -Integer(durationMs))
        }
        return true
    } catch {
        if (IsObject(nGui))
            try nGui.Destroy()
        return false
    }
}

SetCustomHudColors(cfg, state, liveHex, mutedHex, activateCustom := true) {
    if (!IsObject(cfg))
        return false
    cfg.CustomLiveHex := NormalizeColorHex(liveHex, cfg.HasOwnProp("CustomLiveHex") ? cfg.CustomLiveHex : "107C10")
    cfg.CustomMutedHex := NormalizeColorHex(mutedHex, cfg.HasOwnProp("CustomMutedHex") ? cfg.CustomMutedHex : "C42B1C")
    section := (cfg is Config) ? "Settings" : "Appearance"
    cfg.Write(section, "CustomLiveHex", cfg.CustomLiveHex)
    cfg.Write(section, "CustomMutedHex", cfg.CustomMutedHex)
    if (activateCustom) {
        cfg.HudColorPreset := "Custom"
        cfg.Write(section, "HudColorPreset", "Custom")
    }
    if (IsObject(state)) {
        state.colors := UIConstants.GetColorPalette(cfg.HudColorPreset, cfg.CustomLiveHex, cfg.CustomMutedHex)
        if (state.HasOwnProp("refreshHudFn") && state.refreshHudFn)
            try state.refreshHudFn.Call()
        if (state.HasOwnProp("rebuildTrayFn") && state.rebuildTrayFn)
            try state.rebuildTrayFn.Call()
        if (state.HasOwnProp("refreshHelpFn") && state.refreshHelpFn)
            try state.refreshHelpFn.Call()
    }
    return true
}

ConfigureCustomHudColorsUI(cfg, state := "", *) {
    existing := Theme.FocusExistingWindow("PresenterSync - Custom HUD Colors")
    if IsObject(existing)
        return existing
    Theme.AcquireSuspend()
    g := Gui("+AlwaysOnTop -MinimizeBox -MaximizeBox", "PresenterSync - Custom HUD Colors")
    g._closed := false
    g.MarginX := 20
    g.MarginY := 16
    Theme.ApplyToWindow(g)
    Theme.NamedWindows["PresenterSync - Custom HUD Colors"] := g

    g.SetFont("s10 w700", Theme.UiFont)
    Theme.RegisterControl(g, g.Add("Text", "xm w340", "Custom HUD Hex Colors"), "Text")
    g.SetFont("s9 w400", Theme.UiFont)
    Theme.RegisterControl(g, g.Add("Text", "xm y+6 w340", "Enter 6-digit hex colors (e.g. #107C10, #C42B1C). Icon and text contrast adapt automatically (WCAG)."), "Text", "muted")

    curLive := NormalizeColorHex(cfg.HasOwnProp("CustomLiveHex") ? cfg.CustomLiveHex : "107C10", "107C10")
    curMuted := NormalizeColorHex(cfg.HasOwnProp("CustomMutedHex") ? cfg.CustomMutedHex : "C42B1C", "C42B1C")
    g.SetFont("s9 w600", Theme.UiFont)
    Theme.RegisterControl(g, g.Add("Text", "xm y+14 w150", "Live Mic Hex:"), "Text")
    g.SetFont("s9 w400", Theme.UiFont)
    edLive := g.Add("Edit", "xm y+4 w160", "#" curLive)
    Theme.RegisterControl(g, edLive, "Edit")
    swLive := g.Add("Progress", "x+12 yp w168 h24 Range0-100 Background" curLive, 0)

    g.SetFont("s9 w600", Theme.UiFont)
    Theme.RegisterControl(g, g.Add("Text", "xm y+12 w150", "Muted Mic Hex:"), "Text")
    g.SetFont("s9 w400", Theme.UiFont)
    edMuted := g.Add("Edit", "xm y+4 w160", "#" curMuted)
    Theme.RegisterControl(g, edMuted, "Edit")
    swMuted := g.Add("Progress", "x+12 yp w168 h24 Range0-100 Background" curMuted, 0)

    UpdateSwatches(*) {
        try swLive.Opt("+Background" NormalizeColorHex(edLive.Value, curLive))
        try swMuted.Opt("+Background" NormalizeColorHex(edMuted.Value, curMuted))
    }
    edLive.OnEvent("Change", UpdateSwatches)
    edMuted.OnEvent("Change", UpdateSwatches)

    btnApply := g.Add("Button", "xm y+18 w164 h30 Default", "Apply Custom Theme")
    btnCancel := g.Add("Button", "x+12 yp w164 h30", "Close")
    Theme.RegisterControl(g, btnApply, "Button", "accent")
    Theme.RegisterControl(g, btnCancel, "Button")

    CloseDlg(*) {
        if (g._closed)
            return
        g._closed := true
        Theme.UnregisterWindow(g, "PresenterSync - Custom HUD Colors")
        Theme.ReleaseSuspend()
        g.Destroy()
    }
    btnApply.OnEvent("Click", (*) => (SetCustomHudColors(cfg, state, edLive.Value, edMuted.Value, true), CloseDlg()))
    btnCancel.OnEvent("Click", CloseDlg)
    g.OnEvent("Close", CloseDlg)
    g.OnEvent("Escape", CloseDlg)
    WindowFit.Show(g, "AutoSize")
    return g
}

ParseDurationToSeconds(rawInput, defaultSec := 600) {
    s := Trim(String(rawInput))
    if (s = "")
        return defaultSec
    if RegExMatch(s, "^(\d+):(\d{1,2})$", &m)
        return Max(10, Min(14400, Integer(m[1]) * 60 + Integer(m[2])))
    if RegExMatch(s, "^(\d+(?:\.\d+)?)\s*m?$", &m)
        return Max(10, Min(14400, Round(Float(m[1]) * 60)))
    return defaultSec
}

PromptCustomPresenterTimerUI(onStartFn, defaultSec := 600) {
    existing := Theme.FocusExistingWindow("PresenterSync - Custom Timer")
    if IsObject(existing)
        return existing
    Theme.AcquireSuspend()
    g := Gui("+AlwaysOnTop -MinimizeBox -MaximizeBox", "PresenterSync - Custom Timer")
    g._closed := false
    g.MarginX := 20
    g.MarginY := 16
    Theme.ApplyToWindow(g)
    Theme.NamedWindows["PresenterSync - Custom Timer"] := g

    g.SetFont("s10 w700", Theme.UiFont)
    Theme.RegisterControl(g, g.Add("Text", "xm w300", "Presenter Countdown Duration"), "Text")
    g.SetFont("s9 w400", Theme.UiFont)
    Theme.RegisterControl(g, g.Add("Text", "xm y+6 w300", "Enter minutes (e.g. 12) or MM:SS (e.g. 07:30):"), "Text", "muted")
    defMin := Max(1, Round(Integer(defaultSec) / 60))
    edDur := g.Add("Edit", "xm y+8 w300", String(defMin))
    Theme.RegisterControl(g, edDur, "Edit")
    btnGo := g.Add("Button", "xm y+14 w144 h30 Default", "Start Timer")
    btnCan := g.Add("Button", "x+12 yp w144 h30", "Close")
    Theme.RegisterControl(g, btnGo, "Button", "accent")
    Theme.RegisterControl(g, btnCan, "Button")

    CloseDlg(*) {
        if (g._closed)
            return
        g._closed := true
        Theme.UnregisterWindow(g, "PresenterSync - Custom Timer")
        Theme.ReleaseSuspend()
        g.Destroy()
    }
    btnGo.OnEvent("Click", (*) => (sec := ParseDurationToSeconds(edDur.Value, defaultSec), IsObject(onStartFn) ? onStartFn.Call(sec) : 0, CloseDlg()))
    btnCan.OnEvent("Click", CloseDlg)
    g.OnEvent("Close", CloseDlg)
    g.OnEvent("Escape", CloseDlg)
    WindowFit.Show(g, "AutoSize")
    return g
}

PromptSendStageNudgeUI(onSendFn) {
    existing := Theme.FocusExistingWindow("PresenterSync - Send Stage Nudge")
    if IsObject(existing)
        return existing
    Theme.AcquireSuspend()
    g := Gui("+AlwaysOnTop -MinimizeBox -MaximizeBox", "PresenterSync - Send Stage Nudge")
    g._closed := false
    g.MarginX := 20
    g.MarginY := 16
    Theme.ApplyToWindow(g)
    Theme.NamedWindows["PresenterSync - Send Stage Nudge"] := g

    g.SetFont("s10 w700", Theme.UiFont)
    Theme.RegisterControl(g, g.Add("Text", "xm w360", "Send Silent Stage Nudge Toast"), "Text")
    g.SetFont("s9 w400", Theme.UiFont)
    Theme.RegisterControl(g, g.Add("Text", "xm y+6 w360", "Displays a non-blocking banner on connected presenter displays (no steal focus):"), "Text", "muted")

    CloseDlg(*) {
        if (g._closed)
            return
        g._closed := true
        Theme.UnregisterWindow(g, "PresenterSync - Send Stage Nudge")
        Theme.ReleaseSuspend()
        g.Destroy()
    }
    DispatchAndClose(msgText) {
        clean := Trim(String(msgText))
        if (clean != "" && IsObject(onSendFn))
            onSendFn.Call(clean)
        CloseDlg()
    }

    b1 := g.Add("Button", "xm y+10 w84 h28", "Slow Down")
    b2 := g.Add("Button", "x+8 yp w84 h28", "Check Chat")
    b3 := g.Add("Button", "x+8 yp w84 h28", "Wrap Up")
    b4 := g.Add("Button", "x+8 yp w84 h28", "Cam Live")
    for btn in [b1, b2, b3, b4]
        Theme.RegisterControl(g, btn, "Button")
    b1.OnEvent("Click", (*) => DispatchAndClose("Please slow down a touch"))
    b2.OnEvent("Click", (*) => DispatchAndClose("Check meeting chat question"))
    b3.OnEvent("Click", (*) => DispatchAndClose("2 minutes left — wrap up"))
    b4.OnEvent("Click", (*) => DispatchAndClose("Camera is LIVE"))

    edMsg := g.Add("Edit", "xm y+12 w360")
    Theme.RegisterControl(g, edMsg, "Edit")
    DllCall("SendMessage", "Ptr", edMsg.Hwnd, "UInt", 0x1501, "Ptr", 1, "WStr", "Type custom stage message...")
    btnSend := g.Add("Button", "xm y+12 w174 h30 Default", "Send Nudge")
    btnCan := g.Add("Button", "x+12 yp w174 h30", "Close")
    Theme.RegisterControl(g, btnSend, "Button", "accent")
    Theme.RegisterControl(g, btnCan, "Button")
    btnSend.OnEvent("Click", (*) => DispatchAndClose(edMsg.Value))
    btnCan.OnEvent("Click", CloseDlg)
    g.OnEvent("Close", CloseDlg)
    g.OnEvent("Escape", CloseDlg)
    WindowFit.Show(g, "AutoSize")
    return g
}

BuildSharedPresenterTimerSubmenu(state, startFn, pauseFn, resetFn) {
    TimerMenu := Menu()
    tState := (IsObject(state) && state.HasOwnProp("timerState")) ? state.timerState : "stopped"
    tRem := (IsObject(state) && state.HasOwnProp("timerRemainingSec")) ? Integer(state.timerRemainingSec) : 600
    tPreset := (IsObject(state) && state.HasOwnProp("timerPresetSec")) ? Integer(state.timerPresetSec) : 600
    statusLabel := "Timer: " FormatCountdownClock(tRem) " (" StrUpper(tState) ")"
    TimerMenu.Add(statusLabel, (*) => 0)
    TimerMenu.Disable(statusLabel)
    TimerMenu.Add()
    for mins in [5, 10, 15, 45] {
        secVal := mins * 60
        TimerMenu.Add("Start " mins " min (" FormatCountdownClock(secVal) ")", startFn.Bind(secVal))
    }
    TimerMenu.Add("Start Custom Duration...", (*) => PromptCustomPresenterTimerUI(startFn, tPreset))
    TimerMenu.Add()
    TimerMenu.Add((tState = "paused" || tState = "stopped") ? "Resume / Start Timer" : "Pause Timer", pauseFn)
    TimerMenu.Add("Reset Timer", (*) => resetFn.Call(tPreset))
    return TimerMenu
}

SetHudColorPreset(cfg, state, presetName, *) {
    normalized := NormalizeHudColorPreset(presetName)
    cfg.HudColorPreset := normalized
    section := (cfg is Config) ? "Settings" : "Appearance"
    cfg.Write(section, "HudColorPreset", normalized)
    if (IsObject(state)) {
        cLive := cfg.HasOwnProp("CustomLiveHex") ? cfg.CustomLiveHex : "107C10"
        cMuted := cfg.HasOwnProp("CustomMutedHex") ? cfg.CustomMutedHex : "C42B1C"
        state.colors := UIConstants.GetColorPalette(normalized, cLive, cMuted)
        if (state.HasOwnProp("refreshHudFn") && state.refreshHudFn)
            try state.refreshHudFn.Call()
        if (state.HasOwnProp("rebuildTrayFn") && state.rebuildTrayFn)
            try state.rebuildTrayFn.Call()
        if (state.HasOwnProp("refreshHelpFn") && state.refreshHelpFn)
            try state.refreshHelpFn.Call()
    }
}

IsGuiValid(guiObj) {
    if (!IsObject(guiObj))
        return false
    try return (guiObj.Hwnd != 0 && DllCall("IsWindow", "Ptr", guiObj.Hwnd) != 0)
    catch
        return false
}

UpdateVoiceMeterTimer(cfg, state) {
    if (!IsObject(state) || !state.HasOwnProp("voiceMeterTimerFn") || !state.voiceMeterTimerFn)
        return
    primValid := !IsHudSuppressed(cfg) && IsGuiValid(state.MicGui)
    secValid := !IsSecondaryHudSuppressed(cfg) && state.HasOwnProp("SecondaryMicGui") && IsGuiValid(state.SecondaryMicGui)
    shouldRun := (primValid || secValid) && (!cfg.HasOwnProp("ShowVoiceMeter") || cfg.ShowVoiceMeter) && !state.isMuted
    if (shouldRun) {
        SetTimer(state.voiceMeterTimerFn, UIConstants.VOICE_METER_INTERVAL_MS)
    } else {
        SetTimer(state.voiceMeterTimerFn, 0)
        state.voicePeak := 0.0
    }
}

VoiceMeterTick(cfg, state, readerFn := "") {
    primValid := !IsHudSuppressed(cfg) && IsGuiValid(state.MicGui)
    secValid := !IsSecondaryHudSuppressed(cfg) && state.HasOwnProp("SecondaryMicGui") && IsGuiValid(state.SecondaryMicGui)
    if ((!primValid && !secValid) || (cfg.HasOwnProp("ShowVoiceMeter") && !cfg.ShowVoiceMeter) || state.isMuted) {
        state.voicePeak := 0.0
        if (state.HasOwnProp("voiceMeterTimerFn") && state.voiceMeterTimerFn)
            SetTimer(state.voiceMeterTimerFn, 0)
        return
    }
    if (state.isDraggingHud || (state.HasOwnProp("isDraggingSecondaryHud") && state.isDraggingSecondaryHud))
        return
    rawPeak := IsObject(readerFn) ? Float(readerFn.Call()) : AudioMeter.GetPeak()
    rawPeak := Min(1.0, Max(0.0, rawPeak))
    ; Asymmetric exponential ballistics: fast attack, slow release.
    alphaAttack := 0.55, alphaRelease := 0.18
    cur := state.voicePeak
    if (rawPeak > cur)
        newPeak := cur + alphaAttack * (rawPeak - cur)
    else if (rawPeak < cur)
        newPeak := cur + alphaRelease * (rawPeak - cur)
    else
        newPeak := cur
    if (newPeak < 0.008)
        newPeak := 0.0
    newPeak := Min(1.0, Max(0.0, newPeak))
    if (Abs(newPeak - state.voicePeak) >= 0.004 || (newPeak == 0.0 && state.voicePeak > 0.0)) {
        state.voicePeak := newPeak
        if (primValid)
            ApplyMicAppearance(cfg, state)
        if (secValid)
            ApplySecondaryMicAppearance(cfg, state)
    }
}

ToggleVoiceMeter(cfg, state := "", *) {
    ToggleBoolSetting(cfg, state, "ShowVoiceMeter")
    if (IsObject(state)) {
        if (!cfg.ShowVoiceMeter)
            state.voicePeak := 0.0
        UpdateVoiceMeterTimer(cfg, state)
        if (state.HasOwnProp("refreshHudFn") && state.refreshHudFn)
            try state.refreshHudFn.Call()
    }
}

EvaluateMutedVoiceAlert(cfg, state, rawPeak, nowTick := "") {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    if (nowTick = "")
        nowTick := A_TickCount
    alertEnabled := (!cfg.HasOwnProp("EnableVoiceWhileMutedAlert") || cfg.EnableVoiceWhileMutedAlert)
    inStandby := (state.HasOwnProp("isStandby") && state.isStandby)
    if (!state.isMuted || !alertEnabled || inStandby) {
        wasWarn := state.HasOwnProp("voiceWhileMuted") ? state.voiceWhileMuted : false
        state.voiceWhileMuted := false
        state.mutedVoiceAboveSince := 0
        state.mutedVoiceQuietSince := 0
        return wasWarn != state.voiceWhileMuted
    }
    if (!state.HasOwnProp("voiceWhileMuted"))
        state.voiceWhileMuted := false
    if (!state.HasOwnProp("mutedVoiceAboveSince"))
        state.mutedVoiceAboveSince := 0
    if (!state.HasOwnProp("mutedVoiceQuietSince"))
        state.mutedVoiceQuietSince := 0
    if (!state.HasOwnProp("mutedVoiceLastLoudTick"))
        state.mutedVoiceLastLoudTick := 0

    if (rawPeak >= UIConstants.MUTED_VOICE_THRESHOLD) {
        state.mutedVoiceQuietSince := 0
        state.mutedVoiceLastLoudTick := nowTick
        if (state.mutedVoiceAboveSince = 0)
            state.mutedVoiceAboveSince := nowTick
        if (!state.voiceWhileMuted && (nowTick - state.mutedVoiceAboveSince) >= UIConstants.MUTED_VOICE_TRIGGER_MS) {
            state.voiceWhileMuted := true
            if (IsSet(SessionTimeline) && (cfg is Config))
                SessionTimeline.Record("Alert", "Speaking-While-Muted Alert", state, "", -1, "", true)
            return true
        }
    } else {
        ; #12: Preserve accumulated speech window across brief inter-word pauses (<= 600ms) so natural speech triggers reliably
        gapTol := UIConstants.HasOwnProp("MUTED_VOICE_GAP_TOLERANCE_MS") ? UIConstants.MUTED_VOICE_GAP_TOLERANCE_MS : 600
        if (!state.mutedVoiceLastLoudTick || (nowTick - state.mutedVoiceLastLoudTick) > gapTol)
            state.mutedVoiceAboveSince := 0
        if (state.voiceWhileMuted) {
            if (state.mutedVoiceQuietSince = 0)
                state.mutedVoiceQuietSince := nowTick
            if ((nowTick - state.mutedVoiceQuietSince) >= UIConstants.MUTED_VOICE_CLEAR_MS) {
                state.voiceWhileMuted := false
                state.mutedVoiceQuietSince := 0
                state.mutedVoiceAboveSince := 0
                state.mutedVoiceLastLoudTick := 0
                return true
            }
        }
    }
    return false
}

UpdateMutedVoiceMonitorTimer(cfg, state) {
    if (!IsObject(state) || !state.HasOwnProp("mutedVoiceTimerFn") || !state.mutedVoiceTimerFn)
        return
    alertEnabled := (!IsObject(cfg) || !cfg.HasOwnProp("EnableVoiceWhileMutedAlert") || cfg.EnableVoiceWhileMutedAlert)
    if (state.isMuted && alertEnabled) {
        SetTimer(state.mutedVoiceTimerFn, UIConstants.MUTED_VOICE_POLL_MS)
    } else {
        SetTimer(state.mutedVoiceTimerFn, 0)
        if (state.HasOwnProp("voiceWhileMuted") && state.voiceWhileMuted) {
            state.voiceWhileMuted := false
            state.mutedVoiceAboveSince := 0
            state.mutedVoiceQuietSince := 0
            _NotifyHostTelemetryChanged(cfg, state, true)
        }
    }
}

MutedVoiceMonitorTick(cfg, state, readerFn := "") {
    alertEnabled := (!IsObject(cfg) || !cfg.HasOwnProp("EnableVoiceWhileMutedAlert") || cfg.EnableVoiceWhileMutedAlert)
    if (!IsObject(state) || !state.isMuted || !alertEnabled) {
        if (IsObject(state) && state.HasOwnProp("mutedVoiceTimerFn") && state.mutedVoiceTimerFn)
            SetTimer(state.mutedVoiceTimerFn, 0)
        if (EvaluateMutedVoiceAlert(cfg, state, 0.0))
            _NotifyHostTelemetryChanged(cfg, state, true)
        return
    }
    if (state.HasOwnProp("isStandby") && state.isStandby) {
        if (EvaluateMutedVoiceAlert(cfg, state, 0.0))
            _NotifyHostTelemetryChanged(cfg, state, true)
        return
    }
    wasWarn := state.HasOwnProp("voiceWhileMuted") ? !!state.voiceWhileMuted : false
    if (IsObject(readerFn)) {
        newPeak := Float(readerFn.Call())
    } else {
        wasapiPk := IsSet(AudioMeter) ? Float(AudioMeter.GetPeak()) : 0.0
        obsInPk := 0.0
        if (state.HasOwnProp("obsConnected") && state.obsConnected
            && state.HasOwnProp("obsMicPeakTick") && state.obsMicPeakTick > 0
            && (A_TickCount - state.obsMicPeakTick) <= 2000
            && state.HasOwnProp("obsMicInputPeak") && IsNumber(state.obsMicInputPeak) && Float(state.obsMicInputPeak) >= 0.0) {
            obsInPk := Float(state.obsMicInputPeak)
            state._obsMicInputPeakConsumed := true
        }
        newPeak := Max(obsInPk, wasapiPk)
    }
    newPeak := Min(1.0, Max(0.0, newPeak))
    if (EvaluateMutedVoiceAlert(cfg, state, newPeak)) {
        _NotifyHostTelemetryChanged(cfg, state, true)
        if (!wasWarn && state.voiceWhileMuted && (!IsSet(g_IsTestMode) || !g_IsTestMode)) {
            nowTick := A_TickCount
            lastWarn := state.HasOwnProp("_lastPrimaryVoiceWarnTick") ? state._lastPrimaryVoiceWarnTick : 0
            if (lastWarn = 0 || (nowTick - lastWarn) >= 5000) {
                state._lastPrimaryVoiceWarnTick := nowTick
                if (IsSet(ShowStageNudgeBanner) && (!state.HasOwnProp("suppressNudgeBanners") || !state.suppressNudgeBanners)) {
                    ShowStageNudgeBanner("You're on mute — mic signal detected!", "F59E0B", 3200, "Mic Alert")
                } else {
                    if (IsSet(ShowCaptureSafeMicroToast))
                        ShowCaptureSafeMicroToast("⚠ You're on mute — mic signal detected!", 2800)
                }
            }
        }
    }
}

OpenWindowsSoundSettings(*) {
    if (IsSet(g_IsTestMode) && g_IsTestMode)
        return true
    try {
        Run("ms-settings:sound")
        return true
    } catch {
        try {
            Run("mmsys.cpl ,1")
            return true
        }
    }
    return false
}

DismissOsMicMutedBanner(state := "", *) {
    if (!IsObject(state))
        return
    if (state.HasOwnProp("_osMicTestTimerFn") && IsObject(state._osMicTestTimerFn)) {
        try SetTimer(state._osMicTestTimerFn, 0)
        state._osMicTestTimerFn := ""
    }
    if (state.HasOwnProp("_osMicAlertBannerGui") && IsObject(state._osMicAlertBannerGui)) {
        if (IsSet(Theme))
            try Theme.UnregisterWindow(state._osMicAlertBannerGui)
        try state._osMicAlertBannerGui.Destroy()
        state._osMicAlertBannerGui := ""
    }
    state._osMicAlertBannerCtrls := ""
    state._osMicAlertLastSeverity := ""
    if (IsSet(UnregisterAlertBanner))
        try UnregisterAlertBanner("os_mic_muted", state)
}

_VerifyOsMicUnmuteTick(cfg, state) {
    if (!IsObject(state))
        return
    state._osMicVerifyTimerFn := ""
    curMute := IsSet(AudioMeter) ? AudioMeter.GetOsMicMute() : -1
    if (curMute == true) {
        state.osMicUnmuteFailedHw := true
        state._osMicAlertDismissedEpisode := false
        state._osMicAlertDismissedWhileObsMuted := false
        if (IsSet(DiagnosticLogger))
            try DiagnosticLogger.RecordBreadcrumb("Audio", "OsMicHardwareSwitchLocked", "re-muted after 250ms verify")
        if (!state.HasOwnProp("suppressNudgeBanners") || !state.suppressNudgeBanners) {
            ShowOsMicMutedBanner(cfg, state, false)
            if (IsSet(ShowCaptureSafeMicroToast) && (!IsSet(g_IsTestMode) || !g_IsTestMode))
                ShowCaptureSafeMicroToast("Hardware mute switch detected — press your mic's physical mute button", 3500)
        }
    }
}

UnmuteOsMicFromPrimary(cfg, state, verifyDelayMs := 250) {
    if (!IsObject(state))
        return { ok: false, hwLocked: false }
    if (state.HasOwnProp("_osMicVerifyTimerFn") && IsObject(state._osMicVerifyTimerFn)) {
        try SetTimer(state._osMicVerifyTimerFn, 0)
        state._osMicVerifyTimerFn := ""
    }
    okSet := (IsSet(AudioMeter) && AudioMeter.HasMethod("SetOsMicMute")) ? !!AudioMeter.SetOsMicMute(false) : false
    afterMute := (IsSet(AudioMeter) && AudioMeter.HasMethod("GetOsMicMute")) ? AudioMeter.GetOsMicMute() : -1
    if (!okSet || afterMute == true) {
        state.osMicUnmuteFailedHw := true
        if (IsSet(DiagnosticLogger))
            try DiagnosticLogger.RecordBreadcrumb("Audio", "OsMicUnmuteFailed", "okSet=" (okSet ? "1" : "0") " after=" String(afterMute))
        if (!state.HasOwnProp("suppressNudgeBanners") || !state.suppressNudgeBanners) {
            ShowOsMicMutedBanner(cfg, state, false)
            if (IsSet(ShowCaptureSafeMicroToast) && (!IsSet(g_IsTestMode) || !g_IsTestMode))
                ShowCaptureSafeMicroToast("Hardware mute switch active — press your mic's physical mute button or open Sound Settings", 3500)
        }
        return { ok: false, hwLocked: true }
    }
    state.osMicUnmuteFailedHw := false
    if (IsSet(DiagnosticLogger))
        try DiagnosticLogger.RecordBreadcrumb("Audio", "OsMicUnmutedByUser", "dev=" (state.HasOwnProp("osMicDeviceName") ? state.osMicDeviceName : ""))
    EvaluateOsMicDrift(cfg, state, false)
    if (verifyDelayMs > 0) {
        fn := _VerifyOsMicUnmuteTick.Bind(cfg, state)
        state._osMicVerifyTimerFn := fn
        SetTimer(fn, -Integer(verifyDelayMs))
    }
    return { ok: true, hwLocked: false }
}

ShowOsMicMutedBanner(cfg, state, isTest := false) {
    if (!IsObject(state))
        return false
    if (IsSet(CaptureSafety) && !CaptureSafety.AreAlertsEnabled(cfg)) {
        DismissOsMicMutedBanner(state)
        return false
    }
    isLiveCritical := isTest ? true : !(state.HasOwnProp("isMuted") && state.isMuted)
    devName := (state.HasOwnProp("osMicDeviceName") && Trim(String(state.osMicDeviceName)) != "") ? Trim(String(state.osMicDeviceName)) : "Default Microphone"
    if (isTest)
        devName := "Simulated Capture Microphone (Test Sandbox)"
    hwLocked := (!isTest && state.HasOwnProp("osMicUnmuteFailedHw") && state.osMicUnmuteFailedHw)
    sevKey := (isTest ? "TEST" : (isLiveCritical ? "CRITICAL" : "ADVISORY")) ":" (hwLocked ? "HW" : "OK") ":" devName

    titleTxt := isTest
        ? "[TEST] SYSTEM MICROPHONE MUTED (WINDOWS / HARDWARE)"
        : (isLiveCritical
            ? "SYSTEM MICROPHONE MUTED (WINDOWS / HARDWARE)  —  OBS IS LIVE!"
            : "SYSTEM MICROPHONE MUTED (WINDOWS / HARDWARE)  —  OBS MUTED")
    bodyTxt := isLiveCritical
        ? "OBS & Zoom cannot hear your microphone even though you are unmuted in-app."
        : "Your Windows/hardware microphone is muted. You will be silent when you unmute in OBS/Zoom."
    devTxt := hwLocked
        ? "⚠ Hardware mute switch still active on '" devName "' — press the physical mute button or check Sound Settings."
        : "Affected Mic: " devName " (Windows Core Audio)"

    if (state.HasOwnProp("_osMicAlertBannerGui") && IsObject(state._osMicAlertBannerGui)) {
        try {
            if (WinExist("ahk_id " state._osMicAlertBannerGui.Hwnd)) {
                if (state.HasOwnProp("_osMicAlertLastSeverity") && state._osMicAlertLastSeverity != sevKey && IsObject(state._osMicAlertBannerCtrls)) {
                    try state._osMicAlertBannerCtrls.title.Text := titleTxt
                    try state._osMicAlertBannerCtrls.title.Opt(isLiveCritical ? "cEF4444" : "cF59E0B")
                    try state._osMicAlertBannerCtrls.body.Text := bodyTxt
                    try state._osMicAlertBannerCtrls.dev.Text := devTxt
                    try state._osMicAlertBannerCtrls.dev.Opt(hwLocked ? "cF59E0B" : (state._osMicAlertBannerGui._isDark ? "c94A3B8" : "c475569"))
                    state._osMicAlertLastSeverity := sevKey
                }
                if (IsSet(VirtualDesktopHelper))
                    try VirtualDesktopHelper.EnsureWindowOnCurrentDesktop(state._osMicAlertBannerGui.Hwnd)
                try DllCall("user32\SetWindowPos", "Ptr", state._osMicAlertBannerGui.Hwnd, "Ptr", -1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x0213)
                return true
            }
        }
        DismissOsMicMutedBanner(state)
    }

    bGui := ""
    try {
        bGui := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000", "PresenterSyncOsMicMutedBanner")
        if (IsSet(ApplyWindowCaptureAffinity))
            ApplyWindowCaptureAffinity(bGui.Hwnd)
        isDark := IsSet(Theme) ? Theme.IsDarkMode() : true
        bGui._isDark := isDark
        bGui.BackColor := isDark ? "1E293B" : "FFFFFF"
        fgHex := isDark ? "F8FAFC" : "0F172A"
        subHex := hwLocked ? "F59E0B" : (isDark ? "94A3B8" : "475569")
        accentCol := isLiveCritical ? "D946EF" : "F59E0B"
        bGui.MarginX := 14
        bGui.MarginY := 10
        uiFont := IsSet(Theme) ? Theme.UiFont : "Segoe UI"

        lay := IsSet(CaptureSafety) ? CaptureSafety.GetStandardBannerLayout() : { cardW: 480, accentW: 4, padX: 16, textW: 450 }
        ; Left vertical accent bar matching dark/light critical alerts (resized to exact DPI AutoSize height below)
        accentBar := bGui.Add("Progress", "x0 y0 w" lay.accentW " h126 Background" accentCol " c" accentCol, 100)

        bGui.SetFont("s9 w700", uiFont)
        lblTitle := bGui.Add("Text", "x" lay.padX " y8 w" lay.textW " +0x80 c" (isLiveCritical ? "EF4444" : "F59E0B"), titleTxt)
        bGui.SetFont("s9.5 w600", uiFont)
        lblBody := bGui.Add("Text", "x" lay.padX " y+3 w" lay.textW " +0x80 c" fgHex, bodyTxt)
        bGui.SetFont("s8.5 w400", uiFont)
        lblDev := bGui.Add("Text", "x" lay.padX " y+3 w" lay.textW " +0x80 c" subHex, devTxt)

        bGui.SetFont("s9 w600", uiFont)
        btnUnmute := bGui.Add("Button", "x" lay.padX " y+9 w150 h27", isTest ? "Unmute (Test)" : "Unmute System Mic")
        btnSound := bGui.Add("Button", "x+8 yp w126 h27", "Sound Settings")
        btnDismiss := bGui.Add("Button", "x+8 yp w90 h27", "Dismiss")

        if (isTest) {
            btnUnmute.OnEvent("Click", (*) => DismissOsMicMutedBanner(state))
            btnSound.OnEvent("Click", (*) => DismissOsMicMutedBanner(state))
            btnDismiss.OnEvent("Click", (*) => DismissOsMicMutedBanner(state))
        } else {
            btnUnmute.OnEvent("Click", (*) => UnmuteOsMicFromPrimary(cfg, state))
            btnSound.OnEvent("Click", (*) => OpenWindowsSoundSettings())
            btnDismiss.OnEvent("Click", (*) => (
                state._osMicAlertDismissedEpisode := true,
                state._osMicAlertDismissedWhileObsMuted := !!(state.HasOwnProp("isMuted") && state.isMuted),
                DismissOsMicMutedBanner(state)
            ))
        }
        if (IsSet(Theme)) {
            Theme.RegisterControl(bGui, btnUnmute, "Button")
            Theme.RegisterControl(bGui, btnSound, "Button")
            Theme.RegisterControl(bGui, btnDismiss, "Button")
        }

        if (IsSet(CaptureSafety))
            CaptureSafety.FinalizeBannerCard(bGui, accentBar, lay.cardW)
        else
            bGui.Show("AutoSize NoActivate Hide")
        if (IsSet(RegisterAlertBanner)) {
            RegisterAlertBanner("os_mic_muted", bGui.Hwnd, state, 20, true)
            if (IsSet(VirtualDesktopHelper))
                try VirtualDesktopHelper.EnsureWindowOnCurrentDesktop(bGui.Hwnd)
            DllCall("user32\ShowWindow", "Ptr", bGui.Hwnd, "Int", 4)
            DllCall("user32\SetWindowPos", "Ptr", bGui.Hwnd, "Ptr", -1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x0213)
            if (IsSet(CaptureSafety))
                CaptureSafety.ReclampMicroToastToPrimary()
        } else if (IsSet(ClampPopupToPrimaryMonitorWorkArea)) {
            ClampPopupToPrimaryMonitorWorkArea(bGui.Hwnd, 72, false)
            if (IsSet(VirtualDesktopHelper))
                try VirtualDesktopHelper.EnsureWindowOnCurrentDesktop(bGui.Hwnd)
            DllCall("user32\ShowWindow", "Ptr", bGui.Hwnd, "Int", 4)
            DllCall("user32\SetWindowPos", "Ptr", bGui.Hwnd, "Ptr", -1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x0213)
        } else {
            bGui.GetPos(, , &gw, &gh)
            wa := IsSet(GetPrimaryMonitorWorkArea) ? GetPrimaryMonitorWorkArea() : { left: 0, top: 0, right: A_ScreenWidth, bottom: A_ScreenHeight }
            xPos := wa.left + Round(((wa.right - wa.left) - gw) / 2)
            yPos := wa.top + 72
            bGui.Show("x" xPos " y" yPos " NoActivate")
            WinSetAlwaysOnTop(1, "ahk_id " bGui.Hwnd)
        }
        state._osMicAlertBannerGui := bGui
        state._osMicAlertBannerCtrls := { title: lblTitle, body: lblBody, dev: lblDev }
        state._osMicAlertLastSeverity := sevKey
        if (isTest) {
            tFn := DismissOsMicMutedBanner.Bind(state)
            state._osMicTestTimerFn := tFn
            SetTimer(tFn, -3000)
        }
        return true
    } catch {
        if (IsObject(bGui)) {
            if (IsSet(Theme))
                try Theme.UnregisterWindow(bGui)
            try bGui.Destroy()
        }
        return false
    }
}

EvaluateOsMicDrift(cfg, state, osMuted, nowTick := "", devName := "") {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    if (nowTick = "")
        nowTick := A_TickCount
    if (!state.HasOwnProp("osMicMuted"))
        state.osMicMuted := false
    if (!state.HasOwnProp("osMicMutedDrift"))
        state.osMicMutedDrift := false
    if (!state.HasOwnProp("lastOsDriftWarnTick"))
        state.lastOsDriftWarnTick := 0
    if (!state.HasOwnProp("_osMicAlertDismissedEpisode"))
        state._osMicAlertDismissedEpisode := false
    if (!state.HasOwnProp("_osMicAlertDismissedWhileObsMuted"))
        state._osMicAlertDismissedWhileObsMuted := false
    if (!state.HasOwnProp("_osMicAutoChapterLoggedEpisode"))
        state._osMicAutoChapterLoggedEpisode := false
    if (devName != "")
        state.osMicDeviceName := devName

    watchdogEnabled := (!cfg.HasOwnProp("EnableOsMuteDriftWatchdog") || cfg.EnableOsMuteDriftWatchdog)
    appMuted := (state.HasOwnProp("isMuted") && state.isMuted)
    wasOsMuted := !!state.osMicMuted
    wasDrift := !!state.osMicMutedDrift

    ; Case 1: Watchdog disabled OR OS mic is NOT muted -> clear everything cleanly
    if (!watchdogEnabled || osMuted != true) {
        if (wasOsMuted)
            state._osMicUnmutedGraceUntil := nowTick + 5000 ; #7: 5s post-unmute grace so Dead-Mic doesn't race audio buffer recovery
        state.osMicMuted := false
        state.osMicMutedDrift := false
        state.osMicUnmuteFailedHw := false
        state._osMicAlertDismissedEpisode := false
        state._osMicAlertDismissedWhileObsMuted := false
        state._osMicAutoChapterLoggedEpisode := false
        DismissOsMicMutedBanner(state)
        if (wasOsMuted || wasDrift) {
            if (state.HasOwnProp("MicGui") && IsGuiValid(state.MicGui))
                try ApplyMicAppearance(cfg, state)
            if (wasDrift)
                _NotifyHostTelemetryChanged(cfg, state)
            if (cfg.HasOwnProp("HudVisibilityMode") && (cfg.HudVisibilityMode = "MutedOrAlert" || cfg.HudVisibilityMode = "CornerTallyDot") && IsSet(UpdateHudVisibility))
                try UpdateHudVisibility(cfg, state)
            if (state.HasOwnProp("rebuildTrayFn") && IsObject(state.rebuildTrayFn) && (!IsSet(g_IsTestMode) || !g_IsTestMode))
                try state.rebuildTrayFn.Call()
        }
        return false
    }

    ; Case 2: OS mic IS muted (whether OBS is LIVE or MUTED)
    state.osMicMuted := true
    state._osMicUnmutedGraceUntil := 0
    isLive := !appMuted
    state.osMicMutedDrift := isLive
    ; #7: Auto-dismiss Dead-Mic alert immediately when OS mic is muted (zero signal is the direct symptom of OS mute)
    if (IsSet(DismissMicNoSignalBanner)) {
        state._deadMicSinceTick := 0
        state.deadMicWarn := false
        state.micNoSignalState := "ok"
        state.micNoSignalSinceMs := 0
        DismissMicNoSignalBanner(state)
    }

    ; Re-arm alert if presenter dismissed advisory while OBS was muted and then unmuted OBS while still OS-muted
    if (isLive && state._osMicAlertDismissedEpisode && state._osMicAlertDismissedWhileObsMuted) {
        state._osMicAlertDismissedEpisode := false
        state._osMicAlertDismissedWhileObsMuted := false
    }

    alertMode := (cfg.HasOwnProp("OsMicAlertMode") && StrLower(Trim(String(cfg.OsMicAlertMode))) = "liveonly") ? "LiveOnly" : "Always"
    shouldShowBanner := !state._osMicAlertDismissedEpisode && (alertMode = "Always" || isLive)

    if (!wasOsMuted) {
        if (IsSet(DiagnosticLogger))
            try DiagnosticLogger.RecordBreadcrumb("Audio", "OsMicMutedDetected", "obsLive=" (isLive ? "1" : "0") " dev=" (state.HasOwnProp("osMicDeviceName") ? state.osMicDeviceName : ""))
        if (IsSet(SessionTimeline) && (cfg is Config))
            try SessionTimeline.Record("Alert", "System Mic Muted (OS/Hardware)", state, "", -1, "", true)
        if (!state._osMicAutoChapterLoggedEpisode && IsSet(RecordAutoFaultChapterIfEnabled)) {
            if (RecordAutoFaultChapterIfEnabled(cfg, state, "System Mic Muted", false))
                state._osMicAutoChapterLoggedEpisode := true
        }
    }

    nudgeTriggered := false
    if (isLive && (state.lastOsDriftWarnTick = 0 || (nowTick - state.lastOsDriftWarnTick) >= 60000)) {
        state.lastOsDriftWarnTick := nowTick
        nudgeTriggered := true
        if (IsSet(DiagnosticLogger))
            try DiagnosticLogger.RecordBreadcrumb("Audio", "OsMicDriftDetected", "Windows OS capture mic muted while LIVE")
    }

    if (shouldShowBanner && (!state.HasOwnProp("suppressNudgeBanners") || !state.suppressNudgeBanners))
        ShowOsMicMutedBanner(cfg, state, false)
    else if (!shouldShowBanner && state.HasOwnProp("_osMicAlertBannerGui") && IsObject(state._osMicAlertBannerGui))
        DismissOsMicMutedBanner(state)

    if (!wasOsMuted || (wasDrift != isLive)) {
        if (state.HasOwnProp("MicGui") && IsGuiValid(state.MicGui))
            try ApplyMicAppearance(cfg, state)
        if (cfg.HasOwnProp("HudVisibilityMode") && (cfg.HudVisibilityMode = "MutedOrAlert" || cfg.HudVisibilityMode = "CornerTallyDot") && IsSet(UpdateHudVisibility))
            try UpdateHudVisibility(cfg, state)
        if (!wasOsMuted && state.HasOwnProp("rebuildTrayFn") && IsObject(state.rebuildTrayFn) && (!IsSet(g_IsTestMode) || !g_IsTestMode))
            try state.rebuildTrayFn.Call()
    }
    if ((wasDrift != isLive) || nudgeTriggered)
        _NotifyHostTelemetryChanged(cfg, state)
    return isLive
}

CoreAudioWatchdogTick(cfg, state) {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    if (cfg.HasOwnProp("EnableOsMuteDriftWatchdog") && !cfg.EnableOsMuteDriftWatchdog) {
        if ((state.HasOwnProp("osMicMuted") && state.osMicMuted) || (state.HasOwnProp("osMicMutedDrift") && state.osMicMutedDrift))
            EvaluateOsMicDrift(cfg, state, false)
        return false
    }
    if (IsSet(AudioMeter) && AudioMeter.HasMethod("GetOsMicStateInfo")) {
        info := AudioMeter.GetOsMicStateInfo()
        state.osMicDeviceId := info.deviceId
        state.osMicDeviceName := info.deviceName
        state.osMicMatchKind := info.matchedBy
        return EvaluateOsMicDrift(cfg, state, info.rawMute, "", info.deviceName)
    }
    osMuted := IsSet(AudioMeter) ? AudioMeter.GetOsMicMute() : -1
    return EvaluateOsMicDrift(cfg, state, osMuted)
}

UpdateCoreAudioWatchdogTimer(cfg, state) {
    if (!IsObject(state) || !state.HasOwnProp("coreAudioWatchdogFn") || !state.coreAudioWatchdogFn)
        return false
    enabled := IsObject(cfg) && (!cfg.HasOwnProp("EnableOsMuteDriftWatchdog") || cfg.EnableOsMuteDriftWatchdog)
    if (enabled) {
        SetTimer(state.coreAudioWatchdogFn, 500)
        return true
    }
    SetTimer(state.coreAudioWatchdogFn, 0)
    if (state.HasOwnProp("_osMicVerifyTimerFn") && IsObject(state._osMicVerifyTimerFn)) {
        try SetTimer(state._osMicVerifyTimerFn, 0)
        state._osMicVerifyTimerFn := ""
    }
    DismissOsMicMutedBanner(state)
    if ((state.HasOwnProp("osMicMuted") && state.osMicMuted) || (state.HasOwnProp("osMicMutedDrift") && state.osMicMutedDrift))
        EvaluateOsMicDrift(cfg, state, false)
    return false
}

EvaluateForgottenRecordWatchdog(cfg, state, isSlideshowActive, nowTick := "") {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    if (nowTick = "")
        nowTick := A_TickCount
    if (!state.HasOwnProp("_forgotRecSinceTick"))
        state._forgotRecSinceTick := 0
    if (!state.HasOwnProp("_lastForgotRecWarnTick"))
        state._lastForgotRecWarnTick := 0

    enabled := (!cfg.HasOwnProp("EnableForgottenRecordWatchdog") || cfg.EnableForgottenRecordWatchdog)
    mode := cfg.HasOwnProp("AudioRoutingMode") ? Integer(cfg.AudioRoutingMode) : 0
    modeOk := (mode == 1 || mode == 3)
    micLive := !(state.HasOwnProp("isMuted") && state.isMuted)
    obsStopped := ((state.HasOwnProp("obsRecState") ? Integer(state.obsRecState) : 0) == 0)

    if (!enabled || !modeOk || !isSlideshowActive || !micLive || !obsStopped) {
        state._forgotRecSinceTick := 0
        state.forgotStopWarn := false
        return false
    }

    if (state._forgotRecSinceTick = 0)
        state._forgotRecSinceTick := nowTick
    if ((nowTick - state._forgotRecSinceTick) < 15000)
        return false

    state.forgotStopWarn := true
    if (state._lastForgotRecWarnTick = 0 || (nowTick - state._lastForgotRecWarnTick) >= 120000) {
        state._lastForgotRecWarnTick := nowTick
        _EmitWatchdogAlert(cfg, state, "Safety", "ForgottenRecordWarn", "Slideshow LIVE >=15s without OBS recording",
            "Forgotten Recording Reminder",
            "Slideshow LIVE without OBS Recording — Press Record if you meant to capture", "F59E0B", 5500, "Safety Guard")
        return true
    }
    return false
}

EvaluateStreamDropWatchdog(cfg, state, nowTick := "") {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    if (nowTick = "")
        nowTick := A_TickCount
    if (!state.HasOwnProp("streamDropWarn"))
        state.streamDropWarn := false
    if (!state.HasOwnProp("_streamDropSinceTick"))
        state._streamDropSinceTick := 0
    if (!state.HasOwnProp("_streamDropBackupTriggered"))
        state._streamDropBackupTriggered := false

    enabled := (!cfg.HasOwnProp("AutoRecordOnStreamDrop") || cfg.AutoRecordOnStreamDrop)
    isDropping := (state.HasOwnProp("streamState") && state.streamState == 2)
    obsStopped := ((state.HasOwnProp("obsRecState") ? Integer(state.obsRecState) : 0) == 0)
    wasWarn := !!state.streamDropWarn
    wasWatchdogActive := !!state._streamDropBackupTriggered

    if (!enabled || !isDropping) {
        state._streamDropSinceTick := 0
        state._streamDropBackupTriggered := false
        if (wasWatchdogActive) {
            state.streamDropWarn := false
            if (wasWarn) {
                _NotifyHostTelemetryChanged(cfg, state)
                if (cfg.HasOwnProp("HudVisibilityMode") && (cfg.HudVisibilityMode = "MutedOrAlert" || cfg.HudVisibilityMode = "CornerTallyDot") && IsSet(UpdateHudVisibility))
                    try UpdateHudVisibility(cfg, state)
            }
        }
        return false
    }

    if (!obsStopped || state._streamDropBackupTriggered) {
        if (!obsStopped)
            state._streamDropSinceTick := 0
        return false
    }

    if (state._streamDropSinceTick = 0)
        state._streamDropSinceTick := nowTick
    if ((nowTick - state._streamDropSinceTick) < 10000)
        return false

    sent := (state.HasOwnProp("obsWs") && IsObject(state.obsWs)) ? SendObsRequest(state.obsWs, "StartRecord", "AutoBackupRecord") : false
    state._streamDropBackupTriggered := true
    state.streamDropWarn := true
    _EmitWatchdogAlert(cfg, state, "Safety", "StreamDropAutoBackup", "sent=" (sent ? "1" : "0"),
        "Stream-Drop Auto-Backup Recording Triggered",
        "Stream unstable — Auto-started local OBS backup recording", "F59E0B", 5500, "Safety Guard")
    _NotifyHostTelemetryChanged(cfg, state)
    if (cfg.HasOwnProp("HudVisibilityMode") && (cfg.HudVisibilityMode = "MutedOrAlert" || cfg.HudVisibilityMode = "CornerTallyDot") && IsSet(UpdateHudVisibility))
        try UpdateHudVisibility(cfg, state)
    return true
}

EvaluateLowDiskWatchdog(cfg, state, freeMb, nowTick := "") {
    if (!IsObject(cfg) || !IsObject(state))
        return 0
    if (nowTick = "")
        nowTick := A_TickCount
    if (!state.HasOwnProp("lowDiskMb"))
        state.lowDiskMb := -1
    if (!state.HasOwnProp("lowDiskWarnLevel"))
        state.lowDiskWarnLevel := 0
    if (!state.HasOwnProp("_lastLowDiskWarnTick"))
        state._lastLowDiskWarnTick := 0

    enabled := (!cfg.HasOwnProp("EnableLowDiskWatchdog") || cfg.EnableLowDiskWatchdog)
    prevLevel := Integer(state.lowDiskWarnLevel)

    if (!enabled || !IsNumber(freeMb) || Float(freeMb) < 0) {
        state.lowDiskMb := -1
        state.lowDiskWarnLevel := 0
        if (prevLevel != 0) {
            _NotifyHostTelemetryChanged(cfg, state)
            if (cfg.HasOwnProp("HudVisibilityMode") && (cfg.HudVisibilityMode = "MutedOrAlert" || cfg.HudVisibilityMode = "CornerTallyDot") && IsSet(UpdateHudVisibility))
                try UpdateHudVisibility(cfg, state)
        }
        return 0
    }

    mb := Integer(Round(Float(freeMb)))
    state.lowDiskMb := mb
    newLevel := (mb < 512) ? 2 : ((mb < 2048) ? 1 : 0)
    state.lowDiskWarnLevel := newLevel

    if (newLevel == 0) {
        state._lowDiskRecoveryTriggered := false
        if (prevLevel != 0) {
            _NotifyHostTelemetryChanged(cfg, state)
            if (cfg.HasOwnProp("HudVisibilityMode") && (cfg.HudVisibilityMode = "MutedOrAlert" || cfg.HudVisibilityMode = "CornerTallyDot") && IsSet(UpdateHudVisibility))
                try UpdateHudVisibility(cfg, state)
        }
        return 0
    }
    if (mb < 100 && (!state.HasOwnProp("_lowDiskRecoveryTriggered") || !state._lowDiskRecoveryTriggered)) {
        state._lowDiskRecoveryTriggered := true
        if (state.HasOwnProp("obsRecState") && state.obsRecState == 1 && state.HasOwnProp("obsConnected") && state.obsConnected) {
            if (IsSet(ExecuteHostSplitRecord))
                try ExecuteHostSplitRecord(cfg, state)
            if (IsSet(ExecuteHostPauseRecord))
                try ExecuteHostPauseRecord(cfg, state)
            _EmitWatchdogAlert(cfg, state, "Safety", "LowDiskEmergencyPause", "freeMb=" mb, "CRITICAL <100 MB free (" mb " MB) — SplitRecordFile + PauseRecord triggered!", "CRITICAL <100 MB free — Recording paused", "EF4444", 6500, "Disk Guard")
        }
    }

    escalated := (newLevel > prevLevel)
    cooldownOk := (state._lastLowDiskWarnTick = 0 || (nowTick - state._lastLowDiskWarnTick) >= 60000)
    if (escalated || cooldownOk) {
        state._lastLowDiskWarnTick := nowTick
        msg := (newLevel == 2)
            ? ("CRITICAL Low Disk Space (" mb " MB free) — Recording drive nearly full!")
            : ("Low Disk Space (" mb " MB free) — Recording drive below 2 GB")
        accent := (newLevel == 2) ? "EF4444" : "F59E0B"
        _EmitWatchdogAlert(cfg, state, "Safety", "LowDiskWarn", "level=" newLevel " freeMb=" mb, msg, msg, accent, 5500, "Disk Guard")
        _NotifyHostTelemetryChanged(cfg, state, true)
    } else if (newLevel != prevLevel) {
        _NotifyHostTelemetryChanged(cfg, state)
    }
    if (newLevel != prevLevel && cfg.HasOwnProp("HudVisibilityMode") && (cfg.HudVisibilityMode = "MutedOrAlert" || cfg.HudVisibilityMode = "CornerTallyDot") && IsSet(UpdateHudVisibility))
        try UpdateHudVisibility(cfg, state)
    return newLevel
}

DbfsToLinearPeak(dbfs := -65) {
    db := IsNumber(dbfs) ? Float(dbfs) : -65.0
    if (db <= -100.0)
        return 0.0
    return 10.0 ** (db / 20.0)
}

GetDeadMicThresholdMs(cfg := "") {
    sec := (IsObject(cfg) && cfg.HasOwnProp("DeadMicThresholdSec") && IsInteger(cfg.DeadMicThresholdSec))
        ? Integer(cfg.DeadMicThresholdSec) : 35
    return Max(15, Min(120, sec)) * 1000
}

GetDeadMicFloorLinear(cfg := "") {
    db := (IsObject(cfg) && cfg.HasOwnProp("DeadMicFloorDbfs") && IsNumber(cfg.DeadMicFloorDbfs))
        ? Max(-80.0, Min(-40.0, Float(cfg.DeadMicFloorDbfs))) : -65.0
    return DbfsToLinearPeak(db)
}

DismissMicNoSignalBanner(state := "", *) {
    if (!IsObject(state))
        return
    if (state.HasOwnProp("_deadMicBannerGui") && IsObject(state._deadMicBannerGui)) {
        if (IsSet(Theme))
            try Theme.UnregisterWindow(state._deadMicBannerGui)
        try state._deadMicBannerGui.Destroy()
        state._deadMicBannerGui := ""
    }
    if (IsSet(UnregisterAlertBanner))
        try UnregisterAlertBanner("mic_no_signal", state)
}

ShowMicNoSignalBanner(cfg, state) {
    if (!IsObject(state))
        return false
    if (IsSet(CaptureSafety) && !CaptureSafety.AreAlertsEnabled(cfg)) {
        DismissMicNoSignalBanner(state)
        return false
    }
    if (state.HasOwnProp("_deadMicBannerGui") && IsObject(state._deadMicBannerGui)) {
        try {
            if (WinExist("ahk_id " state._deadMicBannerGui.Hwnd)) {
                if (IsSet(VirtualDesktopHelper))
                    try VirtualDesktopHelper.EnsureWindowOnCurrentDesktop(state._deadMicBannerGui.Hwnd)
                try DllCall("user32\SetWindowPos", "Ptr", state._deadMicBannerGui.Hwnd, "Ptr", -1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x0213)
                return true
            }
        }
        DismissMicNoSignalBanner(state)
    }
    bGui := ""
    try {
        bGui := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000", "PresenterSyncMicNoSignalBanner")
        if (IsSet(ApplyWindowCaptureAffinity))
            ApplyWindowCaptureAffinity(bGui.Hwnd)
        isDark := IsSet(Theme) ? Theme.IsDarkMode() : true
        bGui._isDark := isDark
        bGui.BackColor := isDark ? "1E293B" : "FFFFFF"
        fgHex := isDark ? "F8FAFC" : "0F172A"
        lay := IsSet(CaptureSafety) ? CaptureSafety.GetStandardBannerLayout() : { cardW: 480, accentW: 4, padX: 16, textW: 450 }
        bGui.MarginX := 14
        bGui.MarginY := 10
        accentBar := bGui.Add("Progress", "x0 y0 w" lay.accentW " h96 BackgroundEF4444 cEF4444", 100)
        bGui.SetFont("s9 w700", IsSet(Theme) ? Theme.UiFont : "Segoe UI")
        bGui.Add("Text", "x" lay.padX " y8 w" lay.textW " +0x80 cEF4444", "NO MIC AUDIO SIGNAL")
        bGui.SetFont("s10 w600", IsSet(Theme) ? Theme.UiFont : "Segoe UI")
        bGui.Add("Text", "x" lay.padX " y+2 w" lay.textW " +0x80 c" fgHex, "Mic is unmuted but no audio signal detected — check mic connection or transmitter power")
        btnMute := bGui.Add("Button", "x" lay.padX " y+8 w110 h26", "Mute Mic")
        btnMute.OnEvent("Click", (*) => (
            state._deadMicDismissedEpisode := true,
            IsSet(ExecuteHostRemoteSetMute) ? ExecuteHostRemoteSetMute(cfg, state, true) : false,
            DismissMicNoSignalBanner(state)
        ))
        btnDismiss := bGui.Add("Button", "x+8 yp w96 h26", "Dismiss")
        btnDismiss.OnEvent("Click", (*) => (
            state._deadMicDismissedEpisode := true,
            DismissMicNoSignalBanner(state)
        ))
        if (IsSet(Theme)) {
            Theme.RegisterControl(bGui, btnMute, "Button")
            Theme.RegisterControl(bGui, btnDismiss, "Button")
        }
        if (IsSet(CaptureSafety))
            CaptureSafety.FinalizeBannerCard(bGui, accentBar, lay.cardW)
        else
            bGui.Show("AutoSize NoActivate Hide")
        if (IsSet(RegisterAlertBanner)) {
            RegisterAlertBanner("mic_no_signal", bGui.Hwnd, state, 40, true)
            DllCall("user32\ShowWindow", "Ptr", bGui.Hwnd, "Int", 4)
            DllCall("user32\SetWindowPos", "Ptr", bGui.Hwnd, "Ptr", -1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x0213)
            if (IsSet(CaptureSafety))
                CaptureSafety.ReclampMicroToastToPrimary()
        } else if (IsSet(ClampPopupToPrimaryMonitorWorkArea)) {
            ClampPopupToPrimaryMonitorWorkArea(bGui.Hwnd, 148, false)
            DllCall("user32\ShowWindow", "Ptr", bGui.Hwnd, "Int", 4)
            DllCall("user32\SetWindowPos", "Ptr", bGui.Hwnd, "Ptr", -1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x0213)
        } else {
            bGui.GetPos(, , &gw, &gh)
            wa := IsSet(GetPrimaryMonitorWorkArea) ? GetPrimaryMonitorWorkArea() : { left: 0, top: 0, right: A_ScreenWidth, bottom: A_ScreenHeight }
            xPos := wa.left + Round(((wa.right - wa.left) - gw) / 2)
            yPos := wa.top + 148
            bGui.Show("x" xPos " y" yPos " NoActivate")
            WinSetAlwaysOnTop(1, "ahk_id " bGui.Hwnd)
        }
        state._deadMicBannerGui := bGui
        return true
    } catch {
        if (IsObject(bGui)) {
            if (IsSet(Theme))
                try Theme.UnregisterWindow(bGui)
            try bGui.Destroy()
        }
        return false
    }
}

EvaluateDeadMicWatchdog(cfg, state, peak, isArmed, nowTick := "") {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    if (nowTick = "")
        nowTick := A_TickCount
    if (!state.HasOwnProp("deadMicWarn"))
        state.deadMicWarn := false
    if (!state.HasOwnProp("micNoSignalState"))
        state.micNoSignalState := "ok"
    if (!state.HasOwnProp("micNoSignalSinceMs"))
        state.micNoSignalSinceMs := 0
    if (!state.HasOwnProp("_deadMicSinceTick"))
        state._deadMicSinceTick := 0
    if (!state.HasOwnProp("_lastDeadMicWarnTick"))
        state._lastDeadMicWarnTick := 0
    if (!state.HasOwnProp("_deadMicDismissedEpisode"))
        state._deadMicDismissedEpisode := false

    enabled := (!cfg.HasOwnProp("EnableDeadMicWatchdog") || cfg.EnableDeadMicWatchdog)
    appMuted := (state.HasOwnProp("isMuted") && state.isMuted)
    isStandby := (state.HasOwnProp("isStandby") && state.isStandby)
    osMutedNow := (state.HasOwnProp("osMicMuted") && state.osMicMuted)
    inOsUnmuteGrace := (state.HasOwnProp("_osMicUnmutedGraceUntil") && state._osMicUnmutedGraceUntil > 0 && nowTick < state._osMicUnmutedGraceUntil)
    floorLin := GetDeadMicFloorLinear(cfg)
    silent := (IsNumber(peak) && Float(peak) < floorLin)
    wasWarn := (!!state.deadMicWarn || (state.HasOwnProp("micNoSignalState") && state.micNoSignalState != "ok"))

    if (!enabled || appMuted || isStandby || osMutedNow || inOsUnmuteGrace || !isArmed || !silent) {
        state._deadMicSinceTick := 0
        state._deadMicDismissedEpisode := false
        state.deadMicWarn := false
        state.micNoSignalState := "ok"
        state.micNoSignalSinceMs := 0
        DismissMicNoSignalBanner(state)
        if (wasWarn) {
            _NotifyHostTelemetryChanged(cfg, state)
            if (cfg.HasOwnProp("HudVisibilityMode") && (cfg.HudVisibilityMode = "MutedOrAlert" || cfg.HudVisibilityMode = "CornerTallyDot") && IsSet(UpdateHudVisibility))
                try UpdateHudVisibility(cfg, state)
        }
        return false
    }

    if (state._deadMicSinceTick = 0)
        state._deadMicSinceTick := nowTick
    if ((nowTick - state._deadMicSinceTick) < GetDeadMicThresholdMs(cfg))
        return false

    state.deadMicWarn := true
    state.micNoSignalState := "no_signal"
    state.micNoSignalSinceMs := state._deadMicSinceTick
    if (!wasWarn) {
        state._lastDeadMicWarnTick := nowTick
        if (IsSet(DiagnosticLogger))
            try DiagnosticLogger.RecordBreadcrumb("Audio", "DeadMicWatchdog", "LIVE mic below floor for >=" (GetDeadMicThresholdMs(cfg) // 1000) "s")
        if (IsSet(SessionTimeline) && (cfg is Config))
            try SessionTimeline.Record("Alert", "No mic audio signal while unmuted", state, "", -1, "", true)
        if (IsSet(RecordAutoFaultChapterIfEnabled))
            try RecordAutoFaultChapterIfEnabled(cfg, state, "Mic Dead-Air", false)
        if ((!IsSet(g_IsTestMode) || !g_IsTestMode) && !state._deadMicDismissedEpisode)
            ShowMicNoSignalBanner(cfg, state)
        _NotifyHostTelemetryChanged(cfg, state)
        if (cfg.HasOwnProp("HudVisibilityMode") && (cfg.HudVisibilityMode = "MutedOrAlert" || cfg.HudVisibilityMode = "CornerTallyDot") && IsSet(UpdateHudVisibility))
            try UpdateHudVisibility(cfg, state)
    }
    return true
}

GetAudioClippingThreshold(cfg := "") {
    if (IsObject(cfg) && cfg.HasOwnProp("AudioClippingThreshold") && IsNumber(cfg.AudioClippingThreshold))
        return Max(0.80, Min(1.00, Float(cfg.AudioClippingThreshold)))
    return 0.98
}

GetAudioClippingDurationMs(cfg := "") {
    if (IsObject(cfg) && cfg.HasOwnProp("AudioClippingDurationMs") && IsInteger(cfg.AudioClippingDurationMs))
        return Max(500, Min(10000, Integer(cfg.AudioClippingDurationMs)))
    return 2000
}

GetAudioClippingCooldownMs(cfg := "") {
    if (IsObject(cfg) && cfg.HasOwnProp("AudioClippingCooldownMs") && IsInteger(cfg.AudioClippingCooldownMs))
        return Max(5000, Min(120000, Integer(cfg.AudioClippingCooldownMs)))
    return 30000
}

EvaluateAudioClippingWatchdog(cfg, state, peak, isArmed := true, nowTick := "") {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    if (nowTick = "")
        nowTick := A_TickCount
    if (!state.HasOwnProp("audioClippingWarn"))
        state.audioClippingWarn := false
    if (!state.HasOwnProp("_clipSinceTick"))
        state._clipSinceTick := 0
    if (!state.HasOwnProp("_clipClearSinceTick"))
        state._clipClearSinceTick := 0
    if (!state.HasOwnProp("_lastClipAlertTick"))
        state._lastClipAlertTick := 0

    enabled := (!cfg.HasOwnProp("EnableAudioClippingAlert") || cfg.EnableAudioClippingAlert)
    appMuted := (state.HasOwnProp("isMuted") && state.isMuted)
    isStandby := (state.HasOwnProp("isStandby") && state.isStandby)
    wasWarn := !!state.audioClippingWarn

    if (!enabled || appMuted || isStandby || !isArmed || !IsNumber(peak)) {
        state._clipSinceTick := 0
        state._clipClearSinceTick := 0
        state.audioClippingWarn := false
        if (wasWarn) {
            _NotifyHostTelemetryChanged(cfg, state)
            if (cfg.HasOwnProp("HudVisibilityMode") && (cfg.HudVisibilityMode = "MutedOrAlert" || cfg.HudVisibilityMode = "CornerTallyDot") && IsSet(UpdateHudVisibility))
                try UpdateHudVisibility(cfg, state)
        }
        return false
    }

    thr := GetAudioClippingThreshold(cfg)
    durMs := GetAudioClippingDurationMs(cfg)
    cdMs := GetAudioClippingCooldownMs(cfg)
    hot := (Float(peak) >= thr)

    if (hot) {
        state._clipClearSinceTick := 0
        if (state._clipSinceTick = 0)
            state._clipSinceTick := nowTick
        if ((nowTick - state._clipSinceTick) < durMs)
            return wasWarn
        state.audioClippingWarn := true
        if (!wasWarn) {
            canNotify := (state._lastClipAlertTick = 0 || (nowTick - state._lastClipAlertTick) >= cdMs)
            if (canNotify) {
                state._lastClipAlertTick := nowTick
                _EmitWatchdogAlert(cfg, state, "Audio", "AudioClippingWarn",
                    Format("Sustained peak {:.2f} >= {:.2f} for >= {}ms", Float(peak), thr, durMs),
                    "Audio clipping detected — lower mic gain",
                    "Audio clipping detected — lower mic gain",
                    "EF4444", 4500, "Audio Guard")
                if (IsSet(RecordAutoFaultChapterIfEnabled))
                    try RecordAutoFaultChapterIfEnabled(cfg, state, "Audio Clipping", false)
            }
            _NotifyHostTelemetryChanged(cfg, state)
            if (cfg.HasOwnProp("HudVisibilityMode") && (cfg.HudVisibilityMode = "MutedOrAlert" || cfg.HudVisibilityMode = "CornerTallyDot") && IsSet(UpdateHudVisibility))
                try UpdateHudVisibility(cfg, state)
        }
        return true
    }

    state._clipSinceTick := 0
    if (wasWarn) {
        if (state._clipClearSinceTick = 0)
            state._clipClearSinceTick := nowTick
        if ((nowTick - state._clipClearSinceTick) >= 1500) {
            state.audioClippingWarn := false
            state._clipClearSinceTick := 0
            _NotifyHostTelemetryChanged(cfg, state)
            if (cfg.HasOwnProp("HudVisibilityMode") && (cfg.HudVisibilityMode = "MutedOrAlert" || cfg.HudVisibilityMode = "CornerTallyDot") && IsSet(UpdateHudVisibility))
                try UpdateHudVisibility(cfg, state)
        }
    }
    return !!state.audioClippingWarn
}

DismissRecReminderBanner(state := "", *) {
    if (!IsObject(state))
        return
    if (state.HasOwnProp("_recReminderBannerGui") && IsObject(state._recReminderBannerGui)) {
        if (IsSet(Theme))
            try Theme.UnregisterWindow(state._recReminderBannerGui)
        try state._recReminderBannerGui.Destroy()
        state._recReminderBannerGui := ""
    }
    if (IsSet(UnregisterAlertBanner))
        try UnregisterAlertBanner("rec_reminder", state)
}

ShowRecReminderBanner(cfg, state, mode := "paused_speaking") {
    if (!IsObject(state))
        return false
    if (IsSet(CaptureSafety) && !CaptureSafety.AreAlertsEnabled(cfg)) {
        DismissRecReminderBanner(state)
        return false
    }
    isPaused := (mode = "paused_speaking")
    if (state.HasOwnProp("_recReminderBannerGui") && IsObject(state._recReminderBannerGui)) {
        try {
            if (WinExist("ahk_id " state._recReminderBannerGui.Hwnd) && state._recReminderBannerMode = mode) {
                if (IsSet(VirtualDesktopHelper))
                    try VirtualDesktopHelper.EnsureWindowOnCurrentDesktop(state._recReminderBannerGui.Hwnd)
                try DllCall("user32\SetWindowPos", "Ptr", state._recReminderBannerGui.Hwnd, "Ptr", -1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x0213)
                return true
            }
        }
        DismissRecReminderBanner(state)
    }
    bGui := ""
    try {
        bGui := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000", "PresenterSyncRecReminderBanner")
        if (IsSet(ApplyWindowCaptureAffinity))
            ApplyWindowCaptureAffinity(bGui.Hwnd)
        isDark := IsSet(Theme) ? Theme.IsDarkMode() : true
        bGui._isDark := isDark
        bGui.BackColor := isDark ? "1E293B" : "FFFFFF"
        fgHex := isDark ? "F8FAFC" : "0F172A"
        lay := IsSet(CaptureSafety) ? CaptureSafety.GetStandardBannerLayout() : { cardW: 480, accentW: 4, padX: 16, textW: 450 }
        bGui.MarginX := 14
        bGui.MarginY := 10
        accentBar := bGui.Add("Progress", "x0 y0 w" lay.accentW " h96 BackgroundF59E0B cF59E0B", 100)
        bGui.SetFont("s9 w700", IsSet(Theme) ? Theme.UiFont : "Segoe UI")
        bGui.Add("Text", "x" lay.padX " y8 w" lay.textW " +0x80 cF59E0B", isPaused ? "RECORDING STILL PAUSED" : "OBS NOT RECORDING")
        bGui.SetFont("s10 w600", IsSet(Theme) ? Theme.UiFont : "Segoe UI")
        msgTxt := isPaused
            ? "OBS Recording is still paused while you are speaking"
            : "OBS is not recording — start recording?"
        bGui.Add("Text", "x" lay.padX " y+2 w" lay.textW " +0x80 c" fgHex, msgTxt)
        if (isPaused) {
            btnAct := bGui.Add("Button", "x" lay.padX " y+8 w136 h26", "Resume Recording")
            btnAct.OnEvent("Click", (*) => (
                state._recPausedDismissed := true,
                state.recReminderState := "none",
                (IsSet(ExecuteHostPauseRecord) ? ExecuteHostPauseRecord(cfg, state) : false),
                DismissRecReminderBanner(state),
                _NotifyHostTelemetryChanged(cfg, state)
            ))
            btnDismiss := bGui.Add("Button", "x+8 yp w96 h26", "Dismiss")
            btnDismiss.OnEvent("Click", (*) => (
                state._recPausedDismissed := true,
                state.recReminderState := "none",
                DismissRecReminderBanner(state),
                _NotifyHostTelemetryChanged(cfg, state)
            ))
        } else {
            btnAct := bGui.Add("Button", "x" lay.padX " y+8 w128 h26", "Start Recording")
            btnAct.OnEvent("Click", (*) => (
                state._notRecIgnoredSession := true,
                state.recReminderState := "none",
                (IsSet(ExecuteHostToggleRecord) ? ExecuteHostToggleRecord(cfg, state) : false),
                DismissRecReminderBanner(state),
                _NotifyHostTelemetryChanged(cfg, state)
            ))
            btnDismiss := bGui.Add("Button", "x+8 yp w136 h26", "Ignore for Session")
            btnDismiss.OnEvent("Click", (*) => (
                state._notRecIgnoredSession := true,
                state.recReminderState := "none",
                DismissRecReminderBanner(state),
                _NotifyHostTelemetryChanged(cfg, state)
            ))
        }
        if (IsSet(Theme)) {
            Theme.RegisterControl(bGui, btnAct, "Button")
            Theme.RegisterControl(bGui, btnDismiss, "Button")
        }
        if (IsSet(CaptureSafety))
            CaptureSafety.FinalizeBannerCard(bGui, accentBar, lay.cardW)
        else
            bGui.Show("AutoSize NoActivate Hide")
        if (IsSet(RegisterAlertBanner)) {
            RegisterAlertBanner("rec_reminder", bGui.Hwnd, state, 50, true)
            DllCall("user32\ShowWindow", "Ptr", bGui.Hwnd, "Int", 4)
            DllCall("user32\SetWindowPos", "Ptr", bGui.Hwnd, "Ptr", -1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x0213)
            if (IsSet(CaptureSafety))
                CaptureSafety.ReclampMicroToastToPrimary()
        } else if (IsSet(ClampPopupToPrimaryMonitorWorkArea)) {
            ClampPopupToPrimaryMonitorWorkArea(bGui.Hwnd, 224, false)
            DllCall("user32\ShowWindow", "Ptr", bGui.Hwnd, "Int", 4)
            DllCall("user32\SetWindowPos", "Ptr", bGui.Hwnd, "Ptr", -1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x0213)
        } else {
            bGui.GetPos(, , &gw, &gh)
            wa := IsSet(GetPrimaryMonitorWorkArea) ? GetPrimaryMonitorWorkArea() : { left: 0, top: 0, right: A_ScreenWidth, bottom: A_ScreenHeight }
            xPos := wa.left + Round(((wa.right - wa.left) - gw) / 2)
            yPos := wa.top + 224
            bGui.Show("x" xPos " y" yPos " NoActivate")
            WinSetAlwaysOnTop(1, "ahk_id " bGui.Hwnd)
        }
        state._recReminderBannerGui := bGui
        state._recReminderBannerMode := mode
        return true
    } catch {
        if (IsObject(bGui)) {
            if (IsSet(Theme))
                try Theme.UnregisterWindow(bGui)
            try bGui.Destroy()
        }
        return false
    }
}

EvaluateRecordingSafetyReminders(cfg, state, peak, nowTick := "") {
    if (!IsObject(cfg) || !IsObject(state))
        return "none"
    if (nowTick = "")
        nowTick := A_TickCount
    if (!state.HasOwnProp("recReminderState"))
        state.recReminderState := "none"
    if (!state.HasOwnProp("_recPausedSpeakSinceTick"))
        state._recPausedSpeakSinceTick := 0
    if (!state.HasOwnProp("_recPausedLastSpeakTick"))
        state._recPausedLastSpeakTick := 0
    if (!state.HasOwnProp("_recPausedDismissed"))
        state._recPausedDismissed := false
    if (!state.HasOwnProp("_notRecSpeakSinceTick"))
        state._notRecSpeakSinceTick := 0
    if (!state.HasOwnProp("_notRecLastSpeakTick"))
        state._notRecLastSpeakTick := 0
    if (!state.HasOwnProp("_notRecIgnoredSession"))
        state._notRecIgnoredSession := false

    prevMode := String(state.recReminderState)
    obsConn := (state.HasOwnProp("obsConnected") && state.obsConnected)
    obsRec := state.HasOwnProp("obsRecState") ? Integer(state.obsRecState) : 0
    appMuted := (state.HasOwnProp("isMuted") && state.isMuted)
    brbName := (cfg.HasOwnProp("StandbySceneName") && cfg.StandbySceneName != "") ? StrLower(Trim(String(cfg.StandbySceneName))) : "brb"
    curSc := state.HasOwnProp("currentSceneName") ? StrLower(Trim(String(state.currentSceneName))) : ""
    isBrb := (state.HasOwnProp("isStandby") && state.isStandby) || (curSc != "" && curSc = brbName)
    speechFloor := 0.04
    speaking := (IsNumber(peak) && Float(peak) >= speechFloor)

    ; Reset per-pause dismissal whenever recording is no longer paused
    if (obsRec != 2) {
        state._recPausedSpeakSinceTick := 0
        state._recPausedLastSpeakTick := 0
        state._recPausedDismissed := false
    }
    if (obsRec != 0) {
        state._notRecSpeakSinceTick := 0
        state._notRecLastSpeakTick := 0
    }

    ; Guard 1: Paused-Too-Long (Default ON, 20s)
    enPaused := (!cfg.HasOwnProp("EnableRecPausedReminder") || cfg.EnableRecPausedReminder)
    pausedMs := (cfg.HasOwnProp("RecPausedReminderSec") && IsInteger(cfg.RecPausedReminderSec)) ? (Max(5, Min(300, Integer(cfg.RecPausedReminderSec))) * 1000) : 20000
    if (enPaused && obsConn && obsRec == 2 && !appMuted && !isBrb) {
        if (speaking) {
            if (state._recPausedSpeakSinceTick = 0)
                state._recPausedSpeakSinceTick := nowTick
            state._recPausedLastSpeakTick := nowTick
        } else if (state._recPausedSpeakSinceTick > 0 && (nowTick - state._recPausedLastSpeakTick) > 2500) {
            state._recPausedSpeakSinceTick := 0
        }
        if (state._recPausedSpeakSinceTick > 0 && (nowTick - state._recPausedSpeakSinceTick) >= pausedMs && !state._recPausedDismissed) {
            state.recReminderState := "paused_speaking"
            if (prevMode != "paused_speaking") {
                if (IsSet(DiagnosticLogger))
                    try DiagnosticLogger.RecordBreadcrumb("Safety", "RecPausedReminder", "OBS recording paused while speaking >=" (pausedMs // 1000) "s")
                if (IsSet(SessionTimeline) && (cfg is Config))
                    try SessionTimeline.Record("Alert", "OBS Recording still paused while speaking", state)
                if (!IsSet(g_IsTestMode) || !g_IsTestMode)
                    ShowRecReminderBanner(cfg, state, "paused_speaking")
                _NotifyHostTelemetryChanged(cfg, state)
            }
            return "paused_speaking"
        }
        if (prevMode = "paused_speaking" && state._recPausedDismissed) {
            state.recReminderState := "none"
            DismissRecReminderBanner(state)
            _NotifyHostTelemetryChanged(cfg, state)
        }
        return state.recReminderState
    }

    ; Guard 2: Opt-In Not-Recording Reminder (Default OFF, 60s, once per session)
    enNotRec := (cfg.HasOwnProp("EnableNotRecordingReminder") && cfg.EnableNotRecordingReminder)
    notRecMs := (cfg.HasOwnProp("NotRecordingReminderSec") && IsInteger(cfg.NotRecordingReminderSec)) ? (Max(15, Min(600, Integer(cfg.NotRecordingReminderSec))) * 1000) : 60000
    if (enNotRec && obsConn && obsRec == 0 && !appMuted && !isBrb && !state._notRecIgnoredSession) {
        if (speaking) {
            if (state._notRecSpeakSinceTick = 0)
                state._notRecSpeakSinceTick := nowTick
            state._notRecLastSpeakTick := nowTick
        } else if (state._notRecSpeakSinceTick > 0 && (nowTick - state._notRecLastSpeakTick) > 2500) {
            state._notRecSpeakSinceTick := 0
        }
        if (state._notRecSpeakSinceTick > 0 && (nowTick - state._notRecSpeakSinceTick) >= notRecMs) {
            state.recReminderState := "not_recording"
            if (prevMode != "not_recording") {
                if (IsSet(DiagnosticLogger))
                    try DiagnosticLogger.RecordBreadcrumb("Safety", "NotRecordingReminder", "OBS not recording while speaking >=" (notRecMs // 1000) "s")
                if (IsSet(SessionTimeline) && (cfg is Config))
                    try SessionTimeline.Record("Alert", "OBS is not recording while speaking", state)
                if (!IsSet(g_IsTestMode) || !g_IsTestMode)
                    ShowRecReminderBanner(cfg, state, "not_recording")
                _NotifyHostTelemetryChanged(cfg, state)
            }
            return "not_recording"
        }
        return state.recReminderState
    }

    if (prevMode != "none") {
        state.recReminderState := "none"
        DismissRecReminderBanner(state)
        _NotifyHostTelemetryChanged(cfg, state)
    }
    return "none"
}

SafetyWatchdogTick(cfg, state) {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    nowTick := A_TickCount
    isSlideshow := WinExist("ahk_class screenClass ahk_exe POWERPNT.EXE") ? true : false
    if (isSlideshow || (state.HasOwnProp("slideIndex") && state.slideIndex > 0)) {
        prevSlideIdx := state.HasOwnProp("slideIndex") ? state.slideIndex : 0
        prevSlideTot := state.HasOwnProp("slideTotal") ? state.slideTotal : 0
        try PollPowerPointSlideTelemetry(state)
        if (state.slideIndex != prevSlideIdx || state.slideTotal != prevSlideTot)
            _NotifyHostTelemetryChanged(cfg, state)
    }
    obsConn := (state.HasOwnProp("obsConnected") && state.obsConnected)
    zoomConn := (state.HasOwnProp("zoomConnected") && state.zoomConnected)

    if (obsConn)
        EvaluateForgottenRecordWatchdog(cfg, state, isSlideshow, nowTick)
    else
        state._forgotRecSinceTick := 0

    EvaluateStreamDropWatchdog(cfg, state, nowTick)

    if ((!cfg.HasOwnProp("EnableLowDiskWatchdog") || cfg.EnableLowDiskWatchdog)
        && state.HasOwnProp("obsRecState") && state.obsRecState == 1) {
        if (!state.HasOwnProp("_lastLowDiskPollTick"))
            state._lastLowDiskPollTick := 0
        if (state._lastLowDiskPollTick = 0 || (nowTick - state._lastLowDiskPollTick) >= 30000) {
            state._lastLowDiskPollTick := nowTick
            recDir := (state.HasOwnProp("recordDirectory") && state.recordDirectory != "") ? state.recordDirectory : ""
            if (recDir = "" && obsConn && state.HasOwnProp("obsWs") && IsObject(state.obsWs))
                SendObsRequest(state.obsWs, "GetRecordDirectory", "InitRecordDir")
            if (recDir != "") {
                freeMb := -1
                try freeMb := DriveGetSpaceFree(recDir)
                EvaluateLowDiskWatchdog(cfg, state, freeMb, nowTick)
            }
        }
    } else {
        state._lastLowDiskPollTick := 0
        if (state.HasOwnProp("lowDiskWarnLevel") && state.lowDiskWarnLevel != 0)
            EvaluateLowDiskWatchdog(cfg, state, -1, nowTick)
    }

    hasSession := (obsConn || zoomConn || isSlideshow)
    isMutedNow := (state.HasOwnProp("isMuted") && state.isMuted)
    isStandbyNow := (state.HasOwnProp("isStandby") && state.isStandby)
    if ((!cfg.HasOwnProp("EnableDeadMicWatchdog") || cfg.EnableDeadMicWatchdog
        || !cfg.HasOwnProp("EnableAudioClippingAlert") || cfg.EnableAudioClippingAlert
        || !cfg.HasOwnProp("EnableRecPausedReminder") || cfg.EnableRecPausedReminder
        || (cfg.HasOwnProp("EnableNotRecordingReminder") && cfg.EnableNotRecordingReminder))
        && !isMutedNow && !isStandbyNow && hasSession) {
        obsFresh := obsConn && state.HasOwnProp("obsMicPeakTick") && state.obsMicPeakTick > 0
            && (nowTick - state.obsMicPeakTick) <= 2000
            && state.HasOwnProp("obsMicPeak") && IsNumber(state.obsMicPeak) && Float(state.obsMicPeak) >= 0.0
        if (obsFresh) {
            effPeak := Float(state.obsMicPeak)
            state._obsMicPeakConsumed := true
            EvaluateDeadMicWatchdog(cfg, state, effPeak, true, nowTick)
            EvaluateRecordingSafetyReminders(cfg, state, effPeak, nowTick)
            ; OBS InputVolumeMeters evaluates EvaluateAudioClippingWatchdog on 250ms cadence directly
        } else {
            rawWasapi := (IsSet(AudioMeter) && AudioMeter.HasMethod("GetRawPeak"))
                ? AudioMeter.GetRawPeak()
                : (IsSet(AudioMeter) ? AudioMeter.GetPeak() : -1.0)
            if (rawWasapi < 0.0) {
                EvaluateDeadMicWatchdog(cfg, state, 0.0, false, nowTick)
                EvaluateAudioClippingWatchdog(cfg, state, 0.0, false, nowTick)
                EvaluateRecordingSafetyReminders(cfg, state, 0.0, nowTick)
            } else {
                curPeak := state.HasOwnProp("voicePeak") ? Float(state.voicePeak) : 0.0
                effPeak := Max(rawWasapi, curPeak)
                EvaluateDeadMicWatchdog(cfg, state, effPeak, true, nowTick)
                EvaluateAudioClippingWatchdog(cfg, state, effPeak, true, nowTick)
                EvaluateRecordingSafetyReminders(cfg, state, effPeak, nowTick)
            }
        }
    } else {
        EvaluateDeadMicWatchdog(cfg, state, 0.0, false, nowTick)
        EvaluateAudioClippingWatchdog(cfg, state, 0.0, false, nowTick)
        EvaluateRecordingSafetyReminders(cfg, state, 0.0, nowTick)
    }
    if (IsSet(CheckHostRelayKeepaliveWatchdog))
        CheckHostRelayKeepaliveWatchdog(cfg, state, nowTick)
    return true
}

UpdateSafetyWatchdogTimer(cfg, state) {
    if (!IsObject(state) || !state.HasOwnProp("safetyWatchdogFn") || !state.safetyWatchdogFn)
        return false
    enabled := IsObject(cfg) && (
        (!cfg.HasOwnProp("EnableForgottenRecordWatchdog") || cfg.EnableForgottenRecordWatchdog)
        || (!cfg.HasOwnProp("AutoRecordOnStreamDrop") || cfg.AutoRecordOnStreamDrop)
        || (!cfg.HasOwnProp("EnableLowDiskWatchdog") || cfg.EnableLowDiskWatchdog)
        || (!cfg.HasOwnProp("EnableDeadMicWatchdog") || cfg.EnableDeadMicWatchdog)
        || (!cfg.HasOwnProp("EnableAudioClippingAlert") || cfg.EnableAudioClippingAlert)
        || (!cfg.HasOwnProp("EnableRecPausedReminder") || cfg.EnableRecPausedReminder)
        || (cfg.HasOwnProp("EnableNotRecordingReminder") && cfg.EnableNotRecordingReminder)
        || (IsSet(ShouldEnableHostInternetRelay) && ShouldEnableHostInternetRelay(cfg))
    )
    if (enabled) {
        SetTimer(state.safetyWatchdogFn, 1000)
        return true
    }
    SetTimer(state.safetyWatchdogFn, 0)
    wasDeadMic := state.HasOwnProp("deadMicWarn") && state.deadMicWarn
    state._forgotRecSinceTick := 0
    state._streamDropSinceTick := 0
    state._deadMicSinceTick := 0
    state._deadMicDismissedEpisode := false
    state.deadMicWarn := false
    state.micNoSignalState := "ok"
    state.micNoSignalSinceMs := 0
    DismissMicNoSignalBanner(state)
    if (wasDeadMic) {
        _NotifyHostTelemetryChanged(cfg, state)
        if (IsObject(cfg) && cfg.HasOwnProp("HudVisibilityMode") && (cfg.HudVisibilityMode = "MutedOrAlert" || cfg.HudVisibilityMode = "CornerTallyDot") && IsSet(UpdateHudVisibility))
            try UpdateHudVisibility(cfg, state)
    }
    if (state.HasOwnProp("lowDiskWarnLevel") && state.lowDiskWarnLevel != 0)
        EvaluateLowDiskWatchdog(cfg, state, -1)
    return false
}

EvaluateRecStallWatchdog(cfg, state, outputBytes, recActive, nowTick := "") {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    if (nowTick = "")
        nowTick := A_TickCount
    if (!state.HasOwnProp("recStallWarn"))
        state.recStallWarn := false
    if (!state.HasOwnProp("_lastRecOutputBytes"))
        state._lastRecOutputBytes := -1
    if (!state.HasOwnProp("_lastRecBytesAdvanceTick"))
        state._lastRecBytesAdvanceTick := 0
    if (!recActive || !IsNumber(outputBytes) || Float(outputBytes) < 0) {
        was := !!state.recStallWarn
        state.recStallWarn := false
        state._lastRecOutputBytes := -1
        state._lastRecBytesAdvanceTick := 0
        if (was)
            _NotifyHostTelemetryChanged(cfg, state)
        return false
    }
    bytesVal := Integer(Float(outputBytes))
    if (state._lastRecOutputBytes < 0 || bytesVal > state._lastRecOutputBytes) {
        was := !!state.recStallWarn
        state.recStallWarn := false
        state._lastRecOutputBytes := bytesVal
        state._lastRecBytesAdvanceTick := nowTick
        if (was)
            _NotifyHostTelemetryChanged(cfg, state)
        return false
    }
    if (state._lastRecBytesAdvanceTick > 0 && (nowTick - state._lastRecBytesAdvanceTick) >= 15000) {
        if (!state.recStallWarn) {
            state.recStallWarn := true
            _EmitWatchdogAlert(cfg, state, "Safety", "RecStallWarn", "bytes=" bytesVal, "OBS Recording Stall: outputBytes frozen at " bytesVal " bytes", "OBS Recording Stall — outputBytes frozen", "EF4444", 5500, "Rec Guard")
            _NotifyHostTelemetryChanged(cfg, state, true)
        }
        return true
    }
    return false
}

EvaluateEncoderOverloadWatchdog(cfg, state, activeFps, renderSkipped, outputSkipped, avgRenderMs, nowTick := "") {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    if (!state.HasOwnProp("encoderOverloadWarn"))
        state.encoderOverloadWarn := false
    prevR := state.HasOwnProp("obsRenderSkipped") ? Integer(state.obsRenderSkipped) : -1
    prevO := state.HasOwnProp("obsOutputSkipped") ? Integer(state.obsOutputSkipped) : -1
    state.obsActiveFps := Round(Float(activeFps), 1)
    state.obsRenderSkipped := Integer(renderSkipped)
    state.obsOutputSkipped := Integer(outputSkipped)
    state.obsAvgRenderMs := Round(Float(avgRenderMs), 1)
    dR := (prevR >= 0 && state.obsRenderSkipped >= prevR) ? (state.obsRenderSkipped - prevR) : 0
    dO := (prevO >= 0 && state.obsOutputSkipped >= prevO) ? (state.obsOutputSkipped - prevO) : 0
    over := (dR >= 15 || dO >= 15 || Float(avgRenderMs) >= 33.0)
    was := !!state.encoderOverloadWarn
    state.encoderOverloadWarn := over
    if (over && !was) {
        _EmitWatchdogAlert(cfg, state, "Safety", "EncoderOverloadWarn", "dR=" dR " dO=" dO " avgMs=" state.obsAvgRenderMs, "OBS Encoder Overload (skipped=" (dR + dO) ", render=" state.obsAvgRenderMs "ms)", "OBS Encoder Overload — dropped frames", "F59E0B", 4500, "OBS Health")
        _NotifyHostTelemetryChanged(cfg, state, true)
    } else if (!over && was) {
        _NotifyHostTelemetryChanged(cfg, state)
    }
    return over
}

ArmHostOptimisticReconcile(cfg, state, delayMs := 300) {
    if (!IsObject(state))
        return
    if (!state.HasOwnProp("_optimisticTimerFn") || !IsObject(state._optimisticTimerFn))
        state._optimisticTimerFn := _ReconcileHostOptimisticMute.Bind(cfg, state)
    try SetTimer(state._optimisticTimerFn, -Max(50, Integer(delayMs)))
}

CancelHostOptimisticReconcile(state) {
    if (!IsObject(state))
        return
    state._optimisticMutePending := false
    if (state.HasOwnProp("_optimisticTimerFn") && IsObject(state._optimisticTimerFn))
        try SetTimer(state._optimisticTimerFn, 0)
}

; v9.7 (Live Finding A): bounded verification. The optimistic indicator may never outlive
; ~3 unconfirmed GetInputMute probes (~1.3s). On exhaustion / OBS offline / op:7 failure we roll back
; to the last OBS-confirmed state, rebroadcast authoritative state, and alert.
_ReconcileHostOptimisticMute(cfg, state) {
    if (!IsObject(state) || !state.HasOwnProp("_optimisticMutePending") || !state._optimisticMutePending)
        return
    attempts := state.HasOwnProp("_reconcileAttempts") ? state._reconcileAttempts : 0
    if (attempts < 3 && IsObject(state.obsWs) && state.HasOwnProp("obsConnected") && state.obsConnected && IsSet(SendObsRequest) && IsObject(cfg)) {
        state._reconcileAttempts := attempts + 1
        escMic := IsSet(EscapeJsonStr) ? EscapeJsonStr(cfg.HasOwnProp("targetMicName") ? cfg.targetMicName : "Mic/Aux") : "Mic/Aux"
        SendObsRequest(state.obsWs, "GetInputMute", "ReconcileObsMute", '{"inputName":"' escMic '"}')
        ArmHostOptimisticReconcile(cfg, state, attempts = 0 ? 450 : 400)
        return
    }
    RollbackHostOptimisticMute(cfg, state, attempts >= 3 ? "OBS did not confirm mute change" : "OBS unavailable")
}

RollbackHostOptimisticMute(cfg, state, reason := "") {
    if (!IsObject(state))
        return
    hadPending := state.HasOwnProp("_optimisticMutePending") && state._optimisticMutePending
    if (!hadPending)
        return
    CancelHostOptimisticReconcile(state)
    state._reconcileAttempts := 0
    prior := state.HasOwnProp("_mutePreOptimistic") ? !!state._mutePreOptimistic : !!state.isMuted
    if (IsSet(DiagnosticLogger))
        try DiagnosticLogger.RecordBreadcrumb("Audio", "MuteOptimisticRollback", "reason=" reason " rollbackTo=" (prior ? "muted" : "live"))
    if (!!state.isMuted != prior && IsSet(SyncUIState))
        SyncUIState(cfg, state, prior, false)
    else if (IsSet(BroadcastHostRelayMuteState))
        try BroadcastHostRelayMuteState(cfg, state)
    if (IsSet(HostBridgeBroadcastMuteState))
        try HostBridgeBroadcastMuteState(cfg, state)
    if (IsSet(ShowCaptureSafeMicroToast))
        try ShowCaptureSafeMicroToast("PresenterSync: mute change not confirmed by OBS (" reason ") - showing real state: " (prior ? "MUTED" : "LIVE"), 3000)
}

SyncUIState(cfg, state, obsIsMuted, isOptimistic := false) {
    if (isOptimistic) {
        if (!state.HasOwnProp("_optimisticMutePending") || !state._optimisticMutePending) {
            state._mutePreOptimistic := !!state.isMuted
            state._reconcileAttempts := 0
        }
        state._optimisticMutePending := true
        changedOpt := (state.isMuted != obsIsMuted)
        if (changedOpt) {
            state.isMuted := obsIsMuted
            cfg.IsMuted := obsIsMuted
            if (!obsIsMuted) {
                state.voiceWhileMuted := false
                state.mutedVoiceAboveSince := 0
                state.mutedVoiceQuietSince := 0
            } else {
                if (state.HasOwnProp("osMicMutedDrift") && state.osMicMutedDrift)
                    state.osMicMutedDrift := false
                if (state.HasOwnProp("deadMicWarn") && state.deadMicWarn)
                    state.deadMicWarn := false
                state.micNoSignalState := "ok"
                state.micNoSignalSinceMs := 0
                state._deadMicDismissedEpisode := false
                state._deadMicSinceTick := 0
                DismissMicNoSignalBanner(state)
            }
            if (state.HasOwnProp("osMicMuted") && state.osMicMuted)
                try EvaluateOsMicDrift(cfg, state, true)
            PlayMuteAnimation(cfg, state)
            UpdateVoiceMeterTimer(cfg, state)
            UpdateMutedVoiceMonitorTimer(cfg, state)
            if (cfg.HasOwnProp("HudVisibilityMode") && (cfg.HudVisibilityMode = "MutedOrAlert" || cfg.HudVisibilityMode = "CornerTallyDot"))
                UpdateHudVisibility(cfg, state)
        }
        ArmHostOptimisticReconcile(cfg, state, 300)
        return
    }

    wasOptimistic := (state.HasOwnProp("_optimisticMutePending") && state._optimisticMutePending)
    CancelHostOptimisticReconcile(state)
    state._reconcileAttempts := 0
    stateChanged := (state.isMuted != obsIsMuted)
    if (stateChanged || wasOptimistic) {
        state.isMuted := obsIsMuted
        cfg.IsMuted := obsIsMuted
        if (cfg.HasMethod("WriteBoolDeferred"))
            cfg.WriteBoolDeferred("Settings", "IsMuted", state.isMuted, 250)
        else
            cfg.WriteBool("Settings", "IsMuted", state.isMuted)
        if (!obsIsMuted) {
            state.voiceWhileMuted := false
            state.mutedVoiceAboveSince := 0
            state.mutedVoiceQuietSince := 0
        } else {
            if (state.HasOwnProp("osMicMutedDrift") && state.osMicMutedDrift)
                state.osMicMutedDrift := false
            if (state.HasOwnProp("deadMicWarn") && state.deadMicWarn)
                state.deadMicWarn := false
            state.micNoSignalState := "ok"
            state.micNoSignalSinceMs := 0
            state._deadMicDismissedEpisode := false
            state._deadMicSinceTick := 0
            DismissMicNoSignalBanner(state)
        }
        if (state.HasOwnProp("osMicMuted") && state.osMicMuted)
            try EvaluateOsMicDrift(cfg, state, true)
        BroadcastHostRelayMuteState(cfg, state)
        if (stateChanged) {
            PlayMuteAnimation(cfg, state)
            UpdateVoiceMeterTimer(cfg, state)
            UpdateMutedVoiceMonitorTimer(cfg, state)
            if (cfg.HasOwnProp("HudVisibilityMode") && (cfg.HudVisibilityMode = "MutedOrAlert" || cfg.HudVisibilityMode = "CornerTallyDot"))
                UpdateHudVisibility(cfg, state)
        }
        if (cfg.HasOwnProp("EnableAudioCue") && cfg.EnableAudioCue)
            PlayMuteAudioCue(obsIsMuted)
        if (cfg.HasOwnProp("EnableMuteToast") && cfg.EnableMuteToast)
            ShowMuteToast(obsIsMuted)
        if (IsSet(SessionTimeline) && (cfg is Config))
            SessionTimeline.Record("Mic", obsIsMuted ? "Mic Muted" : "Mic Live", state, cfg.targetMicName, -1, "", true)
    }
}

; --- HUD APPEARANCE & CONFIG HELPERS ---
RefreshHudAppearance(cfg, state) {
    state.animSeq += 1
    state.baseAlpha := cfg.OpacityLevel
    state._breathStepAlpha := cfg.OpacityLevel
    state.currentAlpha := (state.HasOwnProp("isAutoDodged") && state.isAutoDodged) ? Min(cfg.OpacityLevel, UIConstants.DODGE_ALPHA) : cfg.OpacityLevel
    state.secondaryCurrentAlpha := (state.HasOwnProp("secondaryIsAutoDodged") && state.secondaryIsAutoDodged) ? Min(cfg.OpacityLevel, UIConstants.DODGE_ALPHA) : cfg.OpacityLevel
    state.breathDir := cfg.AggressivePulse ? -UIConstants.PULSE_STEP_AGGRESSIVE : -UIConstants.PULSE_STEP_NORMAL
    state.ComputeDimensions(cfg)
    UpdateHudLayout(state, state.savedX, state.savedY)
    UpdateHudVisibility(cfg, state)
    ApplyHudCaptureExclusion(cfg, state)
    if (IsAnyMicHudVisible(cfg) && state.isMuted)
        SetTimer state.breathTimerFn, (cfg.AggressivePulse ? UIConstants.PULSE_INTERVAL_AGGRESSIVE : UIConstants.PULSE_INTERVAL_NORMAL)
    else
        SetTimer state.breathTimerFn, 0
}

SetThemeMode(cfg, themeMenu, mode, *) {
    cfg.ThemeMode := mode
    cfg.Write((cfg is Config) ? "Settings" : "Appearance", "ThemeMode", mode)
    if IsObject(themeMenu) {
        themeMenu.Uncheck("Follow System")
        themeMenu.Uncheck("Dark Mode")
        themeMenu.Uncheck("Light Mode")
        if (mode = "Dark")
            themeMenu.Check("Dark Mode")
        else if (mode = "Light")
            themeMenu.Check("Light Mode")
        else
            themeMenu.Check("Follow System")
    }
    Theme.SetMode(mode)
}

SetScale(cfg, state, val, *) {
    cfg.IndicatorScale := val
    cfg.Write("Settings", "IndicatorScale", val)
    if IsObject(state)
        RefreshHudAppearance(cfg, state)
}

ResetAppearance(cfg, state := "", *) {
    cfg.ResetAppearance()
    if IsObject(state)
        RefreshHudAppearance(cfg, state)
}

ResetSettings(cfg, *) {
    cfg.DeleteFile()
    Reload()
}

ResetTrayPosition(cfg, state := "", *) {
    cfg.ResetPosition()
    if IsObject(state)
        RefreshHudAppearance(cfg, state)
}

ToggleSecondaryMicHud(cfg, state := "", *) {
    cfg.ShowSecondaryMicHud := !cfg.ShowSecondaryMicHud
    cfg.WriteBool("Settings", "ShowSecondaryMicHud", cfg.ShowSecondaryMicHud)
    if (IsObject(state)) {
        UpdateHudVisibility(cfg, state)
        ApplyHudCaptureExclusion(cfg, state)
        if (state.HasOwnProp("breathTimerFn") && state.breathTimerFn) {
            if (IsAnyMicHudVisible(cfg) && state.isMuted)
                SetTimer state.breathTimerFn, (cfg.AggressivePulse ? UIConstants.PULSE_INTERVAL_AGGRESSIVE : UIConstants.PULSE_INTERVAL_NORMAL)
            else
                SetTimer state.breathTimerFn, 0
        }
    }
}

ResetSecondaryTrayPosition(cfg, state := "", *) {
    cfg.ResetSecondaryPosition()
    if IsObject(state)
        RefreshHudAppearance(cfg, state)
}

; --- MAGNETIC SNAP, CLICK-THROUGH & AUTO-DODGE ---
GetHudGuiList(state, includeSecondary := true) {
    guis := []
    if (!IsObject(state))
        return guis
    for _, prop in _GetHudGuiPropNames(includeSecondary) {
        if (state.HasOwnProp(prop) && IsGuiValid(state.%prop%))
            guis.Push(state.%prop%)
    }
    return guis
}

GetHudTierFlags(cfg) {
    ; 5-Layer HUD flags:
    ;   Layer 1: MicGui
    ;   Layer 2 (rowZoom): ChatGui + ZoomRecGui (Zoom/Conferencing dedicated tier)
    ;   Layer 3 (row2 / rowObsRec): RecGui + VCamGui (OBS Recording + Virtual Camera)
    ;   Layer 4 (row3 / rowStudioScene): StudioGui + FreezeGui + SceneGui
    ;   Layer 5 (row4 / rowStream): StreamGui + BitrateGui
    if (!IsObject(cfg))
        return { rowZoom: true, row2: true, row3: true, row4: true, showZoomChat: true, showZoomRec: true, showStudioScene: true, showFreeze: false }
    showExtra := cfg.HasOwnProp("ShowExtraHuds") ? !!cfg.ShowExtraHuds : true
    zFlag := (!cfg.HasOwnProp("ShowZoomLayerHud") || cfg.ShowZoomLayerHud)
    zChat := (!cfg.HasOwnProp("ShowZoomChatHud") || cfg.ShowZoomChatHud)
    zRec := (!cfg.HasOwnProp("ShowZoomRecHud") || cfg.ShowZoomRecHud)
    r2Flag := (!cfg.HasOwnProp("ShowRow2RecChatHud") || cfg.ShowRow2RecChatHud)
    r3Flag := (!cfg.HasOwnProp("ShowRow3StudioSceneHud") || cfg.ShowRow3StudioSceneHud)
    frzFlag := (cfg.HasOwnProp("ShowFreezeHud") && cfg.ShowFreezeHud)
    strmFlag := (!cfg.HasOwnProp("ShowStreamHud") || cfg.ShowStreamHud)
    enableWS := cfg.HasOwnProp("EnableWS") ? !!cfg.EnableWS : true
    showStdScn := !!(showExtra && enableWS && r3Flag)
    showFrz := !!(showExtra && enableWS && frzFlag)
    return {
        rowZoom: !!(showExtra && zFlag && (zChat || zRec)),
        row2: !!(showExtra && enableWS && r2Flag),
        row3: !!(showStdScn || showFrz),
        row4: !!(showExtra && enableWS && strmFlag),
        showZoomChat: zChat,
        showZoomRec: zRec,
        showStudioScene: showStdScn,
        showFreeze: showFrz
    }
}

GetHudStackBounds(cfg, state) {
    extraTopPad := 0
    if (IsObject(cfg) && (cfg is Config)) {
        t := GetHudTierFlags(cfg)
        zoomH := state.HasOwnProp("zoomRowHeight") ? state.zoomRowHeight : 30
        r3SubGap := (state.HasOwnProp("row3SubGap") && state.row3SubGap > 0) ? state.row3SubGap : 4
        r3TwoRow := (state.HasOwnProp("row3TwoRow") && state.row3TwoRow && ((state.HasOwnProp("studioW") && state.studioW > 0) || (state.HasOwnProp("freezeW") && state.freezeW > 0)) && (state.HasOwnProp("sceneW") && state.sceneW > 0))
        r3SpanH := r3TwoRow ? ((2 * state.row3Height) + r3SubGap) : state.row3Height
        extraTopPad := (t.rowZoom ? (zoomH + state.hudGap) : 0) + (t.row2 ? (state.recHeight + state.hudGap) : 0) + (t.row3 ? (r3SpanH + state.hudGap) : 0) + (t.row4 ? (state.row4Height + state.hudGap) : 0)
    }
    return {
        left: state.savedX,
        top: state.savedY - extraTopPad,
        right: state.savedX + state.baseWidth,
        bottom: state.savedY + state.baseHeight,
        extraTopPad: extraTopPad,
        stackW: state.baseWidth
    }
}

GetCandidateSnapWindowRects(state := "") {
    rects := []
    hudHwnds := Map()
    for g in GetHudGuiList(state)
        hudHwnds[g.Hwnd] := true
    static targetProcs := Map(
        "obs64.exe", true, "obs32.exe", true, "powerpnt.exe", true,
        "zoom.exe", true, "ms-teams.exe", true, "teams.exe", true,
        "chrome.exe", true, "msedge.exe", true, "firefox.exe", true, "brave.exe", true
    )
    for hwnd in WinGetList() {
        if (hudHwnds.Has(hwnd) || !DllCall("IsWindowVisible", "Ptr", hwnd))
            continue
        try {
            if (WinGetMinMax("ahk_id " hwnd) == -1)
                continue
            proc := StrLower(WinGetProcessName("ahk_id " hwnd))
            if (!targetProcs.Has(proc))
                continue
            buf := Buffer(16, 0)
            if (DllCall("dwmapi\DwmGetWindowAttribute", "Ptr", hwnd, "UInt", 9, "Ptr", buf.Ptr, "UInt", 16, "Int") == 0) {
                rl := NumGet(buf, 0, "Int"), rt := NumGet(buf, 4, "Int")
                rr := NumGet(buf, 8, "Int"), rb := NumGet(buf, 12, "Int")
            } else {
                WinGetPos(&rl, &rt, &rw, &rh, "ahk_id " hwnd)
                rr := rl + rw, rb := rt + rh
            }
            if ((rr - rl) >= 120 && (rb - rt) >= 80)
                rects.Push({ left: rl, top: rt, right: rr, bottom: rb })
        }
    }
    return rects
}

ComputeMagneticSnap(rawX, rawY, stackW, baseH, extraTopPad := 0, threshold := 14, candidateRects := "", workArea := "") {
    if (!IsObject(workArea)) {
        cx := rawX + (stackW // 2), cy := rawY + (baseH // 2)
        waIdx := 1
        monCount := MonitorGetCount()
        matched := false
        bestDistSq := 999999999999
        Loop monCount {
            MonitorGet(A_Index, &mL, &mT, &mR, &mB)
            if (cx >= mL && cx < mR && cy >= mT && cy < mB) {
                waIdx := A_Index
                matched := true
                break
            }
            mcx := (mL + mR) / 2.0
            mcy := (mT + mB) / 2.0
            dSq := (cx - mcx) * (cx - mcx) + (cy - mcy) * (cy - mcy)
            if (dSq < bestDistSq) {
                bestDistSq := dSq
                waIdx := A_Index
            }
        }
        MonitorGetWorkArea(waIdx, &waL, &waT, &waR, &waB)
        workArea := { left: waL, top: waT, right: waR, bottom: waB }
    }

    pad := UIConstants.SCREEN_MIN_PAD
    xTargets := [workArea.left + pad, workArea.right - pad - stackW]
    yTargets := [workArea.top + extraTopPad + pad, workArea.bottom - pad - baseH]

    if (IsObject(candidateRects)) {
        for r in candidateRects {
            xTargets.Push(r.left, r.left - stackW - 6, r.right - stackW - 6, r.right + 6)
            yTargets.Push(r.top + extraTopPad, r.bottom - baseH)
        }
    }

    bestX := rawX, bestDx := threshold + 1, didSnapX := false
    for tx in xTargets {
        dx := Abs(tx - rawX)
        if (dx <= threshold && dx < bestDx) {
            bestDx := dx
            bestX := tx
            didSnapX := true
        }
    }

    bestY := rawY, bestDy := threshold + 1, didSnapY := false
    for ty in yTargets {
        dy := Abs(ty - rawY)
        if (dy <= threshold && dy < bestDy) {
            bestDy := dy
            bestY := ty
            didSnapY := true
        }
    }

    bestX := Max(workArea.left, Min(bestX, workArea.right - stackW))
    bestY := Max(workArea.top + extraTopPad, Min(bestY, workArea.bottom - baseH))
    return { x: Round(bestX), y: Round(bestY), snappedX: didSnapX, snappedY: didSnapY }
}

ApplyHudClickThroughStyle(cfg, state, forceClickThrough := -1) {
    altHeld := GetKeyState("Alt", "P")
    clickThruCfg := (cfg.HasOwnProp("HudClickThrough") && cfg.HudClickThrough)
    wantPassThrough := (forceClickThrough != -1)
        ? !!forceClickThrough
        : ((clickThruCfg || (state.HasOwnProp("isAutoDodged") && state.isAutoDodged)) && !altHeld)
    styleFlag := wantPassThrough ? "+0x20" : "-0x20"
    secPassThrough := (forceClickThrough != -1)
        ? !!forceClickThrough
        : ((clickThruCfg || (state.HasOwnProp("secondaryIsAutoDodged") && state.secondaryIsAutoDodged)) && !altHeld)
    secFlag := secPassThrough ? "+0x20" : "-0x20"

    prevDhw := DetectHiddenWindows(true)
    try {
        for g in GetHudGuiList(state, false) {
            try WinSetExStyle(styleFlag, "ahk_id " g.Hwnd)
        }
        if (IsObject(state) && state.HasOwnProp("SecondaryMicGui") && IsGuiValid(state.SecondaryMicGui)) {
            try WinSetExStyle(secFlag, "ahk_id " state.SecondaryMicGui.Hwnd)
        }
    } finally {
        DetectHiddenWindows(prevDhw)
    }
    return wantPassThrough
}

UpdateAutoDodgeTimer(cfg, state) {
    if (!IsObject(state) || !state.HasOwnProp("autoDodgeTimerFn") || !state.autoDodgeTimerFn)
        return
    primActive := !IsHudSuppressed(cfg) && IsGuiValid(state.MicGui)
    secActive := !IsSecondaryHudSuppressed(cfg) && state.HasOwnProp("SecondaryMicGui") && IsGuiValid(state.SecondaryMicGui)
    needPoll := (primActive || secActive)
        && ((cfg.HasOwnProp("HudAutoDodge") && cfg.HudAutoDodge) || (cfg.HasOwnProp("HudClickThrough") && cfg.HudClickThrough))
    SetTimer(state.autoDodgeTimerFn, needPoll ? UIConstants.DODGE_POLL_INTERVAL_MS : 0)
    if (!needPoll) {
        if (state.HasOwnProp("isAutoDodged") && state.isAutoDodged) {
            state.isAutoDodged := false
            state.currentAlpha := state.baseAlpha
            ApplyHudClickThroughStyle(cfg, state)
            for g in GetHudGuiList(state, false)
                Gdip.SetLayeredAlpha(g.Hwnd, state.currentAlpha)
        }
        if (state.HasOwnProp("secondaryIsAutoDodged") && state.secondaryIsAutoDodged) {
            state.secondaryIsAutoDodged := false
            state.secondaryCurrentAlpha := state.baseAlpha
            ApplyHudClickThroughStyle(cfg, state)
            if (state.HasOwnProp("SecondaryMicGui") && IsGuiValid(state.SecondaryMicGui))
                Gdip.SetLayeredAlpha(state.SecondaryMicGui.Hwnd, state.secondaryCurrentAlpha)
        }
    }
}

AutoDodgeTick(cfg, state, cursorPos := "", altHeldOverride := -1) {
    if (!IsObject(state) || !IsAnyMicHudVisible(cfg))
        return
    altHeld := (altHeldOverride != -1) ? !!altHeldOverride : GetKeyState("Alt", "P")
    dodgeEnabled := (cfg.HasOwnProp("HudAutoDodge") && cfg.HudAutoDodge)
    clickThroughEnabled := (cfg.HasOwnProp("HudClickThrough") && cfg.HudClickThrough)

    mx := 0, my := 0, haveCursor := false
    if (dodgeEnabled) {
        if (IsObject(cursorPos)) {
            mx := cursorPos.x, my := cursorPos.y, haveCursor := true
        } else {
            pt := Buffer(8, 0)
            if DllCall("GetCursorPos", "Ptr", pt, "Int")
                mx := NumGet(pt, 0, "Int"), my := NumGet(pt, 4, "Int"), haveCursor := true
        }
    }

    primChanged := false
    if (dodgeEnabled && haveCursor && IsGuiValid(state.MicGui) && !IsHudSuppressed(cfg) && !state.isDraggingHud) {
        bounds := GetHudStackBounds(cfg, state)
        inside := (mx >= bounds.left && mx <= bounds.right && my >= bounds.top && my <= bounds.bottom)
        wantDodged := inside && !altHeld
        if (wantDodged != state.isAutoDodged) {
            state.isAutoDodged := wantDodged
            baseLvl := state.HasOwnProp("_breathStepAlpha") ? state._breathStepAlpha : state.baseAlpha
            state.currentAlpha := wantDodged ? Min(baseLvl, UIConstants.DODGE_ALPHA) : baseLvl
            for g in GetHudGuiList(state, false)
                Gdip.SetLayeredAlpha(g.Hwnd, state.currentAlpha)
            primChanged := true
        }
    }

    secChanged := false
    if (dodgeEnabled && haveCursor && state.HasOwnProp("SecondaryMicGui") && IsGuiValid(state.SecondaryMicGui) && !IsSecondaryHudSuppressed(cfg) && !state.isDraggingSecondaryHud) {
        secPos := ComputeSecondaryMicLayout(cfg, state)
        secInside := (mx >= secPos.x && mx <= (secPos.x + secPos.w) && my >= secPos.y && my <= (secPos.y + secPos.h))
        wantSecDodged := secInside && !altHeld
        if (wantSecDodged != state.secondaryIsAutoDodged) {
            state.secondaryIsAutoDodged := wantSecDodged
            baseLvl := state.HasOwnProp("_breathStepAlpha") ? state._breathStepAlpha : state.baseAlpha
            state.secondaryCurrentAlpha := wantSecDodged ? Min(baseLvl, UIConstants.DODGE_ALPHA) : baseLvl
            Gdip.SetLayeredAlpha(state.SecondaryMicGui.Hwnd, state.secondaryCurrentAlpha)
            secChanged := true
        }
    }

    if (primChanged || secChanged || clickThroughEnabled)
        ApplyHudClickThroughStyle(cfg, state)
}

ToggleMagneticSnap(cfg, state := "", *) {
    ToggleBoolSetting(cfg, state, "EnableMagneticSnap")
}

ToggleHudClickThrough(cfg, state := "", *) {
    ToggleBoolSetting(cfg, state, "HudClickThrough")
    if (IsObject(state)) {
        ApplyHudClickThroughStyle(cfg, state)
        UpdateAutoDodgeTimer(cfg, state)
        if (state.HasOwnProp("refreshHudFn") && state.refreshHudFn)
            try state.refreshHudFn.Call()
    }
    if (IsObject(cfg) && cfg.HasOwnProp("HudClickThrough") && cfg.HudClickThrough && IsSet(ShowCaptureSafeMicroToast) && (!IsSet(g_IsTestMode) || !g_IsTestMode)) {
        hwnd := (IsObject(state) && state.HasOwnProp("MicGui") && IsObject(state.MicGui)) ? state.MicGui.Hwnd : 0
        ShowCaptureSafeMicroToast("Click-Through Active — Hold Alt / Unlock via Tray", 4000, hwnd)
    }
}

ToggleHudAutoDodge(cfg, state := "", *) {
    ToggleBoolSetting(cfg, state, "HudAutoDodge")
    if (IsObject(state)) {
        if (!cfg.HudAutoDodge && state.isAutoDodged) {
            state.isAutoDodged := false
            state.currentAlpha := state.baseAlpha
        }
        UpdateAutoDodgeTimer(cfg, state)
        ApplyHudClickThroughStyle(cfg, state)
        if (state.HasOwnProp("refreshHudFn") && state.refreshHudFn)
            try state.refreshHudFn.Call()
    }
}

; --- HUD CREATION, LAYOUT & STYLING ---
ApplyWindowCaptureAffinity(hwnd, exclude := "") {
    if (!hwnd)
        return false
    useExclude := (exclude = "") ? (IsSet(CaptureSafety) ? CaptureSafety.IsGlobalExcludeEnabled() : true) : !!exclude
    if (IsSet(ProtectWindowFromCapture))
        return ProtectWindowFromCapture(hwnd, useExclude)
    try return !!DllCall("user32\SetWindowDisplayAffinity", "Ptr", hwnd, "UInt", useExclude ? 0x00000011 : 0x00000000, "Int")
    catch
        return false
}

ApplyHudCaptureExclusion(cfg, state) {
    if (!IsObject(state))
        return
    exclPrim := (IsObject(cfg) && cfg.HasOwnProp("ExcludeFromCapture")) ? !!cfg.ExcludeFromCapture : true
    if (IsSet(CaptureSafety)) {
        CaptureSafety.SyncGlobalCaptureExclusion(exclPrim, state, cfg)
        return
    }
    exclSec := (IsObject(cfg) && cfg.HasOwnProp("ExcludeSecondaryFromCapture")) ? !!cfg.ExcludeSecondaryFromCapture : true
    for _, g in GetHudGuiList(state, false)
        ApplyWindowCaptureAffinity(g.Hwnd, exclPrim)
    if (state.HasOwnProp("SecondaryMicGui") && IsGuiValid(state.SecondaryMicGui))
        ApplyWindowCaptureAffinity(state.SecondaryMicGui.Hwnd, exclSec)
}

InitHUD(cfg, state, showWindows := true) {
    Gdip.Startup()
    state.ComputeDimensions(cfg)

    ; Create 7 Primary GDI+ WS_EX_LAYERED (+E0x80000) + WS_EX_NOACTIVATE (+E0x08000000) HUD windows + 1 Independent Secondary Mic Pill
    for _, guiKey in _GetHudGuiPropNames(true)
        state.%guiKey% := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x80000 +E0x08000000 -DPIScale")
    ApplyHudCaptureExclusion(cfg, state)

    RenderAllHudPills(cfg, state)

    if (showWindows) {
        UpdateHudVisibility(cfg, state)
        if (IsAnyMicHudVisible(cfg) && state.isMuted)
            SetTimer state.breathTimerFn, (cfg.AggressivePulse ? UIConstants.PULSE_INTERVAL_AGGRESSIVE : UIConstants.PULSE_INTERVAL_NORMAL)
    }
    ApplyHudClickThroughStyle(cfg, state)
    UpdateAutoDodgeTimer(cfg, state)
    UpdateMutedVoiceMonitorTimer(cfg, state)
    StartPrimaryZOrderWatchdog(cfg, state)

    OnMessage(0x0003, WM_HUD_MOVE.Bind(state))
    OnMessage(0x0201, WM_LBUTTONDOWN.Bind(cfg, state))
    OnMessage(0x0203, WM_LBUTTONDBLCLK.Bind(state))
    OnMessage(0x0205, WM_RBUTTONUP.Bind(state))
    OnMessage(0x02E0, WM_DPICHANGED.Bind(state))
    OnMessage(0x007E, WM_DISPLAYCHANGE.Bind(cfg, state))
}

ComputeHudLayout(state, anchorX, anchorY, cfg := "") {
    if (!IsObject(cfg) && state.HasProp("hudCfg") && IsObject(state.hudCfg))
        cfg := state.hudCfg
    tiers := GetHudTierFlags(cfg)
    recH := state.HasProp("recHeight") ? state.recHeight : 34
    gap := state.HasProp("hudGap") ? state.hudGap : 6
    r3H := state.HasProp("row3Height") ? state.row3Height : 30
    r4H := state.HasProp("row4Height") ? state.row4Height : 26
    recW := state.HasProp("recW") ? state.recW : 40
    chatW := state.HasProp("chatW") ? state.chatW : 34
    stuW := state.HasProp("studioW") ? state.studioW : 28
    scnW := state.HasProp("sceneW") ? state.sceneW : 46
    strmW := state.HasProp("streamW") ? state.streamW : 40
    vcW := state.HasProp("vcamW") ? state.vcamW : 34
    zoomH := state.HasOwnProp("zoomRowHeight") ? state.zoomRowHeight : 30
    recH := state.HasOwnProp("recHeight") ? state.recHeight : 34
    gap := state.HasOwnProp("hudGap") ? state.hudGap : 6
    r3H := state.HasOwnProp("row3Height") ? state.row3Height : 30
    r4H := state.HasOwnProp("row4Height") ? state.row4Height : 26
    chatW := state.HasOwnProp("chatW") ? state.chatW : 70
    zRecW := state.HasOwnProp("zoomRecW") ? state.zoomRecW : 92
    recW := state.HasOwnProp("recW") ? state.recW : 40
    vcW := state.HasOwnProp("vcamW") ? state.vcamW : 34
    stuW := state.HasOwnProp("studioW") ? state.studioW : 28
    frzW := state.HasOwnProp("freezeW") ? state.freezeW : 0
    scnW := state.HasOwnProp("sceneW") ? state.sceneW : 46
    r3Gap := (state.HasOwnProp("row3Gap") && state.row3Gap > 0) ? state.row3Gap : gap
    r3SubGap := (state.HasOwnProp("row3SubGap") && state.row3SubGap > 0) ? state.row3SubGap : Max(UIConstants.MIN_HUD_GAP, Round(4 * (IsObject(cfg) && cfg.HasOwnProp("IndicatorScale") ? cfg.IndicatorScale : 1.0)))
    hasUpper := (stuW > 0 || frzW > 0)
    hasLower := (scnW > 0)
    isTwoRow := (state.HasOwnProp("row3TwoRow") && state.row3TwoRow && hasUpper && hasLower)
    strmW := state.HasOwnProp("streamW") ? state.streamW : 40
    brW := state.HasOwnProp("bitrateW") ? state.bitrateW : Max(8, state.baseWidth - gap - strmW)

    ; Gapless 5-layer stacking bottom->top: L1 Mic -> L2 Zoom -> L3 OBS Rec+VCam -> L4 Studio+Freeze+Scene (1-row Text / 2-row Icon-Only) -> L5 Stream+Bitrate
    cursorY := anchorY
    zoomY := cursorY - zoomH - gap
    if (tiers.HasOwnProp("rowZoom") && tiers.rowZoom)
        cursorY := zoomY
    recY := cursorY - recH - gap
    if (tiers.row2)
        cursorY := recY
    row3LowerY := cursorY - r3H - gap
    row3UpperY := isTwoRow ? (row3LowerY - r3H - r3SubGap) : row3LowerY
    if (tiers.row3)
        cursorY := row3UpperY
    row4Y := cursorY - r4H - gap

    chatX := anchorX
    zRecX := (chatW > 0) ? (anchorX + chatW + gap) : anchorX

    state._row3ActualOffsetX := 0
    if (isTwoRow) {
        if (stuW > 0 && frzW > 0) {
            studioX := anchorX
            freezeX := anchorX + stuW + r3Gap
        } else if (stuW > 0) {
            studioX := anchorX + Round((state.baseWidth - stuW) / 2.0)
            freezeX := anchorX
        } else {
            studioX := anchorX
            freezeX := anchorX + Round((state.baseWidth - frzW) / 2.0)
        }
        sceneX := anchorX
        studioY := row3UpperY
        freezeY := row3UpperY
        sceneY := row3LowerY
    } else {
        studioX := anchorX
        freezeX := (stuW > 0) ? (studioX + stuW + r3Gap) : anchorX
        sceneX := (frzW > 0) ? (freezeX + frzW + r3Gap) : ((stuW > 0) ? (studioX + stuW + r3Gap) : anchorX)
        studioY := row3LowerY
        freezeY := row3LowerY
        sceneY := row3LowerY
    }

    return {
        micX: anchorX,
        micY: anchorY,
        micW: state.baseWidth,
        micH: state.baseHeight,
        chatX: chatX,
        chatY: zoomY,
        chatW: chatW,
        chatH: zoomH,
        zoomRecX: zRecX,
        zoomRecY: zoomY,
        zoomRecW: zRecW,
        zoomRecH: zoomH,
        recX: anchorX,
        recY: recY,
        recW: recW,
        recH: recH,
        vcamX: anchorX + recW + gap,
        vcamY: recY,
        vcamW: vcW,
        vcamH: recH,
        studioX: studioX,
        studioY: studioY,
        studioW: stuW,
        studioH: r3H,
        freezeX: freezeX,
        freezeY: freezeY,
        freezeW: frzW,
        freezeH: r3H,
        sceneX: sceneX,
        sceneY: sceneY,
        sceneW: scnW,
        sceneH: r3H,
        row3TwoRow: isTwoRow,
        streamX: anchorX,
        streamY: row4Y,
        streamW: strmW,
        streamH: r4H,
        bitrateX: anchorX + strmW + gap,
        bitrateY: row4Y,
        bitrateW: brW,
        bitrateH: r4H
    }
}

UpdateHudLayout(state, anchorX := "", anchorY := "", skipHwnd := 0) {
    gPad := (IsObject(state) && state.HasOwnProp("micGlowPad")) ? Max(0, Integer(state.micGlowPad)) : 0
    if (anchorX = "" || anchorY = "") {
        if (IsObject(state.MicGui) && DllCall("IsWindowVisible", "Ptr", state.MicGui.Hwnd)) {
            try {
                WinGetPos(&anchorX, &anchorY,,, state.MicGui.Hwnd)
                anchorX += gPad
                anchorY += gPad
            }
        }
        if (anchorX = "" || anchorY = "")
            anchorX := state.savedX, anchorY := state.savedY
    }
    state.savedX := anchorX, state.savedY := anchorY
    pos := ComputeHudLayout(state, anchorX, anchorY)
    if (IsObject(state.MicGui) && state.MicGui.Hwnd != skipHwnd)
        state.MicGui.Move(pos.micX - gPad, pos.micY - gPad, pos.micW + (2 * gPad), pos.micH + (2 * gPad))
    if (IsObject(state.ChatGui) && state.ChatGui.Hwnd != skipHwnd && pos.chatW > 0)
        state.ChatGui.Move(pos.chatX, pos.chatY, pos.chatW, pos.chatH)
    if (state.HasOwnProp("ZoomRecGui") && IsObject(state.ZoomRecGui) && state.ZoomRecGui.Hwnd != skipHwnd && pos.zoomRecW > 0)
        state.ZoomRecGui.Move(pos.zoomRecX, pos.zoomRecY, pos.zoomRecW, pos.zoomRecH)
    if (IsObject(state.RecGui) && state.RecGui.Hwnd != skipHwnd)
        state.RecGui.Move(pos.recX, pos.recY, pos.recW, pos.recH)
    if (IsObject(state.VCamGui) && state.VCamGui.Hwnd != skipHwnd)
        state.VCamGui.Move(pos.vcamX, pos.vcamY, pos.vcamW, pos.vcamH)
    if (IsObject(state.StudioGui) && state.StudioGui.Hwnd != skipHwnd && pos.studioW > 0)
        state.StudioGui.Move(pos.studioX, pos.studioY, pos.studioW, pos.studioH)
    if (state.HasOwnProp("FreezeGui") && IsObject(state.FreezeGui) && state.FreezeGui.Hwnd != skipHwnd && pos.freezeW > 0)
        state.FreezeGui.Move(pos.freezeX, pos.freezeY, pos.freezeW, pos.freezeH)
    if (IsObject(state.SceneGui) && state.SceneGui.Hwnd != skipHwnd && pos.sceneW > 0)
        state.SceneGui.Move(pos.sceneX, pos.sceneY, pos.sceneW, pos.sceneH)
    if (IsObject(state.StreamGui) && state.StreamGui.Hwnd != skipHwnd)
        state.StreamGui.Move(pos.streamX, pos.streamY, pos.streamW, pos.streamH)
    if (state.HasOwnProp("BitrateGui") && IsObject(state.BitrateGui) && state.BitrateGui.Hwnd != skipHwnd)
        state.BitrateGui.Move(pos.bitrateX, pos.bitrateY, pos.bitrateW, pos.bitrateH)
}

_SyncSecondaryHudVisibility(cfg, state) {
    if (!IsObject(state) || !state.HasOwnProp("SecondaryMicGui") || !IsGuiValid(state.SecondaryMicGui))
        return
    if (IsSecondaryHudSuppressed(cfg)) {
        try state.SecondaryMicGui.Hide()
        return
    }
    state.secondaryCurrentAlpha := (state.HasOwnProp("secondaryIsAutoDodged") && state.secondaryIsAutoDodged)
        ? Min(state.baseAlpha, UIConstants.DODGE_ALPHA)
        : state.baseAlpha
    secPos := ComputeSecondaryMicLayout(cfg, state)
    ApplySecondaryMicAppearance(cfg, state)
    sPad := state.HasOwnProp("secondaryMicGlowPad") ? Max(0, Integer(state.secondaryMicGlowPad)) : 0
    state.SecondaryMicGui.Show(Format("NoActivate x{} y{} w{} h{}", secPos.x - sPad, secPos.y - sPad, secPos.w + (2 * sPad), secPos.h + (2 * sPad)))
}

UpdateHudVisibility(cfg, state) {
    state.animSeq += 1
    if (IsHudSuppressed(cfg) || ShouldHideForMutedOrAlertMode(cfg, state)) {
        CloseStreamDetailsPopover(state)
        if (state.HasOwnProp("sceneMarqueeTimerFn") && state.sceneMarqueeTimerFn)
            SetTimer(state.sceneMarqueeTimerFn, 0)
        for g in GetHudGuiList(state, false) {
            if (IsObject(state.MicGui) || true)
                try g.Hide()
        }
        _SyncSecondaryHudVisibility(cfg, state)
        ApplyHudClickThroughStyle(cfg, state)
        UpdateVoiceMeterTimer(cfg, state)
        UpdateAutoDodgeTimer(cfg, state)
        UpdateMutedVoiceMonitorTimer(cfg, state)
        return
    }

    state.currentAlpha := (state.HasOwnProp("isAutoDodged") && state.isAutoDodged) ? Min(state.baseAlpha, UIConstants.DODGE_ALPHA) : state.baseAlpha
    pos := ComputeHudLayout(state, state.savedX, state.savedY)
    tallyDotMode := IsCornerTallyDotActive(cfg, state)
    if IsObject(state.MicGui) {
        ApplyMicAppearance(cfg, state)
        if (tallyDotMode) {
            dotSz := Max(16, Round(20 * cfg.IndicatorScale))
            state.MicGui.Show(Format("NoActivate x{} y{} w{} h{}", pos.micX, pos.micY, dotSz, dotSz))
        } else {
            gPad := state.HasOwnProp("micGlowPad") ? Max(0, Integer(state.micGlowPad)) : 0
            state.MicGui.Show(Format("NoActivate x{} y{} w{} h{}", pos.micX - gPad, pos.micY - gPad, pos.micW + (2 * gPad), pos.micH + (2 * gPad)))
        }
    }
    _SyncSecondaryHudVisibility(cfg, state)
    UpdateVoiceMeterTimer(cfg, state)

    tiers := GetHudTierFlags(cfg)
    if (tiers.HasOwnProp("rowZoom") && tiers.rowZoom && !tallyDotMode) {
        if (pos.chatW > 0 && IsObject(state.ChatGui)) {
            ApplyChatAppearance(cfg, state)
            state.ChatGui.Show(Format("NoActivate x{} y{} w{} h{}", pos.chatX, pos.chatY, pos.chatW, pos.chatH))
        } else if (IsObject(state.ChatGui)) {
            state.ChatGui.Hide()
        }
        if (pos.zoomRecW > 0 && state.HasOwnProp("ZoomRecGui") && IsObject(state.ZoomRecGui)) {
            ApplyZoomRecAppearance(cfg, state)
            state.ZoomRecGui.Show(Format("NoActivate x{} y{} w{} h{}", pos.zoomRecX, pos.zoomRecY, pos.zoomRecW, pos.zoomRecH))
        } else if (state.HasOwnProp("ZoomRecGui") && IsObject(state.ZoomRecGui)) {
            state.ZoomRecGui.Hide()
        }
    } else {
        if (IsObject(state.ChatGui))
            state.ChatGui.Hide()
        if (state.HasOwnProp("ZoomRecGui") && IsObject(state.ZoomRecGui))
            state.ZoomRecGui.Hide()
    }

    if (tiers.row2 && !tallyDotMode) {
        ApplyRecAppearance(cfg, state)
        state.RecGui.Show(Format("NoActivate x{} y{} w{} h{}", pos.recX, pos.recY, pos.recW, pos.recH))
        ApplyVCamAppearance(cfg, state)
        if IsObject(state.VCamGui)
            state.VCamGui.Show(Format("NoActivate x{} y{} w{} h{}", pos.vcamX, pos.vcamY, pos.vcamW, pos.vcamH))
    } else {
        state.RecGui.Hide()
        if IsObject(state.VCamGui)
            state.VCamGui.Hide()
    }

    if (tiers.row3 && !tallyDotMode) {
        if (tiers.showStudioScene && pos.studioW > 0 && IsObject(state.StudioGui)) {
            ApplyStudioAppearance(cfg, state)
            state.StudioGui.Show(Format("NoActivate x{} y{} w{} h{}", pos.studioX, pos.studioY, pos.studioW, pos.studioH))
        } else if (IsObject(state.StudioGui)) {
            state.StudioGui.Hide()
        }
        if (tiers.showFreeze && pos.freezeW > 0 && state.HasOwnProp("FreezeGui") && IsObject(state.FreezeGui)) {
            ApplyFreezeAppearance(cfg, state)
            state.FreezeGui.Show(Format("NoActivate x{} y{} w{} h{}", pos.freezeX, pos.freezeY, pos.freezeW, pos.freezeH))
        } else if (state.HasOwnProp("FreezeGui") && IsObject(state.FreezeGui)) {
            state.FreezeGui.Hide()
        }
        if (tiers.showStudioScene && pos.sceneW > 0 && IsObject(state.SceneGui)) {
            ApplySceneAppearance(cfg, state)
            state.SceneGui.Show(Format("NoActivate x{} y{} w{} h{}", pos.sceneX, pos.sceneY, pos.sceneW, pos.sceneH))
        } else {
            if (state.HasOwnProp("sceneMarqueeTimerFn") && state.sceneMarqueeTimerFn)
                SetTimer(state.sceneMarqueeTimerFn, 0)
            if (IsObject(state.SceneGui))
                state.SceneGui.Hide()
        }
    } else {
        if (state.HasOwnProp("sceneMarqueeTimerFn") && state.sceneMarqueeTimerFn)
            SetTimer(state.sceneMarqueeTimerFn, 0)
        if (IsObject(state.StudioGui))
            state.StudioGui.Hide()
        if (state.HasOwnProp("FreezeGui") && IsObject(state.FreezeGui))
            state.FreezeGui.Hide()
        if (IsObject(state.SceneGui))
            state.SceneGui.Hide()
    }

    if (tiers.row4 && !tallyDotMode) {
        ApplyStreamAppearance(cfg, state)
        if IsObject(state.StreamGui)
            state.StreamGui.Show(Format("NoActivate x{} y{} w{} h{}", pos.streamX, pos.streamY, pos.streamW, pos.streamH))
        ApplyBitrateAppearance(cfg, state)
        if (state.HasOwnProp("BitrateGui") && IsObject(state.BitrateGui))
            state.BitrateGui.Show(Format("NoActivate x{} y{} w{} h{}", pos.bitrateX, pos.bitrateY, pos.bitrateW, pos.bitrateH))
    } else {
        if IsObject(state.StreamGui)
            state.StreamGui.Hide()
        if (state.HasOwnProp("BitrateGui") && IsObject(state.BitrateGui))
            state.BitrateGui.Hide()
        CloseStreamDetailsPopover(state)
    }
    ApplyHudClickThroughStyle(cfg, state)
    UpdateAutoDodgeTimer(cfg, state)
    UpdateMutedVoiceMonitorTimer(cfg, state)
}

; --- HUD ANIMATIONS ---
_StepMuteAnimation(state) {
    if (!IsObject(state) || !state.HasOwnProp("_muteAnimCfg") || !IsObject(state._muteAnimCfg)) {
        if (IsObject(state) && state.HasOwnProp("_muteAnimTimerFn") && IsObject(state._muteAnimTimerFn))
            try SetTimer(state._muteAnimTimerFn, 0)
        return
    }
    cfg := state._muteAnimCfg
    mySeq := state.HasOwnProp("_muteAnimSeq") ? state._muteAnimSeq : -1
    if (state.animSeq != mySeq || state.isDraggingHud || (state.HasOwnProp("isDraggingSecondaryHud") && state.isDraggingSecondaryHud) || !IsAnyMicHudVisible(cfg)) {
        if (state.HasOwnProp("_muteAnimTimerFn") && IsObject(state._muteAnimTimerFn))
            try SetTimer(state._muteAnimTimerFn, 0)
        return
    }

    hasPrimGui := state.HasOwnProp("MicGui") && IsGuiValid(state.MicGui)
    hasSecGui := state.HasOwnProp("SecondaryMicGui") && IsGuiValid(state.SecondaryMicGui)
    primVis := hasPrimGui && !IsHudSuppressed(cfg)
    secVis := hasSecGui && !IsSecondaryHudSuppressed(cfg)
    if (!primVis && !secVis) {
        if (state.HasOwnProp("_muteAnimTimerFn") && IsObject(state._muteAnimTimerFn))
            try SetTimer(state._muteAnimTimerFn, 0)
        return
    }

    dur := Max(1, state.HasOwnProp("_muteAnimDurationMs") ? Integer(state._muteAnimDurationMs) : 120)
    elapsed := Max(0, A_TickCount - state._muteAnimStartTick)
    t := Min(1.0, Float(elapsed) / Float(dur))

    targetPrimAlpha := (state.HasOwnProp("isAutoDodged") && state.isAutoDodged) ? Min(state.baseAlpha, UIConstants.DODGE_ALPHA) : state.baseAlpha
    targetSecAlpha := (state.HasOwnProp("secondaryIsAutoDodged") && state.secondaryIsAutoDodged) ? Min(state.baseAlpha, UIConstants.DODGE_ALPHA) : state.baseAlpha

    if (t >= 1.0) {
        if (state.HasOwnProp("_muteAnimTimerFn") && IsObject(state._muteAnimTimerFn))
            try SetTimer(state._muteAnimTimerFn, 0)
        state._breathStepAlpha := state.baseAlpha
        state.currentAlpha := targetPrimAlpha
        state.secondaryCurrentAlpha := targetSecAlpha
        if (primVis)
            ApplyMicAppearance(cfg, state, state.savedX, state.savedY, state.baseWidth, state.baseHeight, state.currentAlpha)
        if (secVis) {
            secPos := ComputeSecondaryMicLayout(cfg, state)
            ApplySecondaryMicAppearance(cfg, state, secPos.x, secPos.y, state.baseWidth, state.baseHeight, state.secondaryCurrentAlpha)
        }
        if (state.isMuted && IsAnyMicHudVisible(cfg) && (!state.HasOwnProp("activeHost") || state.obsConnected)) {
            state.breathDir := cfg.AggressivePulse ? -UIConstants.PULSE_STEP_AGGRESSIVE : -UIConstants.PULSE_STEP_NORMAL
            SetTimer state.breathTimerFn, (cfg.AggressivePulse ? UIConstants.PULSE_INTERVAL_AGGRESSIVE : UIConstants.PULSE_INTERVAL_NORMAL)
        } else if (state.HasOwnProp("breathTimerFn") && IsObject(state.breathTimerFn)) {
            SetTimer state.breathTimerFn, 0
        }
        return
    }

    scaleFrac := (1.0 - t) * (1.0 - t)
    widthInc := (cfg.ShowText ? UIConstants.POP_WIDTH_INC_TEXT : UIConstants.POP_WIDTH_INC_ICON) * cfg.IndicatorScale
    heightInc := UIConstants.POP_HEIGHT_INC * cfg.IndicatorScale
    popWidth := Round(state.baseWidth + (widthInc * 2.0 * scaleFrac))
    popHeight := Round(state.baseHeight + (heightInc * 2.0 * scaleFrac))
    offsetX := Round((popWidth - state.baseWidth) / 2)
    offsetY := Round((popHeight - state.baseHeight) / 2)

    state._breathStepAlpha := state.baseAlpha
    state.currentAlpha := targetPrimAlpha
    state.secondaryCurrentAlpha := targetSecAlpha

    if (primVis)
        ApplyMicAppearance(cfg, state, state.savedX - offsetX, state.savedY - offsetY, popWidth, popHeight, targetPrimAlpha, state.isMuted)
    if (secVis) {
        secPos := ComputeSecondaryMicLayout(cfg, state)
        ApplySecondaryMicAppearance(cfg, state, secPos.x - offsetX, secPos.y - offsetY, popWidth, popHeight, targetSecAlpha, state.isMuted)
    }
}

PlayMuteAnimation(cfg, state) {
    if (!IsObject(state))
        return
    hasPrimGui := state.HasOwnProp("MicGui") && IsGuiValid(state.MicGui)
    hasSecGui := state.HasOwnProp("SecondaryMicGui") && IsGuiValid(state.SecondaryMicGui)
    if (!hasPrimGui && !hasSecGui)
        return

    primVis := hasPrimGui && !IsHudSuppressed(cfg)
    secVis := hasSecGui && !IsSecondaryHudSuppressed(cfg)
    if (!primVis && !secVis) {
        if (state.HasOwnProp("_muteAnimTimerFn") && IsObject(state._muteAnimTimerFn))
            try SetTimer(state._muteAnimTimerFn, 0)
        if (state.HasOwnProp("breathTimerFn") && state.breathTimerFn)
            SetTimer state.breathTimerFn, 0
        state._breathStepAlpha := state.baseAlpha
        state.currentAlpha := (state.HasOwnProp("isAutoDodged") && state.isAutoDodged) ? Min(state.baseAlpha, UIConstants.DODGE_ALPHA) : state.baseAlpha
        state.secondaryCurrentAlpha := (state.HasOwnProp("secondaryIsAutoDodged") && state.secondaryIsAutoDodged) ? Min(state.baseAlpha, UIConstants.DODGE_ALPHA) : state.baseAlpha
        if (hasPrimGui)
            ApplyMicAppearance(cfg, state)
        if (hasSecGui)
            ApplySecondaryMicAppearance(cfg, state)
        return
    }

    state.animSeq += 1
    if (state.HasOwnProp("breathTimerFn") && state.breathTimerFn)
        SetTimer state.breathTimerFn, 0

    state._muteAnimSeq := state.animSeq
    state._muteAnimStartTick := A_TickCount
    state._muteAnimDurationMs := 120
    state._muteAnimCfg := cfg
    if (!state.HasOwnProp("_muteAnimTimerFn") || !IsObject(state._muteAnimTimerFn))
        state._muteAnimTimerFn := _StepMuteAnimation.Bind(state)

    _StepMuteAnimation(state)
    if (state.animSeq == state._muteAnimSeq && !state.isDraggingHud && !(state.HasOwnProp("isDraggingSecondaryHud") && state.isDraggingSecondaryHud) && IsAnyMicHudVisible(cfg)) {
        if ((A_TickCount - state._muteAnimStartTick) < state._muteAnimDurationMs)
            SetTimer(state._muteAnimTimerFn, 16)
    }
}

BreathingAnimation(cfg, state) {
    if (!IsAnyMicHudVisible(cfg)) {
        if (IsObject(state) && state.HasOwnProp("breathTimerFn") && state.breathTimerFn)
            SetTimer state.breathTimerFn, 0
        return
    }
    primOk := IsGuiValid(state.MicGui) && !IsHudSuppressed(cfg) && !state.isDraggingHud
    secOk := state.HasOwnProp("SecondaryMicGui") && IsGuiValid(state.SecondaryMicGui) && !IsSecondaryHudSuppressed(cfg) && (!state.HasOwnProp("isDraggingSecondaryHud") || !state.isDraggingSecondaryHud)
    if (!primOk && !secOk)
        return

    minRatio := cfg.AggressivePulse ? UIConstants.PULSE_MIN_RATIO_AGGRESSIVE : UIConstants.PULSE_MIN_RATIO_NORMAL
    lowerBound := Round(state.baseAlpha * minRatio)
    stepAmount := cfg.AggressivePulse ? UIConstants.PULSE_STEP_AGGRESSIVE : UIConstants.PULSE_STEP_NORMAL

    stepAlpha := state.HasOwnProp("_breathStepAlpha") ? state._breathStepAlpha : state.currentAlpha
    stepAlpha += state.breathDir
    if (stepAlpha <= lowerBound) {
        stepAlpha := lowerBound
        state.breathDir := stepAmount
    } else if (stepAlpha >= state.baseAlpha) {
        stepAlpha := state.baseAlpha
        state.breathDir := -stepAmount
    }
    state._breathStepAlpha := stepAlpha
    state.currentAlpha := (state.HasOwnProp("isAutoDodged") && state.isAutoDodged) ? Min(stepAlpha, UIConstants.DODGE_ALPHA) : stepAlpha
    state.secondaryCurrentAlpha := (state.HasOwnProp("secondaryIsAutoDodged") && state.secondaryIsAutoDodged) ? Min(stepAlpha, UIConstants.DODGE_ALPHA) : stepAlpha

    if (primOk) {
        if (!Gdip.SetLayeredAlpha(state.MicGui.Hwnd, state.currentAlpha))
            ApplyMicAppearance(cfg, state)
    }
    if (secOk) {
        if (!Gdip.SetLayeredAlpha(state.SecondaryMicGui.Hwnd, state.secondaryCurrentAlpha))
            ApplySecondaryMicAppearance(cfg, state)
    }
}

; --- HUD DRAG & DPI HANDLERS ---
IsHudHwnd(state, hwnd) {
    if (!IsObject(state) || !hwnd)
        return false
    return (IsGuiValid(state.MicGui) && hwnd == state.MicGui.Hwnd)
        || (state.HasOwnProp("SecondaryMicGui") && IsGuiValid(state.SecondaryMicGui) && hwnd == state.SecondaryMicGui.Hwnd)
        || (IsGuiValid(state.ChatGui) && hwnd == state.ChatGui.Hwnd)
        || (state.HasOwnProp("ZoomRecGui") && IsGuiValid(state.ZoomRecGui) && hwnd == state.ZoomRecGui.Hwnd)
        || (IsGuiValid(state.RecGui) && hwnd == state.RecGui.Hwnd)
        || (IsGuiValid(state.VCamGui) && hwnd == state.VCamGui.Hwnd)
        || (IsGuiValid(state.StudioGui) && hwnd == state.StudioGui.Hwnd)
        || (state.HasOwnProp("FreezeGui") && IsGuiValid(state.FreezeGui) && hwnd == state.FreezeGui.Hwnd)
        || (IsGuiValid(state.SceneGui) && hwnd == state.SceneGui.Hwnd)
        || (IsGuiValid(state.StreamGui) && hwnd == state.StreamGui.Hwnd)
        || (state.HasOwnProp("BitrateGui") && IsGuiValid(state.BitrateGui) && hwnd == state.BitrateGui.Hwnd)
}

AnchorFromHwnd(state, hwnd, X, Y) {
    tiers := (IsObject(state) && state.HasProp("hudCfg") && IsObject(state.hudCfg)) ? GetHudTierFlags(state.hudCfg) : GetHudTierFlags("")
    zoomH := state.HasOwnProp("zoomRowHeight") ? state.zoomRowHeight : 30
    stuW := state.HasOwnProp("studioW") ? state.studioW : 0
    frzW := state.HasOwnProp("freezeW") ? state.freezeW : 0
    scnW := state.HasOwnProp("sceneW") ? state.sceneW : 0
    r3Gap := (state.HasOwnProp("row3Gap") && state.row3Gap > 0) ? state.row3Gap : state.hudGap
    r3SubGap := (state.HasOwnProp("row3SubGap") && state.row3SubGap > 0) ? state.row3SubGap : 4
    isTwoRow := (state.HasOwnProp("row3TwoRow") && state.row3TwoRow && (stuW > 0 || frzW > 0) && scnW > 0)
    rzOff := (tiers.HasOwnProp("rowZoom") && tiers.rowZoom) ? (zoomH + state.hudGap) : 0
    r2Off := tiers.row2 ? (state.recHeight + state.hudGap) : 0
    r3LowerOff := tiers.row3 ? (state.row3Height + state.hudGap) : 0
    r3UpperOff := tiers.row3 ? (isTwoRow ? (state.row3Height + r3SubGap + state.row3Height + state.hudGap) : (state.row3Height + state.hudGap)) : 0
    r4Off := tiers.row4 ? (state.row4Height + state.hudGap) : 0
    if (IsObject(state.MicGui) && hwnd == state.MicGui.Hwnd) {
        gPad := state.HasOwnProp("micGlowPad") ? Max(0, Integer(state.micGlowPad)) : 0
        X := X + gPad
        Y := Y + gPad
    } else if (IsObject(state.ChatGui) && hwnd == state.ChatGui.Hwnd) {
        Y := Y + rzOff
    } else if (state.HasOwnProp("ZoomRecGui") && IsObject(state.ZoomRecGui) && hwnd == state.ZoomRecGui.Hwnd) {
        if (state.HasOwnProp("chatW") && state.chatW > 0)
            X := X - state.chatW - state.hudGap
        Y := Y + rzOff
    } else if (IsObject(state.RecGui) && hwnd == state.RecGui.Hwnd) {
        Y := Y + rzOff + r2Off
    } else if (IsObject(state.VCamGui) && hwnd == state.VCamGui.Hwnd) {
        X := X - state.recW - state.hudGap
        Y := Y + rzOff + r2Off
    } else if (IsObject(state.StudioGui) && hwnd == state.StudioGui.Hwnd) {
        if (isTwoRow && frzW <= 0 && stuW > 0)
            X := X - Round((state.baseWidth - stuW) / 2.0)
        Y := Y + rzOff + r2Off + r3UpperOff
    } else if (state.HasOwnProp("FreezeGui") && IsObject(state.FreezeGui) && hwnd == state.FreezeGui.Hwnd) {
        if (isTwoRow && stuW <= 0 && frzW > 0)
            X := X - Round((state.baseWidth - frzW) / 2.0)
        else
            X := X - (stuW > 0 ? (stuW + r3Gap) : 0)
        Y := Y + rzOff + r2Off + r3UpperOff
    } else if (IsObject(state.SceneGui) && hwnd == state.SceneGui.Hwnd) {
        if (!isTwoRow)
            X := X - (stuW > 0 ? (stuW + r3Gap) : 0) - (frzW > 0 ? (frzW + r3Gap) : 0)
        Y := Y + rzOff + r2Off + r3LowerOff
    } else if (IsObject(state.StreamGui) && hwnd == state.StreamGui.Hwnd) {
        Y := Y + rzOff + r2Off + r3UpperOff + r4Off
    } else if (state.HasOwnProp("BitrateGui") && IsObject(state.BitrateGui) && hwnd == state.BitrateGui.Hwnd) {
        X := X - state.streamW - state.hudGap
        Y := Y + rzOff + r2Off + r3UpperOff + r4Off
    }
    return {x: X, y: Y}
}

DragSyncTick(state) {
    if (!state.isDraggingHud || !state.activeDragHwnd)
        return
    try {
        WinGetPos(&curX, &curY,,, "ahk_id " state.activeDragHwnd)
        anchor := AnchorFromHwnd(state, state.activeDragHwnd, curX, curY)
        UpdateHudLayout(state, anchor.x, anchor.y, state.activeDragHwnd)
    }
}

WM_HUD_MOVE(state, wParam, lParam, msg, hwnd) {
    if (state.isDraggingHud && hwnd == state.activeDragHwnd)
        DragSyncTick(state)
}

SwitchObsScene(cfg, state, sceneName, *) {
    if (sceneName = "")
        return false
    if (cfg.EnableWS && state.obsConnected && IsObject(state.obsWs)) {
        esc := EscapeJsonStr(sceneName)
        return SendObsRequest(state.obsWs, "SetCurrentProgramScene", "ClickSetScene", '{"sceneName":"' esc '"}')
    }
    SyncSceneState(cfg, state, sceneName)
    return true
}

BuildSceneSwitcherMenu(cfg, state, onSelectFn := "") {
    if (cfg.EnableWS && state.obsConnected && IsObject(state.obsWs))
        SendObsRequest(state.obsWs, "GetSceneList", "InitSceneList")
    Theme.ApplyMenuTheme()
    sceneMenu := Menu()
    scenes := []
    if (state.HasOwnProp("sceneList") && IsObject(state.sceneList) && state.sceneList.Length > 0) {
        for sc in state.sceneList
            scenes.Push(sc)
    } else if (state.currentSceneName != "") {
        scenes.Push(state.currentSceneName)
    }
    handler := IsObject(onSelectFn) ? onSelectFn : SwitchObsScene
    for sc in scenes {
        disp := StrReplace(sc, "&", "&&")
        sceneMenu.Add(disp, handler.Bind(cfg, state, sc))
        if (sc = state.currentSceneName)
            sceneMenu.Check(disp)
    }
    return { menu: sceneMenu, scenes: scenes }
}

SelectObsSceneFromPopup(cfg, state, sceneName, *) {
    if (sceneName = "")
        return false
    if (IsSet(ExecuteHostSwitchScene) && IsObject(state) && state.HasOwnProp("obsConnected") && state.obsConnected) {
        if (ExecuteHostSwitchScene(cfg, state, sceneName))
            return true
    }
    return SwitchObsScene(cfg, state, sceneName)
}

ShowSceneSwitcherPopup(cfg, state, showNow := true) {
    built := BuildSceneSwitcherMenu(cfg, state, SelectObsSceneFromPopup)
    if (IsObject(state))
        state._activeScenePopupMenu := built.menu
    if (showNow && (!IsSet(g_IsTestMode) || !g_IsTestMode))
        built.menu.Show()
    return built.scenes
}

RecordVersionMismatchPromptOnce(state, peerId, peerVer, localVer := "") {
    if (!IsObject(state))
        return false
    loc := (localVer != "") ? localVer : (IsSet(UIConstants) ? UIConstants.APP_VERSION : "")
    nPeer := IsSet(NormalizeSemVer) ? NormalizeSemVer(peerVer) : Trim(String(peerVer))
    nLoc := IsSet(NormalizeSemVer) ? NormalizeSemVer(loc) : Trim(String(loc))
    if (nPeer = "" || nLoc = "" || nPeer = nLoc)
        return false
    if (!state.HasOwnProp("_seenVersionMismatchKeys") || !(state._seenVersionMismatchKeys is Map))
        state._seenVersionMismatchKeys := Map()
    k := Trim(String(peerId)) "|" nPeer "|" nLoc
    if (state._seenVersionMismatchKeys.Has(k))
        return false
    state._seenVersionMismatchKeys[k] := true
    return true
}

HidePrimaryVersionMismatchBanner(state := "", *) {
    if (!IsObject(state))
        return
    if (state.HasOwnProp("_activeVersionMismatchGui") && IsObject(state._activeVersionMismatchGui)) {
        try state._activeVersionMismatchGui.Destroy()
        state._activeVersionMismatchGui := ""
    }
}

ShowPrimaryVersionMismatchBanner(cfg, state, peerId, peerName, peerVer) {
    if (!IsObject(state))
        return false
    if (!RecordVersionMismatchPromptOnce(state, peerId, peerVer))
        return false
    if (IsSet(CaptureSafety) && !CaptureSafety.AreAlertsEnabled(cfg)) {
        HidePrimaryVersionMismatchBanner(state)
        return false
    }
    if (IsSet(g_IsTestMode) && g_IsTestMode)
        return true
    HidePrimaryVersionMismatchBanner(state)
    nPeer := IsSet(NormalizeSemVer) ? NormalizeSemVer(peerVer) : Trim(String(peerVer))
    nLoc := IsSet(NormalizeSemVer) ? NormalizeSemVer(UIConstants.APP_VERSION) : UIConstants.APP_VERSION
    who := (Trim(String(peerName)) != "") ? Trim(String(peerName)) : "Remote companion"
    msgTxt := who " (v" nPeer ") differs from Primary (v" nLoc "). Update recommended for full compatibility."
    vGui := ""
    try {
        vGui := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000", "PresenterSyncVersionMismatchBanner")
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
            HidePrimaryVersionMismatchBanner(state),
            IsSet(CheckForUpdates) ? CheckForUpdates(UIConstants.APP_VERSION, "", false, "PresenterSync.exe", cfg) : false
        ))
        btnDis := vGui.Add("Button", "x+8 yp w100 h26", "Dismiss")
        btnDis.OnEvent("Click", (*) => HidePrimaryVersionMismatchBanner(state))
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
        state._activeVersionMismatchGui := vGui
        return true
    } catch {
        if (IsObject(vGui))
            try vGui.Destroy()
        return false
    }
}

EnsurePrimaryOverlaysOnCurrentDesktop(cfg, state) {
    if (!IsObject(state) || !IsSet(VirtualDesktopHelper))
        return 0
    migrated := 0
    for _, g in GetHudGuiList(state, true) {
        if (IsGuiValid(g) && VirtualDesktopHelper.EnsureWindowOnCurrentDesktop(g.Hwnd))
            migrated += 1
    }
    if (state.HasOwnProp("_freezeState") && IsObject(state._freezeState) && state._freezeState.HasOwnProp("activeGui") && IsGuiValid(state._freezeState.activeGui)) {
        if (VirtualDesktopHelper.EnsureWindowOnCurrentDesktop(state._freezeState.activeGui.Hwnd))
            migrated += 1
    }
    if (state.HasOwnProp("_deadMicBannerGui") && IsGuiValid(state._deadMicBannerGui)) {
        if (VirtualDesktopHelper.EnsureWindowOnCurrentDesktop(state._deadMicBannerGui.Hwnd))
            migrated += 1
    }
    if (state.HasOwnProp("_osMicAlertBannerGui") && IsGuiValid(state._osMicAlertBannerGui)) {
        if (VirtualDesktopHelper.EnsureWindowOnCurrentDesktop(state._osMicAlertBannerGui.Hwnd))
            migrated += 1
    }
    if (state.HasOwnProp("_recReminderBannerGui") && IsGuiValid(state._recReminderBannerGui)) {
        if (VirtualDesktopHelper.EnsureWindowOnCurrentDesktop(state._recReminderBannerGui.Hwnd))
            migrated += 1
    }
    if (state.HasOwnProp("_activeVersionMismatchGui") && IsGuiValid(state._activeVersionMismatchGui)) {
        if (VirtualDesktopHelper.EnsureWindowOnCurrentDesktop(state._activeVersionMismatchGui.Hwnd))
            migrated += 1
    }
    global g_StageNudgeGui
    if (IsSet(g_StageNudgeGui) && IsGuiValid(g_StageNudgeGui)) {
        if (VirtualDesktopHelper.EnsureWindowOnCurrentDesktop(g_StageNudgeGui.Hwnd))
            migrated += 1
    }
    if (IsSet(CaptureSafety) && IsObject(CaptureSafety._MicroToastGui) && IsGuiValid(CaptureSafety._MicroToastGui)) {
        if (VirtualDesktopHelper.EnsureWindowOnCurrentDesktop(CaptureSafety._MicroToastGui.Hwnd))
            migrated += 1
    }
    return migrated
}

PrimaryZOrderWatchdogTick(cfg, state, forceReassert := false, *) {
    if (!IsObject(state))
        return 0
    EnsurePrimaryOverlaysOnCurrentDesktop(cfg, state)
    reasserted := 0
    if (IsSet(CaptureSafety)) {
        for _, g in GetHudGuiList(state, true) {
            if (IsGuiValid(g) && CaptureSafety.EnsureTopmostNoActivate(g.Hwnd, forceReassert))
                reasserted += 1
        }
        if (state.HasOwnProp("_freezeState") && IsObject(state._freezeState) && state._freezeState.HasOwnProp("activeGui") && IsGuiValid(state._freezeState.activeGui))
            CaptureSafety.EnsureTopmostNoActivate(state._freezeState.activeGui.Hwnd, forceReassert)
        if (state.HasOwnProp("_deadMicBannerGui") && IsGuiValid(state._deadMicBannerGui))
            CaptureSafety.EnsureTopmostNoActivate(state._deadMicBannerGui.Hwnd, forceReassert)
        if (state.HasOwnProp("_osMicAlertBannerGui") && IsGuiValid(state._osMicAlertBannerGui))
            CaptureSafety.EnsureTopmostNoActivate(state._osMicAlertBannerGui.Hwnd, forceReassert)
        if (state.HasOwnProp("_recReminderBannerGui") && IsGuiValid(state._recReminderBannerGui))
            CaptureSafety.EnsureTopmostNoActivate(state._recReminderBannerGui.Hwnd, forceReassert)
        if (state.HasOwnProp("_activeVersionMismatchGui") && IsGuiValid(state._activeVersionMismatchGui))
            CaptureSafety.EnsureTopmostNoActivate(state._activeVersionMismatchGui.Hwnd, forceReassert)
        global g_StageNudgeGui
        if (IsSet(g_StageNudgeGui) && IsGuiValid(g_StageNudgeGui))
            CaptureSafety.EnsureTopmostNoActivate(g_StageNudgeGui.Hwnd, forceReassert)
    }
    return reasserted
}

StartPrimaryZOrderWatchdog(cfg, state) {
    if (!IsObject(state))
        return false
    if (!state.HasOwnProp("zOrderWatchdogTimerFn") || !IsObject(state.zOrderWatchdogTimerFn))
        state.zOrderWatchdogTimerFn := PrimaryZOrderWatchdogTick.Bind(cfg, state, false)
    if (!IsSet(g_IsTestMode) || !g_IsTestMode)
        try SetTimer(state.zOrderWatchdogTimerFn, 750)
    return true
}

; #10 1-Click Primary HUD Pill Recovery — tears down and recreates ONLY HUD pill HWNDs without dropping OBS/Bridge/Relay
RestartPrimaryHudPills(cfg, state, *) {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    Gdip.Startup()
    for _, guiKey in _GetHudGuiPropNames(true) {
        if (state.HasOwnProp(guiKey) && IsObject(state.%guiKey%)) {
            try state.%guiKey%.Destroy()
            state.%guiKey% := ""
        }
    }
    state.ComputeDimensions(cfg)
    if (IsSet(CaptureSafety)) {
        clamped := CaptureSafety.ClampRectToMonitors(state.savedX, state.savedY, state.baseWidth, state.baseHeight)
        state.savedX := clamped.x
        state.savedY := clamped.y
        cfg.savedX := clamped.x
        cfg.savedY := clamped.y
    }
    for _, guiKey in _GetHudGuiPropNames(true)
        state.%guiKey% := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x80000 +E0x08000000 -DPIScale")
    ApplyHudCaptureExclusion(cfg, state)
    RenderAllHudPills(cfg, state)
    UpdateHudVisibility(cfg, state)
    ApplyHudClickThroughStyle(cfg, state)
    PrimaryZOrderWatchdogTick(cfg, state, true)
    return true
}

TryConfirmStopRecording(cfg, state, nowTick := "") {
    if (!IsObject(cfg) || !IsObject(state))
        return true
    if (nowTick = "")
        nowTick := A_TickCount
    if (!state.HasOwnProp("stopRecConfirmUntil"))
        state.stopRecConfirmUntil := 0
    confirmEnabled := !cfg.HasOwnProp("ConfirmBeforeStopRecording") || cfg.ConfirmBeforeStopRecording
    isRecording := (state.HasOwnProp("obsRecState") && state.obsRecState != 0) || (state.HasOwnProp("recState") && state.recState != 0)
    if (!confirmEnabled || !isRecording) {
        state.stopRecConfirmUntil := 0
        return true
    }
    if (nowTick >= state.stopRecConfirmUntil) {
        state.stopRecConfirmUntil := nowTick + UIConstants.STOP_RECORD_CONFIRM_WINDOW_MS
        if (!IsSet(g_IsTestMode) || !g_IsTestMode) {
            if (IsSet(ShowCaptureSafeMicroToast))
                try ShowCaptureSafeMicroToast("Click REC again within 3s to STOP recording", UIConstants.STOP_RECORD_CONFIRM_WINDOW_MS)
        }
        return false
    }
    state.stopRecConfirmUntil := 0
    return true
}

CloseStreamDetailsPopover(state) {
    if (!IsObject(state))
        return
    if (state.HasOwnProp("_streamPopoverHook") && IsObject(state._streamPopoverHook)) {
        try OnMessage(0x0201, state._streamPopoverHook, 0)
        state._streamPopoverHook := ""
    }
    if (state.HasOwnProp("_streamPopoverEscHook") && state._streamPopoverEscHook != "") {
        try Hotkey("~*Escape", state._streamPopoverEscHook, "Off")
        state._streamPopoverEscHook := ""
    }
    if (state.HasOwnProp("_streamPopoverGui") && IsObject(state._streamPopoverGui)) {
        try state._streamPopoverGui.Destroy()
    }
    state._streamPopoverGui := ""
    state._streamPopoverRefs := ""
}

_GetStreamPopoverSnapshot(state) {
    st := state.HasOwnProp("streamState") ? Integer(state.streamState) : 0
    reconn := state.HasOwnProp("streamReconnecting") && state.streamReconnecting
    hState := state.HasOwnProp("streamHealthState") ? state.streamHealthState : "offline"
    kbps := state.HasOwnProp("streamBitrateKbps") ? Float(state.streamBitrateKbps) : 0.0
    cong := Round((state.HasOwnProp("streamCongestion") ? Float(state.streamCongestion) : 0.0) * 100.0, 1)
    skp := state.HasOwnProp("streamSkippedFrames") ? Integer(state.streamSkippedFrames) : 0
    tot := state.HasOwnProp("streamTotalFrames") ? Integer(state.streamTotalFrames) : 0
    durMs := state.HasOwnProp("streamDurationMs") ? Max(0, Integer(state.streamDurationMs)) : 0
    durTxt := (durMs > 0) ? (" · " FormatElapsedShort(durMs // 1000)) : ""
    statusTxt := (st == 0) ? "OFFLINE" : (reconn ? ("RECONNECTING" durTxt) : ("LIVE" durTxt))
    brTxt := (st == 0) ? "0 kbps (Offline)" : _FormatBitratePillLabel(kbps, hState, reconn)
    skpPct := (tot > 0) ? Round((Float(skp) * 100.0) / Float(tot), 2) : 0.0
    skpTxt := Format("{} / {} ({:.2f}%)", skp, tot, skpPct)
    hColor := (hState = "critical") ? "F87171" : ((hState = "degraded") ? "FBBF24" : ((hState = "healthy") ? "34D399" : "9CA3AF"))
    hLabel := (hState = "critical") ? "Critical" : ((hState = "degraded") ? "Degraded" : ((hState = "healthy") ? "Healthy" : "Offline"))
    return { statusTxt: statusTxt, bitrateTxt: brTxt, congestionTxt: Format("{:.1f}%", cong), skippedTxt: skpTxt, healthColor: hColor, healthLabel: hLabel }
}

UpdateStreamDetailsPopover(cfg, state) {
    if (!IsObject(state) || !state.HasOwnProp("_streamPopoverGui") || !IsObject(state._streamPopoverGui))
        return
    try {
        if (!WinExist("ahk_id " state._streamPopoverGui.Hwnd)) {
            CloseStreamDetailsPopover(state)
            return
        }
    } catch {
        CloseStreamDetailsPopover(state)
        return
    }
    refs := state._streamPopoverRefs
    if (!IsObject(refs))
        return
    snap := _GetStreamPopoverSnapshot(state)
    try {
        refs.lblStatus.Value := snap.statusTxt
        refs.lblBitrate.Value := snap.bitrateTxt " (" snap.healthLabel ")"
        refs.lblBitrate.Opt("c" snap.healthColor)
        refs.lblCong.Value := snap.congestionTxt
        refs.lblSkip.Value := snap.skippedTxt
    }
}

ToggleStreamDetailsPopover(cfg, state) {
    if (!IsObject(state))
        return false
    if (state.HasOwnProp("_streamPopoverGui") && IsObject(state._streamPopoverGui)) {
        CloseStreamDetailsPopover(state)
        return false
    }
    refHwnd := (state.HasOwnProp("StreamGui") && IsObject(state.StreamGui)) ? state.StreamGui.Hwnd : ((state.HasOwnProp("MicGui") && IsObject(state.MicGui)) ? state.MicGui.Hwnd : 0)
    dpiScale := (IsSet(WindowFit) && WindowFit.HasMethod("_GetDpiScale")) ? WindowFit._GetDpiScale(refHwnd) : (A_ScreenDPI / 96.0)
    dpiScale := Max(1.0, Float(dpiScale))
    scPx := (n) => Round(n * dpiScale)
    popW := scPx(296), popH := scPx(126)
    pos := ComputeHudLayout(state, state.savedX, state.savedY, cfg)
    anchX := pos.streamX, anchY := pos.streamY
    mons := IsSet(CaptureSafety) ? CaptureSafety.GetMonitorWorkAreas() : [{ left: 0, top: 0, right: A_ScreenWidth, bottom: A_ScreenHeight }]
    wa := mons[1]
    for _, m in mons {
        if (anchX >= m.left && anchX < m.right && anchY >= m.top && anchY < m.bottom) {
            wa := m
            break
        }
    }
    padPx := scPx(6), gapPx := scPx(10)
    px := anchX - popW - gapPx
    if (px < wa.left + padPx)
        px := anchX + state.baseWidth + gapPx
    if (px + popW > wa.right - padPx)
        px := Max(wa.left + padPx, Min(anchX, wa.right - popW - padPx))
    py := Max(wa.top + padPx, Min(anchY, wa.bottom - popH - padPx))

    pop := Gui("+AlwaysOnTop -Caption +ToolWindow +Border +E0x08000000 -DPIScale", "Stream Health")
    pop.BackColor := "18181B"
    pop.MarginX := scPx(12)
    pop.MarginY := scPx(10)
    snap := _GetStreamPopoverSnapshot(state)

    mx := scPx(12), lblW := scPx(108), valX := scPx(124), valW := popW - valX - mx, hdrW := popW - (mx * 2)
    pop.SetFont("s9 w700 norm", "Segoe UI")
    lblHdr := pop.Add("Text", Format("x{} y{} w{} cE4E4E7", mx, scPx(10), hdrW), "Streaming Telemetry")
    pop.SetFont("s8.5 w400 norm", "Segoe UI")
    pop.Add("Text", Format("x{} y{} w{} c9CA3AF", mx, scPx(34), lblW), "Stream Status:")
    lblStatus := pop.Add("Text", Format("x{} y{} w{} cF4F4F5", valX, scPx(34), valW), snap.statusTxt)
    pop.Add("Text", Format("x{} y{} w{} c9CA3AF", mx, scPx(56), lblW), "Live Bitrate:")
    lblBitrate := pop.Add("Text", Format("x{} y{} w{} c{}", valX, scPx(56), valW, snap.healthColor), snap.bitrateTxt " (" snap.healthLabel ")")
    pop.Add("Text", Format("x{} y{} w{} c9CA3AF", mx, scPx(78), lblW), "Congestion:")
    lblCong := pop.Add("Text", Format("x{} y{} w{} cF4F4F5", valX, scPx(78), valW), snap.congestionTxt)
    pop.Add("Text", Format("x{} y{} w{} c9CA3AF", mx, scPx(100), lblW), "Skipped Frames:")
    lblSkip := pop.Add("Text", Format("x{} y{} w{} cF4F4F5", valX, scPx(100), valW), snap.skippedTxt)

    ApplyWindowCaptureAffinity(pop.Hwnd, (!IsObject(cfg) || !cfg.HasOwnProp("ExcludeFromCapture") || cfg.ExcludeFromCapture))
    pop.Show(Format("NoActivate x{} y{} w{} h{}", px, py, popW, popH))

    state._streamPopoverGui := pop
    state._streamPopoverRefs := { lblStatus: lblStatus, lblBitrate: lblBitrate, lblCong: lblCong, lblSkip: lblSkip }

    _OnPopoverClickOutside(wP, lP, m, h) {
        if (!IsObject(state) || !state.HasOwnProp("_streamPopoverGui") || !IsObject(state._streamPopoverGui))
            return
        if (h == state._streamPopoverGui.Hwnd || (IsObject(state.StreamGui) && h == state.StreamGui.Hwnd) || (state.HasOwnProp("BitrateGui") && IsObject(state.BitrateGui) && h == state.BitrateGui.Hwnd))
            return
        try {
            parentH := DllCall("GetParent", "Ptr", h, "Ptr")
            if (parentH == state._streamPopoverGui.Hwnd)
                return
        }
        CloseStreamDetailsPopover(state)
    }
    state._streamPopoverHook := _OnPopoverClickOutside
    OnMessage(0x0201, _OnPopoverClickOutside)
    if (!IsSet(g_IsTestMode) || !g_IsTestMode) {
        escFn := (*) => CloseStreamDetailsPopover(state)
        state._streamPopoverEscHook := escFn
        try Hotkey("~*Escape", escFn, "On")
    }
    return true
}

HandleHudPillClick(cfg, state, hwnd) {
    if (!IsObject(cfg) || !IsObject(state) || !hwnd)
        return false
    if (cfg.HasOwnProp("EnableHudClickActions") && !cfg.EnableHudClickActions)
        return false

    isPrimMic := (IsObject(state.MicGui) && hwnd == state.MicGui.Hwnd)
    isSecMic := (state.HasOwnProp("SecondaryMicGui") && IsObject(state.SecondaryMicGui) && hwnd == state.SecondaryMicGui.Hwnd)
    if (isPrimMic || isSecMic) {
        if (state.HasOwnProp("triggerMuteFn") && IsObject(state.triggerMuteFn)) {
            state.triggerMuteFn.Call()
        } else {
            DispatchHostMuteToggle(cfg, state)
            if (!cfg.EnableWS || !state.obsConnected)
                SyncUIState(cfg, state, !state.isMuted)
        }
        return isSecMic ? "secondary_mic" : "mic"
    }
    if (IsObject(state.RecGui) && hwnd == state.RecGui.Hwnd) {
        obsReady := (cfg.HasOwnProp("EnableWS") && cfg.EnableWS && state.HasOwnProp("obsConnected") && state.obsConnected)
        wasRecState := obsReady
            ? (state.HasOwnProp("obsRecState") ? state.obsRecState : 0)
            : (state.HasOwnProp("recState") ? state.recState : 0)
        if (wasRecState == 1 || wasRecState == 2) {
            ExecuteHostPauseRecord(cfg, state)
            retTag := (wasRecState == 1) ? "rec_pause" : "rec_resume"
        } else {
            ExecuteHostStartRecord(cfg, state)
            retTag := "rec"
        }
        if ((!IsSet(g_IsTestMode) || !g_IsTestMode) && cfg.HasOwnProp("EnableWS") && cfg.EnableWS && cfg.HasOwnProp("EnableZoom") && cfg.EnableZoom) {
            if (IsSet(ShowCaptureSafeMicroToast))
                ShowCaptureSafeMicroToast(GetRecBreakdownText(state), UIConstants.TOOLTIP_DURATION_MS)
        }
        return retTag
    }
    if (IsObject(state.StudioGui) && hwnd == state.StudioGui.Hwnd) {
        nextStudio := !state.studioModeActive
        if (cfg.EnableWS && state.obsConnected && IsObject(state.obsWs))
            SendObsRequest(state.obsWs, "SetStudioModeEnabled", "ClickToggleStudio", '{"studioModeEnabled":' (nextStudio ? "true" : "false") '}')
        else
            SyncStudioState(cfg, state, nextStudio)
        return "studio"
    }
    if (IsObject(state.SceneGui) && hwnd == state.SceneGui.Hwnd) {
        ; Left-click: native Preview<->Program transition. Scene list lives on right-click.
        if (IsSet(TriggerObsSceneTransition))
            TriggerObsSceneTransition(cfg, state, true)
        return "scene"
    }
    if (IsObject(state.VCamGui) && hwnd == state.VCamGui.Hwnd) {
        if (cfg.EnableWS && state.obsConnected && IsObject(state.obsWs))
            SendObsRequest(state.obsWs, "ToggleVirtualCam", "ClickToggleVCam")
        else
            SyncVCamState(cfg, state, !state.vcamActive)
        return "vcam"
    }
    if (IsObject(state.StreamGui) && hwnd == state.StreamGui.Hwnd) || (state.HasOwnProp("BitrateGui") && IsObject(state.BitrateGui) && hwnd == state.BitrateGui.Hwnd) {
        if ((!IsSet(g_IsTestMode) || !g_IsTestMode) || (state.HasOwnProp("_allowTestPopover") && state._allowTestPopover))
            ToggleStreamDetailsPopover(cfg, state)
        return "stream_readonly"
    }
    if (IsObject(state.ChatGui) && hwnd == state.ChatGui.Hwnd) || (state.HasOwnProp("ZoomRecGui") && IsObject(state.ZoomRecGui) && hwnd == state.ZoomRecGui.Hwnd) {
        SyncChatState(cfg, state, 0)
        confSpec := GetConferencingWindowSpec(cfg.HasOwnProp("ConferencingApp") ? cfg.ConferencingApp : "Zoom")
        if WinExist(confSpec)
            try WinActivate(confSpec)
        return (IsObject(state.ChatGui) && hwnd == state.ChatGui.Hwnd) ? "chat" : "zoom_rec"
    }
    return false
}

ApplyDraggedSecondaryPosition(cfg, state, rawX, rawY) {
    secX := Integer(rawX)
    secY := Integer(rawY)
    if (!cfg.HasOwnProp("EnableMagneticSnap") || cfg.EnableMagneticSnap) {
        snap := ComputeMagneticSnap(secX, secY, state.baseWidth, state.baseHeight, 0, UIConstants.SNAP_THRESHOLD_PX, GetCandidateSnapWindowRects(state))
        secX := snap.x, secY := snap.y
    }
    cfg.savedSecondaryX := secX
    cfg.savedSecondaryY := secY
    pos := ComputeSecondaryMicLayout(cfg, state)
    cfg.savedSecondaryX := pos.x
    cfg.savedSecondaryY := pos.y
    cfg.Write("SecondaryPosition", "X", pos.x)
    cfg.Write("SecondaryPosition", "Y", pos.y)
    return pos
}

WaitPillLongPressWithProgress(startMX, startMY, downTick, holdMs, visualDelayMs, tapMaxMs, onProgressFn := "", onHoldCompleteFn := "") {
    ; Shared 16ms long-press tracker with drag break (>4px) and guaranteed 0.0 reset in finally.
    lastProg := -1.0
    try {
        while (GetKeyState("LButton", "P")) {
            MouseGetPos(&mx, &my)
            if (Abs(mx - startMX) > 4 || Abs(my - startMY) > 4)
                return { verdict: "drag", elapsedMs: A_TickCount - downTick }
            elapsed := A_TickCount - downTick
            if (elapsed >= holdMs) {
                if (IsObject(onHoldCompleteFn)) {
                    if (IsObject(onProgressFn))
                        onProgressFn.Call(0.0)
                    onHoldCompleteFn.Call()
                    KeyWait "LButton"
                    return { verdict: "hold_handled", elapsedMs: elapsed }
                }
                if (IsObject(onProgressFn))
                    onProgressFn.Call(1.0)
                KeyWait "LButton"
                return { verdict: "hold", elapsedMs: elapsed }
            }
            if (elapsed >= visualDelayMs && IsObject(onProgressFn)) {
                prog := Min(0.99, Max(0.0, (elapsed - visualDelayMs) / Float(Max(1, holdMs - visualDelayMs))))
                if (Abs(prog - lastProg) >= 0.015) {
                    lastProg := prog
                    onProgressFn.Call(prog)
                }
            }
            Sleep(16)
        }
        elapsed := A_TickCount - downTick
        return { verdict: (elapsed < tapMaxMs ? "tap" : "cancel"), elapsedMs: elapsed }
    } finally {
        if (IsObject(onProgressFn))
            onProgressFn.Call(0.0)
    }
}

WaitStudioLongPress(startMX, startMY, downTick, onProgressFn := "") {
    res := WaitPillLongPressWithProgress(startMX, startMY, downTick, UIConstants.STUDIO_LONG_PRESS_MS, 80, 350, onProgressFn)
    if (res.verdict = "hold")
        return "toggle"
    if (res.verdict = "drag")
        return "drag"
    return "tap"
}

WaitTwoStagePillGesture(startMX, startMY, downTick, mapping, onProgressFn := "", longMs := 600, veryLongMs := 1400, tapMaxMs := 320, dragSlop := 4, cancelCheckFn := "") {
    hasLong := IsObject(mapping) && mapping.HasOwnProp("long") && mapping.long != "Off"
    hasVeryLong := IsObject(mapping) && mapping.HasOwnProp("veryLong") && mapping.veryLong != "Off"
    longMs := Max(300, Integer(longMs))
    veryLongMs := Max(longMs + 300, Integer(veryLongMs))
    visualDelayMs := 90
    lastProg := -1.0
    lastStage := -1
    try {
        while (GetKeyState("LButton", "P")) {
            if (IsObject(cancelCheckFn) && cancelCheckFn.Call())
                return { verdict: "cancel", elapsedMs: A_TickCount - downTick }
            MouseGetPos(&mx, &my)
            if (Abs(mx - startMX) > dragSlop || Abs(my - startMY) > dragSlop)
                return { verdict: "drag", elapsedMs: A_TickCount - downTick }
            elapsed := A_TickCount - downTick
            if (!hasLong && !hasVeryLong) {
                Sleep(16)
                continue
            }
            if (hasVeryLong && elapsed >= veryLongMs) {
                if (IsObject(onProgressFn))
                    onProgressFn.Call(0.0, 0)
                KeyWait "LButton"
                return { verdict: "very_long", elapsedMs: elapsed }
            }
            if (hasLong && !hasVeryLong && elapsed >= longMs) {
                if (IsObject(onProgressFn))
                    onProgressFn.Call(0.0, 0)
                KeyWait "LButton"
                return { verdict: "long", elapsedMs: elapsed }
            }
            if (elapsed >= visualDelayMs && IsObject(onProgressFn)) {
                if (hasLong && elapsed < longMs) {
                    stage := 1
                    prog := Min(0.99, Max(0.0, (elapsed - visualDelayMs) / Float(Max(1, longMs - visualDelayMs))))
                } else if (hasLong && hasVeryLong) {
                    stage := 2
                    prog := Min(0.99, Max(0.02, (elapsed - longMs) / Float(Max(1, veryLongMs - longMs))))
                } else {
                    stage := 2
                    prog := Min(0.99, Max(0.0, (elapsed - visualDelayMs) / Float(Max(1, veryLongMs - visualDelayMs))))
                }
                if (stage != lastStage || Abs(prog - lastProg) >= 0.015) {
                    lastStage := stage
                    lastProg := prog
                    onProgressFn.Call(prog, stage)
                }
            }
            Sleep(16)
        }
        elapsed := A_TickCount - downTick
        if (hasVeryLong && elapsed >= veryLongMs)
            return { verdict: "very_long", elapsedMs: elapsed }
        if (hasLong && elapsed >= longMs)
            return { verdict: "long", elapsedMs: elapsed }
        return { verdict: (elapsed < tapMaxMs ? "tap" : "cancel"), elapsedMs: elapsed }
    } finally {
        if (IsObject(onProgressFn))
            onProgressFn.Call(0.0, 0)
    }
}

DispatchPillTapWithDoubleTap(state, pillKey, singleAction, doubleAction, dispatchFn, doubleTapMs := "") {
    if (!IsObject(state) || !IsObject(dispatchFn))
        return false
    if (!state.HasOwnProp("_pillTapTimers") || !(state._pillTapTimers is Map))
        state._pillTapTimers := Map()
    if (doubleTapMs = "")
        doubleTapMs := IsSet(UIConstants) ? UIConstants.GESTURE_DOUBLE_TAP_MS : 250

    ; Fast 0ms path when double-tap is unassigned
    if (doubleAction = "Off" || doubleAction = "") {
        if (singleAction != "Off" && singleAction != "")
            return dispatchFn.Call(singleAction, "single")
        return false
    }

    if (state._pillTapTimers.Has(pillKey)) {
        ent := state._pillTapTimers[pillKey]
        if (IsObject(ent) && ent.HasOwnProp("timerFn") && IsObject(ent.timerFn))
            try SetTimer(ent.timerFn, 0)
        state._pillTapTimers.Delete(pillKey)
        return dispatchFn.Call(doubleAction, "double")
    }

    onExpire() {
        if (IsObject(state) && state.HasOwnProp("_pillTapTimers") && (state._pillTapTimers is Map) && state._pillTapTimers.Has(pillKey))
            state._pillTapTimers.Delete(pillKey)
        if (singleAction != "Off" && singleAction != "")
            dispatchFn.Call(singleAction, "single")
    }
    state._pillTapTimers[pillKey] := { timerFn: onExpire }
    try SetTimer(onExpire, -Max(100, Integer(doubleTapMs)))
    return true
}

ExecutePrimaryPillGestureAction(cfg, state, pillKey, actionName, gestureKind := "") {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    act := String(actionName)
    if (act = "" || act = "Off")
        return false
    if (act = "ToggleMute") {
        if (state.HasOwnProp("triggerMuteFn") && IsObject(state.triggerMuteFn))
            state.triggerMuteFn.Call()
        else {
            DispatchHostMuteToggle(cfg, state)
            if (!cfg.EnableWS || !state.obsConnected)
                SyncUIState(cfg, state, !state.isMuted)
        }
        return true
    }
    if (act = "MuteOnly" || act = "UnmuteOnly") {
        wantMute := (act = "MuteOnly")
        if (IsSet(ExecuteHostRemoteSetMute))
            ExecuteHostRemoteSetMute(cfg, state, wantMute)
        else
            SyncUIState(cfg, state, wantMute)
        return true
    }
    if (act = "UnmuteOsMic") {
        return UnmuteOsMicFromPrimary(cfg, state).ok
    }
    obsReady := (cfg.HasOwnProp("EnableWS") && cfg.EnableWS && state.HasOwnProp("obsConnected") && state.obsConnected)
    isRecActive := obsReady
        ? (state.HasOwnProp("obsRecState") && state.obsRecState != 0)
        : ((state.HasOwnProp("obsRecState") && state.obsRecState != 0) || (state.HasOwnProp("recState") && state.recState != 0))
    if (act = "StartRec") {
        if (!isRecActive)
            return ExecuteHostStartRecord(cfg, state)
        return false
    }
    if (act = "PauseResumeRec") {
        if (!isRecActive)
            return false
        return ExecuteHostPauseRecord(cfg, state)
    }
    if (act = "StopRec") {
        if (!isRecActive)
            return false
        return ExecuteHostStopRecord(cfg, state)
    }
    if (act = "ToggleRec") {
        if (isRecActive)
            return ExecuteHostPauseRecord(cfg, state)
        return ExecuteHostStartRecord(cfg, state)
    }
    if (act = "TransitionScene") {
        if (IsSet(TriggerObsSceneTransition))
            return TriggerObsSceneTransition(cfg, state, true)
        return false
    }
    if (act = "OpenSceneMenu") {
        SetTimer((*) => ShowSceneSwitcherPopup(cfg, state), -1)
        return true
    }
    if (act = "ResetActiveScene") {
        if (IsSet(ExecuteHostResetActiveScene))
            return ExecuteHostResetActiveScene(cfg, state)
        return false
    }
    if (act = "ResetStagedScene") {
        if (IsSet(ExecuteHostResetStagedScene))
            return ExecuteHostResetStagedScene(cfg, state)
        return false
    }
    if (act = "MarkEditPoint") {
        if (IsSet(ExecuteHostMarkEditPoint))
            return ExecuteHostMarkEditPoint(cfg, state, "Edit Point", "HUD", false).ok
        return false
    }
    if (act = "ToggleFreezeFilter" || act = "EnableFreezeFilter" || act = "DisableFreezeFilter") {
        if (IsSet(ExecuteHostToggleFreezeFilter)) {
            mode := (act = "EnableFreezeFilter") ? "enable" : ((act = "DisableFreezeFilter") ? "disable" : "toggle")
            return ExecuteHostToggleFreezeFilter(cfg, state, mode)
        }
        return false
    }
    if (act = "FocusConfApp") {
        if (pillKey = "chat")
            SyncChatState(cfg, state, 0)
        if (IsSet(GetConferencingWindowSpec)) {
            confSpec := GetConferencingWindowSpec(cfg.HasOwnProp("ConferencingApp") ? cfg.ConferencingApp : "Zoom")
            if (confSpec != "" && WinExist(confSpec)) {
                try WinActivate(confSpec)
                return true
            }
        }
        return false
    }
    if (act = "ClearUnreadChat") {
        SyncChatState(cfg, state, 0)
        return true
    }
    if (act = "ToggleConfRec" || act = "PauseConfRec") {
        ; Reliable-only Zoom conferencing hooks (requires live Zoom window)
        if (IsSet(GetConferencingWindowSpec)) {
            confSpec := GetConferencingWindowSpec(cfg.HasOwnProp("ConferencingApp") ? cfg.ConferencingApp : "Zoom")
            if (confSpec != "" && WinExist(confSpec)) {
                try {
                    WinActivate(confSpec)
                    if (WinWaitActive(confSpec, , 0.25))
                        Send(act = "ToggleConfRec" ? "!r" : "!p")
                    return true
                }
            }
        }
        return false
    }
    if (act = "OpenQuickMenu") {
        if (!IsSet(g_IsTestMode) || !g_IsTestMode)
            SetTimer((*) => A_TrayMenu.Show(), -1)
        return true
    }
    if (act = "ToggleVCam" || act = "StartVCam" || act = "StopVCam") {
        wantOn := (act = "StartVCam") ? true : ((act = "StopVCam") ? false : !state.vcamActive)
        if (cfg.EnableWS && state.obsConnected && IsObject(state.obsWs)) {
            if (act = "ToggleVCam")
                return SendObsRequest(state.obsWs, "ToggleVirtualCam", "ClickToggleVCam")
            return SendObsRequest(state.obsWs, wantOn ? "StartVirtualCam" : "StopVirtualCam", "ClickSetVCam")
        }
        SyncVCamState(cfg, state, wantOn)
        return true
    }
    if (act = "ToggleStudioMode" || act = "EnableStudioMode" || act = "DisableStudioMode") {
        nextStudio := (act = "EnableStudioMode") ? true : ((act = "DisableStudioMode") ? false : !state.studioModeActive)
        if (cfg.EnableWS && state.obsConnected && IsObject(state.obsWs))
            return SendObsRequest(state.obsWs, "SetStudioModeEnabled", "ClickToggleStudio", '{"studioModeEnabled":' (nextStudio ? "true" : "false") '}')
        SyncStudioState(cfg, state, nextStudio)
        return true
    }
    if (act = "ToggleStreamPopover") {
        if ((!IsSet(g_IsTestMode) || !g_IsTestMode) || (state.HasOwnProp("_allowTestPopover") && state._allowTestPopover))
            ToggleStreamDetailsPopover(cfg, state)
        return true
    }
    if (act = "StartStream" || act = "StopStream") {
        if (cfg.EnableWS && state.obsConnected && IsObject(state.obsWs))
            return SendObsRequest(state.obsWs, act, "Click" act)
        return false
    }
    return false
}

UpdatePrimaryPillHoldState(cfg, state, pillKey, p, stg := 0) {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    pk := StrLower(Trim(String(pillKey)))
    prog := Min(1.0, Max(0.0, Float(p)))
    stage := Integer(stg)
    switch pk {
        case "mic":
            curP := state.HasOwnProp("micHoldProgress") ? Float(state.micHoldProgress) : 0.0
            curS := state.HasOwnProp("micHoldStage") ? Integer(state.micHoldStage) : 0
            if (prog != curP || stage != curS) {
                state.micHoldProgress := prog
                state.micHoldStage := stage
                return ApplyMicAppearance(cfg, state)
            }
            return true
        case "sec_mic":
            curP := state.HasOwnProp("secondaryMicHoldProgress") ? Float(state.secondaryMicHoldProgress) : 0.0
            curS := state.HasOwnProp("secondaryMicHoldStage") ? Integer(state.secondaryMicHoldStage) : 0
            if (prog != curP || stage != curS) {
                state.secondaryMicHoldProgress := prog
                state.secondaryMicHoldStage := stage
                return ApplySecondaryMicAppearance(cfg, state)
            }
            return true
        case "chat":
            curP := state.HasOwnProp("chatHoldProgress") ? Float(state.chatHoldProgress) : 0.0
            curS := state.HasOwnProp("chatHoldStage") ? Integer(state.chatHoldStage) : 0
            if (prog != curP || stage != curS) {
                state.chatHoldProgress := prog
                state.chatHoldStage := stage
                return ApplyChatAppearance(cfg, state)
            }
            return true
        case "zoomrec":
            curP := state.HasOwnProp("zoomRecHoldProgress") ? Float(state.zoomRecHoldProgress) : 0.0
            curS := state.HasOwnProp("zoomRecHoldStage") ? Integer(state.zoomRecHoldStage) : 0
            if (prog != curP || stage != curS) {
                state.zoomRecHoldProgress := prog
                state.zoomRecHoldStage := stage
                return ApplyZoomRecAppearance(cfg, state)
            }
            return true
        case "rec":
            curP := state.HasOwnProp("recHoldProgress") ? Float(state.recHoldProgress) : 0.0
            curS := state.HasOwnProp("recHoldStage") ? Integer(state.recHoldStage) : 0
            if (prog != curP || stage != curS) {
                state.recHoldProgress := prog
                state.recHoldStage := stage
                return ApplyRecAppearance(cfg, state)
            }
            return true
        case "vcam":
            curP := state.HasOwnProp("vcamHoldProgress") ? Float(state.vcamHoldProgress) : 0.0
            curS := state.HasOwnProp("vcamHoldStage") ? Integer(state.vcamHoldStage) : 0
            if (prog != curP || stage != curS) {
                state.vcamHoldProgress := prog
                state.vcamHoldStage := stage
                return ApplyVCamAppearance(cfg, state)
            }
            return true
        case "studio":
            curP := state.HasOwnProp("studioHoldProgress") ? Float(state.studioHoldProgress) : 0.0
            curS := state.HasOwnProp("studioHoldStage") ? Integer(state.studioHoldStage) : 0
            if (prog != curP || stage != curS) {
                state.studioHoldProgress := prog
                state.studioHoldStage := stage
                return ApplyStudioAppearance(cfg, state)
            }
            return true
        case "freeze":
            curP := state.HasOwnProp("freezeHoldProgress") ? Float(state.freezeHoldProgress) : 0.0
            curS := state.HasOwnProp("freezeHoldStage") ? Integer(state.freezeHoldStage) : 0
            if (prog != curP || stage != curS) {
                state.freezeHoldProgress := prog
                state.freezeHoldStage := stage
                return ApplyFreezeAppearance(cfg, state)
            }
            return true
        case "scene":
            curP := state.HasOwnProp("sceneHoldProgress") ? Float(state.sceneHoldProgress) : 0.0
            curS := state.HasOwnProp("sceneHoldStage") ? Integer(state.sceneHoldStage) : 0
            if (prog != curP || stage != curS) {
                state.sceneHoldProgress := prog
                state.sceneHoldStage := stage
                return ApplySceneAppearance(cfg, state, true)
            }
            return true
        case "stream":
            curP := state.HasOwnProp("streamHoldProgress") ? Float(state.streamHoldProgress) : 0.0
            curS := state.HasOwnProp("streamHoldStage") ? Integer(state.streamHoldStage) : 0
            if (prog != curP || stage != curS) {
                state.streamHoldProgress := prog
                state.streamHoldStage := stage
                return ApplyStreamAppearance(cfg, state)
            }
            return true
        case "bitrate":
            curP := state.HasOwnProp("bitrateHoldProgress") ? Float(state.bitrateHoldProgress) : 0.0
            curS := state.HasOwnProp("bitrateHoldStage") ? Integer(state.bitrateHoldStage) : 0
            if (prog != curP || stage != curS) {
                state.bitrateHoldProgress := prog
                state.bitrateHoldStage := stage
                return ApplyBitrateAppearance(cfg, state)
            }
            return true
    }
    return false
}

WM_LBUTTONDBLCLK(state, wParam, lParam, msg, hwnd) {
    if (!IsObject(state))
        return
    if (state.HasOwnProp("hudCfg") && IsObject(state.hudCfg)) {
        if (state.HasOwnProp("StreamGui") && IsObject(state.StreamGui) && hwnd == state.StreamGui.Hwnd) {
            if (ResolvePillGestureAction(state.hudCfg, "stream", "double", "primary") = "Off")
                return 0
        }
        if (state.HasOwnProp("BitrateGui") && IsObject(state.BitrateGui) && hwnd == state.BitrateGui.Hwnd) {
            if (ResolvePillGestureAction(state.hudCfg, "bitrate", "double", "primary") = "Off")
                return 0
        }
        if (IsHudHwnd(state, hwnd))
            return WM_LBUTTONDOWN(state.hudCfg, state, wParam, lParam, msg, hwnd)
    }
}

WM_LBUTTONDOWN(cfg, state, wParam, lParam, msg, hwnd) {
    if (!IsHudHwnd(state, hwnd))
        return

    isSecondary := (state.HasOwnProp("SecondaryMicGui") && IsObject(state.SecondaryMicGui) && hwnd == state.SecondaryMicGui.Hwnd)
    clickActionsEnabled := !cfg.HasOwnProp("EnableHudClickActions") || cfg.EnableHudClickActions
    prevMouseMode := A_CoordModeMouse
    CoordMode("Mouse", "Screen")
    MouseGetPos(&startMX, &startMY)
    downTick := A_TickCount

    if (isSecondary) {
        secDragInitiated := false
        if (clickActionsEnabled) {
            micMap := ResolvePillGestureMapping(cfg, "mic", "primary")
            UpdateSecondaryMicHold(p, stg := 0) {
                curStg := state.HasOwnProp("secondaryMicHoldStage") ? state.secondaryMicHoldStage : 0
                if (p != state.secondaryMicHoldProgress || stg != curStg) {
                    state.secondaryMicHoldProgress := p
                    state.secondaryMicHoldStage := stg
                    ApplySecondaryMicAppearance(cfg, state)
                }
            }
            secRes := WaitTwoStagePillGesture(startMX, startMY, downTick, micMap, UpdateSecondaryMicHold, UIConstants.GESTURE_LONG_PRESS_MS, UIConstants.GESTURE_VERY_LONG_PRESS_MS)
            if (secRes.verdict = "long" || secRes.verdict = "very_long") {
                CoordMode("Mouse", prevMouseMode)
                act := (secRes.verdict = "very_long") ? micMap.veryLong : micMap.long
                ExecutePrimaryPillGestureAction(cfg, state, "sec_mic", act, secRes.verdict)
                return
            }
            if (secRes.verdict = "tap") {
                CoordMode("Mouse", prevMouseMode)
                DispatchPillTapWithDoubleTap(state, "sec_mic", micMap.single, micMap.double, (a, gk) => ExecutePrimaryPillGestureAction(cfg, state, "sec_mic", a, gk))
                return
            }
            if (secRes.verdict = "cancel" || (cfg.HasOwnProp("LockHudPosition") && cfg.LockHudPosition)) {
                CoordMode("Mouse", prevMouseMode)
                return
            }
            secDragInitiated := true
        }
        if (cfg.HasOwnProp("LockHudPosition") && cfg.LockHudPosition) {
            KeyWait "LButton"
            CoordMode("Mouse", prevMouseMode)
            return
        }
        secPos := ComputeSecondaryMicLayout(cfg, state)
        prevSX := secPos.x
        prevSY := secPos.y
        state.animSeq += 1
        SetTimer state.breathTimerFn, 0
        state.isDraggingSecondaryHud := true
        PostMessage(0xA1, 2,,, "ahk_id " hwnd)
        KeyWait "LButton"
        state.isDraggingSecondaryHud := false

        MouseGetPos(&endMX, &endMY)
        CoordMode("Mouse", prevMouseMode)
        isShortClick := (Abs(endMX - startMX) <= 3 && Abs(endMY - startMY) <= 3 && (A_TickCount - downTick) < 400)

        sPad := state.HasOwnProp("secondaryMicGlowPad") ? Max(0, Integer(state.secondaryMicGlowPad)) : 0
        if (isShortClick) {
            state.savedSecondaryX := prevSX
            state.savedSecondaryY := prevSY
            state.SecondaryMicGui.Move(prevSX - sPad, prevSY - sPad, state.baseWidth + (2 * sPad), state.baseHeight + (2 * sPad))
        } else {
            WinGetPos(&X, &Y,,, "ahk_id " hwnd)
            pos := ApplyDraggedSecondaryPosition(cfg, state, X + sPad, Y + sPad)
            state.SecondaryMicGui.Move(pos.x - sPad, pos.y - sPad, pos.w + (2 * sPad), pos.h + (2 * sPad))
        }
        baseLvl := state.HasOwnProp("_breathStepAlpha") ? state._breathStepAlpha : state.baseAlpha
        state.secondaryCurrentAlpha := (state.HasOwnProp("secondaryIsAutoDodged") && state.secondaryIsAutoDodged) ? Min(baseLvl, UIConstants.DODGE_ALPHA) : baseLvl
        ApplySecondaryMicAppearance(cfg, state)
        ApplyHudClickThroughStyle(cfg, state)
        if (IsAnyMicHudVisible(cfg) && state.isMuted)
            SetTimer state.breathTimerFn, (cfg.AggressivePulse ? UIConstants.PULSE_INTERVAL_AGGRESSIVE : UIConstants.PULSE_INTERVAL_NORMAL)
        if (isShortClick && !secDragInitiated)
            HandleHudPillClick(cfg, state, hwnd)
        return
    }

    dragInitiated := false

    if (clickActionsEnabled && IsObject(state.MicGui) && hwnd == state.MicGui.Hwnd) {
        micMap := ResolvePillGestureMapping(cfg, "mic", "primary")
        UpdateMicHold(p, stg := 0) {
            curStg := state.HasOwnProp("micHoldStage") ? state.micHoldStage : 0
            if (p != state.micHoldProgress || stg != curStg) {
                state.micHoldProgress := p
                state.micHoldStage := stg
                ApplyMicAppearance(cfg, state)
            }
        }
        micRes := WaitTwoStagePillGesture(startMX, startMY, downTick, micMap, UpdateMicHold, UIConstants.GESTURE_LONG_PRESS_MS, UIConstants.GESTURE_VERY_LONG_PRESS_MS)
        if (micRes.verdict = "long" || micRes.verdict = "very_long") {
            CoordMode("Mouse", prevMouseMode)
            act := (micRes.verdict = "very_long") ? micMap.veryLong : micMap.long
            ExecutePrimaryPillGestureAction(cfg, state, "mic", act, micRes.verdict)
            return
        }
        if (micRes.verdict = "tap") {
            CoordMode("Mouse", prevMouseMode)
            DispatchPillTapWithDoubleTap(state, "mic", micMap.single, micMap.double, (a, gk) => ExecutePrimaryPillGestureAction(cfg, state, "mic", a, gk))
            return
        }
        if (micRes.verdict = "cancel" || (cfg.HasOwnProp("LockHudPosition") && cfg.LockHudPosition)) {
            CoordMode("Mouse", prevMouseMode)
            return
        }
        dragInitiated := true
    }

    if (clickActionsEnabled && IsObject(state.StudioGui) && hwnd == state.StudioGui.Hwnd) {
        stMap := ResolvePillGestureMapping(cfg, "studio", "primary")
        UpdateStudioHold(p, stg := 0) {
            UpdatePrimaryPillHoldState(cfg, state, "studio", p, stg)
        }
        stRes := WaitTwoStagePillGesture(startMX, startMY, downTick, stMap, UpdateStudioHold, UIConstants.GESTURE_LONG_PRESS_MS, UIConstants.GESTURE_VERY_LONG_PRESS_MS)
        if (stRes.verdict = "long" || stRes.verdict = "very_long") {
            CoordMode("Mouse", prevMouseMode)
            act := (stRes.verdict = "very_long") ? stMap.veryLong : stMap.long
            ExecutePrimaryPillGestureAction(cfg, state, "studio", act, stRes.verdict)
            return
        }
        if (stRes.verdict = "tap") {
            CoordMode("Mouse", prevMouseMode)
            if (stMap.single = "Off" && stMap.double = "Off") {
                if (IsSet(ShowCaptureSafeMicroToast))
                    ShowCaptureSafeMicroToast("Hold Studio pill (0.6s) to toggle Studio Mode", UIConstants.TOOLTIP_DURATION_MS)
            } else {
                DispatchPillTapWithDoubleTap(state, "studio", stMap.single, stMap.double, (a, gk) => ExecutePrimaryPillGestureAction(cfg, state, "studio", a, gk))
            }
            return
        }
        if (stRes.verdict = "cancel" || (cfg.HasOwnProp("LockHudPosition") && cfg.LockHudPosition)) {
            CoordMode("Mouse", prevMouseMode)
            return
        }
        dragInitiated := true
    }

    if (clickActionsEnabled && IsObject(state.RecGui) && hwnd == state.RecGui.Hwnd) {
        recMap := ResolvePillGestureMapping(cfg, "rec", "primary")
        UpdateRecHold(p, stg := 0) {
            curStg := state.HasOwnProp("recHoldStage") ? state.recHoldStage : 0
            if (p != state.recHoldProgress || stg != curStg) {
                state.recHoldProgress := p
                state.recHoldStage := stg
                ApplyRecAppearance(cfg, state)
            }
        }
        recRes := WaitTwoStagePillGesture(startMX, startMY, downTick, recMap, UpdateRecHold, UIConstants.GESTURE_LONG_PRESS_MS, UIConstants.GESTURE_VERY_LONG_PRESS_MS)
        if (recRes.verdict = "long" || recRes.verdict = "very_long") {
            CoordMode("Mouse", prevMouseMode)
            act := (recRes.verdict = "very_long") ? recMap.veryLong : recMap.long
            ExecutePrimaryPillGestureAction(cfg, state, "rec", act, recRes.verdict)
            return
        }
        if (recRes.verdict = "tap") {
            CoordMode("Mouse", prevMouseMode)
            DispatchPillTapWithDoubleTap(state, "rec", recMap.single, recMap.double, (a, gk) => ExecutePrimaryPillGestureAction(cfg, state, "rec", a, gk))
            return
        }
        if (recRes.verdict = "cancel" || (cfg.HasOwnProp("LockHudPosition") && cfg.LockHudPosition)) {
            CoordMode("Mouse", prevMouseMode)
            return
        }
        dragInitiated := true
    }

    if (clickActionsEnabled && state.HasOwnProp("FreezeGui") && IsObject(state.FreezeGui) && hwnd == state.FreezeGui.Hwnd) {
        frzAvail := state.HasOwnProp("freezeFilterAvailable") && state.freezeFilterAvailable
        if (!frzAvail) {
            ; Non-triggerable when unavailable; still allow drag (>4px) when unlocked
            noFrzMap := { single: "Off", double: "Off", long: "Off", veryLong: "Off" }
            noFrzRes := WaitTwoStagePillGesture(startMX, startMY, downTick, noFrzMap, "", UIConstants.GESTURE_LONG_PRESS_MS, UIConstants.GESTURE_VERY_LONG_PRESS_MS)
            if (noFrzRes.verdict != "drag") {
                CoordMode("Mouse", prevMouseMode)
                if (IsSet(ShowCaptureSafeMicroToast))
                    ShowCaptureSafeMicroToast("No Freeze filter on active scene", UIConstants.TOOLTIP_DURATION_MS)
                return
            }
            if (cfg.HasOwnProp("LockHudPosition") && cfg.LockHudPosition) {
                CoordMode("Mouse", prevMouseMode)
                return
            }
            dragInitiated := true
        } else {
            frzMap := ResolvePillGestureMapping(cfg, "freeze", "primary")
            startScene := state.HasOwnProp("currentSceneName") ? state.currentSceneName : ""
            UpdateFreezeHold(p, stg := 0) {
                curHold := state.HasOwnProp("freezeHoldProgress") ? Float(state.freezeHoldProgress) : 0.0
                curStg := state.HasOwnProp("freezeHoldStage") ? state.freezeHoldStage : 0
                if (p != curHold || stg != curStg) {
                    state.freezeHoldProgress := p
                    state.freezeHoldStage := stg
                    ApplyFreezeAppearance(cfg, state)
                }
            }
            frzCancelFn := () => (!state.HasOwnProp("freezeFilterAvailable") || !state.freezeFilterAvailable || (state.HasOwnProp("currentSceneName") && state.currentSceneName != startScene))
            frzRes := WaitTwoStagePillGesture(startMX, startMY, downTick, frzMap, UpdateFreezeHold, UIConstants.GESTURE_LONG_PRESS_MS, UIConstants.GESTURE_VERY_LONG_PRESS_MS, 320, 4, frzCancelFn)
            if (frzRes.verdict = "long" || frzRes.verdict = "very_long") {
                CoordMode("Mouse", prevMouseMode)
                act := (frzRes.verdict = "very_long") ? frzMap.veryLong : frzMap.long
                ExecutePrimaryPillGestureAction(cfg, state, "freeze", act, frzRes.verdict)
                return
            }
            if (frzRes.verdict = "tap") {
                CoordMode("Mouse", prevMouseMode)
                if (frzMap.single = "Off" && frzMap.double = "Off") {
                    if (IsSet(ShowCaptureSafeMicroToast))
                        ShowCaptureSafeMicroToast("Hold Freeze pill (0.6s) to toggle Freeze filter", UIConstants.TOOLTIP_DURATION_MS)
                } else {
                    DispatchPillTapWithDoubleTap(state, "freeze", frzMap.single, frzMap.double, (a, gk) => ExecutePrimaryPillGestureAction(cfg, state, "freeze", a, gk))
                }
                return
            }
            if (frzRes.verdict = "cancel" || (cfg.HasOwnProp("LockHudPosition") && cfg.LockHudPosition)) {
                CoordMode("Mouse", prevMouseMode)
                return
            }
            dragInitiated := true
        }
    }

    if (clickActionsEnabled && IsObject(state.SceneGui) && hwnd == state.SceneGui.Hwnd) {
        scMap := ResolvePillGestureMapping(cfg, "scene", "primary")
        startProgScene := state.HasOwnProp("currentSceneName") ? state.currentSceneName : ""
        startPrevScene := state.HasOwnProp("previewSceneName") ? state.previewSceneName : ""
        UpdateSceneHold(p, stg := 0) {
            curHold := state.HasOwnProp("sceneHoldProgress") ? Float(state.sceneHoldProgress) : 0.0
            curStg := state.HasOwnProp("sceneHoldStage") ? state.sceneHoldStage : 0
            if (p != curHold || stg != curStg) {
                state.sceneHoldProgress := p
                state.sceneHoldStage := stg
                ApplySceneAppearance(cfg, state, true)
            }
        }
        scCancelFn := () => ((state.HasOwnProp("currentSceneName") && state.currentSceneName != startProgScene) || (state.HasOwnProp("previewSceneName") && state.previewSceneName != startPrevScene))
        scRes := WaitTwoStagePillGesture(startMX, startMY, downTick, scMap, UpdateSceneHold, UIConstants.GESTURE_LONG_PRESS_MS, UIConstants.GESTURE_VERY_LONG_PRESS_MS, 320, 4, scCancelFn)
        if (scRes.verdict = "long" || scRes.verdict = "very_long") {
            CoordMode("Mouse", prevMouseMode)
            act := (scRes.verdict = "very_long") ? scMap.veryLong : scMap.long
            ExecutePrimaryPillGestureAction(cfg, state, "scene", act, scRes.verdict)
            return
        }
        if (scRes.verdict = "tap") {
            CoordMode("Mouse", prevMouseMode)
            DispatchPillTapWithDoubleTap(state, "scene", scMap.single, scMap.double, (a, gk) => ExecutePrimaryPillGestureAction(cfg, state, "scene", a, gk))
            return
        }
        if (scRes.verdict = "cancel" || (cfg.HasOwnProp("LockHudPosition") && cfg.LockHudPosition)) {
            CoordMode("Mouse", prevMouseMode)
            return
        }
        dragInitiated := true
    }

    if (clickActionsEnabled && !dragInitiated) {
        otherPillKey := ""
        if (IsObject(state.ChatGui) && hwnd == state.ChatGui.Hwnd)
            otherPillKey := "chat"
        else if (state.HasOwnProp("ZoomRecGui") && IsObject(state.ZoomRecGui) && hwnd == state.ZoomRecGui.Hwnd)
            otherPillKey := "zoomrec"
        else if (IsObject(state.VCamGui) && hwnd == state.VCamGui.Hwnd)
            otherPillKey := "vcam"
        else if (IsObject(state.StreamGui) && hwnd == state.StreamGui.Hwnd)
            otherPillKey := "stream"
        else if (state.HasOwnProp("BitrateGui") && IsObject(state.BitrateGui) && hwnd == state.BitrateGui.Hwnd)
            otherPillKey := "bitrate"

        if (otherPillKey != "") {
            oMap := ResolvePillGestureMapping(cfg, otherPillKey, "primary")
            UpdateOtherPillHold(p, stg := 0) {
                UpdatePrimaryPillHoldState(cfg, state, otherPillKey, p, stg)
            }
            oRes := WaitTwoStagePillGesture(startMX, startMY, downTick, oMap, UpdateOtherPillHold, UIConstants.GESTURE_LONG_PRESS_MS, UIConstants.GESTURE_VERY_LONG_PRESS_MS)
            if (oRes.verdict = "long" || oRes.verdict = "very_long") {
                CoordMode("Mouse", prevMouseMode)
                act := (oRes.verdict = "very_long") ? oMap.veryLong : oMap.long
                ExecutePrimaryPillGestureAction(cfg, state, otherPillKey, act, oRes.verdict)
                return
            }
            if (oRes.verdict = "tap") {
                CoordMode("Mouse", prevMouseMode)
                DispatchPillTapWithDoubleTap(state, otherPillKey, oMap.single, oMap.double, (a, gk) => ExecutePrimaryPillGestureAction(cfg, state, otherPillKey, a, gk))
                return
            }
            if (oRes.verdict = "cancel" || (cfg.HasOwnProp("LockHudPosition") && cfg.LockHudPosition)) {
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
        isShortClick := (Abs(endMX - startMX) <= 3 && Abs(endMY - startMY) <= 3 && (A_TickCount - downTick) < 400)
        if (isShortClick && !dragInitiated)
            HandleHudPillClick(cfg, state, hwnd)
        return
    }

    prevX := state.savedX
    prevY := state.savedY
    state.animSeq += 1
    SetTimer state.breathTimerFn, 0
    state.activeDragHwnd := hwnd
    state.isDraggingHud := true
    SetTimer state.dragTimerFn, UIConstants.DRAG_SYNC_INTERVAL_MS
    PostMessage(0xA1, 2,,, "ahk_id " hwnd)
    KeyWait "LButton"
    state.isDraggingHud := false
    state.activeDragHwnd := 0
    SetTimer state.dragTimerFn, 0

    MouseGetPos(&endMX, &endMY)
    CoordMode("Mouse", prevMouseMode)
    isShortClick := (Abs(endMX - startMX) <= 3 && Abs(endMY - startMY) <= 3 && (A_TickCount - downTick) < 400)

    if (isShortClick) {
        anchor := {x: prevX, y: prevY}
    } else {
        WinGetPos(&X, &Y,,, "ahk_id " hwnd)
        anchor := AnchorFromHwnd(state, hwnd, X, Y)
        if (!cfg.HasOwnProp("EnableMagneticSnap") || cfg.EnableMagneticSnap) {
            b := GetHudStackBounds(cfg, state)
            snap := ComputeMagneticSnap(anchor.x, anchor.y, b.stackW, state.baseHeight, b.extraTopPad, UIConstants.SNAP_THRESHOLD_PX, GetCandidateSnapWindowRects(state))
            anchor.x := snap.x, anchor.y := snap.y
        }
        if (anchor.x != prevX || anchor.y != prevY) {
            cfg.savedX := anchor.x
            cfg.savedY := anchor.y
            cfg.Write("Position", "X", anchor.x)
            cfg.Write("Position", "Y", anchor.y)
        }
    }
    UpdateHudLayout(state, anchor.x, anchor.y)
    state.currentAlpha := (state.HasOwnProp("isAutoDodged") && state.isAutoDodged) ? Min(state.baseAlpha, UIConstants.DODGE_ALPHA) : state.baseAlpha
    ApplyMicAppearance(cfg, state)
    if (!IsHudSuppressed(cfg) && cfg.ShowExtraHuds && cfg.EnableWS) {
        ApplyFreezeAppearance(cfg, state)
        ApplySceneAppearance(cfg, state)
        if (!cfg.HasOwnProp("ShowStreamHud") || cfg.ShowStreamHud) {
            ApplyStreamAppearance(cfg, state)
            ApplyBitrateAppearance(cfg, state)
        }
    }
    ApplyHudClickThroughStyle(cfg, state)
    if (IsAnyMicHudVisible(cfg) && state.isMuted)
        SetTimer state.breathTimerFn, (cfg.AggressivePulse ? UIConstants.PULSE_INTERVAL_AGGRESSIVE : UIConstants.PULSE_INTERVAL_NORMAL)

    if (isShortClick && !dragInitiated)
        HandleHudPillClick(cfg, state, hwnd)
}

WM_RBUTTONUP(state, wParam, lParam, msg, hwnd) {
    if (!IsHudHwnd(state, hwnd))
        return
    if (state.HasOwnProp("SceneGui") && IsObject(state.SceneGui) && hwnd == state.SceneGui.Hwnd
        && state.HasOwnProp("hudCfg") && IsObject(state.hudCfg)) {
        SetTimer((*) => ShowSceneSwitcherPopup(state.hudCfg, state), -1)
        return
    }
    SetTimer((*) => A_TrayMenu.Show(), -1)
}

WM_DPICHANGED(state, wParam, lParam, msg, hwnd) {
    if (!IsObject(state))
        return
    newLeft := NumGet(lParam, 0, "Int")
    newTop := NumGet(lParam, 4, "Int")
    if (IsObject(state.MicGui) && hwnd == state.MicGui.Hwnd) {
        gPad := state.HasOwnProp("micGlowPad") ? Max(0, Integer(state.micGlowPad)) : 0
        state.savedX := newLeft + gPad
        state.savedY := newTop + gPad
        UpdateHudLayout(state, state.savedX, state.savedY)
        if (state.HasOwnProp("hudCfg") && IsObject(state.hudCfg)) {
            RenderAllHudPills(state.hudCfg, state)
            ApplyHudCaptureExclusion(state.hudCfg, state)
        }
        return
    }
    if (state.HasOwnProp("SecondaryMicGui") && IsGuiValid(state.SecondaryMicGui) && hwnd == state.SecondaryMicGui.Hwnd) {
        sPad := state.HasOwnProp("secondaryMicGlowPad") ? Max(0, Integer(state.secondaryMicGlowPad)) : 0
        state.savedSecondaryX := newLeft + sPad
        state.savedSecondaryY := newTop + sPad
        if (state.HasOwnProp("hudCfg") && IsObject(state.hudCfg)) {
            ApplySecondaryMicAppearance(state.hudCfg, state)
            ApplyHudCaptureExclusion(state.hudCfg, state)
        }
    }
}

ReclampPrimaryAlertBannersToPrimary(state) {
    if (!IsSet(CaptureSafety))
        return 0
    reclamped := 0
    if (IsSet(ReflowAlertBannerStack))
        reclamped += ReflowAlertBannerStack(state, true)
    if (IsObject(state) && state.HasOwnProp("_activeVersionMismatchGui") && IsObject(state._activeVersionMismatchGui)) {
        try {
            vh := state._activeVersionMismatchGui.Hwnd
            if (vh && DllCall("user32\IsWindow", "Ptr", vh, "Int") && ClampPopupToPrimaryMonitorWorkArea(vh, 24, true))
                reclamped += 1
        }
    }
    if (CaptureSafety.ReclampMicroToastToPrimary())
        reclamped += 1
    return reclamped
}

WM_DISPLAYCHANGE(cfg, state, *) {
    if (!IsObject(state) || !IsObject(cfg))
        return
    if (IsSet(CaptureSafety) && state.HasOwnProp("savedX") && state.HasOwnProp("savedY")) {
        cPrim := CaptureSafety.ClampRectToMonitors(state.savedX, state.savedY, state.baseWidth, state.baseHeight)
        if (cPrim.clamped) {
            state.savedX := cPrim.x
            state.savedY := cPrim.y
        }
        if (state.HasOwnProp("savedSecondaryX") && state.HasOwnProp("savedSecondaryY")) {
            secW := (state.HasOwnProp("secWidth") && state.secWidth > 0) ? state.secWidth : state.baseWidth
            cSec := CaptureSafety.ClampRectToMonitors(state.savedSecondaryX, state.savedSecondaryY, secW, state.baseHeight)
            if (cSec.clamped) {
                state.savedSecondaryX := cSec.x
                state.savedSecondaryY := cSec.y
            }
        }
    }
    RefreshHudAppearance(cfg, state)
    ReclampPrimaryAlertBannersToPrimary(state)
}

ToggleHudOptionAndRebuild(cfg, state, propName, cfgSection, refreshFn, rebuildTrayFn, afterFn := "") {
    isZoomSub := (cfgSection = "Settings" && (propName = "ShowZoomChatHud" || propName = "ShowZoomRecHud"))
    if (isZoomSub) {
        curActive := (cfg.HasOwnProp("ShowZoomLayerHud") && cfg.ShowZoomLayerHud) && (!cfg.HasOwnProp(propName) || cfg.%propName%)
        nextVal := !curActive
        if (nextVal && (!cfg.HasOwnProp("ShowZoomLayerHud") || !cfg.ShowZoomLayerHud)) {
            ; Starting from Layer 2 OFF: enable only the explicitly chosen pill cleanly
            otherProp := (propName = "ShowZoomChatHud") ? "ShowZoomRecHud" : "ShowZoomChatHud"
            cfg.%otherProp% := false
            try cfg.WriteBool("Settings", otherProp, false)
        }
        cfg.%propName% := nextVal
        cfg.WriteBool(cfgSection, propName, nextVal)
        zChatNow := !cfg.HasOwnProp("ShowZoomChatHud") || cfg.ShowZoomChatHud
        zRecNow := !cfg.HasOwnProp("ShowZoomRecHud") || cfg.ShowZoomRecHud
        cfg.ShowZoomLayerHud := !!(zChatNow || zRecNow)
        try cfg.WriteBool("Settings", "ShowZoomLayerHud", cfg.ShowZoomLayerHud)
    } else {
        cfg.%propName% := !cfg.%propName%
        cfg.WriteBool(cfgSection, propName, cfg.%propName%)
        if (cfgSection = "Settings" && propName = "ShowZoomLayerHud" && cfg.ShowZoomLayerHud) {
            if ((!cfg.HasOwnProp("ShowZoomChatHud") || !cfg.ShowZoomChatHud) && (!cfg.HasOwnProp("ShowZoomRecHud") || !cfg.ShowZoomRecHud)) {
                cfg.ShowZoomChatHud := true
                cfg.ShowZoomRecHud := true
                try cfg.WriteBool("Settings", "ShowZoomChatHud", true)
                try cfg.WriteBool("Settings", "ShowZoomRecHud", true)
            }
        }
    }
    enablingExtra := cfg.%propName% && cfgSection = "Settings" && (propName = "ShowZoomLayerHud" || propName = "ShowZoomChatHud" || propName = "ShowZoomRecHud" || propName = "ShowRow2RecChatHud" || propName = "ShowRow3StudioSceneHud" || propName = "ShowFreezeHud" || propName = "ShowStreamHud")
    if (enablingExtra) {
        if (!cfg.HasOwnProp("ShowExtraHuds") || !cfg.ShowExtraHuds) {
            cfg.ShowExtraHuds := true
            try cfg.WriteBool("Settings", "ShowExtraHuds", true)
        }
    }
    if (cfgSection = "Settings" && (propName = "ShowZoomLayerHud" || propName = "ShowZoomChatHud" || propName = "ShowZoomRecHud") && cfg.HasOwnProp("ShowZoomLayerHud") && cfg.ShowZoomLayerHud) {
        if (!cfg.HasOwnProp("EnableZoom") || !cfg.EnableZoom) {
            cfg.EnableZoom := true
            try cfg.WriteBool("Settings", "EnableZoom", true)
            if (IsSet(SyncTelemetryBackendsFromConfig))
                try SyncTelemetryBackendsFromConfig(cfg, state)
        }
    }
    refreshFn.Call(cfg, state)
    rebuildTrayFn.Call(cfg, state)
    if IsObject(afterFn)
        afterFn.Call(state)
}

SetHudOpacityAndRebuild(cfg, state, val, cfgSection, refreshFn, rebuildTrayFn, effectiveAlphaFn := "", afterFn := "") {
    cfg.OpacityLevel := val
    cfg.Write(cfgSection, "OpacityLevel", val)
    if IsObject(state) {
        state.baseAlpha := val
        state.currentAlpha := IsObject(effectiveAlphaFn) ? effectiveAlphaFn.Call(state) : val
    }
    refreshFn.Call(cfg, state)
    rebuildTrayFn.Call(cfg, state)
    if IsObject(afterFn)
        afterFn.Call(state)
}

BuildSharedAppearanceSubmenus(parentMenu, cfg, state, onOpacityFn, onScaleFn, onThemeFn) {
    OpacityMenu := Menu()
    for opt in [
        { label: "Solid (100%)", val: UIConstants.OPACITY_SOLID },
        { label: "Frosted (85%)", val: UIConstants.OPACITY_FROSTED },
        { label: "Ghost (50%)", val: UIConstants.OPACITY_GHOST }
    ] {
        OpacityMenu.Add(opt.label, onOpacityFn.Bind(opt.val))
        if (cfg.OpacityLevel == opt.val)
            OpacityMenu.Check(opt.label)
    }
    parentMenu.Add("Transparency Level", OpacityMenu)

    ScaleMenu := Menu()
    for opt in [
        { label: "Tiny (x0.25)", val: 0.25 },
        { label: "Small (x0.5)", val: 0.5 },
        { label: "Normal (x1.0)", val: 1.0 },
        { label: "Medium (x1.25)", val: 1.25 },
        { label: "Large (x1.5)", val: 1.5 },
        { label: "Huge (x2.0)", val: 2.0 },
        { label: "Massive (x2.5)", val: 2.5 },
        { label: "Colossal (x3.0)", val: 3.0 },
        { label: "Gigantic (x5.0)", val: 5.0 }
    ] {
        ScaleMenu.Add(opt.label, onScaleFn.Bind(opt.val))
        if (Abs(cfg.IndicatorScale - opt.val) < 0.001)
            ScaleMenu.Check(opt.label)
    }
    parentMenu.Add("Indicator Scale", ScaleMenu)

    ThemeMenu := Menu()
    for item in [
        { label: "Follow System", mode: "System" },
        { label: "Dark Mode", mode: "Dark" },
        { label: "Light Mode", mode: "Light" }
    ] {
        ThemeMenu.Add(item.label, onThemeFn.Bind(0, item.mode))
        if (cfg.ThemeMode = item.mode)
            ThemeMenu.Check(item.label)
    }
    parentMenu.Add("App Theme", ThemeMenu)

    PresetMenu := Menu()
    for pName in GetHudColorPresetNames() {
        PresetMenu.Add(pName, SetHudColorPreset.Bind(cfg, state, pName))
        if (cfg.HudColorPreset = pName)
            PresetMenu.Check(pName)
    }
    PresetMenu.Add()
    PresetMenu.Add("Configure Custom Colors...", ConfigureCustomHudColorsUI.Bind(cfg, state))
    parentMenu.Add("HUD Color Preset", PresetMenu)
}

