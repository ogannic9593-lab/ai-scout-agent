class SkillDetails {
  final String whatItDoes;
  final String suitableFor;
  final String whenToUse;
  final String withoutVsWith;
  final String expectedResults;
  final String stepByStep;

  const SkillDetails({
    required this.whatItDoes,
    required this.suitableFor,
    required this.whenToUse,
    required this.withoutVsWith,
    required this.expectedResults,
    required this.stepByStep,
  });

  Map<String, dynamic> toJson() => {
        'what_it_does': whatItDoes,
        'suitable_for': suitableFor,
        'when_to_use': whenToUse,
        'without_vs_with': withoutVsWith,
        'expected_results': expectedResults,
        'step_by_step': stepByStep,
      };

  factory SkillDetails.fromJson(
    Map<String, dynamic>? json, {
    required String title,
    required String categoryLabel,
    required String platform,
    required String summary,
    required String benefits,
    required String howToUse,
    required bool isInstallable,
    required String installCommand,
  }) {
    final map = json ?? const <String, dynamic>{};
    String pick(String key, String fallback) {
      final v = map[key]?.toString().trim() ?? '';
      return v.isNotEmpty ? v : fallback;
    }

    final defaultWhat = summary.trim().isNotEmpty
        ? summary.trim()
        : 'สกิล/ความรู้หมวด$categoryLabel เรื่อง $title จาก $platform';
    final defaultSuitable =
        'เหมาะสำหรับสมาชิกชมรมและผู้พัฒนาที่ทำงานด้าน$categoryLabel หรือกำลังสร้างชิ้นงานที่เกี่ยวข้องกับ $title';
    final defaultWhen = isInstallable
        ? 'ควรเรียกใช้เมื่อเริ่มออกแบบ สร้างชิ้นงาน หรือแก้ปัญหาด้าน$categoryLabel เพื่อให้ AI เดินตามมาตรฐานชัดเจน'
        : 'ควรอ่านก่อนเริ่มวางโครงสร้างงานหรือเมื่อเจอปัญหาลักษณะเดียวกับ $title';
    final defaultVs = benefits.trim().isNotEmpty
        ? benefits.trim()
        : 'ตอนไม่ได้ใช้ AI อาจตอบแบบกว้างๆ แต่เมื่อใช้งานสกิล/แนวทางนี้จะช่วยให้ผลลัพธ์แม่นยำและตรงโจทย์มากขึ้น';
    final defaultResults =
        'ได้โครงสร้างงาน โค้ด หรือแนวทางด้าน$categoryLabel ที่เป็นระบบและลดเวลาปรับแก้ซ้ำ';
    final defaultSteps = howToUse.trim().isNotEmpty
        ? howToUse.trim()
        : (installCommand.isNotEmpty
            ? '1. กด "ติดตั้งลง Global (Windows)" หรือคัดลอกคำสั่ง `$installCommand`\n2. เปิดแชท AI แล้วสั่งงานโดยอ้างถึง $title'
            : '1. อ่านสรุปแต่ละหัวข้อในหน้าต่างรายละเอียดนี้\n2. กด "ถาม Chat AI เพิ่ม" เพื่อนำไปประยุกต์กับงานจริง');

    return SkillDetails(
      whatItDoes: pick('what_it_does', defaultWhat),
      suitableFor: pick('suitable_for', defaultSuitable),
      whenToUse: pick('when_to_use', defaultWhen),
      withoutVsWith: pick('without_vs_with', defaultVs),
      expectedResults: pick('expected_results', defaultResults),
      stepByStep: pick('step_by_step', defaultSteps),
    );
  }
}

class SkillItem {
  static const Set<String> kStarterPackSlugs = {
    'find-skills',
    'frontend-design',
    'brainstorming',
    'ui-ux-pro-max',
    'systematic-debugging',
    'webapp-testing',
    'mcp-builder',
    'canvas-design',
    'video',
    'remotion',
    'blender',
  };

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
  final bool isRemoteSearch;
  final String securityLevel; // 'safe' | 'caution' | 'blocked' | 'unscanned'
  final List<String> securityNotes;
  final String installCommand;
  final String installPrompt;
  final String summary;
  final String howToUse;
  final String benefits;
  final SkillDetails details;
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
    this.isRemoteSearch = false,
    this.securityLevel = 'unscanned',
    this.securityNotes = const [],
    this.installCommand = '',
    this.installPrompt = '',
    required this.summary,
    this.howToUse = '',
    this.benefits = '',
    SkillDetails? details,
    required this.tags,
    required this.createdAt,
  }) : details = details ??
            SkillDetails.fromJson(
              null,
              title: title,
              categoryLabel: categoryLabel,
              platform: platform,
              summary: summary,
              benefits: benefits,
              howToUse: howToUse,
              isInstallable: isInstallable,
              installCommand: installCommand,
            );

  bool get isStarterPack {
    final lowerTitle = title.toLowerCase().trim();
    if (kStarterPackSlugs.contains(lowerTitle)) return true;
    for (final slug in kStarterPackSlugs) {
      if (lowerTitle == slug || installCommand.toLowerCase().contains('--skill $slug')) {
        return true;
      }
    }
    return false;
  }

  String get skillSlug {
    final m = RegExp(r'--skill\s+([A-Za-z0-9_.-]+)').firstMatch(installCommand);
    if (m != null) return m.group(1)!;
    return title.trim();
  }

  static int _asInt(dynamic v, [int fallback = 0]) {
    if (v is num && v.isFinite) return v.toInt();
    return int.tryParse(v?.toString() ?? '') ?? fallback;
  }

  static double _asDouble(dynamic v, [double fallback = 7.5]) {
    if (v is num && v.isFinite) return v.toDouble();
    final parsed = double.tryParse(v?.toString() ?? '');
    return (parsed != null && parsed.isFinite) ? parsed : fallback;
  }

  factory SkillItem.fromJson(Map<String, dynamic> json) {
    final cmd = json['install_command']?.toString() ?? '';
    final url = json['url']?.toString() ?? '';
    final author = json['author']?.toString() ?? 'Unknown';
    var title = json['title']?.toString() ?? 'Untitled';
    if (!title.startsWith('http') && !title.contains(' ') && title.contains('/')) {
      final parts = title.split('/');
      if (parts.length == 2 &&
          (parts[0].toLowerCase() == author.toLowerCase() ||
              (json['repo_url']?.toString().toLowerCase().contains(title.toLowerCase()) ?? false))) {
        title = parts[1];
      }
    }
    final platform = json['platform']?.toString() ?? 'Web';
    final categoryLabel = json['category_label']?.toString() ?? 'อื่นๆ';
    final isInst = json['is_installable'] == true || cmd.isNotEmpty;
    final summary = json['summary']?.toString() ?? '';
    final howToUse = json['how_to_use']?.toString() ?? '';
    final benefits = json['benefits']?.toString() ?? '';
    final rawDetails = json['details'] is Map<String, dynamic>
        ? json['details'] as Map<String, dynamic>
        : null;

    final rawNotes = json['security_notes'];
    final notesList = (rawNotes is List)
        ? rawNotes.map((e) => e.toString()).where((s) => s.trim().isNotEmpty).toList()
        : const <String>[];
    final secLvl = (json['security_level'] ?? 'unscanned').toString().trim().toLowerCase();

    return SkillItem(
      id: json['id']?.toString() ?? '',
      title: title,
      platform: platform,
      author: author,
      url: url,
      repoUrl: json['repo_url']?.toString() ?? '',
      category: json['category']?.toString() ?? 'other',
      categoryLabel: categoryLabel,
      score: _asDouble(json['score'], 7.5),
      stars: _asInt(json['stars']),
      likes: _asInt(json['likes']),
      installs: _asInt(json['installs']),
      isOfficial: json['is_official'] == true,
      isInstallable: isInst,
      isRemoteSearch: json['is_remote_search'] == true,
      securityLevel: (secLvl == 'safe' || secLvl == 'caution' || secLvl == 'blocked') ? secLvl : 'unscanned',
      securityNotes: notesList,
      installCommand: cmd,
      installPrompt: json['install_prompt']?.toString() ??
          (cmd.isNotEmpty
              ? "ช่วยติดตั้งสกิล '$title' ลงในโฟลเดอร์ Global ของเครื่องให้หน่อย โดยรัน `$cmd`"
              : "ช่วยสรุปวิธีนำเทคนิคจาก $url ($title) มาประยุกต์ใช้หน่อย"),
      summary: summary,
      howToUse: howToUse,
      benefits: benefits,
      details: SkillDetails.fromJson(
        rawDetails,
        title: title,
        categoryLabel: categoryLabel,
        platform: platform,
        summary: summary,
        benefits: benefits,
        howToUse: howToUse,
        isInstallable: isInst,
        installCommand: cmd,
      ),
      tags: (json['tags'] is List)
          ? (json['tags'] as List<dynamic>).map((e) => e.toString()).toList()
          : const [],
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'platform': platform,
        'author': author,
        'url': url,
        'repo_url': repoUrl,
        'category': category,
        'category_label': categoryLabel,
        'score': score,
        'stars': stars,
        'likes': likes,
        'installs': installs,
        'is_official': isOfficial,
        'is_installable': isInstallable,
        'is_remote_search': isRemoteSearch,
        'security_level': securityLevel,
        'security_notes': securityNotes,
        'install_command': installCommand,
        'install_prompt': installPrompt,
        'summary': summary,
        'how_to_use': howToUse,
        'benefits': benefits,
        'details': details.toJson(),
        'tags': tags,
        'created_at': createdAt.toIso8601String(),
      };
}
