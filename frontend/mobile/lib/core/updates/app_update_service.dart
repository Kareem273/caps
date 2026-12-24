import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:yalla_match/core/localization/app_language.dart';
import 'package:yalla_match/core/network/api_service.dart';
import 'package:yalla_match/core/theme/app_theme.dart';
import 'package:yalla_match/shared/widgets/liquid_glass_nav_bar.dart';

class AppUpdateInfo {
  final String currentVersion;
  final String latestVersion;
  final String releaseNotes;
  final String downloadUrl;
  final bool mustUpdate;

  const AppUpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.releaseNotes,
    required this.downloadUrl,
    required this.mustUpdate,
  });
}

class AppUpdateService {
  static bool _checkedThisSession = false;
  static final ValueNotifier<AppUpdateInfo?> pendingUpdateNotifier =
      ValueNotifier<AppUpdateInfo?>(null);

  static int _compareVersions(String a, String b) {
    final pa = a.split('.').map((e) => int.tryParse(e.trim()) ?? 0).toList();
    final pb = b.split('.').map((e) => int.tryParse(e.trim()) ?? 0).toList();
    final len = pa.length > pb.length ? pa.length : pb.length;
    for (var i = 0; i < len; i++) {
      final va = i < pa.length ? pa[i] : 0;
      final vb = i < pb.length ? pb[i] : 0;
      if (va != vb) return va.compareTo(vb);
    }
    return 0;
  }

  static Future<void> checkForUpdate(
    BuildContext context, {
    bool manual = false,
  }) async {
    if (!manual && _checkedThisSession) return;
    _checkedThisSession = true;

    try {
      final info = await PackageInfo.fromPlatform();
      final currentVersion = info.version;
      final data = await ApiService.getAppVersion();
      final latestVersion = data['latestVersion']?.toString() ?? currentVersion;
      final minVersion = data['minSupportedVersion']?.toString() ?? currentVersion;
      final downloadUrl = data['downloadUrl']?.toString() ?? '';
      final releaseNotes = data['releaseNotes']?.toString() ?? '';
      final forceFlag = data['forceUpdate'] == true;

      final hasUpdate = _compareVersions(latestVersion, currentVersion) > 0;
      final mustUpdate = forceFlag || _compareVersions(minVersion, currentVersion) > 0;

      if (!context.mounted) return;
      final isAr = AppLanguageManager.isArabic;

      if (!hasUpdate) {
        pendingUpdateNotifier.value = null;
        if (manual) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                isAr
                    ? 'أنت على أحدث إصدار ($currentVersion) ✓'
                    : 'You are on the latest version ($currentVersion) ✓',
              ),
            ),
          );
        }
        return;
      }

      final updateInfo = AppUpdateInfo(
        currentVersion: currentVersion,
        latestVersion: latestVersion,
        releaseNotes: releaseNotes,
        downloadUrl: downloadUrl,
        mustUpdate: mustUpdate,
      );
      pendingUpdateNotifier.value = updateInfo;
      await showUpdateDialog(context, updateInfo);
    } catch (_) {
      if (manual && context.mounted) {
        final isAr = AppLanguageManager.isArabic;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isAr ? 'تعذر التحقق من التحديثات الآن.' : 'Could not check for updates right now.',
            ),
          ),
        );
      }
    }
  }

  static Future<void> showPendingUpdateDialog(BuildContext context) async {
    final pending = pendingUpdateNotifier.value;
    if (pending == null) return;
    await showUpdateDialog(context, pending);
  }

  static Future<void> showUpdateDialog(
    BuildContext context,
    AppUpdateInfo update,
  ) async {
    final isAr = AppLanguageManager.isArabic;
    final notes = update.releaseNotes.trim().isNotEmpty
        ? update.releaseNotes.trim()
        : (isAr
            ? '• تحسينات في الأداء والسرعة\n• تحديثات وإصلاحات جديدة'
            : '• Performance & speed improvements\n• New features and bug fixes');

    await showLiquidGlassDialog<void>(
      context: context,
      child: PopScope(
        canPop: !update.mustUpdate,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.turfGreen.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.system_update_rounded,
                    color: AppTheme.turfGreenLight,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isAr ? 'تحديث جديد متاح' : 'Update Available',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppTheme.turfGreen.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: AppTheme.turfGreenLight.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Text(
                          'v${update.currentVersion} → v${update.latestVersion}',
                          style: const TextStyle(
                            color: AppTheme.turfGreenLight,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.12),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isAr
                        ? 'مميزات الإصدار الجديد (v${update.latestVersion})'
                        : "What's New in v${update.latestVersion}",
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    notes,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                if (!update.mustUpdate) ...[
                  Expanded(
                    child: LiquidGlassButton(
                      label: isAr ? 'لاحقاً' : 'Later',
                      isPrimary: false,
                      height: 44,
                      borderRadius: 16,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: LiquidGlassButton(
                    label: isAr ? 'تحديث الآن' : 'Update Now',
                    icon: Icons.download_rounded,
                    height: 44,
                    borderRadius: 16,
                    onPressed: () async {
                      if (update.downloadUrl.isNotEmpty) {
                        final uri = Uri.tryParse(update.downloadUrl);
                        if (uri != null) {
                          await launchUrl(
                            uri,
                            mode: LaunchMode.externalApplication,
                          );
                        }
                      }
                      if (!update.mustUpdate && context.mounted) {
                        Navigator.of(context).pop();
                      }
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
