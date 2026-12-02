import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../models/video_item.dart';
import '../services/device_control_service.dart';
import '../services/device_video_service.dart';
import '../services/github_updater_service.dart';

enum _HudMode { none, brightness, volume }
enum _HomeSection { allVideos, folders, link }

class VideoPlayerScreen extends StatefulWidget {
  final String versionName;
  final bool splashFinished;

  const VideoPlayerScreen({
    super.key,
    required this.versionName,
    required this.splashFinished,
  });

  @override
  State<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends State<VideoPlayerScreen> with WidgetsBindingObserver {
  late final Player _player;
  late final VideoController _videoController;
  StreamSubscription<bool>? _playingSub;
  StreamSubscription<Tracks>? _tracksSub;

  // হোম বনাম ভিডিও প্লেয়ার ভিউ স্টেট
  bool _isInPlayerView = false;
  _HomeSection _activeSection = _HomeSection.allVideos;
  String? _selectedFolderName;

  // ফোনের সব ভিডিও ও ফোল্ডার তালিকা
  bool _isLoadingVideos = false;
  bool _permissionDenied = false;
  List<VideoItem> _deviceVideos = const [];
  List<VideoFolderGroup> _folderGroups = const [];

  // লিংক প্লেব্যাক ইনপুট কন্ট্রোলার
  final TextEditingController _linkUrlController = TextEditingController();
  final TextEditingController _linkSubController = TextEditingController();

  // প্লেয়ার স্টেট
  VideoItem _currentVideo = SampleVideos.list.first;
  bool _isPlaying = false;
  bool _subtitlesEnabled = true;
  double _playbackSpeed = 1.0;
  String _selectedQualityLabel = 'Auto (ABR)';
  List<VideoTrack> _availableVideoTracks = const [];

  // ভিডিও প্লেয়ার পেজে শুধু লক বাটন (বাকি সব ভিডিও সেটিংস মোডালে)
  bool _isScreenLocked = false;
  bool _showUnlockButton = false;
  bool _isFullscreen = false;
  bool _isInPipMode = false;
  Timer? _unlockHideTimer;

  // ব্রাইটনেস ও ভলিউম সোয়াইপ HUD স্টেট
  _HudMode _hudMode = _HudMode.none;
  double _hudProgress = 0.5;
  int _hudPercent = 50;
  double _dragStartBrightness = 0.5;
  double _dragStartVolume = 0.5;
  double _accumulatedDragDelta = 0.0;
  Timer? _hudHideTimer;

  // ডাবল-ট্যাপ ±১০ সেকেন্ড ফিডব্যাক স্টেট
  bool _showSeekFeedback = false;
  bool _seekForward = true;
  int _accumulatedSeekSeconds = 0;
  Timer? _seekHideTimer;

  // GitHub অটো-আপডেট স্টেট (হোম পেজের ৩-ডট মেনু থেকে চেক হবে)
  bool _isCheckingUpdate = false;
  bool _isDownloadingApk = false;
  double _downloadProgress = 0.0;
  ReleaseInfo? _availableRelease;
  File? _downloadedApkFile;

  final List<double> _speeds = const [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _player = Player(
      configuration: const PlayerConfiguration(
        title: 'Pro Video Player',
      ),
    );
    _videoController = VideoController(_player);

    DeviceControlService.listenPipChanges((isInPip) {
      if (!mounted) return;
      setState(() {
        _isInPipMode = isInPip;
        if (isInPip) {
          _isScreenLocked = false;
          _showUnlockButton = false;
          _hudMode = _HudMode.none;
          _showSeekFeedback = false;
        }
      });
    });

    _playingSub = _player.stream.playing.listen((playing) {
      if (mounted) {
        setState(() => _isPlaying = playing);
      }
    });

    _tracksSub = _player.stream.tracks.listen((tracks) {
      if (!mounted) return;
      final validTracks = tracks.video
          .where((t) => (t.h ?? 0) > 0)
          .toList()
        ..sort((a, b) => (b.h ?? 0).compareTo(a.h ?? 0));
      setState(() {
        _availableVideoTracks = validTracks;
      });
    });

    _scanDeviceVideos();
  }

  Future<void> _scanDeviceVideos() async {
    if (_isLoadingVideos) return;
    setState(() => _isLoadingVideos = true);

    try {
      final result = await DeviceVideoService.scanDeviceVideos();
      if (!mounted) return;
      setState(() {
        _deviceVideos = result.allVideos;
        _folderGroups = result.folders;
        _permissionDenied = result.permissionDenied;
        _isLoadingVideos = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoadingVideos = false);
    }
  }

  Future<void> _pickVideoFromFilePicker() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.video,
        allowMultiple: false,
      );
      final file = result?.files.single;
      if (file?.path != null && file!.path!.isNotEmpty) {
        await _openAndPlayVideo(
          VideoItem(
            id: 'picked_${DateTime.now().millisecondsSinceEpoch}',
            title: file.name,
            uri: file.path!,
            folderName: 'Picked Video',
            isLocal: true,
          ),
        );
      }
    } catch (e) {
      _showSnack('ভিডিও ফাইল খোলা যায়নি: $e');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      if (_isInPlayerView && _isPlaying && !_isScreenLocked && !_isInPipMode) {
        _enableAutoPipIfSupported();
      }
    }
  }

  Future<void> _enableAutoPipIfSupported() async {
    if (!Platform.isAndroid) return;
    final supported = await DeviceControlService.isPipAvailable();
    if (supported && mounted) {
      final width = _player.state.width ?? 16;
      final height = _player.state.height ?? 9;
      await DeviceControlService.enterPip(width: width, height: height);
    }
  }

  Future<void> _enterPipFromSettings() async {
    if (!Platform.isAndroid) return;
    final supported = await DeviceControlService.isPipAvailable();
    if (!supported) {
      _showSnack('এই ডিভাইসে Picture-in-Picture সাপোর্ট নেই।');
      return;
    }
    final width = _player.state.width ?? 16;
    final height = _player.state.height ?? 9;
    final entered = await DeviceControlService.enterPip(width: width, height: height);
    if (!entered && mounted) {
      _showSnack('PiP চালু করা যায়নি।');
    }
  }

  Future<void> _toggleFullscreenFromSettings() async {
    final next = !_isFullscreen;
    setState(() => _isFullscreen = next);
    if (next) {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
      ]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
  }

  Future<void> _selectQuality(VideoTrack? track, String label) async {
    setState(() => _selectedQualityLabel = label);
    if (track == null) {
      await _player.setVideoTrack(VideoTrack.auto());
    } else {
      await _player.setVideoTrack(track);
    }
  }

  Future<void> _setSpeed(double speed) async {
    setState(() => _playbackSpeed = speed);
    await _player.setRate(speed);
  }

  Future<void> _toggleSubtitles() async {
    final next = !_subtitlesEnabled;
    setState(() => _subtitlesEnabled = next);
    if (!next) {
      await _player.setSubtitleTrack(SubtitleTrack.no());
    } else if (_currentVideo.subtitleUri != null && _currentVideo.subtitleUri!.trim().isNotEmpty) {
      try {
        await _player.setSubtitleTrack(
          SubtitleTrack.uri(
            _currentVideo.subtitleUri!.trim(),
            title: _currentVideo.subtitleTitle ?? 'Subtitle',
          ),
        );
      } catch (_) {}
    } else {
      await _player.setSubtitleTrack(SubtitleTrack.auto());
    }
  }

  Future<void> _exitPlayerToHome() async {
    await _player.pause();
    if (_isFullscreen) {
      _isFullscreen = false;
      await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    _unlockHideTimer?.cancel();
    _hudHideTimer?.cancel();
    _seekHideTimer?.cancel();
    if (mounted) {
      setState(() {
        _isInPlayerView = false;
        _isScreenLocked = false;
        _showUnlockButton = false;
        _hudMode = _HudMode.none;
        _showSeekFeedback = false;
      });
    }
  }

  Future<void> _openAndPlayVideo(VideoItem video) async {
    setState(() {
      _currentVideo = video;
      _selectedQualityLabel = 'Auto (ABR)';
      _isInPlayerView = true;
      _isScreenLocked = false;
      _showUnlockButton = false;
      _hudMode = _HudMode.none;
      _showSeekFeedback = false;
    });

    final headers = <String, String>{
      if (video.drmHeaders.isNotEmpty) ...video.drmHeaders,
    };

    final playableUri = video.isLocal && !video.uri.startsWith('file://')
        ? Uri.file(video.uri).toString()
        : video.uri;

    await _player.open(
      Media(playableUri, httpHeaders: headers.isEmpty ? null : headers),
      play: true,
    );

    await _player.setRate(_playbackSpeed);

    if (video.subtitleUri != null && video.subtitleUri!.trim().isNotEmpty && _subtitlesEnabled) {
      try {
        await _player.setSubtitleTrack(
          SubtitleTrack.uri(
            video.subtitleUri!.trim(),
            title: video.subtitleTitle ?? 'Subtitle',
          ),
        );
      } catch (_) {}
    }
  }

  Future<void> _playEnteredLink() async {
    final rawUrl = _linkUrlController.text.trim();
    if (rawUrl.isEmpty) {
      _showSnack('দয়া করে একটি ভিডিও লিংক দিন।');
      return;
    }

    final normalizedUrl = rawUrl.contains('://') ? rawUrl : 'https://$rawUrl';
    final subRaw = _linkSubController.text.trim();
    final normalizedSub = subRaw.isEmpty
        ? null
        : (subRaw.contains('://') ? subRaw : 'https://$subRaw');

    final uriObj = Uri.tryParse(normalizedUrl);
    final derivedTitle = (uriObj != null && uriObj.pathSegments.isNotEmpty)
        ? uriObj.pathSegments.last
        : 'Link Stream';

    await _openAndPlayVideo(
      VideoItem(
        id: 'link_${DateTime.now().millisecondsSinceEpoch}',
        title: derivedTitle.isEmpty ? 'Link Stream' : derivedTitle,
        uri: normalizedUrl,
        subtitleUri: normalizedSub,
        folderName: 'Link',
        isLocal: false,
      ),
    );
  }

  void _openVideoSettingsSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF22272C),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.settings, color: Color(0xFF00F0FF)),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'ভিডিও সেটিংস',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, color: Colors.white70),
                          onPressed: () => Navigator.pop(sheetCtx),
                        ),
                      ],
                    ),
                    const Divider(color: Colors.white12),

                    // ১. সাবটাইটেল অন/অফ
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      secondary: Icon(
                        _subtitlesEnabled ? Icons.subtitles : Icons.subtitles_off,
                        color: const Color(0xFF00F0FF),
                      ),
                      title: const Text('সাবটাইটেল', style: TextStyle(color: Colors.white)),
                      subtitle: Text(
                        _subtitlesEnabled ? 'চালু আছে' : 'বন্ধ আছে',
                        style: const TextStyle(color: Colors.white60, fontSize: 12),
                      ),
                      value: _subtitlesEnabled,
                      onChanged: (_) async {
                        await _toggleSubtitles();
                        setModalState(() {});
                      },
                    ),

                    // ২. পিকচার-ইন-পিকচার (PiP)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.picture_in_picture_alt, color: Color(0xFF00F0FF)),
                      title: const Text('পিকচার-ইন-পিকচার (PiP)', style: TextStyle(color: Colors.white)),
                      subtitle: const Text(
                        'ছোট ফ্লোটিং উইন্ডোতে ভিডিও চালান',
                        style: TextStyle(color: Colors.white60, fontSize: 12),
                      ),
                      trailing: const Icon(Icons.chevron_right, color: Colors.white54),
                      onTap: () async {
                        Navigator.pop(sheetCtx);
                        await _enterPipFromSettings();
                      },
                    ),

                    // ৩. ফুলস্ক্রিন ল্যান্ডস্কেপ
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        _isFullscreen ? Icons.fullscreen_exit : Icons.fullscreen,
                        color: const Color(0xFF00F0FF),
                      ),
                      title: Text(
                        _isFullscreen ? 'ফুলস্ক্রিন বন্ধ করুন' : 'ফুলস্ক্রিন মোড',
                        style: const TextStyle(color: Colors.white),
                      ),
                      trailing: const Icon(Icons.chevron_right, color: Colors.white54),
                      onTap: () async {
                        Navigator.pop(sheetCtx);
                        await _toggleFullscreenFromSettings();
                      },
                    ),

                    // ৪. ভিডিও কোয়ালিটি
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.high_quality, color: Color(0xFF00F0FF)),
                      title: const Text('ভিডিও কোয়ালিটি', style: TextStyle(color: Colors.white)),
                      subtitle: Text(
                        _selectedQualityLabel,
                        style: const TextStyle(color: Color(0xFF00F0FF), fontSize: 12),
                      ),
                      trailing: PopupMenuButton<int>(
                        color: const Color(0xFF2B3138),
                        onSelected: (idx) async {
                          if (idx == -1) {
                            await _selectQuality(null, 'Auto (ABR)');
                          } else {
                            final track = _availableVideoTracks[idx];
                            await _selectQuality(track, '${track.h ?? 0}p');
                          }
                          setModalState(() {});
                        },
                        itemBuilder: (_) => [
                          const PopupMenuItem<int>(
                            value: -1,
                            child: Text('Auto (ABR)', style: TextStyle(color: Colors.white)),
                          ),
                          for (int i = 0; i < _availableVideoTracks.length; i++)
                            PopupMenuItem<int>(
                              value: i,
                              child: Text(
                                '${_availableVideoTracks[i].h ?? 0}p',
                                style: const TextStyle(color: Colors.white),
                              ),
                            ),
                        ],
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('বদলান', style: TextStyle(color: Color(0xFF00F0FF))),
                              Icon(Icons.arrow_drop_down, color: Color(0xFF00F0FF)),
                            ],
                          ),
                        ),
                      ),
                    ),

                    // ৫. প্লেব্যাক স্পিড
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.speed, color: Color(0xFF00F0FF)),
                      title: const Text('প্লেব্যাক স্পিড', style: TextStyle(color: Colors.white)),
                      subtitle: Text(
                        '${_playbackSpeed}x',
                        style: const TextStyle(color: Color(0xFF00F0FF), fontSize: 12),
                      ),
                      trailing: PopupMenuButton<double>(
                        color: const Color(0xFF2B3138),
                        onSelected: (sp) async {
                          await _setSpeed(sp);
                          setModalState(() {});
                        },
                        itemBuilder: (_) => _speeds
                            .map(
                              (s) => PopupMenuItem<double>(
                                value: s,
                                child: Text('${s}x', style: const TextStyle(color: Colors.white)),
                              ),
                            )
                            .toList(),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('বদলান', style: TextStyle(color: Color(0xFF00F0FF))),
                              Icon(Icons.arrow_drop_down, color: Color(0xFF00F0FF)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _toggleScreenLock() {
    final nextLock = !_isScreenLocked;
    setState(() {
      _isScreenLocked = nextLock;
      _showUnlockButton = nextLock;
      if (nextLock) {
        _hudMode = _HudMode.none;
        _showSeekFeedback = false;
      }
    });
    if (nextLock) {
      _startUnlockAutoHide();
    } else {
      _unlockHideTimer?.cancel();
    }
  }

  void _startUnlockAutoHide() {
    _unlockHideTimer?.cancel();
    _unlockHideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && _isScreenLocked) {
        setState(() => _showUnlockButton = false);
      }
    });
  }

  void _handleDoubleTapSeek(bool forward) {
    if (_isScreenLocked || _isInPipMode) return;
    final currentPos = _player.state.position;
    final duration = _player.state.duration;
    const step = Duration(seconds: 10);

    final target = forward
        ? (duration > Duration.zero
            ? (currentPos + step > duration ? duration : currentPos + step)
            : currentPos + step)
        : (currentPos - step < Duration.zero ? Duration.zero : currentPos - step);

    _player.seek(target);

    setState(() {
      if (_showSeekFeedback && _seekForward == forward) {
        _accumulatedSeekSeconds += 10;
      } else {
        _accumulatedSeekSeconds = 10;
      }
      _seekForward = forward;
      _showSeekFeedback = true;
    });

    _seekHideTimer?.cancel();
    _seekHideTimer = Timer(const Duration(milliseconds: 850), () {
      if (mounted) {
        setState(() {
          _showSeekFeedback = false;
          _accumulatedSeekSeconds = 0;
        });
      }
    });
  }

  Future<void> _onVerticalSwipeStart(bool isLeftSide) async {
    if (_isScreenLocked || _isInPipMode) return;
    _hudHideTimer?.cancel();
    _accumulatedDragDelta = 0.0;

    if (isLeftSide) {
      final currentBright = await DeviceControlService.getBrightness();
      if (!mounted) return;
      setState(() {
        _dragStartBrightness = currentBright.clamp(0.05, 1.0);
        _hudMode = _HudMode.brightness;
        _hudProgress = _dragStartBrightness;
        _hudPercent = (_dragStartBrightness * 100).round();
      });
    } else {
      final currentVol = await DeviceControlService.getVolume();
      if (!mounted) return;
      setState(() {
        _dragStartVolume = currentVol.clamp(0.0, 1.0);
        _hudMode = _HudMode.volume;
        _hudProgress = _dragStartVolume;
        _hudPercent = (_dragStartVolume * 100).round();
      });
    }
  }

  Future<void> _onVerticalSwipeUpdate(bool isLeftSide, double dy, double viewHeight) async {
    if (_isScreenLocked || _isInPipMode) return;
    _accumulatedDragDelta -= dy;
    final range = (viewHeight * 0.75).clamp(120.0, 900.0);
    final deltaFraction = _accumulatedDragDelta / range;

    if (isLeftSide) {
      final next = (_dragStartBrightness + deltaFraction).clamp(0.01, 1.0);
      await DeviceControlService.setBrightness(next);
      if (mounted) {
        setState(() {
          _hudMode = _HudMode.brightness;
          _hudProgress = next;
          _hudPercent = (next * 100).round();
        });
      }
    } else {
      final next = (_dragStartVolume + deltaFraction).clamp(0.0, 1.0);
      await DeviceControlService.setVolume(next);
      if (mounted) {
        setState(() {
          _hudMode = _HudMode.volume;
          _hudProgress = next;
          _hudPercent = (next * 100).round();
        });
      }
    }
  }

  void _onVerticalSwipeEnd() {
    _hudHideTimer?.cancel();
    _hudHideTimer = Timer(const Duration(milliseconds: 600), () {
      if (mounted) {
        setState(() => _hudMode = _HudMode.none);
      }
    });
  }

  Future<void> _checkForUpdate({required bool silent}) async {
    if (_isCheckingUpdate || _isDownloadingApk) return;
    setState(() => _isCheckingUpdate = true);

    final result = await GitHubUpdaterService.checkForUpdate();
    if (!mounted) return;

    setState(() => _isCheckingUpdate = false);

    if (result.hasUpdate && result.availableRelease != null) {
      setState(() {
        _availableRelease = result.availableRelease;
        _downloadedApkFile = null;
      });
    } else if (!silent) {
      final msg = result.errorMessage ??
          'অ্যাপটি সর্বশেষ ভার্সনে আছে (v${result.currentVersion})';
      _showSnack(msg);
    }
  }

  Future<void> _downloadAndInstallApk() async {
    final release = _availableRelease;
    if (release == null) return;

    if (_downloadedApkFile != null && await _downloadedApkFile!.exists()) {
      await GitHubUpdaterService.installApk(_downloadedApkFile!);
      return;
    }

    final url = release.apkDownloadUrl;
    if (url == null || url.isEmpty) {
      await GitHubUpdaterService.openReleaseInBrowser(release.htmlUrl);
      return;
    }

    setState(() {
      _isDownloadingApk = true;
      _downloadProgress = 0.0;
    });

    final file = await GitHubUpdaterService.downloadApk(
      downloadUrl: url,
      version: release.latestVersion,
      onProgress: (p) {
        if (mounted) {
          setState(() => _downloadProgress = p);
        }
      },
    );

    if (!mounted) return;
    setState(() {
      _isDownloadingApk = false;
      _downloadedApkFile = file;
    });

    if (file != null) {
      await GitHubUpdaterService.installApk(file);
    } else {
      _showSnack('APK ডাউনলোড করা যায়নি।');
    }
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    DeviceControlService.clearListeners();
    _playingSub?.cancel();
    _tracksSub?.cancel();
    _unlockHideTimer?.cancel();
    _hudHideTimer?.cancel();
    _seekHideTimer?.cancel();
    _linkUrlController.dispose();
    _linkSubController.dispose();
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isInPlayerView || _isInPipMode) {
      return _buildDedicatedPlayerPage(isInPip: _isInPipMode);
    }
    return _buildHomePage();
  }

  Widget _buildHomePage() {
    return Scaffold(
      backgroundColor: const Color(0xFF1B1F22),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1B1F22),
        elevation: 0,
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                'assets/images/logo_neon_ribbon.png',
                width: 32,
                height: 32,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: 10),
            const Text(
              'Pro Video Player',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        actions: [
          if (_isCheckingUpdate)
            const Padding(
              padding: EdgeInsets.only(right: 12),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Color(0xFF00F0FF),
                  ),
                ),
              ),
            ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, color: Colors.white),
            color: const Color(0xFF262B31),
            onSelected: (value) async {
              if (value == 'update') {
                await _checkForUpdate(silent: false);
              } else if (value == 'refresh') {
                await _scanDeviceVideos();
              } else if (value == 'pick_file') {
                await _pickVideoFromFilePicker();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem<String>(
                value: 'update',
                child: Row(
                  children: [
                    Icon(Icons.system_update, color: Color(0xFF00F0FF), size: 20),
                    SizedBox(width: 10),
                    Text('আপডেট চেক করুন', style: TextStyle(color: Colors.white)),
                  ],
                ),
              ),
              PopupMenuItem<String>(
                value: 'refresh',
                child: Row(
                  children: [
                    Icon(Icons.refresh, color: Colors.white70, size: 20),
                    SizedBox(width: 10),
                    Text('ভিডিও স্ক্যান রিফ্রেশ', style: TextStyle(color: Colors.white)),
                  ],
                ),
              ),
              PopupMenuItem<String>(
                value: 'pick_file',
                child: Row(
                  children: [
                    Icon(Icons.folder_open, color: Colors.white70, size: 20),
                    SizedBox(width: 10),
                    Text('ফাইল থেকে ভিডিও বাছাই', style: TextStyle(color: Colors.white)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // উপরের তিনটি মূল অপশন: সব ভিডিও, ফোল্ডার, লিংক
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
              child: Row(
                children: [
                  Expanded(
                    child: _TopOptionCard(
                      icon: Icons.video_library,
                      label: 'সব ভিডিও',
                      selected: _activeSection == _HomeSection.allVideos,
                      onTap: () => setState(() {
                        _activeSection = _HomeSection.allVideos;
                        _selectedFolderName = null;
                      }),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _TopOptionCard(
                      icon: Icons.folder,
                      label: 'ফোল্ডার',
                      selected: _activeSection == _HomeSection.folders,
                      onTap: () => setState(() {
                        _activeSection = _HomeSection.folders;
                        _selectedFolderName = null;
                      }),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _TopOptionCard(
                      icon: Icons.link,
                      label: 'লিংক',
                      selected: _activeSection == _HomeSection.link,
                      onTap: () => setState(() {
                        _activeSection = _HomeSection.link;
                        _selectedFolderName = null;
                      }),
                    ),
                  ),
                ],
              ),
            ),

            if (_availableRelease != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: _buildUpdateBanner(_availableRelease!),
              ),

            Expanded(child: _buildActiveHomeContent()),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveHomeContent() {
    switch (_activeSection) {
      case _HomeSection.allVideos:
        return _buildAllVideosTab();
      case _HomeSection.folders:
        return _buildFoldersTab();
      case _HomeSection.link:
        return _buildLinkTab();
    }
  }

  Widget _buildAllVideosTab() {
    if (_isLoadingVideos) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFF00F0FF)),
      );
    }

    if (_deviceVideos.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.video_file_outlined, size: 52, color: Colors.white54),
              const SizedBox(height: 12),
              Text(
                _permissionDenied
                    ? 'ফোনের ভিডিও দেখতে স্টোরেজ/মিডিয়া পারমিশন দিন।'
                    : 'ফোনে কোনো ভিডিও পাওয়া যায়নি।',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 15),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _scanDeviceVideos,
                icon: const Icon(Icons.refresh),
                label: const Text('আবার স্ক্যান করুন'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _pickVideoFromFilePicker,
                icon: const Icon(Icons.folder_open),
                label: const Text('ফাইল থেকে ভিডিও সিলেক্ট করুন'),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _scanDeviceVideos,
      color: const Color(0xFF00F0FF),
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 18),
        itemCount: _deviceVideos.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          final video = _deviceVideos[index];
          return _VideoListTile(
            video: video,
            onTap: () => _openAndPlayVideo(video),
          );
        },
      ),
    );
  }

  Widget _buildFoldersTab() {
    if (_isLoadingVideos) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFF00F0FF)),
      );
    }

    if (_selectedFolderName != null) {
      final group = _folderGroups.firstWhere(
        (g) => g.folderName == _selectedFolderName,
        orElse: () => VideoFolderGroup(folderName: _selectedFolderName!, videos: const []),
      );

      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.arrow_back, color: Color(0xFF00F0FF)),
                  onPressed: () => setState(() => _selectedFolderName = null),
                ),
                Expanded(
                  child: Text(
                    group.folderName,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  '${group.videos.length} টি ভিডিও',
                  style: const TextStyle(color: Colors.white60, fontSize: 12),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 18),
              itemCount: group.videos.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final video = group.videos[index];
                return _VideoListTile(
                  video: video,
                  onTap: () => _openAndPlayVideo(video),
                );
              },
            ),
          ),
        ],
      );
    }

    if (_folderGroups.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.folder_off_outlined, size: 52, color: Colors.white54),
              const SizedBox(height: 12),
              const Text(
                'কোনো ভিডিও ফোল্ডার পাওয়া যায়নি।',
                style: TextStyle(color: Colors.white70, fontSize: 15),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _scanDeviceVideos,
                icon: const Icon(Icons.refresh),
                label: const Text('আবার স্ক্যান করুন'),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _scanDeviceVideos,
      color: const Color(0xFF00F0FF),
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 18),
        itemCount: _folderGroups.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          final folder = _folderGroups[index];
          return Card(
            color: const Color(0xFF24292E),
            child: ListTile(
              leading: const Icon(Icons.folder, color: Color(0xFF00F0FF), size: 30),
              title: Text(
                folder.folderName,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                '${folder.videos.length} টি ভিডিও',
                style: const TextStyle(color: Colors.white60, fontSize: 12),
              ),
              trailing: const Icon(Icons.chevron_right, color: Colors.white54),
              onTap: () => setState(() => _selectedFolderName = folder.folderName),
            ),
          );
        },
      ),
    );
  }

  Widget _buildLinkTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Card(
            color: const Color(0xFF24292E),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'লিংক দিয়ে ভিডিও চালান',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _linkUrlController,
                    keyboardType: TextInputType.url,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: 'https://example.com/video.mp4 বা .m3u8',
                      hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
                      prefixIcon: const Icon(Icons.link, color: Color(0xFF00F0FF)),
                      filled: true,
                      fillColor: const Color(0xFF1B1F22),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _linkSubController,
                    keyboardType: TextInputType.url,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: 'সাবটাইটেল লিংক (.vtt / .srt) - ঐচ্ছিক',
                      hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
                      prefixIcon: const Icon(Icons.subtitles, color: Colors.white54),
                      filled: true,
                      fillColor: const Color(0xFF1B1F22),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _playEnteredLink,
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('ভিডিও প্লে করুন'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'কুইক টেস্ট লিংক',
            style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          ...SampleVideos.list.map(
            (sample) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _VideoListTile(
                video: sample,
                onTap: () => _openAndPlayVideo(sample),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDedicatedPlayerPage({required bool isInPip}) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (!didPop && !isInPip) {
          await _exitPlayerToHome();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final w = constraints.maxWidth > 0 ? constraints.maxWidth : 400.0;
            final h = constraints.maxHeight > 0 ? constraints.maxHeight : 700.0;

            return SizedBox(
              width: w,
              height: h,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Video(
                    controller: _videoController,
                    controls: isInPip || _isScreenLocked
                        ? NoVideoControls
                        : MaterialVideoControls,
                  ),

                  // MX Player জেসচার (বাম ব্রাইটনেস, ডান ভলিউম, ডাবল-ট্যাপ ±১০s)
                  if (!isInPip && !_isScreenLocked)
                    Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.translucent,
                            onDoubleTap: () => _handleDoubleTapSeek(false),
                            onVerticalDragStart: (_) => _onVerticalSwipeStart(true),
                            onVerticalDragUpdate: (d) =>
                                _onVerticalSwipeUpdate(true, d.delta.dy, h),
                            onVerticalDragEnd: (_) => _onVerticalSwipeEnd(),
                          ),
                        ),
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.translucent,
                            onDoubleTap: () => _handleDoubleTapSeek(true),
                            onVerticalDragStart: (_) => _onVerticalSwipeStart(false),
                            onVerticalDragUpdate: (d) =>
                                _onVerticalSwipeUpdate(false, d.delta.dy, h),
                            onVerticalDragEnd: (_) => _onVerticalSwipeEnd(),
                          ),
                        ),
                      ],
                    ),

                  // ভিডিও ওপেন করার সাথে সাথে পেজে শুধু লক বাটন (পাশে ব্যাক ও সেটিংস)
                  if (!isInPip && !_isScreenLocked)
                    Positioned(
                      top: MediaQuery.of(context).padding.top + 10,
                      left: 12,
                      right: 12,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _OverlayIconButton(
                            icon: Icons.arrow_back,
                            tooltip: 'Back',
                            onPressed: _exitPlayerToHome,
                          ),
                          Row(
                            children: [
                              _OverlayIconButton(
                                icon: Icons.lock_open,
                                tooltip: 'Lock Screen',
                                onPressed: _toggleScreenLock,
                              ),
                              const SizedBox(width: 8),
                              _OverlayIconButton(
                                icon: Icons.settings,
                                tooltip: 'Video Settings',
                                onPressed: _openVideoSettingsSheet,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                  // ডাবল-ট্যাপ ±১০ সেকেন্ড ফিডব্যাক
                  if (!isInPip && !_isScreenLocked && _showSeekFeedback)
                    Positioned(
                      left: _seekForward ? null : 28,
                      right: _seekForward ? 28 : null,
                      top: 0,
                      bottom: 0,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.68),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _seekForward ? Icons.fast_forward : Icons.fast_rewind,
                                color: const Color(0xFF00F0FF),
                                size: 30,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _seekForward
                                    ? '+${_accumulatedSeekSeconds}s'
                                    : '-${_accumulatedSeekSeconds}s',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                  // ব্রাইটনেস / ভলিউম HUD ওভারলে
                  if (!isInPip && !_isScreenLocked && _hudMode != _HudMode.none)
                    Center(
                      child: Container(
                        width: 172,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.74),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  _hudMode == _HudMode.brightness
                                      ? Icons.brightness_6
                                      : (_hudPercent == 0 ? Icons.volume_off : Icons.volume_up),
                                  color: const Color(0xFF00F0FF),
                                  size: 22,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${_hudMode == _HudMode.brightness ? 'ব্রাইটনেস' : 'ভলিউম'} $_hudPercent%',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: _hudProgress.clamp(0.0, 1.0),
                                minHeight: 6,
                                color: const Color(0xFF00F0FF),
                                backgroundColor: Colors.white24,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  // লক অবস্থায় আনলক বাটন
                  if (_isScreenLocked && !isInPip)
                    Positioned.fill(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          setState(() => _showUnlockButton = !_showUnlockButton);
                          if (_showUnlockButton) _startUnlockAutoHide();
                        },
                        child: Align(
                          alignment: Alignment.topRight,
                          child: Padding(
                            padding: EdgeInsets.only(
                              top: MediaQuery.of(context).padding.top + 12,
                              right: 14,
                            ),
                            child: AnimatedOpacity(
                              opacity: _showUnlockButton ? 1.0 : 0.0,
                              duration: const Duration(milliseconds: 200),
                              child: IgnorePointer(
                                ignoring: !_showUnlockButton,
                                child: FilledButton.tonalIcon(
                                  onPressed: _toggleScreenLock,
                                  icon: const Icon(Icons.lock_open, size: 18),
                                  label: const Text('লক খুলুন'),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: Colors.black.withValues(alpha: 0.78),
                                    foregroundColor: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildUpdateBanner(ReleaseInfo release) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF28203E),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF00F0FF).withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'নতুন আপডেট: ${release.releaseName} (v${release.latestVersion})',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                ),
              ),
              if (!_isDownloadingApk)
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.grey, size: 18),
                  onPressed: () => setState(() => _availableRelease = null),
                ),
            ],
          ),
          Text(
            release.releaseNotes,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
          if (_isDownloadingApk) ...[
            const SizedBox(height: 8),
            Text(
              'APK ডাউনলোড হচ্ছে... ${(_downloadProgress * 100).round()}%',
              style: const TextStyle(color: Color(0xFF00F0FF), fontSize: 12),
            ),
            const SizedBox(height: 4),
            LinearProgressIndicator(
              value: _downloadProgress,
              color: const Color(0xFF00F0FF),
              backgroundColor: Colors.white24,
            ),
          ] else ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                onPressed: _downloadAndInstallApk,
                child: Text(_downloadedApkFile != null ? 'ইনস্টল করুন' : 'আপডেট করুন'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TopOptionCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _TopOptionCard({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? const Color(0xFF28203E) : const Color(0xFF24292E),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? const Color(0xFF00F0FF) : Colors.white12,
              width: selected ? 1.4 : 1.0,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                color: selected ? const Color(0xFF00F0FF) : Colors.white70,
                size: 22,
              ),
              const SizedBox(height: 5),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected ? Colors.white : Colors.white70,
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VideoListTile extends StatelessWidget {
  final VideoItem video;
  final VoidCallback onTap;

  const _VideoListTile({
    required this.video,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final metaParts = <String>[
      if (video.folderName.isNotEmpty) video.folderName,
      if (video.formattedDuration.isNotEmpty) video.formattedDuration,
    ];

    return Card(
      color: const Color(0xFF24292E),
      child: ListTile(
        leading: const Icon(Icons.play_circle_fill, color: Color(0xFF00F0FF), size: 32),
        title: Text(
          video.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500),
        ),
        subtitle: metaParts.isNotEmpty
            ? Text(
                metaParts.join(' • '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white60, fontSize: 12),
              )
            : null,
        onTap: onTap,
      ),
    );
  }
}

class _OverlayIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  const _OverlayIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.55),
      shape: const CircleBorder(),
      child: IconButton(
        icon: Icon(icon, color: Colors.white),
        tooltip: tooltip,
        onPressed: onPressed,
      ),
    );
  }
}
