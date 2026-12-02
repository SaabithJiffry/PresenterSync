package com.saabithjiffry.presentersync.remote

import android.content.Context
import android.content.ContextWrapper
import android.content.SharedPreferences
import com.saabithjiffry.presentersync.remote.config.RemoteConfig
import com.saabithjiffry.presentersync.remote.config.RemoteConfigStore
import com.saabithjiffry.presentersync.remote.config.SecretCipher
import com.saabithjiffry.presentersync.remote.input.BubbleGestureAction
import com.saabithjiffry.presentersync.remote.input.FourStageGestureRecognizer
import com.saabithjiffry.presentersync.remote.input.GestureScheduler
import com.saabithjiffry.presentersync.remote.input.RecordGestureAction
import com.saabithjiffry.presentersync.remote.input.SceneGestureAction
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class GestureMappingTest {

    private class FakeScheduler : GestureScheduler {
        data class Scheduled(val runAtMs: Long, val task: () -> Unit, var cancelled: Boolean = false)
        var nowMs: Long = 1000L
        val jobs = mutableListOf<Scheduled>()
        override fun schedule(delayMs: Long, task: () -> Unit): Any {
            val s = Scheduled(nowMs + delayMs, task)
            jobs.add(s)
            return s
        }
        override fun cancel(token: Any) {
            (token as? Scheduled)?.cancelled = true
        }
        fun advanceTo(targetMs: Long) {
            nowMs = targetMs
            while (true) {
                val ready = jobs.firstOrNull { !it.cancelled && it.runAtMs <= nowMs } ?: break
                ready.cancelled = true
                ready.task.invoke()
            }
        }
    }

    private fun testCipher(): SecretCipher = object : SecretCipher {
        override fun encrypt(plaintext: String): String = plaintext
        override fun decrypt(payload: String): String = payload
    }

    @Test
    fun legacyUpgradeMigratesToSafeDefaultsAndRespectsSubsequentEdits() {
        val ctx = InMemoryAppContext()
        val prefs = ctx.getSharedPreferences("presentersync_remote_prefs", Context.MODE_PRIVATE)
        prefs.edit().clear()
            .putBoolean("showSceneIndicator", true)
            .putInt("hostPort", 4455)
            .commit()

        val store = RemoteConfigStore(ctx, testCipher())
        val migrated = store.current
        assertEquals(RemoteConfig.CURRENT_GESTURE_CONFIG_VERSION, migrated.gestureConfigVersion)
        assertFalse(migrated.showSceneIndicator)
        assertEquals(150, migrated.sceneResetDelayMs)
        assertEquals(BubbleGestureAction.NONE, migrated.singleTapAction)
        assertEquals(BubbleGestureAction.OPEN_QUICK_MENU, migrated.doubleTapAction)
        assertEquals(BubbleGestureAction.TOGGLE_MUTE, migrated.longPressAction)
        assertEquals(BubbleGestureAction.NONE, migrated.veryLongPressAction)
        assertEquals(SceneGestureAction.NONE, migrated.sceneSingleTapAction)
        assertEquals(SceneGestureAction.OPEN_SCENE_MENU, migrated.sceneDoubleTapAction)
        assertEquals(SceneGestureAction.TRANSITION_SCENE, migrated.sceneLongPressAction)
        assertEquals(SceneGestureAction.RESET_ACTIVE_SCENE, migrated.sceneVeryLongPressAction)
        assertEquals(RecordGestureAction.NONE, migrated.recSingleTapAction)
        assertEquals(RecordGestureAction.NONE, migrated.recDoubleTapAction)
        assertEquals(RecordGestureAction.PAUSE_RESUME_REC, migrated.recLongPressAction)
        assertEquals(RecordGestureAction.STOP_REC, migrated.recVeryLongPressAction)

        store.update {
            it.copy(
                showSceneIndicator = true,
                sceneResetDelayMs = 200,
                sceneSingleTapAction = SceneGestureAction.TRANSITION_SCENE
            )
        }
        val reloaded = RemoteConfigStore(ctx, testCipher()).current
        assertTrue(reloaded.showSceneIndicator)
        assertEquals(200, reloaded.sceneResetDelayMs)
        assertEquals(SceneGestureAction.TRANSITION_SCENE, reloaded.sceneSingleTapAction)
    }

    @Test
    fun sceneFourStageRecognizerHandlesTwoStageHoldAndDragCancel() {
        val sched = FakeScheduler()
        val triggered = mutableListOf<SceneGestureAction>()
        val cfg = RemoteConfig().toSceneGestureConfig()
        val rec = FourStageGestureRecognizer(
            scheduler = sched,
            clockMs = { sched.nowMs },
            initialConfig = cfg,
            onActionTriggered = { _, a -> triggered.add(a) },
            onHoldStageChanged = { _, _ -> }
        )

        rec.onDown(cfg)
        sched.advanceTo(1750L)
        rec.onUp()
        assertEquals(listOf(SceneGestureAction.TRANSITION_SCENE), triggered)

        rec.onDown(cfg)
        sched.advanceTo(3150L)
        rec.onUp()
        assertEquals(
            listOf(SceneGestureAction.TRANSITION_SCENE, SceneGestureAction.RESET_ACTIVE_SCENE),
            triggered
        )

        rec.onDown(cfg)
        sched.advanceTo(3500L)
        rec.onDragCancelledGesture()
        sched.advanceTo(5000L)
        rec.onUp()
        assertEquals(2, triggered.size)
    }

    private class InMemoryAppContext : ContextWrapper(null) {
        private val prefsByName = LinkedHashMap<String, MemSharedPreferences>()
        override fun getApplicationContext(): Context = this
        override fun getSharedPreferences(name: String?, mode: Int): SharedPreferences {
            val key = name ?: "default"
            return prefsByName.getOrPut(key) { MemSharedPreferences() }
        }
    }

    private class MemSharedPreferences : SharedPreferences {
        private val store = LinkedHashMap<String, Any?>()
        override fun getAll(): MutableMap<String, *> = LinkedHashMap(store)
        override fun getString(key: String?, defValue: String?): String? = store[key] as? String ?: defValue
        @Suppress("UNCHECKED_CAST")
        override fun getStringSet(key: String?, defValues: MutableSet<String>?): MutableSet<String>? =
            (store[key] as? MutableSet<String>) ?: defValues
        override fun getInt(key: String?, defValue: Int): Int = store[key] as? Int ?: defValue
        override fun getLong(key: String?, defValue: Long): Long = store[key] as? Long ?: defValue
        override fun getFloat(key: String?, defValue: Float): Float = store[key] as? Float ?: defValue
        override fun getBoolean(key: String?, defValue: Boolean): Boolean = store[key] as? Boolean ?: defValue
        override fun contains(key: String?): Boolean = store.containsKey(key)
        override fun edit(): SharedPreferences.Editor = object : SharedPreferences.Editor {
            private val pending = LinkedHashMap<String, Any?>()
            private var clearFirst = false
            override fun putString(key: String?, value: String?) = apply { if (key != null) pending[key] = value }
            override fun putStringSet(key: String?, values: MutableSet<String>?) = apply {
                if (key != null) pending[key] = values?.toMutableSet()
            }
            override fun putInt(key: String?, value: Int) = apply { if (key != null) pending[key] = value }
            override fun putLong(key: String?, value: Long) = apply { if (key != null) pending[key] = value }
            override fun putFloat(key: String?, value: Float) = apply { if (key != null) pending[key] = value }
            override fun putBoolean(key: String?, value: Boolean) = apply { if (key != null) pending[key] = value }
            override fun remove(key: String?) = apply { if (key != null) pending[key] = null }
            override fun clear() = apply { clearFirst = true }
            override fun commit(): Boolean {
                apply()
                return true
            }
            override fun apply() {
                if (clearFirst) store.clear()
                for ((k, v) in pending) {
                    if (v == null) store.remove(k) else store[k] = v
                }
            }
        }
        override fun registerOnSharedPreferenceChangeListener(listener: SharedPreferences.OnSharedPreferenceChangeListener?) {}
        override fun unregisterOnSharedPreferenceChangeListener(listener: SharedPreferences.OnSharedPreferenceChangeListener?) {}
    }
}
