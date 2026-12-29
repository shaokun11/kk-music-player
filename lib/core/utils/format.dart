String formatDuration(Duration duration) {
  final total = duration.inSeconds;
  if (total.isNegative) return '00:00';
  final hours = total ~/ 3600;
  final minutes = (total % 3600) ~/ 60;
  final seconds = total % 60;
  final mm = minutes.toString().padLeft(2, '0');
  final ss = seconds.toString().padLeft(2, '0');
  return hours > 0 ? '$hours:$mm:$ss' : '$mm:$ss';
}

String formatTotalDuration(Duration duration) {
  final total = duration.inMinutes;
  if (total < 60) return '$total 分钟';
  final hours = total ~/ 60;
  final minutes = total % 60;
  return minutes == 0 ? '$hours 小时' : '$hours 小时 $minutes 分钟';
}

String formatFileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }
  return '${(bytes / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
}

String folderDisplayName(String path) {
  if (path.trim().isEmpty) return '未知文件夹';
  final clean = path.replaceAll('\\', '/');
  final parts = clean.split('/').where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return path;
  return parts.last;
}

String shortFolderLabel(String path) {
  if (path.trim().isEmpty) return '未知文件夹';
  final clean = path.replaceAll('\\', '/');
  final parts = clean.split('/').where((p) => p.isNotEmpty).toList();
  if (parts.length <= 2) return clean;
  return '.../${parts.sublist(parts.length - 2).join('/')}';
}

String formatCount(int count) => count.toString();
