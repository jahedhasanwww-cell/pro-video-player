package com.example.pro_video_player_flutter

import android.app.PictureInPictureParams
import android.content.Context
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.media.AudioManager
import android.os.Build
import android.provider.Settings
import android.util.Rational
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.math.roundToInt

class MainActivity : FlutterFragmentActivity() {
    private val channelName = "pro_video_player/device"
    private var deviceChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        deviceChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        deviceChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "isPipAvailable" -> {
                    val available = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                        packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)
                    result.success(available)
                }

                "enterPip" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        val width = call.argument<Int>("width") ?: 16
                        val height = call.argument<Int>("height") ?: 9
                        val aspectRatio = if (width > 0 && height > 0) {
                            val ratio = width.toFloat() / height.toFloat()
                            when {
                                ratio < 0.45f -> Rational(9, 20)
                                ratio > 2.35f -> Rational(21, 9)
                                else -> Rational(width, height)
                            }
                        } else {
                            Rational(16, 9)
                        }
                        val params = PictureInPictureParams.Builder()
                            .setAspectRatio(aspectRatio)
                            .build()
                        val entered = enterPictureInPictureMode(params)
                        result.success(entered)
                    } else {
                        result.success(false)
                    }
                }

                "getBrightness" -> {
                    val current = window.attributes.screenBrightness
                    val value = if (current >= 0f) {
                        current.toDouble()
                    } else {
                        val sys = try {
                            Settings.System.getInt(contentResolver, Settings.System.SCREEN_BRIGHTNESS)
                        } catch (_: Exception) {
                            128
                        }
                        (sys / 255.0).coerceIn(0.05, 1.0)
                    }
                    result.success(value)
                }

                "setBrightness" -> {
                    val value = (call.argument<Double>("value") ?: 0.5).toFloat().coerceIn(0.01f, 1.0f)
                    val lp = window.attributes
                    lp.screenBrightness = value
                    window.attributes = lp
                    result.success(null)
                }

                "getVolume" -> {
                    val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
                    val maxVol = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC).coerceAtLeast(1)
                    val curVol = am.getStreamVolume(AudioManager.STREAM_MUSIC)
                    result.success(curVol.toDouble() / maxVol.toDouble())
                }

                "setVolume" -> {
                    val value = (call.argument<Double>("value") ?: 0.5).coerceIn(0.0, 1.0)
                    val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
                    val maxVol = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC).coerceAtLeast(1)
                    val target = (value * maxVol).roundToInt().coerceIn(0, maxVol)
                    am.setStreamVolume(AudioManager.STREAM_MUSIC, target, 0)
                    result.success(null)
                }

                else -> result.notImplemented()
            }
        }
    }

    override fun onPictureInPictureModeChanged(
        isInPictureInPictureMode: Boolean,
        newConfig: Configuration
    ) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        deviceChannel?.invokeMethod("onPipChanged", isInPictureInPictureMode)
    }
}
