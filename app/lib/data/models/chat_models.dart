import 'skill_item.dart';

class ChatMessage {
  final String id;
  final bool isUser;
  final String text;
  final bool isAlert;
  final List<SkillItem> attachedSkills;
  final DateTime timestamp;

  ChatMessage({
    required this.id,
    required this.isUser,
    required this.text,
    this.isAlert = false,
    this.attachedSkills = const [],
    required this.timestamp,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'isUser': isUser,
        'text': text,
        'isAlert': isAlert,
        if (attachedSkills.isNotEmpty)
          'attachedSkills': attachedSkills.take(6).map((s) => s.toJson()).toList(),
        'timestamp': timestamp.toIso8601String(),
      };

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
        id: json['id']?.toString() ?? '',
        isUser: json['isUser'] == true,
        text: json['text']?.toString() ?? '',
        isAlert: json['isAlert'] == true,
        attachedSkills: (json['attachedSkills'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(SkillItem.fromJson)
            .toList(),
        timestamp: DateTime.tryParse(json['timestamp']?.toString() ?? '') ?? DateTime.now(),
      );
}

class ChatSession {
  final String id;
  String title;
  final DateTime createdAt;
  DateTime updatedAt;
  final List<ChatMessage> messages;

  ChatSession({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
    required this.messages,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'messages': messages.map((m) => m.toJson()).toList(),
      };

  factory ChatSession.fromJson(Map<String, dynamic> json) {
    final msgs = (json['messages'] as List<dynamic>? ?? [])
        .map((m) => ChatMessage.fromJson(m as Map<String, dynamic>))
        .toList();
    return ChatSession(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? 'แชทใหม่',
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(json['updatedAt']?.toString() ?? '') ?? DateTime.now(),
      messages: msgs,
    );
  }
}

class ReminderRule {
  final String id;
  final String message;
  final DateTime dueAt;
  bool fired;
  bool ntfyScheduled;

  ReminderRule({
    required this.id,
    required this.message,
    required this.dueAt,
    this.fired = false,
    this.ntfyScheduled = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'message': message,
        'dueAt': dueAt.toIso8601String(),
        'fired': fired,
        'ntfyScheduled': ntfyScheduled,
      };

  factory ReminderRule.fromJson(Map<String, dynamic> json) => ReminderRule(
        id: json['id']?.toString() ?? '',
        message: json['message']?.toString() ?? '',
        dueAt: DateTime.tryParse(json['dueAt']?.toString() ?? '') ?? DateTime.now(),
        fired: json['fired'] == true,
        ntfyScheduled: json['ntfyScheduled'] == true,
      );
}

class WatchRule {
  final String id;
  final String category;
  final String categoryLabel;
  final double minScore;
  final int minStars;

  WatchRule({
    required this.id,
    required this.category,
    required this.categoryLabel,
    required this.minScore,
    this.minStars = 0,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'category': category,
        'categoryLabel': categoryLabel,
        'minScore': minScore,
        'minStars': minStars,
      };

  factory WatchRule.fromJson(Map<String, dynamic> json) => WatchRule(
        id: json['id']?.toString() ?? '',
        category: json['category']?.toString() ?? 'all',
        categoryLabel: json['categoryLabel']?.toString() ?? 'ทั้งหมด',
        minScore: (json['minScore'] as num?)?.toDouble() ?? 8.0,
        minStars: (json['minStars'] as num?)?.toInt() ?? 0,
      );
}
