import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:yalla_match/core/localization/app_language.dart';
import 'package:yalla_match/core/network/api_service.dart';
import 'package:yalla_match/core/theme/app_theme.dart';
import 'package:yalla_match/core/updates/app_update_service.dart';
import 'package:yalla_match/core/theme/responsive.dart';
import 'package:yalla_match/features/courts/presentation/football_court.dart';
import 'package:yalla_match/shared/models/court_sport.dart';
import 'package:yalla_match/shared/widgets/liquid_glass_nav_bar.dart';
import 'package:yalla_match/shared/widgets/yalla_ui_kit.dart';

class HomePage extends StatefulWidget {
  final String userId;

  const HomePage({super.key, required this.userId});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final Map<String, int> _sportCounts = {};

  @override
  void initState() {
    super.initState();
    final cached = ApiService.peekCourtsCache();
    if (cached != null) {
      _applyCourtCounts(cached);
    } else {
      _loadCourtStats();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppUpdateService.checkForUpdate(context);
    });
  }

  void _applyCourtCounts(List<dynamic> list) {
    final counts = <String, int>{};
    for (final raw in list) {
      if (raw is! Map) continue;
      final sport = CourtSport.fromApiValue(raw['sportType']?.toString());
      counts[sport.apiValue] = (counts[sport.apiValue] ?? 0) + 1;
    }
    _sportCounts
      ..clear()
      ..addAll(counts);
  }

  Future<void> _loadCourtStats() async {
    try {
      final list = await ApiService.getCourts();
      if (!mounted) return;
      setState(() => _applyCourtCounts(list));
    } catch (_) {
      // Fallback subtitles stay active offline.
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    final isAr = AppLanguageManager.isArabic;

    return Scaffold(
      backgroundColor: AppTheme.bg,
      extendBody: true,
      bottomNavigationBar: buildYallaBottomNav(context, 0),
      body: AmbientBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Fixed Brand App Bar keeping the emblem in the same top-end spot on every page
              const YallaBrandBadge(),

              // Scrollable School Courts Section
              Expanded(
                child: ResponsiveBody(
                  maxWidth: 780,
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      r.pageHorizontalPadding,
                      r.scaled(8, min: 6, max: 12),
                      r.pageHorizontalPadding,
                      r.bottomNavClearance,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Section Title
                        Text(
                          isAr ? 'اختر لعبتك' : 'Choose Your Game',
                          style: TextStyle(
                            fontSize: r.scaled(16, min: 14.5, max: 18.5),
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        SizedBox(height: r.scaled(12, min: 10, max: 14)),

                        // Vertically Stacked Sport Pitch Cards adapted to viewport width
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final spacing = r.scaled(12, min: 10, max: 16);
                            final bannerWidth = (constraints.maxWidth * 0.30).clamp(96.0, 168.0);
                            final bannerHeight = r.scaled(74, min: 62, max: 90);

                            return ListView.separated(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: CourtSport.values.length,
                              separatorBuilder: (_, _) => SizedBox(height: spacing),
                              itemBuilder: (context, index) {
                                final sport = CourtSport.values[index];
                                final count = _sportCounts[sport.apiValue] ?? 0;
                                final subtitle = count > 0
                                    ? (isAr
                                        ? '$count ملاعب متاحة'
                                        : '$count ${count == 1 ? 'court' : 'courts'} available')
                                    : (isAr ? sport.subtitleAr : sport.subtitleEn);

                                return _SportPitchCard(
                                  sport: sport,
                                  title: isAr ? sport.arabicLabel : sport.label,
                                  subtitle: subtitle,
                                  bannerWidth: bannerWidth,
                                  bannerHeight: bannerHeight,
                                  onTap: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => FootballCourtPage(
                                          userId: widget.userId,
                                          sport: sport,
                                        ),
                                      ),
                                    );
                                  },
                                );
                              },
                            );
                          },
                        ),
                      ],
                    ),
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

class _SportPitchCard extends StatefulWidget {
  final CourtSport sport;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final double bannerWidth;
  final double bannerHeight;

  const _SportPitchCard({
    required this.sport,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.bannerWidth = 112,
    this.bannerHeight = 74,
  });

  @override
  State<_SportPitchCard> createState() => _SportPitchCardState();
}

class _SportPitchCardState extends State<_SportPitchCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    return GestureDetector(
      onTapDown: (_) {
        HapticFeedback.selectionClick();
        setState(() => _pressed = true);
      },
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.975 : 1.0,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        child: LiquidGlassBarSurface(
          borderRadius: 24,
          elevated: _pressed,
          showHighlight: false,
          blurSigma: 3.6,
          tintColor: null,
          padding: EdgeInsets.all(r.scaled(10, min: 8, max: 12)),
          child: Row(
            children: [
              PitchWireframeBox(
                width: widget.bannerWidth,
                height: widget.bannerHeight,
                borderRadius: 14,
                sport: widget.sport,
              ),
              SizedBox(width: r.scaled(14, min: 10, max: 16)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          widget.sport.icon,
                          color: AppTheme.turfGreen,
                          size: r.scaled(16, min: 14, max: 18),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            widget.title,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: r.scaled(15.5, min: 14, max: 17.5),
                              fontWeight: FontWeight.w800,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.subtitle,
                      style: TextStyle(
                        color: Colors.white60,
                        fontSize: r.scaled(12, min: 11, max: 13.5),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Icon(
                isRtl ? Icons.chevron_left_rounded : Icons.chevron_right_rounded,
                color: Colors.white54,
                size: r.scaled(20, min: 18, max: 22),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
