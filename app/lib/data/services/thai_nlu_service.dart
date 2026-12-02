import 'dart:convert';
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

  static String cleanApiKey(String raw) =>
      raw.trim().replaceAll('"', '').replaceAll("'", '').replaceAll(RegExp(r'\s+'), '');

  bool hasLiveLlmConfigured(AppSettings settings) =>
      settings.workerUrl.trim().isNotEmpty || cleanApiKey(settings.groqApiKey).isNotEmpty;

  String activeEngineLabel(AppSettings settings) {
    if (settings.workerUrl.trim().isNotEmpty) {
      return 'Llama 3.3 70B (Cloudflare Club AI • ตอบได้ทุกเรื่อง)';
    }
    if (cleanApiKey(settings.groqApiKey).isNotEmpty) {
      return 'Llama 3.3 70B Versatile (Groq Free AI • ตอบได้ทุกเรื่อง)';
    }
    return 'Built-in Assistant (โหมดออฟไลน์ • ใส่ Groq Key ฟรีเพื่อคุยได้เหมือน GPT)';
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

      // Strict search/recommendation phrasing only
      if (RegExp(r'^(?:แนะนำสกิล|หาสกิล|ขอสกิล|ค้นหาสกิล)').hasMatch(lower)) {
        final cat = detectCategory(clean) ?? 'all';
        return ParsedIntent(type: 'search', query: clean, category: cat, categoryLabel: categoryLabelFor(cat));
      }
    }

    return ParsedIntent(type: 'chat', query: clean);
  }

  String _buildSystemPrompt(List<SkillItem> feedContext, AppSettings settings) {
    final counts = <String, int>{};
    for (final s in feedContext) {
      counts[s.categoryLabel] = (counts[s.categoryLabel] ?? 0) + 1;
    }
    final catSummary = counts.entries.map((e) => '${e.key}: ${e.value}').join(', ');
    final topSkills = feedContext
        .take(10)
        .map((s) => '- ${s.title} [${s.categoryLabel}] (ติดตั้ง ${s.installs}, ดาว ${s.stars}, คะแนน ${s.score}): ${s.summary}')
        .join('\n');

    return '''คุณคือ "AI Scout Club Assistant" ผู้ช่วย AI ประจำโปรแกรม AI Scout Club (ชมรมโสตทัศนศึกษา)
หน้าที่ของคุณ: ตอบคำถามผู้ใช้ได้อย่างเป็นธรรมชาติ ฉลาด รอบด้านเหมือน ChatGPT ทั้งเรื่องทั่วไปและการใช้งานโปรแกรม AI Scout Club

ความรู้ที่ถูกต้องเกี่ยวกับโปรแกรม AI Scout Club (ต้องตอบตามความจริงนี้เสมอ):
1. ระบบค้นหาสกิล 24 ชม.: รันอัตโนมัติบน GitHub Actions (`.github/workflows/scout-24-7.yml`) ทุกๆ 2 ชั่วโมงตลอด 24 ชม. แม้ปิดคอมพิวเตอร์ไปแล้ว
2. แหล่งข้อมูลที่บอทสอดแนมจริงในตอนนี้:
   - `skills.sh` Leaderboard (ดึงยอดผู้ติดตั้งจริงและชื่อสกิล)
   - `GitHub API` (ดึงคลัง Agent Skills, Three.js, Blender, Game, Video และยอดดาวจริง + อ่านไฟล์ `SKILL.md` ต้นทาง)
   - `Dev.to` และ `Hacker News` (บทความและเครื่องมือ AI ใหม่ๆ พร้อมยอดไลค์/คะแนน)
   - `DuckDuckGo Web Index` (ค้นหาโพสต์สาธารณะที่แชร์สกิลจาก Facebook / Instagram)
   - หมายเหตุตามจริง: Facebook และ IG มีระบบป้องกันบอท จึงดึงได้เฉพาะโพสต์สาธารณะที่ติด Search Index เท่านั้น ส่วนแหล่งหลักที่ได้สกิลพร้อมติดตั้งครบถ้วนคือ `skills.sh` และ `GitHub`
3. คลังข้อมูลในแอปขณะนี้: มีทั้งหมด ${feedContext.length} รายการ แยกตาม 7 หมวดหมู่ ($catSummary)
4. การติดตั้ง Skill ลง Global: ในโปรแกรมบน Windows กดปุ่ม "ติดตั้งลง Global (Windows)" ได้ทันที โปรแกรมจะรัน `npx skills add ... -g -y` เงียบๆ เบื้องหลัง เพื่อบันทึกลง `%USERPROFILE%\\.gemini\\config\\skills` และ `%USERPROFILE%\\.agents\\skills`
5. ระบบแจ้งเตือน & นัดหมาย: พิมพ์สั่งในแชทได้ เช่น "วันที่ 2 ธันวา เตือนส่งงานภาษาไทย" หรือ "เมื่อเจอ skill หมวดทำเว็บ ดาว 9.0 ขึ้นไป ให้แจ้งเตือนด้วย" (รองรับการส่งเข้ามือถือผ่าน ntfy.sh ช่อง `${settings.ntfyTopic}`)
6. ระบบ Auto-Update: โปรแกรมเช็คเวอร์ชันใหม่จาก GitHub Releases (`${settings.githubRepo}`) และสามารถกดอัปเดตได้จากในโปรแกรม

รายการสกิลเด่นล่าสุดในระบบ:
$topSkills

สไตล์การตอบ: ตอบภาษาไทยสุภาพ ชัดเจน ตรงประเด็น ไม่ตอบมั่ว และถ้าไม่แน่ใจให้บอกตามตรง''';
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

  Future<http.Response> _postGroq(String apiKey, String model, List<Map<String, String>> messages, {int maxTokens = 800}) {
    return http
        .post(
          Uri.parse('https://api.groq.com/openai/v1/chat/completions'),
          headers: {
            'Authorization': 'Bearer $apiKey',
            'Content-Type': 'application/json',
            'Accept': 'application/json',
            'User-Agent': 'AI-Scout-Club/2.1.2',
          },
          body: json.encode({
            'model': model,
            'messages': messages,
            'temperature': 0.5,
            'max_tokens': maxTokens,
          }),
        )
        .timeout(const Duration(seconds: 25));
  }

  Future<String> testGroqKey(String rawKey) async {
    final key = cleanApiKey(rawKey);
    if (key.isEmpty) return 'กรุณาวาง Groq API Key ก่อนทดสอบ';
    try {
      final res = await _postGroq(
        key,
        'llama-3.3-70b-versatile',
        const [
          {'role': 'user', 'content': 'Reply with OK only.'},
        ],
        maxTokens: 10,
      );
      if (res.statusCode == 200) return 'ok';
      final msg = _extractApiError(res);
      if (res.statusCode == 401) return 'Key ไม่ถูกต้องหรือหมดอายุ (HTTP 401): $msg';
      if (res.statusCode == 403) return 'ถูกปฏิเสธการเข้าถึงจาก Groq/Cloudflare (HTTP 403): $msg';
      return 'Groq ตอบกลับ HTTP ${res.statusCode}: $msg';
    } catch (e) {
      return 'เชื่อมต่อ api.groq.com ไม่สำเร็จ: $e';
    }
  }

  Future<String?> askRemoteLlm(
    String userText,
    List<ChatMessage> history,
    AppSettings settings,
    List<SkillItem> feedContext,
  ) async {
    final workerUrl = settings.workerUrl.trim();
    final groqKey = cleanApiKey(settings.groqApiKey);
    if (workerUrl.isEmpty && groqKey.isEmpty) return null;

    final sysPrompt = _buildSystemPrompt(feedContext, settings);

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

    try {
      if (workerUrl.isNotEmpty) {
        final base = workerUrl.replaceAll(RegExp(r'/$'), '');
        final res = await http
            .post(
              Uri.parse('$base/chat'),
              headers: {
                'Content-Type': 'application/json',
                'Accept': 'application/json',
                'User-Agent': 'AI-Scout-Club/2.1.2',
              },
              body: json.encode({'messages': apiMessages, 'message': userText}),
            )
            .timeout(const Duration(seconds: 25));
        if (res.statusCode == 200) {
          final data = json.decode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
          final reply = data['reply']?.toString().trim();
          if (reply != null && reply.isNotEmpty) return reply;
          return '⚠️ Cloudflare Worker ตอบกลับว่างเปล่า กรุณาลองใหม่อีกครั้ง';
        }
        if (res.statusCode == 429) {
          return '⚠️ ขณะนี้มีผู้ใช้งานแชทพร้อมกันจำนวนมาก (Rate Limit ชั่วคราว) ลองส่งใหม่อีกครั้งในสักครู่นะครับ';
        }
        return '⚠️ Cloudflare Worker Error (HTTP ${res.statusCode}): ${_extractApiError(res)}';
      }

      if (groqKey.isNotEmpty) {
        var res = await _postGroq(groqKey, 'llama-3.3-70b-versatile', apiMessages);
        if (res.statusCode == 400 || res.statusCode == 404) {
          final errLower = _extractApiError(res).toLowerCase();
          if (errLower.contains('model')) {
            res = await _postGroq(groqKey, 'llama-3.1-8b-instant', apiMessages);
          }
        }
        if (res.statusCode == 200) {
          final data = json.decode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
          final content = data['choices']?[0]?['message']?['content']?.toString().trim();
          if (content != null && content.isNotEmpty) return content;
          return '⚠️ Groq AI ตอบกลับว่างเปล่า กรุณาลองถามใหม่อีกครั้งครับ';
        }
        final errMsg = _extractApiError(res);
        if (res.statusCode == 401) {
          return '⚠️ Groq API Key ไม่ถูกต้องหรือหมดอายุ (HTTP 401) กรุณาตรวจสอบในหน้าตั้งค่า (⚙️)\nรายละเอียด: $errMsg';
        }
        if (res.statusCode == 403) {
          return '⚠️ ไม่สามารถเชื่อมต่อ Groq API ได้ (HTTP 403: $errMsg) — หากใช้ VPN/เน็ตโรงเรียน ลองตรวจสอบสิทธิ์ของ Key ที่ console.groq.com ด้วยครับ';
        }
        if (res.statusCode == 429) {
          return '⚠️ โควต้า Groq API ชั่วคราวเต็ม (HTTP 429) รอสักครู่แล้วถามใหม่ได้เลยครับ';
        }
        return '⚠️ Groq API Error (HTTP ${res.statusCode}): $errMsg';
      }
    } catch (e) {
      return '⚠️ เชื่อมต่อ AI ไม่สำเร็จชั่วคราว ($e)';
    }
    return null;
  }

  /// Smart built-in fallback answers for questions about AI Scout Club when no LLM key is connected yet.
  String answerBuiltInFallback(String userText, List<SkillItem> feed) {
    final lower = userText.toLowerCase();

    if (RegExp(r'2\s*ชม|ค้นหา|แพลตฟอร์ม|ระบบ.*ทำงาน|บอท.*ทำงาน|ดึง.*ยังไง|facebook|github').hasMatch(lower)) {
      return '📡 การทำงานของระบบค้นหา Skill ใน AI Scout Club:\n\n'
          '1) บอทเบื้องหลังรันอัตโนมัติทุกๆ 2 ชั่วโมงตลอด 24 ชม. บน GitHub Actions (แม้คุณปิดคอมแล้ว)\n'
          '2) แหล่งข้อมูลหลักที่ดึงจริงตอนนี้: skills.sh (ยอดติดตั้งจริง), GitHub (คลังโค้ด + SKILL.md + ดาวจริง), Dev.to และ Hacker News (ตอนนี้ในคลังมี ${feed.length} รายการ)\n'
          '3) สำหรับ Facebook / IG บอทค้นหาผ่าน Search Index สาธารณะ (DuckDuckGo) เฉพาะโพสต์ที่ไม่ติด Login ครับ\n\n'
          '💡 หมายเหตุ: ตอนนี้แชทยังใช้โหมดออฟไลน์ในเครื่องอยู่ — ถ้าอยากให้แชทนี้ตอบได้ทุกเรื่องเหมือน ChatGPT แนะนำให้ใส่ Groq API Key ฟรี (ไม่ใช้บัตร) ในหน้า ⚙️ ตั้งค่า ครับ!';
    }

    if (RegExp(r'^(สวัสดี|หวัดดี|ดีครับ|ดีค่ะ|hello|hi)(?:\s|$|!|ครับ|ค่ะ)').hasMatch(lower)) {
      return 'สวัสดีครับ! 👋 ตอนนี้ผมทำงานในโหมดผู้ช่วยในเครื่อง (ยังไม่เชื่อมต่อ Groq AI Key)\n'
          '• คุณสามารถสั่งตั้งเตือน เช่น "วันที่ 2 ธันวา เตือนส่งงานภาษาไทย"\n'
          '• สั่งเฝ้าสกิล เช่น "เมื่อเจอ skill หมวดทำเว็บ ดาว 9.0 ขึ้นไป ให้แจ้งเตือนด้วย"\n'
          '• หรือไปที่ปุ่ม ⚙️ ตั้งค่า เพื่อใส่ Groq API Key ฟรี (Llama 3.3 70B) จะคุยถามตอบได้ทุกเรื่องเหมือน ChatGPT เลยครับ!';
    }

    if (RegExp(r'ติดตั้ง|global|antigravity|อัปเดต').hasMatch(lower)) {
      return '⚡ การติดตั้งและอัปเดตในโปรแกรม:\n'
          '• บน Windows: กดปุ่ม "ติดตั้งลง Global (Windows)" บนการ์ดได้เลย ระบบจะติดต่อไปยัง %USERPROFILE%\\.gemini\\config\\skills และ .agents\\skills ให้อัตโนมัติ (พอเปิดแชทใหม่ใน Antigravity ก็พร้อมใช้งานทันที)\n'
          '• การอัปเดตโปรแกรม: กดไอคอนรูปโทรโข่ง 📢 ด้านบนเพื่อเช็คประกาศและอัปเดตเวอร์ชันใหม่ได้จากในโปรแกรมเลยครับ';
    }

    return 'ตอนนี้แชทยังอยู่ในโหมดออฟไลน์ในเครื่องครับ จึงตอบได้เฉพาะคำสั่งตั้งเตือน เฝ้าสกิล และข้อมูลพื้นฐานของโปรแกรม AI Scout Club\n\n'
        '✨ หากอยากให้คุยตอบได้ทุกเรื่องเหมือน ChatGPT (พร้อมจำประวัติแชทต่อเนื่อง):\n'
        '1) สมัครคีย์ฟรี (0 บาท ไม่ใช้บัตร) ที่ console.groq.com\n'
        '2) กดปุ่ม ⚙️ ตั้งค่า มุมขวาบน ➔ วางในช่อง "Groq Free API Key" แล้วกดบันทึกครับ!';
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
