package com.example.provideoplayer.ui

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.media.AudioManager
import android.provider.Settings
import android.view.GestureDetector
import android.view.MotionEvent
import android.view.ViewConfiguration
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.Toast
import androidx.annotation.OptIn
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.media3.common.util.UnstableApi
import androidx.media3.ui.PlayerView
import com.example.provideoplayer.BuildConfig
import com.example.provideoplayer.R
import com.example.provideoplayer.data.SampleVideos
import kotlinx.coroutines.delay
import kotlin.math.abs
import kotlin.math.roundToInt

private enum class GestureHudType {
    NONE, BRIGHTNESS, VOLUME
}

private tailrec fun Context.findActivity(): Activity? = when (this) {
    is Activity -> this
    is ContextWrapper -> baseContext.findActivity()
    else -> null
}

@SuppressLint("ClickableViewAccessibility")
@OptIn(UnstableApi::class)
@Composable
fun VideoPlayerScreen(
    viewModel: PlayerViewModel,
    isInPipMode: Boolean,
    isFullscreen: Boolean,
    onToggleFullscreen: () -> Unit,
    onEnterPipClick: () -> Unit,
    onPickLocalVideoClick: () -> Unit
) {
    val context = LocalContext.current
    val activity = remember(context) { context.findActivity() }
    val audioManager = remember(context) {
        context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    }

    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val updateState by viewModel.updateState.collectAsStateWithLifecycle()
    val controller by viewModel.controller.collectAsStateWithLifecycle()

    var showQualityMenu by remember { mutableStateOf(false) }
    var showSpeedMenu by remember { mutableStateOf(false) }
    var showCustomUrlDialog by remember { mutableStateOf(false) }
    val speeds = listOf(0.5f, 0.75f, 1.0f, 1.25f, 1.5f, 2.0f)

    // স্ক্রিন লক স্টেট
    var isScreenLocked by remember { mutableStateOf(false) }
    var showUnlockButton by remember { mutableStateOf(false) }

    // ব্রাইটনেস / ভলিউম HUD স্টেট
    var hudType by remember { mutableStateOf(GestureHudType.NONE) }
    var hudProgress by remember { mutableFloatStateOf(0f) }
    var hudPercent by remember { mutableIntStateOf(0) }
    var isActivelyDragging by remember { mutableStateOf(false) }
    var hudHideTrigger by remember { mutableIntStateOf(0) }

    // ডাবল-ট্যাপ ±১০ সেকেন্ড ফিডব্যাক স্টেট
    var showSeekFeedback by remember { mutableStateOf(false) }
    var isSeekForward by remember { mutableStateOf(true) }
    var accumulatedSeekSeconds by remember { mutableIntStateOf(0) }
    var seekFeedbackTrigger by remember { mutableIntStateOf(0) }

    // AndroidView factory-র ভেতর সর্বশেষ স্টেট পাওয়ার জন্য
    val currentControllerState = rememberUpdatedState(controller)
    val currentIsPipState = rememberUpdatedState(isInPipMode)
    val currentIsLockedState = rememberUpdatedState(isScreenLocked)

    // আপডেট স্ট্যাটাস মেসেজ Toast হিসেবে দেখান
    LaunchedEffect(updateState.statusMessage) {
        updateState.statusMessage?.let { msg ->
            Toast.makeText(context, msg, Toast.LENGTH_LONG).show()
            viewModel.clearUpdateStatusMessage()
        }
    }

    // PiP মোডে গেলে লক ও সব ওভারলে বন্ধ করুন
    LaunchedEffect(isInPipMode) {
        if (isInPipMode) {
            isScreenLocked = false
            showUnlockButton = false
            hudType = GestureHudType.NONE
            showSeekFeedback = false
        }
    }

    // সোয়াইপ ছাড়ার ৬০০ms পর ব্রাইটনেস/ভলিউম HUD হাইড করুন
    LaunchedEffect(hudHideTrigger, isActivelyDragging) {
        if (!isActivelyDragging && hudType != GestureHudType.NONE) {
            delay(600)
            hudType = GestureHudType.NONE
        }
    }

    // ডাবল-ট্যাপ ফিডব্যাক ৮৫০ms পর হাইড করুন
    LaunchedEffect(seekFeedbackTrigger) {
        if (seekFeedbackTrigger > 0) {
            showSeekFeedback = true
            delay(850)
            showSeekFeedback = false
            accumulatedSeekSeconds = 0
        }
    }

    // লক অবস্থায় আনলক বাটন ৩ সেকেন্ড পর অটো হাইড করুন
    LaunchedEffect(showUnlockButton, isScreenLocked) {
        if (isScreenLocked && showUnlockButton) {
            delay(3000)
            showUnlockButton = false
        }
    }

    val isExpandedPlayer = isInPipMode || isFullscreen

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(Color(0xFF1B1F22))
            .then(
                if (!isExpandedPlayer) Modifier.statusBarsPadding().navigationBarsPadding()
                else Modifier
            )
    ) {
        // ভিডিও প্লেয়ার ও জেসচার ওভারলে কন্টেইনার
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .then(
                    if (isExpandedPlayer) Modifier.fillMaxSize()
                    else Modifier.aspectRatio(16f / 9f)
                )
                .background(Color.Black)
        ) {
            AndroidView(
                modifier = Modifier.fillMaxSize(),
                factory = { ctx ->
                    val touchSlop = ViewConfiguration.get(ctx).scaledTouchSlop

                    PlayerView(ctx).apply {
                        layoutParams = FrameLayout.LayoutParams(
                            ViewGroup.LayoutParams.MATCH_PARENT,
                            ViewGroup.LayoutParams.MATCH_PARENT
                        )
                        keepScreenOn = true
                        useController = !isInPipMode && !isScreenLocked

                        val playerView = this

                        val gestureDetector = GestureDetector(
                            ctx,
                            object : GestureDetector.SimpleOnGestureListener() {
                                override fun onSingleTapConfirmed(e: MotionEvent): Boolean {
                                    if (currentIsPipState.value || currentIsLockedState.value) {
                                        return false
                                    }
                                    if (playerView.isControllerFullyVisible) {
                                        playerView.hideController()
                                    } else {
                                        playerView.showController()
                                    }
                                    return true
                                }

                                override fun onDoubleTap(e: MotionEvent): Boolean {
                                    if (currentIsPipState.value || currentIsLockedState.value) {
                                        return false
                                    }
                                    val player = currentControllerState.value ?: return true
                                    val forward = e.x >= playerView.width / 2f
                                    val currentPos = player.currentPosition
                                    val duration = player.duration

                                    val targetPos = if (forward) {
                                        val next = currentPos + 10_000L
                                        if (duration > 0L) next.coerceAtMost(duration) else next
                                    } else {
                                        (currentPos - 10_000L).coerceAtLeast(0L)
                                    }
                                    player.seekTo(targetPos)

                                    accumulatedSeekSeconds =
                                        if (showSeekFeedback && isSeekForward == forward) {
                                            accumulatedSeekSeconds + 10
                                        } else {
                                            10
                                        }
                                    isSeekForward = forward
                                    seekFeedbackTrigger++
                                    return true
                                }
                            }
                        )

                        var startX = 0f
                        var startY = 0f
                        var dragging = false
                        var activeDragMode = GestureHudType.NONE
                        var startBrightness = 0.5f
                        var startVolumeFloat = 0f

                        setOnTouchListener { view, event ->
                            if (currentIsPipState.value || currentIsLockedState.value) {
                                return@setOnTouchListener false
                            }

                            when (event.actionMasked) {
                                MotionEvent.ACTION_DOWN -> {
                                    startX = event.x
                                    startY = event.y
                                    dragging = false
                                    activeDragMode = GestureHudType.NONE
                                    gestureDetector.onTouchEvent(event)
                                    true
                                }

                                MotionEvent.ACTION_MOVE -> {
                                    val dx = event.x - startX
                                    val dy = startY - event.y

                                    if (!dragging && abs(dy) > touchSlop && abs(dy) > abs(dx) * 1.2f) {
                                        dragging = true
                                        isActivelyDragging = true

                                        val cancelEvent = MotionEvent.obtain(event).apply {
                                            action = MotionEvent.ACTION_CANCEL
                                        }
                                        gestureDetector.onTouchEvent(cancelEvent)
                                        cancelEvent.recycle()

                                        if (startX < view.width / 2f) {
                                            activeDragMode = GestureHudType.BRIGHTNESS
                                            val windowBrightness = activity?.window?.attributes?.screenBrightness ?: -1f
                                            startBrightness = if (windowBrightness >= 0f) {
                                                windowBrightness
                                            } else {
                                                val sysBrightness = try {
                                                    Settings.System.getInt(
                                                        ctx.contentResolver,
                                                        Settings.System.SCREEN_BRIGHTNESS
                                                    )
                                                } catch (_: Exception) {
                                                    128
                                                }
                                                (sysBrightness / 255f).coerceIn(0.05f, 1.0f)
                                            }
                                        } else {
                                            activeDragMode = GestureHudType.VOLUME
                                            startVolumeFloat = audioManager
                                                .getStreamVolume(AudioManager.STREAM_MUSIC)
                                                .toFloat()
                                        }
                                    }

                                    if (dragging) {
                                        val dragRange = (view.height * 0.75f).coerceAtLeast(1f)

                                        when (activeDragMode) {
                                            GestureHudType.BRIGHTNESS -> {
                                                val newBrightness = (startBrightness + (dy / dragRange))
                                                    .coerceIn(0.01f, 1.0f)
                                                activity?.window?.let { window ->
                                                    val lp = window.attributes
                                                    lp.screenBrightness = newBrightness
                                                    window.attributes = lp
                                                }
                                                hudType = GestureHudType.BRIGHTNESS
                                                hudProgress = newBrightness
                                                hudPercent = (newBrightness * 100).roundToInt()
                                            }

                                            GestureHudType.VOLUME -> {
                                                val maxVol = audioManager
                                                    .getStreamMaxVolume(AudioManager.STREAM_MUSIC)
                                                    .coerceAtLeast(1)
                                                val newVolFloat = (startVolumeFloat + (dy / dragRange) * maxVol)
                                                    .coerceIn(0f, maxVol.toFloat())
                                                val newVolInt = newVolFloat.roundToInt()
                                                if (newVolInt != audioManager.getStreamVolume(AudioManager.STREAM_MUSIC)) {
                                                    audioManager.setStreamVolume(
                                                        AudioManager.STREAM_MUSIC,
                                                        newVolInt,
                                                        0
                                                    )
                                                }
                                                val ratio = newVolFloat / maxVol.toFloat()
                                                hudType = GestureHudType.VOLUME
                                                hudProgress = ratio
                                                hudPercent = (ratio * 100).roundToInt()
                                            }

                                            GestureHudType.NONE -> Unit
                                        }
                                        true
                                    } else {
                                        gestureDetector.onTouchEvent(event)
                                        true
                                    }
                                }

                                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                                    if (dragging) {
                                        dragging = false
                                        isActivelyDragging = false
                                        activeDragMode = GestureHudType.NONE
                                        hudHideTrigger++
                                    } else {
                                        gestureDetector.onTouchEvent(event)
                                    }
                                    true
                                }

                                else -> false
                            }
                        }
                    }
                },
                update = { playerView ->
                    playerView.player = controller
                    val shouldShowController = !isInPipMode && !isScreenLocked
                    playerView.useController = shouldShowController
                    if (!shouldShowController) {
                        playerView.hideController()
                    }
                }
            )

            // ফুল-স্ক্রিন মোডে উপরের কোনায় লক ও এক্সিট ফুল-স্ক্রিন বাটন
            if (isFullscreen && !isInPipMode && !isScreenLocked) {
                Row(
                    modifier = Modifier
                        .align(Alignment.TopEnd)
                        .padding(12.dp),
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    FilledTonalIconButton(
                        onClick = {
                            isScreenLocked = true
                            showUnlockButton = true
                        },
                        colors = IconButtonDefaults.filledTonalIconButtonColors(
                            containerColor = Color.Black.copy(alpha = 0.55f),
                            contentColor = Color.White
                        )
                    ) {
                        Icon(Icons.Default.Lock, contentDescription = "Lock Screen")
                    }
                    FilledTonalIconButton(
                        onClick = onToggleFullscreen,
                        colors = IconButtonDefaults.filledTonalIconButtonColors(
                            containerColor = Color.Black.copy(alpha = 0.55f),
                            contentColor = Color.White
                        )
                    ) {
                        Icon(Icons.Default.FullscreenExit, contentDescription = "Exit Fullscreen")
                    }
                }
            }

            // ডাবল-ট্যাপ ±১০ সেকেন্ড ফিডব্যাক ওভারলে
            if (!isInPipMode && !isScreenLocked) {
                androidx.compose.animation.AnimatedVisibility(
                    visible = showSeekFeedback,
                    enter = fadeIn(),
                    exit = fadeOut(),
                    modifier = Modifier
                        .align(if (isSeekForward) Alignment.CenterEnd else Alignment.CenterStart)
                        .padding(horizontal = 28.dp)
                ) {
                    Column(
                        modifier = Modifier
                            .clip(RoundedCornerShape(16.dp))
                            .background(Color.Black.copy(alpha = 0.65f))
                            .padding(horizontal = 16.dp, vertical = 12.dp),
                        horizontalAlignment = Alignment.CenterHorizontally
                    ) {
                        Icon(
                            imageVector = if (isSeekForward) Icons.Default.FastForward
                            else Icons.Default.FastRewind,
                            contentDescription = null,
                            tint = Color(0xFF00F0FF),
                            modifier = Modifier.size(30.dp)
                        )
                        Spacer(modifier = Modifier.height(4.dp))
                        Text(
                            text = if (isSeekForward) "+${accumulatedSeekSeconds}s"
                            else "-${accumulatedSeekSeconds}s",
                            color = Color.White,
                            fontWeight = FontWeight.Bold,
                            style = MaterialTheme.typography.labelLarge
                        )
                    }
                }

                // ব্রাইটনেস / ভলিউম HUD ওভারলে
                androidx.compose.animation.AnimatedVisibility(
                    visible = hudType != GestureHudType.NONE,
                    enter = fadeIn(),
                    exit = fadeOut(),
                    modifier = Modifier.align(Alignment.Center)
                ) {
                    GestureIndicatorOverlay(
                        type = hudType,
                        progress = hudProgress,
                        percent = hudPercent
                    )
                }
            }

            // স্ক্রিন লক ওভারলে
            if (isScreenLocked && !isInPipMode) {
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .clickable(
                            interactionSource = remember { MutableInteractionSource() },
                            indication = null
                        ) {
                            showUnlockButton = !showUnlockButton
                        }
                ) {
                    androidx.compose.animation.AnimatedVisibility(
                        visible = showUnlockButton,
                        enter = fadeIn(),
                        exit = fadeOut(),
                        modifier = Modifier
                            .align(Alignment.TopStart)
                            .padding(14.dp)
                    ) {
                        FilledTonalButton(
                            onClick = {
                                isScreenLocked = false
                                showUnlockButton = false
                            },
                            colors = ButtonDefaults.filledTonalButtonColors(
                                containerColor = Color.Black.copy(alpha = 0.75f),
                                contentColor = Color.White
                            )
                        ) {
                            Icon(
                                imageVector = Icons.Default.LockOpen,
                                contentDescription = "Unlock Screen",
                                modifier = Modifier.size(18.dp)
                            )
                            Spacer(modifier = Modifier.width(6.dp))
                            Text("লক খুলুন")
                        }
                    }
                }
            }
        }

        // পোর্ট্রেট (নরমাল) মোডে কন্ট্রোল ও স্ট্রিম লিস্ট দেখান
        if (!isExpandedPlayer) {
            Column(modifier = Modifier.padding(16.dp)) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Image(
                        painter = painterResource(id = R.drawable.logo_neon_ribbon),
                        contentDescription = null,
                        contentScale = ContentScale.Crop,
                        modifier = Modifier
                            .size(30.dp)
                            .clip(RoundedCornerShape(8.dp))
                    )
                    Spacer(modifier = Modifier.width(10.dp))
                    Text(
                        text = uiState.currentVideo.title,
                        style = MaterialTheme.typography.titleMedium,
                        color = Color.White,
                        modifier = Modifier.weight(1f)
                    )
                    Text(
                        text = "v${BuildConfig.VERSION_NAME}",
                        style = MaterialTheme.typography.labelSmall,
                        color = Color(0xFF00F0FF)
                    )
                }

                Spacer(modifier = Modifier.height(12.dp))

                // কুইক কন্ট্রোল বার
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .horizontalScroll(rememberScrollState()),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    // ফুল-স্ক্রিন ল্যান্ডস্কেপ বাটন
                    IconButton(
                        onClick = onToggleFullscreen,
                        enabled = !isScreenLocked
                    ) {
                        Icon(
                            imageVector = Icons.Default.Fullscreen,
                            contentDescription = "Fullscreen",
                            tint = if (isScreenLocked) Color.Gray else Color.White
                        )
                    }

                    // স্ক্রিন লক / আনলক বাটন
                    AssistChip(
                        onClick = {
                            isScreenLocked = !isScreenLocked
                            showUnlockButton = isScreenLocked
                        },
                        label = { Text(if (isScreenLocked) "লকড" else "লক") },
                        leadingIcon = {
                            Icon(
                                imageVector = if (isScreenLocked) Icons.Default.Lock
                                else Icons.Default.LockOpen,
                                contentDescription = "Screen Lock"
                            )
                        }
                    )

                    // কোয়ালিটি সিলেক্টর
                    Box {
                        AssistChip(
                            onClick = { showQualityMenu = true },
                            enabled = !isScreenLocked,
                            label = { Text(uiState.selectedQualityLabel) },
                            leadingIcon = { Icon(Icons.Default.HighQuality, null) }
                        )
                        DropdownMenu(
                            expanded = showQualityMenu,
                            onDismissRequest = { showQualityMenu = false }
                        ) {
                            uiState.availableQualities.forEach { option ->
                                DropdownMenuItem(
                                    text = { Text(option.label) },
                                    onClick = {
                                        viewModel.selectQuality(option)
                                        showQualityMenu = false
                                    }
                                )
                            }
                        }
                    }

                    // প্লেব্যাক স্পিড
                    Box {
                        AssistChip(
                            onClick = { showSpeedMenu = true },
                            enabled = !isScreenLocked,
                            label = { Text("${uiState.playbackSpeed}x") },
                            leadingIcon = { Icon(Icons.Default.Speed, null) }
                        )
                        DropdownMenu(
                            expanded = showSpeedMenu,
                            onDismissRequest = { showSpeedMenu = false }
                        ) {
                            speeds.forEach { speed ->
                                DropdownMenuItem(
                                    text = { Text("${speed}x") },
                                    onClick = {
                                        viewModel.setPlaybackSpeed(speed)
                                        showSpeedMenu = false
                                    }
                                )
                            }
                        }
                    }

                    // সাবটাইটেল টগল
                    IconButton(
                        onClick = { viewModel.toggleSubtitles() },
                        enabled = !isScreenLocked
                    ) {
                        Icon(
                            imageVector = if (uiState.subtitlesEnabled) Icons.Default.Subtitles
                            else Icons.Default.SubtitlesOff,
                            contentDescription = "Subtitle Toggle",
                            tint = if (isScreenLocked) Color.Gray else Color.White
                        )
                    }

                    // PiP বাটন
                    IconButton(
                        onClick = onEnterPipClick,
                        enabled = !isScreenLocked
                    ) {
                        Icon(
                            imageVector = Icons.Default.PictureInPictureAlt,
                            contentDescription = "Enter PiP",
                            tint = if (isScreenLocked) Color.Gray else Color.White
                        )
                    }

                    // ফোনের লোকাল ভিডিও পিকার
                    IconButton(
                        onClick = onPickLocalVideoClick,
                        enabled = !isScreenLocked
                    ) {
                        Icon(
                            imageVector = Icons.Default.FolderOpen,
                            contentDescription = "Pick Local Video",
                            tint = if (isScreenLocked) Color.Gray else Color.White
                        )
                    }

                    // কাস্টম URL ডায়ালগ
                    IconButton(
                        onClick = { showCustomUrlDialog = true },
                        enabled = !isScreenLocked
                    ) {
                        Icon(
                            imageVector = Icons.Default.AddLink,
                            contentDescription = "Play Custom URL",
                            tint = if (isScreenLocked) Color.Gray else Color.White
                        )
                    }

                    // GitHub আপডেট চেক বাটন
                    IconButton(
                        onClick = { viewModel.checkForAppUpdate(silent = false) },
                        enabled = !isScreenLocked && !updateState.isChecking
                    ) {
                        if (updateState.isChecking) {
                            CircularProgressIndicator(
                                modifier = Modifier.size(20.dp),
                                strokeWidth = 2.dp,
                                color = Color(0xFF00F0FF)
                            )
                        } else {
                            Icon(
                                imageVector = Icons.Default.SystemUpdate,
                                contentDescription = "Check GitHub Update",
                                tint = if (isScreenLocked) Color.Gray else Color(0xFF00F0FF)
                            )
                        }
                    }
                }

                Spacer(modifier = Modifier.height(16.dp))
                Text(
                    text = "টেস্ট স্ট্রিম নির্বাচন করুন",
                    style = MaterialTheme.typography.labelLarge,
                    color = Color.LightGray
                )
                Spacer(modifier = Modifier.height(8.dp))

                LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    items(SampleVideos.list) { video ->
                        val isSelected = video.id == uiState.currentVideo.id
                        Card(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable(enabled = !isScreenLocked) { viewModel.playVideo(video) },
                            colors = CardDefaults.cardColors(
                                containerColor = if (isSelected) Color(0xFF28203E) else Color(0xFF24292E)
                            )
                        ) {
                            Row(
                                modifier = Modifier.padding(14.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Icon(
                                    imageVector = Icons.Default.PlayCircle,
                                    contentDescription = null,
                                    tint = if (isSelected) Color(0xFF00F0FF) else Color.Gray
                                )
                                Spacer(modifier = Modifier.width(12.dp))
                                Text(
                                    text = video.title,
                                    color = Color.White,
                                    style = MaterialTheme.typography.bodyMedium
                                )
                            }
                        }
                    }
                }
            }
        }
    }

    if (showCustomUrlDialog) {
        CustomStreamDialog(
            onDismiss = { showCustomUrlDialog = false },
            onPlay = { url, sub, drm ->
                viewModel.playCustomUrl(url, sub, drm)
                showCustomUrlDialog = false
            }
        )
    }

    // GitHub-এ নতুন ভার্সন পাওয়া গেলে আপডেট ডায়ালগ দেখান
    updateState.availableRelease?.let { release ->
        AlertDialog(
            onDismissRequest = { viewModel.dismissUpdateDialog() },
            title = { Text("নতুন আপডেট পাওয়া গেছে (${release.releaseName})") },
            text = {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    Text(
                        text = "বর্তমান ভার্সন: v${BuildConfig.VERSION_NAME} → নতুন ভার্সন: v${release.latestVersion}",
                        style = MaterialTheme.typography.labelMedium,
                        color = Color(0xFF00F0FF)
                    )
                    Text(
                        text = release.releaseNotes,
                        style = MaterialTheme.typography.bodySmall
                    )
                    if (updateState.isDownloading) {
                        val pct = (updateState.downloadProgress * 100).roundToInt()
                        Text(
                            text = "APK ডাউনলোড হচ্ছে... $pct%",
                            style = MaterialTheme.typography.labelMedium
                        )
                        LinearProgressIndicator(
                            progress = { updateState.downloadProgress },
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(6.dp)
                                .clip(RoundedCornerShape(3.dp)),
                            color = Color(0xFF00F0FF)
                        )
                    }
                }
            },
            confirmButton = {
                Button(
                    onClick = { viewModel.downloadAndInstallUpdate() },
                    enabled = !updateState.isDownloading
                ) {
                    Text(
                        when {
                            updateState.isDownloading -> "ডাউনলোড হচ্ছে..."
                            updateState.downloadedApk != null -> "ইনস্টল করুন"
                            else -> "আপডেট করুন"
                        }
                    )
                }
            },
            dismissButton = {
                if (!updateState.isDownloading) {
                    TextButton(onClick = { viewModel.dismissUpdateDialog() }) {
                        Text("পরে")
                    }
                }
            }
        )
    }
}

@Composable
private fun GestureIndicatorOverlay(
    type: GestureHudType,
    progress: Float,
    percent: Int
) {
    val icon = when (type) {
        GestureHudType.BRIGHTNESS ->
            if (percent < 30) Icons.Default.BrightnessLow else Icons.Default.Brightness6
        GestureHudType.VOLUME ->
            if (percent == 0) Icons.Default.VolumeOff else Icons.Default.VolumeUp
        GestureHudType.NONE -> Icons.Default.Brightness6
    }

    val label = when (type) {
        GestureHudType.BRIGHTNESS -> "ব্রাইটনেস"
        GestureHudType.VOLUME -> "ভলিউম"
        GestureHudType.NONE -> ""
    }

    Column(
        modifier = Modifier
            .width(168.dp)
            .clip(RoundedCornerShape(14.dp))
            .background(Color.Black.copy(alpha = 0.72f))
            .padding(horizontal = 16.dp, vertical = 12.dp),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(
                imageVector = icon,
                contentDescription = label,
                tint = Color(0xFF00F0FF),
                modifier = Modifier.size(22.dp)
            )
            Spacer(modifier = Modifier.width(8.dp))
            Text(
                text = "$label $percent%",
                color = Color.White,
                style = MaterialTheme.typography.labelLarge,
                fontWeight = FontWeight.SemiBold
            )
        }
        Spacer(modifier = Modifier.height(8.dp))
        LinearProgressIndicator(
            progress = { progress.coerceIn(0f, 1f) },
            modifier = Modifier
                .fillMaxWidth()
                .height(6.dp)
                .clip(RoundedCornerShape(3.dp)),
            color = Color(0xFF00F0FF),
            trackColor = Color.White.copy(alpha = 0.25f)
        )
    }
}

@Composable
private fun CustomStreamDialog(
    onDismiss: () -> Unit,
    onPlay: (videoUrl: String, subtitleUrl: String, drmLicenseUrl: String) -> Unit
) {
    var videoUrl by remember { mutableStateOf("") }
    var subtitleUrl by remember { mutableStateOf("") }
    var drmLicenseUrl by remember { mutableStateOf("") }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("কাস্টম ভিডিও URL চালান") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(
                    value = videoUrl,
                    onValueChange = { videoUrl = it },
                    label = { Text("ভিডিও URL (.m3u8 / .mpd / .mp4)") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedTextField(
                    value = subtitleUrl,
                    onValueChange = { subtitleUrl = it },
                    label = { Text("সাবটাইটেল URL (.vtt / .srt) - ঐচ্ছিক") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedTextField(
                    value = drmLicenseUrl,
                    onValueChange = { drmLicenseUrl = it },
                    label = { Text("Widevine License URL - ঐচ্ছিক") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
            }
        },
        confirmButton = {
            Button(
                onClick = { onPlay(videoUrl, subtitleUrl, drmLicenseUrl) },
                enabled = videoUrl.isNotBlank()
            ) {
                Text("প্লে করুন")
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) {
                Text("বাতিল")
            }
        }
    )
}
