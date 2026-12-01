class SkillItem {
  final String id;
  final String title;
  final String platform;
  final String author;
  final String url;
  final String repoUrl;
  final String category;
  final String categoryLabel;
  final double score;
  final int stars;
  final int likes;
  final int installs;
  final bool isOfficial;
  final bool isInstallable;
  final String installCommand;
  final String installPrompt;
  final String summary;
  final String howToUse;
  final String benefits;
  final List<String> tags;
  final DateTime createdAt;

  SkillItem({
    required this.id,
    required this.title,
    required this.platform,
    required this.author,
    required this.url,
    this.repoUrl = '',
    this.category = 'other',
    this.categoryLabel = 'อื่นๆ',
    required this.score,
    this.stars = 0,
    this.likes = 0,
    this.installs = 0,
    this.isOfficial = false,
    this.isInstallable = false,
    this.installCommand = '',
    this.installPrompt = '',
    required this.summary,
    this.howToUse = '',
    this.benefits = '',
    required this.tags,
    required this.createdAt,
  });

  factory SkillItem.fromJson(Map<String, dynamic> json) {
    final cmd = json['install_command']?.toString() ?? '';
    final url = json['url']?.toString() ?? '';
    final title = json['title']?.toString() ?? 'Untitled';
    return SkillItem(
      id: json['id']?.toString() ?? '',
      title: title,
      platform: json['platform']?.toString() ?? 'Web',
      author: json['author']?.toString() ?? 'Unknown',
      url: url,
      repoUrl: json['repo_url']?.toString() ?? '',
      category: json['category']?.toString() ?? 'other',
      categoryLabel: json['category_label']?.toString() ?? 'อื่นๆ',
      score: (json['score'] as num?)?.toDouble() ?? 7.5,
      stars: (json['stars'] as num?)?.toInt() ?? 0,
      likes: (json['likes'] as num?)?.toInt() ?? 0,
      installs: (json['installs'] as num?)?.toInt() ?? 0,
      isOfficial: json['is_official'] == true,
      isInstallable: json['is_installable'] == true || cmd.isNotEmpty,
      installCommand: cmd,
      installPrompt: json['install_prompt']?.toString() ??
          (cmd.isNotEmpty
              ? "ช่วยติดตั้งสกิล '$title' ลงในโฟลเดอร์ Global ของเครื่องให้หน่อย โดยรัน `$cmd`"
              : "ช่วยสรุปวิธีนำเทคนิคจาก $url ($title) มาประยุกต์ใช้หน่อย"),
      summary: json['summary']?.toString() ?? '',
      howToUse: json['how_to_use']?.toString() ?? '',
      benefits: json['benefits']?.toString() ?? '',
      tags: (json['tags'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}
