package com.saabithjiffry.presentersync.remote.ui.overlay

import android.content.Context
import android.content.ContextWrapper
import android.content.SharedPreferences
import com.saabithjiffry.presentersync.remote.config.RemoteConfig
import com.saabithjiffry.presentersync.remote.config.RemoteConfigStore
import com.saabithjiffry.presentersync.remote.config.SecretCipher
import com.saabithjiffry.presentersync.remote.input.BubbleHoldStage
import com.saabithjiffry.presentersync.remote.input.FourStageGestureRecognizer
import com.saabithjiffry.presentersync.remote.input.GestureScheduler
import com.saabithjiffry.presentersync.remote.input.SceneGestureAction
import com.saabithjiffry.presentersync.remote.network.ConnectionManager
import com.saabithjiffry.presentersync.remote.network.ConnectionUiState
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ScenePillGestureAndDisplayTest {

    private class FakeScheduler : GestureScheduler {
        data class JobEntry(val atMs: Long, val task: () -> Unit, var cancelled: Boolean = false)
        var nowMs: Long = 1000L
        private val jobs = mutableListOf<JobEntry>()

        override fun schedule(delayMs: Long, task: () -> Unit): Any {
            val e = JobEntry(nowMs + delayMs, task)
            jobs.add(e)
            return e
        }

        override fun cancel(token: Any) {
            (token as? JobEntry)?.cancelled = true
        }

        fun advanceBy(deltaMs: Long) {
            val target = nowMs + deltaMs
            while (true) {
                val next = jobs.filter { !it.cancelled && it.atMs <= target }.minByOrNull { it.atMs } ?: break
                nowMs = next.atMs
                next.cancelled = true
                next.task.invoke()
            }
            nowMs = target
        }
    }

    private fun testCipher(): SecretCipher = object : SecretCipher {
        override fun encrypt(plaintext: String): String = plaintext
        override fun decrypt(payload: String): String = payload
    }

    @Test
    fun scenePillDisplaysActiveAndStudioPreviewAndPersistsAllFourGestures() {
        assertEquals("Offline", ScenePillMetricsCalculator.formatSceneDisplayText(ConnectionUiState(connected = false)))
        assertEquals("Keynote Deck", ScenePillMetricsCalculator.formatSceneDisplayText(ConnectionUiState(connected = true, activeScene = "Keynote Deck")))
        assertEquals("Cam 1 → Slides", ScenePillMetricsCalculator.formatSceneDisplayText(ConnectionUiState(connected = true, activeScene = "Cam 1", previewScene = "Slides", studioModeActive = true)))

        val ctx = InMemoryContext()
        val store = RemoteConfigStore(ctx, testCipher())
        assertEquals(SceneGestureAction.NONE, store.current.sceneSingleTapAction)
        assertEquals(SceneGestureAction.OPEN_SCENE_MENU, store.current.sceneDoubleTapAction)
        assertEquals(SceneGestureAction.TRANSITION_SCENE, store.current.sceneLongPressAction)
        assertEquals(SceneGestureAction.RESET_ACTIVE_SCENE, store.current.sceneVeryLongPressAction)

        store.update {
            it.copy(
                sceneSingleTapAction = SceneGestureAction.OPEN_SCENE_MENU,
                sceneDoubleTapAction = SceneGestureAction.TRANSITION_SCENE,
                sceneLongPressAction = SceneGestureAction.RESET_ACTIVE_SCENE,
                sceneVeryLongPressAction = SceneGestureAction.NONE
            )
        }
        val reloaded = RemoteConfigStore(ctx, testCipher()).current
        assertEquals(SceneGestureAction.OPEN_SCENE_MENU, reloaded.sceneSingleTapAction)
        assertEquals(SceneGestureAction.TRANSITION_SCENE, reloaded.sceneDoubleTapAction)
        assertEquals(SceneGestureAction.RESET_ACTIVE_SCENE, reloaded.sceneLongPressAction)
        assertEquals(SceneGestureAction.NONE, reloaded.sceneVeryLongPressAction)

        val resetCfg = RemoteConfigStore(ctx, testCipher()).apply { resetAppearance() }.current
        assertEquals(SceneGestureAction.OPEN_SCENE_MENU, resetCfg.sceneDoubleTapAction)
        assertEquals(SceneGestureAction.TRANSITION_SCENE, resetCfg.sceneLongPressAction)
        assertEquals(SceneGestureAction.RESET_ACTIVE_SCENE, resetCfg.sceneVeryLongPressAction)

        // Fresh install explicitly setting Double Tap -> NONE must survive restart (P1-1)
        val freshCtx = InMemoryContext()
        val freshStore = RemoteConfigStore(freshCtx, testCipher())
        freshStore.update { it.copy(sceneDoubleTapAction = SceneGestureAction.NONE) }
        assertEquals(SceneGestureAction.NONE, RemoteConfigStore(freshCtx, testCipher()).current.sceneDoubleTapAction)
    }

    @Test
    fun fourStageSceneRecognizerSupportsAllFourSlotsVisualHoldStateAndHoldTolerantSlop() {
        val sched = FakeScheduler()
        val cfg = RemoteConfig(
            sceneSingleTapAction = SceneGestureAction.TRANSITION_SCENE,
            sceneDoubleTapAction = SceneGestureAction.OPEN_SCENE_MENU,
            sceneLongPressAction = SceneGestureAction.TRANSITION_SCENE,
            sceneVeryLongPressAction = SceneGestureAction.RESET_ACTIVE_SCENE
        ).toSceneGestureConfig()

        val events = mutableListOf<Pair<String, SceneGestureAction>>()
        val rec = FourStageGestureRecognizer(
            scheduler = sched,
            clockMs = { sched.nowMs },
            initialConfig = cfg,
            onActionTriggered = { label, act -> events.add(label to act) },
            onHoldStageChanged = { _, _ -> }
        )

        // Single Tap
        rec.onDown(cfg)
        sched.advanceBy(80L)
        rec.onUp()
        sched.advanceBy(400L)
        assertEquals(listOf("Single Tap" to SceneGestureAction.TRANSITION_SCENE), events)

        // Double Tap -> OPEN_SCENE_MENU
        rec.onDown(cfg)
        sched.advanceBy(50L)
        rec.onUp()
        sched.advanceBy(120L)
        rec.onDown(cfg)
        sched.advanceBy(60L)
        rec.onUp()
        assertEquals("Double Tap" to SceneGestureAction.OPEN_SCENE_MENU, events.last())

        // Long Press Stage 1 visual ring + release action
        rec.onDown(cfg)
        sched.advanceBy(350L)
        assertEquals(BubbleHoldStage.PROGRESS_LONG, rec.currentVisualHoldState().first)
        sched.advanceBy(260L)
        assertEquals(BubbleHoldStage.REACHED_LONG, rec.currentVisualHoldState().first)
        sched.advanceBy(200L)
        assertEquals(BubbleHoldStage.PROGRESS_VERY_LONG, rec.currentVisualHoldState().first)
        rec.onUp()
        assertEquals("Long Press" to SceneGestureAction.TRANSITION_SCENE, events.last())
        assertEquals(BubbleHoldStage.IDLE, rec.currentVisualHoldState().first)

        // Very Long Press Stage 2 fires immediately at 1400ms
        rec.onDown(cfg)
        sched.advanceBy(1450L)
        assertEquals("Very Long Press" to SceneGestureAction.RESET_ACTIVE_SCENE, events.last())
        rec.onUp()

        // Hold-tolerant drag slop widens during long holds
        assertEquals(12f, resolveHoldTolerantDragSlopPx(12f, 2.0f, 1000L, 1100L), 0.01f)
        assertEquals(56f, resolveHoldTolerantDragSlopPx(12f, 2.0f, 1000L, 1300L), 0.01f)

        // When Long Press = NONE & Very Long Press = RESET, hold progress stays PROGRESS_VERY_LONG past 600ms (P2-1)
        val noLongCfg = RemoteConfig(
            sceneLongPressAction = SceneGestureAction.NONE,
            sceneVeryLongPressAction = SceneGestureAction.RESET_ACTIVE_SCENE
        ).toSceneGestureConfig()
        rec.onDown(noLongCfg)
        sched.advanceBy(700L)
        assertEquals(BubbleHoldStage.PROGRESS_VERY_LONG, rec.currentVisualHoldState().first)
        rec.onCancel()
    }

    @Test
    fun tallyOnlyBlocksSceneTransitionAndResetDispatch() {
        val ctx = InMemoryContext()
        val store = RemoteConfigStore(ctx, testCipher())
        val mgr = ConnectionManager(ctx, store)
        val field = ConnectionManager::class.java.getDeclaredField("_uiState")
        field.isAccessible = true
        @Suppress("UNCHECKED_CAST")
        val flow = field.get(mgr) as kotlinx.coroutines.flow.MutableStateFlow<ConnectionUiState>
        flow.value = ConnectionUiState(connected = true, remoteRole = "Tally-Only", activeScene = "Stage")

        assertFalse(mgr.sendTransitionScene("scene_hud"))
        assertFalse(mgr.sendResetActiveScene("scene_hud"))
    }

    private class InMemoryContext : ContextWrapper(null) {
        private val map = linkedMapOf<String, Any?>()
        private val prefs = object : SharedPreferences {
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
        override fun getApplicationContext(): Context = this
        override fun getSharedPreferences(name: String?, mode: Int): SharedPreferences = prefs
        override fun getSystemService(name: String): Any? = null
    }
}
