# PresenterSync — Smart Streaming, Conferencing & Classroom Presenter Suite

**PresenterSync** is a cross-platform presenter control suite bridging **OBS Studio**, **Zoom / Microsoft Teams / Google Meet**, **Microsoft PowerPoint**, **65"+ Android Smart Boards**, **Android Phones**, and **Zero-Install Browser Web Remotes** (iOS, iPadOS, macOS, Linux, Chromebook). Manage mic mute/unmute, switch or transition OBS scenes cleanly, trigger timed presenter alerts, export video editor chapter timelines, and keep presenters in sync across the podium laptop, Smart Board, phone, and browser without losing focus or broadcasting a hot mic.

[![Download Portal](https://img.shields.io/badge/Portal-SaabithJiffry.github.io-10B981?style=for-the-badge)](https://saabithjiffry.github.io)
[![GitHub Release](https://img.shields.io/github/v/release/SaabithJiffry/PresenterSync?style=for-the-badge&color=0EA5E9)](https://github.com/SaabithJiffry/PresenterSync/releases/latest)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg?style=for-the-badge)](LICENSE)

---

## Core Capabilities (v10.6.5)

### 0. What's New in v10.6.5
* **All-Pill 2-Stage Hold-Progress Rings (`VCAM` + All 5 Primary HUD Layers):** Fixes the missing hold-progress ring on the Layer 3 Virtual Camera (`VCAM`) pill and wires animated Stage 1 (amber) & Stage 2 perimeter hold rings cleanly across all 11 Windows Primary HUD pill surfaces (`Mic`, `Secondary Mic`, `Zoom Chat`, `Zoom Rec`, `OBS Rec`, `VCAM`, `Studio`, `Freeze`, `Scene`, `Stream`, `Bitrate`) in both `168px` Text and `80px` Icon-Only modes across `Pill`, `Rounded`, and `Crisp` corner styles, plus fixes `SecondaryMicGui` stage isolation and `StudioGui` 2-stage color feedback.
* **Control Center Stability & Tab 4 Layer 5 Streaming/Bitrate Toggle:** Eliminates `"The control is destroyed."` errors in `OnApplyClick()` and sibling Control Center / async modal handlers when Control Center closes mid-apply, and adds a 2-way synced **`Show Stream & Bitrate HUD (Row 5)`** checkbox directly on Tab 4 (`HUD & Theme`, updated to `Rows 2-5`) with Quick Search indexing and zero-overlap `WindowFit` verification at `1366x768 @ 150% DPI`.
* **Strict OS Primary-Monitor Alert Pinning, Uniform `480px` Card Stack & Zero-Overlap Micro-Toasts:** Locks 100% of Windows Primary and Windows Remote alert banners, version-mismatch notices, and micro-toasts strictly inside the OS Main / Primary Monitor (`0 px` bleed onto extended displays, including negative/mixed-DPI/vertical-extended coordinates and `WM_DISPLAYCHANGE`, while floating HUD pills remain unrestricted on extended displays). Standardizes all stacked alert cards to a flush `480` DIP width (clamped to `workW - 24`) with a consistent `4px` left severity accent bar, and automatically docks/reflows micro-toasts cleanly below the lowest active alert banner (`0 px` overlap).
* **Universal Master `Alert Notifications` Switch Across All 4 Programs:** Adds a 1-click Master **`Alert Notifications`** switch on Windows Primary (System Tray top-level + `Alerts & Feedback`, Layer 1 Mic Pill right-click, Control Center Tab 6, Quick Search, INI, and Portable Prefs JSON) and syncs `CaptureSafety.SetAlertsEnabled` across both Primary and Windows Remote—immediately dismissing active alert banners and suppressing 100% of pop-up banners, micro-toasts, and unsolicited `TrayTip`s when OFF while preserving core HUD indicators and controls.

### Previous Highlights (v10.6.4)
* **Borderless Pixel-Locked Justified `OS` Mic Pill:** Refines the Layer 1 system-muted Mic pill to pure native translucent frosted glass matching standard HUD pills (zero custom colored outline rim across Dark, Light, OLED Stealth, and Mono), Warm Amber (`#F59E0B` + deep espresso ink `#271204`) for **OBS LIVE + OS Muted** vs. Deep Crimson-Rust (`#7F1D1D` + crisp white ink) for **OBS MUTED + OS Muted**, and a pixel-locked 3-slot justified layout (left-pinned crossed-mic icon, centered `LIVE` / `MUTED` at identical font size, subtle vertical hairline, right-pinned `OS`) delivering `0.0 px` horizontal toggle jitter in both `168px` Text and `80px` Icon-Only (`OS!` / `OS`) modes.
* **3-Level HUD Corner Style (`Pill` / `Rounded` / `Crisp`) Across Windows Primary, Windows Remote & Android:** Replaces the ambiguous `"Use Sleek Corners"` checkbox with a clear 3-option **Corner Style** selector (`Pill` full capsule, `Rounded` default balanced rectangle, `Crisp (Subtle)` near-rectangular broadcast tally) uniformly applied across all HUD pills, voice-meter clips, and hold rings—with seamless legacy `SleekCorners` migration, Portable Prefs JSON & Control Center Quick Search support, and live-synced controls in Primary Control Center, Primary/Remote Tray menus, Windows Remote Connection UI, and Android HUD Style.
* **Dual-Deck Sync & E2EE WAN Relay Hardening:** Remote `ppt_next`/`ppt_prev` taps now work even when local keyboard interception (`EnablePPT`) is OFF; unlinked (`DualDeckLinked=false`) `"all"` slide broadcasts stay strictly blocked across LAN, WAN Relay, Web Remote, and Android while targeted Deck A/B nudges continue working; adds WAN-to-WAN peer `slide_sync` fan-out (`ttl-1`), complete 7-field Dual-Deck telemetry & `blackout`/`set_link` over `PSGCM2` E2EE WAN Relay, Android WAN Dual-Deck controls, Canva/PowerPoint Online/Pitch discovery, extended-key Chromium `PostMessageW`, `$`-hook & synthetic-guard safety on Windows Remote, and `ComObjActive` fallback.
* **Cross-Program Polish, Lifecycle & Touch-Target Parity:** Unregisters all dismissed alert banners cleanly from `Theme.OpenWindows` (`0` handle/window leaks), includes OS-mic and recording-reminder banners in Virtual Desktop & Z-order watchdogs, gates Browser Web Remote optimistic mic warning rings & disconnect overlays cleanly on `Alerts: ON/OFF`, and ensures 100% `>= 44px` mobile touch targets across Dual-Deck and Stage Timer buttons.

### Previous Highlights (v10.6.3)
* **Zero-Lag OBS Local Recording & Live-Ticking REC Timer:** Coalesces high-frequency 20 Hz OBS `InputVolumeMeters` frames in-place with bounded WebSocket receive draining (`< 50ms` mute/scene latency under burst load), adds a strict in-flight guard + recording-aware cadence (`3.5s`) + scene target cache to Scene Freeze Monitoring, batches profile INI writes atomically, defers hot-path timeline autosaves, optimizes WASAPI hot-swap checks, and fixes `RecTimerTick` timer-starvation from 500 ms conferencing polls so the Layer 3 `REC MM:SS` timer ticks smoothly every second.
* **Accurate Extended-Display HDMI Freeze Detection:** Targets the active extended/HDMI presentation display (never Monitor 1 presenter multitasking) using visual MAD delta gating (`>= 6.0`), enforces Tier 2/3 freeze suppression for `Mark as Slides (Static OK)` sources (preserving Tier 1 Disconnected & Tier 1.5 SMPTE Corrupted alarms), adds HDMI capture-latency tolerance, and cleanly resets pulse baselines with a 30 s post-dismiss cooldown.
* **1-Click Remote Alert Notifications Toggle & Strict Primary-Display Pinning:** Exposes top-level 1-click **Alert Notifications** toggles across Windows Remote (Tray, Mic/Scene HUD pill menus, and top of Connection UI), Browser Web Remote (`Alerts: ON/OFF`), and Android Remote (`Enable Alert Notifications`) for 100% alert suppression when OFF, while pinning all Windows Remote alerts strictly to the OS Main / Primary display (`WM_DISPLAYCHANGE`-resilient, 0 px extended-monitor bleed).
* **Vertical Alert Stack Manager, Dead-Mic OS-Mute Interlock & Sleek Translucent Glass `OS MUTE` Pill:** Automatically suppresses duplicate Dead-Mic alerts while OS-muted (+ 5 s post-unmute grace), stacks concurrent alerts cleanly with 10 px vertical spacing and auto-reflow on dismiss, renders `"OBS & Zoom"` ampersands verbatim (`SS_NOPREFIX`), and upgrades the Layer 1 `OS MUTE` pill to a single-layer translucent glass design with clear state differentiation—Warm Amber **`LIVE · OS MUTE`** (`OS!`) vs. Crimson-Red **`MUTED · OS`** (`OS`).
* **Hardened Dual-Channel Self-Updater:** Parses GitHub release metadata via top-level JSON fields, sorts Stable releases strictly by SemVer descending with Stable/Nightly channel isolation, retries transient checksum/list fetches, and handles momentary `.old` executable locks cleanly during rollbacks.

### Previous Highlights (v10.6.2)
* **System-Level (OS / Hardware) Microphone Mute Guard (Windows Primary):** Monitors your active OBS target microphone endpoint via Windows Core Audio / WASAPI (`500ms` STA-safe cadence + instant OBS mute-edge check, OBS `GetInputSettings` `device_id` & friendly-name matching, default capture fallback, and USB/wireless hot-swap rebind)—catching Windows Sound Settings mutes, laptop keyboard mic-mute keys, and inline USB/headset hardware mute switches even while OBS/Zoom is muted.
* **Dedicated All-HUDs-Closed Alert Banner & 1-Click Recovery:** Fires a non-activating, screen-capture-safe (`WDA_EXCLUDEFROMCAPTURE`), monitor-clamped, Virtual-Desktop-aware pop-up alert even when all HUD pills are hidden or closed, with 1-click **Unmute System Mic** (including non-blocking 250ms physical hardware-switch snap-back detection), **Sound Settings** (`ms-settings:sound`), and **Dismiss** (default `Always` mode escalates automatically from Advisory to Critical if OBS unmutes while still OS-muted, or opt into `LIVE Only` in Control Center).
* **Distinct Layer 1 Mic Pill Dual-Tone Outer Glow + `OS MUTE` Chip:** Renders an unmistakable Amber-Gold + Magenta-Violet outer halo outside the existing Layer 1 Mic Pill border (no 6th HUD layer; `5px` symmetric transparent canvas padding preserving exact flush `168px` Text / `80px` Icon-Only alignment with Layers 2–5 and `0px` drag drift) paired with a crisp high-contrast dark-indigo/gold **`OS MUTE`** (`168px`) / **`OS`** (`80px`) badge across both Green `LIVE` and Red `MUTED` pills in Dark and Light modes.
* **Primary Ecosystem & In-App Help / About Parity:** Adds `[OS MUTE!]` header status + non-overlapping 1-click **Unmute OS Mic** recovery to Live Operator Console, fixes Pre-Flight's `fix_os_mute` button to invoke real `IAudioEndpointVolume::SetMute(false)`, adds Tray/Mic Pill right-click quick recovery, `UnmuteOsMic` gesture action, Control Center Quick Search & Portable JSON preferences registration, `[Auto] System Mic Muted` fault chapters, `System Mic Muted (OS)` in the 3s `[TEST]` Alert Sandbox, and full Primary Help Center & About documentation.

### Previous Highlights (v10.6.1)
* **Live Operator Console & All-Windows Rendering Fix (Dark & Light Modes):** Resolves blank white/light `GroupBox` panels in the Live Operator Console and Dual-Deck Sync Setup by enforcing `Leaf > GroupBox > Tab` Win32 Z-order (`Theme.EnforceContainerZOrder` and `WindowFit.Show`), painting themed `GroupBox` interiors behind `WS_CLIPSIBLINGS` children, handling `BS_GROUPBOX` / `Button` `WM_SETTEXT` repaints cleanly, theming editable `ComboBox` inner fields, fixing vertical `OperatorConsole` section spacing so `Stage Intercom & Quick Nudges` and `Dual-Deck Sync` headers never clip or overlap, and registering the Windows Remote About nightly warning label.
* **Comprehensive All-4-Program Help & About Audit (Scenarios A–F & Dual-Deck Playbooks):** Upgrades in-app Help & About documentation across Windows Primary, Windows Remote, Android Remote, and Browser Web Remote with full step-by-step **Scenarios A–F** playbooks (1-PC `POWERPNT.EXE /x`, Secondary Laptop `Local Dual`, 2-Laptop 3-Device 60fps Gold Standard, Hybrid 2-Device Sweet Spot, Mixed Apps + Gigabit NDI, and Single-Host Multi-Output / Defense Setup), a side-by-side **"Which Setup Should I Choose?"** comparison matrix, honest single-keystroke & COM/browser/HDMI capture notes, and updated Primary Shortcuts coverage (`Mark Edit Point`, `Dual-Deck Link/Unlink`).

### Previous Highlights (v10.6.0)
* **Dual-Deck Synchronized Slide Control (Scenarios A–E & Multi-Instance PowerPoint `/x`):** Advance two side-by-side presentations (generic editable labels defaulting to `"Deck A"` / `"Deck B"`, with a 1-click `"English / Sinhala"` preset) simultaneously from a single presenter clicker, Operator Console, Web Remote, or Android Podium. Supports `Off`, `Local Dual`, `Broadcast`, and `Hybrid` modes, independent multi-instance `POWERPNT.EXE /x` COM binding via `AccessibleObjectFromWindow(OBJID_NATIVEOM)`, targeted `PostMessage`/`ControlSend` and opt-in `<40ms` focus-swap fallback for Google Slides (Chrome/Edge) and PDF viewers, a safe 5-second Animation Diagnostic, opt-in `'B'` blackout with `HwMuteHotkey` conflict protection, and practical NDI-over-Gigabit LAN guidance.
* **Bidirectional Multi-Device Sync, 3-Layer Echo-Loop Shield & Drift Controls:** Protocol v2 `slide_sync` and `dual_deck_control` over Host Bridge (`:4456`) and `PSGCM2` AES-256-GCM WAN Relay let any authorized `Presenter` / `Director` Windows Remote advance its local deck and fan out to peer Remotes (strictly excluding `originDeviceId`, guarded by `cmdId` dedup ring buffer, `ttl` decay, and `120ms` synthetic input suppression; `Tally-Only` strictly blocked). Includes non-suspending Operator Console `Dual-Deck Sync` controls (`Link/Unlink`, Deck A/B `±1` nudges, `Goto All`, `Resync B->A`, `Blackout`) and hidden-by-default conditional Dual-Deck strips on Web Remote and Android Podium.
* **Control Center First-Open White-Blocks Root Fix (Dark & Light Modes):** Eliminates first-open `#F0F0F0` unpainted blocks on Control Center and protects all themed `WindowFit.Show` dialogs by making custom Fluent leaf paint handlers atomic (`Critical("On")`) with non-pumping Win32 messaging (`DllCall("user32\SendMessageW")` / `DefSubclassProc`), full `WM_PRINTCLIENT` support across Button/Hotkey/Tab/GroupBox/Header/Parent dialogs, memory-DC `WindowFromDC == 0` fallback, re-entrancy guards during initial `WindowFit.Show`, and a synchronous initial-show `RDW_UPDATENOW` flush (while keeping tab switches zero-flash).

### Previous Highlights (v10.5.0)
* **1-Click Pre-Flight Readiness Check (6 Live Gates + Companion Badge):** Instant non-blocking readiness check across OBS WebSocket, Target Mic & OS drift/signal, Recording Disk Space, Active Scene Feed & Freeze Filter state, Connected Companion Roster, and Capture Exclusion with inline 1-click fixes (`Reconnect OBS`, `Unmute Mic`, `Fix OS Mute`, `Reset Source`, `Unfreeze`, `Enable Exclusion`) plus compact readiness summary broadcast to Android and Web Remote.
* **Drift-Free Synced Stage Countdown Timer & 1-Click Mark Edit Point / Auto-Chapters:** Start `15m` / `30m` / Custom countdowns, `+5m`, Pause/Resume, Reset, and Overtime toggle from Operator Console or companions with color-coded tiers (Normal → Amber `<= 5:00` → Red Pulse `<= 1:00` & `+MM:SS OT`, `Tally-Only` RBAC blocked). Drop 1-click timestamped Edit Point markers (Operator Console, Tray, `MarkChapterHotkey`, REC pill gesture, Android Podium, Web Remote) into `SessionTimeline` and OBS `CreateRecordChapter`, plus opt-in Auto-Mark Fault Chapters that strictly ignore `[TEST]` sandbox alerts.
* **Sustained Audio Clipping Alert, Recording Safety Reminders & Test Alert Sandbox:** Sustained `0 dBFS` audio clipping detection (`>= 0.98` for `>= 2s`, `30s` cooldown across OBS `InputVolumeMeters` + WASAPI fallback), speech-aware "Recording Still Paused" (1-click Resume) & opt-in "Not Recording" safety reminders, and an isolated 3s `[TEST]` Alert Sandbox across Primary, Windows Remote, Android, and Web Remote with zero live state mutation.
* **Control Center Quick Search, Zero-Secret JSON Settings Export/Import & Podium Device Health Roster:** Zero-flash keyword jump bar at the top of Control Center (`WindowFit` scroll-into-view at `1366x768 @ 150% DPI`), strict allowlist + secret-denylist JSON preferences export/import (`schemaVersion: 1`, never exports `obsPassword`, `sessionToken`, `kioskPin`, or pairing codes) on Primary & Windows Remote, and passive Android battery % / charging / Wi-Fi-Cellular telemetry in the Operator Console Roster (`< 15%` unplugged warning).
* **Windows Layer 2 Zoom HUD Fix, Harmonized Android Floating HUD Pills & Quick Settings Tile:** Restores immediate Windows Primary Layer 2 (`Zoom Chat` + `Zoom Recording`) visibility with independent sub-toggles (`168px` Text / `80px` Icon-Only), unifies Android `Mute` / `Scene` / `Freeze` floating pill surfaces (`sleekCorners`, `168dp` alignment, 6-branch Snowflake vector, cached gradients, independent `[FRZ]` / `[Scene]` 4-combo toggles), and adds a dedicated **PresenterSync HUD** Android Quick Settings Tile (`FloatingHudTileService`, API 34+ safe).

### Previous Highlights (v10.4.1)
* **Flush `168px` Text Mode Layer 4 & `80px` 2-Row Icon-Only Split + Vector Snowflake Icon:** Snaps Text Mode Layer 4 pills flush inside exact `168px` (`[STD 32] + 4 + [FRZ 44] + 4 + [Scene 84]`, zero left overhang), splits Icon-Only Mode (`80px`) into `[STD 38] + [FRZ Snowflake 38]` cleanly above a full-width `[Scene 80]` pill with exact `AnchorFromHwnd` lockstep, and renders an anti-aliased GDI+ vector Snowflake icon on `[FRZ]` across all 3 states.
* **Zero-Flash Windows Tab & Dialog Switching:** Eliminates top-level `WM_SETREDRAW` `WS_VISIBLE` blinking and `WM_NCPAINT` flashes across Control Center, Primary Help, Remote Help, and all themed Windows dialogs in both Dark Mode and Light Mode.
* **Universal Screen-Capture Exclusion Toggle (Windows Primary/Remote + Android Parity):** Default-ON **`Exclude HUDs & Windows from Screen Capture`** toggle (and Android **`Exclude HUDs & App Screens from Screen Capture`** `FLAG_SECURE` parity) updates all floating HUDs, overlays, quick menus, alert banners, and app dialogs live ON/OFF with zero restart.
* **Complete Help & About Feature Audit Across All 4 Programs:** Updated Windows Primary, Windows Remote, Android Remote, and Browser Web Remote Help/About views with full coverage of OBS Freeze Filter, Staged Scene Reset, unified all-pill 4-gesture mapping, Feed Corrupted (SMPTE), dual-metric Mic alerts, Always-Interactive Dual-Channel Updater, and universal capture exclusion.

### Previous Highlights (v10.4.0)
* **Cross-Platform OBS Freeze Filter HUD & Alert Interlock:** Automatically detects scene-level and multi-source PiP OBS Freeze Filters, adds a compact Layer 4 `[STD] [FRZ] [Scene]` HUD on Windows Primary (default OFF on fresh installs), pairs `[FRZ]` with `[Scene]` on Android floating overlay + Status & Podium views, and adds guarded `0.6s` Long-Press Freeze controls on Browser Web Remote (Main & Podium)—while automatically interlocking `"Feed Frozen"` alerts without hiding signal-loss or corruption alarms.
* **Staged Preview Scene Reset & Unified All-Pill 4-Gesture Customization:** Opt-in `ResetStagedScene` safely resets Studio Mode Preview sources while automatically skipping live Program sources and cancelling on mid-hold scene switches. A compact Indicator-Selector Settings UI unifies Single Tap (`0ms` fast bypass when Double Tap is Off), Double Tap, Long Press (`0.6s`), and Very Long Press (`1.4s`) across all 10 Windows Primary HUD pills, Android floating overlay pills, and lean Windows Remote pills.
* **Accurate Camera, Smartboard & PiP Freeze Detection + Dual-Metric Mic Alerts:** Dual-slot PiP freeze monitoring evaluates Camera and Slides/Smartboard capture sources simultaneously, with noise-resilient MAD deadbands, taskbar-cropped coarse remote hashing, and single-slide Extended Display correlation. OBS `InputVolumeMeters` dual-metric parsing (`postFader` + pre-fader `inputPeak`) with `600ms` inter-word gap tolerance makes Voice-While-Muted and Dead-Air Mic alerts reliable across both default and non-default OBS microphones.
* **Virtual Desktop Visibility, Zero Monitor-Bleed Clamping & Topmost HUD Recovery:** Floating HUD pills and automated sync alerts now follow across Windows Virtual Desktops without flicker, clamp strictly inside the presenting monitor's DPI-aware work area (zero Monitor 2 bleed), stay above fullscreen slides via a non-activating topmost watchdog with 1-click **Bring HUD to Front / Restart Pill**, and expose Master + 5 per-category alert notification toggles on Windows Remote.
* **Dark/Light Theme Integrity, Zero-Flicker Tabs, Guaranteed Scroll Reachability & Interactive Dual-Channel Updater:** Eliminates Dark Mode light-bleed across `GroupBox`, `ListView` headers, `DropDownList` popups, read-only logs, and alert banners; eliminates Control Center tab-switch flicker; guarantees full `maxScroll` reachability on compact `1366x768 @ 150% DPI` displays; upgrades Live Stream Bitrate to a 1s OBS-parity sliding window; and always opens the interactive Dual-Channel Updater dialog (Stable release picker + Nightly switcher) on manual checks even when up to date.

### 1. Adaptive Floating Mic, 5-Layer HUD & Privacy Capture Exclusion
* **Adaptive 5-Layer Host Stack (`PresenterSync.exe`):**
  * **Layer 1 (`MicGui`):** High-contrast `LIVE` / `MUTED` Mic pill with live **CoreAudio Voice Activity VU Meter**, **Speaking-While-Muted Alert**, short-click OR animated perimeter hold (`600ms`) toggle (`MicGui` on Windows Primary & Windows Remote), crisp **`1.25x` indicator scale** option across all 4 programs, and optional **Timer / `BRB` / `REC` Pill Mini-Badges** (`ShowPillMiniBadges`).
  * **Layer 2 (`Zoom` / Conferencing Tier):** Universal UIA **Unread Chat Counter** (`CHAT` / `X NEW`) for Zoom, Microsoft Teams, and Google Meet (with Meet background-tab alert) paired with `ZoomRecGui` conferencing recording status.
  * **Layer 3 (`OBS Rec + VCAM`):** Recording status (`REC` / `PAUSED` / `NOT REC`) with **True OBS Recording Elapsed Timer Sync** (`GetRecordStatus` monotonic anchor), short-click Start / Pause / Resume + long-press (`900ms`) Stop with animated perimeter countdown bar (`RecGui`), plus **Virtual Camera (`VCAM`)** controls.
  * **Layer 4 (`Studio + Scene`):** OBS **Studio Mode** toggle with animated perimeter hold bar (`StudioGui`, `600ms`) + calm, seamless zero-jump scrolling **Active Program Scene** marquee pill (`SceneGui`: left-click triggers native Preview ↔ Program scene transition; right-click opens the floating Scene Switcher popup for direct Live Program switching).
  * **Layer 5 (`Stream + Bitrate`):** Strictly read-only **OBS Live Stream Health** pill (`OFFLINE` / `LIVE` / `RECONNECT` / `DROP WARN`) + live **Bitrate (`StreamBitrateKbps`)** telemetry pill with expandable health popover.
* **Reorganized Tray Menus & Capture Keystroke Buttons:** Streamlined Windows System Tray hierarchies across both Primary and Windows Remote, plus 1-click **Capture Keystroke** buttons beside all **43** shortcut inputs in Control Center and settings dialogs (while preserving manual text entry).
* **Toggleable Secondary Independent Mic Pill (Primary App Only):** Toggle **Show Secondary Mic Pill (Mic-Only)** from the System Tray or Control Center Tab 4 (`HUD & Theme`). Renders **only** the Mic pill layer (`LIVE`/`MUTED`, voice meter, custom colors, breathing pulse), drags and snaps independently into `[SecondaryPosition]`, syncs live mute state with the Primary stack, and stays strictly off Remote companion builds.
* **Screen-Share Capture Exclusion:** Toggleable `WDA_EXCLUDEFROMCAPTURE` on Windows (`ExcludeFromCapture` / `ExcludeSecondaryFromCapture`) and `FLAG_SECURE` on Android (`hideFromScreenCapture`) keeps floating HUDs and Stage Nudges invisible to OBS Display/Window Capture and screen shares.
* **Interactive & Non-Intrusive:** Short-click any pill for instant action; left-drag for `14px` magnetic edge/window snapping; optional **Auto-Dodge on Hover**, **Click-Through Mode** (hold `Alt` to drag), and **Custom `#RRGGBB` Hex Theme Colors** with automatic WCAG contrast.

### 2. Native OBS Scene Transition, Director Deck, Timer, Quick-Nudge & Push-to-Talk
* **Native OBS Scene Transition Keystroke:** Bind a dedicated clicker button (`HwTransitionHotkey`) or OBS fallback (`ObsTransitionHotkey`) via `TriggerObsSceneTransition` — zero-lag `SetKeyDelay -1, -1` + `25ms` micro-bounce filter + `$` hook non-interception. Works across Studio Mode (`TriggerStudioModeTransition`), Program scene switching, and `ControlSend` fallback.
* **Wireless OBS Director Deck & Standby (`BRB`):** Switch OBS Program scenes, **Pause/Resume** or **Split Recording Chapter** (`3s` 2nd-tap stop-record confirm guard prevents accidental stops), and toggle **Standby (`BRB`)** across Windows Primary, Windows Remote, Android Remote, and Browser Web Remote.
* **Synchronized Presenter Countdown Timer & Quick-Nudge Presets:** Presets (`5:00`, `10:00`, `15:00`, `45:00`) with `2:00` remaining alert and live overtime (`-00:15`). Customize up to 6 **Quick-Nudge Presets** (`QuickNudgePresets`, default `"2 min left|Wrap up|Check Mic|Q&A"`) synced across Host, Windows Remote, Android Remote, and Web Remote.
* **Push-to-Talk & Cough Hold-to-Mute Modes:** Classic toggle, **Cough / Push-to-Mute** (`>= 350ms` hold), or **Push-to-Talk** (`>= 300ms` hold while muted to unmute, release to auto-mute; mutually exclusive with Cough mode and guarded against accidental unmuted clicks and `< 300ms` double-taps).

### 3. Safety Watchdogs, Pre-Flight Rehearsal, Timeline & Portable Bundles
* **Safety Watchdogs & Auto-Mute Triggers:**
  * **CoreAudio OS `IAudioEndpointVolume` Fallback & Drift Watchdog:** Monitors OS mic mute drift and supports multi-mic lockstep (`SecondaryAudioSources`).
  * **Live Alert Watchdogs:** Forgotten-Record (`15s`), Stream-Drop auto-backup record (`10s`), Low-Disk space (`30s`), and Dead-Mic (`45s`).
  * **Auto-Mute Safety Triggers:** Automatically mutes on Windows lock screen (`AutoMuteOnLock`), meeting end (`AutoMuteOnMeetingEnd`), or first OBS connect (`AutoMuteOnFirstObsConnect`).
* **"Go Live 10-Second Rehearsal" Pre-Flight Check (`RunPreFlightRehearsalChecks`):** 1-click 5-gate verification of OBS `:4455` + transition + audio input, live mic peak (`> 5%`), conferencing window, Host Bridge + paired remotes, and recording disk space.
* **Portable Settings Bundle Export/Import:** Export and import non-secret settings cleanly as `.json` (`PresenterSyncBundle_v1`) or `.ini` via `ExportPortableSettingsBundle` / `ImportPortableSettingsBundle`, with automatic `.ini.bak` backup.
* **Bounded Activity Timeline & Crash Recovery (`Lib\SessionTimeline.ahk`):** `2,000`-entry rolling buffer with `.jsonl` autosave, **Video Editor Chapter CSV** (RFC-4180 + formula-injection guard), **Markdown Summary (`.md`)**, and **YouTube Chapters**.
* **Persistent Error & Context Diagnostic Log (`Lib\DiagnosticLogger.ahk` & `DiagnosticLogger.kt`):** Writes `logs\PresenterSync_ErrorLog.log` (5 MB rotation, 50-event rolling breadcrumbs, 5-section context snapshots, secret redaction, `PERF_LAG` warnings) with an in-app Log Viewer and Sanitized Diagnostics Export.
* **64-bit `WM_COPYDATA` CLI Flags:** Control a running Host instance from Stream Deck, Task Scheduler, or scripts via `--mute`, `--unmute`, `--toggle`, `--transition`, `--scene <name>`, `--brb`, `--nudge <msg>`, `--timer <sec|pause|reset>`, and `--status`.

### 4. Multi-Remote Companions (`Windows`, `Android`, `Zero-Install Browser Web Remote`) & AES-256-GCM WAN Relay
* **Simultaneous Multi-Remote Host Bridge (`TCP :4456`, fallback `4458..4465`) & Classroom UDP Discovery (`:4457`):** Pair multiple Android devices, Windows Remotes (`-Instance <name>`), and Web Remotes simultaneously, with Standalone Cutoff mode (`EnableRemoteConnections=false` closes listening ports cleanly) and Firewall/UIPI probes.
* **Zero-Install Browser Web Remote (`http://<host-ip>:4456/`):** Self-contained dark-themed HTML5/CSS3/ES6 companion (`Lib\WebRemoteUI.ahk`) for iOS, iPadOS, macOS, Linux, and Chromebooks with Session Code auth, `localStorage` token persistence, tap-to-mute & deck fixes, **`1.25x` scale**, PresenterSync `/favicon.ico` + SVG branding, dark-themed About modal, Clean Disconnect + host unregistration, exponential-backoff auto-reconnect + `3s` pong watchdog resync, and automatic **Direct OBS `:4455` fallback** with `8s` `/health` `:4456` auto-repromotion (matching Android failover parity).
* **Direct OBS `:4455` Failover & Automatic `:4456` Bridge Re-Promotion:** If Host Bridge drops (`1,800ms` timeout), Remotes fail over automatically to Direct OBS `:4455` (with local `BRB` & Timer fallback) and probe `:4456` every `8,000ms` to re-promote seamlessly when the Host returns.
* **Authenticated AES-256-GCM WAN Relay:** Cross-platform `bcrypt.dll` (`Lib\Crypto.ahk`) <-> Kotlin `RelayCrypto.kt` (`AES/GCM/NoPadding`) with 96-bit IV, 128-bit auth tag, replay protection, custom self-hosted Relay Base URL (`RelayBaseUrl`), and full WAN telemetry parity.
* **Windows Remote Ergonomics (`PresenterSync_Remote.exe`):** `WM_POWERBROADCAST` wake & `WM_DISPLAYCHANGE` hotplug recovery, dual `:4456/health` + `:4455` probe, Touch-Friendly Quick Deck (`ShowRemoteTouchDeckGUI`), Saved Host Profiles, `"Paste Pairing URI"`, Slide & OBS Transition hotkeys, `LockHudPosition`, 10s idle auto-dim, `savedXRatio`/`savedYRatio` screen-ratio persistence, Error Log viewer, and pill mini-badges.
* **Android Remote Ergonomics (`PresenterSync_Remote.apk`, API 26–34+):**
  * **Smart Board High-DPI Canvas (`MicPillCanvasView` / `MicPillRenderMetrics`):** `0.5x–5.0x` sub-linear optical border scaling, tonal gradient sheen, knockout mute slash, auto-fit label, and timer/`BRB`/`REC`/amber alert mini-badges.
  * **Full-Screen OLED Podium Deck (`PodiumDeckScreen`):** Pure `#000000` lectern mode with `FLAG_KEEP_SCREEN_ON`, oversized Mute/Unmute surface, OBS Transition, Slides (`Prev`/`Next`/`F5` + Speaker Notes), Timer, `BRB`, and Stage Nudge chips.
  * **2x1 Home Screen App Widget (`PresenterSyncWidgetProvider`), Silent Waveform Haptics (`HapticAlertPlayer`), & Background BT Media Clicker (`BackgroundMediaClickerController`):** Native `MediaSession` + `VolumeProvider` clicker capture, Battery Optimization check, Share Pairing QR dialog, Error Log viewer, and dual `:4456`/`:4455` probe.
* **1-Tap In-App Self-Updaters:** GitHub Releases + `SHA256SUMS.txt` verification on Windows & Android.

---

## Prerequisites & Setup

### OBS Studio (WebSocket v5 — Modes 1 & 3)
1. In **OBS Studio v28+**, open **Tools > WebSocket Server Settings**.
2. Enable **Enable WebSocket server** on port `4455` (recommended: enable authentication & copy password).
3. In PresenterSync, enable **OBS WebSocket Sync** (`Alt + F12` or Tray / Control Center). Mode 2 (**Conferencing-Only**) works without OBS via Host Bridge (`:4456`).

### Conferencing Apps (`Zoom`, `Microsoft Teams`, `Google Meet`)
* **Zoom:** Enable **Settings > Accessibility > Always show meeting controls** so UIA monitoring reads Mute, Record, and Chat status reliably in the background. Select `Auto` or a specific platform in Control Center.

### Firewall (Classroom Multi-Remote LAN)
Allow Private Network inbound **TCP `4455`** (if direct OBS), **TCP `4456`** (Host Bridge, Web Remote, & HTTP pairing), and **UDP `4456` / `4457`** (Host Bridge & Classroom discovery) on the Primary Host PC.

---

## Installation & Building from Source

* **Portal & Prebuilt Releases:** [saabithjiffry.github.io](https://saabithjiffry.github.io) or [GitHub Releases](https://github.com/SaabithJiffry/PresenterSync/releases/latest) (`PresenterSync.exe`, `PresenterSync_Remote.exe`, signed `PresenterSync_Remote.apk`, `SHA256SUMS.txt`).
* **Build Windows Executables:** Install [AutoHotkey v2](https://www.autohotkey.com/) (`v2.0+` with compiler) and run:
  ```bat
  build.bat
  ```
  Outputs portable binaries `dist\PresenterSync.exe` and `dist\PresenterSync_Remote.exe`.
* **Build Signed Android APK & Run JVM Tests:** Requires JDK 17 + Android SDK (`local.properties` or `signing.properties` / keystore configured):
  ```bat
  build_android.bat
  ```
  Runs JVM unit tests and builds signed `dist\PresenterSync_Remote.apk`.

---

## Default Shortcuts

| App | Shortcut | Action |
| :--- | :--- | :--- |
| **Primary Host** | `Ctrl + F12` | Cycle Pointer Mode (PPT + Mute / Mute Only / OFF) |
| **Primary Host** | `Alt + F12` | Toggle OBS WebSocket Sync ON/OFF |
| **Primary Host** | `Ctrl + Alt + F12` | Toggle Conferencing Monitor (`Zoom` / `Teams` / `Meet`) |
| **Primary Host** | `Ctrl + Shift + F12` | Show / Hide Primary HUD Stack |
| **Primary Host** | `Ctrl + Alt + Shift + F12` | Suspend / Resume All Hotkeys |
| **Primary Host** | `Alt + Shift + F12` | Exit PresenterSync |
| **Windows Remote** | `Ctrl + F12` | Toggle Pointer Mute Control ON/OFF (HUD stays synced) |
| **Windows Remote** | `Alt + Shift + F12` | Exit PresenterSync Remote |

---

## Repository Architecture

```text
PresenterSync/
├── PresenterSync.ahk               # Primary Host entrypoint, hotkeys, PowerPoint COM/ControlSend, Tray
├── PresenterSync_Remote.ahk        # Windows Remote Companion (Grouped Mic + Scene HUD, Quick Deck, Bridge/Relay client)
├── Lib/
│   ├── GUI_Config.ahk              # Config/profile/theme/state classes, Portable Bundle Export/Import, facade
│   ├── DiagnosticLogger.ahk        # Persistent Error Log (5 MB rotation, 50 breadcrumbs, secret redaction)
│   ├── HudRenderer.ahk             # GDI+ layered pills, Secondary Mic Pill, mini-badges, snap & dodge
│   ├── ControlCenter.ahk           # Fluent 6-tab Control Center, Profile UIs, sanitized diagnostics
│   ├── SetupWizard.ahk             # Guided Setup Wizard, 10s Pre-Flight Rehearsal, LAN/WAN pairing QR & probes
│   ├── SelfUpdater.ahk             # GitHub Releases API, WinINet streamer, SHA-256 verifier & .exe/.old swapper
│   ├── SessionTimeline.ahk         # Bounded 2,000-entry timeline ring buffer, .jsonl autosave, CSV/MD/YouTube export
│   ├── HelpCenter.ahk              # Searchable A-Z Help entries & visual anatomy catalog
│   ├── HostBridge.ahk              # Multi-remote HTTP/WS/UDP bridge server (:4456) & Classroom beacon (:4457)
│   ├── WebRemoteUI.ahk             # Zero-install self-contained HTML5/CSS3/ES6 Web Remote served on :4456
│   ├── RemoteBridgeClient.ahk      # Windows Remote LAN UDP discovery, DHCP IP-shift follower, ratio & failover
│   ├── OBS_Network.ahk             # OBS WebSocket v5, Transition, Watchdogs, Director Deck, AES-256-GCM WAN Relay
│   ├── UIA.ahk / WebSocket.ahk / Crypto.ahk / Gdip.ahk / QrCode.ahk
├── android/                        # Kotlin + Jetpack Compose Remote Companion (API 26..34+)
│   └── app/src/main/.../remote/
│       ├── ui/screens/             # MainActivity, MainShellChrome, StatusAndHudScreen, PodiumDeckScreen,
│       │                           # HudAppearanceScreen, PointerSettingsScreen, HelpCenterScreen, ConnectionDialogScreen
│       ├── ui/overlay/             # MicPillCanvasView, MicPillRenderMetrics, FloatingMicOverlayManager,
│       │                           # FloatingToastBannerManager
│       ├── network/                # ConnectionManager, HostBridgeClient, ObsWebSocketClient, RelayClient,
│       │                           # RelayCrypto, UdpHostDiscoveryClient, DualEndpointProbe, AppUpdater
│       ├── config/                 # RemoteConfig, PairingUriBuilder, QuickNudgePresetHelper, DiagnosticLogger
│       ├── input/                  # ClickerMuteController, BubbleGestureRecognizer, KeyCapture
│       ├── service/                # FloatingHudForegroundService, HapticAlertPlayer, BackgroundMediaClickerController,
│       │                           # QuickToggleTileService
│       └── widget/                 # PresenterSyncWidgetProvider (2x1 Home Screen App Widget)
├── tests/                          # 77 executed AutoHotkey v2 suites (incl. master suite) + 1 helper +
│                                   # 16 Python live multi-process E2E & cross-language AES-GCM suites
└── dist/                           # Portable PresenterSync.exe, PresenterSync_Remote.exe, PresenterSync_Remote.apk
```

---

## Automated Verification Coverage

* **Windows (AutoHotkey v2):** `77` executed automated suites (plus `test_live_socket_client.ahk` helper) including `tests\test_master_suite.ahk` (covering HUD rendering, OBS WS v5, UIA, Bridge, Watchdogs, Timeline, and Diagnostics) plus dedicated `v7.0.1`–`v10.6.0` feature, Protocol v2, RBAC, capture safety, operator console, real-dialog layout, first-open render, dual-deck core & sync, freeze/corruption monitor, Freeze Filter HUD, staged scene reset, unified gestures, virtual desktop/alerts, dead-mic, audio clipping/recording reminders, stage timer/chapters, quick search/zero-secret export/pre-flight, Layer 2 Zoom HUD, podium battery roster, relay sync, UI polish/capture/help, & static audit suites.
* **Cross-Process & Cross-Language E2E (Python):** `16` live multi-process suites (`test_host_bridge.py`, `test_multi_remote_e2e.py`, `test_udp_discovery_e2e.py`, `test_windows_self_updater_e2e.py`, `test_v762_cross_lang_crypto.py`, `test_v901_web_remote_js_e2e.py`, `test_v1020_scene_reset_e2e.py`, `test_v1020_web_remote_responsive_pip.py`, `test_v1060_dual_deck_e2e.py`, `test_real_handlers_e2e.py`, and `test_e2e_01`..`06`) verifying Web Remote responsive/Float HUD/live browser UI, Dual-Deck bidirectional sync & RBAC, real HTTP/WS handlers, Source-level Reset, Crash Failover & Re-Promotion, Sleep/Wake & Rapid Transition Stress, Standalone Cutoff, PTT Mutual Exclusion, CLI `WM_COPYDATA`, Watchdogs, and AES-256-GCM parity.
* **Android (JVM & Lint):** Full JVM unit test suite (`testDebugUnitTest`), `lintDebug`, and signed release APK verification (`-PrequireReleaseSigning=true`).

---

## Versioning Policy (SemVer)

PresenterSync follows **Semantic Versioning (`MAJOR.MINOR.PATCH`)** starting with `v10.2.0`:
* **Patch (`10.2.x`):** Bug fixes, layout/stability hardening, and minor polish.
* **Minor (`10.x.0`):** Backward-compatible feature releases across Windows, Android, and Web surfaces.
* **Major (`11.0.0+`):** Breaking protocol, configuration, or architectural changes.

---

## License & Acknowledgments

* Licensed under the [MIT License](LICENSE).
* WebSocket communication built with [AutoHotkey-WebSocket](https://github.com/thqby/ahk2_lib) by [thqby](https://github.com/thqby).
