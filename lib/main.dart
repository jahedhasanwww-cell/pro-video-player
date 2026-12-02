import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'screens/animated_splash_screen.dart';
import 'screens/video_player_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();

  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  String versionName = '2.0.0';
  try {
    final info = await PackageInfo.fromPlatform();
    if (info.version.isNotEmpty) {
      versionName = info.version;
    }
  } catch (_) {}

  runApp(ProVideoPlayerApp(versionName: versionName));
}

class ProVideoPlayerApp extends StatefulWidget {
  final String versionName;

  const ProVideoPlayerApp({super.key, required this.versionName});

  @override
  State<ProVideoPlayerApp> createState() => _ProVideoPlayerAppState();
}

class _ProVideoPlayerAppState extends State<ProVideoPlayerApp> {
  bool _showSplash = true;
  bool _splashFinished = false;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Pro Video Player',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF1B1F22),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF00F0FF),
          secondary: Color(0xFFFF00E5),
          surface: Color(0xFF1B1F22),
        ),
      ),
      home: Stack(
        children: [
          VideoPlayerScreen(
            versionName: widget.versionName,
            splashFinished: _splashFinished,
          ),
          if (_showSplash)
            AnimatedSplashScreen(
              versionName: widget.versionName,
              onFinished: () {
                if (mounted) {
                  setState(() {
                    _showSplash = false;
                    _splashFinished = true;
                  });
                }
              },
            ),
        ],
      ),
    );
  }
}
