; ==============================================================================
; Library: SceneFreezeMonitor.ahk
; Description: Non-blocking OBS underlying video/capture source freeze and
;              signal-loss monitor with Tier 1/2/3 detection and Primary alert.
; ==============================================================================

NormalizeFreezeMonitorMode(mode) {
    m := StrLower(Trim(String(mode)))
    if (m = "camera" || m = "cam")
        return "Camera"
    if (m = "slides" || m = "slide" || m = "capture" || m = "presentation")
        return "Slides"
    if (m = "off" || m = "disabled" || m = "none" || m = "0" || m = "false")
        return "Off"
    return "Auto"
}

GetFreezeCameraThresholdMs(cfg := "") {
    sec := (IsObject(cfg) && cfg.HasOwnProp("FreezeCameraThresholdSec") && IsInteger(cfg.FreezeCameraThresholdSec))
        ? Integer(cfg.FreezeCameraThresholdSec) : 6
    return Max(4, Min(15, sec)) * 1000
}

GetFreezeSlidesThresholdMs(cfg := "") {
    ms := (IsObject(cfg) && cfg.HasOwnProp("FreezeSlidesThresholdMs") && IsInteger(cfg.FreezeSlidesThresholdMs))
        ? Integer(cfg.FreezeSlidesThresholdMs) : 2500
    return Max(2000, Min(10000, ms))
}

_SanitizeStaticAllowedEntry(sourceName) {
    s := Trim(String(sourceName))
    s := StrReplace(s, "|", " ")
    return Trim(s)
}

ParseFreezeStaticAllowedList(rawList) {
    out := []
    seen := Map()
    raw := Trim(String(rawList))
    if (raw = "")
        return out
    for _, part in StrSplit(raw, "|") {
        clean := Trim(part)
        if (clean = "")
            continue
        low := StrLower(clean)
        if (!seen.Has(low)) {
            seen[low] := true
            out.Push(clean)
        }
    }
    return out
}

IsFreezeSourceStaticAllowed(cfg, sourceName) {
    if (!IsObject(cfg) || !cfg.HasOwnProp("FreezeStaticAllowedSources"))
        return false
    target := StrLower(Trim(String(sourceName)))
    if (target = "")
        return false
    for _, entry in ParseFreezeStaticAllowedList(cfg.FreezeStaticAllowedSources) {
        if (StrLower(entry) = target)
            return true
    }
    return false
}

AddFreezeStaticAllowedSource(cfg, sourceName) {
    if (!IsObject(cfg))
        return false
    clean := _SanitizeStaticAllowedEntry(sourceName)
    if (clean = "")
        return false
    list := cfg.HasOwnProp("FreezeStaticAllowedSources") ? ParseFreezeStaticAllowedList(cfg.FreezeStaticAllowedSources) : []
    low := StrLower(clean)
    exists := false
    for _, item in list {
        if (StrLower(item) = low) {
            exists := true
            break
        }
    }
    if (!exists)
        list.Push(clean)
    joined := ""
    for idx, item in list
        joined .= (idx > 1 ? "|" : "") item
    cfg.FreezeStaticAllowedSources := joined
    if (cfg.HasMethod("Write"))
        cfg.Write("Settings", "FreezeStaticAllowedSources", joined)
    return true
}

ClearFreezeStaticAllowedSources(cfg) {
    if (!IsObject(cfg))
        return false
    cfg.FreezeStaticAllowedSources := ""
    if (cfg.HasMethod("Write"))
        cfg.Write("Settings", "FreezeStaticAllowedSources", "")
    return true
}

_HasSlideOrCaptureCardKeyword(sourceName := "", sceneName := "") {
    hay := StrLower(Trim(String(sourceName)) " " Trim(String(sceneName)))
    if (hay = "")
        return false
    static keywords := [
        "slide", "ppt", "powerpoint", "presentation", "hdmi", "capture",
        "laptop", "deck", "screen", "display", "elgato", "avermedia",
        "magewell", "blackmagic", "decklink", "usb video", "keynote", "canva",
        "smartboard", "smart board", "whiteboard", "board", "projector",
        "mirror", "share", "camlink", "cam link", "usb3", "ndi", "ipad",
        "tablet", "lectern", "podium", "stage"
    ]
    for _, kw in keywords {
        if (InStr(hay, kw))
            return true
    }
    return false
}

ClassifyFreezeSourceKind(inputKind, sourceName := "", sceneName := "", cfg := "") {
    kd := StrLower(Trim(String(inputKind)))
    if (kd = "dshow_input" || kd = "v4l2_input" || kd = "av_capture_input_v2" || kd = "av_capture_input") {
        if (IsFreezeSourceStaticAllowed(cfg, sourceName) || _HasSlideOrCaptureCardKeyword(sourceName, sceneName))
            return "slides"
        return "camera"
    }
    if (kd = "monitor_capture" || kd = "window_capture" || kd = "game_capture"
        || kd = "mac_screen_capture" || kd = "xshm_input" || kd = "xcomposite_input"
        || kd = "pipewire-screen-capture-source" || kd = "display_capture")
        return "slides"
    if (kd = "ffmpeg_source" || kd = "vlc_source")
        return "media"
    return ""
}

_IsSceneItemTransformCollapsed(item) {
    if (!IsObject(item) || !item.Has("sceneItemTransform"))
        return false
    tr := item["sceneItemTransform"]
    if !(tr is Map)
        return false
    if (tr.Has("width") && tr.Has("height")) {
        try {
            if (Float(tr["width"]) <= 0.5 || Float(tr["height"]) <= 0.5)
                return true
        }
    }
    if (tr.Has("scaleX") && tr.Has("scaleY")) {
        try {
            if (Abs(Float(tr["scaleX"])) <= 0.001 || Abs(Float(tr["scaleY"])) <= 0.001)
                return true
        }
    }
    return false
}

; Pure selector over OBS GetSceneItemList items: skips hidden items, overlays
; (text/image/color/browser/audio), and ranks camera > slides > media (or slides > media > camera in Slides mode).
SelectFreezeTargetFromSceneItems(items, sceneName := "", mode := "Auto", cfg := "") {
    if !(items is Array)
        return ""
    preferSlides := (NormalizeFreezeMonitorMode(mode) = "Slides")
    best := ""
    bestRank := 99
    secSlides := ""
    nested := []
    for _, item in items {
        if !(item is Map)
            continue
        enabled := item.Has("sceneItemEnabled") ? !!item["sceneItemEnabled"] : true
        if (!enabled)
            continue
        srcName := item.Has("sourceName") ? Trim(String(item["sourceName"])) : ""
        srcType := item.Has("sourceType") ? Trim(String(item["sourceType"])) : ""
        inKind := item.Has("inputKind") ? Trim(String(item["inputKind"])) : ""
        isGrp := item.Has("isGroup") ? !!item["isGroup"] : false
        if (isGrp || srcType = "OBS_SOURCE_TYPE_SCENE") {
            if (srcName != "")
                nested.Push({ name: srcName, isGroup: isGrp })
            continue
        }
        fKind := ClassifyFreezeSourceKind(inKind, srcName, sceneName, cfg)
        if (fKind = "" || srcName = "")
            continue
        if (preferSlides)
            rank := (fKind = "slides") ? 1 : ((fKind = "media") ? 2 : 3)
        else
            rank := (fKind = "camera") ? 1 : ((fKind = "slides") ? 2 : 3)
        collapsed := _IsSceneItemTransformCollapsed(item)
        candObj := {
            name: srcName,
            kind: fKind,
            inputKind: StrLower(inKind),
            scene: sceneName,
            collapsed: collapsed,
            rank: rank
        }
        if (fKind = "slides" && !IsObject(secSlides))
            secSlides := candObj
        if (rank < bestRank) {
            bestRank := rank
            best := candObj
        }
    }
    secondaryTarget := (IsObject(best) && best.kind != "slides" && IsObject(secSlides)) ? secSlides : ""
    return { target: best, secondaryTarget: secondaryTarget, nested: nested }
}

EnsureFreezeState(state) {
    if (!IsObject(state))
        return ""
    if (!state.HasOwnProp("sceneFreezeState"))
        state.sceneFreezeState := "ok"
    if (!state.HasOwnProp("sceneFreezeSource"))
        state.sceneFreezeSource := ""
    if (!state.HasOwnProp("sceneFreezeReason"))
        state.sceneFreezeReason := ""
    if (!state.HasOwnProp("sceneFreezeSinceMs"))
        state.sceneFreezeSinceMs := 0
    if (!state.HasOwnProp("_freezeState") || !IsObject(state._freezeState)) {
        state._freezeState := {
            sourceName: "",
            sourceKind: "",
            prevObsLuma: "",
            prevLocalLuma: "",
            lastObsVariance: 99.0,
            lastFrameChangeTick: 0,
            flatStreak: 0,
            corruptStreak: 0,
            failStreak: 0,
            motionStreak: 0,
            camFreezeSince: 0,
            slidesFreezeSince: 0,
            secSourceName: "",
            secPrevObsLuma: "",
            secSlidesFreezeSince: 0,
            secMotionStreak: 0,
            lastStimulusTick: 0,
            lastStimulusType: "",
            slideAdvanceTicks: [],
            remoteSlideTicks: [],
            lastRemoteHash: "",
            remoteDeviceHashes: Map(),
            localChangeStreak: 0,
            flatPollsSinceStimulus: 0,
            pollInFlight: false,
            pollSeq: 0,
            crawlCtx: "",
            cachedScene: "",
            cachedBestTarget: "",
            cachedSecondaryTarget: "",
            cachedCrawlCount: 0,
            dismissedKey: "",
            dismissedSource: "",
            dismissCooldownUntil: 0,
            activeGui: ""
        }
    }
    return state._freezeState
}

_ComputeLumaSamplesFromBgraPtr(scan0, stride, w, h, step := 2) {
    if (!scan0 || w <= 0 || h <= 0)
        return ""
    cols := Max(1, (w + step - 1) // step)
    rows := Max(1, (h + step - 1) // step)
    count := cols * rows
    out := Buffer(count, 0)
    sum := 0.0
    sumSq := 0.0
    idx := 0
    y := 0
    while (y < h) {
        rowPtr := scan0 + (y * stride)
        x := 0
        while (x < w) {
            px := NumGet(rowPtr + (x * 4), 0, "UInt")
            b := px & 0xFF
            g := (px >> 8) & 0xFF
            r := (px >> 16) & 0xFF
            luma := (77 * r + 150 * g + 29 * b) >> 8
            NumPut("UChar", luma, out, idx)
            sum += luma
            sumSq += (luma * luma)
            idx += 1
            x += step
        }
        y += step
    }
    mean := sum / Max(1, idx)
    variance := Max(0.0, (sumSq / Max(1, idx)) - (mean * mean))
    return { samples: out, count: idx, mean: mean, variance: variance }
}

AnalyzeBgraFrameCorruption(scan0, stride, w, h) {
    if (!scan0 || stride <= 0 || w < 16 || h < 16)
        return { detected: false, reason: "", score: 0.0 }

    ; 1) SMPTE / EBU Vertical Color Bars ("Rainbow Screen") in main upper stripe region
    yStart := Floor(h * 0.10)
    yEnd := Max(yStart + 4, Floor(h * 0.60))
    yStep := Max(1, (yEnd - yStart) // 16)
    xStep := Max(1, w // 48)

    colsData := []
    totalCols := 0
    uniformCols := 0
    x := 0
    while (x < w) {
        sumR := 0.0, sumG := 0.0, sumB := 0.0, nRows := 0
        y := yStart
        while (y < yEnd) {
            px := NumGet(scan0 + (y * stride) + (x * 4), 0, "UInt")
            sumB += (px & 0xFF)
            sumG += ((px >> 8) & 0xFF)
            sumR += ((px >> 16) & 0xFF)
            nRows += 1
            y += yStep
        }
        if (nRows > 0) {
            mR := sumR / nRows, mG := sumG / nRows, mB := sumB / nRows
            madSum := 0.0
            y := yStart
            while (y < yEnd) {
                px := NumGet(scan0 + (y * stride) + (x * 4), 0, "UInt")
                madSum += Abs(((px >> 16) & 0xFF) - mR) + Abs(((px >> 8) & 0xFF) - mG) + Abs((px & 0xFF) - mB)
                y += yStep
            }
            colMad := madSum / nRows
            isUnif := (colMad < 15.0)
            if (isUnif)
                uniformCols += 1
            maxC := Max(mR, mG, mB), minC := Min(mR, mG, mB), chroma := maxC - minC
            sat := (maxC > 0.5) ? (chroma / maxC) : 0.0
            hueId := -1
            if (isUnif && sat >= 0.45 && maxC >= 80.0) {
                if (mR >= mG && mR >= mB)
                    hueId := ((mG - mB) > chroma * 0.45) ? 1 : (((mB - mG) > chroma * 0.45) ? 5 : 0)
                else if (mG >= mR && mG >= mB)
                    hueId := ((mR - mB) > chroma * 0.45) ? 1 : (((mB - mR) > chroma * 0.45) ? 3 : 2)
                else
                    hueId := ((mR - mG) > chroma * 0.45) ? 5 : (((mG - mR) > chroma * 0.45) ? 3 : 4)
            } else if (isUnif && maxC >= 165.0 && sat < 0.25) {
                hueId := 7
            }
            colsData.Push({ u: isUnif, r: mR, g: mG, b: mB, h: hueId })
            totalCols += 1
        }
        x += xStep
    }

    if (totalCols >= 12) {
        runs := []
        cur := ""
        for _, c in colsData {
            if (!c.u || c.h < 0) {
                if (IsObject(cur))
                    runs.Push(cur), cur := ""
                continue
            }
            if (IsObject(cur) && (Abs(c.r - cur.r) + Abs(c.g - cur.g) + Abs(c.b - cur.b) < 42.0)) {
                cur.cols += 1
            } else {
                if (IsObject(cur))
                    runs.Push(cur)
                cur := { cols: 1, r: c.r, g: c.g, b: c.b, h: c.h }
            }
        }
        if (IsObject(cur))
            runs.Push(cur)

        minBarCols := Max(2, Floor(totalCols * 0.05))
        maxBarCols := Ceil(totalCols * 0.28)
        barCols := 0
        distinctHues := Map()
        neutralsUsed := 0
        prevStripe := ""
        sharpEdges := 0
        for _, rn in runs {
            if (rn.cols < minBarCols || rn.cols > maxBarCols) {
                prevStripe := ""
                continue
            }
            if (rn.h = 7) {
                if (neutralsUsed >= 1) {
                    prevStripe := ""
                    continue
                }
                neutralsUsed += 1
            } else {
                distinctHues[rn.h] := true
            }
            barCols += rn.cols
            if (IsObject(prevStripe)) {
                delta := Abs(rn.r - prevStripe.r) + Abs(rn.g - prevStripe.g) + Abs(rn.b - prevStripe.b)
                if (delta >= 115.0 && (rn.h <= 5 || prevStripe.h <= 5))
                    sharpEdges += 1
            }
            prevStripe := rn
        }
        unifRatio := Float(uniformCols) / Float(totalCols)
        barCoverage := Float(barCols) / Float(totalCols)
        if (unifRatio >= 0.72 && barCoverage >= 0.68 && distinctHues.Count >= 4 && sharpEdges >= 4)
            return { detected: true, reason: "color_bars_detected", score: barCoverage }
    }

    ; 2) Severe Sync-Loss (Magenta/Green banding) or Chromatic Frame Tearing / Noise
    step := Max(1, Min(w, h) // 45)
    pxCount := 0, mgCount := 0, hsCount := 0
    hPairs := 0, hSharp := 0, vPairs := 0, vSharp := 0
    y := 0
    while (y < h) {
        rowPtr := scan0 + (y * stride)
        x := 0
        while (x < w) {
            px := NumGet(rowPtr + (x * 4), 0, "UInt")
            b := px & 0xFF, g := (px >> 8) & 0xFF, r := (px >> 16) & 0xFF
            pxCount += 1
            if ((r >= 195 && b >= 195 && g <= 60) || (g >= 195 && r <= 60 && b <= 60))
                mgCount += 1
            mx := Max(r, g, b), mn := Min(r, g, b)
            if (mx >= 85 && ((mx - mn) / Float(mx)) >= 0.55)
                hsCount += 1
            if (x >= step) {
                lPx := NumGet(rowPtr + ((x - step) * 4), 0, "UInt")
                lB := lPx & 0xFF, lG := (lPx >> 8) & 0xFF, lR := (lPx >> 16) & 0xFF
                hPairs += 1
                if ((Abs(r - lR) + Abs(g - lG) + Abs(b - lB)) >= 150)
                    hSharp += 1
            }
            if (y >= step) {
                uPx := NumGet(scan0 + ((y - step) * stride) + (x * 4), 0, "UInt")
                uB := uPx & 0xFF, uG := (uPx >> 8) & 0xFF, uR := (uPx >> 16) & 0xFF
                vPairs += 1
                if ((Abs(r - uR) + Abs(g - uG) + Abs(b - uB)) >= 150)
                    vSharp += 1
            }
            x += step
        }
        y += step
    }
    if (pxCount > 0) {
        mgRatio := Float(mgCount) / Float(pxCount)
        vRatio := (vPairs > 0) ? (Float(vSharp) / Float(vPairs)) : 0.0
        hRatio := (hPairs > 0) ? (Float(hSharp) / Float(hPairs)) : 0.0
        hsRatio := Float(hsCount) / Float(pxCount)
        if ((mgRatio >= 0.62 && vRatio >= 0.22) || (mgRatio >= 0.78 && (vSharp >= 2 || hSharp >= 2)))
            return { detected: true, reason: "signal_corrupted", score: mgRatio }
        if (hRatio >= 0.72 && vRatio >= 0.72 && hsRatio >= 0.50)
            return { detected: true, reason: "signal_corrupted", score: (hRatio + vRatio) / 2.0 }
    }
    return { detected: false, reason: "", score: 0.0 }
}

ComputeLumaMad(bufA, bufB) {
    if !(bufA is Buffer) || !(bufB is Buffer)
        return -1.0
    len := Min(bufA.Size, bufB.Size)
    if (len <= 0)
        return -1.0
    diffSum := 0
    ptrA := bufA.Ptr
    ptrB := bufB.Ptr
    Loop len {
        off := A_Index - 1
        d := Abs(NumGet(ptrA + off, 0, "UChar") - NumGet(ptrB + off, 0, "UChar"))
        diffSum += d
    }
    return Float(diffSum) / Float(len)
}

ComputeLumaHashString(lumaObj) {
    if (!IsObject(lumaObj) || !lumaObj.HasOwnProp("samples") || !(lumaObj.samples is Buffer))
        return ""
    buf := lumaObj.samples
    h := 2166136261
    ptr := buf.Ptr
    len := buf.Size
    step := Max(1, len // 256)
    i := 0
    while (i < len) {
        b := NumGet(ptr + i, 0, "UChar")
        h := ((h ^ (b >> 2)) * 16777619) & 0xFFFFFFFF
        i += step
    }
    return Format("{:08X}", h)
}

DecodeBase64PngToLuma(b64DataUri, maxW := 160, maxH := 90) {
    s := Trim(String(b64DataUri))
    if (s = "")
        return ""
    commaPos := InStr(s, ",")
    if (commaPos > 0 && commaPos <= 64 && InStr(SubStr(s, 1, commaPos), "base64"))
        s := SubStr(s, commaPos + 1)
    s := RegExReplace(s, "\s+", "")
    if (s = "")
        return ""

    if (IsSet(Gdip) && !Gdip._token)
        Gdip.Startup()

    binLen := 0
    if (!DllCall("Crypt32\CryptStringToBinaryW", "WStr", s, "UInt", StrLen(s), "UInt", 1, "Ptr", 0, "UInt*", &binLen, "Ptr", 0, "Ptr", 0) || binLen <= 0)
        return ""
    rawBuf := Buffer(binLen, 0)
    if (!DllCall("Crypt32\CryptStringToBinaryW", "WStr", s, "UInt", StrLen(s), "UInt", 1, "Ptr", rawBuf.Ptr, "UInt*", &binLen, "Ptr", 0, "Ptr", 0))
        return ""

    pStream := DllCall("Shlwapi\SHCreateMemStream", "Ptr", rawBuf.Ptr, "UInt", binLen, "Ptr")
    if (!pStream)
        return ""
    pBitmap := 0
    locked := false
    bd := Buffer(A_PtrSize == 8 ? 32 : 24, 0)
    try {
        if (DllCall("gdiplus\GdipCreateBitmapFromStream", "Ptr", pStream, "Ptr*", &pBitmap) != 0 || !pBitmap)
            return ""
        w := 0, h := 0
        DllCall("gdiplus\GdipGetImageWidth", "Ptr", pBitmap, "UInt*", &w)
        DllCall("gdiplus\GdipGetImageHeight", "Ptr", pBitmap, "UInt*", &h)
        if (w <= 0 || h <= 0)
            return ""
        rc := Buffer(16, 0)
        NumPut("Int", 0, "Int", 0, "Int", w, "Int", h, rc)
        ; PixelFormat32bppARGB = 0x26200A
        if (DllCall("gdiplus\GdipBitmapLockBits", "Ptr", pBitmap, "Ptr", rc, "UInt", 1, "Int", 0x26200A, "Ptr", bd) != 0)
            return ""
        locked := true
        stride := NumGet(bd, 8, "Int")
        scan0 := NumGet(bd, 16, "Ptr")
        step := Max(1, Max(w // maxW, h // maxH) * 2)
        res := _ComputeLumaSamplesFromBgraPtr(scan0, stride, w, h, step)
        if (IsObject(res))
            res.corruption := AnalyzeBgraFrameCorruption(scan0, stride, w, h)
        return res
    } finally {
        if (locked && pBitmap)
            try DllCall("gdiplus\GdipBitmapUnlockBits", "Ptr", pBitmap, "Ptr", bd)
        if (pBitmap)
            try DllCall("gdiplus\GdipDisposeImage", "Ptr", pBitmap)
        if (pStream)
            try ObjRelease(pStream)
    }
}

_GetLocalSlideCaptureRect() {
    cnt := 1
    try cnt := MonitorGetCount()
    prim := 1
    try prim := MonitorGetPrimary()
    targetMon := prim
    if (cnt > 1) {
        Loop cnt {
            if (A_Index != prim) {
                targetMon := A_Index
                break
            }
        }
    }
    mL := 0, mT := 0, mR := A_ScreenWidth, mB := A_ScreenHeight
    try MonitorGet(targetMon, &mL, &mT, &mR, &mB)
    rawH := Max(1, mB - mT)
    cropH := (rawH > 96) ? (rawH - 48) : rawH
    return { x: mL, y: mT, w: Max(1, mR - mL), h: cropH }
}

CaptureLocalDesktopLuma(targetW := 160, targetH := 90) {
    rc := _GetLocalSlideCaptureRect()
    hdcScreen := 0
    hdcMem := 0
    hbm := 0
    obm := 0
    pBits := 0
    try {
        hdcScreen := DllCall("GetDC", "Ptr", 0, "Ptr")
        if (!hdcScreen)
            return ""
        hdcMem := DllCall("CreateCompatibleDC", "Ptr", hdcScreen, "Ptr")
        if (!hdcMem)
            return ""
        bi := Buffer(40, 0)
        NumPut("UInt", 40, bi, 0)
        NumPut("Int", targetW, bi, 4)
        NumPut("Int", -targetH, bi, 8)
        NumPut("UShort", 1, bi, 12)
        NumPut("UShort", 32, bi, 14)
        NumPut("UInt", 0, bi, 16)
        hbm := DllCall("CreateDIBSection", "Ptr", hdcMem, "Ptr", bi, "UInt", 0, "Ptr*", &pBits, "Ptr", 0, "UInt", 0, "Ptr")
        if (!hbm || !pBits)
            return ""
        obm := DllCall("SelectObject", "Ptr", hdcMem, "Ptr", hbm, "Ptr")
        DllCall("SetStretchBltMode", "Ptr", hdcMem, "Int", 3)
        okBlt := DllCall("StretchBlt", "Ptr", hdcMem, "Int", 0, "Int", 0, "Int", targetW, "Int", targetH,
            "Ptr", hdcScreen, "Int", rc.x, "Int", rc.y, "Int", rc.w, "Int", rc.h, "UInt", 0x00CC0020)
        if (!okBlt)
            return ""
        return _ComputeLumaSamplesFromBgraPtr(pBits, targetW * 4, targetW, targetH, 2)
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

NotifyFreezeMonitorSlideAdvance(state, nowTick := "") {
    fst := EnsureFreezeState(state)
    if (!IsObject(fst))
        return false
    t := (nowTick != "") ? Integer(nowTick) : A_TickCount
    fst.lastStimulusTick := t
    fst.lastStimulusType := "local_slide_key"
    fst.slideAdvanceTicks.Push(t)
    while (fst.slideAdvanceTicks.Length > 0 && (t - fst.slideAdvanceTicks[1]) > 15000)
        fst.slideAdvanceTicks.RemoveAt(1)
    return true
}

RecordRemotePresentationPulse(state, cfg, deviceId, screenHash := "", slideAdvance := false, ts := 0, nowTick := "") {
    fst := EnsureFreezeState(state)
    if (!IsObject(fst))
        return false
    t := (nowTick != "") ? Integer(nowTick) : A_TickCount
    cleanHash := Trim(String(screenHash))
    devKey := (Trim(String(deviceId)) != "") ? StrLower(Trim(String(deviceId))) : "_default"
    if (!fst.HasOwnProp("remoteDeviceHashes") || !(fst.remoteDeviceHashes is Map))
        fst.remoteDeviceHashes := Map()
    changed := false
    if (cleanHash != "") {
        prevDevHash := fst.remoteDeviceHashes.Has(devKey) ? fst.remoteDeviceHashes[devKey] : ""
        if (prevDevHash != "" && cleanHash != prevDevHash)
            changed := true
        fst.remoteDeviceHashes[devKey] := cleanHash
        fst.lastRemoteHash := cleanHash
    }
    if (slideAdvance) {
        fst.remoteSlideTicks.Push(t)
        while (fst.remoteSlideTicks.Length > 0 && (t - fst.remoteSlideTicks[1]) > 15000)
            fst.remoteSlideTicks.RemoveAt(1)
        changed := true ; #11: single decisive slide-advance pulse triggers correlation immediately
    }
    if (changed) {
        if (!slideAdvance && fst.HasOwnProp("dismissCooldownUntil") && fst.dismissCooldownUntil > t)
            return true
        fst.lastStimulusTick := t
        fst.lastStimulusType := slideAdvance ? "remote_slide_pulse" : "remote_hash_pulse"
        fst.flatPollsSinceStimulus := 0
    }
    return true
}

DismissSceneFreezeAlert(cfg, state, cooldownMs := 30000, nowTick := "") {
    fst := EnsureFreezeState(state)
    if (!IsObject(fst))
        return false
    t := (nowTick != "") ? Integer(nowTick) : A_TickCount
    curSrc := state.HasOwnProp("sceneFreezeSource") ? Trim(String(state.sceneFreezeSource)) : ""
    curSt := state.HasOwnProp("sceneFreezeState") ? String(state.sceneFreezeState) : "ok"
    curReason := state.HasOwnProp("sceneFreezeReason") ? String(state.sceneFreezeReason) : ""
    fst.dismissedKey := curSt "|" curSrc "|" curReason
    fst.dismissedSource := curSrc
    fst.dismissCooldownUntil := (curSrc != "" && cooldownMs > 0) ? (t + Integer(cooldownMs)) : 0
    fst.lastStimulusTick := 0
    fst.lastStimulusType := ""
    fst.remoteSlideTicks := []
    fst.slideAdvanceTicks := []
    fst.slidesFreezeSince := 0
    fst.secSlidesFreezeSince := 0
    fst.camFreezeSince := 0
    fst.flatPollsSinceStimulus := 0
    fst.localChangeStreak := 0
    wasBad := (curSt != "ok")
    state.sceneFreezeState := "ok"
    state.sceneFreezeSource := ""
    state.sceneFreezeReason := ""
    state.sceneFreezeSinceMs := 0
    HideSceneFreezeBanner(state)
    if (wasBad)
        _BroadcastSceneFreezeChange(cfg, state)
    return true
}

_ClearFreezeStateToOk(cfg, state, fst, notify := true) {
    wasBad := (state.sceneFreezeState != "ok")
    state.sceneFreezeState := "ok"
    state.sceneFreezeSource := ""
    state.sceneFreezeReason := ""
    state.sceneFreezeSinceMs := 0
    fst.flatStreak := 0
    fst.corruptStreak := 0
    fst.failStreak := 0
    fst.camFreezeSince := 0
    fst.slidesFreezeSince := 0
    fst.lastStimulusTick := 0
    fst.lastStimulusType := ""
    fst.localChangeStreak := 0
    fst.flatPollsSinceStimulus := 0
    fst.dismissedKey := ""
    HideSceneFreezeBanner(state)
    if (wasBad && notify)
        _BroadcastSceneFreezeChange(cfg, state)
}

_SetSceneFreezeAlertState(cfg, state, fst, alertState, sourceName, reason, nowTick) {
    changed := (state.sceneFreezeState != alertState || state.sceneFreezeSource != sourceName || state.sceneFreezeReason != reason)
    if (changed) {
        state.sceneFreezeState := alertState
        state.sceneFreezeSource := sourceName
        state.sceneFreezeReason := reason
        state.sceneFreezeSinceMs := nowTick
        if (IsSet(DiagnosticLogger))
            try DiagnosticLogger.RecordBreadcrumb("FreezeMonitor", alertState, sourceName " reason=" reason)
        if (IsSet(SessionTimeline) && (cfg is Config)) {
            tlPrefix := (alertState = "disconnected") ? "Signal lost: " : ((alertState = "corrupted") ? "Feed corrupted: " : "Feed frozen: ")
            try SessionTimeline.Record("Alert", tlPrefix sourceName " (" reason ")", state, "", -1, "", true)
        }
        if (IsSet(RecordAutoFaultChapterIfEnabled) && (alertState = "frozen" || alertState = "corrupted"))
            try RecordAutoFaultChapterIfEnabled(cfg, state, (alertState = "corrupted" ? "Feed Corrupted" : "Feed Frozen"), false)
        _BroadcastSceneFreezeChange(cfg, state)
    }
    if (!IsSet(g_IsTestMode) || !g_IsTestMode) {
        key := alertState "|" sourceName "|" reason
        if (fst.dismissedKey != key)
            ShowSceneFreezeBanner(cfg, state, alertState, sourceName, reason)
    }
}

_BroadcastSceneFreezeChange(cfg, state) {
    if (IsSet(HostBridgeBroadcastMuteState))
        try HostBridgeBroadcastMuteState(cfg, state)
    if (IsSet(BroadcastHostRelayDirectorState))
        try BroadcastHostRelayDirectorState(cfg, state)
    if (IsSet(BroadcastHostRelayMuteState))
        try BroadcastHostRelayMuteState(cfg, state)
}

EvaluateSceneFreezeSample(cfg, state, sample, nowTick := "") {
    fst := EnsureFreezeState(state)
    if (!IsObject(fst))
        return "ok"
    t := (nowTick != "") ? Integer(nowTick) : A_TickCount
    enabled := (!IsObject(cfg) || !cfg.HasOwnProp("FreezeMonitorEnabled")) ? true : !!cfg.FreezeMonitorEnabled
    mode := NormalizeFreezeMonitorMode((IsObject(cfg) && cfg.HasOwnProp("FreezeMonitorMode")) ? cfg.FreezeMonitorMode : "Auto")
    if (!enabled || mode = "Off") {
        fst.prevObsLuma := ""
        _ClearFreezeStateToOk(cfg, state, fst, true)
        return "ok"
    }

    srcName := (IsObject(sample) && sample.HasOwnProp("sourceName")) ? Trim(String(sample.sourceName)) : ""
    srcKind := (IsObject(sample) && sample.HasOwnProp("sourceKind")) ? StrLower(Trim(String(sample.sourceKind))) : ""
    if (IsFreezeSourceStaticAllowed(cfg, srcName))
        srcKind := "slides"
    if (srcName != "" && fst.sourceName != srcName) {
        if (state.HasOwnProp("sceneFreezeState") && state.sceneFreezeState != "ok")
            _ClearFreezeStateToOk(cfg, state, fst, true)
        fst.sourceName := srcName
        fst.sourceKind := srcKind
        fst.prevObsLuma := ""
        fst.prevLocalLuma := ""
        fst.lastFrameChangeTick := t
        fst.flatStreak := 0
        fst.corruptStreak := 0
        fst.failStreak := 0
        fst.camFreezeSince := 0
        fst.slidesFreezeSince := 0
        fst.lastStimulusTick := 0
        fst.lastStimulusType := ""
        fst.localChangeStreak := 0
        fst.flatPollsSinceStimulus := 0
        fst.dismissedKey := ""
        fst.dismissedSource := ""
        fst.dismissCooldownUntil := 0
    }

    obsOk := (IsObject(sample) && sample.HasOwnProp("obsOk")) ? !!sample.obsOk : true
    collapsed := (IsObject(sample) && sample.HasOwnProp("transformCollapsed")) ? !!sample.transformCollapsed : false
    devActive := (IsObject(sample) && sample.HasOwnProp("deviceActive")) ? !!sample.deviceActive : true
    mediaErr := (IsObject(sample) && sample.HasOwnProp("mediaStoppedUnexpected")) ? !!sample.mediaStoppedUnexpected : false

    if (collapsed) {
        _SetSceneFreezeAlertState(cfg, state, fst, "disconnected", srcName, "transform_collapsed", t)
        return state.sceneFreezeState
    }
    if (!devActive) {
        _SetSceneFreezeAlertState(cfg, state, fst, "disconnected", srcName, "device_inactive", t)
        return state.sceneFreezeState
    }
    if (mediaErr) {
        _SetSceneFreezeAlertState(cfg, state, fst, "disconnected", srcName, "media_error", t)
        return state.sceneFreezeState
    }
    if (!obsOk) {
        fst.failStreak += 1
        if (fst.failStreak >= 2) {
            _SetSceneFreezeAlertState(cfg, state, fst, "disconnected", srcName, "screenshot_unavailable", t)
        }
        return state.sceneFreezeState
    }
    fst.failStreak := 0

    obsLuma := (IsObject(sample) && sample.HasOwnProp("obsLuma")) ? sample.obsLuma : ""
    if (!IsObject(obsLuma) || !obsLuma.HasOwnProp("samples"))
        return state.sceneFreezeState

    variance := obsLuma.HasOwnProp("variance") ? Float(obsLuma.variance) : 99.0
    fst.lastObsVariance := variance
    if (variance < 4.0) {
        fst.flatStreak += 1
        fst.corruptStreak := 0
        fst.camFreezeSince := 0
        fst.slidesFreezeSince := 0
        fst.prevObsLuma := obsLuma.samples
        if (fst.flatStreak >= 2)
            _SetSceneFreezeAlertState(cfg, state, fst, "disconnected", srcName, "flat_signal", t)
        return state.sceneFreezeState
    }
    fst.flatStreak := 0

    ; Tier 1.5 (All Capture/Video Sources incl. HDMI Slides): Signal corruption / color bars
    corruptObj := (IsObject(sample) && sample.HasOwnProp("corruption") && IsObject(sample.corruption))
        ? sample.corruption
        : (obsLuma.HasOwnProp("corruption") && IsObject(obsLuma.corruption) ? obsLuma.corruption : "")
    if (IsObject(corruptObj) && corruptObj.HasOwnProp("detected") && corruptObj.detected) {
        fst.corruptStreak += 1
        fst.camFreezeSince := 0
        fst.slidesFreezeSince := 0
        fst.prevObsLuma := obsLuma.samples
        cReason := (corruptObj.HasOwnProp("reason") && corruptObj.reason != "") ? String(corruptObj.reason) : "signal_corrupted"
        if (fst.corruptStreak >= 2)
            _SetSceneFreezeAlertState(cfg, state, fst, "corrupted", srcName, cReason, t)
        return state.sceneFreezeState
    }
    fst.corruptStreak := 0
    if (state.sceneFreezeState = "corrupted")
        _ClearFreezeStateToOk(cfg, state, fst, true)

    obsMad := IsObject(fst.prevObsLuma) ? ComputeLumaMad(fst.prevObsLuma, obsLuma.samples) : -1.0
    fst.prevObsLuma := obsLuma.samples

    if (obsMad < 0) {
        if (fst.lastFrameChangeTick == 0)
            fst.lastFrameChangeTick := t
        return state.sceneFreezeState
    }

    ; #4 Freeze Filter Alert Interlock: when OBS Freeze Filter is intentionally enabled,
    ; suppress Tier 2/3 MAD==0 false-positive "frozen" alerts while keeping Tier 1/1.5 active!
    if (state.HasOwnProp("freezeFilterEnabled") && state.freezeFilterEnabled) {
        fst.camFreezeSince := 0
        fst.slidesFreezeSince := 0
        if (state.sceneFreezeState = "frozen")
            _ClearFreezeStateToOk(cfg, state, fst, true)
        return state.sceneFreezeState
    }

    ; Noise-resilient motion deadband (#11):
    ; - Capture-card / MJPEG quantization noise <= 0.85 MAD still counts as frozen.
    ; - Require 2 consecutive moving frames (> 0.85) OR single strong motion (>= 2.5) to auto-clear.
    if (!fst.HasOwnProp("motionStreak"))
        fst.motionStreak := 0
    if (obsMad > 0.85) {
        fst.motionStreak += 1
        if (obsMad >= 2.5 || fst.motionStreak >= 2) {
            fst.lastFrameChangeTick := t
            fst.motionStreak := 0
            _ClearFreezeStateToOk(cfg, state, fst, true)
            return "ok"
        }
        return state.sceneFreezeState
    }
    fst.motionStreak := 0

    ; #1 Static-OK Enforcement: sources explicitly marked "Mark as Slides (Static OK)"
    ; suppress Tier 2/3 frozen false alarms while keeping Tier 1 (disconnected) and Tier 1.5 (corrupted) 100% active.
    if (IsFreezeSourceStaticAllowed(cfg, srcName)) {
        fst.camFreezeSince := 0
        fst.slidesFreezeSince := 0
        fst.flatPollsSinceStimulus := 0
        if (state.sceneFreezeState = "frozen")
            _ClearFreezeStateToOk(cfg, state, fst, true)
        return state.sceneFreezeState
    }

    ; #1 Post-Dismiss Cooldown: prevent immediate re-trigger on unchanged slide after operator clicks Dismiss
    if (fst.HasOwnProp("dismissCooldownUntil") && fst.dismissCooldownUntil > t
        && fst.HasOwnProp("dismissedSource") && fst.dismissedSource != "" && StrLower(fst.dismissedSource) = StrLower(srcName)) {
        fst.camFreezeSince := 0
        fst.slidesFreezeSince := 0
        fst.flatPollsSinceStimulus := 0
        return state.sceneFreezeState
    }

    ; Media playback sources (ffmpeg_source / vlc_source) are Tier 1 health-only
    ; (error / collapsed / flat signal) and must never trip Camera MAD==0 freeze alarms.
    if (srcKind = "media") {
        fst.camFreezeSince := 0
        fst.slidesFreezeSince := 0
        return state.sceneFreezeState
    }

    ; Determine Tier mode cleanly
    effMode := (mode = "Auto") ? ((srcKind = "slides") ? "Slides" : "Camera") : mode

    if (effMode = "Camera") {
        fst.slidesFreezeSince := 0
        if (fst.camFreezeSince == 0)
            fst.camFreezeSince := (fst.lastFrameChangeTick > 0) ? fst.lastFrameChangeTick : t
        if ((t - fst.camFreezeSince) >= GetFreezeCameraThresholdMs(cfg))
            _SetSceneFreezeAlertState(cfg, state, fst, "frozen", srcName, "camera_frozen", t)
        return state.sceneFreezeState
    }

    ; Clear expired slide/pulse stimulus cleanly before evaluating Tier 3 correlation
    if (fst.lastStimulusTick > 0 && (t - fst.lastStimulusTick) > 15000) {
        fst.lastStimulusTick := 0
        fst.lastStimulusType := ""
    }

    ; Tier 3 (Slides / Capture): ONLY trigger when presenter side shows change while OBS stayed identical
    fst.camFreezeSince := 0
    stimActive := false
    stimReason := "capture_frozen"
    if (IsObject(sample) && sample.HasOwnProp("localChanged") && sample.localChanged) {
        stimActive := true
        stimReason := "local_capture_frozen"
        fst.lastStimulusTick := t
        fst.lastStimulusType := stimReason
    } else if (IsObject(sample) && sample.HasOwnProp("slideAdvance") && sample.slideAdvance) {
        stimActive := true
        stimReason := "slide_advance_frozen"
        fst.lastStimulusTick := t
        fst.lastStimulusType := stimReason
    } else if (IsObject(sample) && sample.HasOwnProp("remotePulseChanged") && sample.remotePulseChanged) {
        stimActive := true
        stimReason := "hdmi_capture_frozen"
        fst.lastStimulusTick := t
        fst.lastStimulusType := stimReason
    } else if (fst.lastStimulusTick > 0 && (t - fst.lastStimulusTick) <= 15000) {
        stimActive := true
        stimReason := (fst.lastStimulusType != "") ? fst.lastStimulusType : "capture_frozen"
    }

    if (stimActive) {
        if (!fst.HasOwnProp("flatPollsSinceStimulus"))
            fst.flatPollsSinceStimulus := 0
        fst.flatPollsSinceStimulus += 1
        if (fst.slidesFreezeSince == 0)
            fst.slidesFreezeSince := t
        minFlatPolls := (stimReason = "remote_hash_pulse") ? 2 : 1
        if (fst.flatPollsSinceStimulus >= minFlatPolls && (t - fst.slidesFreezeSince) >= GetFreezeSlidesThresholdMs(cfg))
            _SetSceneFreezeAlertState(cfg, state, fst, "frozen", srcName, stimReason, t)
    } else {
        ; Static slide with no presenter changes -> zero false alarms
        fst.slidesFreezeSince := 0
        fst.flatPollsSinceStimulus := 0
    }
    return state.sceneFreezeState
}

ShowSceneFreezeBanner(cfg, state, alertState, sourceName, reason) {
    if (IsSet(CaptureSafety) && !CaptureSafety.AreAlertsEnabled(cfg)) {
        HideSceneFreezeBanner(state)
        return false
    }
    fst := EnsureFreezeState(state)
    if (!IsObject(fst))
        return false
    isLost := (alertState = "disconnected")
    isCorrupt := (alertState = "corrupted")
    titleText := isLost ? "SIGNAL LOST" : (isCorrupt ? "FEED CORRUPTED" : "FEED FROZEN")
    accHex := isLost ? "EF4444" : (isCorrupt ? "E11D48" : "F59E0B")
    reasonLabel := _FormatFreezeReasonLabel(reason)
    bodyText := (sourceName != "" ? sourceName : "Active Scene") " — " reasonLabel

    if (IsObject(fst.activeGui)) {
        hwndOk := false
        try hwndOk := !!WinExist("ahk_id " fst.activeGui.Hwnd)
        if (hwndOk && fst.activeGui.HasOwnProp("_freezeKey") && fst.activeGui._freezeKey = (alertState "|" sourceName "|" reason)) {
            if (IsSet(VirtualDesktopHelper))
                try VirtualDesktopHelper.EnsureWindowOnCurrentDesktop(fst.activeGui.Hwnd)
            try DllCall("user32\SetWindowPos", "Ptr", fst.activeGui.Hwnd, "Ptr", -1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x0213)
            return true
        }
        HideSceneFreezeBanner(state)
    }

    fGui := ""
    try {
        fGui := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000", "PresenterSyncFreezeBanner")
        if (IsSet(ApplyWindowCaptureAffinity))
            ApplyWindowCaptureAffinity(fGui.Hwnd)
        fGui._freezeKey := alertState "|" sourceName "|" reason
        isDark := IsSet(Theme) ? Theme.IsDarkMode() : true
        bgHex := isDark ? "1E293B" : "FFFFFF"
        fgHex := isDark ? "F8FAFC" : "0F172A"
        fGui._isDark := isDark
        lay := IsSet(CaptureSafety) ? CaptureSafety.GetStandardBannerLayout() : { cardW: 480, accentW: 4, padX: 16, textW: 450 }
        fGui.BackColor := bgHex
        fGui.MarginX := 14
        fGui.MarginY := 10
        accentBar := fGui.Add("Progress", "x0 y0 w" lay.accentW " h96 Background" accHex " c" accHex, 100)
        fGui.SetFont("s9 w700", IsSet(Theme) ? Theme.UiFont : "Segoe UI")
        fGui.Add("Text", "x" lay.padX " y8 w" lay.textW " +0x80 c" accHex, titleText)
        fGui.SetFont("s10 w600", IsSet(Theme) ? Theme.UiFont : "Segoe UI")
        fGui.Add("Text", "x" lay.padX " y+2 w" lay.textW " +0x80 c" fgHex, bodyText)
        btnReset := fGui.Add("Button", "x" lay.padX " y+8 w124 h26", "Reset Source")
        btnReset.OnEvent("Click", (*) => (
            fst.dismissedKey := "",
            fst.dismissedSource := "",
            fst.dismissCooldownUntil := 0,
            IsSet(ExecuteHostResetActiveScene) ? ExecuteHostResetActiveScene(cfg, state) : false,
            HideSceneFreezeBanner(state)
        ))
        btnStaticOk := ""
        if (!isLost && !isCorrupt && sourceName != "") {
            btnStaticOk := fGui.Add("Button", "x+8 yp w178 h26", "Mark as Slides (Static OK)")
            btnStaticOk.OnEvent("Click", (*) => (
                AddFreezeStaticAllowedSource(cfg, sourceName),
                _ClearFreezeStateToOk(cfg, state, fst, true),
                HideSceneFreezeBanner(state)
            ))
        }
        btnDismiss := fGui.Add("Button", "x+8 yp w86 h26", "Dismiss")
        btnDismiss.OnEvent("Click", (*) => DismissSceneFreezeAlert(cfg, state, 30000))
        if (IsSet(Theme)) {
            Theme.RegisterControl(fGui, btnReset, "Button")
            if (IsObject(btnStaticOk))
                Theme.RegisterControl(fGui, btnStaticOk, "Button")
            Theme.RegisterControl(fGui, btnDismiss, "Button")
        }
        if (IsSet(CaptureSafety))
            CaptureSafety.FinalizeBannerCard(fGui, accentBar, lay.cardW)
        else
            fGui.Show("AutoSize NoActivate Hide")
        if (IsSet(RegisterAlertBanner)) {
            RegisterAlertBanner("scene_freeze", fGui.Hwnd, state, 30, true)
            DllCall("user32\ShowWindow", "Ptr", fGui.Hwnd, "Int", 4)
            DllCall("user32\SetWindowPos", "Ptr", fGui.Hwnd, "Ptr", -1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x0213)
            if (IsSet(CaptureSafety))
                CaptureSafety.ReclampMicroToastToPrimary()
        } else if (IsSet(ClampPopupToPrimaryMonitorWorkArea)) {
            ClampPopupToPrimaryMonitorWorkArea(fGui.Hwnd, 84, false)
            DllCall("user32\ShowWindow", "Ptr", fGui.Hwnd, "Int", 4)
            DllCall("user32\SetWindowPos", "Ptr", fGui.Hwnd, "Ptr", -1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x0213)
        } else {
            fGui.GetPos(, , &gw, &gh)
            wa := IsSet(GetPrimaryMonitorWorkArea) ? GetPrimaryMonitorWorkArea() : { left: 0, top: 0, right: A_ScreenWidth, bottom: A_ScreenHeight }
            xPos := wa.left + Round(((wa.right - wa.left) - gw) / 2)
            yPos := wa.top + 84
            fGui.Show("x" xPos " y" yPos " NoActivate")
            WinSetAlwaysOnTop(1, "ahk_id " fGui.Hwnd)
        }
        fst.activeGui := fGui
        return true
    } catch {
        if (IsObject(fGui))
            try fGui.Destroy()
        return false
    }
}

_FormatFreezeReasonLabel(reason) {
    switch reason {
        case "transform_collapsed": return "Source bounds collapsed (0x0)"
        case "device_inactive": return "Camera / capture device disconnected"
        case "media_error": return "Media playback stopped / error"
        case "screenshot_unavailable": return "No video frames from source"
        case "flat_signal": return "Solid black / uniform no-signal frame"
        case "color_bars_detected": return "Video signal corrupted — color bars / rainbow screen detected"
        case "signal_corrupted": return "Video signal corrupted — sync-loss / capture artifact detected"
        case "camera_frozen": return "Camera frame stuck (identical pixels)"
        case "local_capture_frozen": return "Display changed locally while OBS stayed frozen"
        case "slide_advance_frozen": return "Slide advanced while OBS capture stayed frozen"
        case "hdmi_capture_frozen", "remote_slide_pulse", "remote_hash_pulse":
            return "Presenter screen changed while HDMI capture stayed frozen"
        default: return "Source feed interrupted"
    }
}

HideSceneFreezeBanner(state := "", *) {
    if (!IsObject(state))
        return
    fst := state.HasOwnProp("_freezeState") ? state._freezeState : ""
    if (IsObject(fst) && fst.HasOwnProp("activeGui") && IsObject(fst.activeGui)) {
        if (IsSet(Theme))
            try Theme.UnregisterWindow(fst.activeGui)
        try fst.activeGui.Destroy()
        fst.activeGui := ""
    }
    if (IsSet(UnregisterAlertBanner))
        try UnregisterAlertBanner("scene_freeze", state)
}

StartSceneFreezeMonitor(cfg, state) {
    if (!IsObject(cfg) || !IsObject(state))
        return false
    fst := EnsureFreezeState(state)
    enabled := cfg.HasOwnProp("FreezeMonitorEnabled") ? !!cfg.FreezeMonitorEnabled : true
    mode := NormalizeFreezeMonitorMode(cfg.HasOwnProp("FreezeMonitorMode") ? cfg.FreezeMonitorMode : "Auto")
    if (!enabled || mode = "Off" || !cfg.HasOwnProp("EnableWS") || !cfg.EnableWS) {
        StopSceneFreezeMonitor(state, cfg)
        return false
    }
    if (!state.HasOwnProp("freezeMonitorTimerFn") || !IsObject(state.freezeMonitorTimerFn))
        state.freezeMonitorTimerFn := _PollSceneFreezeTick.Bind(cfg, state)
    try SetTimer(state.freezeMonitorTimerFn, 1750)
    return true
}

StopSceneFreezeMonitor(state, cfg := "") {
    if (!IsObject(state))
        return
    if (state.HasOwnProp("freezeMonitorTimerFn") && IsObject(state.freezeMonitorTimerFn)) {
        try SetTimer(state.freezeMonitorTimerFn, 0)
    }
    if (state.HasOwnProp("_freezeState") && IsObject(state._freezeState)) {
        fst := state._freezeState
        fst.pollInFlight := false
        fst.crawlCtx := ""
        fst.prevObsLuma := ""
        fst.prevLocalLuma := ""
        fst.flatStreak := 0
        fst.corruptStreak := 0
        fst.failStreak := 0
        fst.camFreezeSince := 0
        fst.slidesFreezeSince := 0
    }
    wasBad := (state.HasOwnProp("sceneFreezeState") && state.sceneFreezeState != "ok")
    state.sceneFreezeState := "ok"
    state.sceneFreezeSource := ""
    state.sceneFreezeReason := ""
    state.sceneFreezeSinceMs := 0
    HideSceneFreezeBanner(state)
    if (wasBad && IsObject(cfg))
        _BroadcastSceneFreezeChange(cfg, state)
}

ShutdownSceneFreezeMonitor(state) {
    StopSceneFreezeMonitor(state)
    if (IsObject(state) && state.HasOwnProp("freezeMonitorTimerFn"))
        state.freezeMonitorTimerFn := ""
}

NotifyFreezeMonitorSceneChanged(state, cfg := "") {
    fst := EnsureFreezeState(state)
    if (!IsObject(fst))
        return
    fst.prevObsLuma := ""
    fst.secPrevObsLuma := ""
    fst.crawlCtx := ""
    fst.pollInFlight := false
    fst.cachedScene := ""
    fst.cachedBestTarget := ""
    fst.cachedSecondaryTarget := ""
    fst.cachedCrawlCount := 0
    _ClearFreezeStateToOk(cfg, state, fst, IsObject(cfg))
}

InvalidateFreezeMonitorTargetCache(state) {
    if (!IsObject(state) || !state.HasOwnProp("_freezeState") || !IsObject(state._freezeState))
        return false
    fst := state._freezeState
    fst.cachedScene := ""
    fst.cachedBestTarget := ""
    fst.cachedSecondaryTarget := ""
    fst.cachedCrawlCount := 0
    return true
}

GetSceneFreezePollIntervalMs(cfg, state) {
    ; #5: Relax GetSourceScreenshot cadence during active OBS local recording so GPU readback & PNG encode
    ; never compete with OBS's encoder thread while still catching freezes well within 6s camera / 2.5s slides bounds.
    isObsRec := (IsObject(state) && state.HasOwnProp("obsRecState") && Integer(state.obsRecState) == 1)
    return isObsRec ? 3500 : 1750
}

; #4 Freeze Filter Interlock hook: immediately clears active "frozen" banner on enable, resets baseline cleanly on disable
NotifyFreezeFilterInterlockChanged(cfg, state, isEnabled) {
    fst := EnsureFreezeState(state)
    if (!IsObject(fst))
        return false
    fst.camFreezeSince := 0
    fst.slidesFreezeSince := 0
    fst.secSlidesFreezeSince := 0
    if (isEnabled) {
        if (state.HasOwnProp("sceneFreezeState") && state.sceneFreezeState = "frozen")
            _ClearFreezeStateToOk(cfg, state, fst, IsObject(cfg))
    } else {
        fst.prevObsLuma := ""
        fst.secPrevObsLuma := ""
        fst.lastFrameChangeTick := A_TickCount
    }
    return true
}

_PollSceneFreezeTick(cfg, state, *) {
    if (!IsObject(cfg) || !IsObject(state))
        return
    if (!cfg.HasOwnProp("FreezeMonitorEnabled") || !cfg.FreezeMonitorEnabled || NormalizeFreezeMonitorMode(cfg.FreezeMonitorMode) = "Off") {
        StopSceneFreezeMonitor(state, cfg)
        return
    }
    if (!state.HasOwnProp("obsConnected") || !state.obsConnected || !state.HasOwnProp("obsWs") || !IsObject(state.obsWs))
        return
    sc := state.HasOwnProp("currentSceneName") ? Trim(String(state.currentSceneName)) : ""
    if (sc = "")
        return
    fst := EnsureFreezeState(state)
    nowTick := A_TickCount
    ; #5: Strict in-flight guard (never issue overlapping GetSourceScreenshot requests while one is pending)
    if (fst.pollInFlight && fst.HasOwnProp("_lastPollStart") && (nowTick - fst._lastPollStart) < 12000)
        return
    ; #5: Recording-aware adaptive cadence (3500ms while OBS recording is active, 1750ms otherwise)
    minInterval := GetSceneFreezePollIntervalMs(cfg, state)
    if (fst.HasOwnProp("_lastPollStart") && fst._lastPollStart > 0 && (nowTick - fst._lastPollStart) < minInterval)
        return

    fst.pollSeq += 1
    tok := String(fst.pollSeq)
    fst.pollInFlight := true
    fst._lastPollStart := nowTick

    ; #5: Fast-path reuse cached target for unchanged scene (re-crawl every 6th poll or on scene/item invalidation)
    useCache := fst.HasOwnProp("cachedScene") && fst.cachedScene = sc
        && fst.HasOwnProp("cachedBestTarget") && IsObject(fst.cachedBestTarget)
        && fst.HasOwnProp("cachedCrawlCount") && fst.cachedCrawlCount < 6
    if (useCache) {
        fst.cachedCrawlCount += 1
        fst.crawlCtx := {
            token: tok,
            scene: sc,
            pending: 0,
            visited: Map(),
            bestTarget: fst.cachedBestTarget,
            secondaryTarget: fst.HasOwnProp("cachedSecondaryTarget") ? fst.cachedSecondaryTarget : "",
            deviceActive: true,
            mediaStoppedUnexpected: false
        }
        if (!_DispatchFreezeTargetRequests(cfg, state, fst, fst.crawlCtx)) {
            fst.pollInFlight := false
            fst.crawlCtx := ""
        }
        return
    }

    fst.crawlCtx := {
        token: tok,
        scene: sc,
        pending: 1,
        visited: Map("scn:" StrLower(sc), true),
        bestTarget: "",
        secondaryTarget: "",
        deviceActive: true,
        mediaStoppedUnexpected: false
    }
    if (!SendObsRequest(state.obsWs, "GetSceneItemList", "FreezeCrawl:" tok ":0:" sc, '{"sceneName":"' EscapeJsonStr(sc) '"}')) {
        fst.pollInFlight := false
        fst.crawlCtx := ""
    }
}

_DispatchFreezeTargetRequests(cfg, state, fst, ctx) {
    tgt := ctx.bestTarget
    if (!IsObject(tgt))
        return false
    if (tgt.collapsed) {
        fst.pollInFlight := false
        EvaluateSceneFreezeSample(cfg, state, {
            sourceName: tgt.name,
            sourceKind: tgt.kind,
            obsOk: true,
            transformCollapsed: true,
            deviceActive: true,
            mediaStoppedUnexpected: false
        })
        return true
    }
    sentAny := false
    if (tgt.inputKind = "dshow_input") {
        ctx.pending += 1
        sentAny := SendObsRequest(state.obsWs, "GetInputSettings", "FreezeCheckDshow:" ctx.token, '{"inputName":"' EscapeJsonStr(tgt.name) '"}') || sentAny
    } else if (tgt.kind = "media") {
        ctx.pending += 1
        sentAny := SendObsRequest(state.obsWs, "GetMediaInputStatus", "FreezeCheckMedia:" ctx.token, '{"inputName":"' EscapeJsonStr(tgt.name) '"}') || sentAny
    }
    ctx.pending += 1
    sentAny := SendObsRequest(state.obsWs, "GetSourceScreenshot", "FreezeShot:" ctx.token,
        '{"sourceName":"' EscapeJsonStr(tgt.name) '","imageFormat":"png","imageWidth":160,"imageHeight":90}') || sentAny
    ; #11 PiP dual-slot monitoring: also sample slides/Smartboard capture source alongside live camera
    if (IsObject(ctx.secondaryTarget) && ctx.secondaryTarget.name != tgt.name) {
        ctx.pending += 1
        sentAny := SendObsRequest(state.obsWs, "GetSourceScreenshot", "FreezeShotSec:" ctx.token,
            '{"sourceName":"' EscapeJsonStr(ctx.secondaryTarget.name) '","imageFormat":"png","imageWidth":160,"imageHeight":90}') || sentAny
    }
    return sentAny
}

_HandleSceneFreezeObsMessage(cfg, state, reqId, rawMsg) {
    fst := EnsureFreezeState(state)
    if (!IsObject(fst))
        return false
    ctx := fst.HasOwnProp("crawlCtx") ? fst.crawlCtx : ""
    if (!IsObject(ctx))
        return false

    obj := JsonCodec.Parse(rawMsg)
    dObj := (IsObject(obj) && (obj is Map) && obj.Has("d") && (obj["d"] is Map)) ? obj["d"] : ""
    reqStatus := (IsObject(dObj) && dObj.Has("requestStatus") && (dObj["requestStatus"] is Map)) ? dObj["requestStatus"] : ""
    statusOk := (IsObject(reqStatus) && reqStatus.Has("result")) ? !!reqStatus["result"] : !RegExMatch(rawMsg, '"result"\s*:\s*false')
    rd := (IsObject(dObj) && dObj.Has("responseData") && (dObj["responseData"] is Map)) ? dObj["responseData"] : ""

    if (SubStr(reqId, 1, 12) = "FreezeCrawl:") {
        rest := SubStr(reqId, 13)
        parts := StrSplit(rest, ":", , 3)
        if (parts.Length < 3 || parts[1] != ctx.token)
            return true
        depth := Integer(parts[2])
        containerName := parts[3]
        ctx.pending -= 1
        if (statusOk && IsObject(rd) && rd.Has("sceneItems") && (rd["sceneItems"] is Array)) {
            monMode := cfg.HasOwnProp("FreezeMonitorMode") ? cfg.FreezeMonitorMode : "Auto"
            sel := SelectFreezeTargetFromSceneItems(rd["sceneItems"], containerName, monMode, cfg)
            if (IsObject(sel)) {
                if (IsObject(sel.target)) {
                    if (!IsObject(ctx.bestTarget) || sel.target.rank < ctx.bestTarget.rank)
                        ctx.bestTarget := sel.target
                }
                if (sel.HasOwnProp("secondaryTarget") && IsObject(sel.secondaryTarget) && !IsObject(ctx.secondaryTarget))
                    ctx.secondaryTarget := sel.secondaryTarget
                if (depth < 6) {
                    for _, nest in sel.nested {
                        pfx := nest.isGroup ? "grp:" : "scn:"
                        vKey := pfx StrLower(nest.name)
                        if (!ctx.visited.Has(vKey)) {
                            ctx.visited[vKey] := true
                            ctx.pending += 1
                            reqType := nest.isGroup ? "GetGroupSceneItemList" : "GetSceneItemList"
                            SendObsRequest(state.obsWs, reqType, "FreezeCrawl:" ctx.token ":" (depth + 1) ":" nest.name, '{"sceneName":"' EscapeJsonStr(nest.name) '"}')
                        }
                    }
                }
            }
        }
        if (ctx.pending <= 0) {
            if (!IsObject(ctx.bestTarget)) {
                fst.cachedScene := ""
                fst.cachedBestTarget := ""
                fst.cachedSecondaryTarget := ""
                fst.cachedCrawlCount := 0
                _ClearFreezeStateToOk(cfg, state, fst, true)
                fst.pollInFlight := false
                return true
            }
            fst.cachedScene := ctx.scene
            fst.cachedBestTarget := ctx.bestTarget
            fst.cachedSecondaryTarget := ctx.secondaryTarget
            fst.cachedCrawlCount := 0
            if (!_DispatchFreezeTargetRequests(cfg, state, fst, ctx))
                fst.pollInFlight := false
        }
        return true
    }

    if (SubStr(reqId, 1, 17) = "FreezeCheckDshow:") {
        if (SubStr(reqId, 18) != ctx.token)
            return true
        ctx.pending -= 1
        if (statusOk && IsObject(rd) && rd.Has("inputSettings") && (rd["inputSettings"] is Map) && rd["inputSettings"].Has("active"))
            ctx.deviceActive := !!rd["inputSettings"]["active"]
        _FinalizeFreezePollIfReady(cfg, state, fst, ctx)
        return true
    }

    if (SubStr(reqId, 1, 17) = "FreezeCheckMedia:") {
        if (SubStr(reqId, 18) != ctx.token)
            return true
        ctx.pending -= 1
        if (statusOk && IsObject(rd) && rd.Has("mediaState")) {
            ms := String(rd["mediaState"])
            if (ms = "OBS_MEDIA_STATE_ERROR")
                ctx.mediaStoppedUnexpected := true
        }
        _FinalizeFreezePollIfReady(cfg, state, fst, ctx)
        return true
    }

    if (SubStr(reqId, 1, 11) = "FreezeShot:") {
        if (SubStr(reqId, 12) != ctx.token)
            return true
        ctx.pending -= 1
        ctx.shotOk := statusOk && IsObject(rd) && rd.Has("imageData") && Trim(String(rd["imageData"])) != ""
        ctx.imageData := ctx.shotOk ? String(rd["imageData"]) : ""
        _FinalizeFreezePollIfReady(cfg, state, fst, ctx)
        return true
    }

    if (SubStr(reqId, 1, 14) = "FreezeShotSec:") {
        if (SubStr(reqId, 15) != ctx.token)
            return true
        ctx.pending -= 1
        ctx.secShotOk := statusOk && IsObject(rd) && rd.Has("imageData") && Trim(String(rd["imageData"])) != ""
        ctx.secImageData := ctx.secShotOk ? String(rd["imageData"]) : ""
        _FinalizeFreezePollIfReady(cfg, state, fst, ctx)
        return true
    }
    return false
}

; #11 Pure dual-slot PiP secondary Slides evaluator so a moving webcam never masks a frozen Smartboard/Slides source
EvaluateSecondarySlidesFreezeSample(cfg, state, secSourceName, secLuma, localChanged := false, nowTick := "") {
    fst := EnsureFreezeState(state)
    if (!IsObject(fst) || secSourceName = "" || !IsObject(secLuma) || !secLuma.HasOwnProp("samples"))
        return state.sceneFreezeState
    t := (nowTick != "") ? Integer(nowTick) : A_TickCount
    if (!fst.HasOwnProp("secSourceName") || fst.secSourceName != secSourceName) {
        fst.secSourceName := secSourceName
        fst.secPrevObsLuma := secLuma.samples
        fst.secSlidesFreezeSince := 0
        fst.secMotionStreak := 0
        return state.sceneFreezeState
    }
    if (secLuma.HasOwnProp("corruption") && IsObject(secLuma.corruption) && secLuma.corruption.detected) {
        _SetSceneFreezeAlertState(cfg, state, fst, "corrupted", secSourceName, secLuma.corruption.reason, t)
        fst.secPrevObsLuma := secLuma.samples
        return state.sceneFreezeState
    }
    if (state.HasOwnProp("freezeFilterEnabled") && state.freezeFilterEnabled) {
        fst.secSlidesFreezeSince := 0
        if (state.sceneFreezeState = "frozen" && state.sceneFreezeSource = secSourceName)
            _ClearFreezeStateToOk(cfg, state, fst, true)
        return state.sceneFreezeState
    }
    if (IsFreezeSourceStaticAllowed(cfg, secSourceName)) {
        fst.secSlidesFreezeSince := 0
        if (state.sceneFreezeState = "frozen" && state.sceneFreezeSource = secSourceName)
            _ClearFreezeStateToOk(cfg, state, fst, true)
        return state.sceneFreezeState
    }
    if (fst.HasOwnProp("dismissCooldownUntil") && fst.dismissCooldownUntil > t
        && fst.HasOwnProp("dismissedSource") && fst.dismissedSource != "" && StrLower(fst.dismissedSource) = StrLower(secSourceName)) {
        fst.secSlidesFreezeSince := 0
        return state.sceneFreezeState
    }
    secMad := IsObject(fst.secPrevObsLuma) ? ComputeLumaMad(fst.secPrevObsLuma, secLuma.samples) : -1.0
    fst.secPrevObsLuma := secLuma.samples
    if (secMad < 0)
        return state.sceneFreezeState
    if (secMad > 0.85) {
        fst.secMotionStreak := (fst.HasOwnProp("secMotionStreak") ? fst.secMotionStreak : 0) + 1
        if (secMad >= 2.5 || fst.secMotionStreak >= 2) {
            fst.secSlidesFreezeSince := 0
            fst.secMotionStreak := 0
            if (state.sceneFreezeState != "ok" && state.sceneFreezeSource = secSourceName)
                _ClearFreezeStateToOk(cfg, state, fst, true)
        }
        return state.sceneFreezeState
    }
    fst.secMotionStreak := 0
    if (localChanged) {
        fst.lastStimulusTick := t
        fst.lastStimulusType := "local_capture_frozen"
    }
    stimActive := localChanged || (fst.lastStimulusTick > 0 && (t - fst.lastStimulusTick) <= 15000)
    if (stimActive) {
        if (!fst.HasOwnProp("secSlidesFreezeSince") || fst.secSlidesFreezeSince == 0)
            fst.secSlidesFreezeSince := t
        if ((t - fst.secSlidesFreezeSince) >= GetFreezeSlidesThresholdMs(cfg)) {
            stimReason := localChanged ? "local_capture_frozen" : ((fst.lastStimulusType != "") ? fst.lastStimulusType : "hdmi_capture_frozen")
            _SetSceneFreezeAlertState(cfg, state, fst, "frozen", secSourceName, stimReason, t)
        }
    } else {
        fst.secSlidesFreezeSince := 0
    }
    return state.sceneFreezeState
}

_FinalizeFreezePollIfReady(cfg, state, fst, ctx) {
    if (ctx.pending > 0 || !ctx.HasOwnProp("shotOk"))
        return
    fst.pollInFlight := false
    tgt := ctx.bestTarget
    if (!IsObject(tgt))
        return

    obsLuma := ctx.shotOk ? DecodeBase64PngToLuma(ctx.imageData, 160, 90) : ""
    obsValid := IsObject(obsLuma) && obsLuma.HasOwnProp("samples")

    localChanged := false
    mode := NormalizeFreezeMonitorMode(cfg.HasOwnProp("FreezeMonitorMode") ? cfg.FreezeMonitorMode : "Auto")
    effMode := (mode = "Auto") ? ((tgt.kind = "slides") ? "Slides" : "Camera") : mode
    monCount := 1
    try monCount := MonitorGetCount()
    canCorrelateDesktop := (effMode = "Slides" || (ctx.HasOwnProp("secondaryTarget") && IsObject(ctx.secondaryTarget) && (ctx.secondaryTarget.inputKind = "monitor_capture" || ctx.secondaryTarget.inputKind = "display_capture")))
        && (tgt.inputKind = "monitor_capture" || tgt.inputKind = "display_capture" || (ctx.HasOwnProp("secondaryTarget") && IsObject(ctx.secondaryTarget) && (ctx.secondaryTarget.inputKind = "monitor_capture" || ctx.secondaryTarget.inputKind = "display_capture")))
        && (monCount > 1)
    if (canCorrelateDesktop) {
        loc := CaptureLocalDesktopLuma(160, 90)
        if (IsObject(loc) && loc.HasOwnProp("samples")) {
            if (IsObject(fst.prevLocalLuma)) {
                locMad := ComputeLumaMad(fst.prevLocalLuma, loc.samples)
                ; #11: Single decisive slide change (locMad >= 6.0 on cropped Monitor 2) triggers correlation immediately!
                if (locMad >= 6.0) {
                    fst.localChangeStreak += 1
                    localChanged := true
                } else {
                    fst.localChangeStreak := 0
                }
            }
            fst.prevLocalLuma := loc.samples
        }
    } else {
        fst.localChangeStreak := 0
        fst.prevLocalLuma := ""
    }

    resPrimary := EvaluateSceneFreezeSample(cfg, state, {
        sourceName: tgt.name,
        sourceKind: tgt.kind,
        obsOk: obsValid,
        transformCollapsed: tgt.collapsed,
        deviceActive: ctx.deviceActive,
        mediaStoppedUnexpected: ctx.mediaStoppedUnexpected,
        obsLuma: obsLuma,
        localChanged: localChanged
    })
    if (resPrimary = "ok" && ctx.HasOwnProp("secondaryTarget") && IsObject(ctx.secondaryTarget) && ctx.HasOwnProp("secShotOk") && ctx.secShotOk) {
        secLuma := DecodeBase64PngToLuma(ctx.secImageData, 160, 90)
        EvaluateSecondarySlidesFreezeSample(cfg, state, ctx.secondaryTarget.name, secLuma, localChanged)
    }
}
