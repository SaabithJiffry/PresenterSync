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
