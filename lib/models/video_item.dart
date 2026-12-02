class VideoItem {
  final String id;
  final String title;
  final String uri;
  final String folderName;
  final int durationSeconds;
  final String? subtitleUri;
  final String? subtitleTitle;
  final String? drmLicenseUrl;
  final Map<String, String> drmHeaders;
  final bool isLocal;

  const VideoItem({
    required this.id,
    required this.title,
    required this.uri,
    this.folderName = 'Stream',
    this.durationSeconds = 0,
    this.subtitleUri,
    this.subtitleTitle,
    this.drmLicenseUrl,
    this.drmHeaders = const {},
    this.isLocal = false,
  });

  String get formattedDuration {
    if (durationSeconds <= 0) return '';
    final hours = durationSeconds ~/ 3600;
    final mins = (durationSeconds % 3600) ~/ 60;
    final secs = durationSeconds % 60;
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
    }
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }
}

class VideoFolderGroup {
  final String folderName;
  final List<VideoItem> videos;

  const VideoFolderGroup({
    required this.folderName,
    required this.videos,
  });
}

class SampleVideos {
  static const List<VideoItem> list = [
    VideoItem(
      id: 'hls_1',
      title: 'HLS Adaptive Stream (.m3u8)',
      uri: 'https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_fmp4/master.m3u8',
      folderName: 'Sample Streams',
    ),
    VideoItem(
      id: 'dash_1',
      title: 'DASH Adaptive Stream (.mpd)',
      uri: 'https://storage.googleapis.com/wvmedia/clear/h264/tears/tears.mpd',
      folderName: 'Sample Streams',
    ),
    VideoItem(
      id: 'sub_1',
      title: 'MP4 + External VTT Subtitle',
      uri: 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/Sintel.mp4',
      folderName: 'Sample Streams',
      subtitleUri: 'https://raw.githubusercontent.com/brenopolanski/html5-video-webvtt-example/master/MIB2-subtitles-pt-BR.vtt',
      subtitleTitle: 'External VTT Subtitle',
    ),
    VideoItem(
      id: 'mp4_1',
      title: 'Big Buck Bunny (MP4 Sample)',
      uri: 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/BigBuckBunny.mp4',
      folderName: 'Sample Streams',
    ),
  ];
}
