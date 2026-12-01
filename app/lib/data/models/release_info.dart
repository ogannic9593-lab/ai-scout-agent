class ReleaseInfo {
  final String version;
  final String tagName;
  final String notes;
  final String htmlUrl;
  final String windowsZipUrl;
  final String androidApkUrl;
  final bool hasUpdate;

  const ReleaseInfo({
    required this.version,
    required this.tagName,
    required this.notes,
    required this.htmlUrl,
    this.windowsZipUrl = '',
    this.androidApkUrl = '',
    this.hasUpdate = false,
  });
}
