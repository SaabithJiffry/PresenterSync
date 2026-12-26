package com.saabithjiffry.presentersync.remote.ui.screens

import android.widget.Toast
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowDropDown
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.RestartAlt
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Slider
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.saabithjiffry.presentersync.remote.PresenterSyncRemoteApp
import com.saabithjiffry.presentersync.remote.config.AppConstants
import com.saabithjiffry.presentersync.remote.config.HudColorPalettes
import com.saabithjiffry.presentersync.remote.config.HudCornerStyle
import com.saabithjiffry.presentersync.remote.config.RemoteConfig
import com.saabithjiffry.presentersync.remote.config.RemoteConfigStore
import com.saabithjiffry.presentersync.remote.config.ResolvedFormFactor
import com.saabithjiffry.presentersync.remote.config.ThemeMode
import com.saabithjiffry.presentersync.remote.config.rememberFormFactor
import com.saabithjiffry.presentersync.remote.input.BubbleGestureAction
import com.saabithjiffry.presentersync.remote.input.FreezeGestureAction
import com.saabithjiffry.presentersync.remote.input.RecordGestureAction
import com.saabithjiffry.presentersync.remote.input.SceneGestureAction
import com.saabithjiffry.presentersync.remote.network.ConnStatus
import com.saabithjiffry.presentersync.remote.network.ConnectionUiState
import com.saabithjiffry.presentersync.remote.ui.overlay.FreezePillCanvasView
import com.saabithjiffry.presentersync.remote.ui.overlay.MicPillCanvasView
import com.saabithjiffry.presentersync.remote.ui.overlay.ScenePillCanvasView
import com.saabithjiffry.presentersync.remote.ui.theme.CompactExplorerButtonPadding
import com.saabithjiffry.presentersync.remote.ui.theme.ExplorerCard
import com.saabithjiffry.presentersync.remote.ui.theme.ResponsiveExplorerActionRow

private val SCALE_OPTIONS = listOf(
    0.25f to "0.25x Micro",
    0.5f to "0.5x Mini",
    0.75f to "0.75x Small",
    1.0f to "1.0x Normal",
    1.25f to "1.25x Cozy",
    1.5f to "1.5x Medium",
    2.0f to "2.0x Large",
    3.0f to "3.0x XL",
    5.0f to "5.0x Gigantic"
)

private val OPACITY_OPTIONS = listOf(
    AppConstants.OPACITY_SOLID to "Solid (100%)",
    AppConstants.OPACITY_FROSTED to "Frosted (86%)",
    AppConstants.OPACITY_GHOST to "Ghost (50%)"
)

@Composable
fun HudAppearanceScreen(
    app: PresenterSyncRemoteApp
) {
    val context = LocalContext.current
    val cfg by app.configStore.config.collectAsStateWithLifecycle()
    val formFactor = rememberFormFactor(cfg.deviceProfileMode)
    var previewStateIdx by remember { mutableIntStateOf(0) } // 0 = LIVE, 1 = MUTED, 2 = OFFLINE, 3 = AUTH ERR

    Column(
        modifier = Modifier
            .widthIn(max = if (formFactor.isWideTwoColumn) 980.dp else 760.dp)
            .fillMaxWidth()
            .verticalScroll(rememberScrollState())
            .padding(formFactor.outerPaddingDp.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        FloatingPillPreviewCard(
            cfg = cfg,
            formFactor = formFactor,
            previewStateIdx = previewStateIdx,
            onPreviewStateChange = { previewStateIdx = it },
            onToggleShowIndicator = { shown -> app.configStore.update { it.copy(showIndicator = shown) } },
            onSelectThemeMode = { mode -> app.configStore.update { it.copy(themeMode = mode) } }
        )

        HudPaletteAndScaleCard(
            cfg = cfg,
            formFactor = formFactor,
            configStore = app.configStore
        )

        FloatingBubbleGesturesCard(
            cfg = cfg,
            formFactor = formFactor,
            configStore = app.configStore
        )

        SmartBoardErgonomicsCard(
            cfg = cfg,
            formFactor = formFactor,
            configStore = app.configStore,
            onResetPosition = {
                app.configStore.resetPosition()
                Toast.makeText(context, "Pill position reset to bottom-right", Toast.LENGTH_SHORT).show()
            },
            onResetScenePosition = {
                app.configStore.resetScenePosition()
                Toast.makeText(context, "Scene pill position reset to top-left", Toast.LENGTH_SHORT).show()
            },
            onResetAppearance = {
                app.configStore.resetAppearance()
                Toast.makeText(context, "HUD appearance reset to defaults", Toast.LENGTH_SHORT).show()
            }
        )
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun FloatingPillPreviewCard(
    cfg: RemoteConfig,
    formFactor: ResolvedFormFactor,
    previewStateIdx: Int,
    onPreviewStateChange: (Int) -> Unit,
    onToggleShowIndicator: (Boolean) -> Unit,
    onSelectThemeMode: (ThemeMode) -> Unit
) {
    ExplorerCard(contentPadding = formFactor.cardPaddingDp) {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween
            ) {
                Column(modifier = Modifier.weight(1f).padding(end = 12.dp)) {
                    Text(
                        text = "Floating Mic Pill Preview",
                        style = MaterialTheme.typography.titleMedium,
                        fontWeight = FontWeight.SemiBold
                    )
                    Text(
                        text = "Preset: ${cfg.hudColorPreset} • Scale: ${cfg.indicatorScale}x • Alpha: ${cfg.opacityLevel}/255",
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        text = if (cfg.showIndicator) "Shown" else "Hidden",
                        style = MaterialTheme.typography.labelMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                    Spacer(Modifier.width(8.dp))
                    Switch(
                        checked = cfg.showIndicator,
                        onCheckedChange = onToggleShowIndicator
                    )
                }
            }

            // Live Canvas Preview Surface
            val previewSurfaceColor = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.55f)
            Surface(
                shape = RoundedCornerShape(6.dp),
                color = previewSurfaceColor,
                border = BorderStroke(1.dp, MaterialTheme.colorScheme.outline),
                modifier = Modifier.fillMaxWidth()
            ) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(vertical = 16.dp, horizontal = 12.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    val previewCfg = remember(cfg, formFactor.previewMaxScale) {
                        cfg.copy(indicatorScale = cfg.indicatorScale.coerceAtMost(formFactor.previewMaxScale))
                    }
                    val previewConn = remember(previewStateIdx) {
                        when (previewStateIdx) {
                            1 -> ConnectionUiState(connStatus = ConnStatus.CONNECTED, connected = true, isMuted = true, activeScene = "Main Camera", freezeFilterAvailable = true, freezeFilterEnabled = false)
                            2 -> ConnectionUiState(connStatus = ConnStatus.SEARCHING, connected = false, isMuted = false)
                            3 -> ConnectionUiState(connStatus = ConnStatus.AUTH_FAILED, connected = false, isMuted = false)
                            else -> ConnectionUiState(connStatus = ConnStatus.CONNECTED, connected = true, isMuted = false, activeScene = "Main Camera", freezeFilterAvailable = true, freezeFilterEnabled = false)
                        }
                    }
                    val previewOverride: Boolean? = when (previewStateIdx) {
                        1 -> true
                        2, 3 -> null
                        else -> false
                    }

                    val density = LocalDensity.current
                    BoxWithConstraints(
                        modifier = Modifier.fillMaxWidth(),
                        contentAlignment = Alignment.Center
                    ) {
                        val maxPreviewWidthPx = with(density) { maxWidth.roundToPx().coerceAtLeast(120) }
                        Column(
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(4.dp)
                        ) {
                            if (cfg.showFreezeIndicator || cfg.showSceneIndicator) {
                                Row(
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(if (cfg.showFreezeIndicator && cfg.showSceneIndicator) 6.dp else 0.dp)
                                ) {
                                    if (cfg.showFreezeIndicator) {
                                        AndroidView(
                                            factory = { ctx -> FreezePillCanvasView(ctx) },
                                            update = { view ->
                                                view.updateRenderState(
                                                    cfg = previewCfg,
                                                    conn = previewConn,
                                                    alpha = cfg.opacityLevel,
                                                    maxContainerWidthPx = maxPreviewWidthPx,
                                                    pairedWithScene = cfg.showSceneIndicator
                                                )
                                                view.requestLayout()
                                            }
                                        )
                                    }
                                    if (cfg.showSceneIndicator) {
                                        AndroidView(
                                            factory = { ctx -> ScenePillCanvasView(ctx) },
                                            update = { view ->
                                                view.updateRenderState(
                                                    cfg = previewCfg,
                                                    conn = previewConn,
                                                    alpha = cfg.opacityLevel,
                                                    maxContainerWidthPx = maxPreviewWidthPx,
                                                    pairedWithFreeze = cfg.showFreezeIndicator
                                                )
                                                view.requestLayout()
                                            }
                                        )
                                    }
                                }
                            }
                            AndroidView(
                                factory = { ctx -> MicPillCanvasView(ctx) },
                                update = { view ->
                                    view.updateRenderState(
                                        cfg = previewCfg,
                                        conn = previewConn,
                                        alpha = cfg.opacityLevel,
                                        mutedOverride = previewOverride,
                                        maxContainerWidthPx = maxPreviewWidthPx
                                    )
                                    view.requestLayout()
                                }
                            )
                        }
                    }

                    if (cfg.indicatorScale > formFactor.previewMaxScale) {
                        Text(
                            text = "Preview scaled to ${formFactor.previewMaxScale}x inside card; overlay pill uses up to ${cfg.indicatorScale}x within screen bounds.",
                            style = MaterialTheme.typography.labelSmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }
                }
            }

            FlowRow(
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                listOf(
                    0 to "Preview LIVE",
                    1 to "Preview MUTED",
                    2 to "Preview OFFLINE",
                    3 to "Preview AUTH ERR"
                ).forEach { (idx, title) ->
                    FilterChip(
                        selected = previewStateIdx == idx,
                        onClick = { onPreviewStateChange(idx) },
                        label = { Text(title) }
                    )
                }
            }

            HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)

            Text(
                text = "Control App Theme (Windows 11 / Explorer Palette)",
                style = MaterialTheme.typography.labelLarge,
                fontWeight = FontWeight.Medium
            )
            FlowRow(
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                ThemeMode.entries.forEach { mode ->
                    val selected = cfg.themeMode == mode
                    FilterChip(
                        selected = selected,
                        onClick = { onSelectThemeMode(mode) },
                        leadingIcon = if (selected) {
                            { Icon(Icons.Default.Check, contentDescription = null, modifier = Modifier.size(16.dp)) }
                        } else {
                            null
                        },
                        label = { Text(mode.label) }
                    )
                }
            }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun HudPaletteAndScaleCard(
    cfg: RemoteConfig,
    formFactor: ResolvedFormFactor,
    configStore: RemoteConfigStore
) {
    ExplorerCard(contentPadding = 18) {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(
                text = "HUD Color Palette & Tally Styling",
                style = MaterialTheme.typography.titleMedium,
                fontWeight = FontWeight.SemiBold
            )
            HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)

            FlowRow(
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                HudColorPalettes.presetNames.forEach { name ->
                    val pal = remember(name, cfg.customLiveHex, cfg.customMutedHex) {
                        HudColorPalettes.get(name, cfg.customLiveHex, cfg.customMutedHex)
                    }
                    val selected = cfg.hudColorPreset.equals(name, ignoreCase = true)
                    FilterChip(
                        selected = selected,
                        onClick = { configStore.update { it.copy(hudColorPreset = name) } },
                        leadingIcon = {
                            Row(horizontalArrangement = Arrangement.spacedBy(3.dp)) {
                                Box(
                                    modifier = Modifier
                                        .size(10.dp)
                                        .clip(CircleShape)
                                        .background(Color(pal.liveBg))
                                        .border(0.5.dp, Color.White.copy(alpha = 0.4f), CircleShape)
                                )
                                Box(
                                    modifier = Modifier
                                        .size(10.dp)
                                        .clip(CircleShape)
                                        .background(Color(pal.mutedBg))
                                        .border(0.5.dp, Color.White.copy(alpha = 0.4f), CircleShape)
                                )
                            }
                        },
                        label = { Text(name) }
                    )
                }
            }

            if (cfg.hudColorPreset.equals("Custom", ignoreCase = true)) {
                CustomHexColorInputsRow(
                    customLiveHex = cfg.customLiveHex,
                    customMutedHex = cfg.customMutedHex,
                    onLiveHexValid = { hex -> configStore.update { it.copy(customLiveHex = hex) } },
                    onMutedHexValid = { hex -> configStore.update { it.copy(customMutedHex = hex) } }
                )
            }

            HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)

            Text(
                text = "Transparency Level",
                style = MaterialTheme.typography.labelLarge,
                fontWeight = FontWeight.Medium
            )
            FlowRow(
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                OPACITY_OPTIONS.forEach { (alphaVal, label) ->
                    FilterChip(
                        selected = cfg.opacityLevel == alphaVal,
                        onClick = { configStore.update { it.copy(opacityLevel = alphaVal) } },
                        label = { Text(label) }
                    )
                }
            }

            HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)

            Text(
                text = if (formFactor.isPhone) {
                    "Indicator Scale (Auto-Bounded to Phone Width)"
                } else {
                    "Indicator Scale (Smart Board 65\"–86\" Ready)"
                },
                style = MaterialTheme.typography.labelLarge,
                fontWeight = FontWeight.Medium
            )
            FlowRow(
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                SCALE_OPTIONS.forEach { (scaleVal, label) ->
                    val selected = kotlin.math.abs(cfg.indicatorScale - scaleVal) < 0.01f
                    FilterChip(
                        selected = selected,
                        onClick = { configStore.update { it.copy(indicatorScale = scaleVal) } },
                        label = { Text(label) }
                    )
                }
            }

            HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)

            ExplorerSettingToggleRow(
                title = "Show Text Label (\"LIVE\" / \"MUTED\")",
                subtitle = "Switch between compact icon-only pill and text badge",
                checked = cfg.showText,
                onCheckedChange = { v -> configStore.update { it.copy(showText = v) } }
            )
            ExplorerSettingToggleRow(
                title = "Monochrome Contrast Icon",
                subtitle = "Render dark-tinted microphone glyph matching the active color preset",
                checked = cfg.monoIcon,
                onCheckedChange = { v -> configStore.update { it.copy(monoIcon = v) } }
            )
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(
                    "Corner Style",
                    style = MaterialTheme.typography.titleSmall,
                    fontWeight = FontWeight.SemiBold
                )
                Text(
                    "Choose full stadium Pill, balanced Rounded rectangle (default), or near-rectangular Crisp edges",
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
                val activeCorner = cfg.effectiveCornerStyle()
                FlowRow(
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp)
                ) {
                    HudCornerStyle.entries.forEach { style ->
                        FilterChip(
                            selected = activeCorner == style,
                            onClick = {
                                configStore.update {
                                    it.copy(
                                        cornerStyle = style,
                                        sleekCorners = (style == HudCornerStyle.PILL)
                                    )
                                }
                            },
                            label = { Text(style.label) }
                        )
                    }
                }
            }
            HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
            ExplorerSettingToggleRow(
                title = "Aggressive Muted Pulse",
                subtitle = "Faster, deeper warning pulse animation while the microphone is muted",
                checked = cfg.aggressivePulse,
                showDivider = false,
                onCheckedChange = { v -> configStore.update { it.copy(aggressivePulse = v) } }
            )
        }
    }
}

@Composable
private fun CustomHexColorInputsRow(
    customLiveHex: String,
    customMutedHex: String,
    onLiveHexValid: (String) -> Unit,
    onMutedHexValid: (String) -> Unit
) {
    val hexRegex = remember { Regex("^[0-9A-Fa-f]{6}$") }
    var liveHexDraft by remember(customLiveHex) { mutableStateOf(customLiveHex) }
    var mutedHexDraft by remember(customMutedHex) { mutableStateOf(customMutedHex) }
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        OutlinedTextField(
            value = liveHexDraft,
            onValueChange = { v ->
                liveHexDraft = v.take(7)
                val clean = v.trim().removePrefix("#").removePrefix("0x")
                if (clean.matches(hexRegex)) onLiveHexValid("#${clean.uppercase()}")
            },
            label = { Text("Live Hex") },
            singleLine = true,
            modifier = Modifier.weight(1f)
        )
        OutlinedTextField(
            value = mutedHexDraft,
            onValueChange = { v ->
                mutedHexDraft = v.take(7)
                val clean = v.trim().removePrefix("#").removePrefix("0x")
                if (clean.matches(hexRegex)) onMutedHexValid("#${clean.uppercase()}")
            },
            label = { Text("Muted Hex") },
            singleLine = true,
            modifier = Modifier.weight(1f)
        )
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun FloatingBubbleGesturesCard(
    cfg: RemoteConfig,
    formFactor: ResolvedFormFactor,
    configStore: RemoteConfigStore
) {
    ExplorerCard(contentPadding = formFactor.cardPaddingDp) {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(
                text = "Floating Bubble Multi-Gestures",
                style = MaterialTheme.typography.titleMedium,
                fontWeight = FontWeight.SemiBold
            )
            Text(
                text = "Prevent accidental smartboard taps by mapping Single Tap, Double Tap, Long Press, and Very Long Press independently.",
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )
            HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)

            ExplorerSettingToggleRow(
                title = "Enable Bubble Tap & Hold Gestures",
                subtitle = "Master switch for all touchscreen gestures on the floating pill (dragging still works unless locked)",
                checked = cfg.enableHudClickActions,
                onCheckedChange = { v -> configStore.update { it.copy(enableHudClickActions = v) } }
            )
            ExplorerSettingToggleRow(
                title = "Lock Pill Position (Prevent Drag)",
                subtitle = "Anchor the bubble in place so casual touches or whiteboard sleeves cannot move it",
                checked = cfg.lockHudPosition,
                onCheckedChange = { v -> configStore.update { it.copy(lockHudPosition = v) } }
            )
            ExplorerSettingToggleRow(
                title = "Exclude HUDs & App Screens from Screen Capture",
                subtitle = "Apply FLAG_SECURE so screen sharing, OBS capture, and screenshots exclude both floating HUDs and app screens/dialogs",
                checked = cfg.hideFromScreenCapture,
                onCheckedChange = { v -> configStore.update { it.copy(hideFromScreenCapture = v) } }
            )
            ExplorerSettingToggleRow(
                title = "Require 2nd-Tap Confirm (3s) Before Stopping Recording",
                subtitle = "Prevents accidental taps from stopping an active OBS recording (1st tap arms 3s amber confirmation)",
                checked = cfg.confirmBeforeStopRecording,
                onCheckedChange = { v -> configStore.update { it.copy(confirmBeforeStopRecording = v) } }
            )
            ExplorerSettingToggleRow(
                title = "Show Pill Mini-Badges (Timer / BRB / REC / Voice Alert)",
                subtitle = "Display compact timer, BRB, REC badges and amber voice-while-muted border on the floating pill",
                checked = cfg.showPillMiniBadges,
                onCheckedChange = { v -> configStore.update { it.copy(showPillMiniBadges = v) } }
            )
            ExplorerSettingToggleRow(
                title = "Silent Haptic / Vibration Alerts",
                subtitle = "Distinct vibration patterns for Mute/Unmute, 2m timer warning, overtime, speaking-while-muted, and stage nudges",
                checked = cfg.enableHapticAlerts,
                onCheckedChange = { v -> configStore.update { it.copy(enableHapticAlerts = v) } }
            )
            if (cfg.enableHapticAlerts) {
                Text(
                    text = "Haptic Intensity: ${(cfg.hapticIntensity * 100).toInt()}%",
                    style = MaterialTheme.typography.bodyMedium,
                    fontWeight = FontWeight.Medium
                )
                Slider(
                    value = cfg.hapticIntensity.coerceIn(0.2f, 1.0f),
                    onValueChange = { v -> configStore.update { it.copy(hapticIntensity = v.coerceIn(0.2f, 1.0f)) } },
                    valueRange = 0.2f..1.0f
                )
            }
            ExplorerSettingToggleRow(
                title = "Push-to-Talk Mode (Hold Pill to Unmute)",
                subtitle = "Press and hold floating pill to unmute; releasing immediately mutes mic again. Enabling Push-to-Talk disables Long-Press, Very-Long-Press, and Push-to-Mute (and vice versa).",
                checked = cfg.enablePushToTalk,
                onCheckedChange = { v ->
                    configStore.update {
                        it.copy(
                            enablePushToTalk = v,
                            enablePushToMute = if (v) false else it.enablePushToMute,
                            longPressAction = if (v) BubbleGestureAction.NONE else it.longPressAction,
                            veryLongPressAction = if (v) BubbleGestureAction.NONE else it.veryLongPressAction
                        )
                    }
                }
            )

            Text(
                text = "Quick Gesture Presets",
                style = MaterialTheme.typography.labelLarge,
                color = MaterialTheme.colorScheme.primary
            )
            val isSafeDefault = cfg.singleTapAction == BubbleGestureAction.NONE &&
                cfg.doubleTapAction == BubbleGestureAction.OPEN_QUICK_MENU &&
                cfg.longPressAction == BubbleGestureAction.TOGGLE_MUTE &&
                cfg.veryLongPressAction == BubbleGestureAction.NONE
            val isHoldSplit = cfg.singleTapAction == BubbleGestureAction.NONE &&
                cfg.longPressAction == BubbleGestureAction.MUTE_ONLY &&
                cfg.veryLongPressAction == BubbleGestureAction.UNMUTE_ONLY
            val isClassicTap = cfg.singleTapAction == BubbleGestureAction.TOGGLE_MUTE &&
                cfg.doubleTapAction == BubbleGestureAction.NONE &&
                cfg.longPressAction == BubbleGestureAction.OPEN_QUICK_MENU

            FlowRow(
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                FilterChip(
                    selected = isSafeDefault,
                    onClick = { configStore.applyGesturePreset("smartboard_safe") },
                    label = { Text("Smart Board Safe") }
                )
                FilterChip(
                    selected = isHoldSplit,
                    onClick = { configStore.applyGesturePreset("hold_mute_unmute") },
                    label = { Text("Separate Hold Mute / Unmute") }
                )
                FilterChip(
                    selected = isClassicTap,
                    onClick = { configStore.applyGesturePreset("classic_tap") },
                    label = { Text("Classic Quick Tap") }
                )
            }

            HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
            var selectedPill by remember { mutableStateOf("mute") }
            Text(
                text = "Select Indicator to Customize",
                style = MaterialTheme.typography.labelLarge,
                color = MaterialTheme.colorScheme.primary
            )
            FlowRow(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                listOf(
                    "mute" to "Mute Pill",
                    "freeze" to "Freeze Pill",
                    "scene" to "Scene Pill",
                    "rec" to "Recording"
                ).forEach { (key, lbl) ->
                    FilterChip(
                        selected = selectedPill == key,
                        onClick = { selectedPill = key },
                        label = { Text(lbl, maxLines = 1, softWrap = false) }
                    )
                }
            }

            when (selectedPill) {
                "mute" -> {
                    Text(
                        text = "Tip: Keep Single Tap as None on busy touch panels. Selecting a hold action automatically disables Push-to-Talk.",
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                    BubbleGestureSlotRow(
                        title = "Single Tap",
                        subtitle = "0 ms latency when Double Tap is None",
                        currentAction = cfg.singleTapAction,
                        enabled = cfg.enableHudClickActions,
                        isTightWidth = formFactor.isTightWidth,
                        onSelect = { act -> configStore.update { it.copy(singleTapAction = act) } }
                    )
                    HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                    BubbleGestureSlotRow(
                        title = "Double Tap",
                        subtitle = "Default: Open Quick Menu",
                        currentAction = cfg.doubleTapAction,
                        enabled = cfg.enableHudClickActions,
                        isTightWidth = formFactor.isTightWidth,
                        onSelect = { act -> configStore.update { it.copy(doubleTapAction = act) } }
                    )
                    HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                    BubbleGestureSlotRow(
                        title = "Long Press (${cfg.longPressDurationMs} ms)",
                        subtitle = "Stage 1 amber ring action",
                        currentAction = cfg.longPressAction,
                        enabled = cfg.enableHudClickActions,
                        isTightWidth = formFactor.isTightWidth,
                        onSelect = { act ->
                            configStore.update {
                                it.copy(
                                    longPressAction = act,
                                    enablePushToTalk = if (act != BubbleGestureAction.NONE) false else it.enablePushToTalk
                                )
                            }
                        }
                    )
                    HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                    BubbleGestureSlotRow(
                        title = "Very Long Press (${cfg.veryLongPressDurationMs} ms)",
                        subtitle = "Stage 2 cyan ring action",
                        currentAction = cfg.veryLongPressAction,
                        enabled = cfg.enableHudClickActions,
                        isTightWidth = formFactor.isTightWidth,
                        onSelect = { act ->
                            configStore.update {
                                it.copy(
                                    veryLongPressAction = act,
                                    enablePushToTalk = if (act != BubbleGestureAction.NONE) false else it.enablePushToTalk
                                )
                            }
                        }
                    )
                    OutlinedButton(
                        onClick = { configStore.applyGesturePreset("smartboard_safe") },
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Text("Reset Mute Pill to Safe Defaults", maxLines = 1, softWrap = false, overflow = TextOverflow.Ellipsis)
                    }
                }
                "freeze" -> {
                    Text(
                        text = "Tip: Default 0.6s Long Press toggles OBS Freeze Filter safely; switching scenes mid-hold cancels automatically.",
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                    GenericGestureSlotRow(
                        title = "Single Tap",
                        subtitle = "Keep None by default to prevent accidental freezes",
                        currentAction = cfg.freezeSingleTapAction,
                        options = FreezeGestureAction.entries,
                        labelOf = { it.label },
                        descOf = { it.shortDesc },
                        enabled = cfg.enableHudClickActions,
                        isTightWidth = formFactor.isTightWidth,
                        onSelect = { act -> configStore.update { it.copy(freezeSingleTapAction = act) } }
                    )
                    HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                    GenericGestureSlotRow(
                        title = "Double Tap",
                        subtitle = "Optional double-tap override",
                        currentAction = cfg.freezeDoubleTapAction,
                        options = FreezeGestureAction.entries,
                        labelOf = { it.label },
                        descOf = { it.shortDesc },
                        enabled = cfg.enableHudClickActions,
                        isTightWidth = formFactor.isTightWidth,
                        onSelect = { act -> configStore.update { it.copy(freezeDoubleTapAction = act) } }
                    )
                    HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                    GenericGestureSlotRow(
                        title = "Long Press (${cfg.longPressDurationMs} ms)",
                        subtitle = "Stage 1 amber ring (default: Toggle Freeze Filter)",
                        currentAction = cfg.freezeLongPressAction,
                        options = FreezeGestureAction.entries,
                        labelOf = { it.label },
                        descOf = { it.shortDesc },
                        enabled = cfg.enableHudClickActions,
                        isTightWidth = formFactor.isTightWidth,
                        onSelect = { act -> configStore.update { it.copy(freezeLongPressAction = act) } }
                    )
                    HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                    GenericGestureSlotRow(
                        title = "Very Long Press (${cfg.veryLongPressDurationMs} ms)",
                        subtitle = "Stage 2 cyan ring action",
                        currentAction = cfg.freezeVeryLongPressAction,
                        options = FreezeGestureAction.entries,
                        labelOf = { it.label },
                        descOf = { it.shortDesc },
                        enabled = cfg.enableHudClickActions,
                        isTightWidth = formFactor.isTightWidth,
                        onSelect = { act -> configStore.update { it.copy(freezeVeryLongPressAction = act) } }
                    )
                    OutlinedButton(
                        onClick = {
                            configStore.update {
                                it.copy(
                                    freezeSingleTapAction = FreezeGestureAction.NONE,
                                    freezeDoubleTapAction = FreezeGestureAction.NONE,
                                    freezeLongPressAction = FreezeGestureAction.TOGGLE_FREEZE_FILTER,
                                    freezeVeryLongPressAction = FreezeGestureAction.NONE
                                )
                            }
                        },
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Text("Reset Freeze Pill to Safe Defaults", maxLines = 1, softWrap = false, overflow = TextOverflow.Ellipsis)
                    }
                }
                "scene" -> {
                    Text(
                        text = "Tip: Drag always cancels hold. Reset Staged Preview Scene requires Studio Mode and skips sources live on Program.",
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                    GenericGestureSlotRow(
                        title = "Single Tap",
                        subtitle = "Keep None by default to avoid unintended transitions",
                        currentAction = cfg.sceneSingleTapAction,
                        options = SceneGestureAction.entries,
                        labelOf = { it.label },
                        descOf = { it.shortDesc },
                        enabled = cfg.enableHudClickActions,
                        isTightWidth = formFactor.isTightWidth,
                        onSelect = { act -> configStore.update { it.copy(sceneSingleTapAction = act) } }
                    )
                    HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                    GenericGestureSlotRow(
                        title = "Double Tap",
                        subtitle = "Default: Open Scene Quick Menu",
                        currentAction = cfg.sceneDoubleTapAction,
                        options = SceneGestureAction.entries,
                        labelOf = { it.label },
                        descOf = { it.shortDesc },
                        enabled = cfg.enableHudClickActions,
                        isTightWidth = formFactor.isTightWidth,
                        onSelect = { act -> configStore.update { it.copy(sceneDoubleTapAction = act) } }
                    )
                    HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                    GenericGestureSlotRow(
                        title = "Long Press (${cfg.longPressDurationMs} ms)",
                        subtitle = "Stage 1 amber ring (default: Transition Scene)",
                        currentAction = cfg.sceneLongPressAction,
                        options = SceneGestureAction.entries,
                        labelOf = { it.label },
                        descOf = { it.shortDesc },
                        enabled = cfg.enableHudClickActions,
                        isTightWidth = formFactor.isTightWidth,
                        onSelect = { act -> configStore.update { it.copy(sceneLongPressAction = act) } }
                    )
                    HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                    GenericGestureSlotRow(
                        title = "Very Long Press (${cfg.veryLongPressDurationMs} ms)",
                        subtitle = "Stage 2 cyan ring (Reset Active or Reset Staged Preview)",
                        currentAction = cfg.sceneVeryLongPressAction,
                        options = SceneGestureAction.entries,
                        labelOf = { it.label },
                        descOf = { it.shortDesc },
                        enabled = cfg.enableHudClickActions,
                        isTightWidth = formFactor.isTightWidth,
                        onSelect = { act -> configStore.update { it.copy(sceneVeryLongPressAction = act) } }
                    )
                    OutlinedButton(
                        onClick = {
                            configStore.update {
                                it.copy(
                                    sceneSingleTapAction = SceneGestureAction.NONE,
                                    sceneDoubleTapAction = SceneGestureAction.OPEN_SCENE_MENU,
                                    sceneLongPressAction = SceneGestureAction.TRANSITION_SCENE,
                                    sceneVeryLongPressAction = SceneGestureAction.RESET_ACTIVE_SCENE
                                )
                            }
                        },
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Text("Reset Scene Pill to Safe Defaults", maxLines = 1, softWrap = false, overflow = TextOverflow.Ellipsis)
                    }
                }
                else -> {
                    Text(
                        text = "Tip: Pause/Resume safely ignores when OBS is idle. Keep destructive Stop behind Very Long Press.",
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                    GenericGestureSlotRow(
                        title = "Single Tap",
                        subtitle = "Keep None by default to prevent accidental recording changes",
                        currentAction = cfg.recSingleTapAction,
                        options = RecordGestureAction.entries,
                        labelOf = { it.label },
                        descOf = { it.shortDesc },
                        enabled = cfg.enableHudClickActions,
                        isTightWidth = formFactor.isTightWidth,
                        onSelect = { act -> configStore.update { it.copy(recSingleTapAction = act) } }
                    )
                    HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                    GenericGestureSlotRow(
                        title = "Double Tap",
                        subtitle = "Optional double-tap override",
                        currentAction = cfg.recDoubleTapAction,
                        options = RecordGestureAction.entries,
                        labelOf = { it.label },
                        descOf = { it.shortDesc },
                        enabled = cfg.enableHudClickActions,
                        isTightWidth = formFactor.isTightWidth,
                        onSelect = { act -> configStore.update { it.copy(recDoubleTapAction = act) } }
                    )
                    HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                    GenericGestureSlotRow(
                        title = "Long Press (${cfg.longPressDurationMs} ms)",
                        subtitle = "Default: Pause / Resume (Active Only)",
                        currentAction = cfg.recLongPressAction,
                        options = RecordGestureAction.entries,
                        labelOf = { it.label },
                        descOf = { it.shortDesc },
                        enabled = cfg.enableHudClickActions,
                        isTightWidth = formFactor.isTightWidth,
                        onSelect = { act -> configStore.update { it.copy(recLongPressAction = act) } }
                    )
                    HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                    GenericGestureSlotRow(
                        title = "Very Long Press (${cfg.veryLongPressDurationMs} ms)",
                        subtitle = "Default: Stop Recording",
                        currentAction = cfg.recVeryLongPressAction,
                        options = RecordGestureAction.entries,
                        labelOf = { it.label },
                        descOf = { it.shortDesc },
                        enabled = cfg.enableHudClickActions,
                        isTightWidth = formFactor.isTightWidth,
                        onSelect = { act -> configStore.update { it.copy(recVeryLongPressAction = act) } }
                    )
                    OutlinedButton(
                        onClick = {
                            configStore.update {
                                it.copy(
                                    recSingleTapAction = RecordGestureAction.NONE,
                                    recDoubleTapAction = RecordGestureAction.NONE,
                                    recLongPressAction = RecordGestureAction.PAUSE_RESUME_REC,
                                    recVeryLongPressAction = RecordGestureAction.STOP_REC
                                )
                            }
                        },
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Text("Reset Recording to Safe Defaults", maxLines = 1, softWrap = false, overflow = TextOverflow.Ellipsis)
                    }
                }
            }

            HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
            HoldDurationSliderSection(
                labelPrefix = "Long Press Hold Duration",
                valueMs = cfg.longPressDurationMs.coerceIn(350, 1200),
                minMs = 350,
                maxMs = 1200,
                stepMs = 25,
                presets = listOf(350, 600, 900, 1200),
                enabled = cfg.enableHudClickActions,
                onSelectMs = { ms ->
                    configStore.update { prev ->
                        prev.copy(
                            longPressDurationMs = ms,
                            veryLongPressDurationMs = prev.veryLongPressDurationMs.coerceAtLeast(ms + 300)
                        )
                    }
                }
            )

            val minVeryLong = (cfg.longPressDurationMs + 300).coerceIn(900, 2500)
            HoldDurationSliderSection(
                labelPrefix = "Very Long Press Hold Duration",
                valueMs = cfg.veryLongPressDurationMs.coerceIn(minVeryLong, 2500),
                minMs = minVeryLong,
                maxMs = 2500,
                stepMs = 50,
                presets = listOf(900, 1400, 1900, 2500).filter { it >= minVeryLong },
                enabled = cfg.enableHudClickActions,
                onSelectMs = { ms -> configStore.update { it.copy(veryLongPressDurationMs = ms) } }
            )
            HoldDurationSliderSection(
                labelPrefix = "OBS Source Reset Delay",
                valueMs = cfg.sceneResetDelayMs.coerceIn(50, 1500),
                minMs = 50,
                maxMs = 1500,
                stepMs = 50,
                presets = listOf(100, 150, 300, 600),
                enabled = true,
                onSelectMs = { ms -> configStore.update { it.copy(sceneResetDelayMs = ms) } }
            )
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun HoldDurationSliderSection(
    labelPrefix: String,
    valueMs: Int,
    minMs: Int,
    maxMs: Int,
    stepMs: Int,
    presets: List<Int>,
    enabled: Boolean,
    onSelectMs: (Int) -> Unit
) {
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(
            text = "$labelPrefix: $valueMs ms",
            style = MaterialTheme.typography.bodyMedium,
            fontWeight = FontWeight.Medium
        )
        Slider(
            value = valueMs.toFloat(),
            onValueChange = { v ->
                val snapped = ((v / stepMs.toFloat()).toInt() * stepMs).coerceIn(minMs, maxMs)
                onSelectMs(snapped)
            },
            valueRange = minMs.toFloat()..maxMs.toFloat(),
            enabled = enabled
        )
        FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            presets.forEach { ms ->
                FilterChip(
                    selected = valueMs == ms,
                    enabled = enabled,
                    onClick = { onSelectMs(ms) },
                    label = { Text("${ms}ms") }
                )
            }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun SmartBoardErgonomicsCard(
    cfg: RemoteConfig,
    formFactor: ResolvedFormFactor,
    configStore: RemoteConfigStore,
    onResetPosition: () -> Unit,
    onResetScenePosition: () -> Unit,
    onResetAppearance: () -> Unit
) {
    ExplorerCard(contentPadding = formFactor.cardPaddingDp) {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(
                text = "Smart Board Ergonomics, Feedback & Startup",
                style = MaterialTheme.typography.titleMedium,
                fontWeight = FontWeight.SemiBold
            )
            HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)

            ExplorerSettingToggleRow(
                title = "Magnetic Edge & Center Snap (14dp)",
                subtitle = "Snap cleanly to screen safe-area borders and centerlines while dragging",
                checked = cfg.enableMagneticSnap,
                onCheckedChange = { v -> configStore.update { it.copy(enableMagneticSnap = v) } }
            )
            ExplorerSettingToggleRow(
                title = "Auto-Dodge on Hover",
                subtitle = "Temporarily fade pill to ghost pass-through when stylus/pointer hovers",
                checked = cfg.hudAutoDodge,
                onCheckedChange = { v -> configStore.update { it.copy(hudAutoDodge = v) } }
            )
            ExplorerSettingToggleRow(
                title = "Click-Through Pill Mode",
                subtitle = "Touches pass through pill to whiteboard underneath; unlock via Notification or Quick Tile",
                checked = cfg.hudClickThrough,
                onCheckedChange = { v -> configStore.update { it.copy(hudClickThrough = v) } }
            )
            ExplorerSettingToggleRow(
                title = "HDMI-Out / HDCP Overlay Recovery",
                subtitle = "Disables secure overlay flag if external HDMI capture card or Miracast blanks screen",
                checked = cfg.hdmiHdcpRecoveryEnabled,
                onCheckedChange = { v -> configStore.update { it.copy(hdmiHdcpRecoveryEnabled = v) } }
            )
            ExplorerSettingToggleRow(
                title = "Two-Tone Acoustic Audio Chime",
                subtitle = "Synthesized 880Hz↔520Hz tone chime on mic mute state change",
                checked = cfg.enableAudioCue,
                onCheckedChange = { v -> configStore.update { it.copy(enableAudioCue = v) } }
            )
            ExplorerSettingToggleRow(
                title = "Enable Alert Notifications",
                subtitle = "Show pop-up toasts & banners (Feed Frozen, Clipping, Rec Reminder, Stage Nudges, Mic Alerts); never hides Mute pill",
                checked = cfg.enableAlertNotifications,
                onCheckedChange = { v -> configStore.update { it.copy(enableAlertNotifications = v) } }
            )
            ExplorerSettingToggleRow(
                title = "Show 2s Floating Mute Toast",
                subtitle = "Display brief 'Mic: MUTED' / 'Mic: LIVE' Explorer badge near the pill",
                checked = cfg.enableMuteToast,
                onCheckedChange = { v -> configStore.update { it.copy(enableMuteToast = v) } }
            )
            ExplorerSettingToggleRow(
                title = "Voice-While-Muted Alert",
                subtitle = "Alert subtly when Host microphone picks up speech for 1.5s while muted",
                checked = cfg.enableVoiceWhileMutedAlert,
                onCheckedChange = { v -> configStore.update { it.copy(enableVoiceWhileMutedAlert = v) } }
            )
            ExplorerSettingToggleRow(
                title = "Keep Screen Awake (Smart Board / Phone)",
                subtitle = "Keep screen on while dashboard or floating HUD is active during sessions",
                checked = cfg.keepScreenOn,
                onCheckedChange = { v -> configStore.update { it.copy(keepScreenOn = v) } }
            )
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(
                    text = "Idle HUD Auto-Dim",
                    style = MaterialTheme.typography.bodyMedium,
                    fontWeight = FontWeight.Medium
                )
                Text(
                    text = "Softly dim floating pill when idle and wake instantly on touch, hover, or mute changes",
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
                FlowRow(
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    listOf(0 to "Off", 15 to "15s", 30 to "30s", 60 to "60s", 120 to "120s").forEach { (sec, label) ->
                        FilterChip(
                            selected = cfg.idleDimAfterSec == sec,
                            onClick = { configStore.update { it.copy(idleDimAfterSec = sec) } },
                            label = { Text(label) }
                        )
                    }
                }
            }
            HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
            if (cfg.showSceneIndicator || cfg.showFreezeIndicator || cfg.showPillMiniBadges) {
                OutlinedButton(
                    onClick = {
                        configStore.update {
                            it.copy(
                                showSceneIndicator = false,
                                showFreezeIndicator = false,
                                showPillMiniBadges = false
                            )
                        }
                    },
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Text("Disable All Extra HUDs (Keep Mic Pill Only)", maxLines = 1, softWrap = false, overflow = TextOverflow.Ellipsis)
                }
            }
            ExplorerSettingToggleRow(
                title = "Show Active Scene Floating Pill (2nd HUD)",
                subtitle = "OBS Scene pill (Tap = Transition • Hold = Quick Menu • Very-Long-Hold = Reset Scene)",
                checked = cfg.showSceneIndicator,
                onCheckedChange = { v -> configStore.update { it.copy(showSceneIndicator = v) } }
            )
            ExplorerSettingToggleRow(
                title = "Show OBS Freeze Filter Pill",
                subtitle = "Works independently or paired beside Scene pill (168dp lockstep) • Hold 0.6s to freeze/unfreeze",
                checked = cfg.showFreezeIndicator,
                onCheckedChange = { v -> configStore.update { it.copy(showFreezeIndicator = v) } }
            )
            ExplorerSettingToggleRow(
                title = "Dock Scene Pill with Mic Pill",
                subtitle = "Groups Mic and Scene pills into one lockstep stack with top-edge auto-flip",
                checked = cfg.groupSceneWithMicHud,
                onCheckedChange = { v -> configStore.update { it.copy(groupSceneWithMicHud = v) } }
            )
            ExplorerSettingToggleRow(
                title = "Start HUD Automatically on Boot",
                subtitle = "Auto-start PresenterSync Remote when Android powers on (OFF by default)",
                checked = cfg.startOnBoot,
                showDivider = false,
                onCheckedChange = { v -> configStore.update { it.copy(startOnBoot = v) } }
            )

            HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)

            FlowRow(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                OutlinedButton(
                    onClick = onResetPosition,
                    contentPadding = CompactExplorerButtonPadding
                ) {
                    Icon(Icons.Default.Refresh, contentDescription = null, modifier = Modifier.size(18.dp))
                    Spacer(Modifier.width(6.dp))
                    Text("Reset Mic Pos", maxLines = 1, softWrap = false, overflow = TextOverflow.Ellipsis)
                }
                OutlinedButton(
                    onClick = onResetScenePosition,
                    contentPadding = CompactExplorerButtonPadding
                ) {
                    Icon(Icons.Default.Refresh, contentDescription = null, modifier = Modifier.size(18.dp))
                    Spacer(Modifier.width(6.dp))
                    Text("Reset Scene Pos", maxLines = 1, softWrap = false, overflow = TextOverflow.Ellipsis)
                }
                OutlinedButton(
                    onClick = onResetAppearance,
                    contentPadding = CompactExplorerButtonPadding
                ) {
                    Icon(Icons.Default.RestartAlt, contentDescription = null, modifier = Modifier.size(18.dp))
                    Spacer(Modifier.width(6.dp))
                    Text("Reset Appearance", maxLines = 1, softWrap = false, overflow = TextOverflow.Ellipsis)
                }
            }
        }
    }
}

@Composable
internal fun ExplorerSettingToggleRow(
    title: String,
    subtitle: String,
    checked: Boolean,
    showDivider: Boolean = true,
    onCheckedChange: (Boolean) -> Unit
) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceBetween
    ) {
        Column(modifier = Modifier.weight(1f).padding(end = 12.dp)) {
            Text(title, style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Medium)
            Text(
                text = subtitle,
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )
        }
        Switch(
            checked = checked,
            onCheckedChange = onCheckedChange
        )
    }
    if (showDivider) {
        HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
    }
}

@Composable
private fun BubbleGestureSlotRow(
    title: String,
    subtitle: String,
    currentAction: BubbleGestureAction,
    enabled: Boolean,
    isTightWidth: Boolean,
    onSelect: (BubbleGestureAction) -> Unit
) {
    GenericGestureSlotRow(
        title = title,
        subtitle = subtitle,
        currentAction = currentAction,
        options = BubbleGestureAction.entries,
        labelOf = { it.label },
        descOf = { it.shortDesc },
        enabled = enabled,
        isTightWidth = isTightWidth,
        onSelect = onSelect
    )
}

@Composable
private fun <A> GenericGestureSlotRow(
    title: String,
    subtitle: String,
    currentAction: A,
    options: List<A>,
    labelOf: (A) -> String,
    descOf: (A) -> String,
    enabled: Boolean,
    isTightWidth: Boolean,
    onSelect: (A) -> Unit
) {
    var expanded by remember { mutableStateOf(false) }

    ResponsiveExplorerActionRow(
        title = title,
        subtitle = "$subtitle\nCurrent: ${labelOf(currentAction)}",
        subtitleColor = if (enabled) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
        isTightWidth = isTightWidth
    ) {
        Box {
            OutlinedButton(
                onClick = { expanded = true },
                enabled = enabled,
                contentPadding = CompactExplorerButtonPadding
            ) {
                Text(
                    text = labelOf(currentAction),
                    maxLines = 1,
                    softWrap = false,
                    overflow = TextOverflow.Ellipsis
                )
                Spacer(Modifier.width(4.dp))
                Icon(Icons.Default.ArrowDropDown, contentDescription = null, modifier = Modifier.size(18.dp))
            }
            DropdownMenu(
                expanded = expanded,
                onDismissRequest = { expanded = false }
            ) {
                options.forEach { act ->
                    DropdownMenuItem(
                        text = {
                            Column {
                                Text(labelOf(act), fontWeight = if (act == currentAction) FontWeight.Bold else FontWeight.Normal)
                                Text(
                                    descOf(act),
                                    style = MaterialTheme.typography.bodySmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant
                                )
                            }
                        },
                        leadingIcon = if (act == currentAction) {
                            { Icon(Icons.Default.Check, contentDescription = null, modifier = Modifier.size(16.dp)) }
                        } else null,
                        onClick = {
                            expanded = false
                            onSelect(act)
                        }
                    )
                }
            }
        }
    }
}
