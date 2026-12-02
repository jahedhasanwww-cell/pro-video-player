import 'dart:io';

import 'package:photo_manager/photo_manager.dart';

import '../models/video_item.dart';

class DeviceVideoScanResult {
  final List<VideoItem> allVideos;
  final List<VideoFolderGroup> folders;
  final bool permissionDenied;

  const DeviceVideoScanResult({
    required this.allVideos,
    required this.folders,
    this.permissionDenied = false,
  });
}

class DeviceVideoService {
  static Future<DeviceVideoScanResult> scanDeviceVideos() async {
    final PermissionState state = await PhotoManager.requestPermissionExtend();
    if (!state.isAuth && !state.hasAccess) {
      return const DeviceVideoScanResult(
        allVideos: [],
        folders: [],
        permissionDenied: true,
      );
    }

    final List<AssetPathEntity> paths = await PhotoManager.getAssetPathList(
      type: RequestType.video,
      hasAll: true,
    );

    final Map<String, VideoItem> uniqueById = {};
    final Map<String, List<VideoItem>> folderMap = {};

    for (final path in paths) {
      if (path.isAll) continue;
      final count = await path.assetCountAsync;
      if (count <= 0) continue;

      final assets = await path.getAssetListRange(start: 0, end: count);
      final String albumName = path.name.trim().isEmpty ? 'Videos' : path.name.trim();

      for (final asset in assets) {
        final File? file = await asset.file;
        final String? filePath = file?.path;
        if (filePath == null || filePath.isEmpty) continue;

        final String title = (asset.title != null && asset.title!.trim().isNotEmpty)
            ? asset.title!.trim()
            : filePath.split(Platform.pathSeparator).last;

        final item = VideoItem(
          id: asset.id,
          title: title,
          uri: filePath,
          folderName: albumName,
          durationSeconds: asset.duration,
          isLocal: true,
        );

        uniqueById.putIfAbsent(asset.id, () => item);
        folderMap.putIfAbsent(albumName, () => []);
        if (!folderMap[albumName]!.any((v) => v.id == item.id)) {
          folderMap[albumName]!.add(item);
        }
      }
    }

    final allVideos = uniqueById.values.toList()
      ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));

    final folders = folderMap.entries
        .map((e) => VideoFolderGroup(folderName: e.key, videos: e.value))
        .toList()
      ..sort((a, b) => a.folderName.toLowerCase().compareTo(b.folderName.toLowerCase()));

    return DeviceVideoScanResult(
      allVideos: allVideos,
      folders: folders,
      permissionDenied: false,
    );
  }
}
