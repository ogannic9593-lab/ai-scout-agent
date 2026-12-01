class AppSettings {
  final String githubRepo;
  final String githubToken;
  final String firebaseProjectId;
  final String customFeedUrl;

  const AppSettings({
    this.githubRepo = 'ogannic9593-lab/ai-scout-agent',
    this.githubToken = '',
    this.firebaseProjectId = '',
    this.customFeedUrl = '',
  });

  bool get hasLiveSource =>
      firebaseProjectId.trim().isNotEmpty ||
      githubRepo.trim().isNotEmpty ||
      customFeedUrl.trim().isNotEmpty;

  AppSettings copyWith({
    String? githubRepo,
    String? githubToken,
    String? firebaseProjectId,
    String? customFeedUrl,
  }) {
    return AppSettings(
      githubRepo: githubRepo ?? this.githubRepo,
      githubToken: githubToken ?? this.githubToken,
      firebaseProjectId: firebaseProjectId ?? this.firebaseProjectId,
      customFeedUrl: customFeedUrl ?? this.customFeedUrl,
    );
  }
}
