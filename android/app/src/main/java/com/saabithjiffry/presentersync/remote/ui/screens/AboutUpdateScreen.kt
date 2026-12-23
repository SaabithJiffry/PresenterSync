package com.saabithjiffry.presentersync.remote.ui.screens

import android.content.Intent
import android.net.Uri
import android.provider.Settings
import android.widget.Toast
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.waitForUpOrCancellation
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowDropDown
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Download
import androidx.compose.material.icons.filled.Info
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.OpenInBrowser
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Security
import androidx.compose.material.icons.filled.SystemUpdate
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.SecureFlagPolicy
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.saabithjiffry.presentersync.remote.PresenterSyncRemoteApp
import com.saabithjiffry.presentersync.remote.config.AppConstants
import com.saabithjiffry.presentersync.remote.config.DeviceProfileMode
import com.saabithjiffry.presentersync.remote.config.UpdateChannel
import com.saabithjiffry.presentersync.remote.config.rememberFormFactor
import com.saabithjiffry.presentersync.remote.network.UpdateCheckResult
import com.saabithjiffry.presentersync.remote.network.UpdateInstallState
import com.saabithjiffry.presentersync.remote.service.FloatingHudForegroundService
import com.saabithjiffry.presentersync.remote.ui.arcade.ArcadeVaultManager
import com.saabithjiffry.presentersync.remote.ui.theme.CompactExplorerButtonPadding
import com.saabithjiffry.presentersync.remote.ui.theme.ExplorerCard
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.util.Locale

internal fun formatUpdateByteProgress(downloaded: Long, total: Long, percent: Int): String {
    fun mb(bytes: Long): String = String.format(Locale.US, "%.1f MB", bytes / (1024.0 * 1024.0))
    return if (total > 0L) {
        "${mb(downloaded)} / ${mb(total)} ($percent%)"
    } else {
        "${mb(downloaded)} downloaded..."
    }
}

@Composable
fun AboutUpdateDialog(
    app: PresenterSyncRemoteApp,
    onDismiss: () -> Unit
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val formFactor = rememberFormFactor(DeviceProfileMode.AUTO)
    val cfg by app.configStore.config.collectAsStateWithLifecycle()
    val result by app.apkSelfInstaller.latestCheck.collectAsStateWithLifecycle()
    val installState by app.apkSelfInstaller.installState.collectAsStateWithLifecycle()
    val vaultUnlocked by ArcadeVaultManager.isUnlocked.collectAsStateWithLifecycle()
    var showTerminalDialog by remember { mutableStateOf(false) }
    var versionTapCount by remember { mutableIntStateOf(0) }
    var lastVersionTapMs by remember { mutableLongStateOf(0L) }
    var infoHoldPressed by remember { mutableStateOf(false) }

    LaunchedEffect(infoHoldPressed) {
        if (infoHoldPressed) {
            delay(3000L)
            infoHoldPressed = false
            showTerminalDialog = true
        }
    }

    if (showTerminalDialog) {
        PasscodeTerminalDialog(
            hideFromScreenCapture = cfg.hideFromScreenCapture,
            onDismiss = { showTerminalDialog = false },
            onUnlocked = { showTerminalDialog = false }
        )
    }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false, securePolicy = resolveSecureFlagPolicy(cfg.hideFromScreenCapture))
    ) {
        Surface(
            modifier = Modifier
                .widthIn(max = 580.dp)
                .fillMaxWidth(formFactor.dialogWidthFraction)
                .heightIn(max = (formFactor.heightDp * formFactor.dialogMaxHeightFraction).dp)
                .padding(vertical = if (formFactor.isCompactHeight) 6.dp else 14.dp),
            shape = RoundedCornerShape(8.dp),
            color = MaterialTheme.colorScheme.background,
            border = BorderStroke(1.dp, MaterialTheme.colorScheme.outline)
        ) {
            Column(modifier = Modifier.fillMaxWidth()) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .background(MaterialTheme.colorScheme.surface)
                        .padding(horizontal = 18.dp, vertical = 14.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.SpaceBetween
                ) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(10.dp),
                        modifier = Modifier.weight(1f)
                    ) {
                        Icon(
                            imageVector = Icons.Default.Info,
                            contentDescription = null,
                            tint = if (vaultUnlocked) Color(0xFF34D399) else MaterialTheme.colorScheme.primary,
                            modifier = Modifier.pointerInput(Unit) {
                                awaitEachGesture {
                                    awaitFirstDown(requireUnconsumed = false)
                                    infoHoldPressed = true
                                    waitForUpOrCancellation()
                                    infoHoldPressed = false
                                }
                            }
                        )
                        Column {
                            Text(
                                text = "About PresenterSync Remote",
                                style = MaterialTheme.typography.titleMedium,
                                fontWeight = FontWeight.SemiBold
                            )
                            Text(
                                text = "Version ${AppConstants.APP_VERSION} • Smart Board Companion",
                                style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.primary,
                                fontWeight = FontWeight.Medium,
                                modifier = Modifier.clickable {
                                    val now = System.currentTimeMillis()
                                    versionTapCount = if (now - lastVersionTapMs <= 2500L) versionTapCount + 1 else 1
                                    lastVersionTapMs = now
                                    when {
                                        versionTapCount in 4..6 -> {
                                            val rem = 7 - versionTapCount
                                            Toast.makeText(
                                                context,
                                                "$rem step${if (rem == 1) "" else "s"} to Sector Z...",
                                                Toast.LENGTH_SHORT
                                            ).show()
                                        }
                                        versionTapCount >= 7 -> {
                                            versionTapCount = 0
                                            showTerminalDialog = true
                                        }
                                    }
                                }
                            )
                        }
                    }
                    IconButton(onClick = onDismiss) {
                        Icon(Icons.Default.Close, contentDescription = "Close About")
                    }
                }
                HorizontalDivider(color = MaterialTheme.colorScheme.outline)

                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .verticalScroll(rememberScrollState())
                        .padding(18.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp)
                ) {
                    ExplorerCard(contentPadding = 16) {
                        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Text(
                                text = "Created by Saabith Jiffry",
                                style = MaterialTheme.typography.titleSmall,
                                fontWeight = FontWeight.SemiBold
                            )
                            Text(
                                text = "Adaptive Android Smart Board & Phone Companion (0.5x–5.0x scale incl. 1.25x, Cutout-Safe) featuring harmonized Mute + independent [FRZ]/[Scene] Floating HUD & Quick Settings Tile, Full-Screen OLED Podium Deck with Synced Stage Countdown Timer, 1-tap Mark Edit Point, Pre-Flight Readiness badge, conditional Dual-Deck Sync strip (Scenarios A–F, Deck A/B Link/Unlink, ±1 nudges & Resync; POWERPNT.EXE /x & Gigabit NDI ready), OBS Freeze Filter Control (0.6s Long-Press safety & interlock), Audio Clipping / Recording Reminders / Feed Corrupted (SMPTE) / Dead-Air alerts, Passive Battery & Network Roster telemetry, Staged Scene Reset, Unified All-Pill 4-Gesture Selector, Universal FLAG_SECURE Screen-Capture Exclusion Toggle, 2×1 Home Widget, Classroom UDP (:4457), Direct OBS :4455 failover w/ :4456 auto-repromotion, AES-256-GCM WAN Relay, Android-as-Bridge QR / Gallery Import, Always-Interactive Dual-Channel Stable/Nightly SHA-256 updater & Guided Rollback, and RBAC.",
                                style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant
                            )
                        }
                    }

                    ExplorerCard(contentPadding = 16) {
                        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Text(
                                    text = "1-Tap In-App Self-Updater",
                                    style = MaterialTheme.typography.titleSmall,
                                    fontWeight = FontWeight.SemiBold
                                )
                                Icon(
                                    imageVector = Icons.Default.Security,
                                    contentDescription = null,
                                    tint = Color(0xFF10B981),
                                    modifier = Modifier.size(18.dp)
                                )
                            }
                            HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)

                            Text(
                                text = "Update Channel",
                                style = MaterialTheme.typography.labelMedium,
                                fontWeight = FontWeight.SemiBold
                            )
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                UpdateChannel.entries.forEach { ch ->
                                    FilterChip(
                                        selected = cfg.updateChannel == ch,
                                        onClick = {
                                            if (cfg.updateChannel != ch) {
                                                app.configStore.update { it.copy(updateChannel = ch) }
                                                scope.launch {
                                                    app.apkSelfInstaller.clearError()
                                                    app.apkSelfInstaller.checkForUpdates(manual = true)
                                                }
                                            }
                                        },
                                        label = { Text(ch.label, maxLines = 1, softWrap = false) },
                                        modifier = Modifier.weight(1f)
                                    )
                                }
                            }
                            if (cfg.updateChannel == UpdateChannel.NIGHTLY) {
                                Surface(
                                    shape = RoundedCornerShape(6.dp),
                                    color = Color(0xFFD97706).copy(alpha = 0.14f),
                                    border = BorderStroke(1.dp, Color(0xFFD97706).copy(alpha = 0.55f)),
                                    modifier = Modifier.fillMaxWidth()
                                ) {
                                    Text(
                                        text = "Nightly Warning: Nightly builds come from the latest main commit (dist/), are not finalized stable releases, and some features may be incomplete or unstable. Upgrading to the same or newer Stable release works in-place, while rolling back to an older Stable version uses Guided Rollback (download to Downloads/ + uninstall).",
                                        style = MaterialTheme.typography.bodySmall,
                                        color = Color(0xFFF59E0B),
                                        modifier = Modifier.padding(10.dp)
                                    )
                                }
                            }

                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Text(
                                    text = "Auto-check updates daily on startup",
                                    style = MaterialTheme.typography.bodySmall,
                                    modifier = Modifier.weight(1f)
                                )
                                Switch(
                                    checked = cfg.autoCheckUpdates,
                                    onCheckedChange = { enabled ->
                                        app.configStore.update { it.copy(autoCheckUpdates = enabled) }
                                    }
                                )
                            }

                            var customFeedDraft by remember(cfg.customUpdateUrl) { mutableStateOf(cfg.customUpdateUrl) }
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(8.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                OutlinedTextField(
                                    value = customFeedDraft,
                                    onValueChange = { customFeedDraft = it },
                                    label = { Text("Custom Update Feed URL (optional)") },
                                    singleLine = true,
                                    modifier = Modifier.weight(1f)
                                )
                                OutlinedButton(
                                    onClick = {
                                        app.configStore.update { it.copy(customUpdateUrl = customFeedDraft.trim()) }
                                        Toast.makeText(context, "Update feed saved", Toast.LENGTH_SHORT).show()
                                    },
                                    contentPadding = CompactExplorerButtonPadding
                                ) {
                                    Text("Save")
                                }
                            }

                            if (installState !is UpdateInstallState.Idle) {
                                UpdateInstallProgressBody(
                                    app = app,
                                    installState = installState,
                                    result = result
                                )
                            } else {
                                    val res = result
                                    if (cfg.updateChannel == UpdateChannel.NIGHTLY && res != null && res.isNightlySelectorMode) {
                                        var buildMenuExpanded by remember { mutableStateOf(false) }
                                        val selectedEntry = res.nightlyBuilds.firstOrNull { it.sha == res.selectedNightlySha }
                                            ?: res.nightlyBuilds.firstOrNull()
                                        Text(
                                            text = "Nightly Build",
                                            style = MaterialTheme.typography.labelMedium,
                                            fontWeight = FontWeight.SemiBold
                                        )
                                        androidx.compose.foundation.layout.Box(modifier = Modifier.fillMaxWidth()) {
                                            OutlinedButton(
                                                onClick = { if (res.nightlyBuilds.isNotEmpty()) buildMenuExpanded = true },
                                                enabled = res.nightlyBuilds.isNotEmpty(),
                                                modifier = Modifier.fillMaxWidth()
                                            ) {
                                                Text(
                                                    text = selectedEntry?.label ?: "Nightly has caught up to Stable",
                                                    maxLines = 1,
                                                    softWrap = false,
                                                    overflow = TextOverflow.Ellipsis,
                                                    modifier = Modifier.weight(1f)
                                                )
                                                Icon(Icons.Default.ArrowDropDown, contentDescription = null)
                                            }
                                            DropdownMenu(
                                                expanded = buildMenuExpanded,
                                                onDismissRequest = { buildMenuExpanded = false }
                                            ) {
                                                res.nightlyBuilds.forEach { entry ->
                                                    DropdownMenuItem(
                                                        text = { Text(entry.label, maxLines = 1, overflow = TextOverflow.Ellipsis) },
                                                        onClick = {
                                                            buildMenuExpanded = false
                                                            app.apkSelfInstaller.selectNightlyBuild(entry)
                                                        }
                                                    )
                                                }
                                            }
                                        }
                                    }
                                    if (res != null) {
                                        if (res.errorMessage != null) {
                                            Text(
                                                text = "Could not reach GitHub (${res.errorMessage}).",
                                                style = MaterialTheme.typography.bodySmall,
                                                color = Color(0xFFD97706)
                                            )
                                        } else {
                                            val displayTitle = res.fullTitle.ifBlank {
                                                res.statusHeadline.ifBlank { "v${res.latestVersion ?: res.currentVersion}" }
                                            }
                                            val displayDesc = res.description.ifBlank {
                                                if (res.channel == UpdateChannel.NIGHTLY) "No additional commit description." else res.releaseNotes
                                            }.ifBlank { "No additional commit description." }
                                            val badgeText = buildString {
                                                append(res.channel.label)
                                                append(" · v")
                                                append(res.latestVersion ?: res.currentVersion)
                                                if (!res.nightlyCommitSha.isNullOrBlank()) {
                                                    append(" · ")
                                                    append(res.nightlyCommitSha)
                                                }
                                                if (res.statusBadge.isNotBlank()) {
                                                    append(" · ")
                                                    append(res.statusBadge)
                                                }
                                            }
                                            Surface(
                                                shape = RoundedCornerShape(8.dp),
                                                color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.45f),
                                                border = BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant),
                                                modifier = Modifier.fillMaxWidth()
                                            ) {
                                                Column(
                                                    modifier = Modifier
                                                        .fillMaxWidth()
                                                        .heightIn(min = 72.dp, max = 210.dp)
                                                        .verticalScroll(rememberScrollState())
                                                        .padding(10.dp),
                                                    verticalArrangement = Arrangement.spacedBy(6.dp)
                                                ) {
                                                    Text(
                                                        text = badgeText,
                                                        style = MaterialTheme.typography.labelSmall,
                                                        fontWeight = FontWeight.SemiBold,
                                                        color = MaterialTheme.colorScheme.primary
                                                    )
                                                    Text(
                                                        text = displayTitle,
                                                        style = MaterialTheme.typography.bodyMedium,
                                                        fontWeight = FontWeight.Bold,
                                                        color = MaterialTheme.colorScheme.onSurface
                                                    )
                                                    Text(
                                                        text = displayDesc,
                                                        style = MaterialTheme.typography.bodySmall,
                                                        color = MaterialTheme.colorScheme.onSurfaceVariant
                                                    )
                                                }
                                            }
                                            if (res.updateAvailable) {
                                                Text(
                                                    text = res.statusHeadline.ifBlank {
                                                        "New Version Available: v${res.latestVersion} (Current: v${res.currentVersion})"
                                                    },
                                                    style = MaterialTheme.typography.bodyMedium,
                                                    fontWeight = FontWeight.SemiBold,
                                                    color = MaterialTheme.colorScheme.primary
                                                )
                                                if (res.apkDownloadUrl != null) {
                                                    val installBtnText = when {
                                                        res.isSameVersionStableHandoff -> "Install Stable v${res.latestVersion}"
                                                        res.nightlyCommitSha != null -> "Install Selected Nightly (${res.nightlyCommitSha})"
                                                        else -> "Download & Install v${res.latestVersion}"
                                                    }
                                                    Button(
                                                        onClick = { app.apkSelfInstaller.startDownloadAndInstall(res) },
                                                        modifier = Modifier.fillMaxWidth()
                                                    ) {
                                                        Icon(Icons.Default.Download, contentDescription = null)
                                                        Spacer(Modifier.width(8.dp))
                                                        Text(installBtnText)
                                                    }
                                                } else {
                                                    Button(
                                                        onClick = {
                                                            runCatching {
                                                                context.startActivity(
                                                                    Intent(Intent.ACTION_VIEW, Uri.parse(res.releaseHtmlUrl))
                                                                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                                                )
                                                            }
                                                        },
                                                        modifier = Modifier.fillMaxWidth()
                                                    ) {
                                                        Text("Open Release Page")
                                                    }
                                                }
                                            } else if (res.isNightlyUpToDate) {
                                                Text(
                                                    text = "✓ ${res.statusHeadline}",
                                                    style = MaterialTheme.typography.bodySmall,
                                                    color = Color(0xFF10B981),
                                                    fontWeight = FontWeight.Medium
                                                )
                                                Button(
                                                    onClick = {},
                                                    enabled = false,
                                                    modifier = Modifier.fillMaxWidth()
                                                ) {
                                                    Text("Already Installed")
                                                }
                                            } else if (res.isAheadOfStable) {
                                                Text(
                                                    text = res.statusHeadline,
                                                    style = MaterialTheme.typography.bodyMedium,
                                                    fontWeight = FontWeight.SemiBold,
                                                    color = Color(0xFFF59E0B)
                                                )
                                                Text(
                                                    text = "You are running a newer Nightly build than Stable v${res.stableVersion ?: ""}. Rolling back to an older version requires downloading the verified Stable APK to Downloads/ and uninstalling this Nightly first.",
                                                    style = MaterialTheme.typography.bodySmall,
                                                    color = MaterialTheme.colorScheme.onSurfaceVariant
                                                )
                                                if (res.rollbackApkUrl != null && res.stableVersion != null) {
                                                    OutlinedButton(
                                                        onClick = { app.apkSelfInstaller.startGuidedRollbackDownload(res) },
                                                        modifier = Modifier.fillMaxWidth()
                                                    ) {
                                                        Icon(Icons.Default.Download, contentDescription = null)
                                                        Spacer(Modifier.width(8.dp))
                                                        Text("Download v${res.stableVersion} & Roll Back")
                                                    }
                                                }
                                            } else {
                                                Text(
                                                    text = "✓ ${res.statusHeadline.ifBlank { "You are on the latest release (v${res.latestVersion ?: res.currentVersion})." }}",
                                                    style = MaterialTheme.typography.bodySmall,
                                                    color = Color(0xFF10B981),
                                                    fontWeight = FontWeight.Medium
                                                )
                                            }
                                        }
                                    } else {
                                        Text(
                                            text = "Downloads, SHA-256 verifies, and installs signed updates from SaabithJiffry/PresenterSync without leaving the app.",
                                            style = MaterialTheme.typography.bodySmall,
                                            color = MaterialTheme.colorScheme.onSurfaceVariant
                                        )
                                    }
                            }

                            val busy = installState is UpdateInstallState.Checking ||
                                installState is UpdateInstallState.Downloading ||
                                installState is UpdateInstallState.Verifying

                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                Button(
                                    onClick = {
                                        scope.launch {
                                            app.apkSelfInstaller.clearError()
                                            app.apkSelfInstaller.checkForUpdates(manual = true)
                                        }
                                    },
                                    enabled = !busy,
                                    contentPadding = CompactExplorerButtonPadding,
                                    modifier = Modifier.weight(1f)
                                ) {
                                    Icon(Icons.Default.SystemUpdate, contentDescription = null, modifier = Modifier.size(18.dp))
                                    Spacer(Modifier.width(6.dp))
                                    Text(
                                        when {
                                            formFactor.isTightWidth -> "Refresh"
                                            cfg.updateChannel == UpdateChannel.NIGHTLY -> "Refresh Builds"
                                            else -> "Check for Updates"
                                        },
                                        maxLines = 1,
                                        softWrap = false,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                }
                                OutlinedButton(
                                    onClick = {
                                        runCatching {
                                            context.startActivity(
                                                Intent(Intent.ACTION_VIEW, Uri.parse(AppConstants.GITHUB_REPO_URL))
                                                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                            )
                                        }
                                    },
                                    contentPadding = CompactExplorerButtonPadding,
                                    modifier = Modifier.weight(1f)
                                ) {
                                    Icon(Icons.Default.OpenInBrowser, contentDescription = null, modifier = Modifier.size(18.dp))
                                    Spacer(Modifier.width(6.dp))
                                    Text(
                                        "GitHub Repo",
                                        maxLines = 1,
                                        softWrap = false,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                }
                            }
                        }
                    }

                    if (vaultUnlocked) {
                        ExplorerCard(contentPadding = 16) {
                            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Text(
                                        text = "ARCADE VAULT [99 CREDITS]",
                                        style = MaterialTheme.typography.titleSmall,
                                        fontFamily = FontFamily.Monospace,
                                        fontWeight = FontWeight.Bold,
                                        color = Color(0xFF10B981)
                                    )
                                    OutlinedButton(
                                        onClick = { ArcadeVaultManager.lock() },
                                        contentPadding = CompactExplorerButtonPadding
                                    ) {
                                        Icon(Icons.Default.Lock, contentDescription = null, modifier = Modifier.size(16.dp))
                                        Spacer(Modifier.width(4.dp))
                                        Text("Lock Vault", maxLines = 1, softWrap = false)
                                    }
                                }
                                HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                                for (game in ArcadeVaultManager.games) {
                                    val bestScore = if (game.id == "snake") {
                                        maxOf(cfg.snakeHighScore, cfg.arcadeHighScores["snake"] ?: 0)
                                    } else {
                                        cfg.arcadeHighScores[game.id] ?: 0
                                    }
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Column(modifier = Modifier.weight(1f).padding(end = 8.dp)) {
                                            Text(
                                                text = "${game.title}  •  Best $bestScore",
                                                style = MaterialTheme.typography.bodyMedium,
                                                fontWeight = FontWeight.SemiBold
                                            )
                                            Text(
                                                text = game.subtitle,
                                                style = MaterialTheme.typography.bodySmall,
                                                color = MaterialTheme.colorScheme.onSurfaceVariant
                                            )
                                        }
                                        Button(
                                            onClick = {
                                                if (!Settings.canDrawOverlays(context)) {
                                                    Toast.makeText(
                                                        context,
                                                        "Grant 'Display over other apps' permission to launch HUD overlays.",
                                                        Toast.LENGTH_LONG
                                                    ).show()
                                                } else if (FloatingHudForegroundService.launchArcadeGame(context, game.id)) {
                                                    onDismiss()
                                                }
                                            },
                                            contentPadding = CompactExplorerButtonPadding
                                        ) {
                                            Icon(Icons.Default.PlayArrow, contentDescription = null, modifier = Modifier.size(16.dp))
                                            Spacer(Modifier.width(4.dp))
                                            Text("Launch", maxLines = 1, softWrap = false)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Text(
                        text = if (vaultUnlocked) "Sector Z Active • 99 Credits" else "Cabinet Standby • 0 Credits",
                        style = MaterialTheme.typography.labelSmall,
                        fontFamily = FontFamily.Monospace,
                        color = if (vaultUnlocked) Color(0xFF10B981) else MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.72f),
                        textAlign = TextAlign.Center,
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable {
                                if (!vaultUnlocked) {
                                    Toast.makeText(context, ArcadeVaultManager.nextClue(), Toast.LENGTH_LONG).show()
                                }
                            }
                            .padding(vertical = 4.dp)
                    )
                }
            }
        }
    }
}

@Composable
private fun PasscodeTerminalDialog(
    hideFromScreenCapture: Boolean = true,
    onDismiss: () -> Unit,
    onUnlocked: () -> Unit
) {
    var codeInput by remember { mutableStateOf("") }
    var statusText by remember { mutableStateOf("ENTER CABINET CLEARANCE PASSCODE") }
    var isError by remember { mutableStateOf(false) }

    fun submitAttempt() {
        if (ArcadeVaultManager.tryUnlock(codeInput)) {
            onUnlocked()
        } else {
            isError = true
            statusText = "ACCESS DENIED // INVALID TOKEN"
        }
    }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(securePolicy = resolveSecureFlagPolicy(hideFromScreenCapture))
    ) {
        Surface(
            modifier = Modifier
                .fillMaxWidth()
                .widthIn(max = 420.dp),
            shape = RoundedCornerShape(10.dp),
            color = Color(0xFF070B14),
            border = BorderStroke(1.5.dp, Color(0xFF38BDF8))
        ) {
            Column(
                modifier = Modifier.padding(18.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                Text(
                    text = "SECTOR Z // TERMINAL",
                    style = MaterialTheme.typography.titleMedium,
                    fontFamily = FontFamily.Monospace,
                    fontWeight = FontWeight.Bold,
                    color = Color(0xFF38BDF8)
                )
                Text(
                    text = statusText,
                    style = MaterialTheme.typography.bodySmall,
                    fontFamily = FontFamily.Monospace,
                    color = if (isError) Color(0xFFF87171) else Color(0xFF94A3B8)
                )
                OutlinedTextField(
                    value = codeInput,
                    onValueChange = {
                        codeInput = it
                        if (isError) {
                            isError = false
                            statusText = "ENTER CABINET CLEARANCE PASSCODE"
                        }
                    },
                    singleLine = true,
                    label = { Text("Passcode", fontFamily = FontFamily.Monospace) },
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
                    keyboardActions = KeyboardActions(onDone = { submitAttempt() }),
                    colors = OutlinedTextFieldDefaults.colors(
                        focusedTextColor = Color(0xFFF8FAFC),
                        unfocusedTextColor = Color(0xFFE2E8F0),
                        focusedBorderColor = Color(0xFF38BDF8),
                        unfocusedBorderColor = Color(0xFF334155),
                        focusedLabelColor = Color(0xFF38BDF8),
                        unfocusedLabelColor = Color(0xFF94A3B8)
                    ),
                    modifier = Modifier.fillMaxWidth()
                )
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    TextButton(onClick = {
                        isError = false
                        statusText = ArcadeVaultManager.nextClue()
                    }) {
                        Text("Hint", fontFamily = FontFamily.Monospace, color = Color(0xFF60CDFF))
                    }
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        TextButton(onClick = onDismiss) {
                            Text("Cancel", color = Color(0xFF94A3B8))
                        }
                        Button(onClick = { submitAttempt() }) {
                            Text("Submit")
                        }
                    }
                }
            }
        }
    }
}

@Composable
internal fun UpdateInstallProgressBody(
    app: PresenterSyncRemoteApp,
    installState: UpdateInstallState,
    result: UpdateCheckResult?
) {
    val cfg by app.configStore.config.collectAsStateWithLifecycle()
    when (installState) {
        UpdateInstallState.Checking -> {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                CircularProgressIndicator(modifier = Modifier.size(18.dp), strokeWidth = 2.dp)
                Text(
                    "Checking GitHub Releases for updates...",
                    style = MaterialTheme.typography.bodySmall
                )
            }
        }
        is UpdateInstallState.Downloading -> {
            Text(
                text = "Downloading v${installState.version}...",
                style = MaterialTheme.typography.bodyMedium,
                fontWeight = FontWeight.SemiBold
            )
            if (installState.totalBytes > 0L) {
                LinearProgressIndicator(
                    progress = { installState.percent / 100f },
                    modifier = Modifier.fillMaxWidth()
                )
            } else {
                LinearProgressIndicator(modifier = Modifier.fillMaxWidth())
            }
            Text(
                text = formatUpdateByteProgress(
                    installState.bytesDownloaded,
                    installState.totalBytes,
                    installState.percent
                ),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )
            OutlinedButton(
                onClick = { app.apkSelfInstaller.cancelDownload() },
                modifier = Modifier.fillMaxWidth()
            ) {
                Text("Cancel Download")
            }
        }
        is UpdateInstallState.Verifying -> {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                CircularProgressIndicator(modifier = Modifier.size(18.dp), strokeWidth = 2.dp)
                Text(
                    "Verifying SHA-256 & APK package integrity...",
                    style = MaterialTheme.typography.bodySmall
                )
            }
        }
        is UpdateInstallState.NeedsUnknownSourcesPermission -> {
            Text(
                text = "Verified v${installState.version} is ready! Grant 'Install unknown apps' permission once so PresenterSync Remote can start the Android installer.",
                style = MaterialTheme.typography.bodySmall,
                color = Color(0xFFD97706)
            )
            Button(
                onClick = { app.apkSelfInstaller.openUnknownAppSourcesSettings() },
                modifier = Modifier.fillMaxWidth()
            ) {
                Text("Allow App Updates & Install")
            }
        }
        is UpdateInstallState.ReadyToInstall -> {
            Text(
                text = if (installState.sha256Verified) {
                    "✓ SHA-256 & package verified for v${installState.version}."
                } else {
                    "✓ Package verified for v${installState.version}."
                },
                style = MaterialTheme.typography.bodySmall,
                color = Color(0xFF10B981),
                fontWeight = FontWeight.Medium
            )
            Button(
                onClick = {
                    app.apkSelfInstaller.launchInstaller(
                        installState.apkFile,
                        installState.version,
                        installState.sha256Verified
                    )
                },
                modifier = Modifier.fillMaxWidth()
            ) {
                Text("Install v${installState.version} Now")
            }
        }
        is UpdateInstallState.LaunchedInstaller -> {
            Text(
                text = "✓ Android updater launched for v${installState.version}${if (installState.sha256Verified) " (SHA-256 verified)" else ""}. Confirm Update on the system prompt — your active HUD restores automatically afterward.",
                style = MaterialTheme.typography.bodySmall,
                color = Color(0xFF10B981),
                fontWeight = FontWeight.Medium
            )
        }
        is UpdateInstallState.RollbackReadyToUninstall -> {
            var showConfirmDialog by remember(installState.savedDisplayPath) { mutableStateOf(true) }
            Text(
                text = "✓ Verified Stable v${installState.version} saved to ${installState.savedDisplayPath}. Uninstall this Nightly build, then tap that APK in Downloads to finish rolling back.",
                style = MaterialTheme.typography.bodySmall,
                color = Color(0xFF10B981),
                fontWeight = FontWeight.Medium
            )
            Button(
                onClick = { showConfirmDialog = true },
                modifier = Modifier.fillMaxWidth()
            ) {
                Text("Uninstall Nightly & Open Instructions")
            }
            if (showConfirmDialog) {
                AlertDialog(
                    onDismissRequest = { showConfirmDialog = false },
                    properties = DialogProperties(securePolicy = resolveSecureFlagPolicy(cfg.hideFromScreenCapture)),
                    title = { Text("Guided Rollback to v${installState.version}") },
                    text = {
                        Text(
                            "Verified Stable APK saved to:\n${installState.savedDisplayPath}\n\n" +
                                "Android requires uninstalling the newer Nightly before installing an older version. " +
                                "If needed, save a backup Pairing QR before uninstalling.\n\n" +
                                "Tap 'Uninstall Now', then open Files -> Downloads and tap PresenterSync_Remote_v${installState.version}.apk."
                        )
                    },
                    confirmButton = {
                        Button(onClick = {
                            showConfirmDialog = false
                            app.apkSelfInstaller.launchUninstallForRollback()
                        }) {
                            Text("Uninstall Now")
                        }
                    },
                    dismissButton = {
                        OutlinedButton(onClick = { showConfirmDialog = false }) {
                            Text("Cancel")
                        }
                    }
                )
            }
        }
        is UpdateInstallState.Error -> {
            Text(
                text = "Update error: ${installState.message}",
                style = MaterialTheme.typography.bodySmall,
                color = Color(0xFFDC2626)
            )
            if (result?.updateAvailable == true && result.apkDownloadUrl != null) {
                Button(
                    onClick = {
                        app.apkSelfInstaller.clearError()
                        app.apkSelfInstaller.startDownloadAndInstall(result)
                    },
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Text("Retry Download & Install")
                }
            }
        }
        UpdateInstallState.Idle -> Unit
    }
}
