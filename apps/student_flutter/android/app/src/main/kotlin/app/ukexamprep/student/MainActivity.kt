package app.ukexamprep.student

import android.os.Build
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Exposes two exam-integrity helpers to Dart over `uksssc/secure_screen`:
 *  - setSecure(secure): toggles FLAG_SECURE (blocks ordinary screenshots and
 *    non-secure screen capture; NOT a guarantee against cameras, rooted or
 *    modified devices, or every capture path).
 *  - isInMultiWindow(): reports split-screen / freeform mode where the
 *    platform exposes it (API 24+).
 */
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "uksssc/secure_screen").setMethodCallHandler { call, result ->
            when (call.method) {
                "setSecure" -> {
                    val secure = call.argument<Boolean>("secure") ?: false
                    runOnUiThread {
                        if (secure) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        }
                        result.success(null)
                    }
                }
                "isInMultiWindow" -> {
                    result.success(Build.VERSION.SDK_INT >= Build.VERSION_CODES.N && isInMultiWindowMode)
                }
                else -> result.notImplemented()
            }
        }
    }
}
