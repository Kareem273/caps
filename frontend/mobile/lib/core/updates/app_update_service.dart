import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:yalla_match/core/localization/app_language.dart';
import 'package:yalla_match/core/network/api_service.dart';
import 'package:yalla_match/core/theme/app_theme.dart';
import 'package:yalla_match/shared/widgets/yalla_ui_kit.dart';

class AppUpdateService {
  static bool _checkedThisSession = false;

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

      await showLiquidGlassDialog<void>(
        context: context,
        barrierDismissible: !mustUpdate,
        child: PopScope(
          canPop: !mustUpdate,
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
                        Text(
                          'v$currentVersion → v$latestVersion',
                          style: const TextStyle(
                            color: AppTheme.turfGreenLight,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (releaseNotes.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  releaseNotes,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 13,
                    height: 1.45,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Row(
                children: [
                  if (!mustUpdate) ...[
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
                        if (downloadUrl.isNotEmpty) {
                          final uri = Uri.tryParse(downloadUrl);
                          if (uri != null) {
                            await launchUrl(
                              uri,
                              mode: LaunchMode.externalApplication,
                            );
                          }
                        }
                        if (!mustUpdate && context.mounted) {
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
}
