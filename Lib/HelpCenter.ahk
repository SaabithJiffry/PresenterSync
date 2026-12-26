; ==============================================================================
; Module: HelpCenter.ahk
; Description: Comprehensive searchable Help knowledge base, System Tray menu
;              encyclopedia, Feature A-Z reference, and live GDI+ Annotated HUD
;              visual diagram renderer for PresenterSync & PresenterSync Remote.
; ==============================================================================

/**
 * Returns the 8 numbered HUD anatomy items shown in the interactive visual diagram
 * for the Primary 4-Tier HUD.
 */
GetPrimaryHudAnatomyItems() {
    return [
        {
            id: 1,
            tag: "[1] STREAM",
            pillTitle: "STREAM Status, Live Bitrate & Health Popover (Layer 5 Left)",
            tier: "Layer 5 (OBS WebSocket v5 Only — Top Row Left)",
            summary: "Read-only live OBS stream status, real-time Kbps bitrate, and clickable Stream Health Popover.",
            states: "• Slate OFF: Not streaming.`r`n• Rose/Red LIVE: Broadcast active + live Kbps bitrate badge.`r`n• Amber/Orange WARN: Dropped/skipped frames or congestion >= 35%.",
            actions: "• Short-Click: Opens the capture-safe Stream Details Popover (Bitrate Kbps, Skipped Frames, Congestion %, Duration) without stealing focus.`r`n• Left-Drag: Moves the entire HUD stack.`r`n• Right-Click: Opens the System Tray menu.",
            configWhere: "• All extra HUD rows default OFF on fresh installs (only Mute pill stays ON).`r`n• Opt in via Tray -> Indicator Appearance -> Show Stream & Bitrate HUD`r`n• Disable anytime with Tray -> Disable All Extra HUDs`r`n• Control Center -> OBS & Stream / HUD & Theme"
        },
        {
            id: 2,
            tag: "[2] VCAM",
            pillTitle: "Virtual Camera Indicator (Layer 3 Right)",
            tier: "Layer 3 (OBS WebSocket v5 Only — OBS Rec + VCam Row Right)",
            summary: "Displays whether OBS Virtual Camera is actively feeding Zoom, Teams, or Meet and toggles it via customizable 4-gesture mapping.",
            states: "• Slate VCAM: Virtual Camera is stopped.`r`n• Teal VCAM: Virtual Camera output is active.",
            actions: "• Short-Click / Gestures: Starts or stops OBS Virtual Camera (ToggleVirtualCam), customizable in Control Center -> HUD Gestures.`r`n• Left-Drag: Moves the entire HUD stack.`r`n• Right-Click: Opens the full tray menu.",
            configWhere: "• Tray -> Show Extra HUDs`r`n• Tray -> Indicator Appearance -> Show OBS Rec & VCam HUD`r`n• Control Center -> HUD & Theme -> Configure HUD Gestures"
        },
        {
            id: 3,
            tag: "[3] STUDIO/FRZ",
            pillTitle: "OBS Studio Mode & Freeze Filter Pills (Layer 4 Left/Mid)",
            tier: "Layer 4 (OBS WebSocket v5 — Flush 168px Text / 2-Row 80px Icon-Only)",
            summary: "Shows OBS Studio Mode ([STD]) alongside the opt-in OBS Freeze Filter pill ([FRZ], vector Snowflake icon in Icon-Only Mode) with Long-Press safety.",
            states: "• STUDIO: Slate OFF / Purple ON (Studio Mode active).`r`n• FREEZE: Ice-Blue FROZEN (active) / Slate FRZ (ready) / Dimmed NO FRZ (none on active scene).`r`n• Icon-Only Mode (80px): Places [STD] + [FRZ Snowflake] side-by-side cleanly above a full-width 80px [Scene] pill.",
            actions: "• Hold ~0.6s (Amber ring): Safely toggles Studio Mode or OBS Freeze Filter (cancels automatically if dragged or if scene changes mid-hold).`r`n• Global Hotkey: Optional FreezeFilterHotkey in Control Center -> Profiles & Sys.",
            configWhere: "• Tray -> HUD Panels & Visibility -> Show Studio & Scene HUD / Show Freeze Filter HUD`r`n• Control Center -> HUD & Theme -> Configure HUD Gestures"
        },
        {
            id: 4,
            tag: "[4] SCENE",
            pillTitle: "Active Program Scene, Switcher & Staged Scene Reset (Layer 4 Right)",
            tier: "Layer 4 (OBS WebSocket v5 — 84px Flush Text / Full 80px Icon-Only)",
            summary: "Displays the active OBS Program scene with smooth marquee scrolling, quick transitions, and optional Studio-Mode Staged Scene Reset.",
            states: "• Dark Slate Pill: Shows live Program Scene name with adaptive font sizing and smooth marquee when wider than the pill.`r`n• Icon-Only Mode: Gets its own full 80px row below [STD] [FRZ] so scene names stay legible.",
            actions: "• Short-Click / Gestures: Triggers Preview -> Program transition (Studio Mode) or Quick Scene Switcher. Optionally bind Staged Preview Scene Reset (Studio-Mode-only, skips live-Program shared sources).`r`n• Right-Click: Opens full Scene Switcher & Reset options.",
            configWhere: "• Tray -> Show Extra HUDs -> Show Studio & Scene HUD`r`n• Control Center -> HUD & Theme -> Configure HUD Gestures"
        },
        {
            id: 5,
            tag: "[5] REC + Timer",
            pillTitle: "OBS Recording Status & Elapsed Timer (Layer 3 Left)",
            tier: "Layer 3 (OBS WebSocket v5 — Decoupled from Zoom Recording)",
            summary: "Tracks 3-state OBS recording progress with true live elapsed timer sync and hold-to-stop safety.",
            states: "• Slate NOT REC: Idle / not recording.`r`n• Red REC 04:18: OBS recording active with live MM:SS (or H:MM:SS) timer.`r`n• Amber PAUSED 04:18: OBS recording paused.",
            actions: "• Short-Click / Hold: Pause/Resume or safely Stop recording via 2-stage hold rings (customizable per-pill in HUD Gestures).`r`n• Left-Drag: Moves the entire HUD stack.`r`n• Right-Click: Opens the Tray menu.",
            configWhere: "• Tray -> Show Extra HUDs -> Show OBS Rec & VCam HUD`r`n• Tray -> Indicator Appearance -> Show Recording Elapsed Timer`r`n• Control Center -> HUD & Theme -> Configure HUD Gestures"
        },
        {
            id: 6,
            tag: "[6] ZOOM LAYER",
            pillTitle: "Zoom Chat & Conferencing Recording Badges (Layer 2)",
            tier: "Layer 2 (Conferencing UIA — Zoom / Teams / Meet)",
            summary: "Monitors your selected conferencing app for unread chat messages and independent Zoom/meeting recording state.",
            states: "• Slate CHAT / Bright Blue '2 NEW': Live unread chat notification count.`r`n• Z-REC / Z-PAUSE: Dedicated conferencing recording status decoupled from OBS Recording.",
            actions: "• Short-Click: Clears unread highlight and brings the active meeting window to the front (or toggles conferencing recording on Z-REC).`r`n• Left-Drag / Right-Click: Move stack or open Tray menu.",
            configWhere: "• Tray -> Show Extra HUDs -> Show Zoom Chat & Zoom Rec HUD`r`n• Tray -> Settings -> Conferencing Platform (Zoom / Teams / Meet)`r`n• Tray -> Enable Zoom Monitoring (Ctrl+Alt+F12)"
        },
        {
            id: 7,
            tag: "[7] LIVE/MUTE",
            pillTitle: "Primary Mic Status Pill & 4-Gesture Guardrails (Layer 1 Bottom)",
            tier: "Layer 1 (Core Always-Visible Base Pill — Bottom Row)",
            summary: "Unmistakable always-on-top microphone status indicator with two-stage hold rings, fade-pop animation, and breathing pulse.",
            states: "• Bright Green LIVE: Microphone is unmuted / live on air.`r`n• Red MUTED (Pulses): Microphone is muted and pulses gently (or aggressively) so you never talk into a muted mic.`r`n• Hold Rings: Stage 1 Amber (~600ms) -> Stage 2 Cyan/Red (~1400ms); dragging >= 4px cancels gestures safely.",
            actions: "• Customize Single Tap, Double Tap, Long Press, and Very Long Press independently via Control Center -> HUD & Theme -> Configure 4-Gesture Mapping.`r`n• Hardware Clicker: Press pointer button (default b), or HOLD >= 350ms for Cough Push-to-Mute.`r`n• Left-Drag / Right-Click: Reposition entire stack (supports 1.25x scale) or open System Tray menu.",
            configWhere: "• Tray -> Show Mute Indicator (Ctrl+Shift+F12)`r`n• Control Center -> HUD & Theme -> Configure 4-Gesture Mapping`r`n• Tray -> Disable All Extra HUDs (keeps only this Core Mic pill active)"
        },
        {
            id: 8,
            tag: "[8] VU / Grab",
            pillTitle: "Live CoreAudio Voice Meter Bar & Smart Gestures",
            tier: "Overlay Mechanics (Applies Across All HUD Tiers)",
            summary: "Real-time white peak bar inside the LIVE pill driven locally by Windows CoreAudio, plus Magnetic Snapping, Auto-Dodge, and Click-Through.",
            states: "• Glowing White Bottom Bar: Rises/falls with actual mic audio using zero OBS WebSocket bandwidth.`r`n• Auto-Dodge: Fades stack to 15% ghost pass-through on mouse hover.`r`n• Click-Through: Mouse clicks pass underneath (hold Alt to drag/click).",
            actions: "• Drag near screen edges/centers or OBS/PPT/Zoom/Teams windows for 14px Magnetic Snapping.`r`n• Hold Alt while Click-Through or Auto-Dodge is ON to grab or click any pill anytime.",
            configWhere: "• Tray -> Indicator Appearance -> Show Live Voice Activity Bar`r`n• Tray -> Indicator Appearance -> Magnetic Edge/Window Snap / Auto-Dodge / Click-Through`r`n• Tray -> Indicator Appearance -> Interactive HUD Click Actions"
        }
    ]
}

/**
 * Returns the 4 numbered anatomy items for the Remote Companion's 1-tier Mic HUD.
 */
GetRemoteHudAnatomyItems() {
    return [
        {
            id: 1,
            tag: "[1] Mic State",
            pillTitle: "Remote Mic & Grouped Scene HUD (LIVE / MUTED / Offline)",
            tier: "PresenterSync Remote (Smart Board & Secondary PC Companion)",
            summary: "Displays real-time microphone mute state synchronized from your Primary streaming PC over LAN or the Internet Relay.",
            states: "• Bright Green LIVE: Mic is open on host PC.`r`n• Red MUTED (Pulses): Mic is muted on host PC and pulses steadily.`r`n• Slate OFFLINE: Searching for host or LAN disconnected (uses your full chosen Transparency Level).`r`n• Amber PW REQ (Lock Icon): Host OBS WebSocket or Bridge requires a password (none configured yet).`r`n• Crimson AUTH ERR (Error Icon): Supplied password or pairing code was rejected (4009 / Bridge auth error).",
            actions: "• Press Pointer Mute Button (default b) or short-click the pill to toggle mic Mute/Unmute.`r`n• Toggle Pointer Mute Control ON/OFF with Ctrl+F12 (HUD still stays live when OFF).",
            configWhere: "• Tray -> Show Mute Indicator`r`n• Tray -> Pointer Controls -> Enable Pointer Mute`r`n• Tray -> Indicator Appearance -> Show Text Label / HUD Color Preset"
        },
        {
            id: 2,
            tag: "[2] Gestures",
            pillTitle: "Unified 4-Gesture Selector, Staged Reset & Cough Hold",
            tier: "PresenterSync Remote Quick Interaction (Mute + Optional Scene Pills)",
            summary: "Configure Single Tap, Double Tap, Long Press (600ms Amber), and Really Long Press (1400ms Cyan/Red) for both Mute and optional Scene pills via the compact Indicator Selector.",
            states: "• Drag-Cancels-Gesture Safety: Moving > 3px cancels pending holds/taps cleanly.`r`n• Optional Staged Scene Reset: Bindable on Scene pill (resets staged Preview scene only, never touches live Program sources).",
            actions: "• Configure via Remote Tray -> Indicator Appearance -> Configure HUD Gestures & Reset Delay...`r`n• Hold Mute Button >= 350ms when Cough / Push-to-Mute is enabled to mute temporarily until release.",
            configWhere: "• Remote Tray -> Pointer Controls -> Enable Cough / Push-to-Mute (Hold)`r`n• Remote Tray -> Indicator Appearance -> Configure HUD Gestures & Reset Delay..."
        },
        {
            id: 3,
            tag: "[3] Drag & Snap",
            pillTitle: "Touchscreen Drag, Magnetic Snap & 0.25x-5.0x Scale",
            tier: "Smart Board Positioning & Sizing",
            summary: "Drag smoothly with a finger or mouse anywhere on the pill; position saves automatically across restarts.",
            states: "• Magnetic Snap: Aligns within 14px to monitor work-area edges/centers or open windows.`r`n• Large-Display Scales: Supports Gigantic (x5.0) for 65`"-86`" 4K interactive boards.",
            actions: "• Left-Drag anywhere to move.`r`n• Reset via Tray -> Indicator Appearance -> Reset Indicator Position.",
            configWhere: "• Tray -> Indicator Appearance -> Indicator Scale`r`n• Tray -> Indicator Appearance -> Magnetic Edge/Window Snap`r`n• Tray -> Indicator Appearance -> Transparency Level / Corner Style (Pill, Rounded, Crisp)"
        },
        {
            id: 4,
            tag: "[4] Privacy & Top",
            pillTitle: "Capture Exclusion, Topmost Recovery, Alerts & Dodge",
            tier: "Screen-Share Privacy, Multi-Monitor Safety & Recovery",
            summary: "Universal screen-capture exclusion for HUDs and all Remote windows, automatic fullscreen-slide topmost recovery, single-monitor alert clamping, and granular alert switches.",
            states: "• Exclude HUDs & Windows from Screen Capture (Default ON): Applies WDA_EXCLUDEFROMCAPTURE live to HUDs and all Remote windows/alerts; disable live when you want them visible in OBS/Zoom recordings.`r`n• Topmost Watchdog & Single-Monitor Alerts: Keeps pills above fullscreen slides with zero Monitor 2 alert bleed.",
            actions: "• Right-Click pill for Tray Menu -> Bring HUD to Front / Restart Pill (re-asserts Z-order without dropping Bridge/OBS).`r`n• Hold Alt to temporarily drag/click while Auto-Dodge or Click-Through is active.",
            configWhere: "• Remote Tray -> Behavior & Privacy -> Exclude HUDs & Windows from Screen Capture`r`n• Remote Connection & Pairing -> Alert Notifications / Exclude HUDs & Windows"
        }
    ]
}

/**
 * Returns the complete curated Help Knowledge Base covering:
 *  - Category "HUD": every HUD indicator & interaction gesture
 *  - Category "Tray": every single Primary & Remote Tray Menu item and submenu
 *  - Category "Features": complete plain-English feature encyclopedia A-Z
 *  - Category "Shortcuts": global hotkeys, clicker mapping, fallback shortcuts
 *  - Category "Remote": Smart Board / secondary device setup & networking
 */
GetHelpKnowledgeBase() {
    static cache := ""
    if IsObject(cache)
        return cache

    entries := []

    ; Helper to append normalized entries concisely
    Add(id, cat, group, title, menuPath, shortcut, defVal, summary, body, keywords := "", hudId := 0, jumpAction := "") {
        entries.Push({
            id: id,
            cat: cat,
            group: group,
            title: title,
            menuPath: menuPath,
            shortcut: shortcut,
            defVal: defVal,
            summary: summary,
            body: body,
            keywords: keywords,
            hudId: hudId,
            jumpAction: jumpAction,
            searchBlob: StrLower(title " " menuPath " " group " " cat " " shortcut " " defVal " " summary " " body " " keywords)
        })
    }

    ; ==========================================================================
    ; 1. HUD INDICATORS & GESTURES (Visual Anatomy [1]-[8] & Remote [1]-[4])
    ; ==========================================================================
    for item in GetPrimaryHudAnatomyItems() {
        fullBody := item.summary "`r`n`r`nCOLOR & VISUAL STATES`r`n" item.states "`r`n`r`nHOW TO USE`r`n" item.actions "`r`n`r`nWHERE TO CONFIGURE`r`n" item.configWhere
        Add("hud-" item.id, "HUD", "HUD Indicators & Gestures", item.tag " - " item.pillTitle, item.tier, "Short-click / Drag / Right-click", "Shown automatically per active mode", item.summary, fullBody, "hud pill indicator bar meter row " item.tag " " item.pillTitle, item.id)
    }
    for rItem in GetRemoteHudAnatomyItems() {
        rBody := rItem.summary "`r`n`r`nCOLOR & VISUAL STATES`r`n" rItem.states "`r`n`r`nHOW TO USE`r`n" rItem.actions "`r`n`r`nWHERE TO CONFIGURE`r`n" rItem.configWhere
        Add("rhud-" rItem.id, "HUD", "Remote 1-Tier Mic HUD", rItem.tag " - " rItem.pillTitle, rItem.tier, "Tap / Hold / Drag / Right-click", "1-Tier Mic Pill Always Shown", rItem.summary, rBody, "remote hud mic pill 1 tier " rItem.tag " " rItem.pillTitle, rItem.id)
    }

    ; ==========================================================================
    ; 2. COMPLETE SYSTEM TRAY MENU & SUBMENU REFERENCE (PRIMARY HOST)
    ; ==========================================================================
    Add("tray-ppt", "Tray", "Top-Level Quick Toggles", "Enable Full Pointer Controls (PPT + Mute)",
        "Tray > Enable Full Pointer Controls (PPT + Mute)", "Cycle with PptHotkey (default Ctrl+F12)", "OFF on fresh install (toggle ON to present)",
        "Arms PowerPoint slide key interception AND your clicker mic mute button.",
        "MENU ITEM: Enable Full Pointer Controls (PPT + Mute)`r`nLOCATION: Primary System Tray (Top section)`r`n`r`nWHAT IT DOES:`r`n• Intercepts slide navigation keys (PgUp/PgDn, Arrows, Space, Enter, Tab, Esc, Shift+F5) and forwards them in the background directly to PowerPoint using hybrid COM + ControlSend—even when OBS Studio or Zoom is focused.`r`n• Arms your Hardware Clicker Mute Button (default 'b') to toggle microphone mute.`r`n• Mutually exclusive with 'Enable Pointer Mute Only'.`r`n`r`nNOTE:`r`n• Automatically pauses while any PresenterSync settings window is active so typing doesn't flip your slides or mic.`r`n• Customize which slide keys are intercepted under Settings > Configure Pointer Intercepts.",
        "ppt powerpoint clicker full pointer controls slide route com controlsend")

    Add("tray-miconly", "Tray", "Top-Level Quick Toggles", "Enable Pointer Mute Only",
        "Tray > Enable Pointer Mute Only", "Cycle with PptHotkey (default Ctrl+F12)", "OFF",
        "Arms ONLY your clicker mute button while leaving all keyboard/arrow keys completely normal.",
        "MENU ITEM: Enable Pointer Mute Only`r`nLOCATION: Primary System Tray (Top section)`r`n`r`nWHAT IT DOES:`r`n• Leaves Arrow keys, PageUp/PageDown, Space, Enter, Tab, and Esc untouched for normal laptop typing or browser work.`r`n• Keeps ONLY your Hardware Clicker Mute Button (default 'b') active to mute/unmute your microphone cleanly from anywhere.`r`n• Automatically turns off 'Enable Full Pointer Controls (PPT + Mute)'.",
        "pointer mute only mic only clicker normal typing")

    Add("tray-ws", "Tray", "Top-Level Quick Toggles", "Enable OBS WebSocket Sync",
        "Tray > Enable OBS WebSocket Sync", "WsHotkey (default Alt+F12)", "OFF until enabled",
        "Connects PresenterSync directly to OBS Studio WebSocket v5 (port 4455) for 4-tier live telemetry.",
        "MENU ITEM: Enable OBS WebSocket Sync`r`nLOCATION: Primary System Tray (Live Sync section)`r`n`r`nWHAT IT DOES:`r`n• Connects over local TCP WebSocket (ws://127.0.0.1:4455) using SHA-256 OBS WebSocket v5 authentication.`r`n• Enables 2-way instant synchronization for Mic Mute, 3-state Recording (NOT REC / REC MM:SS / PAUSED), Studio Mode, Active Program Scene + switcher, Live Stream status + dropped frame alerts, and Virtual Camera (VCAM).`r`n• In Audio Routing Mode 3 (Dual App Sync), automatically pushes OBS mute changes to your active conferencing app (Zoom / Teams / Meet).`r`n• Prompts for your OBS password if auth fails (code 4009) instead of silently failing.",
        "obs websocket ws sync port 4455 v5 4009 live scene record stream vcam")

    Add("tray-zoom", "Tray", "Top-Level Quick Toggles", "Enable Zoom Monitoring",
        "Tray > Enable Zoom Monitoring", "ZoomHotkey (default Ctrl+Alt+F12)", "OFF until enabled",
        "Enables background Windows UI Automation monitoring for Zoom, Microsoft Teams, or Google Meet without OBS.",
        "MENU ITEM: Enable Zoom Monitoring`r`nLOCATION: Primary System Tray (Live Sync section)`r`n`r`nWHAT IT DOES:`r`n• Polls your chosen conferencing platform (Zoom, Microsoft Teams, or Google Meet) via native Windows UI Automation (Lib\UIA.ahk).`r`n• Syncs your LIVE/MUTED mic pill, detects meeting Recording (Row 2), and reads Unread Chat message counts into the Row 2 CHAT badge—without needing OBS open.`r`n• Also switches between Zoom, Teams, or Meet under Settings > Conferencing Platform.`r`n• Mutually exclusive with OBS WebSocket Sync when toggled in the tray.",
        "zoom teams meet conferencing monitoring uia chat badge background")

    Add("tray-ind", "Tray", "Top-Level Quick Toggles", "Show Mute Indicator",
        "Tray > Show Mute Indicator", "IndHotkey (default Ctrl+Shift+F12)", "ON",
        "Shows or hides the entire floating GDI+ HUD stack cleanly.",
        "MENU ITEM: Show Mute Indicator`r`nLOCATION: Primary System Tray (HUD section)`r`n`r`nWHAT IT DOES:`r`n• Completely shows or hides all floating HUD overlay pills (Row 1 Mic and Rows 2-4 if enabled).`r`n• Automatically pauses the breathing mute pulse, Voice Activity meter timer, and Auto-Dodge timer when hidden to consume zero CPU.`r`n• Quick shortcut: press Ctrl+Shift+F12 anytime (or right-click the tray icon to bring it back).",
        "show mute indicator hide unhide visibility toggle hud")

    Add("tray-extra", "Tray", "Top-Level Quick Toggles", "Show Extra HUDs / Disable All Extra HUDs",
        "Tray > HUD Panels & Visibility > Show Extra HUDs / Disable All Extra HUDs", "None (also inside Help > Live Status & Control Center)", "OFF on fresh install (Core Mic pill only)",
        "Toggles the upper 4 telemetry layers (Zoom Chat/Rec, OBS Rec/VCam, Studio/Freeze/Scene, Stream/Bitrate) above the Core Mic pill.",
        "MENU ITEM: Show Extra HUDs & 1-Click Disable All Extra HUDs`r`nLOCATION: Primary System Tray (HUD Panels & Visibility)`r`n`r`nWHAT IT DOES:`r`n• Fresh Installs Default OFF: Only Layer 1 (Core LIVE/MUTED Mic pill) is visible by default so new setups stay minimal.`r`n• When Opted In: Independently enable Layer 2 (Zoom Chat + Zoom Recording), Layer 3 (OBS Rec + Virtual Camera), Layer 4 (Studio Mode + Freeze Filter + Active Scene), and Layer 5 (Stream + Live Bitrate).`r`n• 1-Click 'Disable All Extra HUDs': Immediately hides all upper layers while keeping your Core Mic pill live.",
        "show extra huds disable all extra huds 5 layers tiers stack compact rec chat studio freeze scene stream bitrate")

    Add("tray-app-text", "Tray", "Indicator Appearance Submenu", "Indicator Appearance > Show Text Label",
        "Tray > Indicator Appearance > Show Text Label", "Also inside Help > Live Status & Control Center", "OFF (Compact Icon Mode)",
        "Switches HUD pills between compact Icon-Only width (80px base) and Icon + Label mode (168px base).",
        "MENU ITEM: Indicator Appearance > Show Text Label`r`n`r`nWHAT IT DOES:`r`n• When OFF (Default): Compact minimal icon pills (80px base width) ideal for corners and small screens.`r`n• When ON: Widens the stack (168px base) to show crisp readable labels: LIVE / MUTED, REC 04:18 / NOT REC / PAUSED, X NEW / CHAT, STUDIO, Scene Name, STREAM LIVE/WARN/OFF, and VCAM.",
        "show text label compact icon mode live muted words")

    Add("tray-app-mono", "Tray", "Indicator Appearance Submenu", "Indicator Appearance > Use Monochromatic Icon",
        "Tray > Indicator Appearance > Use Monochromatic Icon", "None", "OFF (Crisp White Icons)",
        "Switches HUD glyph icons from white to palette-matched high-contrast dark/tinted glyphs.",
        "MENU ITEM: Indicator Appearance > Use Monochromatic Icon`r`n`r`nWHAT IT DOES:`r`n• Off: Crisp white icons on colored pill backgrounds.`r`n• On: Tints each icon to a deep palette-matched tone (e.g. dark forest green on LIVE green pill, dark crimson on MUTED red pill) for a subtle low-glare studio aesthetic.",
        "monochromatic icon mono color white glyph style")

    Add("tray-app-corners", "Tray", "Indicator Appearance Submenu", "Indicator Appearance > Corner Style (Pill / Rounded / Crisp)",
        "Tray > Visual Style & Sizing > Corner Style / Control Center > HUD & Theme", "None", "Rounded (Default)",
        "Choose between 3 HUD corner geometries: Pill (full capsule), Rounded (default balanced rectangle), or Crisp (subtle micro-curve).",
        "MENU ITEM: Visual Style & Sizing > Corner Style`r`n`r`nWHAT IT DOES:`r`n• Pill: Full stadium capsule pills (corner radius = half pill height).`r`n• Rounded (Default): Balanced boxy rounded-rectangle corners (~8px on Layer 1 Mic pill, ~6–7px on upper rows, scaled by Indicator Scale).`r`n• Crisp (Subtle): Near-rectangular broadcast-tally geometry with subtle micro-curved edges (~3.75px on Layer 1, ~2.5–3px on upper rows).",
        "corner style sleek corners capsule pill rounded crisp sharp square border radius")

    Add("tray-app-pulse", "Tray", "Indicator Appearance Submenu", "Indicator Appearance > Aggressive Mute Pulse",
        "Tray > Indicator Appearance > Aggressive Mute Pulse", "None", "OFF (Gentle 60% floor)",
        "Increases breathing pulse speed and depth (down to 20% opacity) while your mic is muted.",
        "MENU ITEM: Indicator Appearance > Aggressive Mute Pulse`r`n`r`nWHAT IT DOES:`r`n• Off: Smooth gentle breathing fade down to 60% opacity when MUTED.`r`n• On: Urgent, deeper pulsing animation (15ms step, 20% minimum opacity) so an accidental mute during a presentation is impossible to miss.",
        "aggressive mute pulse breathing flash warn opacity")

    Add("tray-app-cue", "Tray", "Indicator Appearance Submenu", "Indicator Appearance > Mute Audio Cue (Beep)",
        "Tray > Indicator Appearance > Mute Audio Cue (Beep)", "None", "OFF (Non-destructive default)",
        "Plays a crisp 2-tone acoustic chime whenever mic state transitions between LIVE and MUTED.",
        "MENU ITEM: Indicator Appearance > Mute Audio Cue (Beep)`r`n`r`nWHAT IT DOES:`r`n• Off by default so speakers/streams aren't disturbed unless wanted.`r`n• On: Plays an asynchronous two-tone ascending chime when going LIVE and a descending confirmation tone when MUTED—great when eyes are on your class or slides instead of the monitor.",
        "audio cue beep sound chime tone mute unmute acoustic feedback")

    Add("tray-app-toast", "Tray", "Indicator Appearance Submenu", "Indicator Appearance > Mute Status Toast",
        "Tray > Indicator Appearance > Mute Status Toast", "None", "OFF (Non-destructive default)",
        "Displays a brief floating cursor tooltip ('MIC MUTED' / 'MIC LIVE') for 1.5s when mute changes.",
        "MENU ITEM: Indicator Appearance > Mute Status Toast`r`n`r`nWHAT IT DOES:`r`n• Off by default.`r`n• On: Shows a lightweight 1.5-second status banner next to your pointer whenever mute flips—handy if the main HUD is dragged onto another monitor or hidden.",
        "mute status toast tooltip popup cursor banner feedback")

    Add("tray-app-vu", "Tray", "Indicator Appearance Submenu", "Indicator Appearance > Show Live Voice Activity Bar",
        "Tray > Indicator Appearance > Show Live Voice Activity Bar", "None", "ON",
        "Displays a live local CoreAudio peak VU bar along the bottom edge of the LIVE pill.",
        "MENU ITEM: Indicator Appearance > Show Live Voice Activity Bar`r`n`r`nWHAT IT DOES:`r`n• Samples your Windows default capture microphone via CoreAudio (IAudioMeterInformation::GetPeakValue) locally every 65ms—zero OBS WebSocket bandwidth overhead!`r`n• Draws a sleek luminous white bar along the bottom edge of the green LIVE pill as you speak so you have proof your mic is picking up audio.`r`n• Automatically flattens when MUTED.",
        "voice activity bar vu meter peak coreaudio mic level live bar")

    Add("tray-app-rectimer", "Tray", "Indicator Appearance Submenu", "Indicator Appearance > Show Recording Elapsed Timer",
        "Tray > Indicator Appearance > Show Recording Elapsed Timer", "None", "ON",
        "Shows live elapsed recording time ('REC MM:SS' or 'PAUSED MM:SS') inside Row 2 REC pill.",
        "MENU ITEM: Indicator Appearance > Show Recording Elapsed Timer`r`n`r`nWHAT IT DOES:`r`n• Reads active recording duration from OBS WebSocket on connect and ticks forward live every second while recording.`r`n• Freezes accurately when PAUSED and resets on stop.`r`n• Note: Requires 'Show Text Label' ON to display numerals inside the pill.",
        "recording elapsed timer stopwatch duration rec mm:ss paused")

    Add("tray-app-stream", "Tray", "Indicator Appearance Submenu", "HUD Panels & Visibility > Show Stream & Bitrate HUD (Layer 5)",
        "Tray > HUD Panels & Visibility > Show Stream & Bitrate HUD", "Short-Click for Details Popover", "OFF on fresh install (Opt-In)",
        "Toggles Layer 5 (OBS Live Stream status + live Kbps Bitrate pill with capture-safe Stream Details Popover).",
        "MENU ITEM: Show Stream & Bitrate HUD (Layer 5)`r`n`r`nWHAT IT DOES:`r`n• Shown whenever opted in alongside OBS WebSocket Sync.`r`n• Left Pill (STREAM): Red/Rose LIVE while broadcasting, switches to orange WARN on reconnect, congestion >= 35%, or dropped/skipped frames.`r`n• Right Pill (Bitrate): Displays real-time Kbps synced directly from OBS.`r`n• Short-Click either pill to open the focus-free, capture-safe Stream Details Popover (Bitrate Kbps, Skipped Frames, Congestion %, Duration).",
        "stream bitrate popover layer 5 tier hud dropped frames congestion virtual camera")

    Add("tray-app-clicks", "Tray", "Indicator Appearance Submenu", "Indicator Appearance > Interactive HUD Click Actions",
        "Tray > Indicator Appearance > Interactive HUD Click Actions", "None", "ON",
        "Enables or disables short-click actions on HUD pills without affecting drag or right-click.",
        "MENU ITEM: Indicator Appearance > Interactive HUD Click Actions`r`n`r`nWHAT IT DOES:`r`n• When ON: A quick short click (<= 3px mouse movement, < 400ms hold) on ANY pill triggers its quick-action (toggle Mute, toggle Rec, focus Chat, toggle Studio Mode, open Scene menu, toggle VCam, or inspect Stream stats).`r`n• Dragging (> 3px or longer hold) ALWAYS moves the stack cleanly without misfiring a click action.`r`n• Turn OFF if you want the HUD purely visual with no accidental clicks.",
        "interactive hud click actions short click drag toggle pills")

    Add("tray-app-snap", "Tray", "Indicator Appearance Submenu", "Indicator Appearance > Magnetic Edge/Window Snap",
        "Tray > Indicator Appearance > Magnetic Edge/Window Snap", "None", "ON",
        "Snaps the HUD stack cleanly within 14px to monitor work-area edges/centers and key app windows.",
        "MENU ITEM: Indicator Appearance > Magnetic Edge/Window Snap`r`n`r`nWHAT IT DOES:`r`n• On drag release, checks within 14px against all monitor work-area outer edges and centers, plus visible OBS Studio, PowerPoint, Zoom, and Teams window borders.`r`n• Snaps flush so your overlay sits neatly aligned with corners, sidebars, or presentation edges.",
        "magnetic snap edge window align 14px drag dock monitor")

    Add("tray-app-clickthru", "Tray", "Indicator Appearance Submenu", "Indicator Appearance > Click-Through HUD (Hold Alt)",
        "Tray > Indicator Appearance > Click-Through HUD (Hold Alt)", "Hold Alt to grab/click", "OFF",
        "Applies WS_EX_TRANSPARENT so clicks pass straight through the HUD to underlying apps; hold Alt to drag.",
        "MENU ITEM: Indicator Appearance > Click-Through HUD (Hold Alt)`r`n`r`nWHAT IT DOES:`r`n• Lets you interact with buttons, menus, or slide tools directly beneath the HUD without ever hitting the HUD by mistake.`r`n• Need to move or right-click the HUD? Hold down Alt—within 80ms the HUD temporarily becomes solid/clickable so you can drag, click, or right-click, then resumes click-through when Alt is released!",
        "click through transparent ws_ex_transparent alt hold pass through")

    Add("tray-app-dodge", "Tray", "Indicator Appearance Submenu", "Indicator Appearance > Auto-Dodge HUD on Hover",
        "Tray > Indicator Appearance > Auto-Dodge HUD on Hover", "Hold Alt to interact", "OFF",
        "Fades the HUD to 15% ghost click-through opacity whenever your cursor moves over it.",
        "MENU ITEM: Indicator Appearance > Auto-Dodge HUD on Hover`r`n`r`nWHAT IT DOES:`r`n• Keeps the HUD fully visible at your chosen opacity while you speak—until your mouse cursor approaches it.`r`n• When the cursor enters the HUD stack bounds (unless holding Alt), the stack ghosts to ~15% opacity and allows clicks right through to anything hidden underneath, then restores automatically when your cursor leaves!",
        "auto dodge hover ghost fade pass through alt hold")

    Add("tray-app-opacity", "Tray", "Indicator Appearance Submenu", "Indicator Appearance > Transparency Level",
        "Tray > Indicator Appearance > Transparency Level > Solid (100%) / Frosted (85%) / Ghost (50%)", "None", "Frosted (85%)",
        "Sets the baseline opacity of all HUD overlay pills: Solid (100%), Frosted (85%), or Ghost (50%).",
        "MENU ITEM: Indicator Appearance > Transparency Level`r`nOPTIONS:`r`n• Solid (100% / Alpha 255): Completely opaque maximum legibility.`r`n• Frosted (85% / Alpha 220 - Default): Sleek translucent finish that stays readable over slides.`r`n• Ghost (50% / Alpha 127): Subtle low-profile presence for busy workspaces.",
        "transparency opacity solid 100 frosted 85 ghost 50 alpha")

    Add("tray-app-scale", "Tray", "Indicator Appearance Submenu", "Indicator Appearance > Indicator Scale",
        "Tray > Indicator Appearance > Indicator Scale > Tiny (x0.25) ... Gigantic (x5.0)", "None", "Normal (x1.0)",
        "Resizes the entire GDI+ HUD stack crisply across 8 preset scales from 0.25x up to 5.0x for 4K walls.",
        "MENU ITEM: Indicator Appearance > Indicator Scale`r`nOPTIONS:`r`n• Tiny (x0.25), Small (x0.5), Normal (x1.0), Large (x1.5), Huge (x2.0), Massive (x2.5), Colossal (x3.0), Gigantic (x5.0).`r`n• Every GDI+ vector rounded pill, icon, label width, marquee speed, and row gap recalculates pixel-perfectly on every monitor DPI—ideal for both compact 1080p laptops and 86`" 4K Smart Boards.",
        "indicator scale resize size tiny small normal large huge massive colossal gigantic 0.25 0.5 1.0 1.5 2.0 2.5 3.0 5.0")

    Add("tray-app-theme", "Tray", "Indicator Appearance Submenu", "Indicator Appearance > App Theme",
        "Tray > Indicator Appearance > App Theme > Follow System / Dark Mode / Light Mode", "Also in Help > Live Status", "Follow System",
        "Themes all PresenterSync dialogs, Control Center, Help, and Tray Menus across Dark, Light, or Windows System mode.",
        "MENU ITEM: Indicator Appearance > App Theme`r`nOPTIONS:`r`n• Follow System (Default): Matches Windows 11/10 dark/light personalization live.`r`n• Dark Mode: Forces Windows 11 Explorer dark surfaces (#202020 / #2C2C2C) across windows & menus.`r`n• Light Mode: Forces crisp Fluent light surfaces (#F3F3F3 / #FFFFFF).",
        "app theme follow system dark mode light mode fluent win11")

    Add("tray-app-preset", "Tray", "Indicator Appearance Submenu", "Indicator Appearance > HUD Color Preset",
        "Tray > Indicator Appearance > HUD Color Preset > Standard / Colorblind Safe / OLED Stealth / Broadcast Tally / Cyber Ocean", "None", "Standard",
        "Applies one of 5 curated color palettes across all HUD tiers immediately.",
        "MENU ITEM: Indicator Appearance > HUD Color Preset`r`nPRESETS:`r`n1. Standard (Default): Classic Green LIVE / Red MUTED + vivid status hues.`r`n2. Colorblind Safe: Scientifically tuned Okabe-Ito Blue LIVE / Burnt-Orange MUTED palette so red-green colorblind presenters distinguish states effortlessly.`r`n3. OLED Stealth: Ultra-low-glare deep charcoal fills with high-contrast glowing icons.`r`n4. Broadcast Tally: Classic TV studio emerald/crimson/purple/sky tally colors.`r`n5. Cyber Ocean: Vivid cyan LIVE / magenta MUTED / midnight slate finish.",
        "hud color preset palette standard colorblind safe oled stealth broadcast tally cyber ocean theme")

    Add("tray-app-resetpos", "Tray", "Indicator Appearance Submenu", "Indicator Appearance > Reset Indicator Position",
        "Tray > Indicator Appearance > Reset Indicator Position", "None", "Bottom-Right Corner",
        "Snaps the floating HUD stack immediately back to the default bottom-right primary monitor corner.",
        "MENU ITEM: Indicator Appearance > Reset Indicator Position`r`n`r`nWHAT IT DOES:`r`n• Resets Position X/Y back to 'Default' and centers the HUD cleanly in the bottom-right corner above the taskbar—helpful if a secondary monitor was unplugged.",
        "reset indicator position lost monitor corner default coordinates")

    Add("tray-app-resetapp", "Tray", "Indicator Appearance Submenu", "Indicator Appearance > Restore Default Appearance",
        "Tray > Indicator Appearance > Restore Default Appearance", "None", "N/A (Action)",
        "Resets HUD scale, opacity, labels, corners, pulse, theme, palette, and smart hover flags back to clean defaults.",
        "MENU ITEM: Indicator Appearance > Restore Default Appearance`r`n`r`nWHAT IT DOES:`r`n• Restores Scale=1.0x, Opacity=85%, Theme=System, Preset=Standard, Text=OFF, Mono=OFF, CornerStyle=Rounded, Pulse=OFF, AudioCue=OFF, Toast=OFF, VoiceMeter=ON, RecTimer=ON, StreamHUD=ON, ClickActions=ON, MagneticSnap=ON, ClickThrough=OFF, AutoDodge=OFF.`r`n• Note: Does not erase your shortcuts, OBS password, or saved coordinates.",
        "restore default appearance factory reset hud look")

    Add("tray-cc", "Tray", "Settings Submenu", "Control Center... / Settings > Control Center (All Settings)...",
        "Tray > Control Center...  (and Settings > Control Center (All Settings)...)", "None", "Opens Unified 6-Tab Dashboard",
        "Opens the unified Fluent Control Center window containing all settings organized across 6 tabs.",
        "MENU ITEM: Control Center...`r`nLOCATION: Primary System Tray AND Settings Submenu`r`n`r`nWHAT IT DOES:`r`n• Opens one sleek Windows 11 Fluent 6-tab dashboard covering: Audio & Conf, OBS & Stream, Pointer, HUD & Theme, Remote, and Profiles & Sys.`r`n• Clicking 'Apply & Save' validates hotkeys, updates MicOverlay_Config.ini, rebinds hotkeys, switches telemetry backends, and refreshes HUD + Tray live—zero restart required!",
        "control center dashboard all settings apply save live")

    Add("tray-set-routing", "Tray", "Settings Submenu", "Settings > Audio Routing Mode",
        "Tray > Settings > Audio Routing Mode > 1: Pro OBS Setup / 2: Standard Direct Mic / 3: Dual App Sync", "Re-apply restarts app cleanly", "Chosen on First Launch",
        "Selects how microphone mute triggers are routed between OBS Studio and your conferencing app.",
        "MENU ITEM: Settings > Audio Routing Mode`r`nMODES:`r`n• 1: Pro OBS Setup (VB-Cable): Best when OBS processes your mic and feeds Zoom/Teams/Meet via VB-Cable. Mute commands target OBS directly.`r`n• 2: Standard Direct Mic (Zoom-Only): No OBS needed. Mute dispatches directly to Zoom/Teams/Meet and automatically enables the Companion Relay Bridge for PresenterSync Remote!`r`n• 3: Dual App Sync (OBS + Zoom): Keeps OBS AND your Conferencing app synchronized two-way so muting either app updates both.",
        "audio routing mode vb-cable mode 1 mode 2 mode 3 dual app sync")

    Add("tray-set-wizard", "Tray", "Settings Submenu", "Settings > Run Audio Setup Wizard...",
        "Tray > Settings > Run Audio Setup Wizard...", "None", "Runs automatically on first launch",
        "Re-launches the quick initial setup dialog to pick your Audio Routing Mode and main mute shortcuts.",
        "MENU ITEM: Settings > Run Audio Setup Wizard...`r`n`r`nWHAT IT DOES:`r`n• Walks you step-by-step through choosing Routing Mode (1, 2, or 3) and configuring OBS Mute / Conferencing Mute fallback hotkeys.",
        "run audio setup wizard initial configuration")

    Add("tray-set-conf", "Tray", "Settings Submenu", "Settings > Conferencing Platform",
        "Tray > Settings > Conferencing Platform > Zoom / Microsoft Teams / Google Meet", "None", "Zoom",
        "Selects which conferencing app PresenterSync monitors via UIA and targets with mute hotkeys.",
        "MENU ITEM: Settings > Conferencing Platform`r`nOPTIONS:`r`n• Zoom (Default shortcut Alt+A, window ahk_exe Zoom.exe)`r`n• Microsoft Teams (Default shortcut Ctrl+Shift+M, window ms-teams.exe / Teams.exe)`r`n• Google Meet (Default shortcut Ctrl+D, browser tab 'Meet' in Chrome/Edge/Firefox/Brave)`r`n• Determines which UIA control signatures are read for Mic mute, Recording, and Unread Chat count.",
        "conferencing platform zoom microsoft teams google meet uia select")

    Add("tray-set-profiles", "Tray", "Settings Submenu", "Settings > Configuration Profiles",
        "Tray > Settings > Configuration Profiles > [Saved Profiles] / Save Current as New Profile... / Manage Profiles...", "None", "Default",
        "Create, save, switch between, and delete named configuration snapshots stored right inside your .ini.",
        "MENU ITEM: Settings > Configuration Profiles`r`n`r`nWHAT IT DOES:`r`n• Switch between named setups (e.g., 'Lecture Hall OBS', 'Morning Zoom Call', 'Smart Board 4K') in 1 click without losing settings.`r`n• Each snapshot stores Routing Mode, Platform, Hotkeys, Telemetry flags, HUD Theme/Palette/Scale, Position, and Pointer settings under [Profile:<Name>] in MicOverlay_Config.ini.`r`n• Clicking 'Save Current as New Profile...' or 'Manage Profiles...' opens the Profile Manager dialog ('Default' is protected against accidental deletion).",
        "configuration profiles save load switch delete manage presets ini")

    Add("tray-set-obs", "Tray", "Settings Submenu", "Settings > Change OBS Settings",
        "Tray > Settings > Change OBS Settings", "Save & Restart", "Port 4455, Target: Mic/Aux",
        "Configures OBS fallback Mute/Rec/Pause shortcuts, exact Audio Source Name, and WebSocket password.",
        "MENU ITEM: Settings > Change OBS Settings`r`n`r`nFIELDS:`r`n• OBS Mute Shortcut: Optional when WebSocket Sync is ON; required in Mode 1/3 when WebSocket is OFF.`r`n• Start/Stop Recording Shortcut (Default Ctrl+F9) & Pause/Resume (Default Ctrl+F10).`r`n• Exact OBS Audio Source Name (Default 'Mic/Aux'): Must match the exact capitalization in OBS Audio Mixer.`r`n• OBS WebSocket Password: Password configured under OBS Tools -> WebSocket Server Settings.",
        "change obs settings password mic aux hotkey target source")

    Add("tray-set-zoom", "Tray", "Settings Submenu", "Settings > Change Zoom Shortcuts",
        "Tray > Settings > Change Zoom Shortcuts", "Save & Restart", "Zoom !a, Teams ^+m, Meet ^d, Rec !r, Pause !p",
        "Customizes keyboard mute shortcuts for Zoom, Microsoft Teams, Google Meet, plus Zoom Rec/Pause keys.",
        "MENU ITEM: Settings > Change Zoom Shortcuts`r`n`r`nWHAT IT DOES:`r`n• Lets you customize the hotkeys PresenterSync sends (or observes) for Zoom Mute, Microsoft Teams Mute, Google Meet Mute, Zoom Start/Stop Rec, and Zoom Pause/Resume Rec.",
        "change zoom shortcuts conferencing teams meet rec pause hotkey")

    Add("tray-set-remmode", "Tray", "Settings Submenu", "Settings > Remote Network Mode",
        "Tray > Settings > Remote Network Mode > Same Router (LAN) / Different Networks (Internet)", "Applied live", "Same Router (LAN)",
        "Chooses how PresenterSync Remote connects: direct LAN WebSocket or encrypted Internet Relay bridge.",
        "MENU ITEM: Settings > Remote Network Mode`r`nMODES:`r`n• Same Router (LAN - Default): Lowest latency (< 2ms). Uses mDNS (.local) + all local Ethernet/Wi-Fi IPs.`r`n• Different Networks (Internet): Enables the Host Internet Pairing Relay (PS-XXXX-XXXX) so your Smart Board/secondary PC works even across university VLANs, separate routers, or mobile hotspots (and automatically activates whenever Mode 2 Conferencing-Only is used!).",
        "remote network mode lan internet wan relay router bridge pairing")

    Add("tray-set-reminfo", "Tray", "Settings Submenu", "Settings > Remote Companion Info...",
        "Tray > Settings > Remote Companion Info...", "Live auto-refresh + Pair Code", "N/A",
        "Shows live QR code, 6-char Session Code, Host Bridge :4456 status, live paired remotes, and WAN Relay code.",
        "MENU ITEM: Settings > Remote Companion Info...`r`n`r`nWHAT IT DOES:`r`n• Displays your offline QR Code (presentersync://connect?...), 6-character LAN Session Code (XXX-XXX) with New rotate button, Host Bridge port 4456 status, and live auto-refreshing paired/connected Windows & Android remote roster.`r`n• Also shows your computer's .local mDNS hostname, detected LAN IPv4 addresses, 'Copy Universal String to Clipboard', your WAN Relay Code (PS-XXXX-XXXX), and 'Close Remote Companion...'.",
        "remote companion info universal connection string ip mdns copy pairing code qr session 4456 live devices")

    Add("tray-set-closerem", "Tray", "Settings & Top-Level", "Close Remote Companion...",
        "Tray > Close Remote Companion...  (and Settings > Close Remote Companion...)", "Confirmed prompt", "Safe manual shutdown",
        "Sends an explicit confirmed shutdown signal to turn off PresenterSync_Remote on your secondary device.",
        "MENU ITEM: Close Remote Companion...`r`nLOCATION: Top-level Tray AND Settings Submenu`r`n`r`nWHAT IT DOES:`r`n• Opens a confirmation prompt and broadcasts an explicit 'CloseRemote' signal over OBS WebSocket (and/or Internet Relay) to close PresenterSync Remote on the Smart Board.`r`n• Designed safely so closing/restarting your Primary PC app NEVER shuts down your Remote PC by accident unless you explicitly confirm here.",
        "close remote companion shutdown secondary turn off smart board")

    Add("tray-set-ptrkey", "Tray", "Settings Submenu", "Settings > Change Pointer Mute Button",
        "Tray > Settings > Change Pointer Mute Button", "Capture OR type AHK key", "b",
        "Captures any wireless presenter button press (or typed AutoHotkey key name) to assign as your mic mute trigger.",
        "MENU ITEM: Settings > Change Pointer Mute Button`r`n`r`nWHAT IT DOES:`r`n• Opens the live Capture Dialog—simply press the mute/blank-screen/laser button on your clicker to capture its exact hardware key name.`r`n• Or click inside the box to type any AHK key (e.g. b, Tab, PgDn, Esc, Media_Play_Pause, F12) or 'None' to unbind.",
        "change pointer mute button hardware clicker key capture hwmutekey")

    Add("tray-set-cough", "Tray", "Settings Submenu", "Settings > Enable Cough / Push-to-Mute (Hold)",
        "Tray > Settings > Enable Cough / Push-to-Mute (Hold)", "Hold >= 350ms", "OFF (Standard Toggle)",
        "Turns a long press (>= 350ms) of your mute button into a temporary hold-to-mute that unmutes on release.",
        "MENU ITEM: Enable Cough / Push-to-Mute (Hold)`r`n`r`nWHAT IT DOES:`r`n• Short Tap (< 350ms): Behaves like a normal mute toggle (stays muted or live).`r`n• Hold (>= 350ms): Immediately mutes when pressed so you can cough, sip water, or whisper off-mic, then automatically flips back to LIVE the instant you release the button!`r`n• Supported identically on BOTH Primary Host and Remote Companion.",
        "cough push to mute hold gesture 350ms release temporary mute")

    Add("tray-set-intercept", "Tray", "Settings Submenu", "Settings > Configure Pointer Intercepts",
        "Tray > Settings > Configure Pointer Intercepts", "Save & Restart", "All 6 key groups ON",
        "Selects which slide navigation key groups are caught and sent to PowerPoint in Full PPT mode.",
        "MENU ITEM: Configure Pointer Intercepts`r`nCHECKBOXES:`r`n• Arrow Keys (Up, Down, Left, Right)`r`n• Page Keys (PgUp, PgDn — most clickers)`r`n• Spacebar, Enter Key, Tab Key, Escape Key`r`n• Note: Shift+F5 is always routed in Full PPT mode unless assigned as your Clicker Mute button.",
        "configure pointer intercepts arrows pgup pgdn space enter tab esc powerpoint")

    Add("tray-set-tester", "Tray", "Settings Submenu", "Settings > Launch Clicker Tester",
        "Tray > Settings > Launch Clicker Tester", "Close / Esc", "Live diagnostic tool",
        "Opens a live key-inspector window that displays the exact AutoHotkey key name sent by your clicker.",
        "MENU ITEM: Launch Clicker Tester`r`n`r`nWHAT IT DOES:`r`n• Press any button on your wireless presenter clicker to see its true AutoHotkey key name (for instance, 'b', 'Period', 'PgDn', 'Volume_Down', or 'F5').`r`n• Use this before setting 'Change Pointer Mute Button' if you aren't sure what key a button emits.",
        "launch clicker tester pointer tester diagnose key name")

    Add("tray-set-apphk", "Tray", "Settings Submenu", "Settings > Change App Shortcuts",
        "Tray > Settings > Change App Shortcuts", "Ctrl+F12 / Alt+F12 / etc.", "Save & Restart",
        "Rebinds all 6 global PresenterSync keyboard shortcuts (Pointer, WS, Conf, HUD, Suspend, Exit).",
        "MENU ITEM: Change App Shortcuts`r`nCONTROLS:`r`n• Cycle Pointer Mode (Default: Ctrl+F12)`r`n• Toggle OBS WebSocket (Default: Alt+F12)`r`n• Toggle Conf Monitor (Default: Ctrl+Alt+F12)`r`n• Toggle Indicator (Default: Ctrl+Shift+F12)`r`n• Suspend Hotkeys (Default: Ctrl+Alt+Shift+F12)`r`n• Exit PresenterSync (Default: Alt+Shift+F12)`r`n(Also editable live without restart in Control Center > Profiles & Sys!)",
        "change app shortcuts global hotkeys rebind cycle pointer suspend exit")

    Add("tray-set-startup", "Tray", "Settings Submenu", "Settings > Start with Windows",
        "Tray > Settings > Start with Windows", "None", "OFF (Explicit opt-in only)",
        "Adds or removes PresenterSync from your current Windows user Run startup registry key.",
        "MENU ITEM: Start with Windows`r`n`r`nWHAT IT DOES:`r`n• Strictly OFF by default so PresenterSync never alters your Windows startup silently.`r`n• When checked ON, registers PresenterSync (or PresenterSync Remote) under HKCU\Software\Microsoft\Windows\CurrentVersion\Run so your presenter overlay boots automatically when you sign in.",
        "start with windows autostart boot login registry run hkcu")

    Add("tray-app-capture", "Tray", "Indicator Appearance Submenu", "Behavior & Privacy > Exclude HUDs & Windows from Screen Capture",
        "Tray > Behavior & Privacy > Exclude HUDs & Windows from Screen Capture (Control Center > HUD & Theme)", "Live Toggle (No Restart)", "ON (Capture-Safe Default)",
        "Universal live toggle controlling whether floating HUDs AND all PresenterSync dialogs, Help/About windows, Operator Console, and alerts are hidden from OBS/Zoom/screen recording.",
        "MENU ITEM: Exclude HUDs & Windows from Screen Capture`r`n`r`nWHAT IT DOES:`r`n• When ON (Default): Applies Windows WDA_EXCLUDEFROMCAPTURE across all floating HUD pills, Control Center, Help/About, Live Operator Console, popovers, micro-toasts, and safety alert banners.`r`n• When OFF: Immediately switches ALL currently open HUDs and app windows live to WDA_NONE (plus any windows opened afterward) so OBS, Zoom, or screen capture can record them—zero restart required.`r`n`r`nHONEST HARDWARE LIMITATION (SOFTWARE CAPTURE vs. PHYSICAL HDMI):`r`n• Windows WDA_EXCLUDEFROMCAPTURE hides windows from software capture APIs (OBS Display/Window Capture, Zoom/Teams/Meet screen share, Windows Snipping Tool).`r`n• Physical HDMI / DisplayPort cables fed into an external hardware capture card or projector record the raw GPU scanout frame directly—Windows cannot hide an overlay from a physical video wire. Keep PresenterSync HUDs and dialogs on your non-captured operator/laptop display whenever sending a physical HDMI feed to an audience or capture card.",
        "exclude huds windows screen capture share privacy wda_excludefromcapture visible obs zoom toggle hdmi hardware wire projector")

    Add("tray-app-freeze", "Tray", "Indicator Appearance Submenu", "HUD Panels & Visibility > Show Freeze Filter HUD (Row 4)",
        "Tray > HUD Panels & Visibility > Show Freeze Filter HUD (Row 4)", "Hold 0.6s / FreezeFilterHotkey", "OFF on fresh install (Opt-In)",
        "Toggles the Layer 4 OBS Freeze Filter pill ([FRZ] flush inside 168px Text Mode; 2-row 80px Snowflake icon in Icon-Only Mode).",
        "MENU ITEM: Show Freeze Filter HUD (Row 4)`r`n`r`nWHAT IT DOES:`r`n• Adds the OBS Freeze Filter control pill to Layer 4 (flush 168px [STD 32] [FRZ 44] [Scene 84] in Text Mode; 2-row 80px [STD 38] [FRZ Snowflake 38] above full-width [Scene 80] in Icon-Only Mode).`r`n• Hold ~0.6s (amber ring) to freeze/unfreeze detected scene or PiP Freeze Filters safely.",
        "show freeze filter hud row 4 snowflake frz frozen obs")

    Add("tray-bringfront", "Tray", "Bottom Utilities & Exit", "Bring HUD to Front / Restart Pill",
        "Tray > Bring HUD to Front / Restart Pill (Primary & Windows Remote)", "1-Click Recovery", "Preserves live connections",
        "Re-asserts topmost Z-order and refreshes floating HUD pills above fullscreen PowerPoint/whiteboard windows without disconnecting OBS, Bridge, or Relay.",
        "MENU ITEM: Bring HUD to Front / Restart Pill`r`n`r`nWHAT IT DOES:`r`n• Immediately brings floating HUD pills back above fullscreen presentation slides or Smart Board apps and refreshes their GDI+ surfaces.`r`n• Works alongside the automatic non-activating topmost watchdog and never drops active OBS WebSocket, Host Bridge, or WAN Relay sessions.",
        "bring hud to front restart pill topmost z order fullscreen slides recovery")

    Add("tray-set-updates", "Tray", "Bottom Utilities & Exit", "Check for Updates... (Always-Interactive Dual-Channel Picker)",
        "Tray > Check for Updates...  (and Control Center / About)", "None", "Stable / Nightly Selector",
        "Always opens the interactive Dual-Channel Updater dialog—even when already up to date—so you can switch Stable/Nightly channels, inspect releases, or roll back.",
        "MENU ITEM: Check for Updates...`r`n`r`nWHAT IT DOES:`r`n• Always opens the interactive Dual-Channel Updater window even when your current build is already the latest version.`r`n• Switch between finalized Stable GitHub Releases and latest Nightly builds, pick specific builds or rollbacks, and verify flat SHA256SUMS.txt digests fail-closed before upgrading.",
        "check for updates github releases version upgrade semver stable nightly channel rollback picker")

    Add("tray-help", "Tray", "Bottom Utilities & Exit", "Help & Shortcuts",
        "Tray > Help & Shortcuts", "None (Auto-opens on First Run)", "Help Center",
        "Opens this interactive Help Center featuring Visual HUD Diagrams, Tray Guide, Feature A-Z, and Search.",
        "MENU ITEM: Help & Shortcuts`r`n`r`nWHAT IT DOES:`r`n• Opens this tabbed interactive Help window with live GDI+ HUD Anatomy diagrams, full Tray Menu & Submenu reference, Searchable Knowledge Base, active Shortcuts list, Remote Companion guide, and Live Status toggles.",
        "help shortcuts manual guide documentation")

    Add("tray-about", "Tray", "Bottom Utilities & Exit", "About PresenterSync",
        "Tray > About PresenterSync", "None", "Version & Credits",
        "Displays app version, description, author credits, GitHub repository link, Update checker, and Help link.",
        "MENU ITEM: About PresenterSync`r`n`r`nWHAT IT DOES:`r`n• Shows PresenterSync v" UIConstants.APP_VERSION ", creator credit (Saabith Jiffry), quick button to open the GitHub Repository, Check for Updates button, and Help & Guide launcher.",
        "about presentersync version credits github")

    Add("tray-suspend", "Tray", "Bottom Utilities & Exit", "Suspend All Hotkeys",
        "Tray > Suspend All Hotkeys", "SuspendHotkey (default Ctrl+Alt+Shift+F12)", "Active (Not Suspended)",
        "Temporarily pauses all clicker and system hotkeys while keeping the HUD and app open.",
        "MENU ITEM: Suspend All Hotkeys`r`n`r`nWHAT IT DOES:`r`n• Suspends PowerPoint routing keys, hardware mute triggers, and global hotkeys except the Suspend toggle itself.`r`n• Useful if another presentation app needs unintercepted keys temporarily without exiting PresenterSync.",
        "suspend all hotkeys pause keys temporary disable")

    Add("tray-exit", "Tray", "Bottom Utilities & Exit", "Exit PresenterSync",
        "Tray > Exit PresenterSync", "ExitHotkey (default Alt+Shift+F12)", "Closes Primary Host",
        "Cleanly shuts down OBS WebSocket, Relay, UIA handles, GDI+ resources, and exits PresenterSync.",
        "MENU ITEM: Exit PresenterSync`r`n`r`nWHAT IT DOES:`r`n• Cleanly saves state, shuts down UIA/WebSocket/Theme/GDI+ resources, and exits without leaving orphan HUD windows behind.`r`n• Note: Does NOT force-close any connected PresenterSync Remote companion (use 'Close Remote Companion...' for that).",
        "exit presentersync quit close stop")

    ; Remote Tray-specific items so Tray explorer covers Remote completely too!
    Add("rtray-status", "Tray", "Remote Companion Tray Menu", "Remote Status Header Banner",
        "Remote Tray > ● Connected / ⚠ Mic Not Found / ✕ Auth Failed / ○ Searching", "Read-only status row", "Live status indicator",
        "Top disabled status line inside PresenterSync Remote's tray menu showing live link & mic health.",
        "REMOTE TRAY ITEM: Top Connection Banner`r`nSTATES:`r`n• ● Connected: <host> — Linked cleanly and synced.`r`n• ⚠ Connected (Mic Not Found) — OBS link is open, but Target Audio Source casing doesn't match OBS Mixer.`r`n• ✕ Auth Failed — OBS WebSocket password mismatch (code 4009).`r`n• ○ Searching for OBS Host... — Cycling LAN candidates or awaiting Relay bridge.",
        "remote tray status connected auth failed mic not found searching")

    Add("rtray-ptrmenu", "Tray", "Remote Companion Tray Menu", "Pointer Controls > Enable Pointer Mute & Sub-Items",
        "Remote Tray > Pointer Controls > Enable Pointer Mute / Cough Push-to-Mute / Change Mute Key / Clicker Tester", "Ctrl+F12 (Toggle Mute Control)", "Enable Pointer Mute ON",
        "Controls whether the secondary device's clicker can toggle host mute while keeping the Remote HUD synced.",
        "REMOTE TRAY SUBMENU: Pointer Controls`r`nITEMS:`r`n• Enable Pointer Mute (Default ON, hotkey Ctrl+F12): Turn OFF if an audience member or presenter is holding a secondary clicker and you only want passive live mic status visibility.`r`n• Enable Cough / Push-to-Mute (Hold): Hold >= 350ms to temporarily mute until release.`r`n• Change Pointer Mute Button...: Capture clicker button on the secondary PC.`r`n• Launch Clicker Tester...: Inspect clicker key names locally.",
        "remote pointer controls enable pointer mute ctrl f12 passive")

    Add("rtray-conn", "Tray", "Remote Companion Tray Menu", "Alert Notifications, Connection & Capture Exclusion",
        "Remote Tray > Alert Notifications / Connection & Pairing Settings... / HUD Pill Right-Click", "Alt+Shift+F12 (Exit)", "Main Display Only + 1-Click Toggle",
        "1-click Alert Notifications toggle (Tray, HUD pill & Connection UI), Main-Display-Only alert pinning, LAN/WAN pairing, and Universal Capture Exclusion.",
        "REMOTE TRAY ITEMS: Alert Notifications, Connection & Privacy`r`n• 1-Click Alert Notifications Toggle (Top-Level Tray & HUD Pill Right-Click): Uncheck 'Alert Notifications' anytime to immediately suppress 100% of pop-up banners and toasts without affecting the Mute pill, hotkeys, or Host connection (also available prominently at the top of Connection & Pairing Settings, plus Web Remote header 'Alerts: ON/OFF' and Android HUD Style).`r`n• Main / Primary Display Only Pinning: All Windows Remote alert banners and toasts are strictly pinned to your OS Main/Primary monitor working area (across mixed DPI & extended displays) so alerts never appear on an extended presentation/HDMI display.`r`n• Connection & Pairing Settings...: Switch Same Router (LAN) vs Different Networks (WAN Relay), scan Classroom UDP (:4457), pair via Android Phone QR or Gallery QR image, configure per-category alerts, and toggle 'Exclude HUDs & Windows from Screen Capture' live.`r`n• Edit App Shortcuts...: Rebind 'Toggle Pointer Mute' (default Ctrl+F12), Reset Scene hotkey, and 'Exit PresenterSync Remote' (default Alt+Shift+F12).",
        "remote change obs connection shortcuts pairing host address port alerts notifications disable primary display main monitor exclude capture")

    Add("rtray-ind", "Tray", "Remote Companion Tray Menu", "Show Mute Indicator, Grouped Scene HUD, Gestures & Capture Exclusion",
        "Remote Tray > Show Mute Indicator / Indicator Appearance / Behavior & Privacy", "None", "Core Mic ON, Capture Exclusion ON",
        "Controls the Remote Mic pill, optional Grouped Scene HUD, 4-Gesture Selector, Universal Screen-Capture Exclusion, and 1-click Bring HUD to Front.",
        "REMOTE TRAY ITEMS: HUD Visibility, Appearance & Privacy`r`n• Show Mute Indicator & Optional Grouped Scene HUD: Core LIVE/MUTED Mic pill is ON by default; opt into the Grouped Scene pill or click 'Disable All Extra HUDs' anytime.`r`n• Behavior & Privacy: Includes 'Exclude HUDs & Windows from Screen Capture' (live WDA_EXCLUDEFROMCAPTURE / WDA_NONE across HUDs & all Remote dialogs), Click-Through (Hold Alt), Auto-Dodge, Magnetic Snap, and 1-click 'Bring HUD to Front / Restart Pill'.`r`n• Appearance: Show Text Label, Monochromatic Icon, Corner Style (Pill / Rounded / Crisp), Aggressive Mute Pulse, Scale (0.25x-5.0x), Transparency, Theme, Color Preset, and Configure HUD Gestures.",
        "remote show mute indicator appearance scale preset theme snap click through dodge exclude capture bring front")

    Add("rtray-about", "Tray", "Remote Companion Tray Menu", "About PresenterSync Remote (Curated Scope)",
        "Remote Tray > About PresenterSync Remote...", "None", "Remote Companion Edition",
        "Shows PresenterSync Remote's version, capabilities, Stable/Nightly update channel selector, GitHub link, and Help launcher.",
        "REMOTE TRAY ITEM: About PresenterSync Remote...`r`n`r`nWHAT IT SHOWS:`r`n• Curated strictly to PresenterSync Remote v" UIConstants.APP_VERSION " (Remote Companion Edition):`r`n  - Grouped LIVE/MUTED Mic + optional Scene HUD with 4-Gesture Indicator Selector, Staged Scene Reset, and 0.25x-5.0x scaling.`r`n  - LAN Host Bridge (:4456), Classroom UDP (:4457), Android-as-Bridge QR / Gallery QR import, AES-256-GCM WAN Relay, and Direct OBS :4455 failover.`r`n  - Universal 'Exclude HUDs & Windows from Screen Capture' live toggle, single-monitor alert clamping + granular alert toggles, fullscreen-slide topmost watchdog + 'Bring HUD to Front / Restart Pill', and Always-Interactive Dual-Channel SHA-256 updates.",
        "remote tray about capabilities scope updates credits")

    Add("rtray-util", "Tray", "Remote Companion Tray Menu", "Bring HUD to Front, Startup, Updates, Help, Suspend & Exit",
        "Remote Tray > Bring HUD to Front / Start with Windows / Check for Updates... / Help / Exit", "Alt+Shift+F12 (Exit)", "Startup OFF",
        "System utilities inside PresenterSync Remote's tray menu for topmost HUD recovery, auto-start, Always-Interactive Dual-Channel updates, help, and clean exit.",
        "REMOTE TRAY UTILITIES`r`n• Bring HUD to Front / Restart Pill: Re-asserts topmost Z-order above fullscreen slides without dropping connections.`r`n• Start with Windows: Opt-in HKCU Run registry auto-start for PresenterSync Remote (default OFF).`r`n• Check for Updates...: Always opens the interactive Dual-Channel Stable/Nightly updater & release/rollback picker.`r`n• Help & Setup Guide... / About PresenterSync Remote...: Interactive tabbed guide and capabilities summary.`r`n• Suspend All Hotkeys / Exit PresenterSync Remote: Pauses Remote hotkeys or closes Remote cleanly without affecting the Primary Host.",
        "remote tray bring front start with windows updates help about suspend exit")

    ; Remote-isolated overrides for entries whose Primary wording references multi-tier pills or Control Center
    Add("rtray-text", "Tray", "Remote Companion Tray Menu", "Indicator Appearance > Show Text Label",
        "Remote Tray > Indicator Appearance > Show Text Label", "None", "OFF (Compact Icon Mode)",
        "Switches Remote's 1-tier Mic pill between compact Icon-Only width (80px base) and Icon + Label mode (168px base).",
        "REMOTE TRAY ITEM: Indicator Appearance > Show Text Label`r`n`r`nWHAT IT DOES:`r`n• When OFF (Default): Compact 80px base microphone icon pill ideal for corners and whiteboards.`r`n• When ON: Widens the Remote pill (168px base) to show a bold readable label beside the mic icon: LIVE or MUTED.",
        "remote show text label compact icon mode live muted words appearance")

    Add("rtray-clicks", "Tray", "Remote Companion Tray Menu", "Indicator Appearance > Interactive HUD Click Actions",
        "Remote Tray > Indicator Appearance > Interactive HUD Click Actions", "Short-Tap Pill", "ON",
        "Lets a quick tap (<= 3px move, < 400ms) on Remote's Mic pill toggle host mute while longer drags move the pill.",
        "REMOTE TRAY ITEM: Indicator Appearance > Interactive HUD Click Actions`r`n`r`nWHAT IT DOES:`r`n• When ON: Tapping the Remote Mic pill briefly (<= 3px movement, < 400ms hold) toggles mic Mute/Unmute on the Primary Host (requires Pointer Mute ON via Ctrl+F12).`r`n• Dragging (> 3px or longer hold) repositions the Remote pill cleanly across displays or touchscreens without misfiring a mute toggle.`r`n• Turn OFF for view-only wall display mode.",
        "remote interactive hud click actions tap drag touch toggle mute appearance")

    Add("rtray-theme", "Tray", "Remote Companion Tray Menu", "Indicator Appearance > App Theme",
        "Remote Tray > Indicator Appearance > App Theme > Follow System / Dark Mode / Light Mode", "None", "Follow System",
        "Themes PresenterSync Remote's Help, Connection, Shortcuts, About, and Tray dialogs across Dark, Light, or Windows System mode.",
        "REMOTE TRAY ITEM: Indicator Appearance > App Theme`r`nOPTIONS:`r`n• Follow System (Default): Matches Windows 11/10 dark or light personalization live.`r`n• Dark Mode: Forces Windows 11 dark surfaces across Remote dialogs and popup menus.`r`n• Light Mode: Forces crisp Fluent light surfaces across Remote dialogs and menus.",
        "remote app theme follow system dark mode light mode fluent win11 appearance")

    Add("rtray-resetapp", "Tray", "Remote Companion Tray Menu", "Indicator Appearance > Restore Default Appearance",
        "Remote Tray > Indicator Appearance > Restore Default Appearance", "None", "N/A (Action)",
        "Resets Remote HUD scale, opacity, labels, corners, pulse, theme, palette, and smart hover flags back to clean defaults.",
        "REMOTE TRAY ITEM: Indicator Appearance > Restore Default Appearance`r`n`r`nWHAT IT DOES:`r`n• Restores Scale=1.0x, Opacity=85%, Theme=System, Preset=Standard, Text=OFF, Mono=OFF, Sleek=OFF, Pulse=OFF, AudioCue=OFF, Toast=OFF, ClickActions=ON, MagneticSnap=ON, ClickThrough=OFF, AutoDodge=OFF.`r`n• Note: Preserves your OBS/Pairing connection settings, hotkeys, and saved screen position.",
        "remote restore default appearance factory reset hud look")

    Add("rtray-capture", "Tray", "Remote Companion Tray Menu", "Behavior & Privacy > Exclude HUDs & Windows from Screen Capture",
        "Remote Tray > Behavior & Privacy > Exclude HUDs & Windows from Screen Capture (and Connection & Pairing Settings...)", "Live Toggle (No Restart)", "ON (Capture-Safe Default)",
        "Universal live toggle controlling whether Remote floating HUDs AND all Remote windows, Quick Deck, and alerts are hidden from OBS/Zoom/screen recording.",
        "REMOTE TRAY ITEM: Exclude HUDs & Windows from Screen Capture`r`n`r`nWHAT IT DOES:`r`n• When ON (Default): Applies Windows WDA_EXCLUDEFROMCAPTURE across Remote Mic/Scene HUDs, Connection & Pairing Settings, Help/About, Touch Quick Deck, micro-toasts, and safety banners.`r`n• When OFF: Immediately switches all currently open Remote HUDs and windows live to WDA_NONE (plus any windows opened afterward) so OBS, Zoom, or screen recording can capture them—zero restart required.`r`n`r`nSOFTWARE CAPTURE vs. PHYSICAL HDMI NOTE:`r`n• WDA_EXCLUDEFROMCAPTURE hides overlays from software capture (OBS, Zoom, NDI Screen Capture). Physical HDMI/DisplayPort cables into a hardware capture card or projector still show whatever is drawn on that monitor—keep Remote HUDs on your presenter display if sending a clean HDMI audience feed.",
        "remote exclude huds windows screen capture share privacy wda_excludefromcapture visible obs zoom toggle hdmi hardware wire")

    Add("rtray-startup", "Tray", "Remote Companion Tray Menu", "Start with Windows",
        "Remote Tray > Start with Windows", "None", "OFF (Explicit opt-in only)",
        "Adds or removes PresenterSync Remote from your current Windows user Run startup registry key.",
        "REMOTE TRAY ITEM: Start with Windows`r`n`r`nWHAT IT DOES:`r`n• Strictly OFF by default so Smart Boards or secondary PCs never add startup entries silently.`r`n• When checked ON, registers PresenterSync Remote under HKCU\Software\Microsoft\Windows\CurrentVersion\Run to launch automatically on sign-in.",
        "remote start with windows autostart boot login registry run hkcu")

    Add("rtray-shortcut", "Tray", "Remote Companion Tray Menu", "Create Desktop Shortcut for Instance...",
        "Remote Tray > Create Desktop Shortcut for Instance...", "None", "Action Dialog",
        "Generates a Windows Desktop .lnk shortcut pinned to -Instance <name> (and optional -Config path).",
        "REMOTE TRAY ITEM: Create Desktop Shortcut for Instance...`r`n`r`nWHAT IT DOES:`r`n• Creates a 1-click Desktop .lnk launching PresenterSync_Remote.exe -Instance `"<name>`" so separate rooms, podiums, or Smart Boards maintain isolated INIs, HUD positions, and host targets.",
        "remote desktop shortcut lnk instance multi instance room podium smart board")

    Add("rfeat-auth-states", "Features", "Remote Clicker & Ergonomics", "Distinct OBS Password Required (PW REQ) vs Auth Failed (AUTH ERR)",
        "Remote Mic HUD / Remote Tray / Change OBS Connection", "None", "Automatic status badge",
        "Immediately distinguishes a missing blank OBS password (amber PW REQ) from a wrong/rejected password or pairing code (crimson AUTH ERR).",
        "REMOTE AUTHENTICATION BADGES:`r`n• PW REQ (Amber Lock Badge): OBS WebSocket requires authentication and your password field is blank.`r`n• AUTH ERR (Crimson Error Badge): Supplied OBS password, Bridge code/token, or Internet Relay secret was rejected.`r`n• Both pause reconnect loops safely until you update credentials under Change OBS Connection...",
        "remote pw req auth err 4009 password required failed lock badge status")

    Add("rtray-updates", "Tray", "Remote Companion Tray Menu", "Check for Updates... (Always-Interactive Dual-Channel Picker)",
        "Remote Tray > Check for Updates... (and About PresenterSync Remote)", "None", "Stable / Nightly Selector + SHA-256",
        "Always opens the interactive Dual-Channel Updater dialog—even when already up to date—for Stable/Nightly switching, SHA-256 self-updates, or Guided Rollback.",
        "REMOTE TRAY ITEM: Check for Updates...`r`n`r`nWHAT IT DOES:`r`n• Always opens the interactive Dual-Channel Updater window even when your current Remote build is already up to date.`r`n• Switch between finalized Stable GitHub Releases and latest Nightly builds, pick an older release to roll back, and verify flat SHA256SUMS.txt digests fail-closed before replacing PresenterSync_Remote.exe.",
        "remote check for updates github releases version upgrade semver stable nightly channel rollback sha256 picker", 0, "updates")

    Add("rfeat-cough", "Features", "Remote Clicker & Ergonomics", "Cough / Push-to-Mute Hold Gesture",
        "Remote Tray > Pointer Controls > Enable Cough / Push-to-Mute (Hold)", "Hold Mute Button >= 350ms", "OFF (Standard Toggle)",
        "Temporarily mute just by holding your Remote clicker mute button down—and automatically return to LIVE upon release.",
        "COUGH / PUSH-TO-MUTE GESTURE (REMOTE)`r`n`r`n• Standard Mode (OFF): Every mute button tap flips Mute <-> Live.`r`n• Cough Mode (ON):`r`n  - Tap briefly (< 350ms): Toggles normally (stays Muted or Live).`r`n  - Hold down (>= 350ms): Mutes immediately while held, then transmits a second toggle automatically when released so you return straight to LIVE!`r`n• Configured in Remote Tray -> Pointer Controls -> Enable Cough / Push-to-Mute (Hold).",
        "remote cough push to mute hold gesture 350ms tap release pointer")

    Add("rfeat-snapping", "Features", "Remote Clicker & Ergonomics", "Magnetic Screen/Window Snapping, Click-Through & Auto-Dodge",
        "Remote Tray > Indicator Appearance", "Hold Alt to grab", "Snap=ON, Dodge=OFF, Click-Through=OFF",
        "Alignment and visibility tools so the Remote Mic pill stays clear of whiteboard buttons and lesson content.",
        "MAGNETIC SNAPPING, DODGE & CLICK-THROUGH (REMOTE)`r`n`r`n• Magnetic Snap (Default ON): On drag drop, edges within 14px align cleanly with monitor work-area edges, screen centers, and visible windows.`r`n• Auto-Dodge on Hover (Default OFF): Stays visible while speaking—then ghosts to 15% opacity and click-through when your pointer hovers over it.`r`n• Click-Through Mode (Default OFF): Lets whiteboard taps and mouse clicks pass straight underneath the pill.`r`n• Alt Override: Whenever Click-Through or Auto-Dodge is ON, hold Alt to grab, tap, or right-click the Remote pill.",
        "remote magnetic snap 14px auto dodge click through alt hold grab")

    Add("rfeat-themes", "Features", "Remote Clicker & Ergonomics", "5 HUD Color Palettes, Dark/Light Themes, Opacity & 8 Scales",
        "Remote Tray > Indicator Appearance", "Tray > App Theme / Color Preset", "System / Standard / 85% / 1.0x",
        "Customize Remote's Mic pill palette (including Colorblind Safe), corner shape, transparency, and 0.25x-5.0x Smart Board scale.",
        "REMOTE VISUAL CUSTOMIZATION SUITE`r`n`r`n• 5 HUD Color Palettes: Standard, Colorblind Safe (Okabe-Ito Blue/Orange), OLED Stealth, Broadcast Tally, and Cyber Ocean.`r`n• 3 App Window Themes: Follow System (live OS sync), Dark Mode, and Light Mode.`r`n• 3 Transparency Levels: Solid (100%), Frosted (85%), Ghost (50%).`r`n• 8 Pixel-Sharp Scales: 0.25x (Tiny) up to 5.0x (Gigantic) for massive 65`"-86`" 4K Smart Boards.`r`n• Breathing Mute Pulse, Monochromatic Icons, and 3-Level Corner Style (Pill / Rounded / Crisp).",
        "remote themes colorblind okabe ito oled stealth broadcast cyber ocean opacity scale 5.0x")

    Add("rfeat-audio-toast", "Features", "Remote Clicker & Ergonomics", "Mute Audio Cue (2-Tone Beep) & Cursor Status Toast",
        "Remote Tray > Indicator Appearance", "None", "Both OFF by default",
        "Optional eyes-free 2-tone acoustic confirmation chime and brief cursor tooltip notifications when muting/unmuting.",
        "EYES-FREE MUTE CONFIRMATION (REMOTE)`r`n`r`n• Mute Audio Cue (Beep): Plays a distinct 2-tone rising chime when LIVE and a soft falling chime when MUTED—non-blocking on the Remote device.`r`n• Mute Status Toast: Displays a crisp 1.5-second cursor tooltip ('MIC MUTED' / 'MIC LIVE') whenever state flips.`r`n• Both default to OFF and live under Remote Tray -> Indicator Appearance.",
        "remote audio cue beep toast eyes free chime tooltip confirmation", 0, "rem:conn")

    Add("rfeat-qr-relay", "Remote", "Remote Pairing & Bridge", "Android-as-Bridge QR Pairing & Gallery QR Image Import",
        "Remote Tray > Pair via Android Phone (QR)... / Connection UI Quick Pair", "Single-click Tray Icon", "Top-level Tray & Quick Pair card",
        "Pair Windows Remote in seconds by scanning the live pairing QR from Android Remote (camera bridge) or importing a saved QR screenshot.",
        "FAST QR & ANDROID-AS-BRIDGE PAIRING (WINDOWS REMOTE)`r`n`r`n• Instant Tray Access: Single-click the Windows Remote tray icon to open Connection & Pairing Settings, or choose 'Pair via Android Phone (QR)...' / 'Import Pairing QR Image...' directly from the top-level Tray menu.`r`n• Android-as-Bridge Relay: Shows a live QR code on Windows Remote; scan it with Android Remote while paired to Primary to beam credentials automatically onto your secondary laptop.`r`n• Gallery Image Decode: Import any PNG/JPG screenshot of the Primary Host QR using pure GDI+ + ZXing adaptive thresholding (handles screen glare cleanly).",
        "remote qr android bridge relay gallery image decode quick pair tray", 0, "rem:qr")

    Add("rfeat-dual-deck-scenarios", "Remote", "Dual-Deck Sync & Multi-Scenario Guide", "Windows Remote Dual-Deck Roles (Scenarios B, C, D & E)",
        "Remote Connection & Pairing Settings > Dual-Deck Role", "Quick Deck / RemoteNextSlideKey", "Off (Off / Deck A / Deck B / All / Local Dual)",
        "Configure Windows Remote as Deck A, Deck B, or Local Dual to advance two presentations in lockstep across LAN Bridge (:4456) or E2EE WAN Relay.",
        "WINDOWS REMOTE DUAL-DECK ROLE GUIDE (SCENARIOS B–E)`r`n`r`n1. CHOOSE YOUR REMOTE ROLE (Connection & Pairing Settings -> Dual-Deck Role):`r`n   • Scenario B (1 Secondary Laptop running 2 decks): Set Primary DualDeckMode = Broadcast; set this Remote = Local Dual; launch 2nd PowerPoint with POWERPNT.EXE /x.`r`n   • Scenario C (2 Dedicated Laptops + Primary OBS PC — Gold Standard for 60fps animations): Set Primary = Broadcast; set Laptop 1 Remote = Deck A; set Laptop 2 Remote = Deck B.`r`n   • Scenario D (Hybrid 2-Device Sweet Spot): Primary runs Deck A locally (Hybrid mode); set this Remote laptop = Deck B (only 1 HDMI card or NDI feed needed!).`r`n   • Scenario E (Mixed Apps + NDI over Gigabit LAN): Bind Chrome/Edge/LibreOffice/PDF windows via DualDeckWindowA/B (enable DualDeckAllowFocusSwap in INI if a browser ignores background keys).`r`n`r`n2. DRIVING SLIDES FROM THIS REMOTE:`r`n   • Any slide click on Primary fans out over LAN/WAN automatically to matching Remote roles.`r`n   • To trigger synchronized advance from THIS Remote laptop, click Next/Prev in Remote Quick Deck OR bind RemoteNextSlideKey / RemotePrevSlideKey under Edit App Shortcuts... (raw arrow/PgDn keys are NOT intercepted globally on Remote unless bound there).`r`n   • 3-Layer Echo-Loop Shield (originDeviceId exclusion + 64-ID/5s cmdId dedup + 120ms synthetic guard) prevents infinite feedback loops.`r`n`r`n3. QUICK SETUP MATRIX:`r`n   • Scenario A (1 PC, 2 decks): 0 extra PCs | Good reliability | Unfocused animations may throttle.`r`n   • Scenario B (1 Remote PC, 2 decks): 2 PCs + 2 HDMI/NDI | Frees streaming PC | Unfocused animations on 2nd display.`r`n   • Scenario C (2 Remote PCs + Primary): 3 PCs + 2 HDMI/NDI | Smooth 60fps on both | Best for heavy animations.`r`n   • Scenario D (Hybrid Primary + 1 Remote): 2 PCs + 1 HDMI/NDI | Smooth 60fps on both | Best value sweet spot.`r`n   • Scenario E (Mixed Browser/PDF + NDI): 1–3 PCs + Gigabit NDI | GotoSlide is COM-only (use ±1 nudges).",
        "remote dual deck role scenario a b c d e local dual decka deckb powerpoint /x ndi gigabit lan focus swap quick deck drift resync", 0, "rem:conn")

    Add("rsc-remote", "Shortcuts", "Remote Companion Shortcuts", "PresenterSync Remote Hotkeys & Clicker Mute Key",
        "Remote Tray > Change App Shortcuts... / Pointer Controls", "Ctrl+F12 / Alt+Shift+F12", "Editable to custom key or 'None'",
        "Reference for all hotkeys inside PresenterSync Remote plus Secondary Clicker Mute & Cough Hold bindings.",
        "DEFAULT PRESENTER SYNC REMOTE HOTKEYS:`r`n• Ctrl + F12 : Toggle Pointer Mute Control ON/OFF (when OFF, clicker presses won't toggle host mute while the Mic HUD stays live)`r`n• Alt + Shift + F12 : Exit PresenterSync Remote cleanly`r`n`r`nHARDWARE CLICKER & COUGH HOLD:`r`n• Clicker Mute Button (default 'b'): Customize anytime under Remote Tray -> Pointer Controls -> Change Pointer Mute Button... (test unknown keys via Launch Clicker Tester...).`r`n• Clear a hotkey box or enter 'None' inside Change App Shortcuts... to unbind it completely.",
        "remote shortcuts hotkeys ctrl alt shift f12 pointer mute exit none clicker b")

    ; ==========================================================================
    ; 3. ALL FEATURES ENCYCLOPEDIA A-Z
    ; ==========================================================================
    Add("feat-quickstart", "Features", "Getting Started & Overview", "First-Time Walkthrough & Architecture Overview",
        "First Run / Overview", "Ctrl+Shift+F12 / Ctrl+F12", "Starts guided setup on first run",
        "How PresenterSync works from first launch: Pick Audio Mode -> Enable Telemetry -> Arm Clicker -> Customize HUD.",
        "WELCOME TO PRESENTER SYNC v" UIConstants.APP_VERSION "`r`n`r`nSTEP 1 — PICK YOUR AUDIO ROUTING MODE`r`n• Using OBS + VB-Cable into a call? Choose Mode 1 (Pro OBS Setup).`r`n• Only running Zoom, Teams, or Meet (no OBS)? Choose Mode 2 (Conferencing-Only).`r`n• Running BOTH OBS and Zoom/Teams/Meet and want mute synced between them? Choose Mode 3 (Dual App Sync).`r`n`r`nSTEP 2 — ENABLE LIVE TELEMETRY`r`n• With OBS open (Tools -> WebSocket Server Settings -> Enable Port 4455 + Password): Check 'Enable OBS WebSocket Sync' (Alt+F12).`r`n• Without OBS (or Conferencing-only): Check 'Enable Zoom Monitoring' (Ctrl+Alt+F12) and pick Zoom, Teams, or Meet under Settings -> Conferencing Platform.`r`n`r`nSTEP 3 — TEST & ARM YOUR CLICKER`r`n• Open Settings -> Launch Clicker Tester to see what key your pointer sends (e.g., b, PgDn).`r`n• Assign your mute button in Settings -> Change Pointer Mute Button, then toggle 'Enable Full Pointer Controls (PPT + Mute)' (Ctrl+F12).`r`n`r`nSTEP 4 — POSITION YOUR HUD & SAVE PROFILES`r`n• Drag any pill into place (snaps magnetically to corners/windows). Configure everything anytime inside Control Center...",
        "getting started quick start guide beginner overview walkthrough steps first run")

    Add("feat-routing", "Features", "Audio Routing & OBS Telemetry", "Audio Routing Modes 1, 2 & 3 Explained",
        "Settings > Audio Routing Mode / Control Center > Audio & Conf", "Wizard / Mode Switch", "Selected on setup",
        "Deep dive on Pro OBS (Mode 1), Conferencing-Only Direct Mic (Mode 2), and Dual App Two-Way Sync (Mode 3).",
        "AUDIO ROUTING MODES EXPLAINED`r`n`r`n• MODE 1 — Pro OBS Setup (VB-Cable)`r`n  Audio routes OBS -> VB-Cable -> Conferencing app, so muting your OBS mic source ('Mic/Aux') silences everything cleanly. Clicker/HUD mute calls OBS WebSocket ToggleInputMute (or falls back to OBS Mute shortcut if WS is OFF).`r`n`r`n• MODE 2 — Standard Direct Mic (Conferencing-Only)`r`n  No OBS required! Dispatches your active platform's mute key (Zoom Alt+A, Teams Ctrl+Shift+M, Meet Ctrl+D) directly to the meeting window. Also automatically enables the Host Companion Relay Bridge so PresenterSync Remote on a Smart Board still works cleanly without OBS!`r`n`r`n• MODE 3 — Dual App Sync (OBS + Conferencing)`r`n  Controls OBS directly AND runs a directional sync lock: muting in OBS mirrors your mic mute into Zoom/Teams/Meet cleanly without infinite mute ping-pong loops (even during rapid <1000ms Cough Push-to-Mute releases).",
        "routing mode 1 2 3 vb cable direct mic dual sync directional lock")

    Add("feat-obs", "Features", "Audio Routing & OBS Telemetry", "OBS Studio WebSocket v5 & 5-Layer Stream Telemetry",
        "Control Center > OBS & Stream / Tray > Enable OBS WebSocket Sync", "Alt+F12", "Port 4455 (Password optional)",
        "Complete OBS Studio WebSocket v5 setup, 5-layer HUD stack, Scene switching, Rec timer, Live Bitrate + Stream Popover, Freeze & No-Signal safety.",
        "OBS STUDIO WEBSOCKET v5 SETUP & 5-LAYER TELEMETRY`r`n`r`n1. In OBS Studio (v28+): Tools -> WebSocket Server Settings -> Enable WebSocket server (Port 4455) -> optionally Enable Authentication -> Copy Password.`r`n2. In PresenterSync: Tray -> Enable OBS WebSocket Sync (Alt+F12), or open Control Center -> OBS & Stream.`r`n3. Live features unlocked:`r`n   • Exact source mute control + fast InputVolumeMeters zero-signal monitoring when enabled.`r`n   • Independent 3-State Recording HUD (OBS & Zoom decoupled) + True elapsed timer.`r`n   • Studio Mode pill + Active Program Scene marquee + quick scene switcher.`r`n   • Layer 5: STREAM + live Bitrate Kbps pill with capture-safe Click Popover & VCAM toggle.`r`n   • Recursive Source Reset (150ms default + dshow self-heal) & Scene Freeze Monitor.",
        "obs studio websocket v5 setup stream bitrate popover skipped frames congestion vcam studio mode scene 5 layer", 0, "cc:2")

    Add("feat-conf", "Features", "Conferencing (Zoom / Teams / Meet)", "Zoom, Microsoft Teams & Google Meet Background Monitoring",
        "Control Center > Audio & Conf / Tray > Settings > Conferencing Platform", "Ctrl+Alt+F12", "Zoom (supports Teams & Meet)",
        "How native Windows UI Automation (UIA) tracks mute, recording, and unread chat across Zoom, Teams, and Meet.",
        "CONFERENCING PLATFORMS SUPPORTED`r`n`r`nSwitch cleanly anytime via Tray -> Settings -> Conferencing Platform (or Control Center -> Audio & Conf):`r`n1. ZOOM (ahk_exe Zoom.exe, default mute Alt+A)`r`n   • Tip: Enable Zoom Settings -> Accessibility -> 'Always show meeting controls' so mute, record, and chat buttons remain readable while minimized or covered.`r`n2. MICROSOFT TEAMS (ms-teams.exe / Teams.exe, default mute Ctrl+Shift+M)`r`n   • Reads Teams mute & unread chat notifications automatically.`r`n3. GOOGLE MEET (Meet in Chrome, Edge, Firefox, or Brave, default mute Ctrl+D)`r`n   • Reads Google Meet browser tab mic/chat state seamlessly.`r`n`r`nINTERACTION:`r`n• Clicking the blue/slate Row 2 CHAT badge clears the unread alert highlight and focuses your active Conferencing window.",
        "zoom microsoft teams google meet uia always show meeting controls chat badge")

    Add("feat-ppt", "Features", "PowerPoint & Hardware Clicker", "Background PowerPoint Slide Control & DWM Smooth Animation Tip",
        "Control Center > Pointer / Tray > Enable Full Pointer Controls", "Ctrl+F12", "Hybrid COM + ControlSend",
        "Controls PowerPoint slides behind OBS/Zoom without stealing focus, plus Windows Graphics settings for smooth Fade/Morph animations.",
        "POWERPOINT BACKGROUND ROUTING ARCHITECTURE`r`n`r`n• In 'Full PPT + Mute' mode, PresenterSync catches selected navigation keys (Arrows, PgUp/PgDn, Space, Enter, Tab, Esc, Shift+F5) and dispatches them to PowerPoint even when PowerPoint does NOT have focus:`r`n  1. COM First: Calls PowerPoint.Application SlideShowWindows(1).View.Next()/Previous() for rock-solid advance/previous (shielded by 150ms debounce).`r`n  2. ControlSend Fallback: Automatically handles Presenter View, {Tab}/{Enter} hyperlinks, or mixed Admin/User privilege windows.`r`n`r`nSMOOTH BACKGROUND FADE / MORPH ANIMATIONS TIP:`r`n• Windows throttles GPU rendering on unfocused fullscreen PowerPoint windows by default.`r`n• To keep fades & morphs silky-smooth behind OBS/Zoom: In OBS capture PowerPoint via Window Capture -> Capture Method 'Windows 10 (1903 and up)', and in Windows Display -> Graphics set POWERPNT.EXE to 'High performance'.",
        "powerpoint ppt background com controlsend fade morph animation gpu high performance")

    Add("feat-dual-deck", "Features", "Dual-Deck Sync & Multi-Scenario Playbooks", "Dual-Deck Sync Overview, Honest Limits & Which Setup Should I Choose? (Scenarios A–F)",
        "Control Center > Pointer > Dual-Deck Sync | Operator Console | Tray > Pointer & Clicker", "Right/Left/PgDn/PgUp/Space + DualDeckToggleHotkey", "OFF (Off / Local Dual / Broadcast / Hybrid)",
        "Advance two presentations simultaneously (e.g., English & Sinhala) with a single keystroke/clicker press, plus full Scenarios A–F comparison matrix.",
        "DUAL-DECK SYNCHRONIZED SLIDE CONTROL — HONEST CAPABILITIES & LIMITATIONS`r`n`r`nWHAT WORKS OUT-OF-THE-BOX WITH A SINGLE KEYSTROKE / CLICKER PRESS:`r`n• On the Primary PC, when 'Enable Full Pointer Controls (PPT + Mute)' is ON and Dual-Deck Mode is NOT Off, ONE keystroke or wireless clicker press (Right, Left, Down, Up, PgDn, PgUp, Space, plus opt-in 'B' Blackout when Clicker Mute != 'b') advances BOTH decks simultaneously!`r`n• Works identically via Operator Console, Android OLED Podium Deck, Browser Web Remote, and Windows Remote Quick Deck (or RemoteNextSlideKey / RemotePrevSlideKey).`r`n• Generic editable deck labels default to 'Deck A' / 'Deck B' (includes a 1-click 'English / Sinhala' preset).`r`n`r`nHONEST LIMITATIONS TO KNOW UP FRONT:`r`n1. Two PowerPoint decks on ONE PC require launching the 2nd copy as a separate process: POWERPNT.EXE /x (bound via OBJID_NATIVEOM COM).`r`n2. Windows DWM throttles GPU animations on unfocused displays (Scenarios A & B). Use Scenario D (Hybrid) or Scenario C (2 Dedicated Laptops) if both decks rely on heavy 60fps Morph/Fade animations.`r`n3. 'Goto Slide #' and 'Resync B->A' require PowerPoint COM; on Chrome/Edge (Google Slides/Canva), LibreOffice Impress, or PDF viewers they degrade gracefully to Deck A/B ±1 nudges.`r`n4. Windows Remote does NOT intercept raw arrow/PgDn keys globally by default—to drive both decks from a Remote laptop keyboard/clicker, use Remote Quick Deck or bind RemoteNextSlideKey / RemotePrevSlideKey in Remote Edit App Shortcuts.`r`n`r`nWHICH SETUP SHOULD I CHOOSE? (SCENARIOS A–F COMPARISON MATRIX)`r`n• Scenario A — Primary PC Running 2 Decks (Extended Displays):`r`n  Hardware: 1 PC + 2 displays | Capture: Low (OBS Window/Display Capture) | Animations: Medium (unfocused display may throttle) | Reliability: High w/ POWERPNT.EXE /x | Best For: Zero-extra-hardware bilingual streaming.`r`n• Scenario B — Dedicated Secondary Laptop Running 2 Decks:`r`n  Hardware: 2 PCs + 2 HDMI inputs or NDI | Capture: Medium | Animations: Medium (2nd display unfocused) | Reliability: High | Best For: Keeping OBS streaming PC completely clean of slide apps.`r`n• Scenario C — 2 Dedicated Presentation Laptops + Primary PC (Gold Standard):`r`n  Hardware: 3 PCs + 2 HDMI cards or 2 NDI feeds | Capture: Medium-High | Animations: Smooth 60fps on BOTH decks | Reliability: Highest | Best For: Broadcast/auditorium events with rich animations.`r`n• Scenario D — Hybrid 2-Device Setup (Recommended Sweet Spot):`r`n  Hardware: 2 PCs + ONLY 1 HDMI card or 1 NDI feed | Capture: Low-Medium | Animations: Smooth 60fps on BOTH decks | Reliability: Very High | Best For: Best balance of budget, simplicity, and 60fps animations.`r`n• Scenario E — Mixed Presentation Apps (PPT + Google Slides/Canva/Impress/PDF + NDI):`r`n  Hardware: 1–3 PCs + Gigabit LAN for NDI | Capture: Low-Medium | Animations: Varies (browser background-tab throttling) | Reliability: Good (enable <40ms Focus-Swap if needed) | Best For: Mixed-tool teams without dual PowerPoint licenses.`r`n• Scenario F — Single-Host Multi-Output / Defense & Committee Setup:`r`n  Hardware: 1 PC (Presenter View + Audience Output) + optional phone/tablet | Capture: Low | Animations: Smooth 60fps | Reliability: Highest | Best For: Thesis/committee defenses needing Stage Timer, Pre-Flight, Recording Chapters & safety alerts.",
        "dual deck sync bilingual english sinhala scenario a b c d e f which setup should i choose matrix comparison powerpoint /x ndi gigabit lan hdmi broadcast hybrid local dual unlink nudge drift resync blackout", 0, "cc:3")

    Add("feat-scenario-a", "Features", "Dual-Deck Sync & Multi-Scenario Playbooks", "Scenario A — Primary Streaming PC Running Two Decks (Dual Extended Displays)",
        "Control Center > Pointer > Configure Dual-Deck Sync > Local Dual", "Right/Left/PgDn/PgUp/Space (1 Click)", "DualDeckMode = LocalDual",
        "Complete step-by-step playbook for running two synchronized decks (e.g., English & Sinhala) on one Primary streaming PC.",
        "SCENARIO A — PRIMARY STREAMING PC RUNNING TWO DECKS (1-PC SETUP)`r`n`r`n1. PHYSICAL & DISPLAY CHECKLIST:`r`n   • Connect Display 1 (Operator/OBS) and Display 2+ (or side-by-side windows) in Windows Extended mode.`r`n   • Launch Deck A normally in PowerPoint; launch Deck B as an independent process via Win+R -> POWERPNT.EXE /x.`r`n   • Assign Deck A and Deck B to separate slideshow monitors (or Browsed by an Individual Window) and capture each in OBS via Window Capture ('Windows 10 1903 and up').`r`n   • Set POWERPNT.EXE to 'High performance' in Windows Settings -> System -> Display -> Graphics.`r`n`r`n2. EXACT SETTINGS TOGGLES:`r`n   • Primary -> Control Center -> Pointer -> Configure Dual-Deck Sync -> Sync Mode: 'Local Dual-Window / COM'.`r`n   • Pick Label Preset ('English / Sinhala' or custom labels). Leave Targets on 'Auto (PowerPoint #1 / #2)' or click Refresh and pick each slideshow window explicitly.`r`n   • Primary Tray -> Enable 'Full Pointer Controls (PPT + Mute)' (Ctrl+F12).`r`n`r`n3. PRE-FLIGHT VERIFICATION CHECK:`r`n   • Click 'Test Sync (5s)' inside Dual-Deck Sync Setup -> confirms distinct PowerPoint PIDs (warns immediately if both share one PID!) and reports dispatch latency.`r`n   • Press your pointer Next button once and visually verify BOTH OBS sources advance cleanly (check Morph/Fade animations on the unfocused display; if animations drop frames, switch to Scenario D or C).`r`n`r`n4. SINGLE-KEYSTROKE & POINTER MAPPING:`r`n   • Next (both decks): Right, Down, PgDn, Space  |  Previous (both decks): Left, Up, PgUp.`r`n   • Opt-in 'B' Blackout: Enable only when Clicker Mute Button is NOT 'b' (auto-guarded against conflict).`r`n   • Link / Unlink Hotkey: Optional DualDeckToggleHotkey (default unassigned).`r`n`r`n5. LIVE USAGE & DRIFT RECOVERY:`r`n   • Open Live Operator Console -> Dual-Deck Sync strip (always visible while Dual-Deck is active).`r`n   • If one deck drifts by 1 slide: click Deck A (-1/+1) or Deck B (-1/+1) nudge buttons, or click 'Resync B->A' (PowerPoint COM) / 'Goto All' with an exact slide number.`r`n   • Click 'Unlink' to advance Deck A solo temporarily, then 'Link' to resume lockstep.`r`n   • OBS Freeze Monitor automatically receives slide-advance pulses so legitimate slide transitions stay healthy.",
        "scenario a primary pc two decks local dual extended displays powerpoint /x objid_nativeom animation diagnostic drift nudge resync", 0, "cc:3")

    Add("feat-scenario-b", "Features", "Dual-Deck Sync & Multi-Scenario Playbooks", "Scenario B — Dedicated Secondary Laptop Running Two Decks (Dual Extended Displays)",
        "Primary: Broadcast | Secondary Remote: Local Dual", "Primary Clicker / Remote Quick Deck", "Primary=Broadcast, Remote=LocalDual",
        "Run both presentations on a dedicated secondary laptop while keeping the Primary OBS streaming PC uncluttered.",
        "SCENARIO B — DEDICATED SECONDARY LAPTOP RUNNING TWO DECKS (2-PC SETUP)`r`n`r`n1. PHYSICAL & NETWORK CHECKLIST:`r`n   • Connect Primary (OBS Streaming PC) and Secondary (Presentation Laptop) to the same Gigabit LAN router (or pair over AES-256-GCM WAN Relay).`r`n   • On Secondary Laptop: attach 2 video outputs (or virtual/extended displays) routed back into Primary OBS via 2 HDMI capture inputs, a dual-channel capture card, OR 2 NDI Screen Capture feeds over Gigabit Ethernet.`r`n   • On Secondary Laptop: open Deck A in PowerPoint, then launch Deck B via Win+R -> POWERPNT.EXE /x.`r`n`r`n2. EXACT SETTINGS TOGGLES:`r`n   • Primary PC -> Control Center -> Pointer -> Configure Dual-Deck Sync -> Sync Mode: 'Broadcast to Remote Clients'. Enable 'Full Pointer Controls (PPT + Mute)' if clicker is on Primary.`r`n   • Secondary Laptop -> Launch PresenterSync_Remote.exe -> Pair via QR / Session Code (:4456) -> Connection & Pairing Settings -> Dual-Deck Role: 'Local Dual (2 Displays)'.`r`n   • Optional (driving directly from Secondary Laptop): Open Remote Tray -> Edit App Shortcuts... and bind RemoteNextSlideKey / RemotePrevSlideKey (raw arrow/PgDn keys are not globally intercepted on Remote unless bound).`r`n`r`n3. PRE-FLIGHT VERIFICATION CHECK:`r`n   • Run Primary 1-Click Pre-Flight Check -> confirm Secondary Remote appears Connected (Presenter or Director role, NOT Tally-Only).`r`n   • Press Next once on Primary clicker (or Remote Quick Deck) and confirm BOTH Deck A and Deck B video feeds advance cleanly inside OBS.`r`n`r`n4. SINGLE-KEYSTROKE & POINTER MAPPING:`r`n   • From Primary Clicker: Right, Left, Down, Up, PgDn, PgUp, Space (plus opt-in 'B' Blackout when Clicker Mute != 'b').`r`n   • From Secondary Laptop: Remote Quick Deck Next/Prev buttons or configured RemoteNextSlideKey / RemotePrevSlideKey.`r`n`r`n5. LIVE USAGE & DRIFT RECOVERY:`r`n   • Use Primary Operator Console (or Android/Web Podium) for Deck A ±1, Deck B ±1, Link/Unlink, Goto All, and Resync B->A.`r`n   • Keep Remote HUDs on the presenter display if feeding clean physical HDMI into OBS; software capture (NDI) respects 'Exclude HUDs & Windows from Screen Capture'.",
        "scenario b secondary laptop two decks local dual broadcast hdmi dual channel ndi gigabit lan powerpoint /x remote quick deck drift nudge", 0, "cc:3")

    Add("feat-scenario-c", "Features", "Dual-Deck Sync & Multi-Scenario Playbooks", "Scenario C — Two Dedicated Presentation Laptops + Primary PC (3-Device Gold Standard)",
        "Primary: Broadcast | Laptop 1: Deck A | Laptop 2: Deck B", "Bidirectional LAN/WAN slide_sync", "Primary=Broadcast, L1=DeckA, L2=DeckB",
        "Gold-standard 3-device architecture delivering smooth 60fps animations on both decks with bidirectional clicker sync and zero echo loops.",
        "SCENARIO C — TWO PRESENTATION LAPTOPS + PRIMARY STREAMING PC (3-DEVICE GOLD STANDARD)`r`n`r`n1. PHYSICAL & NETWORK CHECKLIST:`r`n   • Connect Primary Streaming PC (OBS) + Laptop 1 (Deck A, e.g., English) + Laptop 2 (Deck B, e.g., Sinhala) on the same wired Gigabit LAN (or E2EE WAN Relay).`r`n   • Feed Laptop 1 and Laptop 2 video into Primary OBS using 2 HDMI capture cards OR NDI Screen Capture over Gigabit Ethernet.`r`n   • Keep PowerPoint fullscreen and focused on BOTH Laptop 1 and Laptop 2 -> zero background GPU throttling (full 60fps Morph/Fade animations!).`r`n`r`n2. EXACT SETTINGS TOGGLES:`r`n   • Primary PC -> Control Center -> Pointer -> Configure Dual-Deck Sync -> Sync Mode: 'Broadcast to Remote Clients' -> Enable 'Full Pointer Controls (PPT + Mute)'.`r`n   • Laptop 1 -> PresenterSync_Remote.exe -> Pair to Primary (:4456 or WAN) -> Dual-Deck Role: 'Deck A'.`r`n   • Laptop 2 -> PresenterSync_Remote.exe -> Pair to Primary (:4456 or WAN) -> Dual-Deck Role: 'Deck B'.`r`n   • Ensure both Remotes have Presenter or Director role in Operator Console Roster (Tally-Only remotes cannot drive slides).`r`n`r`n3. PRE-FLIGHT VERIFICATION CHECK:`r`n   • Open Primary Operator Console -> verify Laptop 1 and Laptop 2 appear Active in the Roster.`r`n   • Click Next once on Primary clicker (or from Laptop 1's Quick Deck / RemoteNextSlideKey) -> verify BOTH OBS feeds advance simultaneously with zero double-step.`r`n`r`n4. SINGLE-KEYSTROKE & POINTER MAPPING:`r`n   • Primary clicker (Right, Left, Down, Up, PgDn, PgUp, Space, opt-in 'B' Blackout) broadcasts slide_sync to both laptops simultaneously.`r`n   • Bidirectional from Laptop 1 or Laptop 2: Quick Deck Next/Prev or bound RemoteNextSlideKey / RemotePrevSlideKey advances local deck + fans out to peer via Primary with 3-layer echo/loop shield (originDeviceId exclusion, 64-ID/5s cmdId dedup, 120ms synthetic guard + ttl).`r`n`r`n5. LIVE USAGE & DRIFT RECOVERY:`r`n   • Single-deck correction: Click Deck A ±1 or Deck B ±1 in Operator Console, Android Podium, or Web Remote — Primary routes targeted commands ONLY to Laptop 1 (Deck A) or Laptop 2 (Deck B)!`r`n   • Use Goto All / Resync B->A for instant PowerPoint COM resync, or Unlink/Link during bilingual Q&A.",
        "scenario c two laptops 3 device gold standard broadcast decka deckb 60fps animation bidirectional echo loop ndi hdmi drift nudge resync", 0, "cc:3")

    Add("feat-scenario-d", "Features", "Dual-Deck Sync & Multi-Scenario Playbooks", "Scenario D — Hybrid 2-Device Setup (Recommended Sweet Spot)",
        "Primary: Hybrid (Local Deck A + Broadcast) | Laptop 2: Deck B", "1 Clicker on Primary (or Remote)", "Primary=Hybrid, Remote=DeckB",
        "Best-value 2-device setup: Primary runs Deck A locally while a second laptop runs Deck B—only 1 HDMI card or NDI feed needed, full 60fps on both!",
        "SCENARIO D — HYBRID 2-DEVICE SETUP (RECOMMENDED SWEET SPOT)`r`n`r`n1. PHYSICAL & NETWORK CHECKLIST:`r`n   • Primary PC runs OBS Studio AND Deck A (e.g., English) natively (captured directly via OBS Window/Display Capture — zero capture card needed for Deck A!).`r`n   • Secondary Laptop runs Deck B (e.g., Sinhala) fullscreen and focused, sent into Primary OBS via ONLY 1 HDMI capture card OR 1 NDI feed over Gigabit LAN.`r`n   • Because each PC runs only one presentation, BOTH decks stay focused for smooth 60fps animations!`r`n`r`n2. EXACT SETTINGS TOGGLES:`r`n   • Primary PC -> Control Center -> Pointer -> Configure Dual-Deck Sync -> Sync Mode: 'Hybrid (Local + Broadcast)'.`r`n   • Primary Tray -> Enable 'Full Pointer Controls (PPT + Mute)' (Ctrl+F12).`r`n   • Secondary Laptop -> PresenterSync_Remote.exe -> Pair to Primary (:4456 or WAN) -> Connection & Pairing Settings -> Dual-Deck Role: 'Deck B'.`r`n`r`n3. PRE-FLIGHT VERIFICATION CHECK:`r`n   • Confirm Secondary Laptop appears Connected in Operator Console Roster (Presenter/Director role).`r`n   • Press Next once on Primary clicker -> confirm Deck A advances locally on Primary AND Deck B advances on Secondary inside OBS simultaneously.`r`n`r`n4. SINGLE-KEYSTROKE & POINTER MAPPING:`r`n   • Primary clicker: Right, Left, Down, Up, PgDn, PgUp, Space (plus opt-in 'B' Blackout when Clicker Mute != 'b').`r`n   • Optional Secondary trigger: Remote Quick Deck or bound RemoteNextSlideKey / RemotePrevSlideKey advances Deck B locally and sends slide_sync upstream so Primary advances Deck A automatically!`r`n`r`n5. LIVE USAGE & DRIFT RECOVERY:`r`n   • Unlink temporarily pauses Broadcast to Laptop 2 while Primary continues advancing Deck A solo; Link resumes lockstep.`r`n   • Deck A ±1 adjusts Primary locally; Deck B ±1 sends a targeted DeckB-only command to Laptop 2; Resync B->A jumps Laptop 2's PowerPoint directly to Primary's current slide number.",
        "scenario d hybrid 2 device recommended sweet spot local broadcast deckb 1 hdmi ndi 60fps animation drift nudge resync unlink", 0, "cc:3")

    Add("feat-scenario-e", "Features", "Dual-Deck Sync & Multi-Scenario Playbooks", "Scenario E — Mixed Presentation Apps (Google Slides / Canva / Impress / PDF) & NDI Over Gigabit LAN",
        "Control Center > Pointer > Dual-Deck Sync (Window Targets + Focus-Swap)", "PostMessage / ControlSend / <40ms Focus-Swap", "AllowFocusSwap = OFF (Opt-In)",
        "Combine PowerPoint with Google Slides, Canva, LibreOffice Impress, or PDF viewers, plus practical wired Gigabit NDI setup tips and honest caveats.",
        "SCENARIO E — MIXED PRESENTATION APPS & NDI OVER GIGABIT LAN`r`n`r`n1. PHYSICAL & NETWORK CHECKLIST (NDI OVER GIGABIT LAN):`r`n   • Connect PCs via wired Gigabit Ethernet (1000 Mbps switch/router; avoid congested Wi-Fi for full-motion video).`r`n   • On Deck PC(s): Install free NDI Tools -> launch 'NDI Screen Capture' -> select the display/window running Google Slides, Canva, Impress, or PDF.`r`n   • On Primary OBS PC: Install the DistroAV (obs-ndi) plugin -> add an 'NDI Source' -> pick the Deck PC stream (set Bandwidth: Highest, Latency: Low).`r`n`r`n2. EXACT SETTINGS TOGGLES:`r`n   • Primary (or Remote) -> Configure Dual-Deck Sync -> click 'Refresh' and pick the exact window for Deck A / Deck B (format: Title|exe, e.g., 'Slides - Google Chrome|chrome.exe', 'Presentation|soffice.bin', 'Deck.pdf|sumatrapdf.exe').`r`n   • Default dispatch uses non-focus-stealing PostMessage (browsers) or ControlSend (Impress/PDF).`r`n   • If a browser (especially Canva or fullscreen Chrome/Edge) ignores background keys, check 'Allow rapid focus-swap fallback (<40ms)' in Dual-Deck Sync Setup (opt-in; briefly focuses target, injects key, and restores prior foreground window).`r`n`r`n3. HONEST LIMITATIONS & CAVEATS:`r`n   • GotoSlide & Resync B->A require PowerPoint COM: on Chrome/Edge/Canva/Impress/PDF they gracefully report unsupported — use Deck A/B ±1 nudges to realign drift.`r`n   • Chromium background-timer throttling: unfocused Chrome/Edge tabs may stutter animations; pair with Scenario D (Hybrid) or Scenario C (2 Laptops) + NDI so the browser stays focused on its own PC!`r`n   • Canva presentations: bind the exact browser window title and test with Focus-Swap ON before going live.`r`n`r`n4. PRE-FLIGHT VERIFICATION CHECK:`r`n   • Click 'Test Sync (5s)' -> confirm both targets report 'sent (postmessage/controlsend/focus_swap)' and visually verify both slides flip on screen.`r`n`r`n5. SINGLE-KEYSTROKE MAPPING & DRIFT RECOVERY:`r`n   • Next: Right, Down, PgDn, Space (dispatches {PgDn}) | Prev: Left, Up, PgUp (dispatches {PgUp}) | Opt-in 'B' Blackout (note: PDF readers ignore 'b').`r`n   • Use Operator Console / Android / Web Deck A ±1 or Deck B ±1 nudges anytime one app skips or pauses an animation step.",
        "scenario e mixed apps google slides canva libreoffice impress pdf chrome edge ndi gigabit lan distroav postmessage controlsend focus swap limitation", 0, "cc:3")

    Add("feat-scenario-f", "Features", "Dual-Deck Sync & Multi-Scenario Playbooks", "Scenario F — Single-Host Multi-Output / Defense & Committee Presentation Setup",
        "Operator Console | Pre-Flight | Stage Timer | Mark Edit Point | Freeze Filter", "MarkChapterHotkey / FreezeFilterHotkey", "Single Host + Presenter/Audience Displays",
        "Streamlined single-host playbook for thesis/committee defenses and high-stakes talks using Pre-Flight, Synced Stage Timer, Chapters, and Safety Alerts.",
        "SCENARIO F — SINGLE-HOST MULTI-OUTPUT / DEFENSE & COMMITTEE SETUP`r`n`r`n1. PHYSICAL & DISPLAY CHECKLIST:`r`n   • Display 1 (Presenter Laptop): PowerPoint Presenter View + PresenterSync HUD + optional Live Operator Console.`r`n   • Display 2 (Audience Projector / Committee Monitor / OBS): Clean Audience Slideshow output.`r`n   • Optional Podium Companion: Pair an Android phone/tablet or iPad browser (http://<host-ip>:4456/) as a silent OLED Podium Timer & Edit-Point controller.`r`n   • Hardware HDMI Note: Keep PresenterSync HUDs on Display 1 (Presenter display) so physical projector cables never show overlays; software capture (Zoom/OBS) is protected automatically by Universal Capture Exclusion.`r`n`r`n2. EXACT SETTINGS TOGGLES:`r`n   • Audio Routing Mode: Mode 1 (OBS + VB-Cable), Mode 2 (Zoom/Teams/Meet Direct), or Mode 3 (Dual App Sync).`r`n   • Enable Safety Watchdogs in Control Center -> Audio & Conf / OBS & Stream: Voice-While-Muted, Unmuted Dead-Air, Audio Clipping (0 dBFS), Still-Paused Recording Reminder, and Scene Freeze Monitor.`r`n   • Optional: Bind MarkChapterHotkey (Profiles & Sys) for 1-keystroke Q&A / Edit-Point chapter markers, and FreezeFilterHotkey if you need to freeze the audience display while looking up backup slides.`r`n`r`n3. PRE-FLIGHT VERIFICATION CHECK (60 SECONDS BEFORE START):`r`n   • Open Live Operator Console -> click 'Pre-Flight' -> verify all 6 live gates (OBS WS + Mic Input, Active Scene / Freeze OFF, Live Mic Signal, Conferencing Window, Bridge/Companions, Recording Disk Space) show PASS (use inline Fix buttons if any WARN/FAIL).`r`n   • Optionally test alerts safely via Control Center -> HUD & Theme -> 'Test Alerts' Sandbox (3s [TEST] preview, zero live state mutation).`r`n`r`n4. SINGLE-KEYSTROKE & POINTER MAPPING:`r`n   • Enable Full Pointer Controls (Ctrl+F12): standard clicker arrows/PgDn drive PowerPoint behind Zoom/OBS; Mute button (default 'b', hold >= 350ms for Cough Mute) controls mic cleanly.`r`n   • Stage Countdown Timer: Start 15m / 30m / Custom duration from Operator Console or Android/Web Podium -> syncs drift-free across all screens with Normal -> Amber (<= 5:00) -> Red Pulse (<= 1:00 & +MM:SS Overtime).`r`n`r`n5. LIVE USAGE & RECOVERY:`r`n   • Drop instant timestamped chapter markers ('Mark Edit Point') at section transitions or Q&A start -> exports cleanly to OBS Chapters, CSV, Markdown, or YouTube timestamps via Session Timeline.`r`n   • Hold [FRZ] (~0.6s) to freeze the audience feed cleanly if switching backup charts; press +5m on Stage Timer if the committee extends Q&A.",
        "scenario f defense committee single host multi output presenter view audience display preflight stage countdown timer overtime mark edit point chapters freeze filter clipping dead air", 0, "cc:2")

    Add("feat-cough", "Features", "PowerPoint & Hardware Clicker", "Cough / Push-to-Mute Hold Gesture",
        "Settings > Enable Cough / Push-to-Mute (Hold)  |  Control Center > Pointer", "Hold Mute Button >= 350ms", "OFF (Standard Toggle)",
        "Temporarily mute just by holding your clicker mute button down—and automatically return to LIVE upon release.",
        "COUGH / PUSH-TO-MUTE GESTURE`r`n`r`n• Standard Mode (OFF): Every button tap flips Mute <-> Live.`r`n• Cough Mode (ON):`r`n  - Tap briefly (< 350ms): Toggles normally (stays Muted or Live).`r`n  - Hold down (>= 350ms): Mutes immediately when held, waits cleanly while you clear your throat or speak off-camera, then sends a second toggle automatically the moment you lift your finger so you return straight to LIVE!`r`n• Works on BOTH Primary Host and PresenterSync Remote.",
        "cough push to mute hold gesture 350ms tap release")

    Add("feat-hud-actions", "Features", "HUD Customization & Visuals", "Interactive Clickable HUD Pills & Drag Separation",
        "Indicator Appearance > Interactive HUD Click Actions", "Short-Click vs Drag", "ON",
        "Short-clicking any pill triggers instant quick-actions while moving >= 4px cleanly drags the whole stack.",
        "CLICK VS DRAG PROTECTION`r`n`r`nPresenterSync measures exact mouse travel and hold time between Left-Button-Down and Release:`r`n• Short Click (travel <= 3px AND duration < 400ms): Snaps coordinates cleanly to prevent tiny jitter and triggers the pill's quick-action:`r`n  - Mic Pill -> Toggle Mute`r`n  - REC Pill -> Start/Stop Recording`r`n  - CHAT Pill -> Acknowledge & Focus Meeting`r`n  - STUDIO Pill -> Toggle OBS Studio Mode`r`n  - SCENE Pill -> Open Live Popup OBS Scene Switcher`r`n  - STREAM Pill -> Tooltip with live Congestion % & Skipped Frames`r`n  - VCAM Pill -> Toggle OBS Virtual Camera`r`n• Drag (> 3px OR >= 400ms): Smoothly drags all 4 HUD tiers together as one unified stack without firing any pill clicks.",
        "clickable pills quick actions drag vs click scene switcher popup tooltip")

    Add("feat-snapping", "Features", "HUD Customization & Visuals", "Magnetic Screen/Window Snapping, Click-Through & Auto-Dodge",
        "Indicator Appearance / Control Center > HUD & Theme", "Hold Alt to grab", "Snap=ON, Dodge=OFF, Click-Through=OFF",
        "Alignment and visibility tools so your HUD always sits neatly out of the way of buttons beneath it.",
        "MAGNETIC SNAPPING, DODGE & CLICK-THROUGH`r`n`r`n• Magnetic Snap (Default ON): On drag drop, edges within 14px align flush with monitor work-area edges, screen midpoints, and open OBS, PowerPoint, Zoom, or Teams windows.`r`n• Auto-Dodge on Hover (Default OFF): Full opacity until your mouse approaches—then fades to 15% opacity and turns click-through until your mouse moves away.`r`n• Click-Through Mode (Default OFF): Permanently lets mouse clicks pass straight through the HUD to buttons beneath it.`r`n• Alt Override: Whenever Click-Through or Auto-Dodge is ON, simply hold down Alt to temporarily grab, click, or right-click any pill!",
        "magnetic snap 14px auto dodge click through alt hold grab")

    Add("feat-themes", "Features", "HUD Customization & Visuals", "5 HUD Color Palettes, Dark/Light Themes, Opacity & 8 Scales",
        "Indicator Appearance / Control Center > HUD & Theme", "Cycle Theme in Help > Live Status", "System / Standard / 85% / 1.0x",
        "Customize pill color schemes (including Colorblind Safe), corner styles, transparency, and 0.25x-5.0x scale.",
        "VISUAL CUSTOMIZATION SUITE`r`n`r`n• 5 HUD Color Palettes: Standard, Colorblind Safe (Okabe-Ito blue/orange), OLED Stealth, Broadcast Tally, and Cyber Ocean.`r`n• 3 App Window Themes: Follow System (live OS sync), Dark Mode, and Light Mode.`r`n• 3 Transparency Levels: Solid (100%), Frosted (85%), Ghost (50%).`r`n• 8 Pixel-Sharp Scales: 0.25x (Tiny) up to 5.0x (Gigantic) for massive Smart Boards.`r`n• Voice Activity Bar + Breathing Pulse + Monochromatic Icons + 3-Level Corner Style (Pill / Rounded / Crisp).",
        "themes colorblind okabe ito oled stealth broadcast cyber ocean opacity scale 5.0x")

    Add("feat-audio-toast", "Features", "HUD Customization & Visuals", "Mute Audio Cue (2-Tone Beep) & Cursor Status Toast",
        "Indicator Appearance / Control Center > Audio & Conf", "None", "Both OFF by default",
        "Optional eyes-free acoustic confirmation tones and brief cursor tooltip notifications when muting/unmuting.",
        "EYES-FREE MUTE CONFIRMATION`r`n`r`n• Mute Audio Cue (Beep): Plays a distinct 2-tone rising chime when LIVE and a soft falling chime when MUTED—never blocking hotkey execution.`r`n• Mute Status Toast: Displays a crisp 1.5-second tooltip right near your cursor ('MIC MUTED' / 'MIC LIVE').`r`n• Both default to OFF so nothing changes unexpectedly until you turn them ON.",
        "audio cue beep toast eyes free chime tooltip confirmation")

    Add("feat-profiles", "Features", "Profiles, Updates & Startup", "Persistent Named Configuration Profiles & App-Trigger Auto-Switch",
        "Settings > Configuration Profiles / Manage Profiles & Auto Rules...", "1-click switch / Active App", "Default / Auto-Switch OFF",
        "Save distinct profiles for different rooms or apps and optionally auto-switch whenever OBS, Zoom, or Teams becomes active.",
        "CONFIGURATION PROFILES & APP-TRIGGER AUTO-SWITCH`r`n`r`n• Create named snapshots stored cleanly under [Profile:<Name>] in MicOverlay_Config.ini.`r`n• Optional App-Trigger Rules (e.g. obs64.exe=OBS|Zoom.exe=Zoom|ms-teams.exe=Teams): When enabled in Profile Manager or Tray -> Configuration Profiles -> Auto-Switch by Active App, PresenterSync switches automatically when a matching app focuses and restores your prior manual profile when focus leaves.",
        "profiles save load switch delete manager snapshot presets classroom auto trigger obs64 zoom teams")

    Add("feat-diagnostics", "Features", "Profiles, Updates & Startup", "One-Click Sanitized Diagnostics Export (Zero Secret Leakage)",
        "Tray > Export Sanitized Diagnostics... / Help Status / Control Center", "None", "Redacts all passwords & tokens",
        "Exports a troubleshooting report masking ObsPassword, PairingCodes, SessionToken, and Paired Device tokens.",
        "SANITIZED DIAGNOSTICS EXPORT`r`n`r`n• Captures App/OS versions, Live Status summary, Host Bridge listener metrics, network endpoints, Auto-Profile state, and sanitized INI settings into a plain-text .txt file.`r`n• Automatically replaces all passwords, Internet/Session pairing codes, and device auth tokens with [REDACTED] before writing.",
        "diagnostics export support bundle redact sanitize password token troubleshooting")

    Add("feat-system", "Features", "Profiles, Updates & Startup", "Control Center Dashboard, Start with Windows & Update Checker",
        "Tray > Control Center... / Settings > Start with Windows / Check for Updates...", "Auto-check manual only", "Startup OFF",
        "All-in-one 6-tab settings dashboard, opt-in Windows Run startup toggle, and SemVer GitHub update checker.",
        "SYSTEM UTILITIES`r`n`r`n• Unified Control Center: Edit every setting across 6 tabs with live validation—invalid hotkeys are flagged cleanly in the status bar without corrupting saved configuration.`r`n• Start with Windows: Strictly OFF by default; adds/removes HKCU Run startup entry when toggled.`r`n• GitHub Update Checker: Safely checks https://api.github.com/repos/SaabithJiffry/PresenterSync/releases/latest when clicked and compares SemVer.",
        "control center apply save start with windows update checker github semver")

    Add("feat-secondary-mic", "Features", "HUD Customization & Visuals", "Secondary Independent Mic Pill (Primary Host Only)",
        "Tray > Show Secondary Mic Pill (Mic-Only) / Control Center > HUD & Theme", "Independent Drag & [SecondaryPosition]", "OFF (Primary-Only)",
        "Toggles a second standalone Mic-only pill with independent drag/snap coordinates while staying synced live to Primary mic state.",
        "SECONDARY INDEPENDENT MIC PILL (PRIMARY APP ONLY)`r`n`r`n• Dedicated Mic-Only Tier: Displays strictly the LIVE / MUTED Mic pill without duplicating extra telemetry tiers—ideal for placing on a second monitor, teleprompter, or speaker notes corner.`r`n• Independent Drag & Reset: Dragging moves only the secondary pill and saves cleanly under [SecondaryPosition] X/Y; Primary Indicator Position stays untouched.`r`n• Synchronized State: Shares mute state, click-to-mute, breathing pulse, custom hex theme colors, voice meter activity, and independent hover Auto-Dodge.",
        "secondary mic pill independent primary monitor second display duplicate indicator appearance")

    Add("feat-director", "Features", "Audio Routing & OBS Telemetry", "Director Deck, Standby BRB Curtain, Countdown Timer & Stage Nudge",
        "Tray > OBS Director & Standby / Remote Companion Deck", "Scene / Split / BRB / Timer / Nudge", "Synced across Host & Remotes",
        "Switch OBS scenes, split recording chapters, trigger Standby BRB curtain macros, run synced countdown timers, and send silent nudges.",
        "WIRELESS DIRECTOR DECK, TIMER & STAGE NUDGE`r`n`r`n• OBS Scene Switcher & Recording Controls: Switch Program scenes, Pause/Resume recording, or Split chapters from Primary or any paired Remote.`r`n• Standby / BRB Curtain Macro: Snapshots mic mute + scene, switches cleanly to Standby scene & mutes mic, then restores prior scene & mute state on return.`r`n• Synchronized Presenter Countdown Timer: 5/10/15/45m presets or custom durations with 2:00 checkpoint warning & overtime clock.`r`n• Silent Stage Nudge: Pushes unobtrusive floating cues onto Primary and Android screens without entering OBS display captures.",
        "director deck standby brb curtain timer countdown stage nudge scene switch split chapter")

    Add("feat-ptt", "Features", "PowerPoint & Hardware Clicker", "Push-to-Talk Mode & Custom Hex HUD Theme Colors",
        "Tray > Settings > Enable Push-to-Talk / Indicator Appearance > HUD Color Preset > Custom", "Hold-to-Unmute (>= 300ms)", "PTT OFF / Custom Hex Optional",
        "Keep mic muted by default until clicker or floating pill is held down, and personalize #RRGGBB live/muted colors with WCAG contrast.",
        "PUSH-TO-TALK & CUSTOM HEX THEME COLORS`r`n`r`n• Push-to-Talk Mode: Mutes mic by default and unmutes strictly while holding down your clicker mute key (Windows) or floating pill (Android), automatically returning to MUTED on release.`r`n• Custom Hex HUD Colors: Configure Custom Live Hex and Custom Muted Hex in Appearance or Control Center -> HUD & Theme with automatic WCAG contrast icon coloring.",
        "push to talk ptt hold unmute custom hex colors wcag contrast palette")

    Add("feat-timeline", "Features", "Profiles, Updates & Startup", "Session Activity Timeline & Chapter CSV / Markdown / YouTube Export",
        "Tray > OBS Director & Standby > View & Export Session Timeline...", "Up to 2,000 events", "Auto-recorded in memory",
        "Records session mic, scene, slide, recording split, Standby, alert, and remote events and exports Video Editor CSV chapters, Markdown, or YouTube timestamps.",
        "SESSION TIMELINE & VIDEO EDITOR CHAPTER EXPORTER`r`n`r`n• Bounded 2,000-Entry Timeline: Tracks Mic transitions, OBS recording start/pause/split, scene switches, Standby macros, slides, timers, and remote clients cleanly in memory.`r`n• Multi-Format Exports: Save CSV Chapter Markers (Timecode, Seconds, Color, Category, Marker Name, Notes), full Markdown Session Summary (.md), or copy 00:00 YouTube Chapters straight to clipboard.",
        "session timeline chapter csv markdown youtube export markers recording log")

    Add("feat-hud-gestures", "Features", "HUD Customization & Visuals", "Minimal Default-OFF Extra HUDs, 1-Click Disable & 4-Gesture Mapping",
        "Control Center > HUD & Theme / Tray > Disable All Extra HUDs", "4 Configurable Gestures", "Extra HUDs OFF on fresh install",
        "Fresh installs start minimal with only the core LIVE/MUTED Mic pill ON; configure Single/Double/Long/Very Long Press gestures cleanly.",
        "DEFAULT-OFF EXTRA HUDs & UNIFIED 4-GESTURE MAPPING`r`n`r`n• Minimal Fresh Defaults: Only the primary LIVE/MUTED Mic pill is enabled by default. Opt in cleanly to Zoom/Rec/Studio/Scene/Stream/Bitrate/Secondary pills anytime, or click 'Disable All Extra HUDs' in Tray or Control Center to return to mic-only.`r`n• 4-Gesture Guardrails: Customize Single Tap, Double Tap, Long Press (~600ms Amber ring), and Very Long Press (~1400ms Cyan/Red ring). Destructive actions (Stop Recording) safely require hold rings, and dragging >= 4px cancels any gesture.",
        "default off extra huds disable all gestures single double long press guardrails", 0, "gestures")

    Add("feat-freeze-monitor", "Features", "Safety Watchdogs & CLI", "Smart Feed Monitor: Freeze, Corrupted (SMPTE Bars) & Mark as Slides",
        "Control Center > OBS & Stream / Freeze Alert Banner", "1-Click Mark as Slides (Static OK)", "Auto Mode + SMPTE Bar Detection",
        "Detects camera/smartboard freezes, SMPTE color-bar signal corruption ('Feed Corrupted'), and disconnected capture devices with extended-display slide accuracy.",
        "SMART SCENE FREEZE & CORRUPTED FEED MONITOR`r`n`r`n• Extended-Display Presentation Accuracy: Remote presentation pulses target the active extended/HDMI presentation display (not Monitor 1 presenter multitasking) with visual MAD delta filtering and HDMI capture-latency tolerance so static slides never trigger false freeze alerts while genuinely frozen HDMI captures still alert reliably.`r`n• Feed Corrupted (SMPTE Color Bars): Detects hardware capture-card 'No Signal' / SMPTE color-bar test patterns even when frames aren't black, alerting 'FEED CORRUPTED' with 1-click Reset Source.`r`n• 1-Click 'Mark as Slides (Static OK)' & Clean Dismiss: Marking a source Static OK cleanly suppresses Tier 2/3 freeze alarms for that source while keeping Tier 1 Disconnected and Tier 1.5 Corrupted alerts 100% active; clicking Dismiss resets pulse baselines and enforces a cooldown so unchanged slides do not re-trigger.`r`n• Freeze Filter Interlock: Automatically suppresses Tier 2/3 'Feed Frozen' alerts while your OBS Freeze Filter is intentionally active.",
        "freeze monitor corrupted smpte color bars static slides override capture card hdmi dshow ffmpeg active monitor extended display dismiss", 0, "cc:2")

    Add("feat-os-mic-mute-guard", "Features", "Safety Watchdogs & CLI", "System-Level (OS / Hardware) Microphone Mute Guard & Translucent Glass Pill",
        "Control Center > Audio & Conf / Layer 1 Mic Pill / Operator Console", "500ms WASAPI + 1-Click Unmute", "ON by Default (Always / LIVE Only)",
        "Detects Windows/hardware microphone mute in real time, fires an all-HUDs-closed alert with 1-click Unmute & Sound Settings, and shifts the Layer 1 Mic Pill to a sleek translucent amber-crimson glass OS MUTE state.",
        "SYSTEM-LEVEL (OS / HARDWARE) MICROPHONE MUTE GUARD (WINDOWS PRIMARY)`r`n`r`n• Real-Time Windows Core Audio / WASAPI Monitoring: Checks your active OBS target microphone endpoint (matching OBS device_id or microphone name, with automatic fallback to Windows default capture & USB/wireless hot-swap rebind) every 500ms—catching Windows Sound Settings mutes, laptop keyboard mic-mute keys, and USB/headset hardware mute switches.`r`n• Visual Indicator Legend (System Mute vs. App Mute):`r`n  - Normal App Mute (OBS / Zoom): Translucent Red MUTED pill (or Translucent Green LIVE pill when unmuted).`r`n  - OBS LIVE + System / OS Mute (Urgent — unmuted in OBS, broadcasting silence): Pure borderless translucent Warm Amber frosted-glass pill (matching standard HUD glass edges, zero colored outline rim), high-contrast deep espresso ink, and pixel-locked 3-slot justified layout: left-pinned crossed-mic icon, centered 'LIVE' status, subtle vertical hairline, and right-pinned 'OS' marker (168px Text Mode; zero horizontal jump on toggle) or fixed-slot crossed-mic + 'OS!' (80px Icon-Only Mode).`r`n  - OBS MUTED + System / OS Mute (Safe — both OBS and Windows muted): Pure borderless translucent Deep Crimson-Rust frosted-glass pill with crisp high-contrast ink and the exact same pixel-locked 3-slot justified layout ('MUTED | OS' in 168px Text Mode or fixed-slot crossed-mic + 'OS' in 80px Icon-Only Mode).`r`n• All-HUDs-Closed Dedicated Pop-Up Alert: Fires capture-safe on your active monitor (cleanly vertically stacked with any other active alerts, never overlapping) even when all HUD pills are hidden or closed, and automatically suppresses duplicate Dead-Mic alerts while OS-muted. Default 'Always' mode warns once when OS mute engages and escalates immediately to CRITICAL if you unmute OBS while still OS-muted; auto-dismisses the instant the OS mic unmutes. Switch to 'LIVE Only' in Control Center > Audio & Conf if preferred.`r`n• 1-Click Recovery & Hardware Switch Note: Click 'Unmute System Mic' on the alert banner, Live Operator Console header ([OS MUTE!]), Pre-Flight Check, or Mic Pill / Tray right-click menu (or assign 'Unmute System Mic (Windows)' to a Mic Pill gesture). Note: Physical inline hardware mute switches on some USB/headset mics may immediately re-mute in hardware—PresenterSync detects this automatically and advises pressing your physical mic switch or opening Windows Sound Settings (ms-settings:sound).`r`n• Broadcast Ecosystem Integration: Logs '[Auto] System Mic Muted' chapters when Auto-Mark Fault Chapters is ON during recording, and can be safely previewed via Control Center > Profiles & Sys > Test Alerts > 'System Mic Muted (OS)' (3s [TEST] banner, zero live mutation).",
        "os mute system mute hardware mute glass amber rim translucent wasapi sound settings unmute system mic physical switch drift privacy keyboard mute", 0, "cc:1")

    Add("feat-deadmic-nosignal", "Features", "Safety Watchdogs & CLI", "Dual-Metric Mic Alerts: Voice-While-Muted & Unmuted Dead-Air",
        "Control Center > Audio & Conf / Mic No-Signal Banner", "Pre-Fader Voice + Post-Fader Dead-Air", "ON (Disarms on BRB / Offline)",
        "Dual-metric OBS/WASAPI monitoring detects both speaking while muted (pre-fader) and unmuted dead-air silence (post-fader) across Host, Android, and Web Remote.",
        "DUAL-METRIC MIC AUDIO MONITORING`r`n`r`n• Pre-Fader Voice-While-Muted: Detects live microphone speech even while the OBS source is muted (using pre-fader InputVolumeMeters + CoreAudio), flashing an immediate amber reminder.`r`n• Post-Fader Unmuted Dead-Air (35s @ -65 dBFS): Catches muted OS mixers, unplugged cables, or -inf dB faders when unmuted and not in BRB Standby; clears instantly on audio recovery or mute.`r`n• Actionable Capture-Safe Banners: Pops on your presenting monitor (even with HUDs closed) with 'Mute Mic' / 'Dismiss', synced live to Android Podium & Web Remote.",
        "dead mic no signal unmuted silent voice while muted pre fader post fader inputvolumemeters wasapi podium alert", 0, "cc:1")

    Add("feat-source-reset", "Features", "Audio Routing & OBS Telemetry", "Recursive OBS Source Reset & Global Reset Hotkey",
        "Control Center > Profiles & Sys / Web & Android Reset Source", "ResetSceneHotkey (Customizable)", "150ms toggle + dshow self-heal",
        "Fixes frozen webcams or capture cards cleanly without cutting audio by toggling active video items recursively.",
        "RECURSIVE SOURCE-LEVEL FREEZE RESET`r`n`r`n• Targets ONLY active visual items (nested groups/scenes supported up to 6 levels deep), preserving live microphones untouched.`r`n• Re-enables dshow_input sources with automatic +1500ms retry/recovery if USB bandwidth stalls, persisted safely against orphan crashes.`r`n• Trigger from Freeze Alert banner, ResetSceneHotkey, Android Podium, or Web Remote.",
        "recursive source reset freeze webcam hdmi dshow hotkey", 0, "cc:6")

    Add("feat-updater-channels", "Features", "Profiles, Updates & Startup", "Always-Interactive Dual-Channel Stable / Nightly Updater & Rollback Picker",
        "Control Center > Profiles & Sys / About > Check for Updates / Tray", "SHA-256 Verified", "Stable Channel (Opt-In Nightly)",
        "Manual 'Check for Updates' always opens the interactive Stable/Nightly channel switcher and release/rollback picker—even when already up to date.",
        "ALWAYS-INTERACTIVE DUAL-CHANNEL UPDATER`r`n`r`n• Always Opens Interactively: Clicking 'Check for Updates' in Tray, Control Center, or About opens the channel switcher and release/rollback picker even if you are already on the latest version.`r`n• Stable & Nightly Channels: Switch cleanly between finalized Stable GitHub Releases and latest main Nightly builds with clear channel guidance.`r`n• Fail-Closed SHA-256 Verification: Verifies flat SHA256SUMS.txt digests strictly before launching any update or rollback, and degrades cleanly on GitHub API 403/429 rate limits.",
        "updater stable nightly sha256 build selector rollback picker github releases rate limit always interactive", 0, "updates")

    Add("feat-setup-wizard", "Features", "Getting Started & Overview", "Guided 4-Step Setup Wizard & Zero-Config Classroom UDP Discovery",
        "Tray > Settings > Guided Setup Wizard... (First-Run Auto)", "UDP Discovery :4457", "4 Live Hardware/Network Checks",
        "Interactive setup checklist probing OBS (:4455), CoreAudio routing, floating pill display, and Classroom LAN UDP beacon readiness.",
        "GUIDED SETUP WIZARD & CLASSROOM UDP DISCOVERY`r`n`r`n• 4-Step Windows Setup Probe: Checks OBS WebSocket :4455 reachability, Audio Routing & CoreAudio meter, active HUD window, and Host Bridge :4456 + Classroom UDP Discovery (:4457).`r`n• One-Click Tools: Flash HUD Pill to locate it, open Pairing QR directly, or jump straight into Control Center.",
        "guided setup wizard onboarding checklist udp discovery 4457 classroom lan auto find", 0, "remote_info")

    Add("feat-obs-transition", "Features", "Audio Routing & OBS Telemetry", "Native OBS Scene Transition Keystroke & Bounce Filter",
        "Settings > Change Pointer OBS Transition Button / Control Center > OBS & Stream", "HwTransitionHotkey / ObsTransitionHotkey", "25ms bounce shield",
        "Bind a dedicated clicker button or OBS fallback hotkey to trigger Preview <-> Program transitions with zero-lag SetKeyDelay -1, -1.",
        "NATIVE OBS SCENE TRANSITION (TriggerObsSceneTransition)`r`n`r`n• Dedicated Clicker Binding (HwTransitionHotkey): Enable 'Enable Pointer OBS Scene Transition' and assign a clicker button; bound with the '$' hook prefix so PowerPoint intercepts never collide.`r`n• Studio Mode & Fallback: Calls OBS WebSocket TriggerStudioModeTransition when Studio Mode is active, SetCurrentProgramScene when a preview/previous scene is known, or ControlSend (ObsTransitionHotkey) with zero-lag SetKeyDelay -1, -1 when OBS WS cannot determine a target scene.`r`n• 25ms Micro-Bounce Filter: Prevents noisy wireless clicker switches from double-triggering transitions.",
        "obs scene transition studio mode hwtransitionhotkey obstransitionhotkey triggerobsscenetransition bounce")

    Add("feat-preflight-bundle", "Features", "Profiles, Updates & Startup", "Go Live 10s Rehearsal, Portable Settings Bundle & Quick-Nudge Presets",
        "Tray > Go Live 10-Second Rehearsal... / Control Center > Profiles & Sys", "Pre-Flight / .json / .ini", "5 Live Gates",
        "Run a 10-second 5-gate rehearsal check before going live, export/import portable settings bundles, and customize Quick-Nudge presets.",
        "PRE-FLIGHT REHEARSAL, PORTABLE BUNDLES & QUICK-NUDGE PRESETS`r`n`r`n• Go Live 10-Second Rehearsal (RunPreFlightRehearsalChecks): Checks 5 live gates—(1) OBS :4455 + transition + mic input, (2) live mic peak > 5%, (3) Conferencing window, (4) Host Bridge + paired remotes, (5) Recording disk space (<512 MB FAIL, <2048 MB WARN).`r`n• Portable Settings Bundle (ExportPortableSettingsBundle / ImportPortableSettingsBundle): Export or import non-secret settings as .json (PresenterSyncBundle_v1) or .ini with automatic .ini.bak crash-recovery backup.`r`n• Quick-Nudge Presets (QuickNudgePresets): Customize up to 6 '|' or ',' separated stage nudges (default: '2 min left|Wrap up|Check Mic|Q&A') synced across Host, Windows Remote, Android Remote, and Web Remote.",
        "go live 10s rehearsal preflight bundle export import json ini quick nudge presets")

    Add("feat-watchdogs-cli", "Features", "Safety Watchdogs & CLI", "CoreAudio Fallback, Safety Watchdogs, Auto-Mute Triggers & 64-bit CLI Flags",
        "Control Center > Audio & Conf / OBS & Stream / CLI", "--mute --transition --scene --nudge", "Active Watchdogs",
        "Protects live sessions with CoreAudio OS mic drift monitoring, Forgotten-Record/Low-Disk/No-Signal/Freeze watchdogs, Auto-Mute triggers, and CLI control.",
        "WATCHDOGS, AUTO-MUTE & CLI FLAGS`r`n`r`n• CoreAudio IAudioEndpointVolume Fallback, Real-Time System/OS Mic Mute Guard (translucent glass OS MUTE pill + all-HUDs-closed 1-click Unmute alert) & Multi-Mic Lockstep (SecondaryAudioSources).`r`n• Watchdogs: Forgotten-Record (15s), Stream-Drop auto-backup record (10s), Low-Disk (30s), Dead-Mic No-Signal (35s @ -65 dBFS, OBS+WASAPI), Freeze/Signal-Loss Monitor, and 3s Stop-Record 2nd-tap confirm guard.`r`n• Auto-Mute Triggers: Auto-mute on Windows lock screen, meeting end, or first OBS connect.`r`n• 64-bit WM_COPYDATA CLI Flags: --mute, --unmute, --toggle, --transition, --scene <name>, --brb, --nudge <msg>, --timer <sec|pause|reset>, --status.",
        "watchdogs coreaudio drift forgotten record low disk dead mic no signal freeze auto mute cli wm_copydata", 0, "cc:1")

    Add("feat-diagnostics-privacy", "Features", "Diagnostics & Privacy", "Error Log, Secret Redaction & Universal Screen-Capture Exclusion Toggle",
        "Tray > Behavior & Privacy > Exclude HUDs & Windows / Control Center > HUD & Theme", "Live WDA_EXCLUDEFROMCAPTURE / FLAG_SECURE", "ON by Default (Universal)",
        "50-event rolling breadcrumbs with secret redaction plus a universal live toggle to hide/show ALL HUDs and app windows across Primary, Windows Remote, and Android.",
        "DIAGNOSTICS & UNIVERSAL SCREEN-CAPTURE EXCLUSION`r`n`r`n• Universal Capture Exclusion Toggle (Default ON): Applies Windows WDA_EXCLUDEFROMCAPTURE (and Android FLAG_SECURE) across ALL floating HUDs, settings/Help/About dialogs, Operator Console, popovers, micro-toasts, and alert banners.`r`n• Live ON/OFF Switching: Disabling 'Exclude HUDs & Windows from Screen Capture' immediately makes all open and future HUDs & windows visible to OBS, Zoom, and screen recording with zero restart (re-enabling hides them live again).`r`n• DiagnosticLogger (logs\\PresenterSync_ErrorLog.log): 50-event breadcrumbs, 5-section snapshots, PERF_LAG checks, and 5 MB rotation—automatically scrubbing passwords, tokens, and pairing codes.",
        "diagnostic logger error log breadcrumbs redaction perf lag capture exclusion wda_excludefromcapture flag_secure exclude huds windows universal", 0, "cc:4")

    Add("feat-freeze-filter-hud", "Features", "Audio Routing & OBS Telemetry", "OBS Freeze Filter Control ([FRZ], Snowflake Icon & Alert Interlock)",
        "Tray > HUD Panels & Visibility > Show Freeze Filter HUD (Row 4)", "Hold 0.6s / FreezeFilterHotkey", "OFF on fresh install (Opt-In)",
        "Auto-detects OBS Freeze Filters across active scenes and PiP sources with flush 168px Text / 2-row 80px Snowflake Icon-Only layouts, Long-Press safety, and companion parity.",
        "OBS FREEZE FILTER HUD, SNOWFLAKE ICON & INTERLOCK`r`n`r`n• Flush 168px Text & 80px 2-Row Icon-Only Layouts: Text Mode fits [STD 32] + [FRZ 44] + [Scene 84] = 168px flush (FROZEN / FRZ / NO FRZ); Icon-Only Mode (80px) places [STD 38] + [FRZ Snowflake 38] cleanly above a full-width 80px [Scene] pill.`r`n• Scene & PiP Multi-Source Auto-Detection: Inspects active OBS Program scene and visible PiP sources for freeze_filter or freeze-named filters.`r`n• Guarded Control & Companion Parity: Long-Press (~0.6s amber ring) toggles Freeze Filter safely with mid-hold scene-switch cancel, optional FreezeFilterHotkey, and full Android (Floating / Normal / Podium) & Web Remote parity.`r`n• Alert Interlock: Suppresses Tier 2/3 'Feed Frozen' false alarms while Freeze Filter is intentionally ON while keeping Tier 1 Disconnected and Tier 1.5 Corrupted alerts active.",
        "freeze filter frz frozen snowflake icon interlock smartboard obs row 4 hud companion pip", 0, "cc:4")

    Add("feat-staged-reset-gestures", "Features", "HUD Customization & Visuals", "Staged Preview Scene Reset & Unified All-Pill 4-Gesture Selector",
        "Control Center > HUD & Theme > Configure HUD Gestures & Reset Delay...", "Single / Double / Long / Very Long", "Safe Defaults + Opt-In Staged Reset",
        "Configure all 4 gestures across every HUD pill via a compact Indicator Selector, including Studio-Mode-only Staged Preview Scene Reset.",
        "STAGED SCENE RESET & UNIFIED ALL-PILL GESTURES`r`n`r`n• Unified Indicator Selector: Pick any HUD pill (all 10 pills on Primary; Mute & optional Scene on Windows Remote; Mute, Freeze, Scene & Recording on Android) to map Single Tap, Double Tap, Long Press (0.6s), and Really Long Press (1.4s) independently.`r`n• 0ms Fast Single-Tap: Single-tap executes synchronously with zero delay whenever Double Tap is Off.`r`n• Staged Preview Scene Reset (Opt-In): Assignable to the Scene pill—requires Studio Mode with a different Preview scene, refuses cleanly if Studio Mode is OFF (never touches live Program), and automatically skips any shared camera/capture source currently live on Program.",
        "staged scene reset preview studio mode unified gestures indicator selector all pills", 0, "cc:4")

    Add("feat-vdesk-topmost-alerts", "Features", "Safety Watchdogs & CLI", "Virtual Desktop Visibility, Topmost Pill Recovery & Remote Alert Controls",
        "Tray > Bring HUD to Front / Restart Pill & Remote Connection > Alerts", "Automatic Watchdog + 1-Click Recovery", "Active on All Desktops",
        "Keeps floating HUDs and sync alerts visible across Windows Virtual Desktops, prevents Monitor 2 popup bleed, and provides 1-click topmost HUD recovery.",
        "VIRTUAL DESKTOPS, TOPMOST RECOVERY & REMOTE ALERTS`r`n`r`n• Virtual Desktop Visibility: Floating HUD pills and automated safety banners stay visible when switching Windows Virtual Desktops without flickering.`r`n• Zero Monitor Bleed: All notification banners and toasts clamp strictly inside the presenting monitor's DPI-aware work area.`r`n• Topmost Z-Order Recovery: Non-activating topmost watchdog keeps pills above fullscreen apps, paired with 1-click 'Bring HUD to Front / Restart Pill' (preserves live OBS/Bridge/Relay connections).`r`n• Remote Alert Controls: Windows Remote offers a Master Alert toggle plus per-category toggles (Voice While Muted, Dead-Air Mic, Audio Clipping, Recording Reminders, Feed Health, Version Mismatch, Stage Nudges) and optional Stage Timer banner.",
        "virtual desktop topmost bring hud to front restart pill monitor bleed remote alerts disable", 0, "cc:4")

    Add("feat-preflight-timer-chapters", "Features", "Broadcast Readiness & Stage Operations", "1-Click Pre-Flight Readiness, Synced Stage Timer & Mark Edit Point Chapters",
        "Tray / Operator Console / Control Center / Companion Podium", "MarkChapterHotkey / REC Gesture", "6 Live Gates + Drift-Free Sync",
        "Run a 6-gate Pre-Flight Readiness Check with 1-click fixes, synchronize Stage Countdown Timers across all devices, and drop 1-click Edit Point / OBS chapters.",
        "PRE-FLIGHT READINESS, STAGE TIMER & MARK EDIT POINT`r`n`r`n• 1-Click Pre-Flight Readiness Check: Inspects 6 live gates (OBS WS + Mic Input, Active Scene / Freeze Filter OFF, Mic Signal Level, Conferencing Window, Host Bridge / Connected Remotes, Recording Disk Space) with inline Fix buttons and broadcasts a compact readiness summary to Android & Web companions.`r`n• Synced Stage Countdown Timer: Start 15m/30m/Custom countdowns, +5m, Pause/Resume, or Reset from Operator Console or companions. Syncs drift-free over Host Bridge and E2EE WAN Relay with Normal -> Amber (<=5:00) -> Red Pulse (<=1:00 / +MM:SS OT) visual tiers.`r`n• 1-Click Mark Edit Point & Auto-Chapters: Drop timestamped markers from Operator Console, Tray, MarkChapterHotkey, REC pill gesture, Android Podium, or Web Remote. Writes SessionTimeline CSV and calls OBS CreateRecordChapter when supported; optional Auto-Mark Fault Chapters logs real Dead-Air/Freeze/Drop events while ignoring [TEST] alerts.",
        "preflight readiness check stage countdown timer overtime mark edit point chapter marker obs auto chapter", 0, "cc:2")

    Add("feat-clipping-recguards-sandbox", "Features", "Safety Watchdogs & CLI", "Audio Clipping Alert, Recording Reminders & Test Alert Sandbox",
        "Control Center > Audio & Conf / OBS & Stream / HUD & Theme", "Safe 3s [TEST] Preview", "Auto Cooldown + Zero Mutation",
        "Guards live audio/recording against sustained 0 dBFS clipping and forgotten paused recordings, plus an isolated Test Alert Sandbox for rehearsal.",
        "AUDIO CLIPPING, RECORDING SAFETY REMINDERS & TEST SANDBOX`r`n`r`n• Sustained Audio Clipping Alert: Triggers when mic peak stays >= 0.98 (-0.2 dBFS) for >= 2s while unmuted (30s cooldown, OBS InputVolumeMeters + WASAPI fallback) across Primary, Windows Remote, Android, and Web.`r`n• Recording Safety Reminders: 'Still Paused While Speaking' (default ON, 20s) offers 1-click Resume; opt-in 'Forgot to Record' (default OFF, 60s) fires once per session.`r`n• Test Alerts & Preview HUD Sandbox: Preview any of 9 alert styles (3s [TEST]-prefixed banners, including Primary 'System Mic Muted (OS)') through the real alert pipeline without mutating live OBS state, mute state, or chapters.`r`n• Podium Device Battery & Network Roster: Operator Console Roster displays passive Android battery %, charging bolt, low-battery (<15% unplugged) warning, and active Wi-Fi/Cellular/Ethernet transport.",
        "audio clipping peaking 0 dbfs recording paused reminder forgot to record test alerts sandbox preview battery roster", 0, "cc:1")

    Add("feat-cc-search-json-layer2", "Features", "HUD Customization & Visuals", "Control Center Quick Search, Zero-Secret JSON Export & Layer 2 Zoom HUD",
        "Control Center Top Search Bar / Profiles & Sys / Tray > HUD Panels", "JSON schemaVersion 1", "Zero Secrets Exported",
        "Jump straight to any Control Center setting, export/import non-secret JSON preferences safely across PCs, and toggle Layer 2 Zoom Chat/Recording HUDs seamlessly.",
        "QUICK SEARCH, ZERO-SECRET SETTINGS JSON & LAYER 2 ZOOM HUD`r`n`r`n• Control Center Quick Search Bar: Type any keyword (e.g. 'clipping', 'freeze', 'dpi', 'timer') at the top of Control Center to filter and jump straight to the exact tab and scrolled control.`r`n• Zero-Secret Portable JSON Export / Import: Export clean preferences (schemaVersion: 1, strict allowlist + secret denylist) on Primary or Windows Remote—obsPassword, sessionToken, relay credentials, and kioskPin are never exported and local credentials are always preserved on import.`r`n• Layer 2 Zoom Chat & Recording HUD: Enabling Layer 2 automatically enables Zoom monitoring and renders flush 168px Text or 80px Icon-Only Zoom Chat + Recording pills.",
        "control center search filter jump export import json preferences zero secret layer 2 zoom chat recording hud", 0, "cc:6")

    ; ==========================================================================
    ; 4. KEYBOARD & CLICKER SHORTCUTS
    ; ==========================================================================
    Add("sc-global", "Shortcuts", "Keyboard & Clicker Shortcuts", "Global App Hotkeys (Default Bindings & Conflict Rules)",
        "Settings > Change App Shortcuts / Control Center > Profiles & Sys", "Ctrl+F12 / Alt+F12 / etc.", "Editable live or to 'None'",
        "Reference for all global hotkeys, Suspend behavior, Reset Scene, Freeze Filter, Mark Edit Point, and Dual-Deck Link/Unlink hotkeys.",
        "DEFAULT HOST HOTKEYS:`r`n• Ctrl + F12 : Cycle Pointer Modes (Full PPT + Mute -> Mute Only -> OFF)`r`n• Alt + F12  : Toggle OBS WebSocket Sync ON/OFF`r`n• Ctrl + Alt + F12 : Toggle Conferencing Monitoring ON/OFF`r`n• Ctrl + Shift + F12 : Show / Hide HUD Overlay Stack`r`n• Ctrl + Alt + Shift + F12 : Suspend All Hotkeys`r`n• Alt + Shift + F12 : Exit PresenterSync`r`n• Reset Active OBS Source Hotkey: Optional, unassigned by default (Profiles & Sys)`r`n• Toggle OBS Freeze Filter Hotkey (FreezeFilterHotkey): Optional, unassigned by default`r`n• Mark Edit Point Hotkey (MarkChapterHotkey): Optional, unassigned by default`r`n• Dual-Deck Link / Unlink Hotkey (DualDeckToggleHotkey): Optional, unassigned by default (Dual-Deck Setup)`r`n• Dual-Deck 'B' Blackout: Opt-in; automatically disabled if Pointer Mute Button is set to 'b'`r`n`r`nDEFAULT REMOTE COMPANION HOTKEYS:`r`n• Ctrl + F12 : Toggle Pointer Mute Control ON/OFF`r`n• Alt + Shift + F12 : Exit PresenterSync Remote`r`n• Optional Remote Deck Hotkeys: RemoteNextSlideKey, RemotePrevSlideKey, RemoteTransitionKey, ResetSceneHotkey`r`n`r`n• Clear a hotkey box or enter 'None' to disable that shortcut completely.",
        "shortcuts hotkeys ctrl alt shift f12 suspend exit none disable reset scene freeze filter freezefilterhotkey markchapterhotkey dualdecktogglehotkey blackout", 0, "cc:6")

    Add("sc-clicker", "Shortcuts", "Keyboard & Clicker Shortcuts", "Hardware Clicker Mute Button & Collision Prevention",
        "Settings > Change Pointer Mute Button / Configure Pointer Intercepts", "Default: b", "Supports any AHK key",
        "Explains how PresenterSync prevents key collisions between slide navigation and your clicker mute key.",
        "HARDWARE CLICKER RULES`r`n`r`n• Smart Mutual Exclusion (IsPptKeyNotMute): If you bind your Hardware Mute Button to PgDn, Esc, Tab, or F5, PresenterSync automatically exempts that key from PowerPoint forwarding so one button never triggers both slide change AND mute!`r`n• Safe Typing Guard: Clicker mute and PPT intercepts pause automatically whenever any PresenterSync settings window is active.`r`n• 150ms Hardware Debounce Shield prevents noisy wireless USB receivers from double-toggling mute on one press.",
        "clicker mute key collision escape pgdn debounce safe typing shield")

    Add("sc-fallback", "Shortcuts", "Keyboard & Clicker Shortcuts", "OBS & Conferencing Fallback Shortcuts",
        "Settings > Change OBS Settings / Change Zoom Shortcuts", "OBS ^F9/^F10, Conf !a/^+m/^d", "Customizable",
        "When fallback keyboard hooks fire and how optimistic laptop keyboard detection works.",
        "FALLBACK & PASSTHROUGH SHORTCUTS`r`n`r`n• When OBS WebSocket Sync is OFF (in Mode 1 or Mode 3), pressing your clicker sends OBS Mute Shortcut directly to obs64.exe via ControlSend.`r`n• Pressing your configured OBS or Zoom Mute/Rec/Pause shortcuts directly on the laptop keyboard is also observed passively (`~` passthrough hook) so the HUD updates even when you use OBS/Zoom's own shortcuts!`r`n• In Conferencing Mode (Mode 2 / Mode 3), Mute dispatches Zoom (Alt+A), Teams (Ctrl+Shift+M), or Meet (Ctrl+D).",
        "fallback shortcut obs rec pause zoom teams meet passthrough keyboard")

    ; ==========================================================================
    ; 5. REMOTE COMPANION GUIDES
    ; ==========================================================================
    Add("rem-overview", "Remote", "PresenterSync Remote Companion", "How PresenterSync Remote Works (Grouped Mic & Scene HUD)",
        "Help > Remote Setup / PresenterSync_Remote.exe", "Ctrl+F12 (Toggle Pointer Mute)", "Core Mic ON, Extra HUDs OFF",
        "Standalone portable companion for classroom Smart Boards (OPS modules) or secondary presenter laptops with QR pairing and grouped scene HUD.",
        "PRESENTER SYNC REMOTE COMPANION`r`n`r`n• Built to run portably (just copy PresenterSync_Remote.exe!) on a Smart Board PC or secondary presentation laptop.`r`n• Core LIVE/MUTED Mic HUD is ON by default, with an optional Grouped Scene HUD row and 4-Gesture Mapping.`r`n• Pair in one click via Tray -> Pair via Android Phone (QR)..., Import Pairing QR Image..., or Connection & Pairing Settings...`r`n• Clicking 'Toggle Pointer Mute' (Ctrl+F12) stops the Smart Board clicker from muting the host while keeping live telemetry active!",
        "remote companion smart board ops grouped mic scene pill touch portable qr", 0, "remote_info")

    Add("rem-lan", "Remote", "PresenterSync Remote Companion", "Same Router (LAN) Multi-Candidate Failover & Setup",
        "Settings > Remote Companion Info...  |  Remote > Change OBS Connection...", "Port 4455 (TCP)", "Same Router (LAN)",
        "Connects across 2.4 GHz, 5 GHz, and wired adapters using .local mDNS and multi-IP auto-failover.",
        "SAME ROUTER (LAN) SETUP`r`n`r`n1. On Primary Host PC: Enable OBS WebSocket Server (Tools -> WebSocket Server Settings, Port 4455 + Password) and allow Private Firewall TCP port 4455.`r`n2. Open Tray -> Settings -> Remote Companion Info... -> click 'Copy Universal String to Clipboard' (contains HOSTNAME.local plus every Ethernet & Wi-Fi IP).`r`n3. On Secondary PC / Smart Board: Launch PresenterSync_Remote.exe, keep Mode '1: Same Router (LAN)', paste the Universal String, enter OBS Password, match Target Mic Name ('Mic/Aux'), click Test Connection, then Connect & Start!`r`n4. Failover: Remote cycles through every candidate address cleanly until the active route connects.",
        "remote lan same router universal string mdns local ip failover port 4455 firewall")

    Add("rem-web-relay", "Remote", "Web Remote & AES-256-GCM Relay", "Zero-Install Browser Web Remote (:4456), 3-Tier Float PiP & WAN Relay",
        "http://<host-ip>:4456/  |  Control Center > Remote Companion", "TCP :4456 / Custom Relay URL", "AES-256-GCM",
        "Control PresenterSync from any iOS, iPadOS, macOS, Linux, or Chromebook browser with Studio Podium, 3-Tier Pop-Out Float HUD, or WAN Relay.",
        "ZERO-INSTALL BROWSER WEB REMOTE & AES-256-GCM WAN RELAY`r`n`r`n• Browser Web Remote (Lib\\WebRemoteUI.ahk): Open http://<host-ip>:4456/ on any browser, scan/enter the 6-char Session Code, and control Mic Mute, OBS Transition, Freeze Source Reset, Slides + Authenticated Preview, Scenes, Timer, BRB, Panic, and Stage Nudges.`r`n• 3-Tier Pop-Out Float HUD / PiP: Supports Document Picture-in-Picture, Standalone Popup Window, and LAN Video PiP stream with automatic idle teardown.`r`n• Authenticated AES-256-GCM WAN Relay: Uses Windows bcrypt.dll <-> Android AES/GCM/NoPadding with 96-bit IV, 128-bit auth tag, strict IPv4/replay validation, and optional self-hosted Relay Base URL.",
        "web remote browser ios ipad mac linux chromebook 4456 aes gcm wan relay pip float custom url", 0, "cc:5")

    Add("rem-ergonomics", "Remote", "Remote Ergonomics & Android", "Windows & Android Remote Feature Parity (Podium, Gestures, QR & Alerts)",
        "PresenterSync_Remote.exe  |  PresenterSync_Remote.apk", "Quick Deck / Podium / Widget / BT", "Cross-Platform Parity",
        "Overview of Windows Remote Quick Deck, Android-as-Bridge QR, 4-Gesture Mapping, plus Android Podium Deck, Freeze/Mic No-Signal Banners & Widget.",
        "WINDOWS & ANDROID REMOTE FEATURE PARITY`r`n`r`n• Windows Remote: Single-click Tray Connection & Pairing, Android-as-Bridge QR pairing + Gallery image QR import, Grouped Mic+Scene HUD, Touch Quick Deck, 4-Gesture Mapping, Direct OBS :4455 failover, Reset Scene hotkey, Dual-Channel Stable/Nightly updater, and Sanitized Diagnostics Export.`r`n• Android Remote: High-DPI Smart Board Canvas (0.5x-5.0x), Full-Screen OLED Podium Deck with Freeze Reset & Mic No-Signal banners, Cutout-Safe Fullscreen overlay, 2x1 Home Screen App Widget, silent HapticAlertPlayer, Background BT Media Clicker, and Dual-Channel Updater.",
        "windows remote android quick deck podium widget haptics bt media clicker qr bridge gestures lock auto dim", 0, "cc:5")

    Add("rem-internet", "Remote", "PresenterSync Remote Companion", "Different Networks (Internet Pairing Code) & Mode 2 Bridge",
        "Settings > Remote Network Mode > Different Networks (Internet)", "PS-XXXX-XXXX Code", "Auto-enabled in Mode 2",
        "Connects PresenterSync Remote across separate Wi-Fi networks, hotspots, OR in Mode 2 Conferencing-Only without OBS.",
        "INTERNET PAIRING & MODE 2 CONFERENCING BRIDGE`r`n`r`n• SEPARATE NETWORKS (WAN RELAY):`r`n  If your Primary PC is on campus Ethernet and your Smart Board is on a hotspot or isolated VLAN, choose 'Different Networks (Internet)' on both devices and enter your Primary Host's Pairing Code (e.g. PS-A4K9-2XM7).`r`n`r`n• CONFERENCING-ONLY MODE (WITHOUT OBS):`r`n  When Primary is in Audio Routing Mode 2 (Zoom/Teams/Meet-Only without OBS), PresenterSync automatically starts the Companion Relay Bridge! Entering the Pairing Code on PresenterSync Remote mirrors live Zoom/Teams/Meet mute status AND lets your Smart Board clicker mute/unmute the meeting on the Primary laptop—even with OBS closed!",
        "internet pairing code wan relay hotspot vlan mode 2 conferencing bridge without obs")

    Add("rem-tray", "Remote", "PresenterSync Remote Companion", "Safe Manual Close & Remote Companion Troubleshooting",
        "Tray > Close Remote Companion...  |  OBS Code 4009 / Mic Not Found", "Confirmed Prompt", "Safe isolation",
        "How to safely shut down Remote from the Primary PC and fix authentication or mic name errors.",
        "SAFE REMOTE SHUTDOWN & TROUBLESHOOTING`r`n`r`n• Safe Manual Shutdown: Closing or restarting Primary PresenterSync NEVER closes PresenterSync Remote unexpectedly. To shut down PresenterSync Remote on the secondary PC remotely, use Primary Tray -> 'Close Remote Companion...' and confirm.`r`n• Error 'Auth Failed (Code 4009)': Re-enter your OBS WebSocket password in Remote Tray -> Change OBS Connection...`r`n• Error 'Mic Not Found': Open OBS Audio Mixer on Primary Host and match exact capitalization (e.g., 'Mic/Aux' vs 'USB Mic') inside Change OBS Connection...",
        "close remote companion safe shutdown auth failed 4009 mic not found troubleshooting")

    Add("rem-android", "Remote", "Android Smart Board & Phone Client (APK)", "Android Companion (PresenterSync_Remote.apk)",
        "Settings > Remote Companion Info...  |  Android 12+ Phones & 65`" Smart Boards", "QR / XXX-XXX / Manual", "Zero Google Play Services",
        "Always-on-top 1-tier floating Mic pill with Multi-Gestures, Phone/Smart Board layouts, and Play Protect-clean permissions.",
        "ANDROID SMART BOARD & PHONE COMPANION (dist\\PresenterSync_Remote.apk)`r`n`r`n• Adaptive Layouts (Android 12–15+): Automatically adapts between 65`"+ landscape Smart Boards and portrait mobile phones (Auto / Smart Board / Mobile Phone).`r`n• Floating Bubble Multi-Gestures & Position Lock: Customize Single Tap (default None to prevent accidental touches), Double Tap (Quick Menu), Long Press (600ms Toggle Mute with animated progress arc), and Very Long Press (1400ms, optional split Mute Only / Unmute Only), plus Lock Pill Position.`r`n• 3-Method Instant Pairing: Camera QR Scan, 6-char Session Code (XXX-XXX) over Host Bridge :4456, or WAN Relay (PS-XXXX-XXXX) / Manual OBS (:4455).`r`n• Play Protect-Safe Architecture: No background Accessibility service is declared, keeping sideloaded GitHub APK installs clean. Plug hardware presenter clickers into the Primary Windows PC (which syncs mute state instantaneously to Android) or use Bubble Multi-Gestures on Android.",
        "android apk smart board phone 12 14 qr session code 4456 gestures long press position lock play protect safe non-gms")

    Add("rem-multi", "Remote", "Multi-Remote Host Bridge", "Simultaneous Multi-Remote Sync (Smart Board + Phone + Windows)",
        "Host Bridge Port 4456  |  PresenterSync_Remote.exe -Instance <name>", "Unlimited paired remotes", "Live sync across all clients",
        "Connect multiple Android Smart Boards, presenters' phones, and Windows companions to one Primary Host simultaneously.",
        "SIMULTANEOUS MULTI-REMOTE ARCHITECTURE`r`n`r`n• Mix Any Devices Together: Pair your classroom Smart Board (Android or Windows), presenter's Android phone, and secondary laptop at the same time against one Primary PresenterSync PC Host.`r`n• Shared Real-Time Mute State: Toggling mute from Primary Host, Mode 2 Zoom/Teams/Meet, OBS Studio, or ANY paired remote broadcasts updated LIVE/MUTED status to every connected remote in real time.`r`n• Windows Session Code & Multi-Instance CLI: Inside PresenterSync Remote's OBS Connection UI, enter the Host Bridge Session Code (XXX-XXX) and click 'Pair by Code'. To run 2+ Windows companions on the same machine, launch with '-Instance board' or '-Config C:\\path\\remote2.ini' (or pass '-Uri presentersync://connect?...').`r`n• Live Roster & Safe Shutdown: View all connected devices live inside Primary -> Remote Companion Info..., and cleanly close all connected remotes with 'Close Remote Companion...'.",
        "multi remote simultaneous bridge 4456 multiple android phone smart board windows instance config uri")

    cache := entries
    return cache
}

/**
 * Formats a Knowledge Base entry consistently for detail panes across Primary & Remote Help UIs.
 */
BuildHelpEntryDetailText(entry) {
    if (!IsObject(entry))
        return ""
    return "TITLE: " entry.title "`r`n"
        . "MENU PATH: " entry.menuPath "`r`n"
        . "SHORTCUT: " entry.shortcut "   |   DEFAULT: " entry.defVal "`r`n"
        . "------------------------------------------------`r`n"
        . entry.body
}

GetHelpJumpActionLabel(jumpAction, forRemote := false) {
    act := String(jumpAction)
    if (forRemote && (SubStr(act, 1, 3) = "cc:" || act = "remote_info"))
        return "Open Connection & Pairing ->"
    switch act {
        case "cc:1": return "Open Audio & Conf Settings ->"
        case "cc:2": return "Open OBS & Stream Settings ->"
        case "cc:3": return "Open Pointer Settings ->"
        case "cc:4": return "Open HUD & Theme Settings ->"
        case "cc:5": return "Open Remote Bridge Settings ->"
        case "cc:6": return "Open Profiles & Sys Settings ->"
        case "gestures": return "Configure 4-Gesture Mapping ->"
        case "remote_info": return "Open Remote QR & Bridge ->"
        case "updates": return "Open Dual-Channel Updater ->"
        case "rem:conn": return "Open Connection & Pairing ->"
        case "rem:qr": return "Pair via Android Phone (QR) ->"
        case "rem:gestures": return "Configure 4-Gesture Mapping ->"
        default: return forRemote ? "Open Connection & Pairing ->" : "Open Control Center ->"
    }
}

ExecuteHelpJumpAction(jumpAction, cfg, state := "", forRemote := false) {
    act := String(jumpAction)
    if (!forRemote && SubStr(act, 1, 3) = "cc:" && IsSet(ShowControlCenterWindow)) {
        tabNum := Integer(SubStr(act, 4))
        return ShowControlCenterWindow(cfg, state, tabNum)
    } else if (act = "gestures") {
        if (IsSet(ShowHudGestureSettingsUI))
            return ShowHudGestureSettingsUI(cfg, state, forRemote ? "remote" : "primary")
        if (!forRemote && IsSet(ShowControlCenterWindow))
            return ShowControlCenterWindow(cfg, state, 4)
    } else if (!forRemote && act = "remote_info" && IsSet(ShowRemoteCompanionInfo)) {
        return ShowRemoteCompanionInfo(cfg, state)
    } else if (act = "updates" && IsSet(CheckForUpdates)) {
        binTarget := forRemote ? "PresenterSync_Remote.exe" : ""
        return CheckForUpdates(UIConstants.APP_VERSION, "", false, binTarget, cfg)
    } else if (act = "rem:conn" && IsSet(ShowRemoteConnectionUI)) {
        return ShowRemoteConnectionUI(cfg, state, false)
    } else if (act = "rem:qr" && IsSet(ShowRemoteBridgePairDialog)) {
        return ShowRemoteBridgePairDialog(cfg, state, (*) => (IsSet(ResetAndReconnectRemoteSession) ? ResetAndReconnectRemoteSession(cfg, state) : 0))
    } else if (act = "rem:gestures" && IsSet(ShowHudGestureSettingsUI)) {
        return ShowHudGestureSettingsUI(cfg, state, "remote")
    }
    if (forRemote && IsSet(ShowRemoteConnectionUI))
        return ShowRemoteConnectionUI(cfg, state, false)
    if (IsSet(ShowControlCenterWindow))
        return ShowControlCenterWindow(cfg, state, 1)
    if (IsSet(ShowRemoteConnectionUI))
        return ShowRemoteConnectionUI(cfg, state, false)
    return ""
}

/**
 * Filters and ranks Help Knowledge Base entries by search query and category.
 * Supports multi-word matching (every space-separated token must match).
 */
SearchHelpEntries(query := "", category := "All", forRemote := false) {
    kb := GetHelpKnowledgeBase()
    q := StrLower(Trim(String(query)))
    tokens := []
    if (q != "") {
        for tok in StrSplit(RegExReplace(q, "\s+", " "), " ") {
            if (tok != "")
                tokens.Push(tok)
        }
    }

    matches := []
    for idx, entry in kb {
        isRemoteHud := (SubStr(entry.id, 1, 5) = "rhud-")
        isRemoteAlt := (SubStr(entry.id, 1, 6) = "rfeat-") || (entry.id = "rsc-remote")
            || (entry.id = "rtray-about" || entry.id = "rtray-text" || entry.id = "rtray-clicks"
            || entry.id = "rtray-theme" || entry.id = "rtray-resetapp" || entry.id = "rtray-capture" || entry.id = "rtray-startup" || entry.id = "rtray-updates")
        if (!forRemote && (isRemoteHud || isRemoteAlt))
            continue

        if (forRemote) {
            isPrimaryHud := (SubStr(entry.id, 1, 4) = "hud-")
            isPrimaryAppOverride := (entry.id = "tray-app-vu" || entry.id = "tray-app-rectimer" || entry.id = "tray-app-stream"
                || entry.id = "tray-app-text" || entry.id = "tray-app-clicks" || entry.id = "tray-app-theme" || entry.id = "tray-app-resetapp"
                || entry.id = "tray-app-capture" || entry.id = "tray-app-freeze")
            if (isPrimaryHud || isPrimaryAppOverride)
                continue
            allowRemote := isRemoteHud
                || isRemoteAlt
                || (entry.cat = "Remote")
                || (entry.group = "Remote Companion Tray Menu")
                || (SubStr(entry.id, 1, 9) = "tray-app-")
            if (!allowRemote)
                continue
        }

        if (category != "" && category != "All" && StrLower(entry.cat) != StrLower(category))
            continue

        score := 1000 - idx
        if (tokens.Length > 0) {
            allMatch := true
            titleLow := StrLower(entry.title)
            pathLow := StrLower(entry.menuPath)
            kwLow := StrLower(entry.keywords)
            score := 0
            if (InStr(titleLow, q) || InStr(pathLow, q))
                score += 120
            for tok in tokens {
                if (!InStr(entry.searchBlob, tok)) {
                    allMatch := false
                    break
                }
                if (InStr(titleLow, tok) || InStr(pathLow, tok))
                    score += 35
                else if (InStr(kwLow, tok))
                    score += 20
                else
                    score += 10
            }
            if (!allMatch)
                continue
        }

        matches.Push({ score: score, entry: entry })
    }

    ; Simple insertion sort descending by score when a search query is active
    if (tokens.Length > 0 && matches.Length > 1) {
        i := 2
        while (i <= matches.Length) {
            cur := matches[i]
            j := i - 1
            while (j >= 1 && matches[j].score < cur.score) {
                matches[j + 1] := matches[j]
                j -= 1
            }
            matches[j + 1] := cur
            i += 1
        }
    }

    out := []
    for m in matches
        out.Push(m.entry)
    return out
}

; ==============================================================================
; GDI+ ANNOTATED VISUAL HUD DIAGRAM RENDERER & HIT TESTER
; ==============================================================================

_GdipDrawLine(pGraphics, x1, y1, x2, y2, argbColor, width := 1.6, dash := false) {
    pPen := 0
    DllCall("gdiplus\GdipCreatePen1", "UInt", argbColor, "Float", Float(width), "Int", 2, "Ptr*", &pPen)
    if (!pPen)
        return
    if (dash)
        DllCall("gdiplus\GdipSetPenDashStyle", "Ptr", pPen, "Int", 1)
    DllCall("gdiplus\GdipDrawLine", "Ptr", pGraphics, "Ptr", pPen, "Float", Float(x1), "Float", Float(y1), "Float", Float(x2), "Float", Float(y2))
    DllCall("gdiplus\GdipDeletePen", "Ptr", pPen)
}

_GdipDrawArrow(pGraphics, x1, y1, x2, y2, argbColor, width := 1.7) {
    dx := Float(x2 - x1)
    dy := Float(y2 - y1)
    len := Sqrt(dx * dx + dy * dy)
    if (len < 1.0)
        return
    ux := dx / len
    uy := dy / len
    headLen := 7.0
    headW := 3.6
    lineEndX := x2 - ux * (headLen - 1.5)
    lineEndY := y2 - uy * (headLen - 1.5)
    _GdipDrawLine(pGraphics, x1, y1, lineEndX, lineEndY, argbColor, width)

    ; Anchor dot at callout edge
    pBrush := 0
    DllCall("gdiplus\GdipCreateSolidFill", "UInt", argbColor, "Ptr*", &pBrush)
    if (pBrush) {
        DllCall("gdiplus\GdipFillEllipse", "Ptr", pGraphics, "Ptr", pBrush, "Float", Float(x1) - 2.6, "Float", Float(y1) - 2.6, "Float", 5.2, "Float", 5.2)

        pts := Buffer(24, 0) ; 3 PointF (x, y)
        px := -uy
        py := ux
        baseX := x2 - ux * headLen
        baseY := y2 - uy * headLen
        NumPut("Float", Float(x2), "Float", Float(y2), pts, 0)
        NumPut("Float", Float(baseX + px * headW), "Float", Float(baseY + py * headW), pts, 8)
        NumPut("Float", Float(baseX - px * headW), "Float", Float(baseY - py * headW), pts, 16)
        DllCall("gdiplus\GdipFillPolygon", "Ptr", pGraphics, "Ptr", pBrush, "Ptr", pts, "Int", 3, "Int", 0)
        DllCall("gdiplus\GdipDeleteBrush", "Ptr", pBrush)
    }
}

_GdipDrawRoundedBox(pGraphics, x, y, w, h, radius, fillArgb, strokeArgb := 0, strokeW := 1.2, dash := false) {
    pPath := Gdip.CreateRoundedRectPath(x, y, w, h, radius)
    if (!pPath)
        return
    if ((fillArgb >>> 24) > 0) {
        pBrush := 0
        DllCall("gdiplus\GdipCreateSolidFill", "UInt", fillArgb, "Ptr*", &pBrush)
        if (pBrush) {
            DllCall("gdiplus\GdipFillPath", "Ptr", pGraphics, "Ptr", pBrush, "Ptr", pPath)
            DllCall("gdiplus\GdipDeleteBrush", "Ptr", pBrush)
        }
    }
    if ((strokeArgb >>> 24) > 0 && strokeW > 0) {
        pPen := 0
        DllCall("gdiplus\GdipCreatePen1", "UInt", strokeArgb, "Float", Float(strokeW), "Int", 2, "Ptr*", &pPen)
        if (pPen) {
            if (dash)
                DllCall("gdiplus\GdipSetPenDashStyle", "Ptr", pPen, "Int", 1)
            DllCall("gdiplus\GdipDrawPath", "Ptr", pGraphics, "Ptr", pPen, "Ptr", pPath)
            DllCall("gdiplus\GdipDeletePen", "Ptr", pPen)
        }
    }
    DllCall("gdiplus\GdipDeletePath", "Ptr", pPath)
}

_GdipDrawMiniPill(pGraphics, x, y, w, h, bgHex, borderHex, iconFont, glyph, iconHex, labelStr, labelSize, isDark, vuRatio := 0.0, selected := false, accentArgb := 0) {
    radius := Min(6.5, h / 2.0)
    bgArgb := Gdip.HexToArgb(bgHex, 245)
    brdArgb := Gdip.HexToArgb(borderHex, 255)
    pPath := Gdip.CreateRoundedRectPath(x, y, w, h, radius)
    if (pPath) {
        pBrush := 0
        DllCall("gdiplus\GdipCreateSolidFill", "UInt", bgArgb, "Ptr*", &pBrush)
        if (pBrush) {
            DllCall("gdiplus\GdipFillPath", "Ptr", pGraphics, "Ptr", pBrush, "Ptr", pPath)
            DllCall("gdiplus\GdipDeleteBrush", "Ptr", pBrush)
        }
        if (vuRatio > 0.0) {
            DllCall("gdiplus\GdipSetClipPath", "Ptr", pGraphics, "Ptr", pPath, "Int", 0)
            pVu := 0
            DllCall("gdiplus\GdipCreateSolidFill", "UInt", 0xEBFFFFFF, "Ptr*", &pVu)
            if (pVu) {
                barH := 4.5
                DllCall("gdiplus\GdipFillRectangle", "Ptr", pGraphics, "Ptr", pVu, "Float", Float(x + 1), "Float", Float(y + h - barH - 0.5), "Float", Float(w - 2) * Min(1.0, vuRatio), "Float", Float(barH))
                DllCall("gdiplus\GdipDeleteBrush", "Ptr", pVu)
            }
            DllCall("gdiplus\GdipResetClip", "Ptr", pGraphics)
        }
        pPen := 0
        DllCall("gdiplus\GdipCreatePen1", "UInt", brdArgb, "Float", 1.3, "Int", 2, "Ptr*", &pPen)
        if (pPen) {
            DllCall("gdiplus\GdipDrawPath", "Ptr", pGraphics, "Ptr", pPen, "Ptr", pPath)
            DllCall("gdiplus\GdipDeletePen", "Ptr", pPen)
        }
        DllCall("gdiplus\GdipDeletePath", "Ptr", pPath)
    }
    if (selected && accentArgb)
        _GdipDrawRoundedBox(pGraphics, x - 2.5, y - 2.5, w + 5.0, h + 5.0, radius + 2.0, 0x00000000, accentArgb, 2.2)

    icArgb := Gdip.HexToArgb(iconHex, 255)
    if (glyph != "" && labelStr != "") {
        icW := Min(24, Round(h * 0.62))
        icX := x + 7
        txtX := icX + icW + 3
        txtW := Max(8, (x + w) - txtX - 6)
        Gdip.DrawText(pGraphics, glyph, iconFont, Max(8.5, Round(h * 0.36)), 0, icArgb, icX, y, icW, h, 1, 1)
        Gdip.DrawText(pGraphics, labelStr, "Segoe UI", labelSize, 1, icArgb, txtX, y, txtW, h, 0, 1, 0, true)
    } else if (labelStr != "") {
        Gdip.DrawText(pGraphics, labelStr, "Segoe UI", labelSize, 1, icArgb, x + 6, y, Max(8, w - 12), h, 1, 1, 0, true)
    } else if (glyph != "") {
        Gdip.DrawText(pGraphics, glyph, iconFont, Max(10, Round(h * 0.42)), 0, icArgb, x, y, w, h, 1, 1)
    }
}

_GdipDrawCalloutCard(pGraphics, card, numIdx, selected, isDark, accentArgb) {
    cardBg := selected
        ? (isDark ? 0xFF223648 : 0xFFE6F2FC)
        : (isDark ? 0xFF25262B : 0xFFFFFFFF)
    cardBrd := selected
        ? accentArgb
        : (isDark ? 0xFF3E4049 : 0xFFD2D6DF)
    txtArgb := isDark ? 0xFFF3F4F6 : 0xFF18191E
    subArgb := isDark ? 0xFFB5BAC6 : 0xFF555B68

    _GdipDrawRoundedBox(pGraphics, card.x, card.y, card.w, card.h, 6.0, cardBg, cardBrd, selected ? 1.8 : 1.1)

    badgeBg := selected ? accentArgb : (isDark ? 0xFF373A44 : 0xFFE3E7F0)
    badgeTxt := selected ? (isDark ? 0xFF111827 : 0xFFFFFFFF) : txtArgb
    _GdipDrawRoundedBox(pGraphics, card.x + 6, card.y + 6, 20, 18, 4.5, badgeBg)
    Gdip.DrawText(pGraphics, String(numIdx), "Segoe UI", 8.5, 1, badgeTxt, card.x + 6, card.y + 6, 20, 18, 1, 1)

    Gdip.DrawText(pGraphics, card.title, "Segoe UI", 8.8, 1, txtArgb, card.x + 30, card.y + 4, card.w - 36, 16, 0, 1, 0, true)
    Gdip.DrawText(pGraphics, card.sub, "Segoe UI", 7.8, 0, subArgb, card.x + 30, card.y + 20, card.w - 36, 15, 0, 1, 0, true)
}

/**
 * Returns deterministic DIP coordinates & hit regions for the Primary HUD Diagram (776 x 240)
 * so both rendering and Picture click hit-testing use identical geometry.
 */
GetPrimaryHudDiagramSpec(W := 776, H := 240) {
    ; Center 4-tier HUD mockup: x=254..522 (width 268, pills inside 280..496 width 216)
    pills := [
        { id: 1, x: 280, y: 12,  w: 118, h: 30, arrowFrom: "L" }, ; STREAM LIVE
        { id: 2, x: 404, y: 12,  w: 92,  h: 30, arrowFrom: "R" }, ; VCAM
        { id: 3, x: 280, y: 48,  w: 88,  h: 32, arrowFrom: "L" }, ; STUDIO
        { id: 4, x: 374, y: 48,  w: 122, h: 32, arrowFrom: "R" }, ; SCENE
        { id: 5, x: 280, y: 86,  w: 120, h: 36, arrowFrom: "L" }, ; REC 04:18
        { id: 6, x: 406, y: 86,  w: 90,  h: 36, arrowFrom: "R" }, ; 2 NEW CHAT
        { id: 7, x: 280, y: 128, w: 216, h: 42, arrowFrom: "L" }, ; LIVE + Mic
        { id: 8, x: 280, y: 162, w: 216, h: 12, arrowFrom: "R" }  ; VU Bar / Bottom Gestures
    ]

    cards := [
        { id: 1, x: 10,  y: 8,   w: 222, h: 39, title: "STREAM Status Pill", sub: "Click: stats  •  Orange: drops",   ax: 232, ay: 27,  tx: 279, ty: 27 },
        { id: 2, x: 544, y: 8,   w: 222, h: 39, title: "VCAM Toggle Pill",   sub: "Click: OBS Virtual Cam ON/OFF",  ax: 544, ay: 27,  tx: 497, ty: 27 },
        { id: 3, x: 10,  y: 54,  w: 222, h: 39, title: "STUDIO Mode Badge",  sub: "Click: Preview/Program view",    ax: 232, ay: 73,  tx: 279, ty: 64 },
        { id: 4, x: 544, y: 54,  w: 222, h: 39, title: "Active Scene Pill",  sub: "Click: Scene menu  •  Marquee",  ax: 544, ay: 73,  tx: 497, ty: 64 },
        { id: 5, x: 10,  y: 100, w: 222, h: 39, title: "REC + Live Timer",   sub: "Click: Rec  •  Red/Amber MM:SS", ax: 232, ay: 119, tx: 279, ty: 104 },
        { id: 6, x: 544, y: 100, w: 222, h: 39, title: "Unread CHAT Badge",  sub: "Click: Clear & focus meeting",   ax: 544, ay: 119, tx: 497, ty: 104 },
        { id: 7, x: 10,  y: 146, w: 222, h: 39, title: "LIVE / MUTED Mic",   sub: "Click: Mute  •  Red pulses",     ax: 232, ay: 165, tx: 279, ty: 146 },
        { id: 8, x: 544, y: 146, w: 222, h: 39, title: "Voice Bar & Gestures", sub: "Bottom VU • Drag • Alt=Grab",  ax: 544, ay: 168, tx: 497, ty: 167 }
    ]

    return { W: W, H: H, frame: { x: 254, y: 4, w: 268, h: 186 }, pills: pills, cards: cards }
}

/**
 * Hit-tests a DIP click coordinate (relX, relY) inside the Primary HUD Visual Diagram.
 * Returns callout ID 1..8, or 0 if background clicked.
 */
HitTestPrimaryHudDiagram(relX, relY) {
    spec := GetPrimaryHudDiagramSpec()
    for card in spec.cards {
        if (relX >= card.x && relX <= card.x + card.w && relY >= card.y && relY <= card.y + card.h)
            return card.id
    }
    ; Check pill 8 (VU bottom bar) before pill 7 so clicking the white bar selects #8 accurately
    p8 := spec.pills[8]
    if (relX >= p8.x && relX <= p8.x + p8.w && relY >= p8.y && relY <= p8.y + p8.h)
        return 8
    for pill in spec.pills {
        if (relX >= pill.x && relX <= pill.x + pill.w && relY >= pill.y && relY <= pill.y + pill.h)
            return pill.id
    }
    return 0
}

/**
 * Renders the Primary 4-Tier Live Annotated HUD Diagram using GDI+ into an HBITMAP.
 * Automatically honors active Light/Dark Theme AND active HUD Color Preset!
 */
BuildPrimaryHudDiagramBitmap(cfg, selectedIdx := 1, targetW := 776, targetH := 240) {
    Gdip.Startup()
    dpiScale := A_ScreenDPI / 96.0
    pixW := Max(1, Round(targetW * dpiScale))
    pixH := Max(1, Round(targetH * dpiScale))

    pBitmap := 0
    DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", pixW, "Int", pixH, "Int", 0, "Int", 0x26200A, "Ptr", 0, "Ptr*", &pBitmap)
    if (!pBitmap)
        return 0

    pGraphics := 0
    DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", pBitmap, "Ptr*", &pGraphics)
    if (!pGraphics) {
        DllCall("gdiplus\GdipDisposeImage", "Ptr", pBitmap)
        return 0
    }

    DllCall("gdiplus\GdipSetSmoothingMode", "Ptr", pGraphics, "Int", 4)
    DllCall("gdiplus\GdipSetTextRenderingHint", "Ptr", pGraphics, "Int", 4)
    if (Abs(dpiScale - 1.0) > 0.001)
        DllCall("gdiplus\GdipScaleWorldTransform", "Ptr", pGraphics, "Float", Float(dpiScale), "Float", Float(dpiScale), "Int", 0)

    isDark := Theme.IsDarkMode()
    outerBg := isDark ? UIConstants.DARK_SURFACE_BGR : UIConstants.LIGHT_SURFACE_BGR
    canvasBgArgb := isDark ? 0xFF1B1C20 : 0xFFF7F8FA
    canvasBrdArgb := isDark ? 0xFF353740 : 0xFFD5D8E0
    frameBgArgb := isDark ? 0xFF141519 : 0xFFE9ECF2
    frameBrdArgb := isDark ? 0xFF4B4F5C : 0xFFB0B7C5
    accentArgb := isDark ? 0xFF60CDFF : 0xFF0067C0
    lineMutedArgb := isDark ? 0xFF7D8596 : 0xFF687082
    subMutedArgb := isDark ? 0xFFB2B8C4 : 0xFF525866
    iconFont := (Integer(StrSplit(A_OSVersion, ".")[3]) >= 22000) ? "Segoe Fluent Icons" : "Segoe MDL2 Assets"

    palName := (IsObject(cfg) && cfg.HasOwnProp("HudColorPreset")) ? cfg.HudColorPreset : "Standard"
    cLive := (IsObject(cfg) && cfg.HasOwnProp("CustomLiveHex")) ? cfg.CustomLiveHex : "107C10"
    cMuted := (IsObject(cfg) && cfg.HasOwnProp("CustomMutedHex")) ? cfg.CustomMutedHex : "C42B1C"
    pal := UIConstants.GetColorPalette(palName, cLive, cMuted)
    mono := IsObject(cfg) && cfg.HasOwnProp("MonoIcon") ? cfg.MonoIcon : false

    spec := GetPrimaryHudDiagramSpec(targetW, targetH)
    DllCall("gdiplus\GdipGraphicsClear", "Ptr", pGraphics, "UInt", isDark ? 0xFF2C2C2C : 0xFFFFFFFF)
    _GdipDrawRoundedBox(pGraphics, 0.5, 0.5, targetW - 1.0, targetH - 1.0, 8.0, canvasBgArgb, canvasBrdArgb, 1.1)

    ; Center desktop preview backdrop for the 4-tier HUD stack
    _GdipDrawRoundedBox(pGraphics, spec.frame.x, spec.frame.y, spec.frame.w, spec.frame.h, 8.0, frameBgArgb, frameBrdArgb, 1.1, true)
    Gdip.DrawText(pGraphics, "Live 4-Tier Overlay (" palName " Palette)", "Segoe UI", 7.6, 0, subMutedArgb, spec.frame.x + 6, spec.frame.y + spec.frame.h - 16, spec.frame.w - 12, 14, 1, 1)

    ; Draw leader arrows first so pills and cards sit crisply on top
    for cardItem in spec.cards {
        isSel := (cardItem.id == selectedIdx)
        _GdipDrawArrow(pGraphics, cardItem.ax, cardItem.ay, cardItem.tx, cardItem.ty, isSel ? accentArgb : lineMutedArgb, isSel ? 2.2 : 1.5)
    }

    ; Render Row 4 -> Row 1 live HUD pills inside the center frame
    p := spec.pills[1]
    _GdipDrawMiniPill(pGraphics, p.x, p.y, p.w, p.h, pal.streamLive, pal.streamLive, iconFont, Chr(0xE93E), mono ? pal.streamIconLive : "FFFFFF", "LIVE", 8.5, isDark, 0.0, selectedIdx == 1, accentArgb)
    p := spec.pills[2]
    _GdipDrawMiniPill(pGraphics, p.x, p.y, p.w, p.h, pal.vcamOn, pal.vcamOn, iconFont, Chr(0xE714), mono ? pal.vcamIconOn : "FFFFFF", "VCAM", 8.5, isDark, 0.0, selectedIdx == 2, accentArgb)
    p := spec.pills[3]
    _GdipDrawMiniPill(pGraphics, p.x, p.y, p.w, p.h, pal.studioOn, pal.studioOn, iconFont, Chr(0xE7F4), mono ? pal.studioIconOn : "FFFFFF", "STUDIO", 8.0, isDark, 0.0, selectedIdx == 3, accentArgb)
    p := spec.pills[4]
    _GdipDrawMiniPill(pGraphics, p.x, p.y, p.w, p.h, pal.scene, pal.scene, iconFont, "", mono ? pal.sceneText : "FFFFFF", "Main Cam", 8.5, isDark, 0.0, selectedIdx == 4, accentArgb)
    p := spec.pills[5]
    _GdipDrawMiniPill(pGraphics, p.x, p.y, p.w, p.h, pal.recActive, pal.recActive, iconFont, Chr(0xE7C8), mono ? pal.recIconActive : "FFFFFF", "REC 04:18", 8.5, isDark, 0.0, selectedIdx == 5, accentArgb)
    p := spec.pills[6]
    _GdipDrawMiniPill(pGraphics, p.x, p.y, p.w, p.h, pal.chatAlert, pal.chatAlert, iconFont, Chr(0xE8BD), mono ? pal.chatIconAlert : "FFFFFF", "2 NEW", 8.5, isDark, 0.0, selectedIdx == 6, accentArgb)
    p := spec.pills[7]
    _GdipDrawMiniPill(pGraphics, p.x, p.y, p.w, p.h, pal.live, pal.live, iconFont, Chr(0xE720), mono ? pal.iconLive : "FFFFFF", "LIVE", 11.5, isDark, 0.68, selectedIdx == 7, accentArgb)

    if (selectedIdx == 8) {
        pVu := spec.pills[8]
        _GdipDrawRoundedBox(pGraphics, pVu.x - 2.0, pVu.y - 1.0, pVu.w + 4.0, pVu.h, 3.0, 0x00000000, accentArgb, 2.0)
    }

    ; Left & Right annotated callout cards
    for cardItem in spec.cards
        _GdipDrawCalloutCard(pGraphics, cardItem, cardItem.id, cardItem.id == selectedIdx, isDark, accentArgb)

    ; Bottom alternate-state legend strip (y=198..234, inside height 240)
    _GdipDrawLine(pGraphics, 12, 194, targetW - 12, 194, canvasBrdArgb, 1.0)
    Gdip.DrawText(pGraphics, "Other States:", "Segoe UI", 8.0, 1, subMutedArgb, 12, 200, 86, 28, 0, 1)

    _GdipDrawMiniPill(pGraphics, 100, 201, 78, 26, pal.muted, pal.muted, iconFont, Chr(0xF781), mono ? pal.iconMuted : "FFFFFF", "MUTED", 8.0, isDark)
    Gdip.DrawText(pGraphics, "Red pulses", "Segoe UI", 7.8, 0, subMutedArgb, 182, 200, 74, 28, 0, 1)

    _GdipDrawMiniPill(pGraphics, 260, 201, 82, 26, pal.recPaused, pal.recPaused, iconFont, Chr(0xE769), mono ? pal.recIconPaused : "FFFFFF", "PAUSED", 8.0, isDark)
    Gdip.DrawText(pGraphics, "Rec paused", "Segoe UI", 7.8, 0, subMutedArgb, 346, 200, 76, 28, 0, 1)

    _GdipDrawMiniPill(pGraphics, 426, 201, 74, 26, pal.streamWarn, pal.streamWarn, iconFont, Chr(0xE7BA), mono ? pal.streamIconWarn : "FFFFFF", "WARN", 8.0, isDark)
    Gdip.DrawText(pGraphics, "Drop/Reconn", "Segoe UI", 7.8, 0, subMutedArgb, 504, 200, 84, 28, 0, 1)

    _GdipDrawMiniPill(pGraphics, 592, 201, 84, 26, pal.recOff, pal.recOff, iconFont, Chr(0xE71A), mono ? pal.recIconOff : "D1D5DB", "NOT REC", 8.0, isDark)
    Gdip.DrawText(pGraphics, "Idle/Standby", "Segoe UI", 7.8, 0, subMutedArgb, 680, 200, 86, 28, 0, 1)

    hBmp := 0
    DllCall("gdiplus\GdipCreateHBITMAPFromBitmap", "Ptr", pBitmap, "Ptr*", &hBmp, "UInt", 0xFF000000 | ((outerBg & 0xFF) << 16) | (outerBg & 0xFF00) | ((outerBg >> 16) & 0xFF))
    DllCall("gdiplus\GdipDeleteGraphics", "Ptr", pGraphics)
    DllCall("gdiplus\GdipDisposeImage", "Ptr", pBitmap)
    return hBmp
}

/**
 * Returns layout & hit regions for the Remote 1-Tier Mic HUD Diagram (680 x 194).
 */
GetRemoteHudDiagramSpec(W := 680, H := 194) {
    pills := [
        { id: 1, x: 252, y: 18,  w: 176, h: 42 }, ; LIVE green pill
        { id: 2, x: 252, y: 74,  w: 176, h: 42 }, ; MUTED red pulsing pill
        { id: 3, x: 252, y: 130, w: 176, h: 38 }  ; Dimmed searching/disconnected pill
    ]
    cards := [
        { id: 1, x: 10,  y: 16,  w: 204, h: 44, title: "Live / Muted State",  sub: "Green LIVE • Red pulses",        ax: 214, ay: 38,  tx: 251, ty: 38 },
        { id: 2, x: 466, y: 16,  w: 204, h: 44, title: "Click & Cough Hold",  sub: "Tap: Mute • Hold 350ms: Cough",  ax: 466, ay: 38,  tx: 429, ty: 38 },
        { id: 3, x: 10,  y: 124, w: 204, h: 44, title: "Drag, Snap & Scale",  sub: "Touch drag • 0.25x to 5.0x",     ax: 214, ay: 146, tx: 251, ty: 146 },
        { id: 4, x: 466, y: 124, w: 204, h: 44, title: "Menu, Dodge & Alt",   sub: "Right-click menu • Hold Alt",    ax: 466, ay: 146, tx: 429, ty: 146 }
    ]
    return { W: W, H: H, frame: { x: 236, y: 8, w: 208, h: 178 }, pills: pills, cards: cards }
}

HitTestRemoteHudDiagram(relX, relY) {
    spec := GetRemoteHudDiagramSpec()
    for card in spec.cards {
        if (relX >= card.x && relX <= card.x + card.w && relY >= card.y && relY <= card.y + card.h)
            return card.id
    }
    for pill in spec.pills {
        if (relX >= pill.x && relX <= pill.x + pill.w && relY >= pill.y && relY <= pill.y + pill.h)
            return Min(pill.id, 4)
    }
    return 0
}

/**
 * Renders the Remote Companion 1-Tier Mic HUD Diagram using GDI+ into an HBITMAP.
 */
BuildRemoteHudDiagramBitmap(cfg, selectedIdx := 1, targetW := 680, targetH := 194) {
    Gdip.Startup()
    dpiScale := A_ScreenDPI / 96.0
    pixW := Max(1, Round(targetW * dpiScale))
    pixH := Max(1, Round(targetH * dpiScale))

    pBitmap := 0
    DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", pixW, "Int", pixH, "Int", 0, "Int", 0x26200A, "Ptr", 0, "Ptr*", &pBitmap)
    if (!pBitmap)
        return 0

    pGraphics := 0
    DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", pBitmap, "Ptr*", &pGraphics)
    if (!pGraphics) {
        DllCall("gdiplus\GdipDisposeImage", "Ptr", pBitmap)
        return 0
    }

    DllCall("gdiplus\GdipSetSmoothingMode", "Ptr", pGraphics, "Int", 4)
    DllCall("gdiplus\GdipSetTextRenderingHint", "Ptr", pGraphics, "Int", 4)
    if (Abs(dpiScale - 1.0) > 0.001)
        DllCall("gdiplus\GdipScaleWorldTransform", "Ptr", pGraphics, "Float", Float(dpiScale), "Float", Float(dpiScale), "Int", 0)

    isDark := Theme.IsDarkMode()
    outerBg := isDark ? UIConstants.DARK_SURFACE_BGR : UIConstants.LIGHT_SURFACE_BGR
    canvasBgArgb := isDark ? 0xFF1B1C20 : 0xFFF7F8FA
    canvasBrdArgb := isDark ? 0xFF353740 : 0xFFD5D8E0
    frameBgArgb := isDark ? 0xFF141519 : 0xFFE9ECF2
    frameBrdArgb := isDark ? 0xFF4B4F5C : 0xFFB0B7C5
    accentArgb := isDark ? 0xFF60CDFF : 0xFF0067C0
    lineMutedArgb := isDark ? 0xFF7D8596 : 0xFF687082
    subMutedArgb := isDark ? 0xFFB2B8C4 : 0xFF525866
    iconFont := (Integer(StrSplit(A_OSVersion, ".")[3]) >= 22000) ? "Segoe Fluent Icons" : "Segoe MDL2 Assets"

    cLive := (IsObject(cfg) && cfg.HasOwnProp("CustomLiveHex")) ? cfg.CustomLiveHex : "107C10"
    cMuted := (IsObject(cfg) && cfg.HasOwnProp("CustomMutedHex")) ? cfg.CustomMutedHex : "C42B1C"
    pal := UIConstants.GetColorPalette((IsObject(cfg) && cfg.HasOwnProp("HudColorPreset")) ? cfg.HudColorPreset : "Standard", cLive, cMuted)
    mono := IsObject(cfg) && cfg.HasOwnProp("MonoIcon") ? cfg.MonoIcon : false
    spec := GetRemoteHudDiagramSpec(targetW, targetH)

    DllCall("gdiplus\GdipGraphicsClear", "Ptr", pGraphics, "UInt", isDark ? 0xFF2C2C2C : 0xFFFFFFFF)
    _GdipDrawRoundedBox(pGraphics, 0.5, 0.5, targetW - 1.0, targetH - 1.0, 8.0, canvasBgArgb, canvasBrdArgb, 1.1)
    _GdipDrawRoundedBox(pGraphics, spec.frame.x, spec.frame.y, spec.frame.w, spec.frame.h, 8.0, frameBgArgb, frameBrdArgb, 1.1, true)
    Gdip.DrawText(pGraphics, "Grouped Mic & Scene Remote HUD", "Segoe UI", 7.6, 0, subMutedArgb, spec.frame.x + 6, spec.frame.y + spec.frame.h - 15, spec.frame.w - 12, 13, 1, 1)

    for cardItem in spec.cards {
        isSel := (cardItem.id == selectedIdx)
        _GdipDrawArrow(pGraphics, cardItem.ax, cardItem.ay, cardItem.tx, cardItem.ty, isSel ? accentArgb : lineMutedArgb, isSel ? 2.2 : 1.5)
    }

    p := spec.pills[1]
    _GdipDrawMiniPill(pGraphics, p.x, p.y, p.w, p.h, pal.live, pal.live, iconFont, Chr(0xE720), mono ? pal.iconLive : "FFFFFF", "LIVE", 11.0, isDark, 0.0, selectedIdx == 1 || selectedIdx == 2, accentArgb)
    p := spec.pills[2]
    _GdipDrawMiniPill(pGraphics, p.x, p.y, p.w, p.h, pal.muted, pal.muted, iconFont, Chr(0xF781), mono ? pal.iconMuted : "FFFFFF", "MUTED (Pulse)", 10.0, isDark, 0.0, selectedIdx == 1, accentArgb)
    p := spec.pills[3]
    _GdipDrawMiniPill(pGraphics, p.x, p.y, p.w, p.h, pal.recOff, pal.recOff, iconFont, Chr(0xF781), "E5E7EB", "Slate (Offline)", 8.5, isDark, 0.0, selectedIdx == 3 || selectedIdx == 4, accentArgb)

    for cardItem in spec.cards
        _GdipDrawCalloutCard(pGraphics, cardItem, cardItem.id, cardItem.id == selectedIdx, isDark, accentArgb)

    hBmp := 0
    DllCall("gdiplus\GdipCreateHBITMAPFromBitmap", "Ptr", pBitmap, "Ptr*", &hBmp, "UInt", 0xFF000000 | ((outerBg & 0xFF) << 16) | (outerBg & 0xFF00) | ((outerBg >> 16) & 0xFF))
    DllCall("gdiplus\GdipDeleteGraphics", "Ptr", pGraphics)
    DllCall("gdiplus\GdipDisposeImage", "Ptr", pBitmap)
    return hBmp
}

/**
 * Safely assigns a newly created HBITMAP to a GUI Picture control and frees
 * any unconsumed HBITMAP on error/invalid control. (AHK v2 clones & frees on set.)
 */
ApplyDiagramBitmap(picCtrl, hBmp) {
    if (!hBmp)
        return
    if (!IsObject(picCtrl)) {
        DllCall("DeleteObject", "Ptr", hBmp)
        return
    }
    try {
        picCtrl.Value := "HBITMAP:" hBmp
    } catch {
        DllCall("DeleteObject", "Ptr", hBmp)
    }
}

/**
 * Populates a ListBox with formatted titles from Help entries.
 */
PopulateHelpListBox(lbCtrl, entries, showCategoryTag := true) {
    if (!IsObject(lbCtrl))
        return
    hwnd := lbCtrl.Hwnd
    ; Batch child-only ListBox updates (safe on child HWND; never called on top-level window)
    if (hwnd)
        try SendMessage(0x000B, 0, 0, hwnd) ; WM_SETREDRAW(FALSE)
    try {
        lbCtrl.Delete()
        items := []
        for entry in entries
            items.Push(showCategoryTag ? ("[" entry.cat "] " entry.title) : entry.title)
        if (items.Length > 0) {
            lbCtrl.Add(items)
            lbCtrl.Choose(1)
        }
    } finally {
        if (hwnd) {
            try SendMessage(0x000B, 1, 0, hwnd) ; WM_SETREDRAW(TRUE)
            try DllCall("InvalidateRect", "Ptr", hwnd, "Ptr", 0, "Int", 0)
        }
    }
}
