package com.pratyush.embelia

import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// A FragmentActivity, because asking for Health Connect access needs one.
class MainActivity : FlutterFragmentActivity() {
    private val health = HealthReader(this)

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "embelia/health")
            .setMethodCallHandler(health)
    }
}
