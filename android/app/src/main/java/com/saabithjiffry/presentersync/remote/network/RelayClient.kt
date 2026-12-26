package com.saabithjiffry.presentersync.remote.network

import com.saabithjiffry.presentersync.remote.config.AppConstants
import okhttp3.Call
import okhttp3.Callback
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import org.json.JSONObject
import java.io.IOException
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicLong

interface RelaySessionCallbacks {
    fun onRelayConnected()
    fun onFrameReceived() {}
    fun onHostStateSynced() {}
    fun onRelayAuthFailed()
    fun onRelayMuteState(muted: Boolean)
    fun onRelayDirectorState(
        isStandby: Boolean,
        recState: Int,
        timerState: String,
        timerRemainingSec: Int,
        timerPresetSec: Int,
        activeScene: String
    ) {}
    fun onRelayTelemetryState(telemetry: RelayTelemetryState) {}
    fun onRelayWarning(code: String, message: String) {}
    fun onRelayObsFallbackProvisioned(port: Int, targetMic: String, password: String, directObsAllowed: Boolean) {}
    fun onRelayBootstrapDenied(reason: String) {}
    fun onStageNudgeReceived(message: String, sender: String, accentHex: String) {}
    fun onCloseRemoteSignal()
    fun onRelayDisconnected(reason: String)
}

class RelayClient(
    private val httpClient: OkHttpClient,
    private val pairingCode: String,
    private val password: String,
    private val callbacks: RelaySessionCallbacks,
    private val httpBaseUrl: String = AppConstants.NTFY_BASE_URL,
    private val wsBaseUrl: String? = null,
    private val enableEncryption: Boolean = true,
    private val allowLegacyPlaintext: Boolean = false,
    private val sessionPairingCode: String = "",
    private val deviceId: String = "",
    private val deviceName: String = "Android Remote"
) {
    private val topic = RelayCrypto.getInternetRelayTopic(pairingCode)
    private val bootstrapSecret = RelayCrypto.getBootstrapSecret(sessionPairingCode)
    @Volatile
    private var activePassword: String = password
    @Volatile
    private var activeAuthToken: String = RelayCrypto.getInternetRelayAuthToken(pairingCode, password)
    private val normalizedHttpBase = RelayCrypto.normalizeRelayBaseUrl(httpBaseUrl)
    private val closed = AtomicBoolean(false)
    private val peerLegacy = AtomicBoolean(false)
    private val outSeq = AtomicLong(0L)
    private val bootstrapOutSeq = AtomicLong(0L)
    private val sessionId = RelayCrypto.generateSessionId()
    private val replayGuard = RelayReplayGuard()
    private val bootstrapReplayGuard = RelayReplayGuard()
    private val lastSyncReqMs = AtomicLong(0L)
    private val lastBootstrapReqMs = AtomicLong(0L)
    private val consecutivePublishFailures = AtomicInteger(0)
    private data class PendingBootstrap(
        val reqNonce: String,
        val keyPair: RelayCrypto.EcdhKeyPair,
        val sentAtMs: Long
    )
    @Volatile
    private var pendingBootstrap: PendingBootstrap? = null
    private var webSocket: WebSocket? = null
    private val wsHttpClient: OkHttpClient by lazy {
        httpClient.newBuilder()
            .pingInterval(25L, TimeUnit.SECONDS)
            .build()
    }

    fun resolveWsUrl(): String {
        if (topic.isEmpty()) return ""
        return if (!wsBaseUrl.isNullOrBlank()) {
            "${wsBaseUrl.trimEnd('/')}/$topic/ws"
        } else {
            RelayCrypto.buildRelayWsUrl(normalizedHttpBase, topic)
        }
    }

    fun resolvePublishUrl(): String {
        if (topic.isEmpty()) return ""
        return RelayCrypto.buildRelayPublishUrl(normalizedHttpBase, topic)
    }

    fun connect() {
        if (topic.isEmpty()) {
            callbacks.onRelayDisconnected("empty_topic")
            return
        }
        replayGuard.reset()
        lastSyncReqMs.set(0L)
        consecutivePublishFailures.set(0)
        val wsUrl = resolveWsUrl()
        val req = Request.Builder().url(wsUrl).build()
        webSocket = wsHttpClient.newWebSocket(req, object : WebSocketListener() {
            override fun onOpen(webSocket: WebSocket, response: Response) {
                if (closed.get()) return
                callbacks.onRelayConnected()
                if (activePassword.isBlank() && bootstrapSecret.isNotEmpty() && enableEncryption) {
                    sendPairBootstrap(force = false)
                }
                sendSyncRequest(force = false)
            }

            override fun onMessage(webSocket: WebSocket, text: String) {
                if (closed.get()) return
                callbacks.onFrameReceived()
                handleRawMessage(text)
            }

            override fun onClosing(webSocket: WebSocket, code: Int, reason: String) {
                if (closed.getAndSet(true)) return
                webSocket.close(code, reason)
                callbacks.onRelayDisconnected("closing:$code")
            }

            override fun onClosed(webSocket: WebSocket, code: Int, reason: String) {
                if (closed.getAndSet(true)) return
                callbacks.onRelayDisconnected("closed:$code")
            }

            override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) {
                if (closed.getAndSet(true)) return
                callbacks.onRelayDisconnected(t.message ?: "failure")
            }
        })
    }

    internal fun handleRawMessage(rawMsg: String) {
        val env = RelayCrypto.parseRelayEnvelope(
            rawMsg = rawMsg,
            pairingCode = pairingCode,
            password = activePassword,
            replayGuard = replayGuard,
            allowLegacy = allowLegacyPlaintext
        )
        if (env != null) {
            if (env.ok) {
                if (env.src != "host") return
                if (env.cmd == "auth_error" || env.auth != activeAuthToken) {
                    close()
                    callbacks.onRelayAuthFailed()
                    return
                }
                peerLegacy.set(allowLegacyPlaintext && !env.encrypted)
                when (env.cmd) {
                    "state", "state_snapshot" -> {
                        val muted = env.telemetry?.isMuted
                            ?: (env.data == "1" || env.data.equals("true", ignoreCase = true))
                        callbacks.onHostStateSynced()
                        callbacks.onRelayMuteState(muted)
                        env.telemetry?.let { dispatchRelayTelemetry(it.copy(isMuted = muted)) }
                    }
                    "dir_state" -> {
                        val tel = env.telemetry ?: RelayCrypto.parseDirStatePayload(env.data)
                        if (tel != null) {
                            callbacks.onHostStateSynced()
                            if (tel.isMuted != null) {
                                callbacks.onRelayMuteState(tel.isMuted)
                            }
                            dispatchRelayTelemetry(tel)
                        }
                    }
                    "nudge" -> {
                        val idx = env.data.indexOf(';')
                        val sender = if (idx > 0) env.data.substring(0, idx).ifBlank { "Host" } else "Host"
                        val msg = if (idx >= 0) env.data.substring(idx + 1).trim() else env.data.trim()
                        if (msg.isNotEmpty()) {
                            callbacks.onStageNudgeReceived(msg, sender, "F59E0B")
                        }
                    }
                    "close_remote" -> {
                        callbacks.onCloseRemoteSignal()
                    }
                }
                return
            }
        }

        if (bootstrapSecret.isNotEmpty() && enableEncryption && rawMsg.contains("${RelayCrypto.GCM_V2_ENVELOPE_PREFIX}|")) {
            val bootEnv = RelayCrypto.parseRelayEnvelope(
                rawMsg = rawMsg,
                pairingCode = pairingCode,
                password = bootstrapSecret,
                replayGuard = bootstrapReplayGuard,
                allowLegacy = false
            )
            if (bootEnv != null && bootEnv.ok && bootEnv.encrypted && bootEnv.src == "host" && bootEnv.cmd == "pair_bootstrap_reply") {
                val expectedBootAuth = RelayCrypto.getInternetRelayAuthToken(pairingCode, bootstrapSecret)
                val pending = pendingBootstrap
                if (bootEnv.auth == expectedBootAuth &&
                    pending != null &&
                    deviceId.isNotBlank() &&
                    bootEnv.targetDeviceId == deviceId &&
                    bootEnv.reqNonce == pending.reqNonce &&
                    bootEnv.hostEphPub.isNotEmpty() &&
                    bootEnv.sealed.isNotEmpty()
                ) {
                    val sharedHashB64 = RelayCrypto.deriveEcdhP256SharedSha256B64(pending.keyPair.privateKey, bootEnv.hostEphPub)
                    val replySecret = if (sharedHashB64 != null) RelayCrypto.getBootstrapReplySecret(bootstrapSecret, pending.reqNonce, sharedHashB64) else ""
                    val innerEnv = if (replySecret.isNotEmpty()) {
                        RelayCrypto.parseRelayEnvelope(
                            rawMsg = bootEnv.sealed,
                            pairingCode = pairingCode,
                            password = replySecret,
                            replayGuard = null,
                            allowLegacy = false
                        )
                    } else {
                        null
                    }
                    val expectedInnerAuth = if (replySecret.isNotEmpty()) RelayCrypto.getInternetRelayAuthToken(pairingCode, replySecret) else ""
                    if (innerEnv != null && innerEnv.ok && innerEnv.encrypted && innerEnv.src == "host" &&
                        innerEnv.auth == expectedInnerAuth &&
                        innerEnv.targetDeviceId == deviceId &&
                        innerEnv.reqNonce == pending.reqNonce
                    ) {
                        pendingBootstrap = null
                        when (innerEnv.cmd) {
                            "pair_bootstrap_ok" -> {
                                val fb = innerEnv.obsFallback
                                if (fb != null) {
                                    val nextPw = if (fb.directObsAllowed) fb.password else ""
                                    val pwChanged = nextPw != activePassword
                                    if (pwChanged) {
                                        activePassword = nextPw
                                        activeAuthToken = RelayCrypto.getInternetRelayAuthToken(pairingCode, activePassword)
                                        replayGuard.reset()
                                    }
                                    if (fb.directObsAllowed && (pwChanged || nextPw.isNotEmpty())) {
                                        sendSyncRequest(force = true)
                                    }
                                    callbacks.onRelayObsFallbackProvisioned(fb.port, fb.targetMic, nextPw, fb.directObsAllowed)
                                }
                            }
                            "pair_bootstrap_denied" -> {
                                if (innerEnv.bootstrapReason.equals("revoked", ignoreCase = true) ||
                                    innerEnv.bootstrapReason.equals("director_protected", ignoreCase = true)
                                ) {
                                    close()
                                }
                                callbacks.onRelayBootstrapDenied(innerEnv.bootstrapReason)
                            }
                        }
                    }
                }
                return
            }
            if (bootEnv != null && bootEnv.clockSkewRejected) {
                callbacks.onRelayWarning(
                    "clock_skew",
                    "WAN Relay rejected packet (>5 min clock skew). Check device clock."
                )
                return
            }
        }

        if (env != null && !env.ok) {
            if (env.clockSkewRejected) {
                callbacks.onRelayWarning(
                    "clock_skew",
                    "WAN Relay rejected packet (>5 min clock skew). Check device clock."
                )
            }
            return
        }

        // ntfy open event JSON (debounced so connect + open don't double-publish sync_req)
        try {
            val obj = JSONObject(rawMsg)
            if (obj.optString("event") == "open") {
                if (activePassword.isBlank() && bootstrapSecret.isNotEmpty() && enableEncryption) {
                    sendPairBootstrap(force = false)
                }
                sendSyncRequest(force = false)
            }
        } catch (_: Exception) {
        }
    }

    fun sendPairBootstrap(force: Boolean = true): Boolean {
        if (topic.isEmpty() || closed.get() || !enableEncryption || bootstrapSecret.isEmpty()) return false
        val now = System.currentTimeMillis()
        if (!force) {
            val prev = lastBootstrapReqMs.get()
            if (prev > 0L && (now - prev) in 0L until 400L) {
                return true
            }
        }
        lastBootstrapReqMs.set(now)
        val reqNonce = RelayCrypto.generateRandomHex(16)
        val kp = RelayCrypto.generateEcdhP256KeyPair()
        pendingBootstrap = PendingBootstrap(reqNonce = reqNonce, keyPair = kp, sentAtMs = now)
        val pktStr = RelayCrypto.formatPairBootstrapPacket(
            pairingCode = pairingCode,
            sessionCode = sessionPairingCode,
            deviceId = deviceId,
            deviceName = deviceName,
            platform = "Android",
            seq = bootstrapOutSeq.incrementAndGet(),
            ts = System.currentTimeMillis() / 1000L,
            sid = sessionId,
            reqNonce = reqNonce,
            ephPub = kp.publicKeyB64
        )
        if (pktStr.isEmpty()) {
            pendingBootstrap = null
            return false
        }
        return enqueuePublish(pktStr)
    }

    fun sendSyncRequest(force: Boolean = true): Boolean {
        val now = System.currentTimeMillis()
        if (!force) {
            val prev = lastSyncReqMs.get()
            if (prev > 0L && (now - prev) in 0L until 400L) {
                return true
            }
        }
        lastSyncReqMs.set(now)
        return publishPacket("sync_req", "0")
    }

    fun sendToggleMute(): Boolean {
        return publishPacket("toggle_mute", "1")
    }

    fun sendSetMute(isMuted: Boolean): Boolean {
        return publishPacket("set_mute", if (isMuted) "1" else "0")
    }

    fun sendPptNext(): Boolean = publishPacket("ppt_next", "1")

    fun sendPptPrev(): Boolean = publishPacket("ppt_prev", "1")

    fun sendStartSlideshow(): Boolean = publishPacket("slide_start", "1")

    fun sendDualDeckControl(subAction: String, slideIndex: Int = 0): Boolean {
        val clean = subAction.trim().lowercase().replace("|", "").replace(";", "")
        if (clean.isEmpty()) return false
        val payload = if (slideIndex > 0) "$clean;$slideIndex" else clean
        return publishPacket("dual_deck_control", payload)
    }

    fun sendToggleRecord(): Boolean = publishPacket("toggle_record", "1")

    fun sendPauseRecord(): Boolean = publishPacket("pause_record", "1")

    fun sendSplitRecord(): Boolean = publishPacket("split_record", "1")

    fun sendToggleStandby(): Boolean = publishPacket("toggle_standby", "1")

    fun sendTransitionScene(): Boolean = publishPacket("transition_scene", "1")

    fun sendResetActiveScene(): Boolean = publishPacket("reset_active_scene", "1")

    fun sendResetStagedScene(): Boolean = publishPacket("reset_staged_scene", "1")

    fun sendToggleFreezeFilter(mode: String = "toggle"): Boolean {
        val clean = when (mode.trim().lowercase()) {
            "enable" -> "enable"
            "disable" -> "disable"
            else -> "toggle"
        }
        return publishPacket("toggle_freeze_filter", clean)
    }

    fun sendSwitchScene(sceneName: String): Boolean {
        val clean = sceneName.trim().replace("|", "/")
        return if (clean.isNotEmpty()) publishPacket("switch_scene", clean) else false
    }

    fun sendTimerCommand(action: String, durationSec: Int = 0): Boolean =
        publishPacket(action, durationSec.toString())

    fun sendStageNudge(message: String, sender: String = "Android"): Boolean {
        val clean = message.trim().replace("|", "/").replace(";", ",").take(140)
        return if (clean.isNotEmpty()) {
            publishPacket("stage_nudge", "${sender.replace("|", "/").replace(";", ",")};$clean")
        } else {
            false
        }
    }

    private fun publishPacket(cmd: String, data: String): Boolean {
        if (topic.isEmpty() || closed.get()) return false
        val pktStr = if (enableEncryption && !peerLegacy.get()) {
            RelayCrypto.formatEncryptedRelayPacket(
                src = "remote",
                cmd = cmd,
                data = data,
                pairingCode = pairingCode,
                password = activePassword,
                seq = outSeq.incrementAndGet(),
                ts = System.currentTimeMillis() / 1000L,
                sid = sessionId
            )
        } else {
            RelayCrypto.formatRelayPacket("remote", cmd, data, activeAuthToken)
        }
        return enqueuePublish(pktStr)
    }

    private fun enqueuePublish(pktStr: String): Boolean {
        val url = resolvePublishUrl()
        val req = Request.Builder()
            .url(url)
            .header("Cache-Control", "no-cache")
            .post(pktStr.toRequestBody("text/plain; charset=utf-8".toMediaType()))
            .build()
        return try {
            httpClient.newCall(req).enqueue(object : Callback {
                override fun onFailure(call: Call, e: IOException) {
                    val fails = consecutivePublishFailures.incrementAndGet()
                    if (fails >= 3 && !closed.getAndSet(true)) {
                        runCatching { webSocket?.cancel() }
                        callbacks.onRelayDisconnected("publish_io_failed:${e.message ?: "io"}")
                    }
                }

                override fun onResponse(call: Call, response: Response) {
                    val code = response.code
                    response.close()
                    consecutivePublishFailures.set(0)
                    if (code == 429) {
                        callbacks.onRelayWarning("http_429", "WAN Relay rate limited (HTTP 429) — slowing updates.")
                    } else if (code == 413) {
                        callbacks.onRelayWarning("http_413", "WAN Relay payload rejected (HTTP 413 too large).")
                    }
                }
            })
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun dispatchRelayTelemetry(tel: RelayTelemetryState) {
        callbacks.onRelayDirectorState(
            tel.isStandby,
            tel.recState,
            tel.timerState,
            tel.timerRemainingSec,
            tel.timerPresetSec,
            tel.activeScene
        )
        callbacks.onRelayTelemetryState(tel)
    }

    fun closeDead() = shutdownSocket(forceCancel = true)

    fun close() = shutdownSocket(forceCancel = false)

    private fun shutdownSocket(forceCancel: Boolean) {
        if (closed.getAndSet(true)) return
        try {
            if (forceCancel) {
                webSocket?.cancel()
            } else {
                webSocket?.close(1000, "Relay shutdown")
            }
        } catch (_: Exception) {
        }
        webSocket = null
    }
}
