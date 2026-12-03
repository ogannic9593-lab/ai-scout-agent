class ScoutFoundSkillRef {
  final String id;
  final String title;
  final String category;
  final String categoryLabel;
  final String platform;
  final double score;

  const ScoutFoundSkillRef({
    required this.id,
    required this.title,
    required this.category,
    required this.categoryLabel,
    required this.platform,
    required this.score,
  });

  factory ScoutFoundSkillRef.fromJson(Map<String, dynamic> json) {
    return ScoutFoundSkillRef(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      category: (json['category'] ?? 'other').toString(),
      categoryLabel: (json['category_label'] ?? 'อื่นๆ').toString(),
      platform: (json['platform'] ?? '').toString(),
      score: ((json['score'] ?? 7.5) as num).toDouble(),
    );
  }
}

class ScoutCycleLog {
  final DateTime runAt;
  final String status; // 'found' | 'no_new'
  final int newCount;
  final int checkedCount;
  final List<ScoutFoundSkillRef> newSkills;

  const ScoutCycleLog({
    required this.runAt,
    required this.status,
    required this.newCount,
    required this.checkedCount,
    required this.newSkills,
  });

  bool get hasNewSkills => status == 'found' && newCount > 0;

  factory ScoutCycleLog.fromJson(Map<String, dynamic> json) {
    final rawSkills = (json['new_skills'] as List<dynamic>?) ?? const [];
    return ScoutCycleLog(
      runAt: DateTime.tryParse((json['run_at'] ?? '').toString()) ?? DateTime.now().toUtc(),
      status: (json['status'] ?? 'no_new').toString(),
      newCount: ((json['new_count'] ?? 0) as num).toInt(),
      checkedCount: ((json['checked_count'] ?? 0) as num).toInt(),
      newSkills: rawSkills
          .whereType<Map<String, dynamic>>()
          .map(ScoutFoundSkillRef.fromJson)
          .toList(),
    );
  }
}

class ScoutStatus {
  final DateTime lastRunAt;
  final DateTime nextRunAt;
  final int cycleSeconds;
  final List<ScoutCycleLog> cycles;

  const ScoutStatus({
    required this.lastRunAt,
    required this.nextRunAt,
    this.cycleSeconds = 7200,
    required this.cycles,
  });

  static DateTime computeNextCronRunUtc([DateTime? now]) {
    final utc = (now ?? DateTime.now()).toUtc();
    final base = DateTime.utc(utc.year, utc.month, utc.day, utc.hour, 0, 0);
    final hoursAhead = 2 - (utc.hour % 2);
    return base.add(Duration(hours: hoursAhead));
  }

  factory ScoutStatus.fallback([DateTime? now]) {
    final utc = (now ?? DateTime.now()).toUtc();
    final currentSlot = DateTime.utc(utc.year, utc.month, utc.day, utc.hour - (utc.hour % 2), 0, 0);
    final next = computeNextCronRunUtc(utc);
    return ScoutStatus(
      lastRunAt: currentSlot,
      nextRunAt: next,
      cycleSeconds: 7200,
      cycles: const [],
    );
  }

  factory ScoutStatus.fromJson(Map<String, dynamic> json) {
    final nowUtc = DateTime.now().toUtc();
    final last = DateTime.tryParse((json['last_run_at'] ?? '').toString())?.toUtc() ??
        DateTime.utc(nowUtc.year, nowUtc.month, nowUtc.day, nowUtc.hour - (nowUtc.hour % 2), 0, 0);
    final rawNext = DateTime.tryParse((json['next_run_at'] ?? '').toString())?.toUtc();
    // Always advance to a future 2h UTC cron slot if stored next_run_at has already passed
    final next = (rawNext != null && rawNext.isAfter(nowUtc))
        ? rawNext
        : computeNextCronRunUtc(nowUtc);
    final rawCycles = (json['cycles'] as List<dynamic>?) ?? const [];
    return ScoutStatus(
      lastRunAt: last,
      nextRunAt: next,
      cycleSeconds: ((json['cycle_seconds'] ?? 7200) as num).toInt(),
      cycles: rawCycles
          .whereType<Map<String, dynamic>>()
          .map(ScoutCycleLog.fromJson)
          .toList(),
    );
  }
}
