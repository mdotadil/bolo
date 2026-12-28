package com.mdotadil.bolo

import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "bolo/device")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "sdkInt" -> result.success(Build.VERSION.SDK_INT)
                    // True when this build carries the named AI model file.
                    "hasBundledModel" -> result.success(
                        assets.list("models")?.contains(call.arguments as? String) == true
                    )
                    else -> result.notImplemented()
                }
            }
    }
}
