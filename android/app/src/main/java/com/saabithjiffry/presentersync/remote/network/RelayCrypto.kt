package com.saabithjiffry.presentersync.remote.network

import org.json.JSONArray
import org.json.JSONObject
import java.math.BigInteger
import java.nio.charset.StandardCharsets
import java.security.AlgorithmParameters
import java.security.KeyFactory
import java.security.KeyPairGenerator
import java.security.MessageDigest
import java.security.PrivateKey
import java.security.SecureRandom
import java.security.interfaces.ECPublicKey
import java.security.spec.ECGenParameterSpec
import java.security.spec.ECParameterSpec
import java.security.spec.ECPoint
import java.security.spec.ECPublicKeySpec
import java.util.Base64
import javax.crypto.Cipher
import javax.crypto.KeyAgreement
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.PBEKeySpec
import javax.crypto.spec.SecretKeySpec
import kotlin.math.abs

data class RelayPacket(
    val src: String,
    val cmd: String,
    val data: String,
    val auth: String
)

data class RelayTelemetryState(
    val isMuted: Boolean? = null,
    val isStandby: Boolean = false,
    val studioModeActive: Boolean = false,
    val previewSceneName: String = "",
    val streamState: Int = 0,
    val vcamActive: Boolean = false,
    val recState: Int = 0,
    val recSeconds: Int = 0,
    val recSourceTag: String = "",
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
    val slideIndex: Int = 0,
    val slideTotal: Int = 0,
    val slideTitle: String = "",
    val dualDeckEnabled: Boolean = false,
    val dualDeckLinked: Boolean = true,
    val dualDeckLabelA: String = "Deck A",
    val dualDeckLabelB: String = "Deck B",
    val dualDeckSlideA: Int = 0,
    val dualDeckSlideB: Int = 0,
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
    val activeScene: String = "Scene",
    val scenes: List<String> = emptyList(),
    val sceneFreezeState: String = "ok",
    val sceneFreezeSource: String = "",
    val sceneFreezeReason: String = "",
    val sceneFreezeSinceMs: Long = 0L,
    val freezeFilterAvailable: Boolean = false,
    val freezeFilterEnabled: Boolean = false,
    val freezeFilterSource: String = "",
    val freezeFilterName: String = "",
    val hostAppVersion: String = ""
)

data class RelayObsFallback(
    val port: Int = 4455,
    val targetMic: String = "",
    val password: String = "",
    val directObsAllowed: Boolean = false
)

data class ParsedRelayEnvelope(
    val ok: Boolean,
    val encrypted: Boolean,
    val authError: Boolean = false,
    val replayRejected: Boolean = false,
    val clockSkewRejected: Boolean = false,
    val error: String = "",
    val src: String = "",
    val cmd: String = "",
    val data: String = "",
    val auth: String = "",
    val seq: Long = 0L,
    val ts: Long = 0L,
    val sid: String = "",
    val telemetry: RelayTelemetryState? = null,
    val obsFallback: RelayObsFallback? = null,
    val bootstrapReason: String = "",
    val hostUuid: String = "",
    val role: String = "",
    val reqNonce: String = "",
    val ephPub: String = "",
    val targetDeviceId: String = "",
    val hostEphPub: String = "",
    val sealed: String = ""
)

class RelayReplayGuard(
    private val maxSkewSec: Long = 300L,
    private val maxSenders: Int = 64
) {
    private val lastSeqBySender = LinkedHashMap<String, Long>()
    @Volatile
    var lastRejectReason: String = ""
        private set

    @Synchronized
    fun reset() {
        lastSeqBySender.clear()
        lastRejectReason = ""
    }

    @Synchronized
    fun accept(
        senderKey: String,
        seq: Long,
        ts: Long = 0L,
        nowEpochSec: Long = System.currentTimeMillis() / 1000L
    ): Boolean {
        lastRejectReason = ""
        if (seq <= 0L) {
            lastRejectReason = "bad_seq"
            return false
        }
        val key = senderKey.trim().ifEmpty { "default" }
        val prev = lastSeqBySender[key]
        if (prev != null && seq <= prev) {
            lastRejectReason = "replay_seq"
            return false
        }
        if (ts >= 1_000_000_000L && abs(nowEpochSec - ts) > maxSkewSec) {
            lastRejectReason = "clock_skew"
            return false
        }
        if (prev == null && lastSeqBySender.size >= maxSenders) {
            val oldest = lastSeqBySender.keys.firstOrNull()
            if (oldest != null) lastSeqBySender.remove(oldest)
        }
        lastSeqBySender[key] = seq
        return true
    }
}

object RelayCrypto {
    const val DEFAULT_RELAY_BASE_URL = "https://ntfy.sh"
    const val GCM_ENVELOPE_PREFIX = "PSGCM1"
    const val GCM_V2_ENVELOPE_PREFIX = "PSGCM2"
    const val PBKDF2_ITERATIONS = 10_000
    const val GCM_IV_BYTES = 12
    const val GCM_TAG_BITS = 128

    private val secureRandom = SecureRandom()
    private val nonAlnumRegex = Regex("[^a-zA-Z0-9]")
    private val relayPacketRegex = Regex("""PSRELAY\|([^|"]*)\|([^|"]*)\|([^|"]*)\|([^|"\r\n\s}]*)""")
    private val gcmEnvelopeRegex = Regex("""PSGCM1\|([A-Za-z0-9+/=]+)\|([A-Za-z0-9+/=]+)""")
    private val gcmV2EnvelopeRegex = Regex("""PSGCM2\|([A-Za-z0-9+/=]+)\|([A-Za-z0-9+/=]+)""")
    private val strictBase64Regex = Regex("""^[A-Za-z0-9+/=]+$""")
    private val validHttpBaseRegex = Regex("""^https?://[^\s/?#]+.*$""", RegexOption.IGNORE_CASE)
    private val v2KeyCache = object : LinkedHashMap<String, ByteArray>(32, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, ByteArray>?): Boolean = size > 32
    }

    fun sha256Base64(input: String): String {
        val digest = MessageDigest.getInstance("SHA-256")
            .digest(input.toByteArray(StandardCharsets.UTF_8))
        return Base64.getEncoder().encodeToString(digest)
    }

    fun computeObsAuthResponse(password: String, salt: String, challenge: String): String {
        val secret = sha256Base64(password + salt)
        return sha256Base64(secret + challenge)
    }

    fun normalizeRelayBaseUrl(rawUrl: String?): String {
        var clean = rawUrl?.trim().orEmpty()
        if (clean.isEmpty()) return DEFAULT_RELAY_BASE_URL
        clean = when {
            clean.startsWith("wss://", ignoreCase = true) -> "https://" + clean.substring(6)
            clean.startsWith("ws://", ignoreCase = true) -> "http://" + clean.substring(5)
            clean.startsWith("https://", ignoreCase = true) || clean.startsWith("http://", ignoreCase = true) -> clean
            else -> "https://$clean"
        }
        clean = clean.trimEnd('/')
        if (clean.any { it.isWhitespace() } || !validHttpBaseRegex.matches(clean)) {
            return DEFAULT_RELAY_BASE_URL
        }
        return clean
    }

    fun buildRelayWsUrl(baseUrl: String?, topic: String): String {
        val cleanTopic = topic.trim().trim('/')
        if (cleanTopic.isEmpty()) return ""
        val httpBase = normalizeRelayBaseUrl(baseUrl)
        val wsBase = when {
            httpBase.startsWith("https://", ignoreCase = true) -> "wss://" + httpBase.substring(8)
            httpBase.startsWith("http://", ignoreCase = true) -> "ws://" + httpBase.substring(7)
            else -> "wss://ntfy.sh"
        }
        return "$wsBase/$cleanTopic/ws"
    }

    fun buildRelayPublishUrl(baseUrl: String?, topic: String): String {
        val cleanTopic = topic.trim().trim('/')
        if (cleanTopic.isEmpty()) return ""
        return "${normalizeRelayBaseUrl(baseUrl)}/$cleanTopic"
    }

    fun generateSessionId(): String {
        val bytes = ByteArray(4)
        secureRandom.nextBytes(bytes)
        return bytes.joinToString("") { "%02x".format(it) }
    }

    fun deriveAesGcmKey32(pairingCode: String, secretSalt: String = ""): ByteArray {
        val material = "PS_GCM_V1|${pairingCode.trim()}|${secretSalt.trim()}"
        return MessageDigest.getInstance("SHA-256")
            .digest(material.toByteArray(StandardCharsets.UTF_8))
    }

    fun deriveAesGcmKey32V2(
        pairingCode: String,
        secretSalt: String = "",
        iterations: Int = PBKDF2_ITERATIONS
    ): ByteArray {
        val cleanCode = pairingCode.trim()
        val cleanSalt = secretSalt.trim()
        val safeIter = iterations.coerceAtLeast(1000)
        val cacheKey = "$safeIter|$cleanCode|$cleanSalt"
        synchronized(v2KeyCache) {
            v2KeyCache[cacheKey]?.let { return it.copyOf() }
        }
        val pwChars = "$cleanCode|$cleanSalt".toCharArray()
        val saltBytes = "PS_GCM_V2_SALT|$cleanCode".toByteArray(StandardCharsets.UTF_8)
        val derived = SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256")
            .generateSecret(PBEKeySpec(pwChars, saltBytes, safeIter, 256))
            .encoded
        synchronized(v2KeyCache) {
            v2KeyCache[cacheKey] = derived.copyOf()
        }
        return derived
    }

    fun aesGcmEncryptBytes(
        plaintext: String,
        key32: ByteArray,
        ivOverride: ByteArray? = null,
        aad: String = ""
    ): Pair<String, String> {
        require(key32.size == 32) { "AES-256-GCM key must be exactly 32 bytes" }
        val iv = if (ivOverride != null) {
            require(ivOverride.size == GCM_IV_BYTES) { "GCM IV must be exactly 12 bytes" }
            ivOverride.copyOf()
        } else {
            ByteArray(GCM_IV_BYTES).also { secureRandom.nextBytes(it) }
        }
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, SecretKeySpec(key32, "AES"), GCMParameterSpec(GCM_TAG_BITS, iv))
        if (aad.isNotEmpty()) {
            cipher.updateAAD(aad.toByteArray(StandardCharsets.UTF_8))
        }
        val ctAndTag = cipher.doFinal(plaintext.toByteArray(StandardCharsets.UTF_8))
        return Base64.getEncoder().encodeToString(iv) to Base64.getEncoder().encodeToString(ctAndTag)
    }

    fun aesGcmDecryptBytes(
        b64Iv: String,
        b64CtAndTag: String,
        key32: ByteArray,
        aad: String = ""
    ): String? {
        if (key32.size != 32) return null
        val ivClean = b64Iv.trim()
        val ctClean = b64CtAndTag.trim()
        if (!strictBase64Regex.matches(ivClean) || !strictBase64Regex.matches(ctClean)) return null
        return try {
            val iv = Base64.getDecoder().decode(ivClean)
            val ctAndTag = Base64.getDecoder().decode(ctClean)
            if (iv.size != GCM_IV_BYTES || ctAndTag.size < 16) return null
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, SecretKeySpec(key32, "AES"), GCMParameterSpec(GCM_TAG_BITS, iv))
            if (aad.isNotEmpty()) {
                cipher.updateAAD(aad.toByteArray(StandardCharsets.UTF_8))
            }
            val plain = cipher.doFinal(ctAndTag)
            String(plain, StandardCharsets.UTF_8)
        } catch (_: Exception) {
            null
        }
    }

    fun encryptRelayPayloadV1(
        plainJson: String,
        pairingCode: String,
        secretSalt: String = "",
        ivOverride: ByteArray? = null
    ): String {
        val key32 = deriveAesGcmKey32(pairingCode, secretSalt)
        val (b64Iv, b64CtAndTag) = aesGcmEncryptBytes(plainJson, key32, ivOverride)
        return "$GCM_ENVELOPE_PREFIX|$b64Iv|$b64CtAndTag"
    }

    fun encryptRelayPayload(
        plainJson: String,
        pairingCode: String,
        secretSalt: String = "",
        ivOverride: ByteArray? = null,
        envelopeVersion: Int = 2
    ): String {
        if (envelopeVersion == 1) {
            return encryptRelayPayloadV1(plainJson, pairingCode, secretSalt, ivOverride)
        }
        val cleanCode = pairingCode.trim()
        val key32 = deriveAesGcmKey32V2(cleanCode, secretSalt)
        val aad = "$GCM_V2_ENVELOPE_PREFIX|$cleanCode"
        val (b64Iv, b64CtAndTag) = aesGcmEncryptBytes(plainJson, key32, ivOverride, aad)
        return "$GCM_V2_ENVELOPE_PREFIX|$b64Iv|$b64CtAndTag"
    }

    fun decryptRelayPayload(
        envelope: String,
        pairingCode: String,
        secretSalt: String = ""
    ): String? {
        val normalized = envelope.replace("\\/", "/")
        val matchV2 = gcmV2EnvelopeRegex.find(normalized)
        if (matchV2 != null) {
            val cleanCode = pairingCode.trim()
            val key32 = deriveAesGcmKey32V2(cleanCode, secretSalt)
            return aesGcmDecryptBytes(matchV2.groupValues[1], matchV2.groupValues[2], key32, "$GCM_V2_ENVELOPE_PREFIX|$cleanCode")
        }
        val match = gcmEnvelopeRegex.find(normalized) ?: return null
        val key32 = deriveAesGcmKey32(pairingCode, secretSalt)
        return aesGcmDecryptBytes(match.groupValues[1], match.groupValues[2], key32)
    }

    private val nonAlnumUpperRegex = Regex("[^A-Z0-9]")

    fun normalizePairingCode(raw: String): String {
        return nonAlnumUpperRegex.replace(raw.trim().uppercase(), "")
    }

    fun getBootstrapSecret(sessionCode: String): String {
        val clean = normalizePairingCode(sessionCode)
        return if (clean.isEmpty()) "" else "PSBOOTSTRAP:$clean"
    }

    fun getBootstrapReplySecret(bootSecret: String, reqNonce: String, sharedHashB64: String): String {
        if (bootSecret.isEmpty() || reqNonce.isEmpty() || sharedHashB64.isEmpty()) return ""
        return "PSBOOTREPLY:$bootSecret:$reqNonce:$sharedHashB64"
    }

    fun generateRandomHex(numBytes: Int = 16): String {
        val n = numBytes.coerceAtLeast(1)
        val bytes = ByteArray(n)
        secureRandom.nextBytes(bytes)
        return bytes.joinToString("") { "%02x".format(it) }
    }

    data class EcdhKeyPair(
        val privateKey: PrivateKey,
        val publicKeyB64: String
    )

    private fun toFixed32Unsigned(value: BigInteger): ByteArray {
        val raw = value.toByteArray()
        val out = ByteArray(32)
        if (raw.size <= 32) {
            System.arraycopy(raw, 0, out, 32 - raw.size, raw.size)
        } else {
            System.arraycopy(raw, raw.size - 32, out, 0, 32)
        }
        return out
    }

    fun generateEcdhP256KeyPair(): EcdhKeyPair {
        val kpg = KeyPairGenerator.getInstance("EC")
        kpg.initialize(ECGenParameterSpec("secp256r1"), secureRandom)
        val kp = kpg.generateKeyPair()
        val ecPub = kp.public as ECPublicKey
        val sec1 = ByteArray(65)
        sec1[0] = 0x04
        System.arraycopy(toFixed32Unsigned(ecPub.w.affineX), 0, sec1, 1, 32)
        System.arraycopy(toFixed32Unsigned(ecPub.w.affineY), 0, sec1, 33, 32)
        return EcdhKeyPair(
            privateKey = kp.private,
            publicKeyB64 = Base64.getEncoder().encodeToString(sec1)
        )
    }

    fun deriveEcdhP256SharedSha256B64(privateKey: PrivateKey, peerPubB64: String): String? {
        val clean = peerPubB64.trim()
        if (clean.isEmpty()) return null
        return try {
            val sec1 = Base64.getDecoder().decode(clean)
            if (sec1.size != 65 || sec1[0] != 0x04.toByte()) return null
            val x = BigInteger(1, sec1.copyOfRange(1, 33))
            val y = BigInteger(1, sec1.copyOfRange(33, 65))
            val params = AlgorithmParameters.getInstance("EC").apply {
                init(ECGenParameterSpec("secp256r1"))
            }.getParameterSpec(ECParameterSpec::class.java)
            val peerSpec = ECPublicKeySpec(ECPoint(x, y), params)
            val peerPub = KeyFactory.getInstance("EC").generatePublic(peerSpec)
            val ka = KeyAgreement.getInstance("ECDH")
            ka.init(privateKey)
            ka.doPhase(peerPub, true)
            val secretZ = ka.generateSecret()
            val fixedZ = if (secretZ.size == 32) {
                secretZ
            } else {
                toFixed32Unsigned(BigInteger(1, secretZ))
            }
            val digest = MessageDigest.getInstance("SHA-256").digest(fixedZ)
            Base64.getEncoder().encodeToString(digest)
        } catch (_: Exception) {
            null
        }
    }

    fun formatPairBootstrapPacket(
        pairingCode: String,
        sessionCode: String,
        deviceId: String,
        deviceName: String,
        platform: String = "Android",
        seq: Long,
        ts: Long = System.currentTimeMillis() / 1000L,
        sid: String = "",
        ivOverride: ByteArray? = null,
        reqNonce: String = generateRandomHex(16),
        ephPub: String = ""
    ): String {
        val cleanPair = pairingCode.trim().uppercase()
        val normSess = normalizePairingCode(sessionCode)
        val bootSecret = getBootstrapSecret(normSess)
        if (cleanPair.isEmpty() || bootSecret.isEmpty()) return ""
        val auth = getInternetRelayAuthToken(cleanPair, bootSecret)
        val obj = JSONObject()
            .put("v", 1)
            .put("src", "remote")
            .put("cmd", "pair_bootstrap")
            .put("data", "1")
            .put("seq", seq)
            .put("ts", ts)
            .put("sid", sid)
            .put("auth", auth)
            .put("code", normSess)
            .put("deviceId", deviceId)
            .put("deviceName", deviceName)
            .put("platform", platform)
            .put("reqNonce", reqNonce)
            .put("ephPub", ephPub)
        return encryptRelayPayload(obj.toString(), cleanPair, bootSecret, ivOverride, envelopeVersion = 2)
    }

    fun formatEncryptedRelayPacket(
        src: String,
        cmd: String,
        data: String,
        pairingCode: String,
        password: String = "",
        seq: Long,
        ts: Long = System.currentTimeMillis() / 1000L,
        sid: String = "",
        ivOverride: ByteArray? = null
    ): String {
        val cleanCode = pairingCode.trim().uppercase()
        val auth = getInternetRelayAuthToken(cleanCode, password)
        val obj = JSONObject()
            .put("v", 1)
            .put("src", src)
            .put("cmd", cmd)
            .put("data", data)
            .put("seq", seq)
            .put("ts", ts)
            .put("sid", sid)
            .put("auth", auth)
        return encryptRelayPayload(obj.toString(), cleanCode, password, ivOverride)
    }

    fun parseDirStatePayload(
        data: String,
        fallback: RelayTelemetryState = RelayTelemetryState()
    ): RelayTelemetryState? {
        val parts = data.split(";")
        if (parts.size < 5) return null
        val standby = parts[0] == "1" || parts[0].equals("true", ignoreCase = true)
        val recSt = parts[1].toIntOrNull() ?: fallback.recState
        val tState = parts[2].ifBlank { "stopped" }
        val tRem = parts[3].toIntOrNull() ?: fallback.timerRemainingSec
        val tPre = (parts[4].toIntOrNull() ?: fallback.timerPresetSec).coerceAtLeast(60)
        val scene = parts.getOrNull(5)?.takeIf { it.isNotBlank() } ?: fallback.activeScene
        val recSec = parts.getOrNull(6)?.toIntOrNull()?.coerceAtLeast(0) ?: fallback.recSeconds
        val streamDrop = parts.getOrNull(7)?.let { it == "1" || it.equals("true", ignoreCase = true) }
            ?: fallback.streamDropWarn
        val voiceMuted = parts.getOrNull(8)?.let { it == "1" || it.equals("true", ignoreCase = true) }
            ?: fallback.voiceWhileMuted
        val scenes = parts.getOrNull(9)
            ?.split(",")
            ?.map { it.trim() }
            ?.filter { it.isNotEmpty() }
            ?: emptyList()
        return RelayTelemetryState(
            isMuted = fallback.isMuted,
            isStandby = standby,
            recState = recSt,
            recSeconds = recSec,
            streamDropWarn = streamDrop,
            voiceWhileMuted = voiceMuted,
            timerState = tState,
            timerRemainingSec = tRem,
            timerPresetSec = tPre,
            activeScene = scene,
            scenes = scenes
        )
    }

    fun parseRelayEnvelope(
        rawMsg: String,
        pairingCode: String,
        password: String = "",
        replayGuard: RelayReplayGuard? = null,
        allowLegacy: Boolean = false,
        nowEpochSec: Long = System.currentTimeMillis() / 1000L
    ): ParsedRelayEnvelope? {
        if (rawMsg.contains("$GCM_V2_ENVELOPE_PREFIX|") || rawMsg.contains("$GCM_ENVELOPE_PREFIX|")) {
            val cleanCode = pairingCode.trim().uppercase()
            val plain = decryptRelayPayload(rawMsg, cleanCode, password)
                ?: return ParsedRelayEnvelope(
                    ok = false,
                    encrypted = true,
                    authError = true,
                    error = "decrypt_failed"
                )
            val obj = try {
                JSONObject(plain)
            } catch (_: Exception) {
                return ParsedRelayEnvelope(
                    ok = false,
                    encrypted = true,
                    authError = true,
                    error = "malformed_json"
                )
            }
            val src = obj.optString("src", "")
            val cmd = obj.optString("cmd", "")
            val data = obj.optString("data", "")
            val auth = obj.optString("auth", "")
            val sid = obj.optString("sid", "")
            val seq = obj.optLong("seq", 0L)
            val ts = obj.optLong("ts", 0L)
            if (src.isEmpty() || cmd.isEmpty()) {
                return ParsedRelayEnvelope(
                    ok = false,
                    encrypted = true,
                    authError = true,
                    error = "malformed_json"
                )
            }
            if (replayGuard != null) {
                val senderKey = if (sid.isNotEmpty()) "$src:$sid" else src
                if (!replayGuard.accept(senderKey, seq, ts, nowEpochSec)) {
                    val isSkew = replayGuard.lastRejectReason == "clock_skew"
                    return ParsedRelayEnvelope(
                        ok = false,
                        encrypted = true,
                        replayRejected = !isSkew,
                        clockSkewRejected = isSkew,
                        error = if (isSkew) "clock_skew" else "replay_rejected",
                        src = src,
                        cmd = cmd,
                        seq = seq
                    )
                }
            }
            val hasTelemetry = obj.has("recSeconds") || obj.has("streamDropWarn") ||
                obj.has("voiceWhileMuted") || obj.has("scenes") || obj.has("activeScene") ||
                obj.has("isStandby") || obj.has("recState") ||
                obj.has("studioModeActive") || obj.has("streamState") ||
                obj.has("osMicMutedDrift") || obj.has("slideIndex") || obj.has("sceneFreezeState") ||
                obj.has("micNoSignalState") || obj.has("appVersion") ||
                obj.has("audioClippingWarn") || obj.has("recReminderState") ||
                obj.has("stageTimerState") || obj.has("preflightSummary")
            val telemetry = if (hasTelemetry) {
                val scenesList = mutableListOf<String>()
                val arr: JSONArray? = obj.optJSONArray("scenes")
                if (arr != null) {
                    for (i in 0 until arr.length()) {
                        val s = arr.optString(i, "").trim()
                        if (s.isNotEmpty()) scenesList.add(s)
                    }
                }
                RelayTelemetryState(
                    isMuted = if (obj.has("isMuted")) obj.optBoolean("isMuted", false) else null,
                    isStandby = obj.optBoolean("isStandby", false),
                    studioModeActive = obj.optBoolean("studioModeActive", false),
                    previewSceneName = obj.optString("previewSceneName", ""),
                    streamState = obj.optInt("streamState", 0),
                    vcamActive = obj.optBoolean("vcamActive", false),
                    recState = obj.optInt("recState", 0),
                    recSeconds = obj.optInt("recSeconds", 0).coerceAtLeast(0),
                    recSourceTag = obj.optString("recSourceTag", "").trim(),
                    unreadChatCount = obj.optInt("unreadChatCount", 0).coerceAtLeast(0),
                    streamDropWarn = obj.optBoolean("streamDropWarn", false),
                    voiceWhileMuted = obj.optBoolean("voiceWhileMuted", false),
                    osMicMutedDrift = obj.optBoolean("osMicMutedDrift", false),
                    lowDiskWarnLevel = obj.optInt("lowDiskWarnLevel", 0),
                    lowDiskMb = obj.optInt("lowDiskMb", -1),
                    deadMicWarn = obj.optBoolean("deadMicWarn", false),
                    micNoSignalState = obj.optString("micNoSignalState", "").ifBlank {
                        if (obj.optBoolean("deadMicWarn", false)) "no_signal" else "ok"
                    },
                    micNoSignalSinceMs = obj.optLong("micNoSignalSinceMs", 0L).coerceAtLeast(0L),
                    audioClippingWarn = obj.optBoolean("audioClippingWarn", false),
                    recReminderState = obj.optString("recReminderState", "none").ifBlank { "none" },
                    slideIndex = obj.optInt("slideIndex", 0).coerceAtLeast(0),
                    slideTotal = obj.optInt("slideTotal", 0).coerceAtLeast(0),
                    slideTitle = obj.optString("slideTitle", ""),
                    dualDeckEnabled = obj.optBoolean("dualDeckEnabled", false),
                    dualDeckLinked = obj.optBoolean("dualDeckLinked", true),
                    dualDeckLabelA = obj.optString("dualDeckLabelA", "Deck A").ifBlank { "Deck A" },
                    dualDeckLabelB = obj.optString("dualDeckLabelB", "Deck B").ifBlank { "Deck B" },
                    dualDeckSlideA = obj.optInt("dualDeckSlideA", 0).coerceAtLeast(0),
                    dualDeckSlideB = obj.optInt("dualDeckSlideB", 0).coerceAtLeast(0),
                    timerState = obj.optString("timerState", "stopped").ifBlank { "stopped" },
                    timerRemainingSec = obj.optInt("timerRemainingSec", 600),
                    timerPresetSec = obj.optInt("timerPresetSec", 600).coerceAtLeast(60),
                    stageTimerState = obj.optString("stageTimerState", "").ifBlank {
                        val rawTimerSt = obj.optString("timerState", "stopped")
                        if (rawTimerSt == "stopped" || rawTimerSt.isBlank()) "idle" else rawTimerSt
                    },
                    stageTimerRemainingMs = obj.optLong("stageTimerRemainingMs", obj.optInt("timerRemainingSec", 600) * 1000L),
                    stageTimerDurationMs = obj.optLong("stageTimerDurationMs", obj.optInt("timerPresetSec", 600).coerceAtLeast(60) * 1000L),
                    stageTimerUpdatedEpochMs = obj.optLong("stageTimerUpdatedEpochMs", 0L).coerceAtLeast(0L),
                    stageTimerLabel = obj.optString("stageTimerLabel", ""),
                    stageTimerShowOvertime = obj.optBoolean("stageTimerShowOvertime", true),
                    preflightOverall = obj.optJSONObject("preflightSummary")?.optString("overall", "ready")?.ifBlank { "ready" } ?: "ready",
                    preflightIssueCount = obj.optJSONObject("preflightSummary")?.optInt("issueCount", 0)?.coerceAtLeast(0) ?: 0,
                    preflightTopIssue = obj.optJSONObject("preflightSummary")?.optString("topIssue", "") ?: "",
                    activeScene = obj.optString("activeScene", "Scene").ifBlank { "Scene" },
                    scenes = scenesList,
                    sceneFreezeState = obj.optString("sceneFreezeState", "ok").ifBlank { "ok" },
                    sceneFreezeSource = obj.optString("sceneFreezeSource", ""),
                    sceneFreezeReason = obj.optString("sceneFreezeReason", ""),
                    sceneFreezeSinceMs = obj.optLong("sceneFreezeSinceMs", 0L).coerceAtLeast(0L),
                    freezeFilterAvailable = obj.optBoolean("freezeFilterAvailable", false),
                    freezeFilterEnabled = obj.optBoolean("freezeFilterEnabled", false),
                    freezeFilterSource = obj.optString("freezeFilterSource", ""),
                    freezeFilterName = obj.optString("freezeFilterName", ""),
                    hostAppVersion = obj.optString("appVersion", "").ifBlank { obj.optString("version", "") }.trim()
                )
            } else if (cmd == "dir_state") {
                parseDirStatePayload(data)
            } else {
                null
            }
            val fbObj = obj.optJSONObject("obsFallback")
            val obsFb = if (fbObj != null) {
                RelayObsFallback(
                    port = fbObj.optInt("port", 4455),
                    targetMic = fbObj.optString("targetMic", ""),
                    password = fbObj.optString("password", ""),
                    directObsAllowed = fbObj.optBoolean("directObsAllowed", obj.optBoolean("allowDirectObsFallback", false))
                )
            } else {
                null
            }
            return ParsedRelayEnvelope(
                ok = true,
                encrypted = true,
                src = src,
                cmd = cmd,
                data = data,
                auth = auth,
                seq = seq,
                ts = ts,
                sid = sid,
                telemetry = telemetry,
                obsFallback = obsFb,
                bootstrapReason = obj.optString("reason", ""),
                hostUuid = obj.optString("hostUuid", ""),
                role = obj.optString("role", ""),
                reqNonce = obj.optString("reqNonce", ""),
                ephPub = obj.optString("ephPub", ""),
                targetDeviceId = obj.optString("targetDeviceId", ""),
                hostEphPub = obj.optString("hostEphPub", ""),
                sealed = obj.optString("sealed", "")
            )
        }

        if (!allowLegacy) return null
        val pkt = parseRelayPacket(rawMsg) ?: return null
        return ParsedRelayEnvelope(
            ok = true,
            encrypted = false,
            src = pkt.src,
            cmd = pkt.cmd,
            data = pkt.data,
            auth = pkt.auth,
            telemetry = if (pkt.cmd == "dir_state") parseDirStatePayload(pkt.data) else null
        )
    }

    fun getInternetRelayTopic(pairingCode: String): String {
        val clean = pairingCode.trim().uppercase()
        if (clean.isEmpty()) return ""
        val hash = sha256Base64("PresenterSync_RelayTopic_v1|$clean")
        val safe = nonAlnumRegex.replace(hash, "")
        return "psync_" + safe.take(28)
    }

    fun getInternetRelayAuthToken(pairingCode: String, password: String = ""): String {
        val clean = pairingCode.trim().uppercase()
        val hash = sha256Base64("PresenterSync_RelayAuth_v1|$clean|$password")
        return nonAlnumRegex.replace(hash, "")
    }

    fun formatRelayPacket(src: String, cmd: String, data: String, authToken: String): String {
        return "PSRELAY|$src|$cmd|$data|$authToken"
    }

    fun parseRelayPacket(rawMsg: String): RelayPacket? {
        val match = relayPacketRegex.find(rawMsg) ?: return null
        return RelayPacket(
            src = match.groupValues[1],
            cmd = match.groupValues[2],
            data = match.groupValues[3],
            auth = match.groupValues[4]
        )
    }
}
