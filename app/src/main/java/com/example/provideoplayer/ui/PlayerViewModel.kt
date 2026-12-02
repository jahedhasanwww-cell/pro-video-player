package com.example.provideoplayer.ui

import android.app.Application
import android.content.ComponentName
import android.net.Uri
import androidx.core.content.ContextCompat
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.MimeTypes
import androidx.media3.common.Player
import androidx.media3.common.TrackSelectionOverride
import androidx.media3.common.Tracks
import androidx.media3.common.VideoSize
import androidx.media3.session.MediaController
import androidx.media3.session.SessionToken
import com.example.provideoplayer.data.DrmInfo
import com.example.provideoplayer.data.SampleVideos
import com.example.provideoplayer.data.SubtitleInfo
import com.example.provideoplayer.data.VideoItem
import com.example.provideoplayer.player.PlaybackService
import com.example.provideoplayer.update.GitHubUpdater
import com.example.provideoplayer.update.ReleaseInfo
import com.example.provideoplayer.update.UpdateCheckResult
import com.google.common.util.concurrent.ListenableFuture
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import java.io.File

data class QualityOption(
    val label: String,
    val height: Int, // 0 মানে Auto (ABR)
    val trackGroupIndex: Int = -1,
    val trackIndex: Int = -1
)

data class UpdateUiState(
    val isChecking: Boolean = false,
    val availableRelease: ReleaseInfo? = null,
    val isDownloading: Boolean = false,
    val downloadProgress: Float = 0f,
    val downloadedApk: File? = null,
    val statusMessage: String? = null
)

data class PlayerUiState(
    val currentVideo: VideoItem = SampleVideos.list.first(),
    val isPlaying: Boolean = false,
    val videoSize: VideoSize = VideoSize.UNKNOWN,
    val playbackSpeed: Float = 1.0f,
    val subtitlesEnabled: Boolean = true,
    val availableQualities: List<QualityOption> = listOf(QualityOption("Auto (ABR)", 0)),
    val selectedQualityLabel: String = "Auto (ABR)"
)

class PlayerViewModel(application: Application) : AndroidViewModel(application) {

    private val _uiState = MutableStateFlow(PlayerUiState())
    val uiState: StateFlow<PlayerUiState> = _uiState.asStateFlow()

    private val _updateState = MutableStateFlow(UpdateUiState())
    val updateState: StateFlow<UpdateUiState> = _updateState.asStateFlow()

    private val _controller = MutableStateFlow<MediaController?>(null)
    val controller: StateFlow<MediaController?> = _controller.asStateFlow()

    private var controllerFuture: ListenableFuture<MediaController>? = null
    private var splashCompleted = false

    private val playerListener = object : Player.Listener {
        override fun onIsPlayingChanged(isPlaying: Boolean) {
            _uiState.update { it.copy(isPlaying = isPlaying) }
        }

        override fun onVideoSizeChanged(videoSize: VideoSize) {
            if (videoSize.width > 0 && videoSize.height > 0) {
                _uiState.update { it.copy(videoSize = videoSize) }
            }
        }

        override fun onTracksChanged(tracks: Tracks) {
            extractVideoQualities(tracks)
        }
    }

    init {
        connectToService()
        checkForAppUpdate(silent = true)
    }

    private fun connectToService() {
        val context = getApplication<Application>()
        val sessionToken = SessionToken(context, ComponentName(context, PlaybackService::class.java))
        controllerFuture = MediaController.Builder(context, sessionToken).buildAsync()
        controllerFuture?.addListener({
            val mediaController = try {
                controllerFuture?.get()
            } catch (_: Exception) {
                null
            } ?: return@addListener

            mediaController.addListener(playerListener)
            _controller.value = mediaController

            if (mediaController.mediaItemCount == 0 && splashCompleted) {
                playVideo(_uiState.value.currentVideo)
            } else if (mediaController.mediaItemCount > 0) {
                _uiState.update {
                    it.copy(
                        isPlaying = mediaController.isPlaying,
                        videoSize = mediaController.videoSize
                    )
                }
                extractVideoQualities(mediaController.currentTracks)
            }
        }, ContextCompat.getMainExecutor(context))
    }

    fun onSplashFinished() {
        splashCompleted = true
        val mediaController = _controller.value
        if (mediaController != null && mediaController.mediaItemCount == 0) {
            playVideo(_uiState.value.currentVideo)
        }
    }

    fun playVideo(video: VideoItem) {
        val player = _controller.value ?: return

        val mediaItemBuilder = MediaItem.Builder()
            .setMediaId(video.id)
            .setUri(video.uri)
            .setMediaMetadata(
                MediaMetadata.Builder()
                    .setTitle(video.title)
                    .build()
            )

        // Widevine DRM সেটআপ
        video.drm?.let { drm ->
            val drmConfig = MediaItem.DrmConfiguration.Builder(C.WIDEVINE_UUID)
                .setLicenseUri(drm.licenseUrl)
                .setLicenseRequestHeaders(drm.headers)
                .setMultiSession(drm.multiSession)
                .build()
            mediaItemBuilder.setDrmConfiguration(drmConfig)
        }

        // SRT / VTT সাবটাইটেল Side-load
        video.subtitle?.let { sub ->
            val subtitleConfig = MediaItem.SubtitleConfiguration.Builder(Uri.parse(sub.uri))
                .setMimeType(sub.mimeType)
                .setLanguage(sub.language)
                .setLabel(sub.label)
                .setSelectionFlags(C.SELECTION_FLAG_DEFAULT)
                .build()
            mediaItemBuilder.setSubtitleConfigurations(listOf(subtitleConfig))
        }

        player.setMediaItem(mediaItemBuilder.build())
        player.prepare()
        player.play()

        _uiState.update {
            it.copy(
                currentVideo = video,
                selectedQualityLabel = "Auto (ABR)"
            )
        }
    }

    fun playLocalUri(uri: Uri) {
        val title = uri.lastPathSegment?.substringAfterLast('/') ?: "Local Video"
        playVideo(
            VideoItem(
                id = "local_${System.currentTimeMillis()}",
                title = title,
                uri = uri.toString()
            )
        )
    }

    fun playCustomUrl(videoUrl: String, subtitleUrl: String, drmLicenseUrl: String) {
        val cleanVideoUrl = videoUrl.trim()
        if (cleanVideoUrl.isEmpty()) return

        val cleanSub = subtitleUrl.trim()
        val subtitleInfo = if (cleanSub.isNotEmpty()) {
            val mime = if (cleanSub.endsWith(".srt", ignoreCase = true)) {
                MimeTypes.APPLICATION_SUBRIP
            } else {
                MimeTypes.TEXT_VTT
            }
            SubtitleInfo(uri = cleanSub, mimeType = mime)
        } else null

        val cleanDrm = drmLicenseUrl.trim()
        val drmInfo = if (cleanDrm.isNotEmpty()) {
            DrmInfo(licenseUrl = cleanDrm, multiSession = true)
        } else null

        playVideo(
            VideoItem(
                id = "custom_${System.currentTimeMillis()}",
                title = "Custom Stream",
                uri = cleanVideoUrl,
                subtitle = subtitleInfo,
                drm = drmInfo
            )
        )
    }

    fun setPlaybackSpeed(speed: Float) {
        _controller.value?.setPlaybackSpeed(speed)
        _uiState.update { it.copy(playbackSpeed = speed) }
    }

    fun toggleSubtitles() {
        val player = _controller.value ?: return
        val newState = !_uiState.value.subtitlesEnabled
        player.trackSelectionParameters = player.trackSelectionParameters
            .buildUpon()
            .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, !newState)
            .build()
        _uiState.update { it.copy(subtitlesEnabled = newState) }
    }

    fun selectQuality(option: QualityOption) {
        val player = _controller.value ?: return
        val paramsBuilder = player.trackSelectionParameters.buildUpon()

        if (option.height == 0) {
            paramsBuilder.clearOverridesOfType(C.TRACK_TYPE_VIDEO)
        } else {
            val videoGroups = player.currentTracks.groups
                .filter { it.type == C.TRACK_TYPE_VIDEO }
            val targetGroup = videoGroups.getOrNull(option.trackGroupIndex)
            if (targetGroup != null) {
                paramsBuilder.setOverrideForType(
                    TrackSelectionOverride(targetGroup.mediaTrackGroup, option.trackIndex)
                )
            }
        }

        player.trackSelectionParameters = paramsBuilder.build()
        _uiState.update { it.copy(selectedQualityLabel = option.label) }
    }

    // --- GitHub Auto-Update ফাংশন ---

    fun checkForAppUpdate(silent: Boolean = false) {
        if (_updateState.value.isChecking || _updateState.value.isDownloading) return

        viewModelScope.launch {
            _updateState.update { it.copy(isChecking = true, statusMessage = null) }
            when (val result = GitHubUpdater.checkForUpdate()) {
                is UpdateCheckResult.UpdateAvailable -> {
                    _updateState.update {
                        it.copy(
                            isChecking = false,
                            availableRelease = result.release,
                            downloadedApk = null
                        )
                    }
                }
                is UpdateCheckResult.UpToDate -> {
                    _updateState.update {
                        it.copy(
                            isChecking = false,
                            statusMessage = if (silent) null else "অ্যাপটি সর্বশেষ ভার্সনে আছে (v${result.currentVersion})"
                        )
                    }
                }
                is UpdateCheckResult.Error -> {
                    _updateState.update {
                        it.copy(
                            isChecking = false,
                            statusMessage = if (silent) null else result.message
                        )
                    }
                }
            }
        }
    }

    fun downloadAndInstallUpdate() {
        val release = _updateState.value.availableRelease ?: return
        val context = getApplication<Application>()

        _updateState.value.downloadedApk?.let { existingApk ->
            if (existingApk.exists()) {
                triggerApkInstall(existingApk)
                return
            }
        }

        val apkUrl = release.apkDownloadUrl
        if (apkUrl.isNullOrBlank()) {
            GitHubUpdater.openReleaseInBrowser(context, release.htmlUrl)
            return
        }

        viewModelScope.launch {
            _updateState.update { it.copy(isDownloading = true, downloadProgress = 0f, statusMessage = null) }
            val result = GitHubUpdater.downloadApk(
                context = context,
                downloadUrl = apkUrl,
                version = release.latestVersion,
                onProgress = { progress ->
                    _updateState.update { it.copy(downloadProgress = progress) }
                }
            )
            result.onSuccess { apkFile ->
                _updateState.update {
                    it.copy(isDownloading = false, downloadedApk = apkFile)
                }
                triggerApkInstall(apkFile)
            }.onFailure { err ->
                _updateState.update {
                    it.copy(
                        isDownloading = false,
                        statusMessage = err.localizedMessage ?: "APK ডাউনলোড ব্যর্থ হয়েছে।"
                    )
                }
            }
        }
    }

    private fun triggerApkInstall(apkFile: File) {
        val context = getApplication<Application>()
        if (GitHubUpdater.canInstallPackages(context)) {
            GitHubUpdater.installApk(context, apkFile)
        } else {
            _updateState.update {
                it.copy(statusMessage = "Unknown apps ইনস্টল পারমিশন অন করে আবার 'ইনস্টল করুন' বাটনে ট্যাপ করুন।")
            }
            GitHubUpdater.openInstallPermissionSettings(context)
        }
    }

    fun dismissUpdateDialog() {
        if (!_updateState.value.isDownloading) {
            _updateState.update { it.copy(availableRelease = null) }
        }
    }

    fun clearUpdateStatusMessage() {
        _updateState.update { it.copy(statusMessage = null) }
    }

    private fun extractVideoQualities(tracks: Tracks) {
        val qualities = mutableListOf(QualityOption("Auto (ABR)", 0))
        val seenHeights = mutableSetOf<Int>()

        val videoGroups = tracks.groups.filter { it.type == C.TRACK_TYPE_VIDEO }
        videoGroups.forEachIndexed { groupIdx, group ->
            for (trackIdx in 0 until group.length) {
                if (group.isTrackSupported(trackIdx)) {
                    val format = group.getTrackFormat(trackIdx)
                    if (format.height > 0 && seenHeights.add(format.height)) {
                        qualities.add(
                            QualityOption(
                                label = "${format.height}p",
                                height = format.height,
                                trackGroupIndex = groupIdx,
                                trackIndex = trackIdx
                            )
                        )
                    }
                }
            }
        }

        val sorted = listOf(qualities.first()) +
            qualities.drop(1).sortedByDescending { it.height }

        _uiState.update { it.copy(availableQualities = sorted) }
    }

    override fun onCleared() {
        _controller.value?.removeListener(playerListener)
        controllerFuture?.let { MediaController.releaseFuture(it) }
        super.onCleared()
    }
}
