import 'package:flutter/material.dart';
import '../../../../data/models/skill_item.dart';
import '../../../../data/services/local_installer_service.dart';
import '../../../../data/services/skill_security_service.dart';
import '../../../core/app_theme.dart';
import '../../feed/view_models/feed_view_model.dart';
import '../../feed/widgets/skill_security_dialog.dart';

class InstalledSkillsScreen extends StatelessWidget {
  final FeedViewModel viewModel;
  final void Function(SkillItem item) onOpenSkillDetail;

  const InstalledSkillsScreen({
    super.key,
    required this.viewModel,
    required this.onOpenSkillDetail,
  });

  SkillItem? _matchFeedItem(InstalledSkillEntry entry) {
    final target = entry.folderName.toLowerCase();
    final targetNorm = FeedViewModel.normalizeForSearch(target);
    for (final s in viewModel.allItems) {
      if (s.skillSlug.toLowerCase() == target || s.title.toLowerCase() == target) {
        return s;
      }
    }
    if (targetNorm.length >= 6) {
      for (final s in viewModel.allItems) {
        final slugNorm = FeedViewModel.normalizeForSearch(s.skillSlug);
        final titleNorm = FeedViewModel.normalizeForSearch(s.title);
        if (slugNorm == targetNorm ||
            titleNorm == targetNorm ||
            (s.installCommand.contains('--all') && titleNorm.contains(targetNorm))) {
          return s;
        }
      }
    }
    return null;
  }

  Future<void> _confirmUninstall(BuildContext context, InstalledSkillEntry entry) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
            SizedBox(width: 8),
            Text('ถอนการติดตั้งสกิล', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          ],
        ),
        content: Text(
          'ต้องการลบโฟลเดอร์สกิล "${entry.folderName}" ออกจากเครื่อง (${entry.sourceDirLabel}) ใช่หรือไม่?\n'
          'สามารถกลับมาติดตั้งใหม่ได้ตลอดเวลาจากหน้าคลังสกิล',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('ยกเลิก')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('ลบออกจากเครื่อง'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final res = await viewModel.uninstallLocalSkill(entry.folderName);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res.message),
        backgroundColor: res.ok ? AppTheme.liveGreen : Colors.redAccent,
      ),
    );
  }

  Future<void> _installStarterPack(BuildContext context) async {
    final summary = await viewModel.installStarterPack();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(summary), duration: const Duration(seconds: 5)),
    );
  }

  Future<void> _runSecurityAudit(BuildContext context) async {
    final reports = await viewModel.scanAllInstalledSkills();
    if (!context.mounted) return;
    final blocked = reports.values.where((r) => r.isBlocked).length;
    final caution = reports.values.where((r) => r.isCaution).length;
    final safe = reports.values.where((r) => r.isSafe).length;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'สแกนแล้ว ${reports.length} สกิล: ปลอดภัย $safe • ควรตรวจ $caution • อันตราย $blocked',
        ),
        backgroundColor: blocked > 0 ? Colors.redAccent : (caution > 0 ? const Color(0xFFD97706) : AppTheme.liveGreen),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  Future<void> _openSecurityReport(BuildContext context, InstalledSkillEntry entry, SecurityReport report) async {
    await showDialog<void>(
      context: context,
      builder: (_) => SkillSecurityDialog(
        title: '${entry.folderName} (${entry.sourceDirLabel})',
        report: report,
        isPreInstallGate: false,
        onUninstall: () async {
          final res = await viewModel.uninstallLocalSkill(entry.folderName);
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(res.message), backgroundColor: res.ok ? AppTheme.liveGreen : Colors.redAccent),
            );
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final entries = viewModel.installedEntries;
        final starterPack = viewModel.starterPackItems;
        final reports = viewModel.installedSecurityReports;
        final blockedCount = reports.values.where((r) => r.isBlocked).length;
        final cautionCount = reports.values.where((r) => r.isCaution).length;
        final safeCount = reports.values.where((r) => r.isSafe).length;

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Summary & Starter Pack Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF171E30) : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isDark ? Colors.white.withOpacity(0.1) : Colors.black.withOpacity(0.08),
                  ),
                ),
                child: Wrap(
                  spacing: 16,
                  runSpacing: 12,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.folder_special_rounded, color: cs.primary, size: 22),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                'สกิลที่ติดตั้งในเครื่องฉัน (${entries.length})',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          viewModel.canAutoInstallOnDevice
                              ? 'สแกนจากโฟลเดอร์ Global (.gemini\\config\\skills และ .agents\\skills) บน Windows'
                              : 'การตรวจจับโฟลเดอร์ Global อัตโนมัติรองรับบน Windows Desktop',
                          style: TextStyle(fontSize: 12.5, color: cs.onSurface.withOpacity(0.7)),
                        ),
                        if (reports.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              Text(
                                '🛡️ ปลอดภัย $safeCount',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.liveGreen),
                              ),
                              if (cautionCount > 0)
                                Text(
                                  '⚠️ ควรตรวจ $cautionCount',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFFD97706)),
                                ),
                              if (blockedCount > 0)
                                Text(
                                  '🚨 เสี่ยงสูง $blockedCount',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.redAccent),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (viewModel.canAutoInstallOnDevice && entries.isNotEmpty)
                          OutlinedButton.icon(
                            onPressed: viewModel.isScanningInstalledSecurity ? null : () => _runSecurityAudit(context),
                            icon: viewModel.isScanningInstalledSecurity
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.shield_outlined, size: 17),
                            label: Text(
                              viewModel.isScanningInstalledSecurity ? 'กำลังสแกน...' : 'สแกนความปลอดภัยในเครื่อง',
                            ),
                          ),
                        if (viewModel.canAutoInstallOnDevice && starterPack.isNotEmpty)
                          FilledButton.icon(
                            onPressed: viewModel.isInstallingStarterPack ? null : () => _installStarterPack(context),
                            icon: viewModel.isInstallingStarterPack
                                ? const SizedBox(
                                    width: 15,
                                    height: 15,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                  )
                                : const Icon(Icons.auto_awesome_rounded, size: 18),
                            label: Text(
                              viewModel.isInstallingStarterPack
                                  ? 'กำลังติดตั้ง Starter Pack...'
                                  : 'ติดตั้ง Starter Pack ชมรมโสตฯ (${starterPack.length} สกิล)',
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: entries.isEmpty
                    ? Center(
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 460),
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: isDark ? Colors.white.withOpacity(0.03) : Colors.black.withOpacity(0.02),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: isDark ? Colors.white.withOpacity(0.08) : Colors.black.withOpacity(0.07),
                            ),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.extension_off_rounded, size: 44, color: cs.onSurface.withOpacity(0.45)),
                              const SizedBox(height: 12),
                              Text(
                                viewModel.canAutoInstallOnDevice
                                    ? 'ยังไม่พบสกิลในโฟลเดอร์ Global ของเครื่อง'
                                    : 'เปิดใช้งานบน Windows เพื่อจัดการสกิลในเครื่อง',
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'คุณสามารถไปที่แท็บ "คลังสกิล" เพื่อติดตั้งสกิลที่ต้องการ หรือกดติดตั้งชุด Starter Pack ชมรมโสตฯ ด้านบนได้ทันที',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 12.5, color: cs.onSurface.withOpacity(0.68)),
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.separated(
                        itemCount: entries.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, idx) {
                          final e = entries[idx];
                          final linked = _matchFeedItem(e);
                          final sec = reports[e.folderName.toLowerCase()];
                          final Color secColor = sec == null
                              ? AppTheme.liveGreen
                              : (sec.isBlocked
                                  ? Colors.redAccent
                                  : (sec.isCaution ? const Color(0xFFD97706) : AppTheme.liveGreen));
                          final IconData secIcon = sec == null
                              ? Icons.extension_rounded
                              : (sec.isBlocked
                                  ? Icons.gpp_bad_rounded
                                  : (sec.isCaution ? Icons.gpp_maybe_rounded : Icons.verified_user_rounded));
                          return Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF171E30) : Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: sec != null && !sec.isSafe
                                    ? secColor.withOpacity(0.45)
                                    : (isDark ? Colors.white.withOpacity(0.09) : Colors.black.withOpacity(0.08)),
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(9),
                                  decoration: BoxDecoration(
                                    color: secColor.withOpacity(0.14),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(secIcon, color: secColor, size: 20),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 4,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          Text(
                                            e.folderName,
                                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: cs.primary.withOpacity(0.12),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              e.sourceDirLabel,
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                                color: cs.primary,
                                              ),
                                            ),
                                          ),
                                          if (sec != null)
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                              decoration: BoxDecoration(
                                                color: secColor.withOpacity(0.14),
                                                borderRadius: BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                sec.isBlocked
                                                    ? 'เสี่ยงสูง (${sec.findings.length})'
                                                    : (sec.isCaution ? 'ควรตรวจ (${sec.findings.length})' : 'ปลอดภัย'),
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                  color: secColor,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                      if (linked != null || e.description.isNotEmpty) ...[
                                        const SizedBox(height: 6),
                                        Text(
                                          linked?.summary ?? e.description,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontSize: 12.5, color: cs.onSurface.withOpacity(0.78)),
                                        ),
                                      ],
                                      const SizedBox(height: 8),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 6,
                                        children: [
                                          if (sec != null)
                                            OutlinedButton.icon(
                                              onPressed: () => _openSecurityReport(context, e, sec),
                                              icon: Icon(Icons.shield_outlined, size: 16, color: secColor),
                                              label: const Text('ดูผลสแกน'),
                                            ),
                                          if (linked != null)
                                            OutlinedButton.icon(
                                              onPressed: () => onOpenSkillDetail(linked),
                                              icon: const Icon(Icons.info_outline_rounded, size: 16),
                                              label: const Text('ดูรายละเอียดเชิงลึก'),
                                            ),
                                          OutlinedButton.icon(
                                            onPressed: () => _confirmUninstall(context, e),
                                            style: OutlinedButton.styleFrom(foregroundColor: Colors.redAccent),
                                            icon: const Icon(Icons.delete_outline_rounded, size: 16),
                                            label: const Text('ถอนการติดตั้ง'),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}
