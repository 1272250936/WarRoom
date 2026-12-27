package com.aarohan.warroom

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** Places a call when the person allows it. Otherwise the dial pad opens with the number in it. */
class MainActivity : FlutterActivity() {
    private val askCode = 7101
    private var waiting: Pair<String, MethodChannel.Result>? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "warroom/call").setMethodCallHandler { call, result ->
            val number = call.argument<String>("number")
            when {
                call.method != "call" -> result.notImplemented()
                number.isNullOrBlank() || waiting != null -> result.success(false)
                checkSelfPermission(Manifest.permission.CALL_PHONE) == PackageManager.PERMISSION_GRANTED -> result.success(open(Intent.ACTION_CALL, number))
                else -> {
                    waiting = Pair(number, result)
                    requestPermissions(arrayOf(Manifest.permission.CALL_PHONE), askCode)
                }
            }
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != askCode) return
        val (number, result) = waiting ?: return
        waiting = null
        val yes = grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED
        result.success(open(if (yes) Intent.ACTION_CALL else Intent.ACTION_DIAL, number))
    }

    private fun open(action: String, number: String): Boolean = try {
        startActivity(Intent(action, Uri.fromParts("tel", number, null)))
        true
    } catch (e: Exception) {
        action == Intent.ACTION_CALL && open(Intent.ACTION_DIAL, number)
    }
}
