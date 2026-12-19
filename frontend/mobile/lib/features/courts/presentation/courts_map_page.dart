import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:yalla_match/core/localization/app_language.dart';
import 'package:yalla_match/core/location/court_location_service.dart';
import 'package:yalla_match/core/session/customer_session.dart';
import 'package:yalla_match/core/theme/app_theme.dart';
import 'package:yalla_match/features/bookings/presentation/booking_page.dart';
import 'package:yalla_match/shared/widgets/liquid_glass_nav_bar.dart';
import 'package:yalla_match/shared/widgets/yalla_ui_kit.dart';

class CourtsMapPage extends StatefulWidget {
  final List<Map<String, dynamic>> courts;
  const CourtsMapPage({super.key, required this.courts});

  @override
  State<CourtsMapPage> createState() => _CourtsMapPageState();
}

class _CourtsMapPageState extends State<CourtsMapPage> {
  final MapController _mapController = MapController();
  LatLng? _myPos;
  Map<String, dynamic>? _selectedCourt;

  @override
  void initState() {
    super.initState();
    _loadMyPos();
  }

  Future<void> _loadMyPos() async {
    final pos = await CourtLocationService.getCurrentPosition();
    if (!mounted || pos == null) return;
    final ll = LatLng(pos.lat, pos.lng);
    setState(() => _myPos = ll);
    _mapController.move(ll, 12.5);
  }

  LatLng _initialCenter() {
    for (final c in widget.courts) {
      final p = CourtLocationService.parseCoordinates(c['locationUrl']?.toString());
      if (p != null) return LatLng(p.lat, p.lng);
    }
    return const LatLng(30.0444, 31.2357); // Cairo fallback
  }

  @override
  Widget build(BuildContext context) {
    final isAr = AppLanguageManager.isArabic;

    final markers = <Marker>[];
    for (final c in widget.courts) {
      final pt = CourtLocationService.parseCoordinates(c['locationUrl']?.toString());
      if (pt == null) continue;
      final isSelected = _selectedCourt?['id'] == c['id'];
      markers.add(
        Marker(
          point: LatLng(pt.lat, pt.lng),
          width: isSelected ? 48 : 40,
          height: isSelected ? 48 : 40,
          child: GestureDetector(
            onTap: () => setState(() => _selectedCourt = c),
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected ? AppTheme.turfGreenLight : AppTheme.turfGreen,
                border: Border.all(color: Colors.white, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.turfGreen.withValues(alpha: 0.45),
                    blurRadius: 10,
                  ),
                ],
              ),
              child: const Icon(Icons.sports_soccer_rounded, color: Colors.white, size: 20),
            ),
          ),
        ),
      );
    }

    if (_myPos != null) {
      markers.add(
        Marker(
          point: _myPos!,
          width: 28,
          height: 28,
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.blueAccent,
              border: Border.all(color: Colors.white, width: 2.5),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.bg,
      body: SafeArea(
        child: Stack(
          children: [
            FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: _initialCenter(),
                initialZoom: 12.0,
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.yallamatch.app',
                ),
                MarkerLayer(markers: markers),
              ],
            ),
            Positioned(
              top: 8,
              left: 8,
              right: 8,
              child: YallaTabHeader(
                title: isAr ? 'خريطة الملاعب' : 'Courts Map',
                showLogo: false,
                showAccountButton: false,
              ),
            ),
            Positioned(
              right: 16,
              bottom: _selectedCourt != null ? 178 : 24,
              child: FloatingActionButton.small(
                backgroundColor: AppTheme.turfGreen,
                foregroundColor: Colors.white,
                onPressed: _loadMyPos,
                child: const Icon(Icons.my_location_rounded),
              ),
            ),
            if (_selectedCourt != null)
              Positioned(
                left: 16,
                right: 16,
                bottom: 20,
                child: LiquidGlassBarSurface(
                  borderRadius: 22,
                  elevated: true,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _selectedCourt!['name']?.toString() ?? 'Court',
                              style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
                            ),
                          ),
                          Text(
                            'EGP ${_selectedCourt!['price'] ?? 0}/hr',
                            style: const TextStyle(color: AppTheme.turfGreenLight, fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _selectedCourt!['place']?.toString() ?? '',
                        style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () {
                                final url = _selectedCourt!['locationUrl']?.toString() ?? '';
                                final uri = Uri.tryParse(url);
                                if (uri != null) {
                                  launchUrl(uri, mode: LaunchMode.externalApplication);
                                }
                              },
                              icon: const Icon(Icons.directions_rounded, size: 17, color: AppTheme.turfGreenLight),
                              label: Text(
                                isAr ? 'الاتجاهات' : 'Directions',
                                style: const TextStyle(color: Colors.white),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.turfGreen,
                                foregroundColor: Colors.white,
                              ),
                              onPressed: () async {
                                final sessionId = await CustomerSession.getOrCreate();
                                if (!context.mounted) return;
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => BookingPage(
                                      court: _selectedCourt!,
                                      userId: sessionId,
                                    ),
                                  ),
                                );
                              },
                              child: Text(isAr ? 'احجز الآن' : 'Book Now'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
