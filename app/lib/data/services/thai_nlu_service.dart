import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/app_settings.dart';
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

  String activeEngineLabel(AppSettings settings) {
    if (settings.workerUrl.trim().isNotEmpty) {
      return 'Cloudflare Proxy (Llama 3.3 70B) + Thai Smart NLU';
    }
    if (settings.groqApiKey.trim().isNotEmpty) {
      return 'Llama 3.3 70B Versatile (Groq Free API) + Thai Smart NLU';
    }
    return 'Thai Smart NLU (On-Device • ฟรีไม่จำกัด Token)';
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

  DateTime? parseThaiDateTime(String text, {DateTime? now}) {
    final ref = now ?? DateTime.now();
    final lower = text.toLowerCase();
    DateTime? target;

    final rel = RegExp(r'อีก\s*(\d+)\s*(นาที|ชั่วโมง|ชม\.?|วัน)').firstMatch(lower);
    if (rel != null) {
      final val = int.parse(rel.group(1)!);
      final unit = rel.group(2)!;
      if (unit.startsWith('นาที')) return ref.add(Duration(minutes: val));
      if (unit.startsWith('ช') || unit.startsWith('ชม')) return ref.add(Duration(hours: val));
      return ref.add(Duration(days: val));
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
          var cand = DateTime(year, entry.value, day, 9, 0);
          if (cand.isBefore(ref.subtract(const Duration(days: 1)))) {
            year += 1;
            cand = DateTime(year, entry.value, day, 9, 0);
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
          target = DateTime(year, month, day, 9, 0);
          if (slash.group(3) == null && target.isBefore(ref.subtract(const Duration(days: 1)))) {
            target = DateTime(year + 1, month, day, 9, 0);
          }
        }
      }
    }

    if (target == null) return null;

    final hhmm = RegExp(r'(\d{1,2})[:.](\d{2})\s*(?:น\.?)?').firstMatch(text);
    final afternoon = RegExp(r'บ่าย\s*(\d{1,2})').firstMatch(text);
    final thaiHour = RegExp(r'(?:เวลา\s*)?(\d{1,2})\s*โมง').firstMatch(text);

    if (hhmm != null) {
      target = DateTime(target.year, target.month, target.day, int.parse(hhmm.group(1)!), int.parse(hhmm.group(2)!));
    } else if (afternoon != null) {
      var h = int.parse(afternoon.group(1)!);
      if (h < 12) h += 12;
      target = DateTime(target.year, target.month, target.day, h, 0);
    } else if (thaiHour != null) {
      var h = int.parse(thaiHour.group(1)!);
      if (lower.contains('เย็น') && h < 12) h += 12;
      target = DateTime(target.year, target.month, target.day, h, 0);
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

    final isWatch = RegExp(r'(skill|สกิล)').hasMatch(lower) &&
        RegExp(r'(เจอ|แจ้งเตือน|เตือน|เฝ้า|ติดตาม|หมวด|คะแนน|ดาว)').hasMatch(lower) &&
        !lower.startsWith('หา') &&
        !lower.startsWith('แนะนำ') &&
        !lower.startsWith('ติดตั้ง');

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

    if (RegExp(r'(สกิล|skill|แนะนำ|หา|อยากทำ|ช่วยค้น)').hasMatch(lower)) {
      final cat = detectCategory(clean) ?? 'all';
      return ParsedIntent(type: 'search', query: clean, category: cat, categoryLabel: categoryLabelFor(cat));
    }

    return ParsedIntent(type: 'chat', query: clean);
  }

  Future<String?> askRemoteLlm(String userText, AppSettings settings, List<SkillItem> feedContext) async {
    final topCtx = feedContext
        .take(8)
        .map((s) => '- ${s.title} (${s.categoryLabel}, คะแนน ${s.score}): ${s.summary}')
        .join('\n');
    final sysPrompt =
        'คุณคือ AI Scout Assistant ผู้ช่วยชมรมโสตทัศนศึกษา ตอบภาษาไทยสั้น กระชับ เป็นมิตร\nรายการสกิลเด่นในระบบ:\n$topCtx';

    try {
      if (settings.workerUrl.trim().isNotEmpty) {
        final base = settings.workerUrl.trim().replaceAll(RegExp(r'/$'), '');
        final res = await http
            .post(
              Uri.parse('$base/chat'),
              headers: {'Content-Type': 'application/json'},
              body: json.encode({'message': userText}),
            )
            .timeout(const Duration(seconds: 15));
        if (res.statusCode == 200) {
          final data = json.decode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
          return data['reply']?.toString();
        }
        if (res.statusCode == 429) {
          return '⚠️ ขณะนี้มีผู้ใช้งานแชทพร้อมกันจำนวนมาก (Rate Limit) ระบบสลับเป็นโหมดผู้ช่วยในเครื่องให้ชั่วคราวครับ';
        }
      } else if (settings.groqApiKey.trim().isNotEmpty) {
        final res = await http
            .post(
              Uri.parse('https://api.groq.com/openai/v1/chat/completions'),
              headers: {
                'Authorization': 'Bearer ${settings.groqApiKey.trim()}',
                'Content-Type': 'application/json',
              },
              body: json.encode({
                'model': 'llama-3.3-70b-versatile',
                'messages': [
                  {'role': 'system', 'content': sysPrompt},
                  {'role': 'user', 'content': userText},
                ],
                'max_tokens': 500,
              }),
            )
            .timeout(const Duration(seconds: 15));
        if (res.statusCode == 200) {
          final data = json.decode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
          return data['choices']?[0]?['message']?['content']?.toString();
        }
        if (res.statusCode == 429) {
          return '⚠️ โควต้า Groq API ชั่วคราวเต็ม (HTTP 429) แต่ระบบสั่งเตือน/ค้นหา/ติดตั้งในเครื่องยังทำงานได้ 100% ครับ';
        }
      }
    } catch (_) {}
    return null;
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
    } catch (e) {
      return 'error';
    }
  }
}
