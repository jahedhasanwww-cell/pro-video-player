import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';

class UpdateConfig {
  static const String githubOwner = 'jahedhasanwww-cell';
  static const String githubRepo = 'pro-video-player';

  static String get latestReleaseApiUrl =>
      'https://api.github.com/repos/$githubOwner/$githubRepo/releases/latest';

  static String get releasesPageUrl =>
      'https://github.com/$githubOwner/$githubRepo/releases';
}

class ReleaseInfo {
  final String latestVersion;
  final String releaseName;
  final String releaseNotes;
  final String? apkDownloadUrl;
  final String htmlUrl;

  const ReleaseInfo({
    required this.latestVersion,
    required this.releaseName,
    required this.releaseNotes,
    required this.apkDownloadUrl,
    required this.htmlUrl,
  });
}

class UpdateCheckResult {
  final ReleaseInfo? availableRelease;
  final String currentVersion;
  final String? errorMessage;

  const UpdateCheckResult._({
    this.availableRelease,
    required this.currentVersion,
    this.errorMessage,
  });

  factory UpdateCheckResult.updateAvailable(ReleaseInfo release, String currentVersion) =>
      UpdateCheckResult._(availableRelease: release, currentVersion: currentVersion);

  factory UpdateCheckResult.upToDate(String currentVersion) =>
      UpdateCheckResult._(currentVersion: currentVersion);

  factory UpdateCheckResult.error(String message, String currentVersion) =>
      UpdateCheckResult._(errorMessage: message, currentVersion: currentVersion);

  bool get hasUpdate => availableRelease != null;
}

class GitHubUpdaterService {
  static Future<String> getCurrentVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      return info.version;
    } catch (_) {
      return '2.0.0';
    }
  }

  static Future<UpdateCheckResult> checkForUpdate() async {
    final currentVersion = await getCurrentVersion();
    try {
      final response = await http.get(
        Uri.parse(UpdateConfig.latestReleaseApiUrl),
        headers: {
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'ProVideoPlayer-Flutter/$currentVersion',
        },
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 404) {
        return UpdateCheckResult.error(
          'GitHub-এ কোনো Release পাওয়া যায়নি (${UpdateConfig.githubOwner}/${UpdateConfig.githubRepo})।',
          currentVersion,
        );
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return UpdateCheckResult.error(
          'সার্ভার রেসপন্স এরর (কোড: ${response.statusCode})',
          currentVersion,
        );
      }

      final Map<String, dynamic> data = jsonDecode(response.body) as Map<String, dynamic>;
      final rawTag = (data['tag_name'] ?? '').toString().trim();
      final latestVersion = rawTag.replaceFirst(RegExp(r'^[vV]'), '');
      final releaseName = (data['name'] ?? rawTag).toString().trim();
      final releaseNotes = (data['body'] ?? 'নতুন ভার্সনের আপডেট পাওয়া গেছে।').toString();
      final htmlUrl = (data['html_url'] ?? UpdateConfig.releasesPageUrl).toString();

      String? apkUrl;
      final assets = data['assets'];
      if (assets is List) {
        for (final asset in assets) {
          if (asset is Map<String, dynamic>) {
            final name = (asset['name'] ?? '').toString();
            if (name.toLowerCase().endsWith('.apk')) {
              final url = (asset['browser_download_url'] ?? '').toString();
              if (url.isNotEmpty) {
                apkUrl = url;
                break;
              }
            }
          }
        }
      }

      if (latestVersion.isNotEmpty && _isNewerVersion(latestVersion, currentVersion)) {
        return UpdateCheckResult.updateAvailable(
          ReleaseInfo(
            latestVersion: latestVersion,
            releaseName: releaseName.isEmpty ? 'v$latestVersion' : releaseName,
            releaseNotes: releaseNotes,
            apkDownloadUrl: apkUrl,
            htmlUrl: htmlUrl,
          ),
          currentVersion,
        );
      }

      return UpdateCheckResult.upToDate(currentVersion);
    } catch (e) {
      debugPrint('Update check error: $e');
      return UpdateCheckResult.error(
        'আপডেট চেক করতে সমস্যা হয়েছে। ইন্টারনেট সংযোগ যাচাই করুন।',
        currentVersion,
      );
    }
  }

  static Future<File?> downloadApk({
    required String downloadUrl,
    required String version,
    required void Function(double progress) onProgress,
  }) async {
    final client = http.Client();
    try {
      final request = http.Request('GET', Uri.parse(downloadUrl));
      request.headers['User-Agent'] = 'ProVideoPlayer-Flutter/$version';
      final response = await client.send(request).timeout(const Duration(seconds: 30));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return null;
      }

      final dir = await getExternalStorageDirectory() ?? await getTemporaryDirectory();
      final updatesDir = Directory('${dir.path}/updates');
      if (!await updatesDir.exists()) {
        await updatesDir.create(recursive: true);
      }

      final file = File('${updatesDir.path}/pro-video-player-v$version.apk');
      if (await file.exists()) {
        await file.delete();
      }

      final sink = file.openWrite();
      final totalBytes = response.contentLength ?? -1;
      int received = 0;

      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (totalBytes > 0) {
          onProgress((received / totalBytes).clamp(0.0, 1.0));
        }
      }

      await sink.flush();
      await sink.close();
      onProgress(1.0);
      return file;
    } catch (e) {
      debugPrint('APK download error: $e');
      return null;
    } finally {
      client.close();
    }
  }

  static Future<void> installApk(File apkFile) async {
    if (Platform.isAndroid) {
      final status = await Permission.requestInstallPackages.status;
      if (!status.isGranted) {
        final result = await Permission.requestInstallPackages.request();
        if (!result.isGranted) {
          await openAppSettings();
          return;
        }
      }
    }
    await OpenFilex.open(apkFile.path);
  }

  static Future<void> openReleaseInBrowser(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  static bool _isNewerVersion(String remote, String current) {
    final rParts = _parseVersionParts(remote);
    final cParts = _parseVersionParts(current);
    final len = rParts.length > cParts.length ? rParts.length : cParts.length;
    for (int i = 0; i < len; i++) {
      final r = i < rParts.length ? rParts[i] : 0;
      final c = i < cParts.length ? cParts[i] : 0;
      if (r > c) return true;
      if (r < c) return false;
    }
    return false;
  }

  static List<int> _parseVersionParts(String version) {
    return version
        .split('+')
        .first
        .split('.')
        .map((part) => int.tryParse(part.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
        .toList();
  }
}
