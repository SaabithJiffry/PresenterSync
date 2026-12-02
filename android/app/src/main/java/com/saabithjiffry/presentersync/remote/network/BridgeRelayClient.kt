package com.saabithjiffry.presentersync.remote.network

import com.saabithjiffry.presentersync.remote.config.NetworkMode
import com.saabithjiffry.presentersync.remote.config.RemoteConfig
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONObject
import java.net.URI
import java.net.URLDecoder
import java.nio.charset.StandardCharsets
import java.util.concurrent.TimeUnit

data class BridgeHandoffTarget(
    val ips: List<String>,
    val port: Int,
    val nonce: String,
    val remoteName: String
)

sealed class BridgeRelayResult {
    data class Success(val reachedIp: String, val port: Int) : BridgeRelayResult()
    data class Unreachable(val reason: String, val firewallGuidance: String) : BridgeRelayResult()
}

class BridgeRelayClient(
    private val httpClient: OkHttpClient = defaultHttpClient()
) {
    companion object {
        private val JSON_MEDIA = "application/json; charset=utf-8".toMediaType()

        private fun defaultHttpClient(): OkHttpClient = OkHttpClient.Builder()
            .connectTimeout(2500, TimeUnit.MILLISECONDS)
            .readTimeout(2500, TimeUnit.MILLISECONDS)
            .writeTimeout(2500, TimeUnit.MILLISECONDS)
            .build()

        /** Validates strict dotted-quad IPv4 literals restricted to private RFC1918 / loopback ranges. */
        internal fun isPrivateOrLoopbackIpv4(host: String): Boolean {
            val parts = host.trim().split('.')
            if (parts.size != 4) return false
            val octets = IntArray(4)
            for (i in 0..3) {
                val seg = parts[i]
                if (seg.isEmpty() || seg.length > 3 || !seg.all { it in '0'..'9' }) return false
                if (seg.length > 1 && seg[0] == '0') return false
                val v = seg.toIntOrNull() ?: return false
                if (v !in 0..255) return false
                octets[i] = v
            }
            val o0 = octets[0]
            val o1 = octets[1]
            return o0 == 10 ||
                (o0 == 172 && o1 in 16..31) ||
                (o0 == 192 && o1 == 168) ||
                o0 == 127
        }

        fun parseTargetUri(rawUri: String): BridgeHandoffTarget? {
            val trimmed = rawUri.trim()
            if (trimmed.isEmpty()) return null
            val uri = runCatching { URI(trimmed) }.getOrNull() ?: return null
            if (!uri.scheme.equals("presentersync-bridge", ignoreCase = true)) return null
            if (!uri.host.equals("handoff", ignoreCase = true)) return null
            val params = runCatching {
                buildMap<String, String> {
                    val rawQ = uri.rawQuery ?: ""
                    for (pair in rawQ.split('&')) {
                        if (pair.isEmpty()) continue
                        val eq = pair.indexOf('=')
                        val k = URLDecoder.decode(if (eq >= 0) pair.substring(0, eq) else pair, StandardCharsets.UTF_8.name())
                        val v = if (eq >= 0) URLDecoder.decode(pair.substring(eq + 1), StandardCharsets.UTF_8.name()) else ""
                        if (k.isNotEmpty()) put(k, v)
                    }
                }
            }.getOrNull() ?: return null
            val port = params["p"]?.trim()?.toIntOrNull()?.takeIf { it in 1..65535 }
                ?: return null
            val nonce = params["n"]?.trim().orEmpty()
            if (nonce.length < 16) return null
            val ips = params["ips"].orEmpty()
                .split(',', ';')
                .map { it.trim() }
                .filter { isPrivateOrLoopbackIpv4(it) }
                .distinct()
            if (ips.isEmpty()) return null
            val remoteName = params["name"]?.trim().orEmpty().ifBlank { "Windows Remote" }
            return BridgeHandoffTarget(
                ips = ips,
                port = port,
                nonce = nonce,
                remoteName = remoteName
            )
        }

        /**
         * Builds the handoff JSON payload from Android -> Windows Remote.
         * SECURITY (C3 / Non-Cloning):
         * - NEVER includes Android's `deviceId` or `sessionToken`.
         * - Includes `obsPassword` ONLY when Direct OBS fallback is authorized by Primary
         *   and the session is NOT Tally-Only.
         */
        fun buildHandoffPayloadJson(
            nonce: String,
            cfg: RemoteConfig,
            uiState: ConnectionUiState
        ): String {
            val allowObsCreds = !uiState.isTallyOnly && uiState.directObsAllowed && cfg.directObsFallbackAllowed
            return JSONObject().apply {
                put("nonce", nonce)
                put("networkMode", if (cfg.networkMode == NetworkMode.INTERNET) "Internet" else "LAN")
                put("hostAddress", cfg.hostAddress.trim())
                put("bridgePort", cfg.bridgePort)
                put("obsPort", cfg.hostPort)
                put("sessionPairingCode", cfg.sessionPairingCode.trim().uppercase())
                put("internetPairingCode", cfg.internetPairingCode.trim().uppercase())
                put("relayBaseUrl", cfg.relayBaseUrl.trim())
                put("hostUuid", cfg.pairedHostUuid.trim())
                put("hostName", uiState.activeHost.trim())
                put("targetMicName", cfg.targetMicName.trim().ifBlank { "Mic/Aux" })
                if (allowObsCreds && cfg.obsPassword.isNotEmpty()) {
                    put("obsPassword", cfg.obsPassword)
                }
            }.toString()
        }

        fun buildFirewallFallbackMessage(target: BridgeHandoffTarget, detail: String): String =
            "Could not reach ${target.remoteName} on LAN port ${target.port} ($detail). " +
                "Check Windows Defender Firewall on that PC, confirm both devices share the same Wi-Fi/subnet (no Guest/AP isolation), " +
                "or enter the Primary Host IP, Bridge Port, and Session Code manually on the Windows Remote."
    }

    suspend fun sendHandoff(
        target: BridgeHandoffTarget,
        cfg: RemoteConfig,
        uiState: ConnectionUiState
    ): BridgeRelayResult = withContext(Dispatchers.IO) {
        val payload = buildHandoffPayloadJson(target.nonce, cfg, uiState)
        var lastErr = "connection timed out"
        for (ip in target.ips) {
            val url = "http://$ip:${target.port}/bridge-pair"
            val req = Request.Builder()
                .url(url)
                .post(payload.toRequestBody(JSON_MEDIA))
                .build()
            val attempt = runCatching {
                httpClient.newCall(req).execute().use { resp ->
                    val bodyStr = resp.body?.string().orEmpty()
                    val okJson = runCatching { JSONObject(bodyStr).optBoolean("ok", false) }.getOrDefault(false)
                    if (resp.isSuccessful && okJson) {
                        return@withContext BridgeRelayResult.Success(ip, target.port)
                    }
                    val err = runCatching { JSONObject(bodyStr).optString("error", "") }.getOrDefault("")
                    lastErr = if (err.isNotBlank()) err else "HTTP ${resp.code}"
                    if (resp.code == 403 || resp.code == 400) {
                        return@withContext BridgeRelayResult.Unreachable(
                            reason = lastErr,
                            firewallGuidance = "Pairing request rejected ($lastErr). Generate a fresh QR on Windows Remote and retry."
                        )
                    }
                }
            }
            if (attempt.isFailure) {
                lastErr = attempt.exceptionOrNull()?.message ?: "unreachable"
            }
        }
        BridgeRelayResult.Unreachable(
            reason = lastErr,
            firewallGuidance = buildFirewallFallbackMessage(target, lastErr)
        )
    }
}
