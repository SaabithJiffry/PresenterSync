package com.saabithjiffry.presentersync.remote.network

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.os.SystemClock
import android.util.Log
import com.saabithjiffry.presentersync.remote.config.AppConstants
import com.saabithjiffry.presentersync.remote.config.HudColorPalettes
import com.saabithjiffry.presentersync.remote.config.NetworkMode
import com.saabithjiffry.presentersync.remote.config.ParsedConnectionPayload
import com.saabithjiffry.presentersync.remote.config.RemoteConfig
import com.saabithjiffry.presentersync.remote.config.RemoteConfigStore
import com.saabithjiffry.presentersync.remote.util.DiagnosticLogger
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineExceptionHandler
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import org.json.JSONObject
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicLong
import java.util.concurrent.atomic.AtomicReference

enum class ConnStatus {
    SEARCHING,
    CONNECTED,
    AUTH_FAILED,
    MIC_ERROR
}

enum class ChannelType {
    NONE,
    HOST_BRIDGE,
    DIRECT_OBS,
    WAN_RELAY
}

typealias ConnectionChannel = ChannelType

data class PresenterTimerState(
    val timerState: String = "stopped",
    val timerRemainingSec: Int = 600,
    val timerPresetSec: Int = 600
)

data class ConnectionUiState(
    val connected: Boolean = false,
    val connStatus: ConnStatus = ConnStatus.SEARCHING,
    val activeHost: String = "",
    val usingRelayFallback: Boolean = false,
    val usingRelay: Boolean = false,
    val usingBridge: Boolean = false,
    val usingDirectObsFallback: Boolean = false,
    val studioModeActive: Boolean = false,
    val previewScene: String = "",
    val previousProgramScene: String = "",
    val isMuted: Boolean = false,
    val serviceRunning: Boolean = false,
    val recState: Int = 0,
    val recSeconds: Int = 0,
    val recSourceTag: String = "",
    val streamState: Int = 0,
    val vcamActive: Boolean = false,
    val unreadChatCount: Int = 0,
    val streamDropWarn: Boolean = false,
    val voiceWhileMuted: Boolean = false,
    val osMicMutedDrift: Boolean = false,
    val lowDiskWarnLevel: Int = 0,
    val lowDiskMb: Int = -1,
    val deadMicWarn: Boolean = false,
    val micNoSignalState: String = "ok",
    val micNoSignalSinceMs: Long = 0L,
    val audioClippingWarn: Boolean = false,
    val recReminderState: String = "none",
    val recStallWarn: Boolean = false,
    val encoderOverloadWarn: Boolean = false,
    val obsCrashedRecWarn: Boolean = false,
    val activeScene: String = "Scene",
    val scenes: List<String> = emptyList(),
    val quickNudges: List<String> = emptyList(),
    val isStandby: Boolean = false,
    val isPanic: Boolean = false,
    val panicUnmuteLocked: Boolean = false,
    val standbyScene: String = "BRB",
    val timerState: String = "stopped",
    val timerRemainingSec: Int = 600,
    val timerPresetSec: Int = 600,
    val stageTimerState: String = "idle",
    val stageTimerRemainingMs: Long = 600_000L,
    val stageTimerDurationMs: Long = 600_000L,
    val stageTimerUpdatedEpochMs: Long = 0L,
    val stageTimerLabel: String = "",
    val stageTimerShowOvertime: Boolean = true,
    val preflightOverall: String = "ready",
    val preflightIssueCount: Int = 0,
    val preflightTopIssue: String = "",
    val slideIndex: Int = 0,
    val slideTotal: Int = 0,
    val slideTitle: String = "",
    val slideNotes: String = "",
    val dualDeckEnabled: Boolean = false,
    val dualDeckLinked: Boolean = true,
    val dualDeckLabelA: String = "Deck A",
    val dualDeckLabelB: String = "Deck B",
    val dualDeckSlideA: Int = 0,
    val dualDeckSlideB: Int = 0,
    val remoteRole: String = "Presenter",
    val lastActionActor: String = "",
    val directObsAllowed: Boolean = true,
    val lastNudgeMessage: String = "",
    val lastNudgeSender: String = "",
    val lastNudgeId: String = "",
    val lastNudgeUrgency: String = "whisper",
    val lastNudgeRequiresAck: Boolean = false,
    val sceneFreezeState: String = "ok",
    val sceneFreezeSource: String = "",
    val sceneFreezeReason: String = "",
    val sceneFreezeSinceMs: Long = 0L,
    val freezeFilterAvailable: Boolean = false,
    val freezeFilterEnabled: Boolean = false,
    val freezeFilterSource: String = "",
    val freezeFilterName: String = "",
    val hostAppVersion: String = "",
    val versionMismatchDismissedKey: String = ""
) {
    val currentSceneName: String
        get() = activeScene

    val previewSceneName: String
        get() = previewScene

    val channelType: ChannelType
        get() = when {
            !connected -> ChannelType.NONE
            usingBridge -> ChannelType.HOST_BRIDGE
            usingRelay || usingRelayFallback -> ChannelType.WAN_RELAY
            else -> ChannelType.DIRECT_OBS
        }

    val transportName: String
        get() = when {
            usingBridge -> "Host Bridge"
            usingRelay || usingRelayFallback -> "WAN Relay"
            usingDirectObsFallback -> "Direct OBS Fallback"
            else -> "OBS WebSocket"
        }

    val isRecordingActive: Boolean
        get() = recState == 1 || recState == 2

    val isTallyOnly: Boolean
        get() = remoteRole.equals("Tally-Only", ignoreCase = true) ||
            remoteRole.equals("Tally", ignoreCase = true)

    val isDirector: Boolean
        get() = remoteRole.equals("Director", ignoreCase = true)

    val canControlObs: Boolean
        get() = !isTallyOnly

    val normalizedHostVersion: String
        get() = normalizeSemVer(hostAppVersion)

    val versionMismatchPairKey: String
        get() {
            val h = normalizedHostVersion
            val l = normalizeSemVer(AppConstants.APP_VERSION)
            return if (h.isNotEmpty() && l.isNotEmpty()) "$h|$l" else ""
        }

    val hasVersionMismatch: Boolean
        get() {
            val h = normalizedHostVersion
            val l = normalizeSemVer(AppConstants.APP_VERSION)
            return h.isNotEmpty() && l.isNotEmpty() && h != l && versionMismatchDismissedKey != "$h|$l"
        }

    companion object {
        fun normalizeSemVer(raw: String): String {
            val clean = raw.trim().removePrefix("v").removePrefix("V").substringBefore('-').substringBefore('+')
            if (clean.isEmpty()) return ""
            val parts = clean.split('.')
            val maj = parts.getOrNull(0)?.trim()?.toIntOrNull() ?: return ""
            val min = parts.getOrNull(1)?.trim()?.toIntOrNull() ?: 0
            val pat = parts.getOrNull(2)?.trim()?.toIntOrNull() ?: 0
            return "${maj.coerceAtLeast(0)}.${min.coerceAtLeast(0)}.${pat.coerceAtLeast(0)}"
        }
    }

    fun formattedRecElapsed(): String {
        val total = recSeconds.coerceAtLeast(0)
        val hrs = total / 3600
        val mins = (total % 3600) / 60
        val secs = total % 60
        return if (hrs > 0) String.format("%d:%02d:%02d", hrs, mins, secs)
        else String.format("%02d:%02d", mins, secs)
    }

    fun formattedCountdown(): String {
        val neg = timerRemainingSec < 0
        val absSec = kotlin.math.abs(timerRemainingSec)
        val hrs = absSec / 3600
        val mins = (absSec % 3600) / 60
        val secs = absSec % 60
        val core = if (hrs > 0) String.format("%d:%02d:%02d", hrs, mins, secs)
        else String.format("%02d:%02d", mins, secs)
        return if (neg) "-$core" else core
    }
}

sealed interface RemoteEvent {
    data class MuteChanged(val isMuted: Boolean) : RemoteEvent
    data class ToastMessage(val message: String) : RemoteEvent
    data class StageNudge(
        val message: String,
        val sender: String,
        val accentHex: String = "F59E0B",
        val nudgeId: String = "",
        val urgency: String = "whisper",
        val requiresAck: Boolean = false
    ) : RemoteEvent
    data class FlashPill(val durationMs: Long = 1200L) : RemoteEvent
    data object VoiceWhileMutedAlert : RemoteEvent
    data object CloseRemoteRequested : RemoteEvent
}

class ConnectionManager(
    private val context: Context,
    private val configStore: RemoteConfigStore,
    private val clockMs: () -> Long = { SystemClock.elapsedRealtime() }
) {
    private val scopeExceptionHandler = CoroutineExceptionHandler { _, throwable ->
        if (throwable !is CancellationException) {
            DiagnosticLogger.logIssue(
                "ERROR",
                "ConnectionManager",
                throwable.message ?: throwable.javaClass.simpleName,
                throwable.stackTraceToString().take(400)
            )
        }
    }
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO + scopeExceptionHandler)
    private val pendingObsReenableItems = AtomicReference<List<ObsWebSocketClient.ReenableSceneItem>>(emptyList())
    private val mdnsResolver = MdnsResolver(context)

    private val httpClient: OkHttpClient = OkHttpClient.Builder()
        .connectTimeout(AppConstants.WS_CONNECT_TIMEOUT_MS, TimeUnit.MILLISECONDS)
        .readTimeout(0, TimeUnit.MILLISECONDS)
        .pingInterval(20, TimeUnit.SECONDS)
        .build()

    val sharedHttpClient: OkHttpClient
        get() = httpClient

    private val _uiState = MutableStateFlow(
        ConnectionUiState(
            isMuted = configStore.current.isMuted,
            directObsAllowed = configStore.current.directObsFallbackAllowed
        )
    )
    val uiState: StateFlow<ConnectionUiState> = _uiState.asStateFlow()

    private val _events = MutableSharedFlow<RemoteEvent>(extraBufferCapacity = 32)
    val events: SharedFlow<RemoteEvent> = _events.asSharedFlow()

    private val generation = AtomicInteger(0)
    private var bridgeClient: HostBridgeClient? = null
    private var obsClient: ObsWebSocketClient? = null
    private var relayClient: RelayClient? = null
    private var connectLoopJob: Job? = null
    private var heartbeatJob: Job? = null
    private var pongWatchdogJob: Job? = null
    private var recTickerJob: Job? = null
    private var presenterTimerJob: Job? = null
    private var networkDebounceJob: Job? = null
    private var lanRepromoteJob: Job? = null
    private var optimisticReconcileJob: Job? = null
    @Volatile
    private var optimisticPending: Boolean = false
    private var networkCallbackRegistered = false
    @Volatile
    internal var lastRxAtMs: Long = -1L
        private set
    private val rxSeq = AtomicLong(0L)
    @Volatile
    private var lastWakeReconnectAtMs: Long = Long.MIN_VALUE
    @Volatile
    private var reconnectAttempt: Int = 0
    internal var pongTimeoutMs: Long = PONG_TIMEOUT_MS
    internal var wakeStalenessMs: Long = WAKE_STALENESS_MS
    internal var bridgeConnectTimeoutMs: Long = BRIDGE_CONNECT_TIMEOUT_MS
    internal var obsHandshakeTimeoutMs: Long = OBS_HANDSHAKE_TIMEOUT_MS
    internal var relayHandshakeTimeoutMs: Long = RELAY_HANDSHAKE_TIMEOUT_MS
    internal var reconnectBaseDelayMs: Long = AppConstants.RECONNECT_DELAY_MS
    internal var maxReconnectBackoffMs: Long = MAX_RECONNECT_BACKOFF_MS
    internal var optimisticReconcileDelayMs: Long = OPTIMISTIC_RECONCILE_DELAY_MS
    internal var discoverPortOverride: Int = AppConstants.DEFAULT_DISCOVERY_PORT
    internal var failoverBudgetMs: Long = AppConstants.LAN_FAILOVER_DEADLINE_MS
    internal var repromoteIntervalMs: Long = BRIDGE_REPROMOTE_INTERVAL_MS
    internal var requiredRepromoteProbes: Int = FailoverPolicy.REPROMOTE_REQUIRED_CONSECUTIVE_PROBES
    internal var enableBridgePortSweep: Boolean = true
    @Volatile
    private var consecutiveHealthyRepromoteProbes: Int = 0
    @Volatile
    private var pendingFallbackReconcile: JSONObject? = null
    @Volatile
    private var recAnchorSec: Int = 0
    @Volatile
    private var recAnchorClockMs: Long = 0L
    @Volatile
    private var timerAnchorRemSec: Int = 600
    @Volatile
    private var timerAnchorClockMs: Long = 0L

    internal data class LocalStandbySnapshot(
        val previousScene: String,
        val wasMuted: Boolean,
        val recWasActive: Boolean = false
    )

    @Volatile
    internal var localStandbySnapshot: LocalStandbySnapshot? = null

    private val connectivityManager = runCatching {
        context.applicationContext.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
    }.getOrNull()

    private fun logInfo(msg: String) {
        runCatching { Log.i("PresenterSync", msg) }
    }

    private fun logWarn(msg: String) {
        runCatching { Log.w("PresenterSync", msg) }
    }

    internal fun markRxActivity() {
        lastRxAtMs = clockMs()
        rxSeq.incrementAndGet()
        pongWatchdogJob?.cancel()
        pongWatchdogJob = null
    }

    private val networkCallback = object : ConnectivityManager.NetworkCallback() {
        override fun onAvailable(network: Network) {
            scheduleNetworkReconnect()
        }

        override fun onLost(network: Network) {
            scheduleNetworkReconnect()
        }

        override fun onCapabilitiesChanged(network: Network, networkCapabilities: NetworkCapabilities) {
            val st = _uiState.value
            if (st.serviceRunning && !st.connected && st.connStatus != ConnStatus.AUTH_FAILED) {
                scheduleNetworkReconnect()
            }
        }
    }

    private fun scheduleNetworkReconnect() {
        val st = _uiState.value
        if (!st.serviceRunning || st.connStatus == ConnStatus.AUTH_FAILED) return
        networkDebounceJob?.cancel()
        networkDebounceJob = scope.launch {
            delay(350L)
            onScreenWakeOrNetworkChanged()
        }
    }

    fun onScreenWakeOrNetworkChanged() {
        val st = _uiState.value
        if (!st.serviceRunning || st.connStatus == ConnStatus.AUTH_FAILED) return
        if (st.usingRelayFallback) {
            val activeGen = generation.get()
            scope.launch { checkAndPromoteLanIfHealthy(activeGen) }
        }
        val nowMs = clockMs()
        if (!st.connected) {
            val recentWakeReconnect = connectLoopJob?.isActive == true &&
                lastWakeReconnectAtMs != Long.MIN_VALUE &&
                (nowMs - lastWakeReconnectAtMs) in 0L until 800L
            if (!recentWakeReconnect) {
                lastWakeReconnectAtMs = nowMs
                reconnectNow()
            }
            return
        }
        if (FailoverPolicy.isWakeConnectionStale(lastRxAtMs, nowMs, wakeStalenessMs)) {
            logInfo("Screen wake / network change detected stale connection (idle=${nowMs - lastRxAtMs}ms > ${wakeStalenessMs}ms); forcing reconnectNow()")
            lastWakeReconnectAtMs = nowMs
            markSocketDeadAndClose()
            reconnectNow()
            return
        }
        sendPingWithPongWatchdog(generation.get())
        bridgeClient?.sendSyncRequest()
        if (st.usingDirectObsFallback && FailoverPolicy.hasBridgeCredentials(configStore.current)) {
            val activeGen = generation.get()
            scope.launch { checkAndPromoteLanIfHealthy(activeGen) }
        }
    }

    fun verifyOrReconnect() {
        onScreenWakeOrNetworkChanged()
    }

    suspend fun scanClassroomHosts(timeoutMs: Long = 900L): List<DiscoveredPublicHost> {
        return UdpHostDiscoveryClient.scanClassroomHosts(
            context = context,
            discoverPort = discoverPortOverride,
            timeoutMs = timeoutMs
        )
    }

    fun start() {
        registerNetworkCallback()
        _uiState.value = _uiState.value.copy(
            serviceRunning = true,
            isMuted = configStore.current.isMuted
        )
        reconnectNow()
    }

    fun stop() {
        generation.incrementAndGet()
        consecutiveHealthyRepromoteProbes = 0
        pendingFallbackReconcile = null
        cancelSessionJobs(
            includeConnectLoop = true,
            includeNetworkDebounce = true,
            includePresenterTimer = true
        )
        lastRxAtMs = -1L
        closeActiveClients()
        unregisterNetworkCallback()
        transitionToDisconnected(clearSessionTelemetry = true, stopService = true)
    }

    fun reconnectNow() {
        val gen = generation.incrementAndGet()
        consecutiveHealthyRepromoteProbes = 0
        reconnectAttempt = 0
        cancelSessionJobs(includeConnectLoop = true)
        lastRxAtMs = -1L
        closeActiveClients()
        transitionToDisconnected()
        connectLoopJob = scope.launch {
            runConnectLoop(gen)
        }
    }

    private fun cancelSessionJobs(
        includeConnectLoop: Boolean = false,
        includeNetworkDebounce: Boolean = false,
        includePresenterTimer: Boolean = false,
        includeRecTicker: Boolean = true,
        includeRepromote: Boolean = true
    ) {
        if (includeNetworkDebounce) networkDebounceJob?.cancel()
        if (includeConnectLoop) connectLoopJob?.cancel()
        heartbeatJob?.cancel()
        pongWatchdogJob?.cancel()
        pongWatchdogJob = null
        optimisticReconcileJob?.cancel()
        optimisticReconcileJob = null
        optimisticPending = false
        if (includeRecTicker) recTickerJob?.cancel()
        if (includePresenterTimer) presenterTimerJob?.cancel()
        if (includeRepromote) lanRepromoteJob?.cancel()
    }

    private fun transitionToConnected(
        channel: ChannelType,
        activeHost: String,
        isFallback: Boolean = false
    ) {
        reconnectAttempt = 0
        _uiState.value = _uiState.value.copy(
            connected = true,
            connStatus = ConnStatus.CONNECTED,
            activeHost = activeHost,
            usingBridge = channel == ChannelType.HOST_BRIDGE,
            usingDirectObsFallback = channel == ChannelType.DIRECT_OBS && isFallback,
            usingRelay = channel == ChannelType.WAN_RELAY,
            usingRelayFallback = channel == ChannelType.WAN_RELAY && isFallback
        )
    }

    private fun transitionToDisconnected(
        clearSessionTelemetry: Boolean = false,
        stopService: Boolean = false,
        preserveAuthFailed: Boolean = false
    ) {
        val cur = _uiState.value
        if (preserveAuthFailed && cur.connStatus == ConnStatus.AUTH_FAILED) return
        _uiState.value = cur.copy(
            connected = false,
            connStatus = ConnStatus.SEARCHING,
            activeHost = "",
            usingRelayFallback = false,
            usingRelay = false,
            usingBridge = false,
            usingDirectObsFallback = false,
            studioModeActive = if (stopService) false else cur.studioModeActive,
            previewScene = if (stopService) "" else cur.previewScene,
            serviceRunning = if (stopService) false else cur.serviceRunning,
            recState = 0,
            recSeconds = 0,
            recSourceTag = "",
            streamState = 0,
            vcamActive = false,
            unreadChatCount = 0,
            isPanic = false,
            panicUnmuteLocked = false,
            streamDropWarn = false,
            voiceWhileMuted = false,
            osMicMutedDrift = false,
            lowDiskWarnLevel = 0,
            lowDiskMb = -1,
            deadMicWarn = false,
            micNoSignalState = "ok",
            micNoSignalSinceMs = 0L,
            recStallWarn = false,
            encoderOverloadWarn = false,
            obsCrashedRecWarn = false,
            sceneFreezeState = "ok",
            sceneFreezeSource = "",
            sceneFreezeReason = "",
            sceneFreezeSinceMs = 0L,
            freezeFilterAvailable = false,
            freezeFilterEnabled = false,
            freezeFilterSource = "",
            freezeFilterName = "",
            hostAppVersion = "",
            isStandby = if (clearSessionTelemetry) false else cur.isStandby,
            standbyScene = if (clearSessionTelemetry) "BRB" else cur.standbyScene,
            timerState = if (clearSessionTelemetry) "stopped" else cur.timerState,
            scenes = if (clearSessionTelemetry) emptyList() else cur.scenes,
            quickNudges = emptyList(),
            slideIndex = 0,
            slideTotal = 0,
            slideTitle = "",
            slideNotes = "",
            dualDeckEnabled = false,
            dualDeckLinked = true,
            dualDeckSlideA = 0,
            dualDeckSlideB = 0,
            directObsAllowed = configStore.current.directObsFallbackAllowed,
            lastNudgeMessage = if (clearSessionTelemetry) "" else cur.lastNudgeMessage,
            lastNudgeSender = if (clearSessionTelemetry) "" else cur.lastNudgeSender,
            lastNudgeId = if (clearSessionTelemetry) "" else cur.lastNudgeId,
            lastNudgeUrgency = if (clearSessionTelemetry) "whisper" else cur.lastNudgeUrgency,
            lastNudgeRequiresAck = if (clearSessionTelemetry) false else cur.lastNudgeRequiresAck
        )
    }

    private fun transitionToAuthFailed(toastMessage: String? = null) {
        _uiState.value = _uiState.value.copy(
            connected = false,
            connStatus = ConnStatus.AUTH_FAILED,
            activeHost = "",
            usingRelayFallback = false,
            usingRelay = false,
            usingBridge = false,
            usingDirectObsFallback = false
        )
        if (!toastMessage.isNullOrEmpty()) {
            _events.tryEmit(RemoteEvent.ToastMessage(toastMessage))
        }
    }

    private fun updateProgramSceneState(sceneName: String) {
        val cur = _uiState.value
        val prevProg = if (cur.activeScene.isNotBlank() && cur.activeScene != "Scene" && cur.activeScene != sceneName) {
            cur.activeScene
        } else {
            cur.previousProgramScene
        }
        _uiState.value = cur.copy(
            previousProgramScene = prevProg,
            activeScene = sceneName
        )
    }

    private fun teardownAllTransports(forceDead: Boolean) {
        if (forceDead) {
            bridgeClient?.closeDead()
            obsClient?.closeDead()
            relayClient?.closeDead()
        } else {
            bridgeClient?.close()
            obsClient?.close()
            relayClient?.close()
        }
        bridgeClient = null
        obsClient = null
        relayClient = null
    }

    private fun closeActiveClients() = teardownAllTransports(forceDead = false)

    private fun markSocketDeadAndClose() {
        pongWatchdogJob?.cancel()
        pongWatchdogJob = null
        teardownAllTransports(forceDead = true)
    }

    internal fun sendPingWithPongWatchdog(expectedGen: Int = generation.get()): Boolean {
        val st = _uiState.value
        if (!st.serviceRunning || !st.connected || expectedGen != generation.get()) return false

        bridgeClient?.let { bridge ->
            return dispatchPingWithWatchdog(expectedGen, "Host Bridge ping") { bridge.sendPing() }
        }
        obsClient?.let { obs ->
            return dispatchPingWithWatchdog(expectedGen, "OBS WebSocket heartbeat") { obs.sendHeartbeat() }
        }
        relayClient?.let { relay ->
            return dispatchPingWithWatchdog(expectedGen, "WAN Relay sync_req") { relay.sendSyncRequest() }
        }

        reconnectNow()
        return false
    }

    private fun dispatchPingWithWatchdog(
        expectedGen: Int,
        transportLabel: String,
        sendProbe: () -> Boolean
    ): Boolean {
        val rxSeqBefore = rxSeq.get()
        val rxAtBefore = lastRxAtMs
        if (!sendProbe()) {
            logWarn("$transportLabel send failed; closing dead socket and reconnecting")
            markSocketDeadAndClose()
            reconnectNow()
            return false
        }
        schedulePongWatchdog(expectedGen, rxSeqBefore, rxAtBefore)
        return true
    }

    private fun schedulePongWatchdog(expectedGen: Int, rxSeqBefore: Long, rxAtBefore: Long) {
        if (rxSeq.get() > rxSeqBefore || lastRxAtMs > rxAtBefore) return
        pongWatchdogJob?.cancel()
        pongWatchdogJob = scope.launch {
            delay(pongTimeoutMs)
            if (expectedGen != generation.get()) return@launch
            val cur = _uiState.value
            if (!cur.serviceRunning || !cur.connected) return@launch
            if (rxSeq.get() <= rxSeqBefore && lastRxAtMs <= rxAtBefore) {
                logWarn("Pong watchdog expired after ${pongTimeoutMs}ms without frame/pong; marking socket dead and reconnecting")
                markSocketDeadAndClose()
                reconnectNow()
            }
        }
    }

    private suspend fun refreshConfigForHostUuidShift(cfg: RemoteConfig, logShift: Boolean): RemoteConfig {
        if (cfg.pairedHostUuid.isBlank()) return cfg
        val beacons = UdpHostDiscoveryClient.scanClassroomHosts(
            context = context,
            discoverPort = discoverPortOverride,
            timeoutMs = 450L
        )
        val shift = UdpHostDiscoveryClient.followHostUuidIpShift(
            currentHostsCsv = cfg.hostAddress,
            pairedHostUuid = cfg.pairedHostUuid,
            beacons = beacons,
            currentBridgePort = cfg.bridgePort
        ) ?: return cfg
        configStore.update { prev ->
            prev.copy(hostAddress = shift.first, bridgePort = shift.second)
        }
        if (logShift) {
            logInfo("Auto-followed HostUuid DHCP shift -> ${shift.first}:${shift.second}")
        }
        return configStore.current
    }

    private suspend fun resolveCandidateHost(host: String, mdnsTimeoutMs: Long?): String {
        if (!host.endsWith(".local", ignoreCase = true)) return host
        return if (mdnsTimeoutMs != null) {
            withTimeoutOrNull(mdnsTimeoutMs) { mdnsResolver.resolveHost(host) } ?: host
        } else {
            mdnsResolver.resolveHost(host)
        }
    }

    private suspend fun runConnectLoop(gen: Int) {
        while (gen == generation.get()) {
            val cfg = configStore.current
            if (cfg.networkMode == NetworkMode.INTERNET) {
                if (cfg.internetPairingCode.isBlank()) {
                    delay(computeReconnectBackoffMs(reconnectAttempt++, reconnectBaseDelayMs, maxReconnectBackoffMs))
                    continue
                }
                val result = attemptRelaySession(gen, cfg, isFallback = false)
                if (result == SessionOutcome.AUTH_FAILED || gen != generation.get()) return
                delay(computeReconnectBackoffMs(reconnectAttempt++, reconnectBaseDelayMs, maxReconnectBackoffMs))
                continue
            }

            // Auto-follow DHCP IP shift on paired HostUuid before cycling LAN endpoints
            val lanCycleStartMs = System.currentTimeMillis()
            var effectiveCfg = refreshConfigForHostUuidShift(cfg, logShift = true)

            // LAN Multi-candidate failover loop (bounded <= failoverBudgetMs when WAN Relay fallback is ready)
            val hasWanFallback = FailoverPolicy.hasWanFallbackConfigured(effectiveCfg)
            val candidates = EndpointParser.parseCandidateEndpoints(effectiveCfg.hostAddress, effectiveCfg.hostPort)
            var stopConnectLoop = false

            for (cand in candidates) {
                if (gen != generation.get()) return
                val elapsedMs = System.currentTimeMillis() - lanCycleStartMs
                if (hasWanFallback && FailoverPolicy.shouldFallbackToWan(effectiveCfg, elapsedMs, failoverBudgetMs)) {
                    logInfo("LAN probe budget (${elapsedMs}ms) reached; switching to WAN Relay")
                    break
                }

                val step = attemptLanCandidate(gen, effectiveCfg, cand, lanCycleStartMs, hasWanFallback)
                effectiveCfg = step.updatedConfig
                when (step.outcome) {
                    LanCandidateOutcome.STOP_LOOP -> {
                        stopConnectLoop = true
                        break
                    }
                    LanCandidateOutcome.SWITCH_TO_WAN -> break
                    LanCandidateOutcome.NEXT_CANDIDATE -> Unit
                }
            }

            if (stopConnectLoop || gen != generation.get()) return

            // Fallback port sweep (4456, 4458..4465) once per cycle if UDP discovery missed a port-shifted Host Bridge
            if (enableBridgePortSweep &&
                FailoverPolicy.hasBridgeCredentials(effectiveCfg) &&
                effectiveCfg.bridgePort in 4456..4465
            ) {
                var foundSweptPort: Int? = null
                for (cand in candidates) {
                    if (gen != generation.get()) return
                    val resolved = resolveCandidateHost(cand.host, 650L)
                    val swept = UdpHostDiscoveryClient.sweepHostBridgePort(
                        httpClient = httpClient,
                        host = resolved,
                        preferredPort = effectiveCfg.bridgePort,
                        expectedHostUuid = effectiveCfg.pairedHostUuid
                    )
                    if (swept != null && swept != effectiveCfg.bridgePort) {
                        foundSweptPort = swept
                        break
                    }
                }
                if (foundSweptPort != null && gen == generation.get()) {
                    logInfo("Fallback Bridge port sweep found live Host Bridge on :$foundSweptPort")
                    configStore.update { prev -> prev.copy(bridgePort = foundSweptPort) }
                    continue
                }
            }

            // Fallback to Internet Relay if configured (matching ShouldRemoteFallbackToRelay)
            if (FailoverPolicy.hasWanFallbackConfigured(effectiveCfg)) {
                val relayOutcome = attemptRelaySession(gen, effectiveCfg, isFallback = true)
                if (relayOutcome == SessionOutcome.AUTH_FAILED || gen != generation.get()) return
            }

            delay(computeReconnectBackoffMs(reconnectAttempt++, reconnectBaseDelayMs, maxReconnectBackoffMs))
        }
    }

    internal enum class LanCandidateOutcome { NEXT_CANDIDATE, SWITCH_TO_WAN, STOP_LOOP }

    internal data class LanCandidateStep(
        val outcome: LanCandidateOutcome,
        val updatedConfig: RemoteConfig
    )

    internal suspend fun attemptLanCandidate(
        gen: Int = generation.get(),
        initialCfg: RemoteConfig,
        cand: CandidateEndpoint,
        lanCycleStartMs: Long = System.currentTimeMillis(),
        hasWanFallback: Boolean = false
    ): LanCandidateStep {
        var effectiveCfg = initialCfg
        val remBudgetMs = FailoverPolicy.perCandidateBudgetRemainingMs(
            lanCycleStartMs,
            System.currentTimeMillis(),
            failoverBudgetMs
        )
        val resolvedHost = resolveCandidateHost(cand.host, minOf(1100L, remBudgetMs.coerceAtLeast(350L)))

        // Prefer Primary Host Companion Bridge (4456) when Session Code or Token is present
        var bridgeAuthRejected = false
        var bridgeAuthErrorReason = ""
        if (FailoverPolicy.hasBridgeCredentials(effectiveCfg)) {
            val bridgeUrl = "ws://$resolvedHost:${effectiveCfg.bridgePort}/ws"
            logInfo("Attempting Host Bridge WebSocket: $bridgeUrl (hasToken=${effectiveCfg.sessionToken.isNotBlank()})")
            var bridgeAttempt = attemptBridgeSession(gen, effectiveCfg, "${cand.host}:${effectiveCfg.bridgePort}", bridgeUrl)
            if (bridgeAttempt.outcome == SessionOutcome.AUTH_FAILED &&
                gen == generation.get() &&
                shouldRetryBridgeAuthWithPairingCode(effectiveCfg, bridgeAttempt.authErrorReason)
            ) {
                logInfo("Host Bridge rejected stale sessionToken (${bridgeAttempt.authErrorReason}); retrying auth with saved sessionPairingCode")
                configStore.update { prev -> prev.copy(sessionToken = "") }
                effectiveCfg = configStore.current
                bridgeAttempt = attemptBridgeSession(gen, effectiveCfg, "${cand.host}:${effectiveCfg.bridgePort}", bridgeUrl)
            }
            when (bridgeAttempt.outcome) {
                SessionOutcome.CANCELLED -> return LanCandidateStep(LanCandidateOutcome.STOP_LOOP, effectiveCfg)
                SessionOutcome.AUTH_FAILED -> {
                    if (isExplicitBridgeRevocation(bridgeAttempt.authErrorReason)) {
                        configStore.update { prev ->
                            prev.copy(
                                sessionToken = "",
                                obsPassword = "",
                                directObsFallbackAllowed = false
                            )
                        }
                        _uiState.value = _uiState.value.copy(directObsAllowed = false)
                        transitionToAuthFailed("Host revoked/unpaired this device. Re-pair with Primary.")
                        return LanCandidateStep(LanCandidateOutcome.STOP_LOOP, configStore.current)
                    }
                    bridgeAuthRejected = true
                    bridgeAuthErrorReason = bridgeAttempt.authErrorReason
                }
                SessionOutcome.DISCONNECTED -> {
                    DiagnosticLogger.recordBreadcrumb(
                        "Failover",
                        "BridgeToDirectObsFallback",
                        "Bridge ${cand.host}:${effectiveCfg.bridgePort} unreachable/closed -> falling back to Direct OBS :${cand.port}"
                    )
                }
            }
        }
        if (gen != generation.get()) return LanCandidateStep(LanCandidateOutcome.STOP_LOOP, effectiveCfg)
        if (hasWanFallback && FailoverPolicy.shouldFallbackToWan(
                effectiveCfg,
                System.currentTimeMillis() - lanCycleStartMs,
                failoverBudgetMs
            )
        ) {
            return LanCandidateStep(LanCandidateOutcome.SWITCH_TO_WAN, effectiveCfg)
        }

        // Direct OBS :4455 WebSocket fallback
        if (bridgeAuthRejected) {
            transitionToAuthFailed(
                bridgeAuthErrorReason.ifBlank { "Host Bridge rejected authentication. Re-pair with Primary." }
            )
            return LanCandidateStep(LanCandidateOutcome.STOP_LOOP, effectiveCfg)
        }
        if (FailoverPolicy.hasBridgeCredentials(effectiveCfg) && !effectiveCfg.directObsFallbackAllowed) {
            DiagnosticLogger.recordBreadcrumb(
                "Failover",
                "DirectObsFallbackBlocked",
                "Host Bridge policy forbids Direct OBS fallback on ${cand.host}:${cand.port}"
            )
            return LanCandidateStep(LanCandidateOutcome.NEXT_CANDIDATE, effectiveCfg)
        }
        val effectiveUrl = "${cand.scheme}://$resolvedHost:${cand.port}${cand.path}"
        return when (attemptObsSession(gen, effectiveCfg, cand.raw, effectiveUrl, isBridgeFallback = true)) {
            SessionOutcome.AUTH_FAILED,
            SessionOutcome.CANCELLED -> LanCandidateStep(LanCandidateOutcome.STOP_LOOP, effectiveCfg)
            SessionOutcome.DISCONNECTED -> {
                if (bridgeAuthRejected && effectiveCfg.obsPassword.isBlank()) {
                    transitionToAuthFailed()
                    LanCandidateStep(LanCandidateOutcome.STOP_LOOP, effectiveCfg)
                } else {
                    LanCandidateStep(LanCandidateOutcome.NEXT_CANDIDATE, effectiveCfg)
                }
            }
        }
    }

    private enum class SessionOutcome { DISCONNECTED, AUTH_FAILED, CANCELLED }

    private data class BridgeAttemptResult(
        val outcome: SessionOutcome,
        val authErrorReason: String = ""
    )

    internal fun isExplicitBridgeRevocation(reason: String): Boolean =
        FailoverPolicy.isExplicitBridgeRevocation(reason)

    internal fun shouldRetryBridgeAuthWithPairingCode(cfg: RemoteConfig, reason: String): Boolean =
        FailoverPolicy.shouldRetryBridgeAuthWithPairingCode(cfg, reason)

    private suspend fun attemptBridgeSession(
        gen: Int,
        cfg: RemoteConfig,
        displayRaw: String,
        wsUrl: String
    ): BridgeAttemptResult {
        val done = kotlinx.coroutines.CompletableDeferred<BridgeAttemptResult>()
        val devId = SessionPairingClient.getOrCreateDeviceId(context)
        val devName = android.os.Build.MODEL.orEmpty().trim().ifEmpty { "Smart Board" }
        val timeoutMs = bridgeConnectTimeoutMs.coerceAtLeast(300L)
        val bridgeHttp = httpClient.newBuilder()
            .connectTimeout(timeoutMs, TimeUnit.MILLISECONDS)
            .build()
        var handshakeTimeoutJob: Job? = null
        val fallbackToSend = pendingFallbackReconcile
        val client = HostBridgeClient(
            httpClient = bridgeHttp,
            wsBaseUrl = wsUrl,
            sessionToken = cfg.sessionToken,
            sessionCode = cfg.sessionPairingCode,
            deviceId = devId,
            deviceName = devName,
            requestedRole = cfg.defaultRole,
            clientFallbackState = fallbackToSend,
            deviceHealthProvider = { DeviceHealthTelemetry.capture(context) },
            callbacks = object : HostBridgeCallbacks {
                override fun onBridgeConnected(hostName: String) {
                    if (gen != generation.get()) return
                    handshakeTimeoutJob?.cancel()
                    pendingFallbackReconcile = null
                    consecutiveHealthyRepromoteProbes = 0
                    markRxActivity()
                    transitionToConnected(ChannelType.HOST_BRIDGE, "$hostName ($displayRaw)")
                    DiagnosticLogger.recordBreadcrumb("Connection", "HostBridgeConnected", "$hostName ($displayRaw)")
                    startHeartbeat(gen, cfg.heartbeatSeconds)
                }

                override fun onBridgeRoleAssigned(role: String) {
                    if (gen != generation.get()) return
                    _uiState.value = _uiState.value.copy(remoteRole = role)
                }

                override fun onBridgeHostVersionReceived(hostVersion: String) {
                    if (gen != generation.get()) return
                    if (hostVersion.isNotBlank()) {
                        _uiState.value = _uiState.value.copy(hostAppVersion = hostVersion.trim())
                    }
                }

                override fun onObsFallbackUpdated(port: Int, targetMic: String, password: String) {
                    onObsFallbackUpdated(port, targetMic, password, true)
                }

                override fun onObsFallbackUpdated(port: Int, targetMic: String, password: String, directObsAllowed: Boolean) {
                    if (gen != generation.get()) return
                    applyObsFallbackConfigUpdate(port, targetMic, password, directObsAllowed)
                }

                override fun onBridgeFlashPill(durationMs: Long) {
                    if (gen != generation.get()) return
                    _events.tryEmit(RemoteEvent.FlashPill(durationMs))
                }

                override fun onBridgeSessionReset() {
                    if (gen != generation.get()) return
                    val cur = _uiState.value
                    anchorRecClock(0, 0)
                    anchorPresenterClock(cur.timerPresetSec, "stopped")
                    updateLocalRecTicker(gen, 0)
                    updateLocalPresenterTimerTicker(gen, "stopped")
                    _uiState.value = cur.copy(
                        recState = 0,
                        recSeconds = 0,
                        isStandby = false,
                        isPanic = false,
                        panicUnmuteLocked = false,
                        audioClippingWarn = false,
                        recReminderState = "none",
                        timerState = "stopped",
                        timerRemainingSec = cur.timerPresetSec,
                        stageTimerState = "idle",
                        stageTimerRemainingMs = cur.timerPresetSec * 1000L,
                        slideIndex = 0,
                        slideTotal = 0,
                        slideTitle = "",
                        slideNotes = "",
                        dualDeckEnabled = false,
                        dualDeckLinked = true,
                        dualDeckSlideA = 0,
                        dualDeckSlideB = 0,
                        lastNudgeMessage = "",
                        lastNudgeSender = "",
                        lastNudgeId = "",
                        lastNudgeUrgency = "whisper",
                        lastNudgeRequiresAck = false
                    )
                    _events.tryEmit(RemoteEvent.ToastMessage("Host reset session state"))
                }

                override fun onBridgeFrameReceived() {
                    if (gen == generation.get()) {
                        markRxActivity()
                    }
                }

                override fun onBridgeSessionTokenRefreshed(sessionToken: String) {
                    if (gen != generation.get() || sessionToken.isBlank()) return
                    if (configStore.current.sessionToken != sessionToken) {
                        configStore.update { it.copy(sessionToken = sessionToken) }
                    }
                }

                override fun onBridgeHostUuidReceived(hostUuid: String) {
                    if (gen != generation.get() || hostUuid.isBlank()) return
                    if (!configStore.current.pairedHostUuid.equals(hostUuid, ignoreCase = true)) {
                        configStore.update { it.copy(pairedHostUuid = hostUuid) }
                    }
                }

                override fun onSyncResync(reason: String, hostUuid: String) {
                    if (gen != generation.get()) return
                    if (hostUuid.isNotBlank() && !configStore.current.pairedHostUuid.equals(hostUuid, ignoreCase = true)) {
                        configStore.update { it.copy(pairedHostUuid = hostUuid) }
                    }
                    logInfo("Received host sync_resync ($reason)")
                }

                override fun onBridgeAuthFailed(reason: String) {
                    handshakeTimeoutJob?.cancel()
                    if (gen == generation.get() && !shouldRetryBridgeAuthWithPairingCode(cfg, reason)) {
                        _events.tryEmit(RemoteEvent.ToastMessage("Host Bridge auth failed: $reason"))
                    }
                    done.complete(BridgeAttemptResult(SessionOutcome.AUTH_FAILED, reason))
                }

                override fun onMuteStateChanged(isMuted: Boolean, routingMode: Int, targetMicName: String) {
                    if (gen != generation.get()) return
                    applyNewMuteState(isMuted)
                }

                override fun onTelemetryChanged(telemetry: BridgeTelemetryState) {
                    if (gen != generation.get()) return
                    applyBridgeTelemetry(gen, telemetry)
                }

                override fun onStageNudgeReceived(message: String, sender: String, accentHex: String) {
                    onStageNudgeReceived(message, sender, accentHex, "", "whisper", false)
                }

                override fun onStageNudgeReceived(
                    message: String,
                    sender: String,
                    accentHex: String,
                    nudgeId: String,
                    urgency: String,
                    requiresAck: Boolean
                ) {
                    if (gen != generation.get()) return
                    _uiState.value = _uiState.value.copy(
                        lastNudgeMessage = message,
                        lastNudgeSender = sender,
                        lastNudgeId = nudgeId,
                        lastNudgeUrgency = urgency,
                        lastNudgeRequiresAck = requiresAck
                    )
                    _events.tryEmit(RemoteEvent.StageNudge(message, sender, accentHex, nudgeId, urgency, requiresAck))
                }

                override fun onTestAlertReceived(category: String, message: String, accentHex: String, durationMs: Long) {
                    if (gen != generation.get()) return
                    _events.tryEmit(RemoteEvent.ToastMessage(message))
                }

                override fun onCommandNack(action: String, code: String, reason: String, cmdId: String) {
                    if (gen != generation.get()) return
                    if (optimisticPending) {
                        optimisticPending = false
                        optimisticReconcileJob?.cancel()
                        optimisticReconcileJob = null
                        bridgeClient?.sendSyncRequest()
                    }
                    DiagnosticLogger.recordBreadcrumb("Bridge", "CommandNack", "$action | $code | $reason")
                    if (code in setOf(
                            "obs_offline",
                            "role_denied",
                            "forbidden",
                            "panic_locked",
                            "no_target_scene",
                            "invalid_scene",
                            "input_paused",
                            "confirm_required"
                        )
                    ) {
                        _events.tryEmit(
                            RemoteEvent.ToastMessage("Host declined $action: ${reason.ifBlank { code }}")
                        )
                    }
                }

                override fun onCloseRemoteSignal() {
                    if (gen != generation.get()) return
                    _events.tryEmit(RemoteEvent.CloseRemoteRequested)
                }

                override fun onBridgeDisconnected(reason: String) {
                    handshakeTimeoutJob?.cancel()
                    logWarn("Host Bridge disconnected ($wsUrl): $reason")
                    DiagnosticLogger.recordBreadcrumb("Connection", "HostBridgeDisconnected", "$wsUrl | $reason")
                    cancelSessionJobs(includePresenterTimer = true, includeRepromote = false)
                    if (gen == generation.get()) {
                        transitionToDisconnected(clearSessionTelemetry = true, preserveAuthFailed = true)
                    }
                    done.complete(BridgeAttemptResult(SessionOutcome.DISCONNECTED))
                }
            }
        )
        bridgeClient = client
        client.connect()
        val timeoutJob = scope.launch {
            delay(timeoutMs)
            if (!done.isCompleted && (!_uiState.value.connected || !_uiState.value.usingBridge)) {
                logWarn("Host Bridge connect timeout (${timeoutMs}ms) on $wsUrl; failing over to Direct OBS :4455")
                DiagnosticLogger.recordBreadcrumb("Failover", "BridgeConnectTimeout", "${timeoutMs}ms on $wsUrl")
                client.closeDead()
                done.complete(BridgeAttemptResult(SessionOutcome.DISCONNECTED, "timeout"))
            }
        }
        handshakeTimeoutJob = timeoutJob

        return try {
            done.await()
        } finally {
            timeoutJob.cancel()
            cancelSessionJobs(includeRecTicker = false, includeRepromote = false)
            client.close()
            if (bridgeClient === client) bridgeClient = null
        }
    }

    private suspend fun attemptObsSession(
        gen: Int,
        cfg: RemoteConfig,
        displayRaw: String,
        wsUrl: String,
        isBridgeFallback: Boolean = true
    ): SessionOutcome {
        val done = kotlinx.coroutines.CompletableDeferred<SessionOutcome>()
        var handshakeTimeoutJob: Job? = null
        val client = ObsWebSocketClient(
            httpClient = httpClient,
            wsUrl = wsUrl,
            password = cfg.obsPassword,
            targetMicName = cfg.targetMicName,
            sharedPendingReenableItems = pendingObsReenableItems,
            callbacks = object : ObsSessionCallbacks {
                override fun onIdentified() {
                    handshakeTimeoutJob?.cancel()
                    if (gen != generation.get()) return
                    markRxActivity()
                    transitionToConnected(ChannelType.DIRECT_OBS, displayRaw, isFallback = isBridgeFallback)
                    DiagnosticLogger.recordBreadcrumb(
                        "Failover",
                        "DirectObsFallbackConnected",
                        "host=$displayRaw | fallback=$isBridgeFallback"
                    )
                    startHeartbeat(gen, cfg.heartbeatSeconds)
                    if (FailoverPolicy.hasBridgeCredentials(cfg)) {
                        startLanRepromotionMonitor(gen)
                    }
                }

                override fun onFrameReceived() {
                    if (gen == generation.get()) {
                        markRxActivity()
                    }
                }

                override fun onAuthFailed() {
                    handshakeTimeoutJob?.cancel()
                    if (gen == generation.get()) {
                        transitionToAuthFailed("OBS authentication failed (4009). Check password.")
                    }
                    done.complete(SessionOutcome.AUTH_FAILED)
                }

                override fun onMuteStateChanged(muted: Boolean) {
                    if (gen != generation.get()) return
                    applyNewMuteState(muted)
                }

                override fun onRecordStateChanged(recState: Int, recSeconds: Int) {
                    if (gen != generation.get()) return
                    val prev = _uiState.value
                    val nextSec = if (recSeconds >= 0) recSeconds else if (recState == 0) 0 else prev.recSeconds
                    anchorRecClock(nextSec, recState)
                    _uiState.value = prev.copy(recState = recState, recSeconds = nextSec)
                    updateLocalRecTicker(gen, recState)
                }

                override fun onStreamStateChanged(active: Boolean, reconnecting: Boolean, dropWarn: Boolean) {
                    if (gen != generation.get()) return
                    _uiState.value = _uiState.value.copy(streamDropWarn = dropWarn || reconnecting)
                }

                override fun onStudioModeStateChanged(enabled: Boolean) {
                    if (gen != generation.get()) return
                    _uiState.value = _uiState.value.copy(studioModeActive = enabled)
                }

                override fun onProgramSceneChanged(sceneName: String) {
                    if (gen != generation.get() || sceneName.isBlank()) return
                    updateProgramSceneState(sceneName)
                }

                override fun onPreviewSceneChanged(sceneName: String) {
                    if (gen != generation.get() || sceneName.isBlank()) return
                    _uiState.value = _uiState.value.copy(previewScene = sceneName)
                }

                override fun onSceneListChanged(scenes: List<String>) {
                    if (gen != generation.get() || scenes.isEmpty()) return
                    _uiState.value = _uiState.value.copy(scenes = scenes)
                }

                override fun onFreezeFilterStateChanged(
                    available: Boolean,
                    enabled: Boolean,
                    sourceName: String,
                    filterName: String
                ) {
                    if (gen != generation.get()) return
                    _uiState.value = _uiState.value.copy(
                        freezeFilterAvailable = available,
                        freezeFilterEnabled = available && enabled,
                        freezeFilterSource = if (available) sourceName else "",
                        freezeFilterName = if (available) filterName else ""
                    )
                }

                override fun onSceneTransitionError(requestId: String, code: Int, comment: String) {
                    if (gen != generation.get()) return
                    DiagnosticLogger.recordBreadcrumb(
                        "OBS",
                        "SceneTransitionError",
                        "$requestId code=$code $comment".trim()
                    )
                    _events.tryEmit(
                        RemoteEvent.ToastMessage("OBS scene transition failed (check Studio Mode / scenes)")
                    )
                    obsClient?.sendGetCurrentProgramScene()
                }

                override fun onMicError() {
                    if (gen != generation.get()) return
                    _uiState.value = _uiState.value.copy(connStatus = ConnStatus.MIC_ERROR)
                    _events.tryEmit(
                        RemoteEvent.ToastMessage("Audio source '${cfg.targetMicName}' was not found in OBS Studio.")
                    )
                }

                override fun onMicRecovered() {
                    if (gen != generation.get()) return
                    if (_uiState.value.connStatus == ConnStatus.MIC_ERROR) {
                        _uiState.value = _uiState.value.copy(connStatus = ConnStatus.CONNECTED)
                    }
                }

                override fun onCloseRemoteSignal() {
                    if (gen != generation.get()) return
                    _events.tryEmit(RemoteEvent.CloseRemoteRequested)
                }

                override fun onDisconnected(reason: String) {
                    handshakeTimeoutJob?.cancel()
                    cancelSessionJobs()
                    if (gen == generation.get()) {
                        transitionToDisconnected(preserveAuthFailed = true)
                    }
                    done.complete(SessionOutcome.DISCONNECTED)
                }
            }
        )
        obsClient = client
        client.connect()
        val timeoutMs = obsHandshakeTimeoutMs.coerceAtLeast(100L)
        val obsTimeoutJob = scope.launch {
            delay(timeoutMs)
            if (!done.isCompleted && (!_uiState.value.connected || _uiState.value.channelType != ChannelType.DIRECT_OBS)) {
                logWarn("Direct OBS handshake timeout (${timeoutMs}ms) on $wsUrl")
                DiagnosticLogger.recordBreadcrumb("Failover", "ObsHandshakeTimeout", "${timeoutMs}ms on $wsUrl")
                client.closeDead()
                done.complete(SessionOutcome.DISCONNECTED)
            }
        }
        handshakeTimeoutJob = obsTimeoutJob

        return try {
            done.await()
        } finally {
            obsTimeoutJob.cancel()
            cancelSessionJobs(includeRecTicker = false)
            client.close()
            if (obsClient === client) obsClient = null
        }
    }

    private suspend fun attemptRelaySession(
        gen: Int,
        cfg: RemoteConfig,
        isFallback: Boolean
    ): SessionOutcome {
        val done = kotlinx.coroutines.CompletableDeferred<SessionOutcome>()
        var handshakeTimeoutJob: Job? = null
        var firstSyncWatchdogJob: Job? = null
        val receivedFirstSync = java.util.concurrent.atomic.AtomicBoolean(false)
        val prefix = if (isFallback) "Relay Bridge" else "Internet"
        val display = "$prefix (${cfg.internetPairingCode})"
        val devId = SessionPairingClient.getOrCreateDeviceId(context)
        val devName = android.os.Build.MODEL.orEmpty().trim().ifEmpty { "Smart Board" }
        val client = RelayClient(
            httpClient = httpClient,
            pairingCode = cfg.internetPairingCode,
            password = cfg.obsPassword,
            httpBaseUrl = cfg.relayBaseUrl,
            enableEncryption = cfg.enableRelayEncryption,
            allowLegacyPlaintext = cfg.allowLegacyPlaintextRelay,
            sessionPairingCode = cfg.sessionPairingCode,
            deviceId = devId,
            deviceName = devName,
            callbacks = object : RelaySessionCallbacks {
                override fun onRelayConnected() {
                    handshakeTimeoutJob?.cancel()
                    if (gen != generation.get()) return
                    markRxActivity()
                    transitionToConnected(ChannelType.WAN_RELAY, display, isFallback = isFallback)
                    startHeartbeat(gen, cfg.heartbeatSeconds)
                    if (FailoverPolicy.canRepromoteToLan(cfg, isFallback)) {
                        startLanRepromotionMonitor(gen)
                    }
                    firstSyncWatchdogJob?.cancel()
                    firstSyncWatchdogJob = scope.launch {
                        delay(1500L)
                        if (gen == generation.get() && !receivedFirstSync.get() && _uiState.value.channelType == ChannelType.WAN_RELAY) {
                            if (cfg.sessionPairingCode.isNotBlank()) {
                                relayClient?.sendPairBootstrap(force = true)
                            }
                            relayClient?.sendSyncRequest()
                        }
                        delay(2000L)
                        if (gen == generation.get() && !receivedFirstSync.get() && _uiState.value.channelType == ChannelType.WAN_RELAY) {
                            relayClient?.sendSyncRequest()
                        }
                        delay(3000L)
                        if (gen == generation.get() && !receivedFirstSync.get() && _uiState.value.channelType == ChannelType.WAN_RELAY) {
                            val warnMsg = if (configStore.current.obsPassword.isBlank()) {
                                "Relay connected — no host sync after 6s. Enter Host OBS Password if enabled, or verify Host WAN Relay."
                            } else {
                                "Relay connected — no host sync after 6s. Verify Host OBS Password and WAN Relay mode match."
                            }
                            DiagnosticLogger.recordBreadcrumb("Relay", "FirstSyncWatchdog6s", warnMsg)
                            _events.tryEmit(RemoteEvent.ToastMessage(warnMsg))
                        }
                    }
                }

                override fun onFrameReceived() {
                    if (gen == generation.get()) {
                        markRxActivity()
                    }
                }

                override fun onHostStateSynced() {
                    receivedFirstSync.set(true)
                }

                override fun onRelayAuthFailed() {
                    handshakeTimeoutJob?.cancel()
                    firstSyncWatchdogJob?.cancel()
                    if (gen == generation.get()) {
                        transitionToAuthFailed("Internet Relay authentication failed. Check password.")
                    }
                    done.complete(SessionOutcome.AUTH_FAILED)
                }

                override fun onRelayMuteState(muted: Boolean) {
                    receivedFirstSync.set(true)
                    if (gen != generation.get()) return
                    if (!_uiState.value.connected) {
                        transitionToConnected(ChannelType.WAN_RELAY, display, isFallback = isFallback)
                    }
                    applyNewMuteState(muted)
                }

                override fun onRelayTelemetryState(telemetry: RelayTelemetryState) {
                    receivedFirstSync.set(true)
                    if (gen != generation.get()) return
                    applyBridgeTelemetry(
                        gen,
                        BridgeTelemetryState(
                            recState = telemetry.recState,
                            recSeconds = telemetry.recSeconds,
                            recSourceTag = telemetry.recSourceTag,
                            streamState = telemetry.streamState,
                            vcamActive = telemetry.vcamActive,
                            studioModeActive = telemetry.studioModeActive,
                            previewSceneName = telemetry.previewSceneName,
                            unreadChatCount = telemetry.unreadChatCount,
                            streamDropWarn = telemetry.streamDropWarn,
                            voiceWhileMuted = telemetry.voiceWhileMuted,
                            osMicMutedDrift = telemetry.osMicMutedDrift,
                            lowDiskWarnLevel = telemetry.lowDiskWarnLevel,
                            lowDiskMb = telemetry.lowDiskMb,
                            deadMicWarn = telemetry.deadMicWarn,
                            micNoSignalState = telemetry.micNoSignalState,
                            micNoSignalSinceMs = telemetry.micNoSignalSinceMs,
                            audioClippingWarn = telemetry.audioClippingWarn,
                            recReminderState = telemetry.recReminderState,
                            slideIndex = telemetry.slideIndex,
                            slideTotal = telemetry.slideTotal,
                            slideTitle = telemetry.slideTitle,
                            dualDeckEnabled = telemetry.dualDeckEnabled,
                            dualDeckLinked = telemetry.dualDeckLinked,
                            dualDeckLabelA = telemetry.dualDeckLabelA,
                            dualDeckLabelB = telemetry.dualDeckLabelB,
                            dualDeckSlideA = telemetry.dualDeckSlideA,
                            dualDeckSlideB = telemetry.dualDeckSlideB,
                            activeScene = telemetry.activeScene.ifBlank { _uiState.value.activeScene },
                            scenes = telemetry.scenes.ifEmpty { _uiState.value.scenes },
                            isStandby = telemetry.isStandby,
                            standbyScene = _uiState.value.standbyScene,
                            timerState = telemetry.timerState,
                            timerRemainingSec = telemetry.timerRemainingSec,
                            timerPresetSec = telemetry.timerPresetSec,
                            stageTimerState = telemetry.stageTimerState,
                            stageTimerRemainingMs = telemetry.stageTimerRemainingMs,
                            stageTimerDurationMs = telemetry.stageTimerDurationMs,
                            stageTimerUpdatedEpochMs = telemetry.stageTimerUpdatedEpochMs,
                            stageTimerLabel = telemetry.stageTimerLabel,
                            stageTimerShowOvertime = telemetry.stageTimerShowOvertime,
                            preflightOverall = telemetry.preflightOverall,
                            preflightIssueCount = telemetry.preflightIssueCount,
                            preflightTopIssue = telemetry.preflightTopIssue,
                            sceneFreezeState = telemetry.sceneFreezeState,
                            sceneFreezeSource = telemetry.sceneFreezeSource,
                            sceneFreezeReason = telemetry.sceneFreezeReason,
                            sceneFreezeSinceMs = telemetry.sceneFreezeSinceMs,
                            freezeFilterAvailable = telemetry.freezeFilterAvailable,
                            freezeFilterEnabled = telemetry.freezeFilterAvailable && telemetry.freezeFilterEnabled,
                            freezeFilterSource = telemetry.freezeFilterSource,
                            freezeFilterName = telemetry.freezeFilterName,
                            hostAppVersion = telemetry.hostAppVersion
                        )
                    )
                }

                override fun onRelayWarning(code: String, message: String) {
                    if (gen != generation.get()) return
                    DiagnosticLogger.recordBreadcrumb("Relay", code, message)
                    _events.tryEmit(RemoteEvent.ToastMessage(message))
                }

                override fun onRelayObsFallbackProvisioned(
                    port: Int,
                    targetMic: String,
                    password: String,
                    directObsAllowed: Boolean
                ) {
                    if (gen != generation.get()) return
                    applyObsFallbackConfigUpdate(port, targetMic, password, directObsAllowed)
                }

                override fun onRelayBootstrapDenied(reason: String) {
                    if (gen != generation.get()) return
                    if (reason.equals("revoked", ignoreCase = true)) {
                        handshakeTimeoutJob?.cancel()
                        firstSyncWatchdogJob?.cancel()
                        configStore.update { prev ->
                            prev.copy(
                                sessionToken = "",
                                obsPassword = "",
                                directObsFallbackAllowed = false
                            )
                        }
                        _uiState.value = _uiState.value.copy(directObsAllowed = false)
                        transitionToAuthFailed("Host revoked/unpaired this device. Re-pair with Primary.")
                        done.complete(SessionOutcome.AUTH_FAILED)
                    } else if (reason.equals("director_protected", ignoreCase = true)) {
                        handshakeTimeoutJob?.cancel()
                        firstSyncWatchdogJob?.cancel()
                        transitionToAuthFailed("Director ID cannot be claimed via WAN pairing code.")
                        done.complete(SessionOutcome.AUTH_FAILED)
                    } else if (reason.isNotBlank()) {
                        DiagnosticLogger.recordBreadcrumb("Relay", "WanBootstrapDenied", reason)
                        _events.tryEmit(RemoteEvent.ToastMessage("Host declined WAN Relay pairing ($reason)."))
                    }
                }

                override fun onStageNudgeReceived(message: String, sender: String, accentHex: String) {
                    if (gen != generation.get()) return
                    _events.tryEmit(RemoteEvent.StageNudge(message, sender, accentHex))
                }

                override fun onCloseRemoteSignal() {
                    if (gen != generation.get()) return
                    _events.tryEmit(RemoteEvent.CloseRemoteRequested)
                }

                override fun onRelayDisconnected(reason: String) {
                    handshakeTimeoutJob?.cancel()
                    firstSyncWatchdogJob?.cancel()
                    cancelSessionJobs(includePresenterTimer = true, includeRecTicker = false, includeRepromote = false)
                    if (gen == generation.get()) {
                        transitionToDisconnected(clearSessionTelemetry = true, preserveAuthFailed = true)
                    }
                    done.complete(SessionOutcome.DISCONNECTED)
                }
            }
        )
        relayClient = client
        client.connect()
        val timeoutMs = relayHandshakeTimeoutMs.coerceAtLeast(100L)
        val relayTimeoutJob = scope.launch {
            delay(timeoutMs)
            if (!done.isCompleted && (!_uiState.value.connected || _uiState.value.channelType != ChannelType.WAN_RELAY)) {
                logWarn("WAN Relay handshake timeout (${timeoutMs}ms)")
                DiagnosticLogger.recordBreadcrumb("Failover", "RelayHandshakeTimeout", "${timeoutMs}ms")
                client.closeDead()
                done.complete(SessionOutcome.DISCONNECTED)
            }
        }
        handshakeTimeoutJob = relayTimeoutJob

        return try {
            done.await()
        } finally {
            firstSyncWatchdogJob?.cancel()
            relayTimeoutJob.cancel()
            cancelSessionJobs(includeRecTicker = false)
            client.close()
            if (relayClient === client) relayClient = null
        }
    }

    private fun startLanRepromotionMonitor(gen: Int) {
        lanRepromoteJob?.cancel()
        consecutiveHealthyRepromoteProbes = 0
        lanRepromoteJob = scope.launch {
            while (gen == generation.get() && (_uiState.value.usingRelayFallback || _uiState.value.usingDirectObsFallback)) {
                val req = requiredRepromoteProbes.coerceAtLeast(1)
                val waitMs = if (consecutiveHealthyRepromoteProbes in 1 until req) {
                    1500L
                } else {
                    repromoteIntervalMs.coerceAtLeast(1500L)
                }
                delay(waitMs)
                if (gen != generation.get() || (!_uiState.value.usingRelayFallback && !_uiState.value.usingDirectObsFallback)) break
                if (checkAndPromoteLanIfHealthy(gen)) break
            }
        }
    }

    internal suspend fun checkAndPromoteLanIfHealthy(gen: Int): Boolean {
        if (gen != generation.get()) return false
        var cfg = configStore.current
        if (!FailoverPolicy.canRepromoteFromFallback(cfg, _uiState.value)) {
            consecutiveHealthyRepromoteProbes = 0
            return false
        }
        cfg = refreshConfigForHostUuidShift(cfg, logShift = false)
        val candidates = EndpointParser.parseCandidateEndpoints(cfg.hostAddress, cfg.hostPort)
        var matchedHost: String? = null
        var matchedPort: Int = cfg.bridgePort
        for (cand in candidates) {
            if (gen != generation.get()) return false
            val host = resolveCandidateHost(cand.host, 900L)
            val healthy = UdpHostDiscoveryClient.probeHostBridgeHealth(
                httpClient = httpClient,
                host = host,
                bridgePort = cfg.bridgePort,
                expectedHostUuid = cfg.pairedHostUuid
            )
            if (healthy) {
                matchedHost = host
                matchedPort = cfg.bridgePort
                break
            }
            if (enableBridgePortSweep && cfg.bridgePort in 4456..4465) {
                val sweptPort = UdpHostDiscoveryClient.sweepHostBridgePort(
                    httpClient = httpClient,
                    host = host,
                    preferredPort = cfg.bridgePort,
                    expectedHostUuid = cfg.pairedHostUuid
                )
                if (sweptPort != null) {
                    matchedHost = host
                    matchedPort = sweptPort
                    break
                }
            }
        }
        if (matchedHost == null || gen != generation.get()) {
            consecutiveHealthyRepromoteProbes = 0
            return false
        }

        val req = requiredRepromoteProbes.coerceAtLeast(1)
        val nextStreak = consecutiveHealthyRepromoteProbes + 1
        if (nextStreak < req) {
            consecutiveHealthyRepromoteProbes = nextStreak
            DiagnosticLogger.recordBreadcrumb("Bridge", "RepromoteArmed", "$nextStreak/$req host=$matchedHost:$matchedPort")
            return false
        }

        consecutiveHealthyRepromoteProbes = 0
        if (matchedPort != cfg.bridgePort) {
            configStore.update { prev -> prev.copy(bridgePort = matchedPort) }
        }
        pendingFallbackReconcile = buildFallbackStateSnapshot()
        DiagnosticLogger.recordBreadcrumb("Bridge", "RepromoteHealthy", "host=$matchedHost:$matchedPort")
        logInfo("LAN Host Bridge recovered ($matchedHost:$matchedPort); promoting back to HOST_BRIDGE")
        reconnectNow()
        return true
    }

    private fun applyObsFallbackConfigUpdate(
        port: Int,
        targetMic: String,
        password: String,
        directObsAllowed: Boolean = true
    ) {
        configStore.update { prev ->
            val nextPort = if (port in 1..65535) port else prev.hostPort
            val nextMic = targetMic.trim().ifBlank { prev.targetMicName }
            prev.copy(
                hostPort = nextPort,
                targetMicName = nextMic,
                obsPassword = password,
                directObsFallbackAllowed = directObsAllowed
            )
        }
        _uiState.value = _uiState.value.copy(directObsAllowed = directObsAllowed)
    }

    private fun buildFallbackStateSnapshot(): JSONObject? {
        val st = _uiState.value
        if (!st.usingDirectObsFallback) return null
        val tmrSt = st.timerState.lowercase()
        val hasTmr = tmrSt == "running" || tmrSt == "paused" || tmrSt == "overtime"
        if (!st.isStandby && !hasTmr) return null
        val rem = computeMonotonicTimerRemaining(st)
        val snap = localStandbySnapshot
        return JSONObject().apply {
            put("fromDirectObsFallback", true)
            put("isStandby", st.isStandby)
            put("standbyScene", st.standbyScene.ifBlank { "BRB" })
            put("previousScene", snap?.previousScene ?: st.previousProgramScene)
            put("wasMuted", snap?.wasMuted ?: false)
            put("timerState", tmrSt)
            put("timerRemainingSec", rem)
            put("timerPresetSec", if (st.timerPresetSec > 0) st.timerPresetSec else 600)
        }
    }

    internal var heartbeatIntervalOverrideMs: Long = 0L

    private fun startHeartbeat(gen: Int, heartbeatSeconds: Int) {
        heartbeatJob?.cancel()
        val intervalMs = if (heartbeatIntervalOverrideMs > 0L) {
            heartbeatIntervalOverrideMs
        } else {
            (heartbeatSeconds.coerceIn(10, 3600) * 1000L)
        }
        heartbeatJob = scope.launch {
            while (gen == generation.get()) {
                delay(intervalMs)
                if (gen != generation.get()) break
                sendPingWithPongWatchdog(gen)
            }
        }
    }

    private fun applyBridgeTelemetry(gen: Int, telemetry: BridgeTelemetryState) {
        val prev = _uiState.value
        val activeVoiceWarn = prev.isMuted && telemetry.voiceWhileMuted
        _uiState.value = prev.copy(
            recState = telemetry.recState,
            recSeconds = telemetry.recSeconds,
            recSourceTag = telemetry.recSourceTag,
            streamState = telemetry.streamState,
            vcamActive = telemetry.vcamActive,
            studioModeActive = telemetry.studioModeActive,
            previewScene = telemetry.previewSceneName,
            unreadChatCount = telemetry.unreadChatCount,
            streamDropWarn = telemetry.streamDropWarn,
            voiceWhileMuted = activeVoiceWarn,
            osMicMutedDrift = telemetry.osMicMutedDrift,
            lowDiskWarnLevel = telemetry.lowDiskWarnLevel,
            lowDiskMb = telemetry.lowDiskMb,
            deadMicWarn = telemetry.deadMicWarn,
            micNoSignalState = telemetry.micNoSignalState,
            micNoSignalSinceMs = telemetry.micNoSignalSinceMs,
            audioClippingWarn = telemetry.audioClippingWarn,
            recReminderState = telemetry.recReminderState,
            recStallWarn = telemetry.recStallWarn,
            encoderOverloadWarn = telemetry.encoderOverloadWarn,
            obsCrashedRecWarn = telemetry.obsCrashedRecWarn,
            activeScene = telemetry.activeScene,
            scenes = if (telemetry.scenes.isNotEmpty()) telemetry.scenes else prev.scenes,
            quickNudges = if (telemetry.quickNudges.isNotEmpty()) telemetry.quickNudges else prev.quickNudges,
            isStandby = telemetry.isStandby,
            isPanic = telemetry.isPanic,
            panicUnmuteLocked = telemetry.panicUnmuteLocked,
            standbyScene = telemetry.standbyScene,
            timerState = telemetry.timerState,
            timerRemainingSec = telemetry.timerRemainingSec,
            timerPresetSec = telemetry.timerPresetSec,
            stageTimerState = telemetry.stageTimerState,
            stageTimerRemainingMs = telemetry.stageTimerRemainingMs,
            stageTimerDurationMs = telemetry.stageTimerDurationMs,
            stageTimerUpdatedEpochMs = telemetry.stageTimerUpdatedEpochMs,
            stageTimerLabel = telemetry.stageTimerLabel,
            stageTimerShowOvertime = telemetry.stageTimerShowOvertime,
            preflightOverall = telemetry.preflightOverall,
            preflightIssueCount = telemetry.preflightIssueCount,
            preflightTopIssue = telemetry.preflightTopIssue,
            slideIndex = telemetry.slideIndex,
            slideTotal = telemetry.slideTotal,
            slideTitle = telemetry.slideTitle,
            slideNotes = telemetry.slideNotes,
            dualDeckEnabled = telemetry.dualDeckEnabled,
            dualDeckLinked = telemetry.dualDeckLinked,
            dualDeckLabelA = telemetry.dualDeckLabelA,
            dualDeckLabelB = telemetry.dualDeckLabelB,
            dualDeckSlideA = telemetry.dualDeckSlideA,
            dualDeckSlideB = telemetry.dualDeckSlideB,
            sceneFreezeState = telemetry.sceneFreezeState,
            sceneFreezeSource = telemetry.sceneFreezeSource,
            sceneFreezeReason = telemetry.sceneFreezeReason,
            sceneFreezeSinceMs = telemetry.sceneFreezeSinceMs,
            freezeFilterAvailable = telemetry.freezeFilterAvailable,
            freezeFilterEnabled = telemetry.freezeFilterAvailable && telemetry.freezeFilterEnabled,
            freezeFilterSource = telemetry.freezeFilterSource,
            freezeFilterName = telemetry.freezeFilterName,
            hostAppVersion = telemetry.hostAppVersion.ifBlank { prev.hostAppVersion }
        )
        if (activeVoiceWarn && !prev.voiceWhileMuted && configStore.current.enableVoiceWhileMutedAlert) {
            _events.tryEmit(RemoteEvent.VoiceWhileMutedAlert)
        }
        anchorRecClock(telemetry.recSeconds, telemetry.recState)
        anchorPresenterClock(telemetry.timerRemainingSec, telemetry.timerState)
        updateLocalRecTicker(gen, telemetry.recState)
        updateLocalPresenterTimerTicker(gen, telemetry.timerState)
    }

    internal fun anchorRecClock(recSeconds: Int, recState: Int = _uiState.value.recState) {
        val safeSec = recSeconds.coerceAtLeast(0)
        recAnchorSec = safeSec
        recAnchorClockMs = if (recState == 1) clockMs() else 0L
    }

    internal fun anchorPresenterClock(remSec: Int, timerState: String = _uiState.value.timerState) {
        timerAnchorRemSec = remSec
        timerAnchorClockMs = if (timerState == "running" || timerState == "overtime") clockMs() else 0L
    }

    internal fun computeMonotonicTimerRemaining(cur: ConnectionUiState = _uiState.value): Int {
        val now = clockMs()
        if ((cur.timerState == "running" || cur.timerState == "overtime") && timerAnchorClockMs > 0L && now > timerAnchorClockMs) {
            val elapsedSec = ((now - timerAnchorClockMs + 80L) / 1000L).toInt().coerceAtLeast(0)
            return timerAnchorRemSec - elapsedSec
        }
        return cur.timerRemainingSec
    }

    private fun updateLocalRecTicker(gen: Int, recState: Int) {
        if (recState == 1) {
            if (recAnchorClockMs <= 0L) {
                anchorRecClock(_uiState.value.recSeconds, recState)
            }
            if (recTickerJob?.isActive != true) {
                recTickerJob = scope.launch {
                    var obsResyncTicks = 0
                    while (gen == generation.get() && _uiState.value.connected && _uiState.value.recState == 1) {
                        delay(1000L)
                        val cur = _uiState.value
                        if (gen == generation.get() && cur.connected && cur.recState == 1) {
                            val nextSec = if (recAnchorClockMs > 0L && clockMs() > recAnchorClockMs) {
                                val elapsedSec = ((clockMs() - recAnchorClockMs + 80L) / 1000L).toInt().coerceAtLeast(0)
                                recAnchorSec + elapsedSec
                            } else {
                                cur.recSeconds + 1
                            }
                            _uiState.value = cur.copy(recSeconds = nextSec)
                            obsResyncTicks++
                            if (obsResyncTicks >= 15) {
                                obsResyncTicks = 0
                                obsClient?.sendGetRecordStatus()
                            }
                        }
                    }
                }
            }
        } else {
            recAnchorClockMs = 0L
            recTickerJob?.cancel()
        }
    }

    private fun updateLocalPresenterTimerTicker(gen: Int, timerState: String) {
        if (timerState == "running" || timerState == "overtime") {
            if (timerAnchorClockMs <= 0L) {
                anchorPresenterClock(_uiState.value.timerRemainingSec, timerState)
            }
            if (presenterTimerJob?.isActive != true) {
                presenterTimerJob = scope.launch {
                    while (gen == generation.get() &&
                        (_uiState.value.timerState == "running" || _uiState.value.timerState == "overtime")
                    ) {
                        delay(1000L)
                        if (gen == generation.get()) {
                            stepLocalPresenterTimerTick()
                        }
                    }
                }
            }
        } else {
            timerAnchorClockMs = 0L
            presenterTimerJob?.cancel()
        }
    }

    internal fun stepLocalPresenterTimerTick(): Boolean {
        val cur = _uiState.value
        if (cur.timerState != "running" && cur.timerState != "overtime") return false
        val prevRem = cur.timerRemainingSec
        val now = clockMs()
        val nextSec = if (timerAnchorClockMs > 0L && now > timerAnchorClockMs) {
            val elapsedSec = ((now - timerAnchorClockMs + 80L) / 1000L).toInt().coerceAtLeast(1)
            timerAnchorRemSec - elapsedSec
        } else {
            prevRem - 1
        }
        val enteredOvertime = (prevRem > 0 && nextSec <= 0 && cur.timerState == "running")
        if (enteredOvertime && !cur.stageTimerShowOvertime) {
            presenterTimerJob?.cancel()
            timerAnchorClockMs = 0L
            val halted = cur.copy(
                timerRemainingSec = 0,
                timerState = "paused",
                stageTimerState = "paused",
                stageTimerRemainingMs = 0L
            )
            _uiState.value = halted
            _events.tryEmit(
                RemoteEvent.StageNudge(
                    message = "Time Up (00:00)",
                    sender = "Timer",
                    accentHex = "EF4444"
                )
            )
            return true
        }
        val nextState = if (nextSec <= 0) "overtime" else cur.timerState
        val updated = cur.copy(
            timerRemainingSec = nextSec,
            timerState = nextState,
            stageTimerState = nextState,
            stageTimerRemainingMs = nextSec * 1000L
        )
        _uiState.value = updated
        if (enteredOvertime) {
            _events.tryEmit(
                RemoteEvent.StageNudge(
                    message = "Time Up — Overtime (${updated.formattedCountdown()})",
                    sender = "Timer",
                    accentHex = "EF4444"
                )
            )
        } else if (prevRem > 120 && nextSec <= 120) {
            _events.tryEmit(
                RemoteEvent.StageNudge(
                    message = "2:00 Remaining",
                    sender = "Timer",
                    accentHex = "F59E0B"
                )
            )
        }
        return true
    }

    internal fun executeLocalTimerCommand(action: String, durationSec: Int = 0): Boolean {
        val cur = _uiState.value
        val activeGen = generation.get()
        return when (action.lowercase()) {
            "timer_start" -> {
                val preset: Int
                val rem: Int
                if (durationSec > 0) {
                    preset = durationSec
                    rem = durationSec
                } else if (cur.timerState == "stopped") {
                    preset = if (cur.timerPresetSec > 0) cur.timerPresetSec else 600
                    rem = preset
                } else {
                    preset = if (cur.timerPresetSec > 0) cur.timerPresetSec else 600
                    rem = computeMonotonicTimerRemaining(cur)
                }
                val nextState = if (rem <= 0) "overtime" else "running"
                _uiState.value = cur.copy(
                    timerState = nextState,
                    timerRemainingSec = rem,
                    timerPresetSec = preset,
                    stageTimerState = nextState,
                    stageTimerRemainingMs = rem * 1000L,
                    stageTimerDurationMs = preset * 1000L
                )
                anchorPresenterClock(rem, nextState)
                DiagnosticLogger.recordBreadcrumb("Timer", "LocalTimerStart", "rem=${rem}s | preset=${preset}s")
                updateLocalPresenterTimerTicker(activeGen, nextState)
                true
            }
            "timer_pause" -> {
                if (cur.timerState == "stopped") {
                    return executeLocalTimerCommand("timer_start", 0)
                }
                if (cur.timerState == "running" || cur.timerState == "overtime") {
                    presenterTimerJob?.cancel()
                    val snapRem = computeMonotonicTimerRemaining(cur)
                    timerAnchorClockMs = 0L
                    _uiState.value = cur.copy(
                        timerState = "paused",
                        timerRemainingSec = snapRem,
                        stageTimerState = "paused",
                        stageTimerRemainingMs = snapRem * 1000L
                    )
                    DiagnosticLogger.recordBreadcrumb("Timer", "LocalTimerPause", "rem=${snapRem}s")
                } else if (cur.timerState == "paused") {
                    val nextState = if (cur.timerRemainingSec <= 0) "overtime" else "running"
                    _uiState.value = cur.copy(
                        timerState = nextState,
                        stageTimerState = nextState,
                        stageTimerRemainingMs = cur.timerRemainingSec * 1000L
                    )
                    anchorPresenterClock(cur.timerRemainingSec, nextState)
                    DiagnosticLogger.recordBreadcrumb("Timer", "LocalTimerResume", "rem=${cur.timerRemainingSec}s")
                    updateLocalPresenterTimerTicker(activeGen, nextState)
                }
                true
            }
            "timer_reset" -> {
                presenterTimerJob?.cancel()
                timerAnchorClockMs = 0L
                val preset = if (durationSec > 0) durationSec else if (cur.timerPresetSec > 0) cur.timerPresetSec else 600
                _uiState.value = cur.copy(
                    timerState = "stopped",
                    timerRemainingSec = preset,
                    timerPresetSec = preset,
                    stageTimerState = "idle",
                    stageTimerRemainingMs = preset * 1000L,
                    stageTimerDurationMs = preset * 1000L
                )
                DiagnosticLogger.recordBreadcrumb("Timer", "LocalTimerReset", "preset=${preset}s")
                true
            }
            else -> false
        }
    }

    internal fun executeLocalObsStandbyToggle(enterStandby: Boolean? = null): Boolean {
        val cur = _uiState.value
        val obs = obsClient
        val wantStandby = enterStandby ?: !cur.isStandby
        if (wantStandby == cur.isStandby) return true
        val brbScene = cur.standbyScene.trim().ifBlank { "BRB" }

        if (wantStandby) {
            localStandbySnapshot = LocalStandbySnapshot(
                previousScene = cur.activeScene,
                wasMuted = cur.isMuted,
                recWasActive = (cur.recState == 1)
            )
            if (!cur.isMuted) {
                obs?.sendSetInputMute(true)
                applyNewMuteState(true)
            }
            if (cur.recState == 1) {
                obs?.sendToggleRecordPause()
            }
            obs?.sendSetCurrentProgramScene(brbScene)
            val prevProg = if (cur.activeScene.isNotBlank() && cur.activeScene != brbScene) cur.activeScene else cur.previousProgramScene
            _uiState.value = _uiState.value.copy(
                isStandby = true,
                previousProgramScene = prevProg,
                activeScene = brbScene
            )
            DiagnosticLogger.recordBreadcrumb(
                "Director",
                "LocalObsStandbyEnter",
                "scene=$brbScene | prev=${cur.activeScene} | wasMuted=${cur.isMuted}"
            )
        } else {
            val snap = localStandbySnapshot
            localStandbySnapshot = null
            var restoredScene = _uiState.value.activeScene
            if (snap != null) {
                if (snap.previousScene.isNotBlank() && snap.previousScene != "Scene") {
                    obs?.sendSetCurrentProgramScene(snap.previousScene)
                    restoredScene = snap.previousScene
                }
                // M1.4 Safe BRB exit: keep mic muted rather than auto-unmuting on return
                obs?.sendSetInputMute(true)
                applyNewMuteState(true)
                if (snap.recWasActive && _uiState.value.recState == 2) {
                    obs?.sendToggleRecordPause()
                }
            }
            _uiState.value = _uiState.value.copy(
                isStandby = false,
                activeScene = restoredScene
            )
            DiagnosticLogger.recordBreadcrumb(
                "Director",
                "LocalObsStandbyExit",
                "restoredScene=$restoredScene"
            )
        }
        return true
    }

    private fun applyNewMuteState(muted: Boolean, isOptimistic: Boolean = false) {
        if (!isOptimistic) {
            optimisticPending = false
            optimisticReconcileJob?.cancel()
            optimisticReconcileJob = null
        }
        val prev = _uiState.value.isMuted
        if (!isOptimistic) {
            configStore.update { it.copy(isMuted = muted) }
        }
        _uiState.value = _uiState.value.copy(
            isMuted = muted,
            voiceWhileMuted = if (muted) _uiState.value.voiceWhileMuted else false
        )
        if (prev != muted) {
            _events.tryEmit(RemoteEvent.MuteChanged(muted))
        }
    }

    private fun armOptimisticReconcile() {
        optimisticPending = true
        optimisticReconcileJob?.cancel()
        val gen = generation.get()
        val delayMs = optimisticReconcileDelayMs.coerceAtLeast(50L)
        optimisticReconcileJob = scope.launch {
            delay(delayMs)
            if (gen != generation.get() || !optimisticPending) return@launch
            optimisticPending = false
            val st = _uiState.value
            if (!st.connected) return@launch
            when {
                st.usingBridge && bridgeClient != null -> bridgeClient?.sendSyncRequest()
                st.channelType == ChannelType.DIRECT_OBS && obsClient != null -> obsClient?.sendGetInputMute()
                st.channelType == ChannelType.WAN_RELAY && relayClient != null -> relayClient?.sendSyncRequest()
            }
        }
    }

    fun sendPptNext(source: String = "quick_menu"): Boolean =
        sendDirectorAction(
            bridgeAction = { it.sendPptNext(source) },
            obsAction = null,
            relayAction = { it.sendPptNext() }
        )

    fun sendPptPrev(source: String = "quick_menu"): Boolean =
        sendDirectorAction(
            bridgeAction = { it.sendPptPrev(source) },
            obsAction = null,
            relayAction = { it.sendPptPrev() }
        )

    fun sendStartSlideshow(source: String = "podium"): Boolean =
        sendDirectorAction(
            bridgeAction = { it.sendStartSlideshow(source) },
            obsAction = null,
            relayAction = { it.sendStartSlideshow() }
        )

    fun sendToggleRecord(source: String = "quick_menu"): Boolean =
        sendDirectorAction(
            bridgeAction = { it.sendToggleRecord(source) },
            obsAction = { it.sendToggleRecord() },
            relayAction = { it.sendToggleRecord() }
        )

    fun sendPauseRecord(source: String = "quick_menu"): Boolean =
        sendDirectorAction(
            bridgeAction = { it.sendPauseRecord(source) },
            obsAction = { obs ->
                val ok = obs.sendToggleRecordPause()
                val cur = _uiState.value
                if (ok && (cur.recState == 1 || cur.recState == 2)) {
                    val nextSt = if (cur.recState == 1) 2 else 1
                    _uiState.value = cur.copy(recState = nextSt)
                    updateLocalRecTicker(generation.get(), nextSt)
                }
                ok
            },
            relayAction = { it.sendPauseRecord() }
        )

    fun sendSplitRecord(source: String = "quick_menu"): Boolean =
        sendDirectorAction(
            bridgeAction = { it.sendSplitRecord(source) },
            obsAction = { it.sendSplitRecordFile() },
            relayAction = { it.sendSplitRecord() }
        )

    fun sendToggleStandby(source: String = "quick_menu"): Boolean =
        sendDirectorAction(
            bridgeAction = { it.sendToggleStandby(source) },
            obsAction = { executeLocalObsStandbyToggle() },
            relayAction = { it.sendToggleStandby() }
        )

    fun sendEmergencyPanic(active: Boolean? = null, source: String = "quick_menu"): Boolean =
        sendDirectorAction(
            bridgeAction = { it.sendEmergencyPanic(active, source) },
            obsAction = { obs ->
                val want = active ?: !_uiState.value.isPanic
                if (want) {
                    obs.sendSetInputMute(true)
                    applyNewMuteState(true)
                    val brb = _uiState.value.standbyScene.trim().ifBlank { "BRB" }
                    obs.sendSetCurrentProgramScene(brb)
                    if (_uiState.value.recState == 1) obs.sendToggleRecordPause()
                }
                _uiState.value = _uiState.value.copy(isPanic = want, panicUnmuteLocked = want)
                true
            },
            relayAction = { it.sendToggleStandby() }
        )

    fun sendSwitchScene(sceneName: String, source: String = "director"): Boolean =
        sendDirectorAction(
            bridgeAction = { it.sendSwitchScene(sceneName, source) },
            obsAction = { obs ->
                val clean = sceneName.trim()
                obs.sendSetCurrentProgramScene(clean)
            },
            relayAction = { it.sendSwitchScene(sceneName) }
        )

    fun sendSetPreviewScene(sceneName: String, source: String = "director"): Boolean =
        sendDirectorAction(
            bridgeAction = { it.sendSetPreviewScene(sceneName, source) },
            obsAction = { obs -> obs.sendSetCurrentPreviewScene(sceneName.trim()) },
            relayAction = { false }
        )

    fun sendAudioHandoff(mode: String, source: String = "director"): Boolean =
        sendDirectorAction(
            bridgeAction = { it.sendAudioHandoff(mode, source) },
            obsAction = { false },
            relayAction = { false }
        )

    fun sendSaveReplayBuffer(source: String = "director"): Boolean =
        sendDirectorAction(
            bridgeAction = { it.sendSaveReplayBuffer(source) },
            obsAction = { false },
            relayAction = { false }
        )

    fun sendAddBookmark(label: String, source: String = "quick_menu"): Boolean =
        sendBridgeDeckAction { it.sendAddBookmark(label, source) }

    fun sendSessionReset(revokeGuests: Boolean = true, source: String = "director"): Boolean =
        sendDirectorAction(
            bridgeAction = { it.sendSessionReset(revokeGuests, source) },
            obsAction = { false },
            relayAction = { false }
        )

    fun traceConnectionSteps(): List<String> {
        val st = _uiState.value
        return listOf(
            "1. Host/mDNS: ${st.activeHost.ifBlank { "not set" }}",
            "2. UDP :4457: Discovery ${if (st.activeHost.isNotBlank()) "OK" else "waiting"}",
            "3. Bridge TCP: ${if (st.usingBridge) "CONNECTED" else if (st.usingRelayFallback) "RELAY" else "OFFLINE"}",
            "4. Auth/Role: ${if (st.connected) st.remoteRole else "unauthenticated"}",
            "5. OBS/Mic: ${if (st.connected || st.usingDirectObsFallback) "READY" else "OFFLINE"}"
        )
    }

    fun sendTransitionScene(source: String = "director"): Boolean =
        sendDirectorAction(
            bridgeAction = { it.sendTransitionScene(source) },
            obsAction = { obs ->
                val cur = _uiState.value
                if (cur.studioModeActive) {
                    obs.sendTriggerStudioModeTransition()
                } else {
                    val target = resolveNonStudioTransitionTarget(cur)
                    if (target.isNotBlank()) {
                        obs.sendSetCurrentProgramScene(target)
                    } else {
                        _events.tryEmit(RemoteEvent.ToastMessage("Need at least 2 OBS scenes (or Studio Mode) to transition."))
                        false
                    }
                }
            },
            relayAction = { it.sendTransitionScene() }
        )

    fun dismissVersionMismatch() {
        val cur = _uiState.value
        val key = cur.versionMismatchPairKey
        if (key.isNotEmpty()) {
            _uiState.value = cur.copy(versionMismatchDismissedKey = key)
        }
    }

    fun sendResetActiveScene(source: String = "hud"): Boolean =
        sendDirectorAction(
            bridgeAction = { it.sendResetActiveScene(source) },
            obsAction = { obs ->
                val curScene = _uiState.value.activeScene.trim()
                if (curScene.isBlank() || curScene == "Scene") {
                    _events.tryEmit(RemoteEvent.ToastMessage("No active OBS scene selected to reset."))
                    false
                } else {
                    obs.sendResetSceneSources(curScene, configStore.current.sceneResetDelayMs.toLong())
                }
            },
            relayAction = { it.sendResetActiveScene() }
        )

    fun sendResetStagedScene(source: String = "hud"): Boolean {
        if (_uiState.value.isTallyOnly) {
            _events.tryEmit(RemoteEvent.ToastMessage("Read-only Tally-Only role cannot reset staged OBS sources."))
            return false
        }
        val st = _uiState.value
        val prevSc = st.previewScene.trim()
        val progSc = st.activeScene.trim()
        if (!st.studioModeActive || prevSc.isEmpty() || prevSc.equals(progSc, ignoreCase = true)) {
            _events.tryEmit(RemoteEvent.ToastMessage("Enable Studio Mode with a different Preview scene to reset staged sources"))
            return false
        }
        return sendDirectorAction(
            bridgeAction = { it.sendResetStagedScene(source) },
            obsAction = { obs ->
                obs.sendResetSceneSources(prevSc, configStore.current.sceneResetDelayMs.toLong(), excludeLiveProgramScene = progSc)
            },
            relayAction = { it.sendResetStagedScene() }
        )
    }

    fun sendToggleFreezeFilter(mode: String = "toggle", source: String = "hud"): Boolean {
        if (_uiState.value.isTallyOnly) {
            _events.tryEmit(RemoteEvent.ToastMessage("Read-only Tally-Only role cannot toggle Freeze Filter."))
            return false
        }
        if (!_uiState.value.freezeFilterAvailable) {
            _events.tryEmit(RemoteEvent.ToastMessage("No Freeze filter on active scene"))
            return false
        }
        return sendDirectorAction(
            bridgeAction = { it.sendToggleFreezeFilter(mode, source) },
            obsAction = { obs -> obs.sendToggleFreezeFilter(mode) },
            relayAction = { it.sendToggleFreezeFilter(mode) }
        )
    }

    fun executeFreezeGestureAction(
        action: com.saabithjiffry.presentersync.remote.input.FreezeGestureAction,
        source: String = "hud"
    ): Boolean {
        if (_uiState.value.isTallyOnly) {
            _events.tryEmit(RemoteEvent.ToastMessage("Read-only Tally-Only role cannot toggle Freeze Filter."))
            return false
        }
        if (!_uiState.value.freezeFilterAvailable) {
            _events.tryEmit(RemoteEvent.ToastMessage("No Freeze filter on active scene"))
            return false
        }
        return when (action) {
            com.saabithjiffry.presentersync.remote.input.FreezeGestureAction.NONE -> false
            com.saabithjiffry.presentersync.remote.input.FreezeGestureAction.TOGGLE_FREEZE_FILTER ->
                sendToggleFreezeFilter("toggle", source)
            com.saabithjiffry.presentersync.remote.input.FreezeGestureAction.ENABLE_FREEZE_FILTER ->
                sendToggleFreezeFilter("enable", source)
            com.saabithjiffry.presentersync.remote.input.FreezeGestureAction.DISABLE_FREEZE_FILTER ->
                sendToggleFreezeFilter("disable", source)
        }
    }

    fun executeRecordGestureAction(
        action: com.saabithjiffry.presentersync.remote.input.RecordGestureAction,
        source: String = "hud"
    ): Boolean {
        if (_uiState.value.isTallyOnly) {
            _events.tryEmit(RemoteEvent.ToastMessage("Read-only Tally-Only role cannot control OBS recording."))
            return false
        }
        val recActive = _uiState.value.recState != 0
        return when (action) {
            com.saabithjiffry.presentersync.remote.input.RecordGestureAction.NONE,
            com.saabithjiffry.presentersync.remote.input.RecordGestureAction.OPEN_QUICK_MENU -> false
            com.saabithjiffry.presentersync.remote.input.RecordGestureAction.START_REC ->
                if (!recActive) sendToggleRecord(source) else false
            com.saabithjiffry.presentersync.remote.input.RecordGestureAction.PAUSE_RESUME_REC ->
                if (recActive) sendPauseRecord(source) else false
            com.saabithjiffry.presentersync.remote.input.RecordGestureAction.STOP_REC ->
                if (recActive) sendToggleRecord(source) else false
        }
    }

    fun sendTimerCommand(action: String, durationSec: Int = 0, source: String = "director"): Boolean {
        val st = _uiState.value
        if (st.connected && st.isTallyOnly) {
            _events.tryEmit(RemoteEvent.ToastMessage("Read-only Tally-Only role cannot control presenter timer."))
            return false
        }
        val bridge = bridgeClient
        if (st.connected && bridge != null && st.usingBridge) {
            return bridge.sendTimerCommand(action, durationSec, source)
        }
        val relay = relayClient
        if (st.connected && relay != null && !st.usingDirectObsFallback) {
            return relay.sendTimerCommand(action, durationSec)
        }
        if (st.usingDirectObsFallback || obsClient != null) {
            return executeLocalTimerCommand(action, durationSec)
        }
        _events.tryEmit(RemoteEvent.ToastMessage("Director controls require an active Host Bridge, Direct OBS, or Relay connection."))
        return false
    }

    fun sendStageTimerControl(action: String, durationSec: Int = 0, deltaSec: Int = 300, source: String = "podium"): Boolean {
        val st = _uiState.value
        if (st.connected && st.isTallyOnly) {
            _events.tryEmit(RemoteEvent.ToastMessage("Read-only Tally-Only role cannot control stage timer."))
            return false
        }
        val bridge = bridgeClient
        if (st.connected && bridge != null && st.usingBridge) {
            return bridge.sendStageTimerControl(action, durationSec, deltaSec, source)
        }
        val mapped = when (action) {
            "toggle", "pause", "resume" -> "timer_pause"
            "reset", "stop" -> "timer_reset"
            else -> "timer_start"
        }
        return sendTimerCommand(mapped, durationSec, source)
    }

    fun sendDualDeckControl(subAction: String, slideIndex: Int = 0, source: String = "podium"): Boolean {
        val st = _uiState.value
        if (st.connected && st.isTallyOnly) {
            _events.tryEmit(RemoteEvent.ToastMessage("Read-only Tally-Only role cannot control Dual-Deck Sync."))
            return false
        }
        val bridge = bridgeClient
        if (st.connected && bridge != null && st.usingBridge) {
            return bridge.sendDualDeckControl(subAction, slideIndex, source)
        }
        val relay = relayClient
        if (st.connected && relay != null && st.usingRelay) {
            return relay.sendDualDeckControl(subAction, slideIndex)
        }
        _events.tryEmit(RemoteEvent.ToastMessage("Dual-Deck Sync requires an active Host Bridge or WAN Relay connection."))
        return false
    }

    fun sendMarkEditPoint(label: String = "", source: String = "podium"): Boolean {
        val st = _uiState.value
        if (st.connected && st.isTallyOnly) {
            _events.tryEmit(RemoteEvent.ToastMessage("Read-only Tally-Only role cannot mark edit points."))
            return false
        }
        val bridge = bridgeClient
        if (st.connected && bridge != null && st.usingBridge) {
            return bridge.sendMarkEditPoint(label, source)
        }
        return false
    }

    fun sendStageNudge(message: String, accentHex: String = "F59E0B"): Boolean =
        sendDirectorAction(
            bridgeAction = { it.sendStageNudge(message, accentHex = accentHex) },
            obsAction = null,
            relayAction = { it.sendStageNudge(message) }
        )

    fun sendNudgeAck(nudgeId: String): Boolean =
        sendBridgeDeckAction { it.sendNudgeAck(nudgeId) }

    fun sendPresenterSignal(message: String, urgency: String = "sticky"): Boolean =
        sendBridgeDeckAction { it.sendPresenterSignal(message, urgency) }

    private fun sendBridgeDeckAction(action: (HostBridgeClient) -> Boolean): Boolean {
        val st = _uiState.value
        if (st.connected && st.isTallyOnly) {
            _events.tryEmit(RemoteEvent.ToastMessage("Read-only Tally-Only role cannot control host/OBS."))
            return false
        }
        val bridge = bridgeClient
        if (!st.connected || bridge == null || !st.usingBridge) {
            _events.tryEmit(RemoteEvent.ToastMessage("Deck controls require Primary Host Bridge connection."))
            return false
        }
        return action(bridge)
    }

    private fun sendDirectorAction(
        bridgeAction: (HostBridgeClient) -> Boolean,
        obsAction: ((ObsWebSocketClient) -> Boolean)? = null,
        relayAction: (RelayClient) -> Boolean
    ): Boolean {
        val st = _uiState.value
        if (st.connected && st.isTallyOnly) {
            _events.tryEmit(RemoteEvent.ToastMessage("Read-only Tally-Only role cannot control host/OBS."))
            return false
        }
        val bridge = bridgeClient
        if (st.connected && bridge != null && st.usingBridge) {
            return bridgeAction(bridge)
        }
        val obs = obsClient
        if (obsAction != null && obs != null && (st.usingDirectObsFallback || st.connected)) {
            return obsAction(obs)
        }
        val relay = relayClient
        if (st.connected && relay != null) {
            return relayAction(relay)
        }
        _events.tryEmit(RemoteEvent.ToastMessage("Director controls require an active Primary Host Bridge, Direct OBS, or Relay connection."))
        return false
    }

    fun toggleMuteFromHud(): Boolean = toggleMuteInternal("hud")

    fun toggleMuteFromClicker(): Boolean = toggleMuteInternal("clicker")

    private fun toggleMuteInternal(source: String): Boolean {
        if (_uiState.value.connected && _uiState.value.isTallyOnly) {
            _events.tryEmit(RemoteEvent.ToastMessage("Read-only Tally-Only role cannot control host/OBS."))
            return false
        }
        val targetMuted = !_uiState.value.isMuted
        val sent = dispatchMuteCommand(
            bridgeSend = { it.sendToggleMute(source) },
            obsSend = { it.sendToggleInputMute() },
            relaySend = { it.sendSetMute(targetMuted) }
        )
        if (sent) {
            applyNewMuteState(targetMuted, isOptimistic = true)
            armOptimisticReconcile()
        }
        return sent
    }

    fun setMuteFromHud(targetMuted: Boolean): Boolean = setMuteInternal(targetMuted)

    fun setMuteFromClicker(targetMuted: Boolean): Boolean = setMuteInternal(targetMuted)

    private fun setMuteInternal(targetMuted: Boolean): Boolean {
        if (_uiState.value.connected && _uiState.value.isTallyOnly) {
            _events.tryEmit(RemoteEvent.ToastMessage("Read-only Tally-Only role cannot control host/OBS."))
            return false
        }
        val sent = dispatchMuteCommand(
            bridgeSend = { it.sendSetMute(targetMuted) },
            obsSend = { it.sendSetInputMute(targetMuted) },
            relaySend = { it.sendSetMute(targetMuted) }
        )
        if (sent) {
            applyNewMuteState(targetMuted, isOptimistic = true)
            armOptimisticReconcile()
        }
        return sent
    }

    private fun dispatchMuteCommand(
        bridgeSend: (HostBridgeClient) -> Boolean,
        obsSend: (ObsWebSocketClient) -> Boolean,
        relaySend: (RelayClient) -> Boolean
    ): Boolean {
        if (!_uiState.value.connected) {
            _events.tryEmit(RemoteEvent.ToastMessage("PresenterSync Remote: Not connected to OBS host"))
            return false
        }
        val bridge = bridgeClient
        if (bridge != null && bridgeSend(bridge)) return true
        obsClient?.let { return obsSend(it) }
        relayClient?.let { return relaySend(it) }
        return false
    }

    suspend fun pairByCode(
        codeInput: String,
        fallbackHostInput: String,
        bridgePortInput: Int = AppConstants.DEFAULT_BRIDGE_PORT,
        forceWanRelay: Boolean? = null,
        onProgress: (String) -> Unit
    ): String {
        val cleanCode = codeInput.trim()
        if (cleanCode.isEmpty()) return "Error: Enter a Session Code (e.g. K7M-9P2) or Internet Pairing Code (PS-...)."

        val useWan = forceWanRelay ?: SessionPairingClient.isWanRelayCode(cleanCode)
        if (useWan) {
            configStore.update { prev ->
                prev.copy(
                    networkMode = NetworkMode.INTERNET,
                    internetPairingCode = cleanCode,
                    firstRun = false
                )
            }
            reconnectNow()
            return "✓ Configured Internet Relay code $cleanCode. Connecting..."
        }

        val devId = SessionPairingClient.getOrCreateDeviceId(context)
        return when (val res = SessionPairingClient.discoverAndPairLan(
            context = context,
            httpClient = httpClient,
            mdnsResolver = mdnsResolver,
            sessionCode = cleanCode,
            fallbackHostCandidates = fallbackHostInput,
            bridgePort = bridgePortInput,
            deviceId = devId,
            onProgress = onProgress
        )) {
            is PairingResult.Success -> {
                val b = res.bundle
                val candidates = SessionPairingClient.buildCandidateAddressList(b.pairedIp, b)
                    .ifBlank { fallbackHostInput.trim().ifBlank { b.pairedIp } }
                configStore.update { prev ->
                    prev.copy(
                        networkMode = NetworkMode.LAN,
                        sessionPairingCode = cleanCode.uppercase(),
                        sessionToken = b.sessionToken,
                        pairedHostUuid = b.hostUuid.ifBlank { prev.pairedHostUuid },
                        hostAddress = candidates,
                        hostPort = b.obsPort,
                        bridgePort = b.bridgePort,
                        obsPassword = b.obsPassword,
                        targetMicName = b.targetMicName,
                        internetPairingCode = b.internetPairingCode.ifBlank { prev.internetPairingCode },
                        isMuted = b.isMuted,
                        directObsFallbackAllowed = b.allowDirectObsFallback,
                        firstRun = false
                    )
                }
                reconnectNow()
                "✓ Paired with ${b.hostName} (${b.pairedIp})! Connected via Bridge :${b.bridgePort}."
            }
            is PairingResult.Error -> "✕ ${res.message}"
        }
    }

    fun applyDeepLinkAsync(payload: ParsedConnectionPayload) {
        scope.launch {
            val msg = applyDeepLinkPayload(payload)
            logInfo("Deep link applied: $msg")
            _events.tryEmit(RemoteEvent.ToastMessage(msg))
        }
    }

    suspend fun applyDeepLinkPayload(
        payload: ParsedConnectionPayload,
        onProgress: (String) -> Unit = {}
    ): String {
        configStore.update { prev ->
            val hostUuidChanged = payload.hostUuid.isNotBlank() &&
                prev.pairedHostUuid.isNotBlank() &&
                !prev.pairedHostUuid.equals(payload.hostUuid, ignoreCase = true)
            val hostsChanged = payload.hostsCsv.isNotBlank() &&
                prev.hostAddress.isNotBlank() &&
                !prev.hostAddress.equals(payload.hostsCsv, ignoreCase = true) &&
                (payload.hostUuid.isBlank() || prev.pairedHostUuid.isBlank())
            val relayCodeChanged = payload.internetPairingCode.isNotBlank() &&
                prev.internetPairingCode.isNotBlank() &&
                !prev.internetPairingCode.equals(payload.internetPairingCode, ignoreCase = true)
            val isNewHostTarget = hostUuidChanged || hostsChanged || relayCodeChanged
            prev.copy(
                networkMode = payload.networkMode,
                hostAddress = payload.hostsCsv.ifBlank { if (isNewHostTarget) "" else prev.hostAddress },
                hostPort = payload.obsPort,
                bridgePort = payload.bridgePort,
                sessionToken = if (isNewHostTarget) "" else prev.sessionToken,
                obsPassword = if (payload.obsPassword.isNotEmpty()) payload.obsPassword else if (isNewHostTarget) "" else prev.obsPassword,
                targetMicName = payload.targetMicName.ifBlank { prev.targetMicName },
                sessionPairingCode = payload.sessionCode.ifBlank { if (isNewHostTarget) "" else prev.sessionPairingCode },
                internetPairingCode = payload.internetPairingCode.ifBlank { if (isNewHostTarget) "" else prev.internetPairingCode },
                relayBaseUrl = if (payload.relayBaseUrl.isNotBlank()) {
                    RelayCrypto.normalizeRelayBaseUrl(payload.relayBaseUrl)
                } else if (isNewHostTarget) {
                    RelayCrypto.DEFAULT_RELAY_BASE_URL
                } else {
                    prev.relayBaseUrl
                },
                enableRelayFallback = if (payload.internetPairingCode.isNotBlank()) true else if (isNewHostTarget) false else prev.enableRelayFallback,
                directObsFallbackAllowed = if (isNewHostTarget) payload.obsPassword.isNotEmpty() else prev.directObsFallbackAllowed,
                pairedHostUuid = payload.hostUuid.ifBlank { if (isNewHostTarget) "" else prev.pairedHostUuid },
                hudColorPreset = if (payload.hudColorPreset.isNotBlank()) {
                    HudColorPalettes.normalize(payload.hudColorPreset)
                } else {
                    prev.hudColorPreset
                },
                customLiveHex = if (payload.customLiveHex.isNotBlank()) {
                    HudColorPalettes.normalizeColorHex(payload.customLiveHex, prev.customLiveHex)
                } else {
                    prev.customLiveHex
                },
                customMutedHex = if (payload.customMutedHex.isNotBlank()) {
                    HudColorPalettes.normalizeColorHex(payload.customMutedHex, prev.customMutedHex)
                } else {
                    prev.customMutedHex
                },
                firstRun = false
            )
        }
        val effectivePw = payload.obsPassword.ifEmpty { configStore.current.obsPassword }
        val canAutoWanBootstrap = payload.sessionCode.isNotBlank() &&
            payload.internetPairingCode.isNotBlank() &&
            configStore.current.enableRelayEncryption
        val needsPwPrompt = payload.requiresRelayPassword && effectivePw.isBlank() && payload.internetPairingCode.isNotBlank() && !canAutoWanBootstrap
        if (payload.networkMode == NetworkMode.LAN && payload.sessionCode.isNotBlank()) {
            val res = pairByCode(
                codeInput = payload.sessionCode,
                fallbackHostInput = payload.hostsCsv,
                bridgePortInput = payload.bridgePort,
                forceWanRelay = false,
                onProgress = onProgress
            )
            if (res.startsWith("✓")) {
                return res
            }
            val isExplicitAuthError = res.contains("401") || res.contains("invalid", ignoreCase = true) || res.contains("locked", ignoreCase = true)
            reconnectNow()
            if (!isExplicitAuthError && payload.internetPairingCode.isNotBlank()) {
                return if (needsPwPrompt) {
                    "⚠ Host uses an OBS Password — enter it to unlock encrypted WAN Relay (${payload.internetPairingCode})."
                } else {
                    "✓ LAN unreachable — switched to WAN Relay (${payload.internetPairingCode})."
                }
            }
            val detail = res.removePrefix("✕ ").trim()
            return "✓ Loaded QR host profile (${payload.hostsCsv}); connecting directly ($detail)."
        }
        reconnectNow()
        return if (payload.networkMode == NetworkMode.INTERNET) {
            if (needsPwPrompt) {
                "⚠ Host uses an OBS Password — enter it to unlock encrypted WAN Relay (${payload.internetPairingCode})."
            } else {
                "✓ Loaded Internet Relay profile (${payload.internetPairingCode}). Connecting..."
            }
        } else {
            "✓ Loaded host profile (${payload.hostsCsv}:${payload.obsPort}). Connecting..."
        }
    }

    suspend fun testConnection(
        networkMode: NetworkMode,
        hostAddress: String,
        portStr: String,
        password: String,
        pairingCode: String,
        onProgress: (String) -> Unit,
        relayBaseUrl: String = configStore.current.relayBaseUrl
    ): String = withContext(Dispatchers.IO) {
        if (networkMode == NetworkMode.INTERNET) {
            val cleanPair = pairingCode.trim()
            if (cleanPair.isEmpty()) return@withContext "Error: Please enter your Internet Pairing Code."
            val normBase = RelayCrypto.normalizeRelayBaseUrl(relayBaseUrl)
            onProgress("Testing Internet Relay ($cleanPair)...")
            val topic = RelayCrypto.getInternetRelayTopic(cleanPair)
            val expectedTok = RelayCrypto.getInternetRelayAuthToken(cleanPair, password)
            val wsUrl = RelayCrypto.buildRelayWsUrl(normBase, topic)
            val pubUrl = RelayCrypto.buildRelayPublishUrl(normBase, topic)
            val result = kotlinx.coroutines.CompletableDeferred<String>()
            var testWs: WebSocket? = null
            try {
                testWs = httpClient.newWebSocket(Request.Builder().url(wsUrl).build(), object : WebSocketListener() {
                    override fun onOpen(webSocket: WebSocket, response: Response) {
                        val pkt = RelayCrypto.formatEncryptedRelayPacket(
                            src = "remote",
                            cmd = "sync_req",
                            data = "0",
                            pairingCode = cleanPair,
                            password = password,
                            seq = 1L,
                            ts = System.currentTimeMillis() / 1000L,
                            sid = RelayCrypto.generateSessionId()
                        )
                        val req = Request.Builder()
                            .url(pubUrl)
                            .header("Cache-Control", "no-cache")
                            .post(pkt.toRequestBodyCompat())
                            .build()
                        try {
                            httpClient.newCall(req).execute().close()
                        } catch (_: Exception) {
                        }
                    }

                    override fun onMessage(webSocket: WebSocket, text: String) {
                        val pkt = RelayCrypto.parseRelayEnvelope(
                            rawMsg = text,
                            pairingCode = cleanPair,
                            password = password,
                            replayGuard = null,
                            allowLegacy = configStore.current.allowLegacyPlaintextRelay
                        )
                        if (pkt != null) {
                            if (!pkt.ok) {
                                if (pkt.authError) {
                                    result.complete("✕ Auth/Encryption mismatch on Internet Relay (Check OBS Password)")
                                }
                                return
                            }
                            if (pkt.src == "host") {
                                if (pkt.cmd == "auth_error" || pkt.auth != expectedTok) {
                                    result.complete("✕ Auth failed on Internet Relay (Check OBS Password)")
                                } else if (pkt.cmd == "state") {
                                    result.complete("✓ Connected to Primary Host via Internet Relay ($cleanPair)!")
                                }
                            }
                        }
                    }

                    override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) {
                        result.complete("✕ Could not reach Internet Relay (${t.message ?: "check internet"})")
                    }
                })
                val res = withTimeoutOrNull(2800L) { result.await() }
                    ?: "✓ Connected to Internet Relay ($cleanPair) - Waiting for Host response"
                return@withContext res
            } finally {
                try { testWs?.close(1000, "test complete") } catch (_: Exception) {}
            }
        }

        val port = portStr.trim().toIntOrNull()
        if (port == null || port !in 1..65535) {
            return@withContext "Error: Port must be between 1 and 65535."
        }
        if (hostAddress.trim().isEmpty()) {
            return@withContext "Error: No valid host address provided."
        }

        val endpoints = EndpointParser.parseCandidateEndpoints(hostAddress, port)
        endpoints.forEachIndexed { idx, cand ->
            onProgress("Testing ${cand.raw} (${idx + 1}/${endpoints.size})...")
            val resolved = resolveCandidateHost(cand.host, mdnsTimeoutMs = null)
            val url = "${cand.scheme}://$resolved:${cand.port}${cand.path}"
            val probe = probeObsCandidate(url, password, cand.raw, idx + 1, endpoints.size)
            if (probe != null) return@withContext probe
        }
        "✕ All ${endpoints.size} candidate(s) unreachable (Check IP, Port & Firewall)"
    }

    private suspend fun probeObsCandidate(
        wsUrl: String,
        password: String,
        rawLabel: String,
        idx: Int,
        total: Int
    ): String? {
        val deferred = kotlinx.coroutines.CompletableDeferred<String?>()
        var wsRef: WebSocket? = null
        try {
            wsRef = httpClient.newWebSocket(Request.Builder().url(wsUrl).build(), object : WebSocketListener() {
                override fun onMessage(webSocket: WebSocket, text: String) {
                    val root = try { JSONObject(text) } catch (_: Exception) { return }
                    when (root.optInt("op", -1)) {
                        0 -> {
                            val d = root.optJSONObject("d")
                            val authObj = d?.optJSONObject("authentication")
                            val auth = if (authObj != null) {
                                val salt = authObj.optString("salt", "")
                                val chal = authObj.optString("challenge", "")
                                if (salt.isNotEmpty() && chal.isNotEmpty()) {
                                    RelayCrypto.computeObsAuthResponse(password, salt, chal)
                                } else null
                            } else null
                            val identify = JSONObject().apply {
                                put("op", 1)
                                put("d", JSONObject().apply {
                                    put("rpcVersion", 1)
                                    put("eventSubscriptions", 0)
                                    if (!auth.isNullOrEmpty()) put("authentication", auth)
                                })
                            }
                            webSocket.send(identify.toString())
                        }
                        2 -> deferred.complete("✓ Connected to $rawLabel ($idx/$total)!")
                    }
                }

                override fun onClosing(webSocket: WebSocket, code: Int, reason: String) {
                    if (code == 4009) {
                        deferred.complete("✕ Auth failed on $rawLabel (Wrong OBS password)")
                    } else {
                        deferred.complete(null)
                    }
                }

                override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) {
                    deferred.complete(null)
                }
            })
            return withTimeoutOrNull(3000L) { deferred.await() }
        } finally {
            try { wsRef?.close(1000, "probe done") } catch (_: Exception) {}
        }
    }

    private fun String.toRequestBodyCompat() =
        this.toRequestBody("text/plain; charset=utf-8".toMediaType())

    private fun registerNetworkCallback() {
        if (networkCallbackRegistered) return
        try {
            val req = NetworkRequest.Builder()
                .addCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
                .build()
            connectivityManager?.registerNetworkCallback(req, networkCallback)
            networkCallbackRegistered = true
        } catch (_: Exception) {
        }
    }

    private fun unregisterNetworkCallback() {
        if (!networkCallbackRegistered) return
        try {
            connectivityManager?.unregisterNetworkCallback(networkCallback)
        } catch (_: Exception) {
        }
        networkCallbackRegistered = false
    }

    companion object {
        const val BRIDGE_CONNECT_TIMEOUT_MS = 1800L
        const val OBS_HANDSHAKE_TIMEOUT_MS = 6000L
        const val RELAY_HANDSHAKE_TIMEOUT_MS = 8000L
        const val MAX_RECONNECT_BACKOFF_MS = 30_000L
        const val OPTIMISTIC_RECONCILE_DELAY_MS = 300L
        const val BRIDGE_REPROMOTE_INTERVAL_MS = 8000L
        const val HEALTH_PROBE_TIMEOUT_MS = 500L
        const val PONG_TIMEOUT_MS = 2500L
        const val WAKE_STALENESS_MS = 25_000L

        internal fun computeReconnectBackoffMs(
            attempt: Int,
            baseMs: Long = AppConstants.RECONNECT_DELAY_MS,
            maxMs: Long = MAX_RECONNECT_BACKOFF_MS
        ): Long {
            val safeBase = baseMs.coerceAtLeast(10L)
            val safeMax = maxMs.coerceAtLeast(safeBase)
            val exp = attempt.coerceIn(0, 4)
            return minOf(safeMax, safeBase * (1L shl exp))
        }

        internal fun resolveNonStudioTransitionTarget(state: ConnectionUiState): String {
            val active = state.activeScene.trim()
            val preview = state.previewScene.trim()
            if (preview.isNotBlank() && preview != active) return preview
            val prevProg = state.previousProgramScene.trim()
            if (prevProg.isNotBlank() && prevProg != active) return prevProg
            val scenes = state.scenes
            if (scenes.size >= 2) {
                val curIdx = scenes.indexOfFirst { it == active }
                val nextIdx = if (curIdx >= 0) (curIdx + 1) % scenes.size else 0
                var candidate = scenes[nextIdx].trim()
                if (candidate == active) {
                    candidate = scenes[(nextIdx + 1) % scenes.size].trim()
                }
                if (candidate.isNotBlank() && candidate != active) return candidate
            }
            return ""
        }
    }
}
