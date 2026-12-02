package com.saabithjiffry.presentersync.remote.network

import com.saabithjiffry.presentersync.remote.config.NetworkMode
import com.saabithjiffry.presentersync.remote.config.RemoteConfig
import kotlinx.coroutines.runBlocking
import okhttp3.mockwebserver.MockResponse
import okhttp3.mockwebserver.MockWebServer
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class BridgeRelayClientTest {

    @Test
    fun parseTargetUri_validatesSchemePortIpsAndNonce() {
        val uri = "presentersync-bridge://handoff?v=1&ips=192.168.1.25,10.0.0.8&p=51234&n=0123456789abcdef0123456789abcdef&name=LecturePC"
        val target = BridgeRelayClient.parseTargetUri(uri)
        assertNotNull(target)
        assertEquals(listOf("192.168.1.25", "10.0.0.8"), target!!.ips)
        assertEquals(51234, target.port)
        assertEquals("0123456789abcdef0123456789abcdef", target.nonce)
        assertEquals("LecturePC", target.remoteName)

        assertNull(BridgeRelayClient.parseTargetUri("presentersync://pair?v=2&h=192.168.1.1"))
        assertNull(BridgeRelayClient.parseTargetUri("presentersync-bridge://handoff?v=1&ips=192.168.1.25&p=70000&n=0123456789abcdef"))
        assertNull(BridgeRelayClient.parseTargetUri("presentersync-bridge://handoff?v=1&ips=192.168.1.25&p=51234&n=short"))

        // F-11: Strict parsed numeric IPv4 private/loopback validation + malformed percent-encoding guard
        val rfc1918 = BridgeRelayClient.parseTargetUri(
            "presentersync-bridge://handoff?v=1&ips=172.16.0.5,172.31.255.10,127.0.0.1&p=51234&n=0123456789abcdef"
        )
        assertNotNull(rfc1918)
        assertEquals(listOf("172.16.0.5", "172.31.255.10", "127.0.0.1"), rfc1918!!.ips)

        assertNull(BridgeRelayClient.parseTargetUri("presentersync-bridge://handoff?v=1&ips=172.15.0.1,172.32.0.1,8.8.8.8&p=51234&n=0123456789abcdef"))
        assertNull(BridgeRelayClient.parseTargetUri("presentersync-bridge://handoff?v=1&ips=192.168.1.1.evil.com,010.0.0.1&p=51234&n=0123456789abcdef"))
        assertNull(BridgeRelayClient.parseTargetUri("presentersync-bridge://handoff?v=1&ips=192.168.1.25&p=51234&n=0123456789abcdef&name=%ZZ"))
    }

    @Test
    fun buildHandoffPayloadJson_neverClonesDeviceIdOrSessionToken_andEnforcesRbacObsPassword() {
        val cfg = RemoteConfig(
            networkMode = NetworkMode.LAN,
            hostAddress = "192.168.1.10",
            bridgePort = 4456,
            hostPort = 4455,
            sessionPairingCode = "K7M-9P2",
            internetPairingCode = "PS-999",
            sessionToken = "ANDROID-PRIVATE-TOKEN",
            obsPassword = "SuperSecretObsPassword!",
            targetMicName = "Studio Mic",
            directObsFallbackAllowed = true
        )

        val presenterAllowed = ConnectionUiState(
            connected = true,
            activeHost = "PrimaryStudio",
            remoteRole = "Presenter",
            directObsAllowed = true
        )
        val jsonOk = JSONObject(
            BridgeRelayClient.buildHandoffPayloadJson("nonce-1234567890abcdef", cfg, presenterAllowed)
        )
        assertFalse(jsonOk.has("deviceId"))
        assertFalse(jsonOk.has("sessionToken"))
        assertEquals("K7M-9P2", jsonOk.getString("sessionPairingCode"))
        assertEquals("SuperSecretObsPassword!", jsonOk.getString("obsPassword"))

        val tallyRole = presenterAllowed.copy(remoteRole = "Tally-Only")
        val jsonTally = JSONObject(
            BridgeRelayClient.buildHandoffPayloadJson("nonce-1234567890abcdef", cfg, tallyRole)
        )
        assertFalse(jsonTally.has("obsPassword"))
        assertFalse(jsonTally.has("deviceId"))
        assertFalse(jsonTally.has("sessionToken"))

        val revokedFallback = presenterAllowed.copy(directObsAllowed = false)
        val jsonRevoked = JSONObject(
            BridgeRelayClient.buildHandoffPayloadJson("nonce-1234567890abcdef", cfg, revokedFallback)
        )
        assertFalse(jsonRevoked.has("obsPassword"))
    }

    @Test
    fun sendHandoff_postsToReceiverAndHandlesSuccessOr403FirewallFallback() = runBlocking {
        val server = MockWebServer()
        server.start()
        try {
            server.enqueue(MockResponse().setResponseCode(200).setBody("""{"ok":true,"status":"paired"}"""))
            val client = BridgeRelayClient()
            val target = BridgeHandoffTarget(
                ips = listOf(server.hostName),
                port = server.port,
                nonce = "abcdef0123456789abcdef0123456789",
                remoteName = "StageLaptop"
            )
            val cfg = RemoteConfig(
                hostAddress = "192.168.1.10",
                sessionPairingCode = "K7M-9P2"
            )
            val ui = ConnectionUiState(connected = true, remoteRole = "Presenter", directObsAllowed = false)

            val resOk = client.sendHandoff(target, cfg, ui)
            assertTrue(resOk is BridgeRelayResult.Success)
            val req = server.takeRequest()
            assertEquals("/bridge-pair", req.path)
            val bodyJson = JSONObject(req.body.readUtf8())
            assertEquals("abcdef0123456789abcdef0123456789", bodyJson.getString("nonce"))
            assertFalse(bodyJson.has("deviceId"))
            assertFalse(bodyJson.has("sessionToken"))

            server.enqueue(MockResponse().setResponseCode(403).setBody("""{"ok":false,"error":"Invalid nonce"}"""))
            val res403 = client.sendHandoff(target, cfg, ui)
            assertTrue(res403 is BridgeRelayResult.Unreachable)
            val err = res403 as BridgeRelayResult.Unreachable
            assertTrue(err.reason.contains("Invalid nonce"))
        } finally {
            runCatching { server.shutdown() }
        }
    }
}
