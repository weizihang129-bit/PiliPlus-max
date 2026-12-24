package com.example.piliplus

import android.content.Intent
import android.content.res.Configuration
import android.os.Build
import android.os.Bundle
import android.view.WindowManager.LayoutParams
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    private companion object {
        const val CHANNEL = "com.example.piliplus/mini_window"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isGranted" -> result.success(AndroidHelper.miniWindowGranted())
                    "requestPermission" -> {
                        AndroidHelper.miniWindowRequestPermission()
                        result.success(null)
                    }
                    "isShowing" -> result.success(AndroidHelper.miniWindowShowing())
                    "playing" -> result.success(AndroidHelper.miniWindowPlaying())
                    "open" -> {
                        val args = call.arguments as? Map<*, *>
                        if (args == null) {
                            result.error("bad_args", "missing arguments", null)
                        } else {
                            val videoUrls =
                                (args["videoUrls"] as? List<*>)?.mapNotNull { it as? String }
                                    ?: emptyList()
                            val audioUrls =
                                (args["audioUrls"] as? List<*>)?.mapNotNull { it as? String }
                                    ?: emptyList()
                            if (videoUrls.isEmpty()) {
                                result.error("bad_args", "empty video urls", null)
                            } else {
                                AndroidHelper.miniWindowOpen(
                                    videoUrls,
                                    audioUrls,
                                    args["title"] as? String ?: "",
                                    args["bvid"] as? String ?: "",
                                    (args["cid"] as? Number)?.toLong() ?: 0L,
                                    (args["position"] as? Number)?.toLong() ?: 0L,
                                    (args["vw"] as? Number)?.toInt() ?: 16,
                                    (args["vh"] as? Number)?.toInt() ?: 9,
                                )
                                result.success(null)
                            }
                        }
                    }
                    // StandardMessageCodec 支持 List，不支持 Java 的 String[]。
                    "close" -> result.success(AndroidHelper.miniWindowClose()?.toList())
                    "togglePlay" -> {
                        AndroidHelper.miniWindowTogglePlay()
                        result.success(null)
                    }
                    "consumePending" -> {
                        result.success(AndroidHelper.consumePendingPlay()?.toList())
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        if (AndroidHelper.isFoldable) {
            AndroidHelper.ToDart.onConfigurationChanged?.run()
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            window.attributes.layoutInDisplayCutoutMode =
                LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
        }
        handleMiniIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleMiniIntent(intent)
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        AndroidHelper.ToDart.onUserLeaveHint?.run()
    }

    override fun onPictureInPictureModeChanged(isInPictureInPictureMode: Boolean, newConfig: Configuration?) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        AndroidHelper.isPipMode = isInPictureInPictureMode
    }

    /**
     * 点悬浮窗回 App 时带过来的 bvid/cid/进度，Dart 侧启动后取走
     */
    private fun handleMiniIntent(intent: Intent?) {
        val bvid = intent?.getStringExtra("mini_bvid") ?: return
        AndroidHelper.pendingBvid = bvid
        AndroidHelper.pendingCid = intent.getLongExtra("mini_cid", 0L)
        AndroidHelper.pendingPos = intent.getLongExtra("mini_pos", 0L)
        intent.removeExtra("mini_bvid")
    }
}
