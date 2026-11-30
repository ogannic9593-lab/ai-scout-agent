class SkillItem {
  final String id;
  final String title;
  final String platform;
  final String author;
  final String url;
  final double score;
  final String summary;
  final List<String> tags;
  final DateTime createdAt;

  SkillItem({
    required this.id,
    required this.title,
    required this.platform,
    required this.author,
    required this.url,
    required this.score,
    required this.summary,
    required this.tags,
    required this.createdAt,
  });

  factory SkillItem.fromJson(Map<String, dynamic> json) {
    return SkillItem(
      id: json['id'] ?? '',
      title: json['title'] ?? 'Untitled',
      platform: json['platform'] ?? 'Web',
      author: json['author'] ?? 'Unknown',
      url: json['url'] ?? '',
      score: (json['score'] as num?)?.toDouble() ?? 7.0,
      summary: json['summary'] ?? '',
      tags: (json['tags'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
      createdAt: json['created_at'] != null 
          ? DateTime.tryParse(json['created_at']) ?? DateTime.now() 
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'platform': platform,
      'author': author,
      'url': url,
      'score': score,
      'summary': summary,
      'tags': tags,
      'created_at': createdAt.toIso8601String(),
    };
  }
}
