package com.example.provideoplayer.data

import androidx.media3.common.MimeTypes

data class SubtitleInfo(
    val uri: String,
    val mimeType: String = MimeTypes.TEXT_VTT, // SRT হলে MimeTypes.APPLICATION_SUBRIP
    val language: String = "en",
    val label: String = "Default Subtitle"
)

data class DrmInfo(
    val licenseUrl: String,
    val headers: Map<String, String> = emptyMap(),
    val multiSession: Boolean = false
)

data class VideoItem(
    val id: String,
    val title: String,
    val uri: String,
    val subtitle: SubtitleInfo? = null,
    val drm: DrmInfo? = null
)

object SampleVideos {
    val list = listOf(
        VideoItem(
            id = "hls_1",
            title = "HLS Adaptive Stream (.m3u8)",
            uri = "https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_fmp4/master.m3u8"
        ),
        VideoItem(
            id = "dash_1",
            title = "DASH Adaptive Stream (.mpd)",
            uri = "https://storage.googleapis.com/wvmedia/clear/h264/tears/tears.mpd"
        ),
        VideoItem(
            id = "drm_1",
            title = "Widevine DRM Protected (DASH)",
            uri = "https://storage.googleapis.com/wvmedia/cenc/h264/tears/tears.mpd",
            drm = DrmInfo(
                licenseUrl = "https://proxy.uat.widevine.com/proxy?provider=widevine_test",
                multiSession = true
            )
        ),
        VideoItem(
            id = "sub_1",
            title = "MP4 + External VTT Subtitle",
            uri = "https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/Sintel.mp4",
            subtitle = SubtitleInfo(
                uri = "https://raw.githubusercontent.com/brenopolanski/html5-video-webvtt-example/master/MIB2-subtitles-pt-BR.vtt",
                mimeType = MimeTypes.TEXT_VTT,
                language = "en",
                label = "Default Subtitle"
            )
        )
    )
}
