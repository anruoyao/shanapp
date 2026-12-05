/// App 更新信息（来自后台「app管理 - app版本」）。
class AppRelease {
  final String versionName;
  final String changelog;
  final String downloadUrl;
  final bool forceUpdate;

  const AppRelease({
    required this.versionName,
    required this.changelog,
    required this.downloadUrl,
    this.forceUpdate = false,
  });
}
