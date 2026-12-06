package com.saabithjiffry.presentersync.remote.network

import android.content.Context
import android.content.ContextWrapper
import android.content.SharedPreferences
import com.saabithjiffry.presentersync.remote.config.NetworkMode
import com.saabithjiffry.presentersync.remote.config.RemoteConfigStore
import okhttp3.OkHttpClient
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import okhttp3.mockwebserver.Dispatcher
import okhttp3.mockwebserver.MockResponse
import okhttp3.mockwebserver.MockWebServer
import okhttp3.mockwebserver.RecordedRequest
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicLong
import java.util.concurrent.atomic.AtomicReference

class RelaySyncHandshakeTest {

    private lateinit var server: MockWebServer
    private lateinit var httpClient: OkHttpClient

    @Before
    fun setUp() {
        server = MockWebServer()
        server.start()
        httpClient = OkHttpClient.Builder().build()
    }

    @After
    fun tearDown() {
        httpClient.dispatcher.executorService.shutdown()
        httpClient.connectionPool.evictAll()
        runCatching { server.shutdown() }
    }

    @Test
    fun primaryUnmutedHydratesAndroidDefaultMutedWithoutInversionAndSendsIdempotentSetMute() {
        val code = "PAIRUNM"
        val pass = "pw123"
        val topic = RelayCrypto.getInternetRelayTopic(code)
        val auth = RelayCrypto.getInternetRelayAuthToken(code, pass)

        val fakeContext = InMemoryPrefsContext()
        val store = RemoteConfigStore(fakeContext)
        store.update {
            it.copy(
                networkMode = NetworkMode.INTERNET,
                internetPairingCode = code,
                obsPassword = pass,
                relayBaseUrl = "http://${server.hostName}:${server.port}",
                isMuted = true // Android starts muted locally while Primary Host is unmuted
            )
        }

        val clockMs = AtomicLong(10_000L)
        val manager = ConnectionManager(
            context = fakeContext,
            configStore = store,
            clockMs = { clockMs.get() }
        )
        manager.reconnectBaseDelayMs = 40L

        val wsRef = AtomicReference<WebSocket>()
        val syncedUnmuted = CountDownLatch(1)
        val setMuteTrueSeen = CountDownLatch(1)
        val postedCmds = CopyOnWriteArrayList<Pair<String, String>>()
        val debugEvents = CopyOnWriteArrayList<String>()

        server.dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest): MockResponse {
                val path = request.path.orEmpty()
                debugEvents.add("HTTP:${request.method}:$path")
                if (path == "/$topic/ws") {
                    return MockResponse().withWebSocketUpgrade(object : WebSocketListener() {
                        override fun onOpen(webSocket: WebSocket, response: Response) {
                            debugEvents.add("WS_OPEN")
                            wsRef.set(webSocket)
                            webSocket.send("""{"event":"open"}""")
                        }
                    })
                }
                if (path == "/$topic" && request.method == "POST") {
                    val body = request.body.readUtf8()
                    val pkt = RelayCrypto.parseRelayEnvelope(body, code, pass, allowLegacy = false)
                    debugEvents.add("POST_PKT:${pkt?.ok}:${pkt?.cmd}:${pkt?.error}")
                    if (pkt != null && pkt.ok && pkt.auth == auth) {
                        postedCmds.add(pkt.cmd to pkt.data)
                        if (pkt.cmd == "sync_req") {
                            val snap = RelayCrypto.formatEncryptedRelayPacket(
                                src = "host",
                                cmd = "state",
                                data = "0",
                                pairingCode = code,
                                password = pass,
                                seq = 1L,
                                sid = "host-session-1"
                            )
                            val sent = wsRef.get()?.send("""{"event":"message","message":"$snap"}""")
                            debugEvents.add("WS_SEND_STATE:$sent")
                        } else if (pkt.cmd == "set_mute" && pkt.data == "1") {
                            val ackSnap = RelayCrypto.formatEncryptedRelayPacket(
                                src = "host",
                                cmd = "state",
                                data = "1",
                                pairingCode = code,
                                password = pass,
                                seq = 2L,
                                sid = "host-session-1"
                            )
                            wsRef.get()?.send("""{"event":"message","message":"$ackSnap"}""")
                            setMuteTrueSeen.countDown()
                        }
                    }
                    return MockResponse().setResponseCode(200).setBody("""{"id":"ok"}""")
                }
                return MockResponse().setResponseCode(404)
            }
        }

        manager.start()
        val deadline = System.currentTimeMillis() + 5000L
        while (System.currentTimeMillis() < deadline) {
            val st = manager.uiState.value
            if (st.connected && st.channelType == ChannelType.WAN_RELAY && !st.isMuted) {
                syncedUnmuted.countDown()
                break
            }
            Thread.sleep(25L)
        }
        assertTrue(
            "Android immediately adopts Primary unmuted (false) state on WAN Relay connect (ui=${manager.uiState.value}, posted=$postedCmds, ev=$debugEvents)",
            syncedUnmuted.await(1, TimeUnit.SECONDS)
        )
        assertFalse(manager.uiState.value.isMuted)

        assertTrue(manager.toggleMuteFromHud())
        assertTrue("WAN Relay mute action dispatches idempotent set_mute=1 instead of relative toggle_mute", setMuteTrueSeen.await(3, TimeUnit.SECONDS))
        assertTrue(postedCmds.none { it.first == "toggle_mute" })
        assertTrue(manager.uiState.value.isMuted)

        manager.stop()
    }

    @Test
    fun staleWanRelayReconnectsOnScreenWakeAndFreshInstallGeneratesFreshSid() {
        val code = "PAIRWAKE"
        val pass = "pw456"
        val topic = RelayCrypto.getInternetRelayTopic(code)
        val wsConnections = AtomicInteger(0)
        val secondWsLatch = CountDownLatch(2)
        val seenSids = CopyOnWriteArrayList<String>()

        server.dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest): MockResponse {
                val path = request.path.orEmpty()
                if (path == "/$topic/ws") {
                    wsConnections.incrementAndGet()
                    secondWsLatch.countDown()
                    return MockResponse().withWebSocketUpgrade(object : WebSocketListener() {
                        override fun onOpen(webSocket: WebSocket, response: Response) {
                            webSocket.send("""{"event":"open"}""")
                            val reply = RelayCrypto.formatEncryptedRelayPacket(
                                src = "host",
                                cmd = "state",
                                data = "0",
                                pairingCode = code,
                                password = pass,
                                seq = wsConnections.get().toLong(),
                                sid = "host-${wsConnections.get()}"
                            )
                            webSocket.send("""{"event":"message","message":"$reply"}""")
                        }
                    })
                }
                if (path == "/$topic" && request.method == "POST") {
                    val body = request.body.readUtf8()
                    val pkt = RelayCrypto.parseRelayEnvelope(body, code, pass, allowLegacy = false)
                    if (pkt != null && pkt.ok && pkt.sid.isNotBlank()) {
                        seenSids.add(pkt.sid)
                    }
                    return MockResponse().setResponseCode(200).setBody("""{"id":"ok"}""")
                }
                return MockResponse().setResponseCode(404)
            }
        }

        val fakeContext = InMemoryPrefsContext()
        val store = RemoteConfigStore(fakeContext)
        store.update {
            it.copy(
                networkMode = NetworkMode.INTERNET,
                internetPairingCode = code,
                obsPassword = pass,
                relayBaseUrl = "http://${server.hostName}:${server.port}"
            )
        }
        val clockMs = AtomicLong(10_000L)
        val manager = ConnectionManager(
            context = fakeContext,
            configStore = store,
            clockMs = { clockMs.get() }
        )
        manager.wakeStalenessMs = 5_000L
        manager.reconnectBaseDelayMs = 40L

        manager.start()
        val deadline = System.currentTimeMillis() + 4000L
        while (System.currentTimeMillis() < deadline && !manager.uiState.value.connected) {
            Thread.sleep(20L)
        }
        assertTrue(manager.uiState.value.connected)

        // Advance past wake staleness -> screen wake tears down stale WS and opens a fresh session + sync_req
        clockMs.addAndGet(30_000L)
        manager.onScreenWakeOrNetworkChanged()
        assertTrue(secondWsLatch.await(4, TimeUnit.SECONDS))
        manager.stop()

        // Distinct RelayClient instance (simulating reinstall) gets a distinct sid
        val distinctLatch = CountDownLatch(1)
        val c1 = RelayClient(httpClient, code, pass, object : RelaySessionCallbacks {
            override fun onRelayConnected() { distinctLatch.countDown() }
            override fun onRelayAuthFailed() {}
            override fun onRelayMuteState(muted: Boolean) {}
            override fun onCloseRemoteSignal() {}
            override fun onRelayDisconnected(reason: String) {}
        }, httpBaseUrl = "http://${server.hostName}:${server.port}")
        c1.connect()
        assertTrue(distinctLatch.await(3, TimeUnit.SECONDS))
        c1.sendSyncRequest(force = true)
        val sidDeadline = System.currentTimeMillis() + 3000L
        while (System.currentTimeMillis() < sidDeadline && seenSids.distinct().size < 2) {
            Thread.sleep(25L)
        }
        c1.close()
        assertTrue("Expected distinct sid across reconnect/reinstall sessions (seen=$seenSids)", seenSids.distinct().size >= 2)
    }

    @Test
    fun wanRelayBootstrapProvisionsObsPasswordAndUnlocksEncryptedStateSync() {
        val code = "PAIRBOOT"
        val sessionCode = "K7M-9P2"
        val obsPw = "ObsWanSecret99"
        val topic = RelayCrypto.getInternetRelayTopic(code)
        val bootSecret = RelayCrypto.getBootstrapSecret(sessionCode)
        val bootAuth = RelayCrypto.getInternetRelayAuthToken(code, bootSecret)
        val mainAuth = RelayCrypto.getInternetRelayAuthToken(code, obsPw)

        val fakeContext = InMemoryPrefsContext()
        val store = RemoteConfigStore(fakeContext)
        store.update {
            it.copy(
                networkMode = NetworkMode.INTERNET,
                internetPairingCode = code,
                sessionPairingCode = sessionCode,
                obsPassword = "",
                directObsFallbackAllowed = false,
                relayBaseUrl = "http://${server.hostName}:${server.port}",
                isMuted = true
            )
        }
        val expectedDevId = SessionPairingClient.getOrCreateDeviceId(fakeContext)
        com.saabithjiffry.presentersync.remote.util.DiagnosticLogger.clearBreadcrumbs()
        val manager = ConnectionManager(context = fakeContext, configStore = store, clockMs = { 10_000L })
        manager.reconnectBaseDelayMs = 40L

        val wsRef = AtomicReference<WebSocket>()
        val synced = CountDownLatch(1)
        val debugEvents = CopyOnWriteArrayList<String>()
        val eavesdropBlocked = AtomicReference(false)

        server.dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest): MockResponse {
                val path = request.path.orEmpty()
                debugEvents.add("HTTP:${request.method}:$path")
                if (path == "/$topic/ws") {
                    return MockResponse().withWebSocketUpgrade(object : WebSocketListener() {
                        override fun onOpen(webSocket: WebSocket, response: Response) {
                            debugEvents.add("WS_OPEN")
                            wsRef.set(webSocket)
                            webSocket.send("""{"event":"open"}""")
                        }
                    })
                }
                if (path == "/$topic" && request.method == "POST") {
                    val body = request.body.readUtf8()
                    val bootPkt = RelayCrypto.parseRelayEnvelope(body, code, bootSecret, allowLegacy = false)
                    debugEvents.add("BOOT:${bootPkt?.ok}:${bootPkt?.cmd}:${bootPkt?.error}")
                    if (bootPkt != null && bootPkt.ok && bootPkt.encrypted && bootPkt.auth == bootAuth && bootPkt.cmd == "pair_bootstrap") {
                        assertEquals("K7M9P2", org.json.JSONObject(RelayCrypto.decryptRelayPayload(body, code, bootSecret)!!).optString("code"))
                        assertEquals(expectedDevId, org.json.JSONObject(RelayCrypto.decryptRelayPayload(body, code, bootSecret)!!).optString("deviceId"))
                        assertTrue(bootPkt.reqNonce.isNotBlank())
                        assertTrue(bootPkt.ephPub.isNotBlank())
                        val reply = buildSealedBootstrapReply(
                            code = code,
                            bootSecret = bootSecret,
                            targetDeviceId = expectedDevId,
                            reqNonce = bootPkt.reqNonce,
                            peerEphPub = bootPkt.ephPub,
                            innerCmd = "pair_bootstrap_ok",
                            sid = "host-b1"
                        ) { inner ->
                            inner.put("role", "Presenter")
                            inner.put("allowDirectObsFallback", true)
                            inner.put(
                                "obsFallback",
                                org.json.JSONObject()
                                    .put("port", 4466)
                                    .put("targetMic", "StageMic")
                                    .put("password", obsPw)
                                    .put("directObsAllowed", true)
                            )
                        }
                        // Verify passive eavesdropper knowing SessionPairingCode cannot decrypt sealed inner payload
                        val outerEnv = RelayCrypto.parseRelayEnvelope(reply, code, bootSecret, allowLegacy = false)!!
                        val eavesKp = RelayCrypto.generateEcdhP256KeyPair()
                        val eavesShared = RelayCrypto.deriveEcdhP256SharedSha256B64(eavesKp.privateKey, outerEnv.hostEphPub)!!
                        val eavesSec = RelayCrypto.getBootstrapReplySecret(bootSecret, outerEnv.reqNonce, eavesShared)
                        val eavesInner = RelayCrypto.parseRelayEnvelope(outerEnv.sealed, code, eavesSec, allowLegacy = false)
                        eavesdropBlocked.set(eavesInner == null || !eavesInner.ok)

                        wsRef.get()?.send("""{"event":"message","message":"$reply"}""")
                        return MockResponse().setResponseCode(200).setBody("""{"id":"ok"}""")
                    }
                    val mainPkt = RelayCrypto.parseRelayEnvelope(body, code, obsPw, allowLegacy = false)
                    debugEvents.add("MAIN:${mainPkt?.ok}:${mainPkt?.cmd}:${mainPkt?.error}")
                    if (mainPkt != null && mainPkt.ok && mainPkt.auth == mainAuth && mainPkt.cmd == "sync_req") {
                        val snap = RelayCrypto.formatEncryptedRelayPacket(
                            src = "host",
                            cmd = "state",
                            data = "0",
                            pairingCode = code,
                            password = obsPw,
                            seq = 2L,
                            sid = "host-b1"
                        )
                        wsRef.get()?.send("""{"event":"message","message":"$snap"}""")
                    }
                    return MockResponse().setResponseCode(200).setBody("""{"id":"ok"}""")
                }
                return MockResponse().setResponseCode(404)
            }
        }

        manager.start()
        val deadline = System.currentTimeMillis() + 6000L
        while (System.currentTimeMillis() < deadline) {
            val curCfg = store.current
            val st = manager.uiState.value
            if (curCfg.obsPassword == obsPw && st.connected && !st.isMuted) {
                synced.countDown()
                break
            }
            Thread.sleep(25L)
        }
        assertTrue("Cross-network WAN Relay bootstrap provisions obsPassword and completes encrypted state sync (ui=${manager.uiState.value}, cfgPw=${store.current.obsPassword}, crumbs=${com.saabithjiffry.presentersync.remote.util.DiagnosticLogger.getBreadcrumbsSnapshot()}, ev=$debugEvents)", synced.await(1, TimeUnit.SECONDS))
        assertTrue("Passive eavesdropper must fail to decrypt ECDH-sealed inner reply", eavesdropBlocked.get())
        assertEquals(obsPw, store.current.obsPassword)
        assertEquals(4466, store.current.hostPort)
        assertEquals("StageMic", store.current.targetMicName)
        assertTrue(store.current.directObsFallbackAllowed)
        assertFalse(manager.uiState.value.isMuted)
        manager.stop()
    }

    @Test
    fun wanRelayBootstrapDeniedRevokedWipesStoredSecrets() {
        val code = "PAIRREV"
        val sessionCode = "REV123"
        val topic = RelayCrypto.getInternetRelayTopic(code)
        val bootSecret = RelayCrypto.getBootstrapSecret(sessionCode)
        val bootAuth = RelayCrypto.getInternetRelayAuthToken(code, bootSecret)

        val fakeContext = InMemoryPrefsContext()
        val store = RemoteConfigStore(fakeContext)
        store.update {
            it.copy(
                networkMode = NetworkMode.INTERNET,
                internetPairingCode = code,
                sessionPairingCode = sessionCode,
                sessionToken = "stale-tok-123",
                obsPassword = "OldSecretPassword",
                directObsFallbackAllowed = true,
                relayBaseUrl = "http://${server.hostName}:${server.port}"
            )
        }
        val expectedDevId = SessionPairingClient.getOrCreateDeviceId(fakeContext)
        com.saabithjiffry.presentersync.remote.util.DiagnosticLogger.clearBreadcrumbs()
        val manager = ConnectionManager(context = fakeContext, configStore = store, clockMs = { 10_000L })
        val authFailedLatch = CountDownLatch(1)
        val wsRef = AtomicReference<WebSocket>()
        val revEvents = CopyOnWriteArrayList<String>()

        server.dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest): MockResponse {
                val path = request.path.orEmpty()
                revEvents.add("HTTP:${request.method}:$path")
                if (path == "/$topic/ws") {
                    return MockResponse().withWebSocketUpgrade(object : WebSocketListener() {
                        override fun onOpen(webSocket: WebSocket, response: Response) {
                            revEvents.add("WS_OPEN")
                            wsRef.set(webSocket)
                            webSocket.send("""{"event":"open"}""")
                            // Cross-device denial for a different deviceId must be ignored (no DoS wipe!)
                            val foreignKp = RelayCrypto.generateEcdhP256KeyPair()
                            val foreignDeny = buildSealedBootstrapReply(
                                code = code,
                                bootSecret = bootSecret,
                                targetDeviceId = "other-device-999",
                                reqNonce = "foreign-nonce",
                                peerEphPub = foreignKp.publicKeyB64,
                                innerCmd = "pair_bootstrap_denied",
                                sid = "host-rev-other"
                            ) { inner ->
                                inner.put("reason", "revoked")
                                inner.put("allowDirectObsFallback", false)
                            }
                            webSocket.send("""{"event":"message","message":"$foreignDeny"}""")
                        }
                    })
                }
                if (path == "/$topic" && request.method == "POST") {
                    val body = request.body.readUtf8()
                    val bootPkt = RelayCrypto.parseRelayEnvelope(body, code, bootSecret, allowLegacy = false)
                    revEvents.add("POST:${bootPkt?.ok}:${bootPkt?.cmd}")
                    if (bootPkt != null && bootPkt.ok && bootPkt.encrypted && bootPkt.auth == bootAuth && bootPkt.cmd == "pair_bootstrap") {
                        // Healthy peer's password remained intact across foreign-device denial before targeted denial
                        assertEquals("OldSecretPassword", store.current.obsPassword)
                        val targetedDeny = buildSealedBootstrapReply(
                            code = code,
                            bootSecret = bootSecret,
                            targetDeviceId = expectedDevId,
                            reqNonce = bootPkt.reqNonce,
                            peerEphPub = bootPkt.ephPub,
                            innerCmd = "pair_bootstrap_denied",
                            sid = "host-rev"
                        ) { inner ->
                            inner.put("reason", "revoked")
                            inner.put("allowDirectObsFallback", false)
                        }
                        wsRef.get()?.send("""{"event":"message","message":"$targetedDeny"}""")
                    }
                    return MockResponse().setResponseCode(200).setBody("""{"id":"ok"}""")
                }
                return MockResponse().setResponseCode(200).setBody("""{"id":"ok"}""")
            }
        }

        manager.start()
        val deadline = System.currentTimeMillis() + 6000L
        while (System.currentTimeMillis() < deadline) {
            if (manager.uiState.value.connStatus == ConnStatus.AUTH_FAILED && store.current.obsPassword.isEmpty()) {
                authFailedLatch.countDown()
                break
            }
            Thread.sleep(25L)
        }
        assertTrue("Targeted revoked WAN Relay bootstrap reply must wipe secrets and set AUTH_FAILED (ui=${manager.uiState.value}, cfgPw=${store.current.obsPassword}, crumbs=${com.saabithjiffry.presentersync.remote.util.DiagnosticLogger.getBreadcrumbsSnapshot()}, ev=$revEvents)", authFailedLatch.await(1, TimeUnit.SECONDS))
        assertEquals("", store.current.obsPassword)
        assertEquals("", store.current.sessionToken)
        assertFalse(store.current.directObsFallbackAllowed)
        manager.stop()
    }

    @Test
    fun relayClientEmitsClockSkewAlertEvenWhenBootstrapSecretIsSet() {
        val code = "PAIRSKEW"
        val pass = "SkewSecret99"
        val topic = RelayCrypto.getInternetRelayTopic(code)
        val skewWarnLatch = CountDownLatch(1)
        val warnCode = AtomicReference("")

        server.dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest): MockResponse {
                val path = request.path.orEmpty()
                if (path == "/$topic/ws") {
                    return MockResponse().withWebSocketUpgrade(object : WebSocketListener() {
                        override fun onOpen(webSocket: WebSocket, response: Response) {
                            webSocket.send("""{"event":"open"}""")
                            val stalePkt = RelayCrypto.formatEncryptedRelayPacket(
                                src = "host",
                                cmd = "state",
                                data = "1",
                                pairingCode = code,
                                password = pass,
                                seq = 1L,
                                ts = (System.currentTimeMillis() / 1000L) - 600L,
                                sid = "host-skew"
                            )
                            webSocket.send("""{"event":"message","message":"$stalePkt"}""")
                        }
                    })
                }
                return MockResponse().setResponseCode(200).setBody("""{"id":"ok"}""")
            }
        }

        val client = RelayClient(
            httpClient = httpClient,
            pairingCode = code,
            password = pass,
            callbacks = object : RelaySessionCallbacks {
                override fun onRelayConnected() {}
                override fun onRelayAuthFailed() {}
                override fun onRelayMuteState(muted: Boolean) {}
                override fun onCloseRemoteSignal() {}
                override fun onRelayDisconnected(reason: String) {}
                override fun onRelayWarning(code: String, message: String) {
                    warnCode.set(code)
                    if (code == "clock_skew") skewWarnLatch.countDown()
                }
            },
            httpBaseUrl = "http://${server.hostName}:${server.port}",
            sessionPairingCode = "K7M-9P2",
            deviceId = "dev-skew-1"
        )
        client.connect()
        assertTrue("clock_skew warning must surface even when bootstrapSecret is active (got=${warnCode.get()})", skewWarnLatch.await(4, TimeUnit.SECONDS))
        assertEquals("clock_skew", warnCode.get())
        client.close()
    }

    @Test
    fun relayClientClearsActivePasswordOnRbacDowngrade() {
        val code = "PAIRRBAC"
        val sessionCode = "K7M-9P2"
        val obsPw = "TempObsSecret77"
        val topic = RelayCrypto.getInternetRelayTopic(code)
        val bootSecret = RelayCrypto.getBootstrapSecret(sessionCode)
        val bootAuth = RelayCrypto.getInternetRelayAuthToken(code, bootSecret)

        val wsRef = AtomicReference<WebSocket>()
        val step = AtomicInteger(0)
        val mutedEvents = CopyOnWriteArrayList<Boolean>()
        val unlockedLatch = CountDownLatch(1)
        val downgradedLatch = CountDownLatch(1)

        server.dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest): MockResponse {
                val path = request.path.orEmpty()
                if (path == "/$topic/ws") {
                    return MockResponse().withWebSocketUpgrade(object : WebSocketListener() {
                        override fun onOpen(webSocket: WebSocket, response: Response) {
                            wsRef.set(webSocket)
                            webSocket.send("""{"event":"open"}""")
                        }
                    })
                }
                if (path == "/$topic" && request.method == "POST") {
                    val body = request.body.readUtf8()
                    val bootPkt = RelayCrypto.parseRelayEnvelope(body, code, bootSecret, allowLegacy = false)
                    if (bootPkt != null && bootPkt.ok && bootPkt.auth == bootAuth && bootPkt.cmd == "pair_bootstrap") {
                        val cur = step.incrementAndGet()
                        if (cur == 1) {
                            val okReply = buildSealedBootstrapReply(
                                code = code,
                                bootSecret = bootSecret,
                                targetDeviceId = "dev-rbac-1",
                                reqNonce = bootPkt.reqNonce,
                                peerEphPub = bootPkt.ephPub,
                                innerCmd = "pair_bootstrap_ok",
                                sid = "host-rbac-1"
                            ) { inner ->
                                inner.put("role", "Presenter")
                                inner.put("allowDirectObsFallback", true)
                                inner.put(
                                    "obsFallback",
                                    org.json.JSONObject()
                                        .put("port", 4455)
                                        .put("targetMic", "Mic")
                                        .put("password", obsPw)
                                        .put("directObsAllowed", true)
                                )
                            }
                            wsRef.get()?.send("""{"event":"message","message":"$okReply"}""")
                            val st1 = RelayCrypto.formatEncryptedRelayPacket("host", "state", "1", code, obsPw, seq = 2L, sid = "host-rbac-1")
                            wsRef.get()?.send("""{"event":"message","message":"$st1"}""")
                        } else {
                            val tallyReply = buildSealedBootstrapReply(
                                code = code,
                                bootSecret = bootSecret,
                                targetDeviceId = "dev-rbac-1",
                                reqNonce = bootPkt.reqNonce,
                                peerEphPub = bootPkt.ephPub,
                                innerCmd = "pair_bootstrap_ok",
                                sid = "host-rbac-2"
                            ) { inner ->
                                inner.put("role", "Tally-Only")
                                inner.put("allowDirectObsFallback", false)
                                inner.put(
                                    "obsFallback",
                                    org.json.JSONObject()
                                        .put("port", 4455)
                                        .put("targetMic", "Mic")
                                        .put("password", "")
                                        .put("directObsAllowed", false)
                                )
                            }
                            wsRef.get()?.send("""{"event":"message","message":"$tallyReply"}""")
                        }
                    }
                    return MockResponse().setResponseCode(200).setBody("""{"id":"ok"}""")
                }
                return MockResponse().setResponseCode(200).setBody("""{"id":"ok"}""")
            }
        }

        val openLatch = CountDownLatch(1)
        val client = RelayClient(
            httpClient = httpClient,
            pairingCode = code,
            password = "",
            callbacks = object : RelaySessionCallbacks {
                override fun onRelayConnected() { openLatch.countDown() }
                override fun onRelayAuthFailed() {}
                override fun onRelayMuteState(muted: Boolean) {
                    mutedEvents.add(muted)
                }
                override fun onRelayObsFallbackProvisioned(port: Int, targetMic: String, password: String, directObsAllowed: Boolean) {
                    if (directObsAllowed && password == obsPw) unlockedLatch.countDown()
                    if (!directObsAllowed && password.isEmpty()) downgradedLatch.countDown()
                }
                override fun onCloseRemoteSignal() {}
                override fun onRelayDisconnected(reason: String) {}
            },
            httpBaseUrl = "http://${server.hostName}:${server.port}",
            sessionPairingCode = sessionCode,
            deviceId = "dev-rbac-1"
        )
        client.connect()
        assertTrue(openLatch.await(3, TimeUnit.SECONDS))
        // Note: RelayClient.onOpen() already automatically triggers the initial pair_bootstrap(force=false)
        assertTrue("Initial Presenter bootstrap must provision obsPassword", unlockedLatch.await(4, TimeUnit.SECONDS))
        val waitMuteStart = System.currentTimeMillis()
        while (System.currentTimeMillis() - waitMuteStart < 1500L && mutedEvents.isEmpty()) Thread.sleep(20L)
        assertEquals(listOf(true), mutedEvents.toList())

        // Trigger second bootstrap after role downgrade to Tally-Only
        assertTrue(client.sendPairBootstrap(true))
        assertTrue("RBAC downgrade must invoke onRelayObsFallbackProvisioned with empty password", downgradedLatch.await(4, TimeUnit.SECONDS))
        // Subsequent state encrypted under old obsPw must NOT decrypt once activePassword is cleared
        val st2 = RelayCrypto.formatEncryptedRelayPacket("host", "state", "0", code, obsPw, seq = 3L, sid = "host-rbac-1")
        wsRef.get()?.send("""{"event":"message","message":"$st2"}""")
        Thread.sleep(300L)
        assertEquals("Old obsPw state packets must NOT decrypt after activePassword cleared on downgrade", listOf(true), mutedEvents.toList())
        client.close()
    }

    @Test
    fun wanRelayAutoBootstrapDisabledWhenRelayEncryptionOff() {
        val code = "PAIRPLAIN"
        val topic = RelayCrypto.getInternetRelayTopic(code)
        val bootReqCount = AtomicInteger(0)

        val fakeContext = InMemoryPrefsContext()
        val store = RemoteConfigStore(fakeContext)
        store.update {
            it.copy(
                networkMode = NetworkMode.INTERNET,
                internetPairingCode = code,
                sessionPairingCode = "K7M-9P2",
                obsPassword = "",
                enableRelayEncryption = false,
                allowLegacyPlaintextRelay = true,
                relayBaseUrl = "http://${server.hostName}:${server.port}"
            )
        }
        val manager = ConnectionManager(context = fakeContext, configStore = store, clockMs = { 10_000L })

        server.dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest): MockResponse {
                val path = request.path.orEmpty()
                if (path == "/$topic/ws") {
                    return MockResponse().withWebSocketUpgrade(object : WebSocketListener() {
                        override fun onOpen(webSocket: WebSocket, response: Response) {
                            webSocket.send("""{"event":"open"}""")
                        }
                    })
                }
                if (path == "/$topic" && request.method == "POST") {
                    val body = request.body.readUtf8()
                    if (body.contains("pair_bootstrap")) {
                        bootReqCount.incrementAndGet()
                    }
                }
                return MockResponse().setResponseCode(200).setBody("""{"id":"ok"}""")
            }
        }

        manager.start()
        Thread.sleep(1900L)
        manager.stop()
        assertEquals("Auto WAN bootstrap must not send requests when enableRelayEncryption=false", 0, bootReqCount.get())
    }

    private fun buildSealedBootstrapReply(
        code: String,
        bootSecret: String,
        targetDeviceId: String,
        reqNonce: String,
        peerEphPub: String,
        innerCmd: String,
        sid: String = "host-b1",
        extraJson: (org.json.JSONObject) -> Unit = {}
    ): String {
        val nowSec = System.currentTimeMillis() / 1000L
        val bootAuth = RelayCrypto.getInternetRelayAuthToken(code, bootSecret)
        val hostKp = RelayCrypto.generateEcdhP256KeyPair()
        val sharedHash = RelayCrypto.deriveEcdhP256SharedSha256B64(hostKp.privateKey, peerEphPub)!!
        val replySecret = RelayCrypto.getBootstrapReplySecret(bootSecret, reqNonce, sharedHash)
        val innerAuth = RelayCrypto.getInternetRelayAuthToken(code, replySecret)
        val innerObj = org.json.JSONObject()
            .put("v", 2)
            .put("src", "host")
            .put("cmd", innerCmd)
            .put("data", if (innerCmd == "pair_bootstrap_ok") "1" else "0")
            .put("seq", 1L)
            .put("ts", nowSec)
            .put("sid", sid)
            .put("auth", innerAuth)
            .put("targetDeviceId", targetDeviceId)
            .put("reqNonce", reqNonce)
        extraJson(innerObj)
        val sealed = RelayCrypto.encryptRelayPayload(innerObj.toString(), code, replySecret, envelopeVersion = 2)
        val outerObj = org.json.JSONObject()
            .put("v", 2)
            .put("src", "host")
            .put("cmd", "pair_bootstrap_reply")
            .put("data", "1")
            .put("seq", 1L)
            .put("ts", nowSec)
            .put("sid", sid)
            .put("auth", bootAuth)
            .put("targetDeviceId", targetDeviceId)
            .put("reqNonce", reqNonce)
            .put("hostEphPub", hostKp.publicKeyB64)
            .put("sealed", sealed)
        return RelayCrypto.encryptRelayPayload(outerObj.toString(), code, bootSecret, envelopeVersion = 2)
    }

    private class InMemoryPrefsContext : ContextWrapper(null) {
        private val prefs = InMemorySharedPreferences()
        override fun getApplicationContext(): Context = this
        override fun getSharedPreferences(name: String?, mode: Int): SharedPreferences = prefs
        override fun getSystemService(name: String): Any? = null
    }

    private class InMemorySharedPreferences : SharedPreferences {
        private val map = linkedMapOf<String, Any?>()
        override fun getAll(): MutableMap<String, *> = map.toMutableMap()
        override fun getString(key: String?, defValue: String?): String? = map[key] as? String ?: defValue
        override fun getStringSet(key: String?, defValues: MutableSet<String>?): MutableSet<String>? = defValues
        override fun getInt(key: String?, defValue: Int): Int = map[key] as? Int ?: defValue
        override fun getLong(key: String?, defValue: Long): Long = map[key] as? Long ?: defValue
        override fun getFloat(key: String?, defValue: Float): Float = map[key] as? Float ?: defValue
        override fun getBoolean(key: String?, defValue: Boolean): Boolean = map[key] as? Boolean ?: defValue
        override fun contains(key: String?): Boolean = map.containsKey(key)
        override fun edit(): SharedPreferences.Editor = object : SharedPreferences.Editor {
            private val pending = linkedMapOf<String, Any?>()
            private var cleared = false
            override fun putString(key: String?, value: String?) = apply { if (key != null) pending[key] = value }
            override fun putStringSet(key: String?, values: MutableSet<String>?) = this
            override fun putInt(key: String?, value: Int) = apply { if (key != null) pending[key] = value }
            override fun putLong(key: String?, value: Long) = apply { if (key != null) pending[key] = value }
            override fun putFloat(key: String?, value: Float) = apply { if (key != null) pending[key] = value }
            override fun putBoolean(key: String?, value: Boolean) = apply { if (key != null) pending[key] = value }
            override fun remove(key: String?) = apply { if (key != null) pending[key] = null }
            override fun clear() = apply { cleared = true }
            override fun commit(): Boolean { apply(); return true }
            override fun apply() {
                if (cleared) map.clear()
                for ((k, v) in pending) {
                    if (v == null) map.remove(k) else map[k] = v
                }
            }
        }
        override fun registerOnSharedPreferenceChangeListener(listener: SharedPreferences.OnSharedPreferenceChangeListener?) {}
        override fun unregisterOnSharedPreferenceChangeListener(listener: SharedPreferences.OnSharedPreferenceChangeListener?) {}
    }
}
