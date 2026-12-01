import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/app_settings.dart';
import '../models/feed_result.dart';
import '../models/skill_item.dart';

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
              score: (fields['score']?['doubleValue'] ?? fields['score']?['integerValue'] as num?)?.toDouble() ?? 7.0,
              summary: fields['summary']?['stringValue'] ?? '',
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

    // 2. Try GitHub Repository JSON feed (supports Private repos with PAT)
    final repo = settings.githubRepo.trim();
    final token = settings.githubToken.trim();
    if (repo.isNotEmpty) {
      try {
        final url = Uri.parse(
          'https://api.github.com/repos/$repo/contents/backend/data/skills_feed.json',
        );
        final headers = <String, String>{
          'Accept': 'application/vnd.github.raw+json',
          'User-Agent': 'AI-Scout-App/1.0',
        };
        if (token.isNotEmpty) {
          headers['Authorization'] = 'Bearer $token';
        }
        final res = await http.get(url, headers: headers).timeout(const Duration(seconds: 12));
        if (res.statusCode == 200) {
          final List<dynamic> list = json.decode(res.body) as List<dynamic>;
          final items = list
              .map((e) => SkillItem.fromJson(e as Map<String, dynamic>))
              .toList()
            ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

          return FeedResult(
            items: items,
            sourceLabel: 'Live: GitHub ($repo)',
            isSampleData: false,
          );
        } else if (res.statusCode == 404) {
          lastError = token.isEmpty
              ? 'Repo เป็น Private หรือยังไม่มีไฟล์ skills_feed.json (ลองใส่ GitHub Token ในตั้งค่า)'
              : 'ยังไม่พบไฟล์ skills_feed.json ใน Repo (รอ Scout Bot รันรอบแรกหลังอัปเดต)';
        } else {
          lastError = 'GitHub HTTP ${res.statusCode}';
        }
      } catch (e) {
        lastError = 'GitHub error: $e';
      }
    }

    // 3. Try Custom Raw JSON URL
    final customUrl = settings.customFeedUrl.trim();
    if (customUrl.isNotEmpty) {
      try {
        final res = await http.get(Uri.parse(customUrl)).timeout(const Duration(seconds: 12));
        if (res.statusCode == 200) {
          final List<dynamic> list = json.decode(res.body) as List<dynamic>;
          final items = list
              .map((e) => SkillItem.fromJson(e as Map<String, dynamic>))
              .toList()
            ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

          return FeedResult(
            items: items,
            sourceLabel: 'Live: Custom URL',
            isSampleData: false,
          );
        }
        lastError = 'Custom URL HTTP ${res.statusCode}';
      } catch (e) {
        lastError = 'Custom URL error: $e';
      }
    }

    // 4. Fallback Sample Data
    return FeedResult(
      items: [
        SkillItem(
          id: 'mock-1',
          title: 'Claude 3.7 Sonnet Coding Workflows & Skills',
          platform: 'GitHub',
          author: 'anthropics',
          url: 'https://github.com/anthropics/skills',
          score: 9.8,
          summary: 'ชุด Agent Skills ทางการสำหรับ Frontend Design และ E2E Testing ช่วยให้ AI วางโครงสร้างโค้ดแบบ Production Grade',
          tags: ['Claude', 'Skills', 'Frontend'],
          createdAt: DateTime.now().subtract(const Duration(hours: 1)),
        ),
        SkillItem(
          id: 'mock-2',
          title: 'Three.js & React Three Fiber Optimization Rules',
          platform: 'Reddit (r/ClaudeAI)',
          author: '3d_dev_guru',
          url: 'https://reddit.com',
          score: 8.9,
          summary: 'รวมเทคนิคจัดการ Memory Leak บน Web 3D และ Disposal Pattern ป้องกันเบราว์เซอร์หน่วงเวลาโหลดโมเดลหนักๆ',
          tags: ['ThreeJS', '3D', 'Performance'],
          createdAt: DateTime.now().subtract(const Duration(hours: 3)),
        ),
        SkillItem(
          id: 'mock-3',
          title: 'Flutter Architecture Best Practices for Multi-platform',
          platform: 'Web / Blog',
          author: 'flutter_expert',
          url: 'https://flutter.dev',
          score: 9.2,
          summary: 'แนวทางการแยก Layer MVVM สำหรับ Flutter เพื่อคอมไพล์ลงทั้ง Android และ Windows ได้ลื่นไหล 60 FPS',
          tags: ['Flutter', 'Android', 'Windows'],
          createdAt: DateTime.now().subtract(const Duration(hours: 5)),
        ),
      ],
      sourceLabel: 'Sample Preview',
      isSampleData: true,
      errorMessage: lastError,
    );
  }
}
