import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/skill_item.dart';

class SkillsService {
  // Support either Firebase Firestore REST API or GitHub Raw JSON endpoint
  final String? firestoreProjectId;
  final String? rawFallbackUrl;

  SkillsService({this.firestoreProjectId, this.rawFallbackUrl});

  Future<List<SkillItem>> fetchFeedItems() async {
    // 1. Try Firebase Firestore REST API if Project ID is set
    if (firestoreProjectId != null && firestoreProjectId!.isNotEmpty) {
      try {
        final url = Uri.parse(
          'https://firestore.googleapis.com/v1/projects/$firestoreProjectId/databases/(default)/documents/skills_feed',
        );
        final res = await http.get(url).timeout(const Duration(seconds: 10));
        if (res.statusCode == 200) {
          final data = json.decode(res.body);
          final documents = data['documents'] as List<dynamic>? ?? [];
          return documents.map((doc) {
            final fields = doc['fields'] as Map<String, dynamic>? ?? {};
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
          }).toList();
        }
      } catch (e) {
        // Fall through to fallback
      }
    }

    // 2. Try Fallback Raw GitHub JSON URL
    if (rawFallbackUrl != null && rawFallbackUrl!.isNotEmpty) {
      try {
        final res = await http.get(Uri.parse(rawFallbackUrl!)).timeout(const Duration(seconds: 10));
        if (res.statusCode == 200) {
          final List<dynamic> list = json.decode(res.body);
          return list.map((e) => SkillItem.fromJson(e as Map<String, dynamic>)).toList();
        }
      } catch (e) {
        // Fall through to sample offline mock
      }
    }

    // 3. Fallback Sample Data if network / keys not yet configured
    return [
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
    ];
  }
}
