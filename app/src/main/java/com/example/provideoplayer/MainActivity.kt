package com.example.provideoplayer

import android.Manifest
import android.app.PictureInPictureParams
import android.content.pm.ActivityInfo
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.os.Build
import android.os.Bundle
import android.util.Rational
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.activity.viewModels
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.core.content.ContextCompat
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import androidx.lifecycle.lifecycleScope
import com.example.provideoplayer.ui.AnimatedSplashScreen
import com.example.provideoplayer.ui.PlayerViewModel
import com.example.provideoplayer.ui.VideoPlayerScreen
import kotlinx.coroutines.launch

class MainActivity : ComponentActivity() {

    private val viewModel: PlayerViewModel by viewModels()
    private val isInPipModeState = mutableStateOf(false)
    private val isFullscreenState = mutableStateOf(false)
    private val showSplashState = mutableStateOf(true)

    private val notificationPermissionLauncher =
        registerForActivityResult(ActivityResultContracts.RequestPermission()) { /* granted or denied */ }

    private val pickLocalVideoLauncher =
        registerForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
            uri?.let { viewModel.playLocalUri(it) }
        }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        // Android 13+ মিডিয়া কন্ট্রোল নোটিফিকেশন পারমিশন
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            if (ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS)
                != PackageManager.PERMISSION_GRANTED
            ) {
                notificationPermissionLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
            }
        }

        // ভিডিওর সাইজ বা প্লেয়িং স্টেট বদলালে Android 12+ অটো-PiP প্যারামিটার আপডেট করুন
        lifecycleScope.launch {
            viewModel.uiState.collect { state ->
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    updatePipParams(
                        width = state.videoSize.width,
                        height = state.videoSize.height,
                        autoEnter = state.isPlaying && !showSplashState.value
                    )
                }
            }
        }

        setContent {
            MaterialTheme(colorScheme = darkColorScheme()) {
                Box(modifier = Modifier.fillMaxSize()) {
                    VideoPlayerScreen(
                        viewModel = viewModel,
                        isInPipMode = isInPipModeState.value,
                        isFullscreen = isFullscreenState.value,
                        onToggleFullscreen = { toggleFullscreen() },
                        onEnterPipClick = { triggerPipMode() },
                        onPickLocalVideoClick = {
                            pickLocalVideoLauncher.launch(arrayOf("video/*"))
                        }
                    )

                    if (showSplashState.value && !isInPipModeState.value) {
                        AnimatedSplashScreen(
                            onSplashFinished = {
                                showSplashState.value = false
                                viewModel.onSplashFinished()
                            }
                        )
                    }
                }
            }
        }
    }

    private fun toggleFullscreen() {
        val nextFullscreen = !isFullscreenState.value
        isFullscreenState.value = nextFullscreen
        requestedOrientation = if (nextFullscreen) {
            ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
        } else {
            ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED
        }
        applySystemBarsVisibility(hide = nextFullscreen)
    }

    private fun applySystemBarsVisibility(hide: Boolean) {
        val controller = WindowCompat.getInsetsController(window, window.decorView)
        if (hide) {
            controller.systemBarsBehavior =
                WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
            controller.hide(WindowInsetsCompat.Type.systemBars())
        } else {
            controller.show(WindowInsetsCompat.Type.systemBars())
        }
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        if (!isInPipModeState.value) {
            val landscape = newConfig.orientation == Configuration.ORIENTATION_LANDSCAPE
            isFullscreenState.value = landscape
            applySystemBarsVisibility(hide = landscape)
        }
    }

    private fun buildPipParams(width: Int, height: Int, autoEnter: Boolean): PictureInPictureParams? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return null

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

        val builder = PictureInPictureParams.Builder()
            .setAspectRatio(aspectRatio)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            builder.setAutoEnterEnabled(autoEnter)
            builder.setSeamlessResizeEnabled(true)
        }

        return builder.build()
    }

    private fun updatePipParams(width: Int, height: Int, autoEnter: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            buildPipParams(width, height, autoEnter)?.let { params ->
                setPictureInPictureParams(params)
            }
        }
    }

    private fun triggerPipMode() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val size = viewModel.uiState.value.videoSize
            buildPipParams(size.width, size.height, autoEnter = true)?.let { params ->
                enterPictureInPictureMode(params)
            }
        }
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (Build.VERSION.SDK_INT in Build.VERSION_CODES.O..Build.VERSION_CODES.R &&
            viewModel.uiState.value.isPlaying &&
            !showSplashState.value
        ) {
            triggerPipMode()
        }
    }

    override fun onPictureInPictureModeChanged(
        isInPictureInPictureMode: Boolean,
        newConfig: Configuration
    ) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        isInPipModeState.value = isInPictureInPictureMode
    }
}
