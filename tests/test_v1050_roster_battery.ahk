#Requires AutoHotkey v2.0
#SingleInstance Off
SetWorkingDir A_ScriptDir "\.."

#Include ..\Lib\WebSocket.ahk
#Include ..\Lib\UIA.ahk
#Include ..\Lib\Crypto.ahk
#Include ..\Lib\JsonCodec.ahk
#Include ..\Lib\RemoteBridgeClient.ahk
#Include ..\Lib\Gdip.ahk
#Include ..\Lib\DiagnosticLogger.ahk
#Include ..\Lib\SessionTimeline.ahk
#Include ..\Lib\OBS_Network.ahk
#Include ..\Lib\GUI_Config.ahk
#Include ..\Lib\HostBridge.ahk
#Include ..\Lib\HudRenderer.ahk
#Include ..\Lib\OperatorConsole.ahk

g_Pass := 0
g_Fail := 0
g_Log := ""

AssertTrue(cond, msg) {
    global g_Pass, g_Fail, g_Log
    if (cond) {
        g_Pass += 1
    } else {
        g_Fail += 1
        g_Log .= "FAIL: " msg "`n"
    }
}

AssertEq(actual, expected, msg) {
    AssertTrue(actual == expected, msg " (expected=" String(expected) ", actual=" String(actual) ")")
}

try {
    ; 1. Pure FormatDeviceHealthCell formatting & edge cases
    AssertEq(OperatorConsole.FormatDeviceHealthCell({ batteryPct: 84, isCharging: true, networkType: "Wi-Fi" }), "84% ⚡ • Wi-Fi", "Charging Wi-Fi device formats with bolt")
    AssertEq(OperatorConsole.FormatDeviceHealthCell({ batteryPct: 12, isCharging: false, networkType: "Wi-Fi" }), "⚠ 12% • Wi-Fi", "Low unplugged battery (<15%) shows warning indicator")
    AssertEq(OperatorConsole.FormatDeviceHealthCell({ batteryPct: 12, isCharging: true, networkType: "Cellular" }), "12% ⚡ • Cellular", "Low charging battery shows charging bolt, not warning")
    AssertEq(OperatorConsole.FormatDeviceHealthCell({ batteryPct: 68, isCharging: false, networkType: "Ethernet" }), "68% • Ethernet", "Normal battery + Ethernet formats cleanly")
    AssertEq(OperatorConsole.FormatDeviceHealthCell({ batteryPct: -1, isCharging: false, networkType: "" }), "—", "Missing battery and network falls back to em-dash")
    AssertEq(OperatorConsole.FormatDeviceHealthCell({}), "—", "Legacy device without health props falls back to em-dash")
    AssertEq(OperatorConsole.FormatDeviceHealthCell({ batteryPct: -1, isCharging: false, networkType: "Wi-Fi" }), "Wi-Fi", "Network-only device formats cleanly")

    ; 2. IsLowBatteryUnplugged boundary checks
    AssertTrue(OperatorConsole.IsLowBatteryUnplugged({ batteryPct: 14, isCharging: false }), "14% unplugged triggers low battery flag")
    AssertTrue(!OperatorConsole.IsLowBatteryUnplugged({ batteryPct: 15, isCharging: false }), "15% unplugged does not trigger low battery flag")
    AssertTrue(!OperatorConsole.IsLowBatteryUnplugged({ batteryPct: 10, isCharging: true }), "10% charging does not trigger low battery flag")
    AssertTrue(!OperatorConsole.IsLowBatteryUnplugged({ batteryPct: -1, isCharging: false }), "Unknown battery (-1) does not trigger low battery flag")

    ; 3. HostCompanionBridge._UpdateDeviceHealth updates & sanitization
    pIni := A_Temp "\ps_v1050_roster_" A_TickCount ".ini"
    try FileDelete(pIni)
    cfg := Config(pIni)
    st := OverlayState(cfg)
    hb := HostCompanionBridge()
    hb.cfg := cfg
    hb.state := st
    hb.pairedDevices["dev-android-1"] := {
        deviceId: "dev-android-1",
        deviceName: "Podium Pixel",
        platform: "Android",
        ip: "192.168.1.44",
        transport: "Bridge WS",
        token: "tok-1",
        pairedAt: "10:00:00",
        lastSeenTick: A_TickCount,
        connected: true,
        customName: false,
        role: "Presenter",
        trustTier: "Pinned Room",
        allowDirectObsFallback: true,
        paused: false,
        expiresAt: 0,
        batteryPct: -1,
        isCharging: false,
        networkType: ""
    }
    hb.pairedDevices["dev-web-1"] := {
        deviceId: "dev-web-1",
        deviceName: "Browser Guest",
        platform: "Web",
        ip: "192.168.1.50",
        transport: "Bridge WS",
        token: "tok-2",
        pairedAt: "10:01:00",
        lastSeenTick: A_TickCount,
        connected: true,
        customName: false,
        role: "Tally-Only",
        trustTier: "Ephemeral Guest",
        allowDirectObsFallback: false,
        paused: false,
        expiresAt: 0
    }

    pingObj := JsonCodec.Parse('{"type":"ping","batteryPct":11,"isCharging":false,"networkType":"Wi-Fi"}')
    AssertTrue(hb._UpdateDeviceHealth("dev-android-1", pingObj), "_UpdateDeviceHealth applies Android heartbeat telemetry")
    AssertEq(hb.pairedDevices["dev-android-1"].batteryPct, 11, "batteryPct stored accurately")
    AssertTrue(!hb.pairedDevices["dev-android-1"].isCharging, "isCharging stored accurately")
    AssertEq(hb.pairedDevices["dev-android-1"].networkType, "Wi-Fi", "networkType stored accurately")

    ; Out-of-range batteryPct rejected to -1; networkType sanitized
    badObj := JsonCodec.Parse('{"type":"ping","batteryPct":145,"isCharging":true,"networkType":"Wi-Fi<script>"}')
    hb._UpdateDeviceHealth("dev-android-1", badObj)
    AssertEq(hb.pairedDevices["dev-android-1"].batteryPct, -1, "Out-of-range batteryPct clamps to -1")
    AssertEq(hb.pairedDevices["dev-android-1"].networkType, "Wi-Fiscript", "networkType strips special characters safely")

    ; Restore valid low battery and verify GetDeviceList + live OperatorConsole Roster
    hb._UpdateDeviceHealth("dev-android-1", pingObj)
    devList := hb.GetDeviceList()
    foundAndroid := false
    for _, item in devList {
        if (item.deviceId = "dev-android-1") {
            foundAndroid := true
            AssertEq(item.batteryPct, 11, "GetDeviceList exposes batteryPct")
            AssertEq(item.networkType, "Wi-Fi", "GetDeviceList exposes networkType")
        }
    }
    AssertTrue(foundAndroid, "Android device present in GetDeviceList")

    ; 4. Live OperatorConsole Roster UI column verification
    g_HostCompanionBridge := hb
    OperatorConsole.Show(cfg, st)
    OperatorConsole.Refresh()
    lv := OperatorConsole._ctrls["roster"]
    AssertEq(lv.GetCount(), 2, "Roster ListView contains both devices")
    AssertEq(lv.GetCount("Col"), 6, "Roster ListView has 6 columns including Battery / Net")

    androidCol5 := ""
    webCol5 := ""
    Loop lv.GetCount() {
        rName := lv.GetText(A_Index, 1)
        if (rName = "Podium Pixel")
            androidCol5 := lv.GetText(A_Index, 5)
        if (rName = "Browser Guest")
            webCol5 := lv.GetText(A_Index, 5)
    }
    AssertEq(androidCol5, "⚠ 11% • Wi-Fi", "Android row renders low battery warning + Wi-Fi in column 5")
    AssertEq(webCol5, "—", "Web/legacy row renders em-dash fallback in column 5")
    AssertTrue(InStr(OperatorConsole._ctrls["gbRoster"].Text, "Low Podium Battery") > 0, "Roster GroupBox header highlights low podium battery warning")

    ; Plugging device in clears the low-battery GroupBox warning
    chgObj := JsonCodec.Parse('{"type":"ping","batteryPct":11,"isCharging":true,"networkType":"Wi-Fi"}')
    hb._UpdateDeviceHealth("dev-android-1", chgObj)
    OperatorConsole.Refresh()
    AssertTrue(InStr(OperatorConsole._ctrls["gbRoster"].Text, "Low Podium Battery") = 0, "Charging device clears low podium battery warning in GroupBox header")

    OperatorConsole.Close()
    g_HostCompanionBridge := ""
    try FileDelete(pIni)
} catch as err {
    g_Fail += 1
    g_Log .= "UNCAUGHT EXCEPTION: " err.Message " (" err.File ":" err.Line ")`n"
}

out := "PASS=" g_Pass " FAIL=" g_Fail "`n" g_Log
FileAppend(out, "*", "UTF-8")
ExitApp(g_Fail > 0 ? 1 : 0)
