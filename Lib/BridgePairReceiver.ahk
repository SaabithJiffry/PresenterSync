; ==============================================================================
; Library: BridgePairReceiver.ahk
; Description: Single-use ephemeral LAN HTTP listener (128-bit cryptographic
;              nonce + 120s TTL) for Android-to-Windows pairing handoff (#2B).
; ==============================================================================

#DllLoad ws2_32.dll
#Include "%A_LineFile%\..\JsonCodec.ahk"

GenerateBridgePairNonce() {
    buf := Buffer(16, 0)
    st := DllCall("bcrypt\BCryptGenRandom", "Ptr", 0, "Ptr", buf.Ptr, "UInt", 16, "UInt", 0x00000002, "UInt")
    if (st != 0) {
        ; Fallback mixing A_TickCount + QueryPerformanceCounter if BCrypt unavailable
        qpc := 0
        DllCall("QueryPerformanceCounter", "Int64*", &qpc)
        NumPut("Int64", qpc ^ (A_TickCount * 0x9E3779B9), buf, 0)
        NumPut("Int64", (qpc >> 13) ^ DllCall("GetCurrentProcessId", "UInt"), buf, 8)
    }
    hex := ""
    Loop 16
        hex .= Format("{:02x}", NumGet(buf, A_Index - 1, "UChar"))
    return hex
}

_BPR_ConstTimeEq(a, b) {
    sa := String(a), sb := String(b)
    if (StrLen(sa) != StrLen(sb) || sa = "")
        return false
    diff := 0
    Loop StrLen(sa)
        diff |= (Ord(SubStr(sa, A_Index, 1)) ^ Ord(SubStr(sb, A_Index, 1)))
    return (diff == 0)
}

_BPR_Htons(v) {
    return ((v & 0xFF) << 8) | ((v >> 8) & 0xFF)
}

_BPR_Htonl(v) {
    return ((v & 0xFF) << 24) | ((v & 0xFF00) << 8) | ((v >> 8) & 0xFF00) | ((v >> 24) & 0xFF)
}

_BPR_ParseIpv4Int(ipStr) {
    parts := StrSplit(Trim(ipStr), ".")
    if (parts.Length != 4)
        return 0
    val := 0
    Loop 4 {
        if (!IsInteger(parts[A_Index]))
            return 0
        oct := Integer(parts[A_Index])
        if (oct < 0 || oct > 255)
            return 0
        val := (val << 8) | oct
    }
    return _BPR_Htonl(val)
}

_BPR_MakeSockAddrIn(port, ipInt := 0) {
    sa := Buffer(16, 0)
    NumPut("Short", 2, sa, 0)
    NumPut("UShort", _BPR_Htons(port), sa, 2)
    NumPut("UInt", ipInt, sa, 4)
    return sa
}

_BPR_IsVirtualOrFilteredAdapter(nameStr, descStr) {
    combined := StrLower(nameStr " " descStr)
    for _, pat in ["virtual", "vmware", "virtualbox", "vbox", "hyper-v", "vethernet", "loopback", "wsl", "docker", "tap-", "tun", "nordlynx", "tailscale", "zerotier", "hamachi", "bluetooth"] {
        if (InStr(combined, pat))
            return true
    }
    return false
}

GetNonVirtualLanIPv4List() {
    if (IsSet(GetLocalNetworkEndpoints)) {
        try {
            ep := GetLocalNetworkEndpoints(true, false)
            if (IsObject(ep) && ep.HasOwnProp("details") && (ep.details is Array)) {
                phys := []
                for _, item in ep.details {
                    if (IsObject(item) && item.HasOwnProp("ip") && item.ip != "" && (!item.HasOwnProp("isVirtual") || !item.isVirtual))
                        phys.Push(item.ip)
                }
                if (phys.Length > 0)
                    return phys
            }
            if (IsObject(ep) && ep.HasOwnProp("ips") && (ep.ips is Array) && ep.ips.Length > 0)
                return ep.ips
        }
    }
    out := []
    seen := Map()
    ; GAA_FLAG_SKIP_ANYCAST | GAA_FLAG_SKIP_MULTICAST | GAA_FLAG_SKIP_DNS_SERVER = 0x0E
    sz := 16384
    buf := Buffer(sz, 0)
    ret := DllCall("iphlpapi\GetAdaptersAddresses", "UInt", 2, "UInt", 0x0E, "Ptr", 0, "Ptr", buf, "UInt*", &sz, "UInt")
    if (ret == 111) {
        buf := Buffer(sz, 0)
        ret := DllCall("iphlpapi\GetAdaptersAddresses", "UInt", 2, "Int", 0x0E, "Ptr", 0, "Ptr", buf, "UInt*", &sz, "UInt")
    }
    if (ret == 0) {
        pCurr := buf.Ptr
        while (pCurr) {
            ifType := NumGet(pCurr, A_PtrSize == 8 ? 100 : 64, "UInt")
            operStatus := NumGet(pCurr, A_PtrSize == 8 ? 104 : 68, "Int")
            pDesc := NumGet(pCurr, A_PtrSize == 8 ? 64 : 36, "Ptr")
            pFriendly := NumGet(pCurr, A_PtrSize == 8 ? 72 : 40, "Ptr")
            desc := pDesc ? StrGet(pDesc, "UTF-16") : ""
            friendly := pFriendly ? StrGet(pFriendly, "UTF-16") : ""
            if (operStatus == 1 && ifType != 24 && !_BPR_IsVirtualOrFilteredAdapter(friendly, desc)) {
                pUni := NumGet(pCurr, A_PtrSize == 8 ? 24 : 16, "Ptr")
                while (pUni) {
                    pSockAddr := NumGet(pUni, A_PtrSize == 8 ? 16 : 12, "Ptr")
                    if (pSockAddr && NumGet(pSockAddr, 0, "UShort") == 2) {
                        b1 := NumGet(pSockAddr, 4, "UChar")
                        b2 := NumGet(pSockAddr, 5, "UChar")
                        b3 := NumGet(pSockAddr, 6, "UChar")
                        b4 := NumGet(pSockAddr, 7, "UChar")
                        ipStr := b1 "." b2 "." b3 "." b4
                        if (b1 != 127 && !(b1 == 169 && b2 == 254) && !seen.Has(ipStr)) {
                            seen[ipStr] := true
                            out.Push(ipStr)
                        }
                    }
                    pUni := NumGet(pUni, 8, "Ptr")
                }
            }
            pCurr := NumGet(pCurr, 8, "Ptr")
        }
    }
    return out
}

_BPR_UrlEncode(str) {
    out := ""
    s := String(str)
    buf := Buffer(StrPut(s, "UTF-8"), 0)
    StrPut(s, buf, "UTF-8")
    Loop buf.Size - 1 {
        b := NumGet(buf, A_Index - 1, "UChar")
        if ((b >= 48 && b <= 57) || (b >= 65 && b <= 90) || (b >= 97 && b <= 122) || b == 45 || b == 95 || b == 46 || b == 126)
            out .= Chr(b)
        else
            out .= Format("%{:02X}", b)
    }
    return out
}

SanitizeBridgeHandoffPayload(obj) {
    if !(obj is Map)
        return ""
    netRaw := StrLower(Trim(JsonCodec.GetStr(obj, "networkMode")))
    netMode := (netRaw = "internet" || netRaw = "wan") ? "Internet" : "LAN"
    hostAddr := Trim(JsonCodec.GetStr(obj, "hostAddress"))
    if (hostAddr = "")
        hostAddr := Trim(JsonCodec.GetStr(obj, "hostsCsv"))
    if (hostAddr = "")
        hostAddr := Trim(JsonCodec.GetStr(obj, "host"))
    bPort := JsonCodec.GetInt(obj, "bridgePort", 4456)
    oPort := JsonCodec.GetInt(obj, "obsPort", 4455)
    if (bPort < 1 || bPort > 65535)
        bPort := 4456
    if (oPort < 1 || oPort > 65535)
        oPort := 4455
    sCode := StrUpper(Trim(JsonCodec.GetStr(obj, "sessionPairingCode")))
    if (sCode = "")
        sCode := StrUpper(Trim(JsonCodec.GetStr(obj, "sessionCode")))
    wCode := StrUpper(Trim(JsonCodec.GetStr(obj, "internetPairingCode")))
    relayUrl := Trim(JsonCodec.GetStr(obj, "relayBaseUrl"))
    hUuid := Trim(JsonCodec.GetStr(obj, "hostUuid"))
    hName := Trim(JsonCodec.GetStr(obj, "hostName"))
    mic := Trim(JsonCodec.GetStr(obj, "targetMicName"))
    obsPw := JsonCodec.GetStr(obj, "obsPassword")
    ; C3 + Non-Cloning Rule: NEVER import deviceId or sessionToken from Android
    if (hostAddr = "" && sCode = "" && wCode = "")
        return ""
    return {
        networkMode: netMode,
        hostAddress: hostAddr,
        bridgePort: String(bPort),
        obsPort: String(oPort),
        sessionPairingCode: sCode,
        internetPairingCode: wCode,
        relayBaseUrl: relayUrl,
        hostUuid: hUuid,
        hostName: hName,
        targetMicName: mic,
        obsPassword: obsPw
    }
}

ApplyBridgeRelayHandoffToRemote(cfg, sanitized, pairFn := "") {
    if (!IsObject(cfg) || !IsObject(sanitized))
        return { ok: false, error: "Invalid handoff payload" }
    cfg.NetworkMode := sanitized.networkMode
    if (sanitized.hostAddress != "")
        cfg.HostAddress := sanitized.hostAddress
    cfg.BridgePort := sanitized.bridgePort
    cfg.HostPort := sanitized.obsPort
    cfg.SessionPairingCode := sanitized.sessionPairingCode
    cfg.InternetPairingCode := sanitized.internetPairingCode
    if (sanitized.relayBaseUrl != "")
        cfg.RelayBaseUrl := sanitized.relayBaseUrl
    if (sanitized.hostUuid != "")
        cfg.PairedHostUuid := sanitized.hostUuid
    if (sanitized.targetMicName != "")
        cfg.TargetMicName := sanitized.targetMicName
    ; Always clear stale token so Remote pairs as its own distinct DeviceId
    cfg.SessionToken := ""
    cfg.FirstRun := false

    paired := true
    pairMsg := ""
    didLanPairSuccess := false
    if (IsObject(pairFn) && sanitized.sessionPairingCode != "") {
        devId := cfg.HasOwnProp("DeviceId") ? cfg.DeviceId : ""
        res := pairFn.Call(sanitized.hostAddress, sanitized.bridgePort, sanitized.sessionPairingCode, devId)
        if (IsObject(res) && res.HasOwnProp("ok") && res.ok) {
            didLanPairSuccess := true
            if (res.HasOwnProp("sessionToken") && res.sessionToken != "")
                cfg.SessionToken := res.sessionToken
            if (res.HasOwnProp("hostsCsv") && res.hostsCsv != "")
                cfg.HostAddress := res.hostsCsv
            allowDirect := res.HasOwnProp("allowDirectObsFallback") ? !!res.allowDirectObsFallback : false
            cfg.DirectObsFallbackAllowed := allowDirect
            if (allowDirect && res.HasOwnProp("obsPassword") && res.obsPassword != "")
                cfg.ObsPassword := res.obsPassword
            else
                cfg.ObsPassword := ""
        } else {
            paired := false
            pairMsg := (IsObject(res) && res.HasOwnProp("error")) ? res.error : "Bridge pairing pending"
        }
    }
    if (!didLanPairSuccess && sanitized.obsPassword != "")
        cfg.ObsPassword := sanitized.obsPassword
    return { ok: true, paired: paired, pairMessage: pairMsg }
}

class BridgePairReceiverSession {
    listenSock := -1
    boundPort := 0
    nonce := ""
    ips := []
    running := false
    ttlSec := 120
    expiresTick := 0
    msgGui := ""
    hwnd := 0
    wmMsg := 0x8120
    sockFn := ""
    ttlFn := ""
    clients := Map()
    onPayload := ""
    onClosed := ""
    lastError := ""
    consumed := false

    Start(onPayloadFn, onClosedFn := "", ttlSec := 120, bindPort := 0, allowLoopbackOnly := false) {
        this.Stop("restarted")
        this.consumed := false
        this.onPayload := onPayloadFn
        this.onClosed := onClosedFn
        this.ttlSec := Max(10, Integer(ttlSec))
        this.nonce := GenerateBridgePairNonce()
        this.ips := allowLoopbackOnly ? ["127.0.0.1"] : GetNonVirtualLanIPv4List()
        if (this.ips.Length == 0)
            this.ips := ["127.0.0.1"]

        wsaData := Buffer(408, 0)
        if (DllCall("ws2_32\WSAStartup", "UShort", 0x0202, "Ptr", wsaData, "Int") != 0) {
            this.lastError := "WSAStartup failed"
            return { ok: false, error: this.lastError }
        }

        this.msgGui := Gui("+ToolWindow -Caption", "PresenterSync_BridgePairMsg")
        this.hwnd := this.msgGui.Hwnd
        this.sockFn := ObjBindMethod(this, "_OnSockMessage")
        OnMessage(this.wmMsg, this.sockFn, 255)

        this.listenSock := DllCall("ws2_32\socket", "Int", 2, "Int", 1, "Int", 6, "Ptr")
        if (this.listenSock = -1) {
            this.lastError := "Socket create failed"
            this.Stop("error")
            return { ok: false, error: this.lastError }
        }
        optOn := Buffer(4, 0)
        NumPut("Int", 1, optOn, 0)
        DllCall("ws2_32\setsockopt", "Ptr", this.listenSock, "Int", 0xFFFF, "Int", -5, "Ptr", optOn, "Int", 4, "Int")

        bindIpInt := allowLoopbackOnly ? _BPR_ParseIpv4Int("127.0.0.1") : 0
        sa := _BPR_MakeSockAddrIn(bindPort, bindIpInt)
        if (DllCall("ws2_32\bind", "Ptr", this.listenSock, "Ptr", sa, "Int", 16, "Int") != 0) {
            this.lastError := "Bind failed (" DllCall("ws2_32\WSAGetLastError", "Int") ")"
            this.Stop("error")
            return { ok: false, error: this.lastError }
        }
        outSa := Buffer(16, 0), outLen := 16
        DllCall("ws2_32\getsockname", "Ptr", this.listenSock, "Ptr", outSa, "Int*", &outLen, "Int")
        this.boundPort := _BPR_Htons(NumGet(outSa, 2, "UShort"))

        if (DllCall("ws2_32\listen", "Ptr", this.listenSock, "Int", 8, "Int") != 0) {
            this.lastError := "Listen failed"
            this.Stop("error")
            return { ok: false, error: this.lastError }
        }
        if (DllCall("ws2_32\WSAAsyncSelect", "Ptr", this.listenSock, "Ptr", this.hwnd, "UInt", this.wmMsg, "Int", 0x2B, "Int") != 0) {
            this.lastError := "WSAAsyncSelect failed"
            this.Stop("error")
            return { ok: false, error: this.lastError }
        }

        this.running := true
        this.expiresTick := A_TickCount + (this.ttlSec * 1000)
        this.ttlFn := ObjBindMethod(this, "_OnTtlExpired")
        try SetTimer(this.ttlFn, -this.ttlSec * 1000)
        return { ok: true, port: this.boundPort, nonce: this.nonce, ips: this.ips, uri: this.BuildHandoffUri() }
    }

    BuildHandoffUri() {
        ipCsv := ""
        for idx, ip in this.ips
            ipCsv .= (idx > 1 ? "," : "") ip
        return "presentersync-bridge://handoff?v=1&ips=" _BPR_UrlEncode(ipCsv)
            . "&p=" this.boundPort
            . "&n=" this.nonce
            . "&name=" _BPR_UrlEncode(A_ComputerName)
    }

    RemainingSeconds() {
        if (!this.running || this.expiresTick <= 0)
            return 0
        return Max(0, Ceil((this.expiresTick - A_TickCount) / 1000.0))
    }

    _OnTtlExpired() {
        this.Stop("expired")
    }

    Stop(reason := "stopped") {
        wasRunning := this.running
        this.running := false
        if (IsObject(this.ttlFn)) {
            try SetTimer(this.ttlFn, 0)
            this.ttlFn := ""
        }
        for _, c in this.clients {
            try DllCall("ws2_32\closesocket", "Ptr", c.sock)
        }
        this.clients.Clear()
        if (this.listenSock != -1) {
            try DllCall("ws2_32\closesocket", "Ptr", this.listenSock)
            this.listenSock := -1
        }
        this.boundPort := 0
        if (IsObject(this.sockFn)) {
            try OnMessage(this.wmMsg, this.sockFn, 0)
            this.sockFn := ""
        }
        if (IsObject(this.msgGui)) {
            try this.msgGui.Destroy()
            this.msgGui := ""
        }
        this.hwnd := 0
        if (wasRunning && reason != "consumed" && reason != "restarted" && IsObject(this.onClosed)) {
            cb := this.onClosed
            this.onClosed := ""
            try cb.Call(reason)
        }
    }

    _OnSockMessage(wParam, lParam, msg, hwnd) {
        if (!this.running || hwnd != this.hwnd)
            return
        sock := wParam
        ev := lParam & 0xFFFF
        if (sock == this.listenSock) {
            if (ev == 8)
                this._AcceptClient()
            return
        }
        key := String(sock)
        if (!this.clients.Has(key))
            return
        c := this.clients[key]
        if (ev == 1)
            this._ReadClient(c)
        else if (ev == 32)
            this._CloseClient(key)
    }

    _AcceptClient() {
        cs := DllCall("ws2_32\accept", "Ptr", this.listenSock, "Ptr", 0, "Ptr", 0, "Ptr")
        if (cs == -1)
            return
        key := String(cs)
        this.clients[key] := { sock: cs, key: key, buf: Buffer(32768, 0), len: 0 }
        DllCall("ws2_32\WSAAsyncSelect", "Ptr", cs, "Ptr", this.hwnd, "UInt", this.wmMsg, "Int", 0x29, "Int")
    }

    _CloseClient(key) {
        if (!this.clients.Has(key))
            return
        c := this.clients[key]
        this.clients.Delete(key)
        try DllCall("ws2_32\closesocket", "Ptr", c.sock)
    }

    _ReadClient(c) {
        tmp := Buffer(4096, 0)
        Loop {
            n := DllCall("ws2_32\recv", "Ptr", c.sock, "Ptr", tmp.Ptr, "Int", 4096, "Int", 0, "Int")
            if (n <= 0)
                break
            if (c.len + n > 32768) {
                this._SendJsonAndClose(c, "413 Payload Too Large", '{"ok":false,"error":"Payload too large"}')
                return
            }
            DllCall("ntdll\RtlMoveMemory", "Ptr", c.buf.Ptr + c.len, "Ptr", tmp.Ptr, "UPtr", n)
            c.len += n
        }
        hdrEnd := 0
        if (c.len >= 4) {
            Loop (c.len - 3) {
                i := A_Index - 1
                if (NumGet(c.buf, i, "UChar") = 13 && NumGet(c.buf, i + 1, "UChar") = 10
                    && NumGet(c.buf, i + 2, "UChar") = 13 && NumGet(c.buf, i + 3, "UChar") = 10) {
                    hdrEnd := i + 4
                    break
                }
            }
        }
        if (!hdrEnd)
            return
        hdrStr := StrGet(c.buf, hdrEnd, "UTF-8")
        cLen := 0
        if (RegExMatch(hdrStr, "i)Content-Length:\s*(\d+)", &mCl))
            cLen := Integer(mCl[1])
        if (c.len < hdrEnd + cLen)
            return
        firstLine := StrSplit(hdrStr, "`r`n")[1]
        parts := StrSplit(firstLine, " ")
        method := (parts.Length >= 1) ? StrUpper(Trim(parts[1])) : ""
        path := (parts.Length >= 2) ? StrSplit(Trim(parts[2]), "?")[1] : ""
        if (method != "POST") {
            this._SendJsonAndClose(c, "405 Method Not Allowed", '{"ok":false,"error":"POST required"}')
            return
        }
        if (path != "/bridge-pair") {
            this._SendJsonAndClose(c, "404 Not Found", '{"ok":false,"error":"Unknown path"}')
            return
        }
        bodyStr := (cLen > 0) ? StrGet(c.buf.Ptr + hdrEnd, cLen, "UTF-8") : ""
        obj := JsonCodec.Parse(bodyStr)
        if !(obj is Map) {
            this._SendJsonAndClose(c, "400 Bad Request", '{"ok":false,"error":"Invalid JSON payload"}')
            return
        }
        reqNonce := JsonCodec.GetStr(obj, "nonce")
        if (!_BPR_ConstTimeEq(reqNonce, this.nonce)) {
            this._SendJsonAndClose(c, "403 Forbidden", '{"ok":false,"error":"Invalid or expired nonce"}')
            return
        }
        sanitized := SanitizeBridgeHandoffPayload(obj)
        if (!IsObject(sanitized)) {
            this._SendJsonAndClose(c, "400 Bad Request", '{"ok":false,"error":"Missing Primary connection details"}')
            return
        }
        this._SendJsonAndClose(c, "200 OK", '{"ok":true,"status":"paired"}')
        this.consumed := true
        cb := this.onPayload
        this.onPayload := ""
        ; Single-use teardown: immediately close socket & cancel TTL timer before dispatching
        this.Stop("consumed")
        if (IsObject(cb))
            try cb.Call(sanitized)
    }

    _SendJsonAndClose(c, statusLine, jsonBody) {
        bodyLen := StrPut(jsonBody, "UTF-8") - 1
        respHdr := "HTTP/1.1 " statusLine "`r`nContent-Type: application/json; charset=utf-8`r`nContent-Length: " bodyLen "`r`nConnection: close`r`n`r`n"
        full := respHdr jsonBody
        rawLen := StrPut(full, "UTF-8") - 1
        buf := Buffer(rawLen, 0)
        StrPut(full, buf, "UTF-8")
        try DllCall("ws2_32\send", "Ptr", c.sock, "Ptr", buf.Ptr, "Int", rawLen, "Int", 0, "Int")
        this._CloseClient(c.key)
    }
}
