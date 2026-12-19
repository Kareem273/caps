import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:yalla_match/core/localization/app_language.dart';
import 'package:yalla_match/core/location/court_location_service.dart';
import 'package:yalla_match/core/network/api_service.dart';
import 'package:yalla_match/core/theme/app_theme.dart';
import 'package:yalla_match/core/theme/responsive.dart';
import 'package:yalla_match/features/bookings/presentation/booking_page.dart';
import 'package:yalla_match/features/courts/presentation/courts_map_page.dart';
import 'package:yalla_match/shared/models/court_sport.dart';
import 'package:yalla_match/shared/widgets/liquid_glass_nav_bar.dart';
import 'package:yalla_match/shared/widgets/yalla_ui_kit.dart';

class FootballCourtPage extends StatefulWidget {
  final String userId;
  final CourtSport sport;

  const FootballCourtPage({super.key, required this.userId, required this.sport});

  @override
  State<FootballCourtPage> createState() => _FootballCourtPageState();
}

class _FootballCourtPageState extends State<FootballCourtPage> {
  late CourtSport _selectedSport;
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  bool _sortByNearest = true;
  LatLngPoint? _userPos;
  List allCourts = [];
  bool isLoading = true;
  String? errorMessage;

  @override
  void initState() {
    super.initState();
    _selectedSport = widget.sport;
    _searchCtrl.addListener(() {
      if (mounted && _searchQuery != _searchCtrl.text) {
        setState(() => _searchQuery = _searchCtrl.text);
      }
    });
    _loadUserLocation();
    fetchCourts();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadUserLocation({bool forceRefresh = false}) async {
    final pos = await CourtLocationService.getCurrentPosition(forceRefresh: forceRefresh);
    if (mounted && pos != null) {
      setState(() => _userPos = pos);
      if (allCourts.isNotEmpty) {
        final updated = await CourtLocationService.prefetchDrivingDistances(allCourts, pos);
        if (updated && mounted) setState(() {});
      }
    }
  }

  Future<void> fetchCourts() async {
    setState(() {
      isLoading = true;
      errorMessage = null;
    });
    try {
      final data = await ApiService.getCourts(sportType: _selectedSport.apiValue);
      if (!mounted) return;
      setState(() {
        allCourts = data;
        isLoading = false;
      });
      if (_userPos != null) {
        final updated = await CourtLocationService.prefetchDrivingDistances(data, _userPos);
        if (updated && mounted) setState(() {});
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        errorMessage = 'Could not fetch courts. Make sure the API is running.';
        isLoading = false;
      });
    }
  }

  void _switchSport(CourtSport sport) {
    if (_selectedSport.apiValue == sport.apiValue) return;
    setState(() => _selectedSport = sport);
    fetchCourts();
  }

  Future<void> openLocation(String? value) async {
    if (value == null || value.trim().isEmpty) return;
    final uri = Uri.tryParse(value);
    if (uri == null || !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open the court location.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    final isAr = AppLanguageManager.isArabic;
    final visibleCourts = CourtLocationService.filterAndSortCourts(
      allCourts,
      query: _searchQuery,
      userPos: _userPos,
      sortByNearest: _sortByNearest,
    );

    return Scaffold(
      backgroundColor: AppTheme.bg,
      body: AmbientBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              YallaTabHeader(
                title: isAr
                    ? 'ملاعب ${_selectedSport.arabicLabel}'
                    : '${_selectedSport.label} Courts',
                showLogo: false,
                showAccountButton: false,
              ),

              Expanded(
                child: ResponsiveBody(
                  maxWidth: 960,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [

                Padding(
                  padding: EdgeInsets.fromLTRB(
                    r.pageHorizontalPadding,
                    0,
                    r.pageHorizontalPadding,
                    r.scaled(10, min: 8, max: 12),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: LiquidGlassTextField(
                          controller: _searchCtrl,
                          label: '',
                          hint: isAr ? 'ابحث باسم الملعب أو المنطقة...' : 'Search court name or area...',
                          icon: Icons.search_rounded,
                          borderRadius: 22,
                          padding: EdgeInsets.symmetric(
                            horizontal: r.scaled(14, min: 11, max: 16),
                            vertical: r.scaled(10, min: 8, max: 12),
                          ),
                          trailingWidget: _searchQuery.isEmpty
                              ? null
                              : GestureDetector(
                                  onTap: () {
                                    _searchCtrl.clear();
                                    setState(() => _searchQuery = '');
                                  },
                                  child: const Icon(
                                    Icons.close_rounded,
                                    color: Colors.white60,
                                    size: 18,
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => CourtsMapPage(
                                courts: allCourts
                                    .whereType<Map>()
                                    .map((e) => Map<String, dynamic>.from(e))
                                    .toList(),
                              ),
                            ),
                          );
                        },
                        child: LiquidGlassBarSurface(
                          borderRadius: 20,
                          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
                          child: Row(
                            children: [
                              const Icon(Icons.map_outlined, color: AppTheme.turfGreenLight, size: 19),
                              const SizedBox(width: 5),
                              Text(
                                isAr ? 'الخريطة' : 'Map',
                                style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                SizedBox(
                  height: r.scaled(36, min: 32, max: 42),
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: EdgeInsets.symmetric(horizontal: r.pageHorizontalPadding),
                    children: [
                      _SportFilterChip(
                        label: isAr ? 'الأقرب' : 'Nearest',
                        icon: Icons.near_me_rounded,
                        selected: _sortByNearest,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          final next = !_sortByNearest;
                          setState(() => _sortByNearest = next);
                          if (next) _loadUserLocation(forceRefresh: true);
                        },
                      ),
                      const SizedBox(width: 8),
                      ...CourtSport.values.expand((sport) => [
                            _SportFilterChip(
                              label: isAr ? sport.arabicLabel : sport.label,
                              selected: _selectedSport.apiValue == sport.apiValue,
                              onTap: () => _switchSport(sport),
                            ),
                            const SizedBox(width: 8),
                          ]),
                    ],
                  ),
                ),
                SizedBox(height: r.scaled(14, min: 10, max: 18)),

                Expanded(
                  child: isLoading
                      ? const Center(child: CircularProgressIndicator(color: AppTheme.turfGreen))
                      : errorMessage != null
                          ? Center(
                              child: Padding(
                                padding: EdgeInsets.all(r.scaled(24, min: 16, max: 30)),
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(maxWidth: 440),
                                  child: LiquidGlassCard(
                                    borderRadius: 22,
                                    padding: EdgeInsets.all(r.scaled(20, min: 16, max: 24)),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          errorMessage!,
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            color: Colors.white70,
                                            fontSize: r.scaled(14, min: 12.5, max: 15.5),
                                          ),
                                        ),
                                        const SizedBox(height: 14),
                                        LiquidGlassButton(
                                          label: isAr ? 'إعادة المحاولة' : 'Retry',
                                          icon: Icons.refresh,
                                          height: 44,
                                          onPressed: fetchCourts,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            )
                          : visibleCourts.isEmpty
                              ? Center(
                                  child: Text(
                                    _searchQuery.trim().isNotEmpty
                                        ? (isAr ? 'لا توجد ملاعب مطابقة للبحث' : 'No courts match your search')
                                        : (isAr ? 'لا توجد ملاعب متاحة حالياً' : 'No courts available'),
                                    style: TextStyle(
                                      color: Colors.white60,
                                      fontSize: r.scaled(15, min: 13.5, max: 16.5),
                                    ),
                                  ),
                                )
                              : LayoutBuilder(
                                  builder: (context, constraints) {
                                    final isMultiCol = constraints.maxWidth >= 600;
                                    final spacing = r.scaled(14, min: 12, max: 18);
                                    if (!isMultiCol) {
                                      final cardWidth = constraints.maxWidth - (r.pageHorizontalPadding * 2);
                                      final bannerHeight = (cardWidth * 0.30).clamp(96.0, 142.0);
                                      return ListView.separated(
                                        padding: EdgeInsets.fromLTRB(
                                          r.pageHorizontalPadding,
                                          4,
                                          r.pageHorizontalPadding,
                                          r.scaled(28, min: 20, max: 36),
                                        ),
                                        itemCount: visibleCourts.length,
                                        separatorBuilder: (_, _) => SizedBox(height: spacing),
                                        itemBuilder: (context, index) => _buildCourtCard(
                                          context,
                                          visibleCourts[index],
                                          isAr: isAr,
                                          bannerHeight: bannerHeight,
                                          r: r,
                                        ),
                                      );
                                    }

                                    final cols = (constraints.maxWidth / 440).ceil().clamp(2, 3);
                                    final usableWidth = constraints.maxWidth - (r.pageHorizontalPadding * 2);
                                    final tileWidth = (usableWidth - (cols - 1) * spacing) / cols;
                                    final bannerHeight = (tileWidth * 0.32).clamp(102.0, 144.0);
                                    final tileHeight = bannerHeight + r.scaled(138, min: 128, max: 152);

                                    return GridView.builder(
                                      padding: EdgeInsets.fromLTRB(
                                        r.pageHorizontalPadding,
                                        4,
                                        r.pageHorizontalPadding,
                                        r.scaled(28, min: 20, max: 36),
                                      ),
                                      itemCount: visibleCourts.length,
                                      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                                        maxCrossAxisExtent: 440,
                                        crossAxisSpacing: spacing,
                                        mainAxisSpacing: spacing,
                                        mainAxisExtent: tileHeight,
                                      ),
                                      itemBuilder: (context, index) => _buildCourtCard(
                                        context,
                                        visibleCourts[index],
                                        isAr: isAr,
                                        bannerHeight: bannerHeight,
                                        r: r,
                                      ),
                                    );
                                  },
                                ),
                ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCourtCard(
    BuildContext context,
    dynamic court, {
    required bool isAr,
    required double bannerHeight,
    required AppResponsive r,
  }) {
    final courtId = (court['id'] ?? court['Id'] ?? '').toString();
    final courtName = (court['Name'] ?? court['name'] ?? 'Court').toString();
    final place = (court['palce'] ?? court['place'] ?? '').toString();
    final price = (court['price'] ?? 0).toString();
    final locationUrl = court['locationUrl']?.toString();
    final courtSport = CourtSport.fromApiValue(court['sportType']?.toString());
    final distanceKm = CourtLocationService.distanceKmToCourt(court, _userPos);

    return LiquidGlassBarSurface(
      borderRadius: 22,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(21)),
            child: SizedBox(
              height: bannerHeight,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  PitchWireframeBox(
                    width: double.infinity,
                    height: bannerHeight,
                    borderRadius: 0,
                    sport: courtSport,
                  ),
                  if (courtId.isNotEmpty)
                    Image.network(
                      ApiService.courtImageUrl(courtId),
                      fit: BoxFit.cover,
                      headers: const {'Accept': 'image/*'},
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              r.scaled(16, min: 13, max: 18),
              r.scaled(14, min: 11, max: 16),
              r.scaled(16, min: 13, max: 18),
              r.scaled(16, min: 13, max: 18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        courtName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: r.scaled(16.5, min: 14.5, max: 18.5),
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    if (distanceKm != null) ...[
                      const SizedBox(width: 8),
                      StatusPillBadge(
                        label: CourtLocationService.formatDistance(distanceKm, isAr: isAr),
                        leadingIcon: Icons.near_me_rounded,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                if (locationUrl != null && locationUrl.trim().isNotEmpty)
                  GestureDetector(
                    onTap: () => openLocation(locationUrl),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.location_on_outlined,
                          color: AppTheme.turfGreen,
                          size: r.scaled(14, min: 13, max: 16),
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            isAr ? 'فتح في خرائط جوجل' : 'Open in Google Maps',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppTheme.turfGreen,
                              fontSize: r.scaled(12.5, min: 11.5, max: 13.5),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else if (place.isNotEmpty)
                  Row(
                    children: [
                      Icon(
                        Icons.location_on_outlined,
                        color: Colors.white54,
                        size: r.scaled(14, min: 13, max: 16),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          place,
                          style: TextStyle(
                            color: Colors.white54,
                            fontSize: r.scaled(12.5, min: 11.5, max: 13.5),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                SizedBox(height: r.scaled(12, min: 9, max: 14)),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: RichText(
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        text: TextSpan(
                          children: [
                            TextSpan(
                              text: 'EGP $price ',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: r.scaled(17.5, min: 15, max: 19.5),
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            TextSpan(
                              text: isAr ? '/ ساعة' : '/ hour',
                              style: TextStyle(
                                color: Colors.white54,
                                fontSize: r.scaled(12.5, min: 11, max: 14),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => BookingPage(
                              court: court,
                              userId: widget.userId,
                            ),
                          ),
                        );
                      },
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: r.scaled(22, min: 16, max: 26),
                          vertical: r.scaled(9, min: 8, max: 11),
                        ),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [AppTheme.turfGreenLight, AppTheme.turfGreen],
                          ),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Text(
                          isAr ? 'احجز' : 'Book',
                          style: TextStyle(
                            color: const Color(0xFF04140A),
                            fontWeight: FontWeight.w900,
                            fontSize: r.scaled(13.5, min: 12, max: 15),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SportFilterChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  const _SportFilterChip({
    required this.label,
    this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 170),
        alignment: Alignment.center,
        padding: EdgeInsets.symmetric(
          horizontal: r.scaled(15, min: 12, max: 18),
          vertical: r.scaled(6, min: 5, max: 8),
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: selected
              ? AppTheme.turfGreen.withValues(alpha: 0.22)
              : Colors.white.withValues(alpha: 0.06),
          border: Border.all(
            color: selected
                ? AppTheme.turfGreen.withValues(alpha: 0.72)
                : Colors.white.withValues(alpha: 0.16),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: r.scaled(14, min: 12, max: 16),
                color: selected ? AppTheme.turfGreenLight : Colors.white60,
              ),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: TextStyle(
                color: selected ? AppTheme.turfGreenLight : Colors.white60,
                fontSize: r.scaled(12.5, min: 11, max: 14),
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
