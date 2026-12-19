import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:yalla_match/core/localization/app_language.dart';
import 'package:yalla_match/core/network/api_service.dart';
import 'package:yalla_match/core/realtime/schedule_realtime_service.dart';
import 'package:yalla_match/core/theme/app_theme.dart';
import 'package:yalla_match/core/theme/responsive.dart';
import 'package:yalla_match/features/bookings/presentation/payment_transfer_page.dart';
import 'package:yalla_match/shared/widgets/liquid_glass_nav_bar.dart';
import 'package:yalla_match/shared/widgets/yalla_ui_kit.dart';

class BookingPage extends StatefulWidget {
  final Map court;
  final String userId;

  const BookingPage({
    super.key,
    required this.court,
    required this.userId,
  });

  @override
  State<BookingPage> createState() => _BookingPageState();
}

class _BookingPageState extends State<BookingPage> {
  final Set<String> _held = {};
  final Set<String> _booked = {};
  final Set<String> _blocked = {};
  ScheduleRealtimeService? _realtime;

  int selectedDay = 0;
  int? _startHour;
  int? _endHour;
  bool _isRecorded = false;
  bool get _isFootballCourt {
    final raw = (widget.court['sportType']?.toString() ?? 'Football').trim().toLowerCase();
    return raw.isEmpty || raw == 'football';
  }
  bool isLoading = true;
  bool isBooking = false;
  String? message;

  final days = List.generate(7, (i) => DateTime.now().add(Duration(days: i)));
  static const List<String> _dayNamesEn = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
  static const List<String> _dayNamesAr = ['أحد', 'إثنين', 'ثلاثاء', 'أربعاء', 'خميس', 'جمعة', 'سبت'];

  @override
  void initState() {
    super.initState();
    _realtime = ScheduleRealtimeService(
      baseApiUrl: ApiService.baseUrl,
      customerSessionId: widget.userId,
      onSlotChanged: _handleRealtimeSlotEvent,
      onReconcile: fetch,
    );
    fetch();
    _realtime?.subscribeCourt(widget.court['id'].toString(), getDate(selectedDay));
  }

  void _handleRealtimeSlotEvent({
    required String courtId,
    required String date,
    required int fromHour,
    required int toHour,
    required String status,
    required int scheduleVersion,
  }) {
    if (!mounted) return;
    if (courtId != widget.court['id'].toString() || date != getDate(selectedDay)) return;

    setState(() {
      for (var h = fromHour; h <= toHour; h++) {
        final key = '$date|$h';
        _held.remove(key);
        _booked.remove(key);
        _blocked.remove(key);
        if (status == 'Held') {
          _held.add(key);
        } else if (status == 'Booked') {
          _booked.add(key);
        } else if (status != 'Available') {
          _blocked.add(key);
        }

        if (status != 'Available' &&
            _startHour != null &&
            _endHour != null &&
            h >= _startHour! &&
            h <= _endHour!) {
          _startHour = null;
          _endHour = null;
        }
      }
    });
  }

  Future<void> fetch() async {
    setState(() => isLoading = true);
    try {
      final date = getDate(selectedDay);
      final courtId = widget.court['id'].toString();
      final data = await ApiService.getCourtSlots(courtId: courtId, date: date);
      if (!mounted) return;
      setState(() {
        _held.clear();
        _booked.clear();
        _blocked.clear();
        int? version;
        for (final slot in data) {
          final status = slot['status']?.toString() ?? 'Available';
          version ??= (slot['scheduleVersion'] as num?)?.toInt();
          final key = '$date|${slot['hour']}';
          if (status == 'Held') {
            _held.add(key);
          } else if (status == 'Booked') {
            _booked.add(key);
          } else if (status != 'Available') {
            _blocked.add(key);
          }
        }
        if (version != null) {
          _realtime?.seedVersion(courtId, date, version);
        }
        final now = DateTime.now();
        final selectedDate = days[selectedDay];
        final isToday = selectedDate.year == now.year &&
            selectedDate.month == now.month &&
            selectedDate.day == now.day;
        if (isToday) {
          for (var hour = 0; hour <= now.hour; hour++) {
            final key = '$date|$hour';
            _held.remove(key);
            _booked.remove(key);
            _blocked.add(key);
          }
        }
        isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => isLoading = false);
    }
  }

  bool _isUnavailable(String date, int hour) {
    final key = '$date|$hour';
    return _held.contains(key) || _booked.contains(key) || _blocked.contains(key);
  }

  String _format24Hour(int h) => '${(h % 24).toString().padLeft(2, '0')}:00';

  String getDate(int dayIndex) => days[dayIndex].toString().split(' ')[0];

  @override
  void dispose() {
    _realtime?.dispose();
    super.dispose();
  }

  Future<void> selectDay(int dayIndex) async {
    setState(() {
      selectedDay = dayIndex;
      _startHour = null;
      _endHour = null;
      message = null;
    });
    await fetch();
    await _realtime?.subscribeCourt(widget.court['id'].toString(), getDate(dayIndex));
  }

  void _toggleHour(String date, int h) {
    if (_isUnavailable(date, h)) return;
    setState(() {
      message = null;
      if (_startHour == null || _endHour == null) {
        _startHour = h;
        _endHour = h;
      } else if (_startHour == h && _endHour == h) {
        _startHour = null;
        _endHour = null;
      } else if (h == _startHour) {
        _startHour = h + 1;
      } else if (h == _endHour) {
        _endHour = h - 1;
      } else if (h == _startHour! - 1) {
        _startHour = h;
      } else if (h == _endHour! + 1) {
        _endHour = h;
      } else {
        _startHour = h;
        _endHour = h;
      }
    });
  }

  Future<void> book() async {
    final isAr = AppLanguageManager.isArabic;
    if (_startHour == null || _endHour == null) {
      setState(() => message = isAr ? 'اختر ساعة متاحة أولاً' : 'Please select an hour first');
      return;
    }

    final date = getDate(selectedDay);
    for (var h = _startHour!; h <= _endHour!; h++) {
      if (_isUnavailable(date, h)) {
        setState(() => message = isAr ? 'بعض الساعات المختارة غير متاحة!' : 'Selected hour is no longer available!');
        return;
      }
    }

    setState(() {
      isBooking = true;
      message = null;
    });

    try {
      final reservation = await ApiService.createReservation(
        courtId: widget.court['id'].toString(),
        customerSessionId: widget.userId,
        date: date,
        from: _startHour!,
        to: _endHour!,
        isRecorded: _isFootballCourt && _isRecorded,
      );

      setState(() {
        _startHour = null;
        _endHour = null;
        isBooking = false;
      });

      await fetch();
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PaymentTransferPage(
            reservation: reservation,
            customerSessionId: widget.userId,
          ),
        ),
      );
    } catch (e) {
      setState(() {
        message = e.toString().replaceFirst('Exception: ', '');
        isBooking = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    final isAr = AppLanguageManager.isArabic;
    final date = getDate(selectedDay);
    final courtName = (widget.court['Name'] ?? widget.court['name'] ?? 'Court').toString();
    final unitPrice = (widget.court['price'] as num?)?.toInt() ?? 0;
    final slotCount = (_startHour != null && _endHour != null) ? (_endHour! - _startHour! + 1) : 0;
    final totalAmount = unitPrice * slotCount;

    final ctaLabel = slotCount > 0
        ? (isAr
            ? 'المتابعة للدفع · $slotCount ${slotCount == 1 ? 'ساعة' : 'ساعات'} · EGP $totalAmount'
            : 'Proceed to payment · $slotCount ${slotCount == 1 ? 'slot' : 'slots'} · EGP $totalAmount')
        : (isAr ? 'اختر ساعة متاحة' : 'Select a slot to continue');

    return Scaffold(
      backgroundColor: AppTheme.bg,
      body: AmbientBackground(
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Normal App Bar without rounded pill frame or top logo
              YallaTabHeader(
                title: isAr ? 'احجز موعداً' : 'Book a slot',
                showLogo: false,
                showAccountButton: false,
              ),

              Expanded(
                child: ResponsiveBody(
                  maxWidth: 780,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [

                // Court Name + Live Indicator
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: r.pageHorizontalPadding),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          courtName,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: r.scaled(16.5, min: 14.5, max: 18.5),
                            fontWeight: FontWeight.w800,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 10),
                      StatusPillBadge(
                        label: isAr ? 'مباشر' : 'Live',
                        leadingIcon: Icons.circle,
                        tone: StatusPillTone.emerald,
                        padding: EdgeInsets.symmetric(
                          horizontal: r.scaled(10, min: 8, max: 12),
                          vertical: 4,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: r.scaled(14, min: 10, max: 18)),

                if (isLoading)
                  const Expanded(
                    child: Center(child: CircularProgressIndicator(color: AppTheme.turfGreen)),
                  )
                else ...[
                  // 7-Day Selector Strip
                  SizedBox(
                    height: r.scaled(76, min: 66, max: 88),
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      padding: EdgeInsets.symmetric(horizontal: r.pageHorizontalPadding - 4),
                      itemCount: days.length,
                      itemBuilder: (context, i) {
                        final sel = i == selectedDay;
                        final d = days[i];
                        final name = (isAr ? _dayNamesAr : _dayNamesEn)[d.weekday % 7];
                        return GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            selectDay(i);
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                            child: LiquidGlassBarSurface(
                              borderRadius: 18,
                              elevated: sel,
                              tintColor: sel ? AppTheme.turfGreen : null,
                              child: SizedBox(
                                width: r.scaled(52, min: 44, max: 66),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: sel ? AppTheme.turfGreenLight : Colors.white60,
                                        fontSize: r.scaled(11, min: 9.5, max: 12.5),
                                        fontWeight: sel ? FontWeight.w800 : FontWeight.w500,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      d.day.toString(),
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w900,
                                        fontSize: r.scaled(16.5, min: 14, max: 19),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),

                  const SizedBox(height: 10),

                  // Single Frosted Glass Container Wrapping Responsive 24h Grid
                  Expanded(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.symmetric(horizontal: r.pageHorizontalPadding),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          LiquidGlassBarSurface(
                            borderRadius: 24,
                            padding: EdgeInsets.all(r.scaled(14, min: 10, max: 18)),
                            child: GridView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: 24,
                              gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: 120,
                                mainAxisExtent: r.scaled(42, min: 36, max: 48),
                                crossAxisSpacing: r.scaled(8, min: 6, max: 10),
                                mainAxisSpacing: r.scaled(8, min: 6, max: 10),
                              ),
                              itemBuilder: (context, i) {
                                final key = '$date|$i';
                                final isHeld = _held.contains(key);
                                final isBooked = _booked.contains(key);
                                final isBlocked = _blocked.contains(key);
                                final isSelected = _startHour != null &&
                                    _endHour != null &&
                                    i >= _startHour! &&
                                    i <= _endHour!;

                                Color bg;
                                Color border;
                                Color fg;

                                if (isSelected) {
                                  bg = AppTheme.turfGreen.withValues(alpha: 0.32);
                                  border = AppTheme.turfGreenLight;
                                  fg = Colors.white;
                                } else if (isHeld) {
                                  bg = const Color(0xFFF59E0B).withValues(alpha: 0.14);
                                  border = const Color(0xFFF59E0B).withValues(alpha: 0.45);
                                  fg = const Color(0xFFFBBF24);
                                } else if (isBlocked) {
                                  bg = const Color(0xFFEF4444).withValues(alpha: 0.12);
                                  border = const Color(0xFFEF4444).withValues(alpha: 0.32);
                                  fg = const Color(0xFFFCA5A5);
                                } else if (isBooked) {
                                  bg = Colors.white.withValues(alpha: 0.05);
                                  border = Colors.white.withValues(alpha: 0.12);
                                  fg = Colors.white38;
                                } else {
                                  bg = AppTheme.turfGreen.withValues(alpha: 0.12);
                                  border = AppTheme.turfGreen.withValues(alpha: 0.34);
                                  fg = Colors.white;
                                }

                                return GestureDetector(
                                  onTap: (isHeld || isBooked || isBlocked)
                                      ? null
                                      : () {
                                          HapticFeedback.selectionClick();
                                          _toggleHour(date, i);
                                        },
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 160),
                                    decoration: BoxDecoration(
                                      color: bg,
                                      borderRadius: BorderRadius.circular(18),
                                      border: Border.all(
                                        color: border,
                                        width: isSelected ? 1.4 : 1.0,
                                      ),
                                    ),
                                    child: Center(
                                      child: Text(
                                        _format24Hour(i),
                                        style: TextStyle(
                                          color: fg,
                                          fontSize: r.scaled(12.5, min: 11, max: 14),
                                          fontWeight: isSelected ? FontWeight.w900 : FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: 12),

                          // Legend Pill Row
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              StatusPillBadge(
                                label: isAr ? 'متاح' : 'Available',
                                tone: StatusPillTone.emerald,
                                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
                              ),
                              StatusPillBadge(
                                label: isAr ? 'معلّق' : 'Held',
                                tone: StatusPillTone.amber,
                                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
                              ),
                              StatusPillBadge(
                                label: isAr ? 'محجوز' : 'Booked',
                                tone: StatusPillTone.neutral,
                                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
                              ),
                              StatusPillBadge(
                                label: isAr ? 'مغلق' : 'Blocked',
                                tone: StatusPillTone.red,
                                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
                              ),
                            ],
                          ),
                          if (message != null) ...[
                            const SizedBox(height: 10),
                            Text(
                              message!,
                              style: TextStyle(
                                color: const Color(0xFFFCA5A5),
                                fontSize: r.scaled(12.5, min: 11.5, max: 13.5),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                        ],
                      ),
                    ),
                  ),

                  // Recorded / Not Recorded Toggle (Football only)
                  if (_isFootballCourt)
                    Padding(
                    padding: EdgeInsets.fromLTRB(
                      r.pageHorizontalPadding,
                      0,
                      r.pageHorizontalPadding,
                      6,
                    ),
                    child: LiquidGlassBarSurface(
                      borderRadius: 18,
                      padding: const EdgeInsets.all(6),
                      child: Row(
                        children: [
                          Expanded(
                            child: GestureDetector(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setState(() => _isRecorded = false);
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  color: !_isRecorded
                                      ? AppTheme.turfGreen.withValues(alpha: 0.22)
                                      : Colors.transparent,
                                  border: Border.all(
                                    color: !_isRecorded
                                        ? AppTheme.turfGreen.withValues(alpha: 0.65)
                                        : Colors.transparent,
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.videocam_off_outlined,
                                      size: 16,
                                      color: !_isRecorded ? AppTheme.turfGreenLight : Colors.white60,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      isAr ? 'بدون تسجيل' : 'Not Recorded',
                                      style: TextStyle(
                                        color: !_isRecorded ? Colors.white : Colors.white60,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: GestureDetector(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setState(() => _isRecorded = true);
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  color: _isRecorded
                                      ? AppTheme.turfGreen.withValues(alpha: 0.22)
                                      : Colors.transparent,
                                  border: Border.all(
                                    color: _isRecorded
                                        ? AppTheme.turfGreen.withValues(alpha: 0.65)
                                        : Colors.transparent,
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.videocam_outlined,
                                      size: 16,
                                      color: _isRecorded ? AppTheme.turfGreenLight : Colors.white60,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      isAr ? 'مُسجلة بالفيديو' : 'Recorded',
                                      style: TextStyle(
                                        color: _isRecorded ? Colors.white : Colors.white60,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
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

                  // Sticky Full-Width Proceed CTA
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      r.pageHorizontalPadding,
                      6,
                      r.pageHorizontalPadding,
                      r.scaled(16, min: 12, max: 20),
                    ),
                    child: _BookingGlassCtaButton(
                      label: ctaLabel,
                      isEnabled: slotCount > 0,
                      isLoading: isBooking,
                      onPressed: slotCount > 0 ? book : null,
                    ),
                  ),
                ],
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
}

class _BookingGlassCtaButton extends StatefulWidget {
  final String label;
  final bool isEnabled;
  final bool isLoading;
  final VoidCallback? onPressed;

  const _BookingGlassCtaButton({
    required this.label,
    required this.isEnabled,
    required this.isLoading,
    required this.onPressed,
  });

  @override
  State<_BookingGlassCtaButton> createState() => _BookingGlassCtaButtonState();
}

class _BookingGlassCtaButtonState extends State<_BookingGlassCtaButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    final active = widget.isEnabled && !widget.isLoading;

    return GestureDetector(
      onTapDown: active
          ? (_) {
              HapticFeedback.selectionClick();
              setState(() => _pressed = true);
            }
          : null,
      onTapUp: active
          ? (_) {
              setState(() => _pressed = false);
              widget.onPressed?.call();
            }
          : null,
      onTapCancel: () {
        if (_pressed) setState(() => _pressed = false);
      },
      child: AnimatedOpacity(
        opacity: widget.isEnabled ? 1.0 : 0.55,
        duration: const Duration(milliseconds: 160),
        child: AnimatedScale(
          scale: _pressed ? 0.975 : 1.0,
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          child: LiquidGlassBarSurface(
            borderRadius: 26,
            elevated: _pressed || widget.isEnabled,
            tintColor: widget.isEnabled ? AppTheme.turfGreen : null,
            child: SizedBox(
              height: r.scaled(52, min: 46, max: 58),
              child: Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: r.scaled(16, min: 12, max: 20)),
                  child: widget.isLoading
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.3),
                        )
                      : Text(
                          widget.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: r.scaled(14.5, min: 13, max: 16),
                          ),
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
