import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:yalla_match/core/localization/app_language.dart';
import 'package:yalla_match/core/network/api_service.dart';
import 'package:yalla_match/core/theme/app_theme.dart';
import 'package:yalla_match/core/theme/responsive.dart';
import 'package:yalla_match/shared/widgets/liquid_glass_nav_bar.dart';
import 'package:yalla_match/shared/widgets/yalla_ui_kit.dart';

class PlayerProfilePage extends StatefulWidget {
  final String customerId;
  const PlayerProfilePage({super.key, required this.customerId});

  @override
  State<PlayerProfilePage> createState() => _PlayerProfilePageState();
}

class _PlayerProfilePageState extends State<PlayerProfilePage> {
  late Future<Map<String, dynamic>> _profileFuture;

  @override
  void initState() {
    super.initState();
    _profileFuture = ApiService.getPlayerProfile(widget.customerId);
  }

  void _reload() {
    setState(() {
      _profileFuture = ApiService.getPlayerProfile(widget.customerId);
    });
  }

  Future<void> _watchVideo(Map<String, dynamic> video, bool isAr) async {
    final raw = (video['youtubeUrl'] ?? '').toString().trim();
    final start = (video['startTimeSeconds'] as num?)?.toInt();
    var uri = Uri.tryParse(raw);
    if (uri == null) {
      _showMsg(isAr ? 'رابط الفيديو غير متاح.' : 'Video link is unavailable.');
      return;
    }
    if (start != null && start > 0) {
      final params = Map<String, String>.from(uri.queryParameters);
      params['t'] = '$start';
      uri = uri.replace(queryParameters: params);
    }

    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      _showMsg(isAr ? 'تعذر فتح الفيديو.' : 'Could not open video. It may have been removed.');
    }
  }

  void _showMsg(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    final isAr = AppLanguageManager.isArabic;

    return Scaffold(
      backgroundColor: AppTheme.bg,
      body: AmbientBackground(
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              YallaTabHeader(
                title: isAr ? 'الإحصائيات والفيديوهات' : 'Stats & Videos',
                showLogo: false,
                showAccountButton: false,
              ),
              Expanded(
                child: ResponsiveBody(
                  maxWidth: 680,
                  child: FutureBuilder<Map<String, dynamic>>(
                    future: _profileFuture,
                    builder: (context, snap) {
                      if (snap.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator(color: AppTheme.turfGreen));
                      }
                      if (snap.hasError) {
                        return Center(
                          child: Padding(
                            padding: EdgeInsets.all(r.pageHorizontalPadding),
                            child: LiquidGlassBarSurface(
                              borderRadius: 24,
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    isAr ? 'تعذر تحميل الإحصائيات.' : 'Could not load profile.',
                                    style: const TextStyle(color: Colors.white70, fontSize: 14),
                                  ),
                                  const SizedBox(height: 14),
                                  OutlinedButton(
                                    onPressed: _reload,
                                    style: OutlinedButton.styleFrom(
                                      side: BorderSide(color: AppTheme.turfGreen.withValues(alpha: 0.6)),
                                      foregroundColor: AppTheme.turfGreenLight,
                                    ),
                                    child: Text(isAr ? 'إعادة المحاولة' : 'Retry'),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }

                      final data = snap.data!;
                      final matches = (data['recentMatches'] as List<dynamic>? ?? const [])
                          .whereType<Map>()
                          .map((e) => Map<String, dynamic>.from(e))
                          .toList();

                      return RefreshIndicator(
                        color: AppTheme.turfGreenLight,
                        onRefresh: () async => _reload(),
                        child: ListView(
                          padding: EdgeInsets.fromLTRB(
                            r.pageHorizontalPadding,
                            r.scaled(8, min: 6, max: 12),
                            r.pageHorizontalPadding,
                            r.scaled(28, min: 20, max: 36),
                          ),
                          children: [
                            LiquidGlassBarSurface(
                              borderRadius: 24,
                              elevated: true,
                              padding: EdgeInsets.all(r.scaled(18, min: 14, max: 22)),
                              child: Row(
                                children: [
                                  Container(
                                    width: 48,
                                    height: 48,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: AppTheme.turfGreen.withValues(alpha: 0.16),
                                      border: Border.all(color: AppTheme.turfGreen, width: 1.4),
                                    ),
                                    child: const Icon(
                                      Icons.insights_rounded,
                                      color: AppTheme.turfGreenLight,
                                      size: 24,
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          (data['fullName'] ?? (isAr ? 'لاعب' : 'Player')).toString(),
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 18,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          isAr
                                              ? '${matches.length} مباريات مسجلة'
                                              : '${matches.length} recorded matches',
                                          style: const TextStyle(color: Colors.white60, fontSize: 12.5),
                                        ),
                                      ],
                                    ),
                                  ),
                                  StatusPillBadge(
                                    label: '${data['winRate'] ?? 0}% ${isAr ? 'فوز' : 'Win'}',
                                    tone: StatusPillTone.emerald,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),
                            Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: [
                                _StatBox(label: isAr ? 'الأهداف' : 'Goals', value: '${data['totalGoals'] ?? 0}'),
                                _StatBox(label: isAr ? 'الأسيست' : 'Assists', value: '${data['totalAssists'] ?? 0}'),
                                _StatBox(label: isAr ? 'فوز' : 'Wins', value: '${data['wins'] ?? 0}'),
                                _StatBox(label: isAr ? 'خسارة' : 'Losses', value: '${data['losses'] ?? 0}'),
                              ],
                            ),
                            const SizedBox(height: 22),
                            Text(
                              isAr ? 'أحدث المباريات والفيديوهات' : 'Recent Matches & Videos',
                              style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 10),
                            if (matches.isEmpty)
                              LiquidGlassBarSurface(
                                borderRadius: 20,
                                padding: const EdgeInsets.all(20),
                                child: Center(
                                  child: Text(
                                    isAr ? 'لا توجد مباريات مسجلة حتى الآن.' : 'No recorded matches yet.',
                                    style: const TextStyle(color: Colors.white60, fontSize: 13),
                                  ),
                                ),
                              )
                            else
                              ...matches.map((m) {
                                final video = m['video'] is Map ? Map<String, dynamic>.from(m['video'] as Map) : null;
                                final isWinner = m['isWinner'] == true;
                                final isDraw = m['winningTeam'] == 'Draw';
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: LiquidGlassBarSurface(
                                    borderRadius: 20,
                                    padding: const EdgeInsets.all(15),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            Expanded(
                                              child: Text(
                                                '${m['courtName']} • ${m['area']}',
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 14.5,
                                                ),
                                              ),
                                            ),
                                            StatusPillBadge(
                                              label: isWinner
                                                  ? (isAr ? 'فوز' : 'Win')
                                                  : isDraw
                                                      ? (isAr ? 'تعادل' : 'Draw')
                                                      : (isAr ? 'خسارة' : 'Loss'),
                                              tone: isWinner
                                                  ? StatusPillTone.emerald
                                                  : isDraw
                                                      ? StatusPillTone.amber
                                                      : StatusPillTone.red,
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          '${m['date']} (${m['fromHour']}:00 - ${m['toHour']}:00) • ${isAr ? 'أهداف' : 'Goals'}: ${m['goals']} • ${isAr ? 'أسيست' : 'Assists'}: ${m['assists']}',
                                          style: const TextStyle(color: Colors.white60, fontSize: 12.5),
                                        ),
                                        if (video != null) ...[
                                          const SizedBox(height: 10),
                                          OutlinedButton.icon(
                                            onPressed: () => _watchVideo(video, isAr),
                                            style: OutlinedButton.styleFrom(
                                              side: BorderSide(color: AppTheme.turfGreen.withValues(alpha: 0.45)),
                                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                            ),
                                            icon: const Icon(Icons.play_circle_outline_rounded, color: AppTheme.turfGreenLight),
                                            label: Text(
                                              (video['title'] ?? (isAr ? 'مشاهدة فيديو الماتش' : 'Watch Match Video')).toString(),
                                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                );
                              }),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatBox extends StatelessWidget {
  final String label;
  final String value;
  const _StatBox({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 146,
      child: LiquidGlassBarSurface(
        borderRadius: 18,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: const TextStyle(color: AppTheme.turfGreenLight, fontSize: 22, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(color: Colors.white60, fontSize: 12.5)),
          ],
        ),
      ),
    );
  }
}
