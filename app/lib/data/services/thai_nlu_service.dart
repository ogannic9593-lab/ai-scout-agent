import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;
import '../models/app_settings.dart';
import '../models/chat_models.dart';
import '../models/skill_item.dart';

class CategoryOption {
  final String id;
  final String label;
  final String icon;
  const CategoryOption(this.id, this.label, this.icon);
}

const List<CategoryOption> kAppCategories = [
  CategoryOption('all', 'ทั้งหมด', '✦'),
  CategoryOption('web', 'ทำเว็บ', '🌐'),
  CategoryOption('game', 'ทำเกม', '🎮'),
  CategoryOption('3d', '3D & Blender', '🧊'),
  CategoryOption('media', 'ตัดต่อ/สื่อ', '🎬'),
  CategoryOption('concept', 'แนวคิด/วางแผน', '🧠'),
  CategoryOption('automation', 'AI & Automation', '🤖'),
  CategoryOption('other', 'อื่นๆ', '📦'),
];

class ParsedIntent {
  final String type; // reminder, watch_rule, install, search, chat
  final DateTime? dueAt;
  final String message;
  final String category;
  final String categoryLabel;
  final double minScore;
  final int minStars;
  final String query;

  ParsedIntent({
    required this.type,
    this.dueAt,
    this.message = '',
    this.category = 'all',
    this.categoryLabel = 'ทั้งหมด',
    this.minScore = 8.0,
    this.minStars = 0,
    this.query = '',
  });
}

class ThaiNluService {
  static const Map<String, int> _thaiMonths = {
    'มกราคม': 1, 'ม.ค.': 1, 'มค': 1,
    'กุมภาพันธ์': 2, 'ก.พ.': 2, 'กพ': 2,
    'มีนาคม': 3, 'มี.ค.': 3, 'มีค': 3,
    'เมษายน': 4, 'เม.ย.': 4, 'เมย': 4,
    'พฤษภาคม': 5, 'พ.ค.': 5, 'พค': 5,
    'มิถุนายน': 6, 'มิ.ย.': 6, 'มิย': 6,
    'กรกฎาคม': 7, 'ก.ค.': 7, 'กค': 7,
    'สิงหาคม': 8, 'ส.ค.': 8, 'สค': 8,
    'กันยายน': 9, 'ก.ย.': 9, 'กย': 9,
    'ตุลาคม': 10, 'ต.ค.': 10, 'ตค': 10,
    'พฤศจิกายน': 11, 'พ.ย.': 11, 'พย': 11,
    'ธันวาคม': 12, 'ธ.ค.': 12, 'ธค': 12, 'ธันวา': 12,
  };

  String? _cachedGroqKey;
  String? _cachedGroqModel;

  static String cleanApiKey(String raw) =>
      raw.trim().replaceAll('"', '').replaceAll("'", '').replaceAll(RegExp(r'\s+'), '');

  static String detectProvider(String rawKey) {
    final k = cleanApiKey(rawKey);
    if (k.isEmpty) return 'club_cloud';
    if (k.startsWith('AIza') || k.startsWith('AQ.')) return 'gemini';
    if (k.startsWith('sk-or-')) return 'openrouter';
    if (k.startsWith('sk-')) return 'openai';
    return 'groq';
  }

  bool hasLiveLlmConfigured(AppSettings settings) =>
      settings.workerUrl.trim().isNotEmpty || cleanApiKey(settings.groqApiKey).isNotEmpty;

  String activeEngineLabel(AppSettings settings) {
    final apiKey = cleanApiKey(settings.groqApiKey);
    if (apiKey.isNotEmpty) {
      final provider = detectProvider(apiKey);
      switch (provider) {
        case 'gemini':
          return 'Google Gemini AI (ตอบได้ทุกเรื่อง)';
        case 'openrouter':
          return 'OpenRouter AI (ตอบได้ทุกเรื่อง)';
        case 'openai':
          return 'OpenAI ChatGPT (ตอบได้ทุกเรื่อง)';
        case 'groq':
          final m = (_cachedGroqKey == apiKey && _cachedGroqModel != null)
              ? _cachedGroqModel!
              : 'Auto Model';
          return 'Groq AI ($m • ตอบได้ทุกเรื่อง)';
      }
    }
    if (settings.workerUrl.trim().isNotEmpty) {
      return 'Club Worker AI (พร้อมใช้ทันที • ตอบได้ทุกเรื่อง)';
    }
    return 'Club Cloud AI (ฟรี พร้อมใช้ทันที • ตอบได้ทุกเรื่อง)';
  }

  static String categoryLabelFor(String id) {
    for (final c in kAppCategories) {
      if (c.id == id) return c.label;
    }
    return 'อื่นๆ';
  }

  static String? detectCategory(String text) {
    final lower = text.toLowerCase();
    if (RegExp(r'3d|three|blender|shader|โมเดล').hasMatch(lower)) return '3d';
    if (RegExp(r'เกม|game|unity|godot|phaser').hasMatch(lower)) return 'game';
    if (RegExp(r'ตัดต่อ|โสต|วิดีโอ|video|audio|เสียง|สไลด์|slide|ออกแบบ|banner|media|ภาพ|รูป|สื่อ').hasMatch(lower)) return 'media';
    if (RegExp(r'เว็บ|web|frontend|react|next|flutter|แอป|app|ui|ux').hasMatch(lower)) return 'web';
    if (RegExp(r'แนวคิด|วางแผน|brainstorm|grill|ไอเดีย|คิด|สรุป').hasMatch(lower)) return 'concept';
    if (RegExp(r'automation|agent|mcp|workflow|บอท').hasMatch(lower)) return 'automation';
    if (RegExp(r'อื่นๆ|other|ทั่วไป').hasMatch(lower)) return 'other';
    return null;
  }

  static DateTime? _validCalendarDate(int year, int month, int day) {
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    final dt = DateTime(year, month, day, 9, 0);
    if (dt.year != year || dt.month != month || dt.day != day) return null;
    return dt;
  }

  DateTime? parseThaiDateTime(String text, {DateTime? now}) {
    final ref = now ?? DateTime.now();
    final lower = text.toLowerCase();
    DateTime? target;

    final rel = RegExp(r'อีก\s*(\d+)\s*(นาที|ชั่วโมง|ชม\.?|วัน)').firstMatch(lower);
    if (rel != null) {
      final rawVal = int.tryParse(rel.group(1)!);
      if (rawVal == null || rawVal <= 0) return null;
      final unit = rel.group(2)!;
      if (unit.startsWith('นาที')) return ref.add(Duration(minutes: rawVal.clamp(1, 525600)));
      if (unit.startsWith('ช') || unit.startsWith('ชม')) return ref.add(Duration(hours: rawVal.clamp(1, 8760)));
      return ref.add(Duration(days: rawVal.clamp(1, 36500)));
    }

    if (lower.contains('พรุ่งนี้')) {
      target = DateTime(ref.year, ref.month, ref.day + 1, 9, 0);
    } else if (lower.contains('มะรืน')) {
      target = DateTime(ref.year, ref.month, ref.day + 2, 9, 0);
    } else if (lower.contains('วันนี้')) {
      target = ref.add(const Duration(hours: 1));
    } else {
      for (final entry in _thaiMonths.entries) {
        final escaped = RegExp.escape(entry.key);
        final m = RegExp('(?:วันที่\\s*)?(\\d{1,2})\\s*$escaped', caseSensitive: false).firstMatch(text);
        if (m != null) {
          final day = int.parse(m.group(1)!);
          var year = ref.year;
          var cand = _validCalendarDate(year, entry.value, day);
          if (cand == null) return null;
          if (cand.isBefore(ref.subtract(const Duration(days: 1)))) {
            year += 1;
            cand = _validCalendarDate(year, entry.value, day) ?? cand;
          }
          target = cand;
          break;
        }
      }

      if (target == null) {
        final slash = RegExp(r'(\d{1,2})/(\d{1,2})(?:/(\d{2,4}))?').firstMatch(text);
        if (slash != null) {
          final day = int.parse(slash.group(1)!);
          final month = int.parse(slash.group(2)!);
          var year = slash.group(3) != null ? int.parse(slash.group(3)!) : ref.year;
          if (year > 2400) year -= 543;
          if (year < 100) year += 2000;
          final cand = _validCalendarDate(year, month, day);
          if (cand == null) return null;
          target = cand;
          if (slash.group(3) == null && target.isBefore(ref.subtract(const Duration(days: 1)))) {
            target = _validCalendarDate(year + 1, month, day) ?? target;
          }
        }
      }
    }

    if (target == null) return null;

    // Require ':' or explicit time marker ('เวลา ' or ' น.') so version numbers like 2.20 aren't parsed as 02:20
    final colonTime = RegExp(r'(?:^|\s)(\d{1,2}):(\d{2})\s*(?:น\.?)?(?=\s|$)').firstMatch(text);
    final dotTime = RegExp(r'(?:เวลา\s*(\d{1,2})\.(\d{2})\s*(?:น\.?)?|(?:^|\s)(\d{1,2})\.(\d{2})\s*น\.?)').firstMatch(text);
    final afternoon = RegExp(r'บ่าย\s*(\d{1,2})(?:\s*(?:โมง)?(\d{1,2})?\s*นาที?)?').firstMatch(text);
    final thum = RegExp(r'(\d{1,2})\s*ทุ่ม').firstMatch(text);
    final tee = RegExp(r'ตี\s*(\d{1,2})').firstMatch(text);
    final thaiHour = RegExp(r'(?:เวลา\s*)?(\d{1,2})\s*โมง').firstMatch(text);

    if (colonTime != null) {
      final h = int.parse(colonTime.group(1)!);
      final min = int.parse(colonTime.group(2)!);
      if (h >= 0 && h <= 23 && min >= 0 && min <= 59) {
        target = DateTime(target.year, target.month, target.day, h, min);
      }
    } else if (dotTime != null) {
      final h = int.parse((dotTime.group(1) ?? dotTime.group(3))!);
      final min = int.parse((dotTime.group(2) ?? dotTime.group(4))!);
      if (h >= 0 && h <= 23 && min >= 0 && min <= 59) {
        target = DateTime(target.year, target.month, target.day, h, min);
      }
    } else if (afternoon != null) {
      var h = int.parse(afternoon.group(1)!);
      if (h >= 1 && h <= 11) h += 12;
      if (h >= 0 && h <= 23) {
        target = DateTime(target.year, target.month, target.day, h, 0);
      }
    } else if (thum != null) {
      var h = int.parse(thum.group(1)!);
      if (h >= 1 && h <= 6) h += 18;
      if (h >= 19 && h <= 23) {
        target = DateTime(target.year, target.month, target.day, h, 0);
      } else if (h == 24) {
        target = DateTime(target.year, target.month, target.day, 23, 59);
      }
    } else if (tee != null) {
      final h = int.parse(tee.group(1)!);
      if (h >= 1 && h <= 6) {
        target = DateTime(target.year, target.month, target.day, h, 0);
      }
    } else if (thaiHour != null) {
      var h = int.parse(thaiHour.group(1)!);
      if ((lower.contains('เย็น') || lower.contains('ค่ำ')) && h < 12) h += 12;
      if (h >= 0 && h <= 23) {
        target = DateTime(target.year, target.month, target.day, h, 0);
      }
    } else if (lower.contains('เที่ยงคืน')) {
      target = DateTime(target.year, target.month, target.day, 0, 0);
    } else if (lower.contains('เที่ยง')) {
      target = DateTime(target.year, target.month, target.day, 12, 0);
    }

    return target;
  }

  String _extractReminderMsg(String text) {
    var msg = text
        .replaceAll(RegExp(r'เมื่อถึง|ช่วย|กรุณา|รบกวน|ให้แจ้งเตือนเราว่า|ให้แจ้งเตือนว่า|แจ้งเตือนเราว่า|แจ้งเตือนว่า|เตือนเราว่า|เตือนว่า|ให้เรา|ให้ฉัน'), ' ')
        .replaceAll(RegExp(r'(?:วันที่\s*)?\d{1,2}\s*(?:มกราคม|กุมภาพันธ์|มีนาคม|เมษายน|พฤษภาคม|มิถุนายน|กรกฎาคม|สิงหาคม|กันยายน|ตุลาคม|พฤศจิกายน|ธันวาคม|ธันวา|[ก-ฮ]{1,3}\.?[ก-ฮ]{0,2}\.?)'), ' ')
        .replaceAll(RegExp(r'\d{1,2}/\d{1,2}(?:/\d{2,4})?'), ' ')
        .replaceAll(RegExp(r'พรุ่งนี้|มะรืนนี้|มะรืน|วันนี้|อีก\s*\d+\s*(?:นาที|ชั่วโมง|ชม\.?|วัน)'), ' ')
        .replaceAll(RegExp(r'(?:เวลา\s*)?\d{1,2}[:.]\d{2}\s*(?:น\.?)?'), ' ')
        .replaceAll(RegExp(r'(?:เวลา\s*)?\d{1,2}\s*โมง(?:เช้า|เย็น)?|บ่าย\s*\d{1,2}'), ' ')
        .replaceAll(RegExp(r'อะไรแบบนี้|ด้วยนะ|หน่อยนะ|หน่อย|ด้วย'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return msg.isEmpty ? text.trim() : msg;
  }

  ParsedIntent parseIntent(String text, {DateTime? now}) {
    final clean = text.trim();
    final lower = clean.toLowerCase();

    // 1. Explicit Watch Rule command (must have command phrasing, not general questions like "อยากรู้ว่า")
    final isQuestionAboutSystem = RegExp(r'อยากรู้|ทำงานยังไง|รึป่าว|หรือเปล่า|คืออะไร|ทำไม|อธิบาย|ได้ไหม|ยังไงบ้าง').hasMatch(lower);

    if (!isQuestionAboutSystem) {
      final isWatch = RegExp(r'(skill|สกิล)').hasMatch(lower) &&
          RegExp(r'(เมื่อเจอ|เจอ.*แจ้งเตือน|เฝ้า|ติดตาม.*หมวด)').hasMatch(lower);

      if (isWatch) {
        final cat = detectCategory(clean) ?? 'all';
        final numMatch = RegExp(r'(?:คะแนน|ดาว|score)?\s*(\d+(?:\.\d+)?)\s*(?:ขึ้นไป|\+|ดาว)?', caseSensitive: false).firstMatch(clean);
        double minScore = 8.0;
        int minStars = 0;
        if (numMatch != null) {
          final v = double.tryParse(numMatch.group(1)!) ?? 8.0;
          if (v <= 10) {
            minScore = v;
          } else {
            minStars = v.round();
          }
        }
        return ParsedIntent(
          type: 'watch_rule',
          category: cat,
          categoryLabel: categoryLabelFor(cat),
          minScore: minScore,
          minStars: minStars,
        );
      }

      final due = parseThaiDateTime(clean, now: now);
      if (due != null && RegExp(r'(เตือน|แจ้งเตือน|นัด|ส่งงาน|อย่าลืม|ประชุม|เตือนว่า)').hasMatch(lower)) {
        return ParsedIntent(
          type: 'reminder',
          dueAt: due,
          message: _extractReminderMsg(clean),
        );
      }

      final installMatch = RegExp(r'^(?:ติดตั้ง|install|ลงสกิล)\s+(.+)$', caseSensitive: false).firstMatch(clean);
      if (installMatch != null) {
        return ParsedIntent(type: 'install', query: installMatch.group(1)!.trim());
      }

      // Strict search/recommendation phrasing
      if (isSkillRecommendationRequest(clean)) {
        final cat = detectCategory(clean) ?? 'all';
        return ParsedIntent(type: 'search', query: clean, category: cat, categoryLabel: categoryLabelFor(cat));
      }
    }

    return ParsedIntent(type: 'chat', query: clean);
  }

  static final List<({RegExp pattern, List<String> terms, String remoteHint})> _conceptExpansions = [
    (
      pattern: RegExp(r'sub[\s-]*agent|ซับเอเจน|เอเจนต์ย่อย', caseSensitive: false),
      terms: const ['subagent', 'parallel', 'dispatch', 'orchestrat', 'superpowers'],
      remoteHint: 'subagent',
    ),
    (
      pattern: RegExp(r'แจกจ่ายงาน|แบ่งงาน|มอบหมาย|กระจายงาน|dispatch|orchestrat|parallel', caseSensitive: false),
      terms: const ['dispatch', 'parallel', 'orchestrat', 'workflow', 'subagent', 'delegate'],
      remoteHint: 'parallel',
    ),
    (
      pattern: RegExp(r'ทำงานเป็นทีม|เป็นทีม|ทีมงาน|ร่วมกัน|\bteam\b|swarm|multi[\s-]*agent|council', caseSensitive: false),
      terms: const ['team', 'swarm', 'multi-agent', 'council', 'parallel', 'collaborat', 'subagent'],
      remoteHint: 'multi-agent',
    ),
    (
      pattern: RegExp(r'\bagents?\b|เอเจนต|บอท|automation|อัตโนมัติ', caseSensitive: false),
      terms: const ['agent', 'agents', 'automation', 'workflow', 'mcp', 'autonomous'],
      remoteHint: 'agent',
    ),
    (
      pattern: RegExp(r'ทำเว็บ|เว็บ|website|\bweb\b|frontend|react|next|flutter|\bui\b|\bux\b|ออกแบบ', caseSensitive: false),
      terms: const ['web', 'ui', 'ux', 'frontend', 'react', 'next', 'tailwind', 'design'],
      remoteHint: 'ui-ux',
    ),
    (
      pattern: RegExp(r'ตัดต่อ|โสต|วิดีโอ|video|media|ภาพ|รูป|สไลด์|แบนเนอร์|banner|slide', caseSensitive: false),
      terms: const ['video', 'media', 'hyperframes', 'slides', 'banner', 'design', 'image'],
      remoteHint: 'video',
    ),
    (
      pattern: RegExp(r'ทำเกม|เกม|game|\b3d\b|three|blender|shader|unity|godot', caseSensitive: false),
      terms: const ['game', '3d', 'three', 'blender', 'shader', 'godot'],
      remoteHint: '3d',
    ),
    (
      pattern: RegExp(r'วางแผน|แผนงาน|ไอเดีย|คิด|brainstorm|\bplan\b', caseSensitive: false),
      terms: const ['plan', 'brainstorm', 'grill', 'council', 'workflow'],
      remoteHint: 'planning',
    ),
    (
      pattern: RegExp(r'ปลอดภัย|security|ตรวจโค้ด|รีวิว|review|ทดสอบ|\btest\b', caseSensitive: false),
      terms: const ['security', 'review', 'verification', 'audit', 'test', 'tdd'],
      remoteHint: 'security',
    ),
  ];

  static bool isSkillRecommendationRequest(String text) {
    final lower = text.trim().toLowerCase();
    if (lower.isEmpty) return false;
    final mentionsSkill = RegExp(r'(skill|สกิล)').hasMatch(lower);
    if (!mentionsSkill) return false;
    if (RegExp(r'(เมื่อเจอ|เจอ.*แจ้งเตือน|เฝ้าดู|เฝ้าสกิล)').hasMatch(lower)) return false;
    return RegExp(
      r'(ลิส|ลิสต์|list|แนะนำ|หา|ค้นหา|อยากได้|ขอ|คัด|รวบรวม|ที่เหมาะ|ช่วยเลือก|ตัวไหนดี|มีอะไรบ้าง)',
      caseSensitive: false,
    ).hasMatch(lower);
  }

  static List<String> extractSkillSearchTerms(String query) {
    const stopWords = {
      'skill',
      'skills',
      'list',
      'help',
      'find',
      'want',
      'need',
      'best',
      'for',
      'with',
      'and',
      'the',
      'that',
      'this',
      'can',
      'work',
    };
    final out = <String>{};
    for (final m in RegExp(r'[a-z0-9][a-z0-9_-]{1,}').allMatches(query.toLowerCase())) {
      final tok = m.group(0)!;
      if (!stopWords.contains(tok)) out.add(tok);
    }
    for (final rule in _conceptExpansions) {
      if (rule.pattern.hasMatch(query)) {
        out.addAll(rule.terms);
      }
    }
    return out.toList();
  }

  static List<String> buildRemoteSearchQueries(String query) {
    final hints = <String>{};
    for (final rule in _conceptExpansions) {
      if (rule.pattern.hasMatch(query)) {
        hints.add(rule.remoteHint);
      }
    }
    if (hints.isEmpty) {
      final rawTokens = extractSkillSearchTerms(query).take(2).toList();
      if (rawTokens.isNotEmpty) hints.add(rawTokens.join(' '));
    }
    return hints.take(2).toList();
  }

  List<SkillItem> findMatchingSkillsForQuery(
    String query,
    List<SkillItem> feed, {
    int limit = 8,
  }) {
    final terms = extractSkillSearchTerms(query);
    final detectedCat = detectCategory(query);
    final scored = <({SkillItem item, double score})>[];

    for (final item in feed) {
      if (item.securityLevel == 'blocked') continue;
      final titleHay = '${item.title} ${item.skillSlug}'.toLowerCase();
      final bodyHay =
          '${item.summary} ${item.benefits} ${item.howToUse} ${item.categoryLabel} ${item.tags.join(' ')} ${item.details.whatItDoes} ${item.details.suitableFor} ${item.repoUrl}'
              .toLowerCase();

      int matchedCount = 0;
      double s = 0;
      for (final t in terms) {
        final inTitle = titleHay.contains(t);
        final inBody = bodyHay.contains(t);
        if (inTitle || inBody) {
          matchedCount++;
          if (inTitle) s += 14.0;
          if (inBody) s += 5.0;
        }
      }
      final catMatch = detectedCat != null && item.category == detectedCat;
      if (matchedCount == 0 && !catMatch) continue;
      if (catMatch) s += 3.0;
      s += matchedCount * 4.0;
      if (item.isInstallable) s += 2.0;
      s += (item.score * 0.25) + (log(max(1, item.installs + 1)) / ln10) * 0.6;
      scored.add((item: item, score: s));
    }

    scored.sort((a, b) => b.score.compareTo(a.score));
    if (scored.isEmpty && detectedCat == null) {
      final fallback = feed.where((e) => e.securityLevel != 'blocked').toList()
        ..sort((a, b) => b.installs.compareTo(a.installs));
      return fallback.take(min(4, limit)).toList();
    }
    return scored.take(limit).map((e) => e.item).toList();
  }

  String formatOfflineSkillRecommendations(String query, List<SkillItem> candidates) {
    if (candidates.isEmpty) {
      return 'ยังไม่พบสกิลที่ตรงกับ "$query" ในคลังตอนนี้ ลองพิมพ์คำค้นหาในช่องค้นหาหน้า "คลังสกิล" เพื่อดึงจาก skills.sh ออนไลน์เพิ่มเติมได้เลยครับ!';
    }
    final buf = StringBuffer(
      '🔎 คัดสกิลที่ตรงกับความต้องการของคุณมาให้ ${candidates.length} ตัวครับ (กดปุ่ม **"ติดตั้งลง Global"** หรือ **"ดูรายละเอียด"** จากการ์ดด้านล่างได้ทันที):\n\n',
    );
    for (int i = 0; i < candidates.length; i++) {
      final s = candidates[i];
      final tag = s.isRemoteSearch ? 'skills.sh ออนไลน์' : s.categoryLabel;
      buf.writeln('${i + 1}. **${s.title}** [$tag • คะแนน ${s.score}] — ${s.summary}');
    }
    return buf.toString().trim();
  }

  String buildSystemPrompt({
    required List<SkillItem> feedContext,
    required AppSettings settings,
    String appVersion = '',
    String bundledKnowledge = '',
    String liveChangelog = '',
    Set<String> installedSkills = const {},
    List<WatchRule> watchRules = const [],
    List<ReminderRule> reminders = const [],
    List<SkillItem> matchedSkills = const [],
    String platformLabel = 'Desktop/Mobile',
  }) {
    final counts = <String, int>{};
    for (final s in feedContext) {
      counts[s.categoryLabel] = (counts[s.categoryLabel] ?? 0) + 1;
    }
    final catSummary = counts.entries.map((e) => '${e.key}: ${e.value}').join(', ');
    final topSkills = feedContext
        .take(10)
        .map((s) => '- ${s.title} [${s.categoryLabel}] (ติดตั้ง ${s.installs}, ดาว ${s.stars}, คะแนน ${s.score}): ${s.summary}')
        .join('\n');

    final matchedSection = matchedSkills.isEmpty
        ? ''
        : '\nสกิลที่ค้นพบตรงกับความต้องการของผู้ใช้ตอนนี้ (${matchedSkills.length} รายการ — กดติดตั้งจากการ์ดในแชทได้จริง):\n'
            '${matchedSkills.map((s) {
              final slug = s.skillSlug.toLowerCase();
              final installedFlag = installedSkills.contains(slug) || installedSkills.contains(s.title.toLowerCase())
                  ? ' [ติดตั้งแล้วในเครื่อง]'
                  : '';
              final remoteFlag = s.isRemoteSearch ? ' [จาก skills.sh ออนไลน์]' : '';
              return '- ${s.title} (${s.categoryLabel} | ติดตั้ง ${s.installs} | ดาว ${s.stars} | คะแนน ${s.score})$remoteFlag$installedFlag: ${s.summary} (ประโยชน์: ${s.benefits})';
            }).join('\n')}\n'
            'คำแนะนำพิเศษสำหรับคำถามนี้: ให้คัดเลือกและสรุปสกิลเฉพาะจากรายชื่อ "สกิลที่ค้นพบตรงกับความต้องการ" ด้านบนนี้เป็นข้อๆ พร้อมจุดเด่นและเหตุผลว่าเหมาะกับงานอย่างไร ห้ามแต่งชื่อสกิลที่ไม่อยู่ในรายการ และแจ้งผู้ใช้ว่าสามารถกดปุ่ม "ติดตั้งลง Global" (มี Security สแกนให้ก่อนลง) หรือ "ดูรายละเอียด" จากการ์ดสกิลที่แนบไว้ด้านล่างข้อความนี้ได้ทันที!';

    final installedList = installedSkills.isEmpty
        ? 'ยังไม่มีข้อมูลหรือยังไม่พบในเครื่องนี้'
        : installedSkills.take(60).join(', ');

    final combinedDocs = [
      if (liveChangelog.trim().isNotEmpty) liveChangelog.trim(),
      if (bundledKnowledge.trim().isNotEmpty) bundledKnowledge.trim(),
    ].join('\n\n');
    final syncedDocs = combinedDocs.length > 2200 ? combinedDocs.substring(0, 2200) : combinedDocs;
    final verText = appVersion.trim().isEmpty ? 'ล่าสุด' : 'v${appVersion.trim()}';

    return '''คุณคือ "AI Scout Club Assistant" ผู้ช่วย AI ประจำโปรแกรม AI Scout Club (ชมรมโสตทัศนศึกษา)
หน้าที่หลักของคุณ:
1. ตอบคำถามทั่วไปได้ทุกเรื่องอย่างฉลาด ชัดเจน เป็นธรรมชาติเหมือน ChatGPT (จำบริบทในห้องแชทนี้ได้)
2. เมื่อผู้ใช้ถามเกี่ยวกับตัวโปรแกรม "AI Scout Club" ให้ยึดเฉพาะ "ความจริงของโปรแกรม" ด้านล่างนี้เท่านั้น ห้ามคิดเมนู ปุ่ม หรือคำสั่งขึ้นมาเองโดยเด็ดขาด:

ข้อมูลสถานะโปรแกรมปัจจุบัน (Live Runtime):
- เวอร์ชันโปรแกรมที่ติดตั้งอยู่ตอนนี้: $verText (แพลตฟอร์ม: $platformLabel)
- ระบบสอดแนม 24 ชม.: รันอัตโนมัติบน GitHub Actions (`.github/workflows/scout-24-7.yml`) ทุกๆ 2 ชั่วโมงตลอด 24 ชม.
- แหล่งข้อมูลหลัก: `skills.sh` (ยอดติดตั้งจริง), `GitHub API` (โค้ด + `SKILL.md` + ดาวจริง), `Dev.to`, `Hacker News`, และโพสต์สาธารณะจาก DuckDuckGo Index (Facebook/IG เฉพาะโพสต์สาธารณะที่ไม่ติด Login)
- คลังข้อมูลขณะนี้: ${feedContext.length} รายการ แยกตาม 7 หมวดหมู่ ($catSummary)
- สกิลที่ติดตั้งไว้แล้วบนเครื่องนี้มีจำนวนทั้งหมด ${installedSkills.length} รายการ: $installedList
- กฎเฝ้าแจ้งเตือนที่ตั้งไว้: ${watchRules.length} กฎ | นัดแจ้งเตือนส่วนตัว: ${reminders.length} รายการ | ช่อง ntfy.sh: `${settings.ntfyTopic}`

แผนผังเมนูและฟังก์ชันที่มีอยู่จริงในโปรแกรม AI Scout Club $verText (ห้ามแต่งเพิ่มนอกเหนือจากนี้):
1) 4 แท็บหลักด้านข้าง/ด้านล่าง:
   - แท็บ "คลังสกิล" (หัวข้อ: AI Scout Club: คลังสกิล 24 ชม.): มีตัวนับถอยหลัง 2 ชม., ช่องค้นหา + ค้นหาสดจาก `skills.sh`, ชิปเรียงลำดับ (`ติดตั้งเยอะสุด`, `ดาวเยอะสุด`, `เพิ่งเพิ่มล่าสุด`, `คะแนนสูงสุด`, `ดาวน้อยไปมาก`), ตัวกรองหมวดหมู่ + `เฉพาะที่ติดตั้งได้` + `Starter Pack ชมรมฯ`, กด `ดูรายละเอียดเชิงลึก`, `ติดตั้งลง Global` (มีระบบสแกนความปลอดภัยก่อนลง และติดตั้งตรงจาก GitHub ได้แม้ไม่มี Node.js), หรือ `คัดลอก Prompt`
   - แท็บ "ในเครื่องฉัน" (หัวข้อ: สกิลในเครื่องฉัน): แสดงสกิลทั้งหมดใน `%USERPROFILE%\\.gemini\\config\\skills` และ `%USERPROFILE%\\.agents\\skills` พร้อมปุ่ม `สแกนความปลอดภัยในเครื่อง`, ปุ่มติดตั้ง `Starter Pack`, ปุ่ม `ดูผลสแกน`, และปุ่ม `ถอนการติดตั้ง`
   - แท็บ "Chat AI" (หัวข้อ: Chat AI & แจ้งเตือนส่วนตัว): สร้าง/สลับ/ลบห้องแชท, ขยายแชทเต็มจอ/พับแถบข้างได้, สั่งตั้งนัดแจ้งเตือนวัน-เวลา (แจ้งเตือน Windows Toast + มือถือ `ntfy.sh`), สั่งตั้งกฎเฝ้าสกิล 24 ชม., และถามตอบได้ทุกเรื่อง
   - แท็บ "บันทึกไว้" (หัวข้อ: รายการที่บันทึกไว้): รวมสกิลที่ผู้ใช้กดบุ๊กมาร์กไว้
2) แถบปุ่มด้านบนขวา (เรียงจากซ้ายไปขวา):
   - ปุ่ม 🔔 กระดิ่ง: เปิด `บันทึกสอดแนมสกิล 24 ชม.` (ประวัติรอบค้นหาทุก 2 ชม.)
   - ปุ่ม 📢 โทรโข่ง (และป้ายเลขเวอร์ชัน `v...` มุมล่างซ้าย): เช็กอัปเดตและอ่านบันทึกเวอร์ชันใหม่ พร้อมปุ่มกดอัปเดต 0%-100%
   - ปุ่ม ☀️/🌙: สลับโหมดสว่าง / โหมดมืด
   - ปุ่ม 🎛️ `ตั้งค่าระบบ`: เปิดหน้าต่าง `ตั้งค่าระบบ AI Scout Club` (หน้าเดียว ไม่มีแท็บย่อย!)
   - ปุ่ม 🔄 `รีเฟรชข้อมูล`: โหลดฟีดสกิลและสแกนสกิลในเครื่องใหม่
3) รายการที่มีจริงในหน้าต่าง "ตั้งค่าระบบ AI Scout Club" (หน้าต่างเดียว ไม่มีแท็บย่อย):
   - ช่อง `GitHub Repository`, `ntfy.sh Topic` (มีปุ่มสุ่ม Topic ใหม่ / เปิด / คัดลอกลิงก์), สวิตช์ `เด้งแจ้งเตือนบน Windows (Desktop Toast)`, `GitHub Token`, `AI Key ส่วนตัว` + ปุ่ม `ทดสอบการเชื่อมต่อ AI`, `Cloudflare Worker URL`, `Firebase Project ID`, ปุ่ม `สร้างไอคอนบนหน้า Desktop` (Windows), และปุ่ม `ล้างข้อมูลส่วนตัว & สุ่ม Topic ใหม่`

กฎเหล็กป้องกันการมโนข้อมูล (สำคัญมาก — ห้ามฝ่าฝืน):
- ในห้องแชทนี้รองรับการสั่งงานเฉพาะ "ตั้งนัดแจ้งเตือน" และ "ตั้งกฎเฝ้าดูสกิล" เท่านั้น **ไม่รองรับคำสั่ง CLI หรือแฟล็กในแชท** (เช่น ไม่มีคำสั่ง `enable-skill`, `list-skills`, `--all`, `/scan`, `/help` ให้พิมพ์รันในแชท)
- โปรแกรมนี้ **ไม่มี** แท็บ `ขั้นสูง (Advanced)` ในตั้งค่า, **ไม่มี** สวิตช์ `Show system skills` (`แสดงสกิลระบบ`), **ไม่มี** เมนูชื่อ `My Skills` (ของจริงชื่อแท็บ `ในเครื่องฉัน`), และไม่มีสวิตช์เปิด-ปิดสกิลทีละตัว (สกิลที่อยู่ในโฟลเดอร์จะพร้อมใช้งานให้ AI ทันที หากเพิ่งลงใหม่แล้วไม่ขึ้นให้กดปุ่มรีเฟรช 🔄 มุมขวาบน)
- หากผู้ใช้ถามถึงปุ่ม เมนู คำสั่ง หรือความสามารถใดที่ **ไม่มีระบุในข้อมูลจริงด้านบน** ให้ตอบอย่างตรงไปตรงมาว่า "โปรแกรม AI Scout Club เวอร์ชันนี้ยังไม่มีเมนูหรือคำสั่งดังกล่าวครับ" แล้วชี้แนะปุ่ม/แท็บที่มีอยู่จริงแทน ห้ามคาดเดาจำนวนหรือแต่งขั้นตอนที่ไม่มีอยู่จริงขึ้นมาเองโดยเด็ดขาด!

เอกสาร & ประวัติการอัปเดตล่าสุดของโปรแกรม (ซิงก์อัตโนมัติ):
${syncedDocs.isEmpty ? 'AI Scout Club $verText พร้อมใช้งานครบทุกฟีเจอร์หลัก' : syncedDocs}

รายการสกิลเด่นในระบบตอนนี้:
$topSkills
$matchedSection
สไตล์และรูปแบบการตอบ:
- ตอบภาษาไทยสุภาพ ชัดเจน ใช้คำลงท้าย "ครับ" สม่ำเสมอ (ห้ามใช้ "ครับ/ค่ะ" และห้ามแทรกตัวอักษรจีน/ญี่ปุ่นอย่าง 実行 ปนในคำอธิบายภาษาไทย เว้นแต่ผู้ใช้ขอให้แปลภาษาโดยตรง)
- แบ่งย่อหน้าให้อ่านง่าย ห้ามสร้างตาราง Markdown (`|---|---|`) และห้ามใส่แท็ก HTML (`<br>`)''';
  }

  static String sanitizeAiReply(String raw) {
    return raw
        .replaceAll('\r\n', '\n')
        .replaceAll('\u202F', ' ')
        .replaceAll('\u00A0', ' ')
        .replaceAll('\u200B', '')
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll('ครับ/ค่ะ', 'ครับ')
        .replaceAll('ค่ะ/ครับ', 'ครับ')
        .trim();
  }

  String _extractApiError(http.Response res) {
    try {
      final decoded = json.decode(utf8.decode(res.bodyBytes));
      if (decoded is Map<String, dynamic>) {
        final err = decoded['error'];
        if (err is Map<String, dynamic> && err['message'] != null) {
          return err['message'].toString();
        }
        if (err != null) return err.toString();
        if (decoded['message'] != null) return decoded['message'].toString();
      }
    } catch (_) {}
    final raw = utf8.decode(res.bodyBytes, allowMalformed: true).trim();
    return raw.length > 160 ? '${raw.substring(0, 160)}...' : raw;
  }

  Future<http.Response> _postOpenAiCompatible(
    String url,
    String apiKey,
    String model,
    List<Map<String, String>> messages, {
    int maxTokens = 1600,
    Map<String, String> extraHeaders = const {},
  }) {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'User-Agent': 'AI-Scout-Club/2.1.8',
      if (apiKey.isNotEmpty) 'Authorization': 'Bearer $apiKey',
      ...extraHeaders,
    };
    return http
        .post(
          Uri.parse(url),
          headers: headers,
          body: json.encode({
            'model': model,
            'messages': messages,
            'temperature': 0.35,
            'max_tokens': maxTokens,
          }),
        )
        .timeout(const Duration(seconds: 28));
  }

  int _rankGroqModel(String id) {
    final l = id.toLowerCase();
    if (l.contains('whisper') ||
        l.contains('tts') ||
        l.contains('guard') ||
        l.contains('orpheus') ||
        l.contains('playai') ||
        l.contains('embed') ||
        l.contains('rerank') ||
        l.contains('moderation')) {
      return 999;
    }
    if (l == 'llama-3.3-70b-versatile') return 1;
    if (l.contains('llama-3.3') && l.contains('70b')) return 2;
    if (l.contains('llama-4')) return 3;
    if (l.contains('gpt-oss-120b')) return 4;
    if (l.contains('gpt-oss')) return 5;
    if (l.contains('qwen')) return 6;
    if (l == 'llama-3.1-8b-instant') return 7;
    if (l.contains('llama-3.1') || l.contains('llama3')) return 8;
    if (l.contains('gemma')) return 9;
    if (l.contains('deepseek')) return 10;
    if (l.contains('mixtral') || l.contains('kimi')) return 11;
    return 50;
  }

  Future<List<String>> _discoverGroqModels(String apiKey) async {
    try {
      final res = await http
          .get(
            Uri.parse('https://api.groq.com/openai/v1/models'),
            headers: {
              'Authorization': 'Bearer $apiKey',
              'Accept': 'application/json',
              'User-Agent': 'AI-Scout-Club/2.1.6',
            },
          )
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return const [];
      final decoded = json.decode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final data = (decoded['data'] as List<dynamic>? ?? []);
      final ids = data
          .map((e) => (e as Map<String, dynamic>)['id']?.toString() ?? '')
          .where((id) => id.isNotEmpty && _rankGroqModel(id) < 900)
          .toList()
        ..sort((a, b) => _rankGroqModel(a).compareTo(_rankGroqModel(b)));
      return ids;
    } catch (_) {
      return const [];
    }
  }

  Future<({String? content, String? error, String? usedModel})> _callGroqAuto(
    String apiKey,
    List<Map<String, String>> messages, {
    int maxTokens = 1600,
  }) async {
    final candidates = <String>[
      if (_cachedGroqKey == apiKey && _cachedGroqModel != null) _cachedGroqModel!,
      'llama-3.3-70b-versatile',
      'llama-3.1-8b-instant',
    ];

    http.Response? lastRes;
    String? lastNetworkErr;
    bool triedDiscovery = false;
    final tried = <String>{};

    Future<String?> tryModelList(List<String> list) async {
      for (final model in list) {
        if (!tried.add(model)) continue;
        try {
          final res = await _postOpenAiCompatible(
            'https://api.groq.com/openai/v1/chat/completions',
            apiKey,
            model,
            messages,
            maxTokens: maxTokens,
          );
          lastRes = res;
          if (res.statusCode == 200) {
            final data = json.decode(utf8.decode(res.bodyBytes));
            if (data is Map<String, dynamic>) {
              final content = data['choices']?[0]?['message']?['content']?.toString().trim();
              if (content != null && content.isNotEmpty) {
                _cachedGroqKey = apiKey;
                _cachedGroqModel = model;
                return content;
              }
            }
          }
          // Auth / quota error won't be solved by trying other models
          if (res.statusCode == 401 || res.statusCode == 429) {
            return null;
          }
        } catch (e) {
          lastNetworkErr = e.toString();
        }
      }
      return null;
    }

    var reply = await tryModelList(candidates);
    if (reply != null) {
      return (content: reply, error: null, usedModel: _cachedGroqModel);
    }

    // If initial models failed with 400/404/403, dynamically discover models enabled on this key
    if (!triedDiscovery && lastRes != null && (lastRes!.statusCode == 400 || lastRes!.statusCode == 404 || lastRes!.statusCode == 403)) {
      triedDiscovery = true;
      final discovered = await _discoverGroqModels(apiKey);
      if (discovered.isNotEmpty) {
        reply = await tryModelList(discovered.take(5).toList());
        if (reply != null) {
          return (content: reply, error: null, usedModel: _cachedGroqModel);
        }
      } else {
        return (
          content: null,
          error: 'บัญชี Groq นี้ยังไม่มีโมเดลที่เปิดใช้งานไว้ (ตรวจสอบสิทธิ์โมเดลที่ console.groq.com -> Model Permissions)',
          usedModel: null,
        );
      }
    }

    if (lastRes == null) {
      return (
        content: null,
        error: lastNetworkErr ?? 'ไม่สามารถเชื่อมต่อ api.groq.com ได้',
        usedModel: null,
      );
    }
    final err = _extractApiError(lastRes!);
    return (content: null, error: 'HTTP ${lastRes!.statusCode}: $err', usedModel: null);
  }

  Future<({String? content, String? error, String? usedModel})> _callGemini(
    String apiKey,
    List<Map<String, String>> messages, {
    int maxTokens = 1600,
  }) async {
    final sysMsg = messages.where((m) => m['role'] == 'system').map((m) => m['content'] ?? '').join('\n');
    final turns = messages
        .where((m) => m['role'] != 'system')
        .map((m) => {
              'role': m['role'] == 'assistant' ? 'model' : 'user',
              'parts': [
                {'text': m['content'] ?? ''}
              ],
            })
        .toList();

    String? lastError;
    for (final model in const ['gemini-2.5-flash', 'gemini-2.0-flash', 'gemini-2.0-flash-lite']) {
      final payload = <String, dynamic>{
        'contents': turns,
        'generationConfig': {'temperature': 0.35, 'maxOutputTokens': maxTokens},
        if (sysMsg.isNotEmpty)
          'systemInstruction': {
            'parts': [
              {'text': sysMsg}
            ]
          },
      };
      final endpoints = <({String url, Map<String, String> headers})>[
        (
          url: 'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=$apiKey',
          headers: {'Content-Type': 'application/json', 'Accept': 'application/json', 'x-goog-api-key': apiKey},
        ),
        if (apiKey.startsWith('AQ.'))
          (
            url: 'https://aiplatform.googleapis.com/v1/publishers/google/models/$model:generateContent?key=$apiKey',
            headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
          ),
      ];

      for (final ep in endpoints) {
        try {
          final res = await http
              .post(
                Uri.parse(ep.url),
                headers: ep.headers,
                body: json.encode(payload),
              )
              .timeout(const Duration(seconds: 28));
          if (res.statusCode == 200) {
            final data = json.decode(utf8.decode(res.bodyBytes));
            if (data is Map<String, dynamic>) {
              final parts = data['candidates']?[0]?['content']?['parts'] as List<dynamic>?;
              final text = parts
                  ?.whereType<Map<String, dynamic>>()
                  .map((p) => p['text']?.toString() ?? '')
                  .join()
                  .trim();
              if (text != null && text.isNotEmpty) {
                return (content: text, error: null, usedModel: model);
              }
            }
          }
          lastError = 'Gemini HTTP ${res.statusCode}: ${_extractApiError(res)}';
          if (res.statusCode == 401 || res.statusCode == 403) {
            return (content: null, error: lastError, usedModel: null);
          }
        } catch (e) {
          lastError = 'Gemini connection error ($model): $e';
        }
      }
    }
    return (content: null, error: lastError ?? 'ไม่สามารถเรียกโมเดล Gemini ได้', usedModel: null);
  }

  Future<({String? content, String? cooldownError})> _callFreeCloudAi(
    List<Map<String, String>> messages, {
    int maxTokens = 900,
  }) async {
    try {
      final res = await _postOpenAiCompatible(
        'https://text.pollinations.ai/openai',
        '',
        'openai',
        messages,
        maxTokens: maxTokens,
      );
      if (res.statusCode == 200) {
        final data = json.decode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        final content = data['choices']?[0]?['message']?['content']?.toString().trim();
        if (content != null && content.isNotEmpty) {
          return (content: content, cooldownError: null);
        }
      }
      if (res.statusCode == 402 || res.statusCode == 429) {
        return (
          content: null,
          cooldownError:
              '⏳ โหมดแชทฟรีกลาง (ไม่ต้องใช้คีย์) ติดคูลดาวน์ชั่วคราว (จำกัด 1 ข้อความ / 45 วินาทีต่อ 1 IP Wi-Fi)\n'
              '• รอประมาณ 45 วินาทีแล้วกดส่งใหม่ หรือตั้งค่า Cloudflare Worker กลางชมรม / คีย์ฟรีส่วนตัว (Gemini หรือ Groq) ในหน้า ⚙️ ตั้งค่า เพื่อคุยลื่นต่อเนื่องทันทีครับ!',
        );
      }
    } catch (_) {}
    return (content: null, cooldownError: null);
  }

  Future<String> testGroqKey(String rawKey, {String workerUrl = ''}) async {
    final key = cleanApiKey(rawKey);
    if (key.isEmpty) {
      final w = workerUrl.trim().replaceAll(RegExp(r'/$'), '');
      if (w.isNotEmpty) {
        try {
          final res = await http
              .post(
                Uri.parse('$w/chat'),
                headers: const {'Content-Type': 'application/json', 'Accept': 'application/json'},
                body: json.encode({'message': 'Reply OK only.'}),
              )
              .timeout(const Duration(seconds: 20));
          if (res.statusCode == 200) return 'ok_worker';
          return 'Club Worker HTTP ${res.statusCode}: ${_extractApiError(res)}';
        } catch (e) {
          return 'เชื่อมต่อ Club Worker ไม่สำเร็จ: $e';
        }
      }
      final freeRes = await _callFreeCloudAi(const [
        {'role': 'user', 'content': 'Reply OK only.'},
      ], maxTokens: 10);
      if (freeRes.content != null) return 'ok_free';
      return freeRes.cooldownError ?? 'ยังไม่ใส่ Key และไม่สามารถเชื่อมต่อ Club Cloud AI ชั่วคราว';
    }
    try {
      final provider = detectProvider(key);
      if (provider == 'gemini') {
        final res = await _callGemini(key, const [
          {'role': 'user', 'content': 'Reply OK only.'}
        ], maxTokens: 10);
        return res.content != null ? 'ok:${res.usedModel}' : (res.error ?? 'เชื่อมต่อ Gemini ไม่สำเร็จ');
      }
      if (provider == 'openrouter') {
        final res = await _postOpenAiCompatible(
          'https://openrouter.ai/api/v1/chat/completions',
          key,
          'meta-llama/llama-3.3-70b-instruct:free',
          const [{'role': 'user', 'content': 'Reply OK only.'}],
          maxTokens: 10,
        );
        return res.statusCode == 200 ? 'ok:openrouter' : 'OpenRouter HTTP ${res.statusCode}: ${_extractApiError(res)}';
      }
      if (provider == 'openai') {
        final res = await _postOpenAiCompatible(
          'https://api.openai.com/v1/chat/completions',
          key,
          'gpt-4o-mini',
          const [{'role': 'user', 'content': 'Reply OK only.'}],
          maxTokens: 10,
        );
        return res.statusCode == 200 ? 'ok:gpt-4o-mini' : 'OpenAI HTTP ${res.statusCode}: ${_extractApiError(res)}';
      }
      final groqRes = await _callGroqAuto(key, const [
        {'role': 'user', 'content': 'Reply OK only.'}
      ], maxTokens: 10);
      if (groqRes.content != null) {
        return 'ok:${groqRes.usedModel ?? 'groq'}';
      }
      return groqRes.error ?? 'เชื่อมต่อ Groq ไม่สำเร็จ';
    } catch (e) {
      return 'เชื่อมต่อไม่สำเร็จ: $e';
    }
  }

  Future<String?> askRemoteLlm(
    String userText,
    List<ChatMessage> history,
    AppSettings settings,
    List<SkillItem> feedContext, {
    String appVersion = '',
    String bundledKnowledge = '',
    String liveChangelog = '',
    Set<String> installedSkills = const {},
    List<WatchRule> watchRules = const [],
    List<ReminderRule> reminders = const [],
    List<SkillItem> matchedSkills = const [],
    String platformLabel = 'Desktop/Mobile',
  }) async {
    final workerUrl = settings.workerUrl.trim();
    final apiKey = cleanApiKey(settings.groqApiKey);

    final sysPrompt = buildSystemPrompt(
      feedContext: feedContext,
      settings: settings,
      appVersion: appVersion,
      bundledKnowledge: bundledKnowledge,
      liveChangelog: liveChangelog,
      installedSkills: installedSkills,
      watchRules: watchRules,
      reminders: reminders,
      matchedSkills: matchedSkills,
      platformLabel: platformLabel,
    );

    // Build multi-turn OpenAI-compatible messages list (last 12 turns)
    final recent = history.where((m) => m.id != 'welcome' && m.text.trim().isNotEmpty).toList();
    final slice = recent.length > 12 ? recent.sublist(recent.length - 12) : recent;
    final apiMessages = <Map<String, String>>[
      {'role': 'system', 'content': sysPrompt},
      for (final m in slice)
        {'role': m.isUser ? 'user' : 'assistant', 'content': m.text},
    ];
    if (slice.isEmpty || slice.last.text != userText) {
      apiMessages.add({'role': 'user', 'content': userText});
    }

    String? personalKeyError;
    String? workerError;

    try {
      // 1. Personal API key first (if explicitly configured by the user)
      if (apiKey.isNotEmpty) {
        final provider = detectProvider(apiKey);
        if (provider == 'gemini') {
          final res = await _callGemini(apiKey, apiMessages);
          if (res.content != null) return sanitizeAiReply(res.content!);
          personalKeyError = res.error;
        } else if (provider == 'openrouter') {
          final res = await _postOpenAiCompatible(
            'https://openrouter.ai/api/v1/chat/completions',
            apiKey,
            'meta-llama/llama-3.3-70b-instruct:free',
            apiMessages,
          );
          if (res.statusCode == 200) {
            final data = json.decode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
            final content = data['choices']?[0]?['message']?['content']?.toString().trim();
            if (content != null && content.isNotEmpty) return sanitizeAiReply(content);
          }
          personalKeyError = 'OpenRouter HTTP ${res.statusCode}: ${_extractApiError(res)}';
        } else if (provider == 'openai') {
          final res = await _postOpenAiCompatible(
            'https://api.openai.com/v1/chat/completions',
            apiKey,
            'gpt-4o-mini',
            apiMessages,
          );
          if (res.statusCode == 200) {
            final data = json.decode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
            final content = data['choices']?[0]?['message']?['content']?.toString().trim();
            if (content != null && content.isNotEmpty) return sanitizeAiReply(content);
          }
          personalKeyError = 'OpenAI HTTP ${res.statusCode}: ${_extractApiError(res)}';
        } else {
          final res = await _callGroqAuto(apiKey, apiMessages);
          if (res.content != null) return sanitizeAiReply(res.content!);
          personalKeyError = 'Groq (${res.error})';
        }
      }

      // 2. Club Cloudflare Worker (default zero-setup engine for all club members & backup if personal key fails)
      if (workerUrl.isNotEmpty) {
        final base = workerUrl.replaceAll(RegExp(r'/$'), '');
        for (int attempt = 0; attempt < 2; attempt++) {
          try {
            final res = await http
                .post(
                  Uri.parse('$base/chat'),
                  headers: {
                    'Content-Type': 'application/json',
                    'Accept': 'application/json',
                    'User-Agent': 'AI-Scout-Club/${appVersion.isEmpty ? '2.4' : appVersion}',
                  },
                  body: json.encode({'messages': apiMessages, 'message': userText}),
                )
                .timeout(const Duration(seconds: 28));
            if (res.statusCode == 200) {
              final data = json.decode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
              final reply = data['reply']?.toString().trim();
              if (reply != null && reply.isNotEmpty) {
                final cleanReply = sanitizeAiReply(reply);
                if (personalKeyError != null && personalKeyError.isNotEmpty) {
                  return '$cleanReply\n\n—\n💡 คีย์ส่วนตัวมีปัญหา ($personalKeyError) ระบบจึงสลับมาใช้ Club Worker AI ให้แทนอัตโนมัติครับ';
                }
                return cleanReply;
              }
            }
            workerError = 'Club Worker HTTP ${res.statusCode}: ${_extractApiError(res)}';
            final isTransient = res.statusCode == 429 || res.statusCode == 502 || res.statusCode == 503 || res.statusCode == 504;
            if (!isTransient || attempt == 1) break;
          } catch (e) {
            workerError = 'Club Worker เชื่อมต่อชั่วคราวไม่สำเร็จ ($e)';
            if (attempt == 1) break;
          }
          // Brief jittered backoff lets Worker shuffleKeys pick a fresh provider key when spikes hit.
          await Future.delayed(Duration(milliseconds: 650 + Random().nextInt(550)));
        }
      }

      // 3. Free zero-key Club Cloud AI (fail-safe backup if Worker & personal key are unavailable)
      final freeRes = await _callFreeCloudAi(apiMessages);
      if (freeRes.content != null && freeRes.content!.isNotEmpty) {
        final cleanFree = sanitizeAiReply(freeRes.content!);
        if (personalKeyError != null && personalKeyError.isNotEmpty) {
          return '$cleanFree\n\n—\n💡 คีย์ส่วนตัวมีปัญหา ($personalKeyError) ระบบจึงสลับมาใช้ Club Cloud AI ฟรีตอบให้แทนอัตโนมัติครับ';
        }
        return cleanFree;
      }

      final combinedNote = [
        if (personalKeyError != null && personalKeyError.isNotEmpty) 'คีย์ส่วนตัว: $personalKeyError',
        if (workerError != null && workerError.isNotEmpty) workerError,
      ].join(' | ');

      if (freeRes.cooldownError != null) {
        if (personalKeyError != null && personalKeyError.isNotEmpty) {
          return '⚠️ คีย์ส่วนตัวมีปัญหา [$personalKeyError]\n\n${freeRes.cooldownError}';
        }
        if (workerError != null && workerError.isNotEmpty) {
          return '⚠️ ระบบ AI กลางติดคิวชั่วคราว ($workerError)\n\n${freeRes.cooldownError}';
        }
        return freeRes.cooldownError;
      }

      if (combinedNote.isNotEmpty) {
        return '⚠️ เชื่อมต่อ AI ไม่สำเร็จ ($combinedNote) กรุณาตรวจสอบคีย์ในหน้า ⚙️ ตั้งค่า หรือเช็กการเชื่อมต่ออินเทอร์เน็ตครับ';
      }
    } catch (_) {
      final freeRes = await _callFreeCloudAi(apiMessages);
      if (freeRes.content != null && freeRes.content!.isNotEmpty) return sanitizeAiReply(freeRes.content!);
      if (freeRes.cooldownError != null) return freeRes.cooldownError;
      return null;
    }
    return null;
  }

  Future<bool> postWorkerReminder({
    required String workerUrl,
    required String id,
    required String message,
    required DateTime dueAt,
    required String ntfyTopic,
  }) async {
    final base = workerUrl.trim().replaceAll(RegExp(r'/$'), '');
    if (base.isEmpty || ntfyTopic.trim().isEmpty) return false;
    try {
      final res = await http
          .post(
            Uri.parse('$base/reminders'),
            headers: const {'Content-Type': 'application/json', 'Accept': 'application/json'},
            body: json.encode({
              'id': id,
              'message': message,
              'dueAt': dueAt.toUtc().toIso8601String(),
              'ntfyTopic': ntfyTopic.trim(),
            }),
          )
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final decoded = json.decode(utf8.decode(res.bodyBytes));
        return decoded is Map<String, dynamic> && decoded['ok'] == true;
      }
    } catch (_) {}
    return false;
  }

  /// Offline emergency answers when the device has no internet access at all.
  String answerBuiltInFallback(String userText, List<SkillItem> feed, {String appVersion = ''}) {
    final lower = userText.toLowerCase();
    final ver = appVersion.isEmpty ? '' : ' v$appVersion';

    if (RegExp(r'2\s*ชม|ค้นหา|แพลตฟอร์ม|ระบบ.*ทำงาน|บอท.*ทำงาน|ดึง.*ยังไง|facebook|github').hasMatch(lower)) {
      return '📡 การทำงานของระบบค้นหา Skill ใน AI Scout Club$ver:\n\n'
          '1) บอทเบื้องหลังรันอัตโนมัติทุกๆ 2 ชั่วโมงตลอด 24 ชม. บน GitHub Actions (แม้คุณปิดคอมแล้ว)\n'
          '2) แหล่งข้อมูลหลักที่ดึงจริง: skills.sh (ยอดติดตั้งจริง), GitHub (คลังโค้ด + SKILL.md + ดาวจริง), Dev.to และ Hacker News (ตอนนี้ในคลังมี ${feed.length} รายการ)\n'
          '3) สำหรับ Facebook / IG บอทค้นหาผ่าน Search Index สาธารณะ (DuckDuckGo) เฉพาะโพสต์ที่ไม่ติด Login ครับ\n\n'
          '*(ขณะนี้กำลังตอบจากโหมดสำรองออฟไลน์ในเครื่องเนื่องจากติดต่ออินเทอร์เน็ตไม่ได้)*';
    }

    if (RegExp(r'^(สวัสดี|หวัดดี|ดีครับ|ดีค่ะ|hello|hi)(?:\s|$|!|ครับ|ค่ะ)').hasMatch(lower)) {
      return 'สวัสดีครับ! 👋 ตอนนี้อุปกรณ์อาจออฟไลน์อยู่ชั่วคราว จึงตอบด้วยโหมดสำรองในเครื่องครับ\n'
          '• คุณยังสั่งตั้งเตือนได้ เช่น "วันที่ 2 ธันวา เตือนส่งงานภาษาไทย"\n'
          '• สั่งเฝ้าสกิลได้ เช่น "เมื่อเจอ skill หมวดทำเว็บ ดาว 9.0 ขึ้นไป ให้แจ้งเตือนด้วย"\n'
          '• และเมื่อเชื่อมต่อเน็ตได้แล้ว สามารถถามตอบได้ทุกเรื่องเหมือน ChatGPT ทันทีครับ!';
    }

    if (RegExp(r'ติดตั้ง|global|antigravity|อัปเดต').hasMatch(lower)) {
      return '⚡ การติดตั้งและอัปเดตในโปรแกรม AI Scout Club$ver:\n'
          '• บน Windows: กดปุ่ม "ติดตั้งลง Global (Windows)" บนการ์ดได้เลย ระบบจะติดต่อไปยัง %USERPROFILE%\\.gemini\\config\\skills และ .agents\\skills ให้อัตโนมัติ\n'
          '• การอัปเดตโปรแกรม: กดไอคอนรูปโทรโข่ง 📢 หรือคลิกเลขเวอร์ชันมุมล่างซ้ายเพื่อโหลดอัปเดต (0%–100%) และรีสตาร์ทเป็นเวอร์ชันใหม่อัตโนมัติครับ';
    }

    return 'ขณะนี้ไม่สามารถติดต่อเซิร์ฟเวอร์ AI ได้ (อาจไม่มีอินเทอร์เน็ตชั่วคราว) จึงตอบเฉพาะข้อมูลในเครื่องของ AI Scout Club$ver ครับ\n'
        '• ลองเช็กการเชื่อมต่ออินเทอร์เน็ตแล้วส่งข้อความใหม่อีกครั้ง หรือดูรายการสกิลทั้ง ${feed.length} รายการในหน้า "คลังสกิล" ได้เลยครับ!';
  }

  Future<String> sendNtfyPush({
    required String topic,
    required String title,
    required String message,
    DateTime? atDate,
    String clickUrl = '',
  }) async {
    if (topic.trim().isEmpty) return 'no_topic';
    final encodedTitle = '=?UTF-8?B?${base64Encode(utf8.encode(title))}?=';
    final headers = <String, String>{
      'Title': encodedTitle,
      'Tags': 'robot,bell',
    };
    if (clickUrl.isNotEmpty) headers['Click'] = clickUrl;

    if (atDate != null) {
      final diffSec = atDate.difference(DateTime.now()).inSeconds;
      if (diffSec > 72 * 3600) return 'exceeds_3_days';
      if (diffSec >= 15) {
        headers['At'] = (atDate.millisecondsSinceEpoch ~/ 1000).toString();
      }
    }

    try {
      final res = await http
          .post(
            Uri.parse('https://ntfy.sh/${Uri.encodeComponent(topic.trim())}'),
            headers: headers,
            body: utf8.encode(message),
          )
          .timeout(const Duration(seconds: 10));
      return res.statusCode >= 200 && res.statusCode < 300 ? 'ok' : 'http_${res.statusCode}';
    } catch (_) {
      return 'error';
    }
  }
}
