import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/app_settings.dart';
import '../models/feed_result.dart';
import '../models/scout_status.dart';
import '../models/skill_item.dart';
import 'local_installer_service.dart';
import 'skill_security_service.dart';

class SkillsService {
  Future<FeedResult> fetchFeedItems(AppSettings settings) async {
    String? lastError;

    // 1. Try Firebase Firestore REST API if Project ID is configured
    final firebaseId = settings.firebaseProjectId.trim();
    if (firebaseId.isNotEmpty) {
      try {
        final url = Uri.parse(
          'https://firestore.googleapis.com/v1/projects/$firebaseId/databases/(default)/documents/skills_feed',
        );
        final res = await http.get(url).timeout(const Duration(seconds: 12));
        if (res.statusCode == 200) {
          final data = json.decode(res.body) as Map<String, dynamic>;
          final documents = data['documents'] as List<dynamic>? ?? [];
          final items = documents.map((doc) {
            final fields = (doc as Map<String, dynamic>)['fields'] as Map<String, dynamic>? ?? {};
            return SkillItem(
              id: fields['id']?['stringValue'] ?? '',
              title: fields['title']?['stringValue'] ?? '',
              platform: fields['platform']?['stringValue'] ?? 'Web',
              author: fields['author']?['stringValue'] ?? 'Unknown',
              url: fields['url']?['stringValue'] ?? '',
              category: fields['category']?['stringValue'] ?? 'other',
              categoryLabel: fields['category_label']?['stringValue'] ?? 'อื่นๆ',
              score: (fields['score']?['doubleValue'] as num? ??
                          fields['score']?['integerValue'] as num?)
                      ?.toDouble() ??
                  7.5,
              stars: (fields['stars']?['integerValue'] as num?)?.toInt() ?? 0,
              installs: (fields['installs']?['integerValue'] as num?)?.toInt() ?? 0,
              summary: fields['summary']?['stringValue'] ?? '',
              howToUse: fields['how_to_use']?['stringValue'] ?? '',
              benefits: fields['benefits']?['stringValue'] ?? '',
              tags: (fields['tags']?['arrayValue']?['values'] as List<dynamic>?)
                      ?.map((v) => v['stringValue']?.toString() ?? '')
                      .toList() ??
                  [],
              createdAt: DateTime.tryParse(fields['created_at']?['stringValue'] ?? '') ?? DateTime.now(),
            );
          }).toList()
            ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

          return FeedResult(
            items: items,
            sourceLabel: 'Live: Firebase ($firebaseId)',
            isSampleData: false,
          );
        }
        lastError = 'Firebase HTTP ${res.statusCode}';
      } catch (e) {
        lastError = 'Firebase error: $e';
      }
    }

    // 2. Try GitHub Repository (Public Raw first if no token, or GitHub API if token provided)
    final repo = settings.githubRepo.trim();
    final token = settings.githubToken.trim();
    if (repo.isNotEmpty) {
      try {
        final Uri url;
        final headers = <String, String>{'User-Agent': 'AI-Scout-Club/2.0'};
        if (token.isNotEmpty) {
          url = Uri.parse('https://api.github.com/repos/$repo/contents/backend/data/skills_feed.json');
          headers['Accept'] = 'application/vnd.github.raw+json';
          headers['Authorization'] = 'Bearer $token';
        } else {
          url = Uri.parse(
            'https://raw.githubusercontent.com/$repo/main/backend/data/skills_feed.json?t=${DateTime.now().millisecondsSinceEpoch}',
          );
        }

        final res = await http.get(url, headers: headers).timeout(const Duration(seconds: 15));
        if (res.statusCode == 200) {
          final decoded = json.decode(utf8.decode(res.bodyBytes));
          if (decoded is List<dynamic>) {
            final items = decoded
                .whereType<Map<String, dynamic>>()
                .map(SkillItem.fromJson)
                .toList();
            return FeedResult(
              items: items,
              sourceLabel: 'Live: GitHub ($repo)',
              isSampleData: false,
            );
          }
          lastError = 'ข้อมูลฟีดจาก GitHub ไม่ใช่รูปแบบรายการ (JSON List)';
        } else if (res.statusCode == 404) {
          lastError = token.isEmpty
              ? 'หาก Repo ยังเป็น Private กรุณาเปิด Repo เป็น Public ใน GitHub หรือใส่ Token ในตั้งค่า'
              : 'ยังไม่พบไฟล์ backend/data/skills_feed.json ใน Repo';
        } else {
          lastError = 'GitHub HTTP ${res.statusCode}';
        }
      } catch (e) {
        lastError = 'เชื่อมต่อ GitHub ไม่สำเร็จ: $e';
      }
    }

    // 3. Try Custom Raw JSON URL
    final customUrl = settings.customFeedUrl.trim();
    if (customUrl.isNotEmpty) {
      try {
        final res = await http.get(Uri.parse(customUrl)).timeout(const Duration(seconds: 12));
        if (res.statusCode == 200) {
          final decoded = json.decode(utf8.decode(res.bodyBytes));
          if (decoded is List<dynamic>) {
            final items = decoded
                .whereType<Map<String, dynamic>>()
                .map(SkillItem.fromJson)
                .toList();
            return FeedResult(
              items: items,
              sourceLabel: 'Live: Custom URL',
              isSampleData: false,
            );
          }
          lastError = 'ข้อมูล Custom URL ไม่ใช่ JSON List';
        } else {
          lastError = 'Custom URL HTTP ${res.statusCode}';
        }
      } catch (e) {
        lastError = 'Custom URL error: $e';
      }
    }

    // 4. Fallback Sample Preview
    return FeedResult(
      items: [
        SkillItem(
          id: 'mock-1',
          title: 'frontend-design',
          platform: 'skills.sh',
          author: 'anthropics',
          url: 'https://skills.sh/anthropics/skills/frontend-design',
          repoUrl: 'https://github.com/anthropics/skills',
          category: 'web',
          categoryLabel: 'ทำเว็บ',
          score: 9.6,
          stars: 18500,
          likes: 18500,
          installs: 1194386,
          isOfficial: true,
          isInstallable: true,
          installCommand: 'npx skills add anthropics/skills --skill frontend-design -g -y',
          installPrompt: 'ช่วยติดตั้งสกิล frontend-design ลงโฟลเดอร์ Global ให้หน่อย',
          summary: '[ทำเว็บ] ช่วยออกแบบหน้าเว็บที่สวยงามมีเอกลักษณ์ หลีกเลี่ยงหน้าตาเทมเพลต AI ซ้ำซาก',
          howToUse: '1) กดติดตั้งลงเครื่อง\n2) สั่ง AI ให้ออกแบบหน้าเว็บโดยอ้างอิงสกิล frontend-design',
          benefits: 'จุดเด่นเฉพาะ: วางระบบสี ตัวอักษร และสัดส่วน Layout แบบดีไซเนอร์มืออาชีพ',
          tags: ['ทำเว็บ', 'Official'],
          createdAt: DateTime.now().subtract(const Duration(hours: 1)),
        ),
        SkillItem(
          id: 'mock-2',
          title: 'threejs-skills',
          platform: 'GitHub',
          author: 'emiliodominguez',
          url: 'https://github.com/emiliodominguez/threejs-skills',
          repoUrl: 'https://github.com/emiliodominguez/threejs-skills',
          category: '3d',
          categoryLabel: '3D & Blender',
          score: 9.1,
          stars: 420,
          likes: 420,
          installs: 0,
          isInstallable: true,
          installCommand: 'npx skills add emiliodominguez/threejs-skills --all -g -y',
          installPrompt: 'ช่วยติดตั้งสกิล threejs-skills ลงโฟลเดอร์ Global ให้หน่อย',
          summary: '[3D & Blender] ชุดสกิลสร้างซีน 3D, Shaders, Physics และปรับจูนความลื่นไหลบนเว็บ',
          howToUse: '1) กดติดตั้งลงเครื่อง\n2) สั่งสร้างโมเดลหรือซีน Three.js',
          benefits: 'ป้องกันปัญหา Memory Leak และ GPU ทำงานหนักเกินไปในซีน 3D',
          tags: ['3D & Blender', 'GitHub'],
          createdAt: DateTime.now().subtract(const Duration(hours: 3)),
        ),
      ],
      sourceLabel: 'Sample Preview',
      isSampleData: true,
      errorMessage: lastError,
    );
  }

  Future<ScoutStatus> fetchScoutStatus(AppSettings settings) async {
    final repo = settings.githubRepo.trim();
    if (repo.isEmpty) return ScoutStatus.fallback();

    final rawUrl = 'https://raw.githubusercontent.com/$repo/main/backend/data/scout_status.json';
    try {
      final res = await http.get(
        Uri.parse(rawUrl),
        headers: {'User-Agent': 'AI-Scout-Club/2.2'},
      ).timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final decoded = json.decode(utf8.decode(res.bodyBytes));
        if (decoded is Map<String, dynamic>) {
          return ScoutStatus.fromJson(decoded);
        }
      }
    } catch (_) {}

    if (settings.githubToken.trim().isNotEmpty) {
      try {
        final apiRes = await http.get(
          Uri.parse('https://api.github.com/repos/$repo/contents/backend/data/scout_status.json'),
          headers: {
            'User-Agent': 'AI-Scout-Club/2.2',
            'Authorization': 'Bearer ${settings.githubToken.trim()}',
            'Accept': 'application/vnd.github.raw+json',
          },
        ).timeout(const Duration(seconds: 10));
        if (apiRes.statusCode == 200) {
          final decoded = json.decode(utf8.decode(apiRes.bodyBytes));
          if (decoded is Map<String, dynamic>) {
            return ScoutStatus.fromJson(decoded);
          }
        }
      } catch (_) {}
    }

    return ScoutStatus.fallback();
  }

  Future<List<SkillItem>> searchRemoteSkillsSh(String query) async {
    final clean = query.trim();
    if (clean.length < 2) return const [];

    try {
      final uri = Uri.parse(
        'https://skills.sh/api/search?q=${Uri.encodeQueryComponent(clean)}&limit=20',
      );
      final res = await http.get(
        uri,
        headers: {'User-Agent': 'AI-Scout-Club/2.2'},
      ).timeout(const Duration(seconds: 9));
      if (res.statusCode != 200) {
        throw StateError('skills.sh ตอบกลับ HTTP ${res.statusCode}');
      }

      final decoded = json.decode(utf8.decode(res.bodyBytes));
      final rawList = (decoded is Map<String, dynamic>)
          ? (decoded['skills'] as List<dynamic>? ?? const [])
          : const [];

      final items = <SkillItem>[];
      for (final entry in rawList) {
        if (entry is! Map<String, dynamic>) continue;
        final source = (entry['source'] ?? '').toString().trim();
        final skillId = (entry['skillId'] ?? '').toString().trim();
        final name = (entry['name'] ?? skillId).toString().trim();
        final rawInstalls = entry['installs'];
        final installs = rawInstalls is num
            ? rawInstalls.toInt()
            : (int.tryParse(rawInstalls?.toString() ?? '') ?? 0);
        if (source.isEmpty || skillId.isEmpty) continue;

        final isGithubSource = source.contains('/') && !source.split('/').first.contains('.');
        final author = isGithubSource ? source.split('/').first : source;
        final cmd = 'npx skills add $source --skill $skillId -g -y';
        final url = 'https://skills.sh/$source/$skillId';
        final repoUrl = isGithubSource ? 'https://github.com/$source' : 'https://$source';
        final textFindings = SkillSecurityService.scanText('$name $source $skillId $cmd $repoUrl', fileHint: 'skills.sh');
        final parsedTarget = LocalInstallerService.parseInstallTarget(installCommand: cmd, repoUrl: repoUrl);
        final hasCritical = parsedTarget == null || textFindings.any((f) => f.severity == SecurityLevel.blocked);
        final secLevel = hasCritical ? 'blocked' : 'caution';
        final secNotes = hasCritical
            ? textFindings.map((f) => f.title).toList()
            : <String>['ผลค้นหาสดจาก skills.sh — ระบบจะสแกนไฟล์ต้นฉบับซ้ำอัตโนมัติก่อนติดตั้ง'];

        items.add(
          SkillItem(
            id: 'remote:$source/$skillId',
            title: name,
            platform: 'skills.sh',
            author: author,
            url: url,
            repoUrl: repoUrl,
            category: 'other',
            categoryLabel: 'ค้นหาออนไลน์',
            score: installs >= 100000
                ? 9.2
                : (installs >= 10000 ? 8.6 : (installs >= 1000 ? 8.0 : 7.5)),
            installs: installs,
            isInstallable: !hasCritical,
            isRemoteSearch: true,
            securityLevel: secLevel,
            securityNotes: secNotes,
            installCommand: cmd,
            installPrompt:
                "ช่วยติดตั้งสกิล '$name' ลงในโฟลเดอร์ Global ของเครื่องให้หน่อย โดยรัน `$cmd` หรือดึงไฟล์ SKILL.md จาก $repoUrl",
            summary:
                'พบสกิล "$name" แบบเรียลไทม์จากคลังสาธารณะ skills.sh ($source) พร้อมติดตั้งใช้งานฟรีทันที เหมาะกับการต่อยอดความสามารถเฉพาะทางของ AI ตามคำค้นหาของคุณ',
            howToUse:
                "1) กด 'ติดตั้งลง Global (Windows)' หรือรัน `$cmd`\n2) เปิดแชท AI ใหม่แล้วเรียกใช้ '$name' กับงานที่ต้องการ",
            benefits:
                'ค้นพบตรงจากฐานข้อมูลสดของ skills.sh แม้อยู่นอกฟีดหลัก 24 ชม. สามารถกดติดตั้งหรืออ่านต้นฉบับก่อนนำไปใช้งานจริงได้ทันที',
            tags: const ['skills.sh', 'ค้นหาออนไลน์'],
            createdAt: DateTime.now(),
          ),
        );
      }
      return items;
    } catch (e) {
      throw StateError(e is StateError ? e.message : 'เชื่อมต่อ skills.sh ไม่สำเร็จ: $e');
    }
  }
}
