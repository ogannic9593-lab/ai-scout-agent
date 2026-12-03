const String kDefaultWorkerUrl = 'https://ai-scout-club.o-gan-nic9593.workers.dev';

class AppSettings {
  final String githubRepo;
  final String githubToken;
  final String firebaseProjectId;
  final String customFeedUrl;
  final String ntfyTopic;
  final String workerUrl;
  final String groqApiKey;
  final bool isDarkMode;
  final bool desktopNotificationsEnabled;

  const AppSettings({
    this.githubRepo = 'ogannic9593-lab/ai-scout-agent',
    this.githubToken = '',
    this.firebaseProjectId = '',
    this.customFeedUrl = '',
    this.ntfyTopic = 'aiscout-club-general',
    this.workerUrl = kDefaultWorkerUrl,
    this.groqApiKey = '',
    this.isDarkMode = false,
    this.desktopNotificationsEnabled = true,
  });

  AppSettings copyWith({
    String? githubRepo,
    String? githubToken,
    String? firebaseProjectId,
    String? customFeedUrl,
    String? ntfyTopic,
    String? workerUrl,
    String? groqApiKey,
    bool? isDarkMode,
    bool? desktopNotificationsEnabled,
  }) {
    return AppSettings(
      githubRepo: githubRepo ?? this.githubRepo,
      githubToken: githubToken ?? this.githubToken,
      firebaseProjectId: firebaseProjectId ?? this.firebaseProjectId,
      customFeedUrl: customFeedUrl ?? this.customFeedUrl,
      ntfyTopic: ntfyTopic ?? this.ntfyTopic,
      workerUrl: workerUrl ?? this.workerUrl,
      groqApiKey: groqApiKey ?? this.groqApiKey,
      isDarkMode: isDarkMode ?? this.isDarkMode,
      desktopNotificationsEnabled:
          desktopNotificationsEnabled ?? this.desktopNotificationsEnabled,
    );
  }
}
