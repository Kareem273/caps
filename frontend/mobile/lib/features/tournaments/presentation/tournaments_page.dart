import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:yalla_match/core/localization/app_language.dart';
import 'package:yalla_match/core/network/api_service.dart';
import 'package:yalla_match/core/session/customer_session.dart';
import 'package:yalla_match/core/theme/app_theme.dart';
import 'package:yalla_match/core/theme/responsive.dart';
import 'package:yalla_match/core/utils/phone_validation.dart';
import 'package:yalla_match/features/auth/presentation/customer_auth_page.dart';
import 'package:yalla_match/features/bookings/presentation/payment_transfer_page.dart';
import 'package:yalla_match/features/tournaments/presentation/tournament_details_page.dart';
import 'package:yalla_match/shared/models/court_sport.dart';
import 'package:yalla_match/shared/widgets/liquid_glass_nav_bar.dart';
import 'package:yalla_match/shared/widgets/yalla_ui_kit.dart';

class TournamentsPage extends StatefulWidget {
  const TournamentsPage({super.key});

  @override
  State<TournamentsPage> createState() => _TournamentsPageState();
}

class _TournamentsPageState extends State<TournamentsPage> {
  String _selectedSportApi = 'All';
  bool _isLoading = true;
  String? _errorMessage;
  String _sessionId = '';
  List<Map<String, dynamic>> _tournaments = [];

  @override
  void initState() {
    super.initState();
    final cached = ApiService.peekTournamentsCache();
    if (cached != null) {
      _tournaments = cached.whereType<Map<String, dynamic>>().toList();
      _isLoading = false;
      CustomerSession.getOrCreate().then((s) {
        if (mounted) _sessionId = s;
      });
    } else {
      _loadTournaments();
    }
  }

  Future<void> _loadTournaments({bool forceRefresh = false}) async {
    if (_tournaments.isEmpty || forceRefresh) {
      setState(() {
        if (_tournaments.isEmpty) _isLoading = true;
        _errorMessage = null;
      });
    }
    try {
      final session = await CustomerSession.getOrCreate();
      final list = await ApiService.getTournaments(
        customerSessionId: session,
        forceRefresh: forceRefresh,
      );
      if (!mounted) return;
      setState(() {
        _sessionId = session;
        _tournaments = list.whereType<Map<String, dynamic>>().toList();
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        if (_tournaments.isEmpty) {
          _errorMessage = e.toString().replaceFirst('Exception: ', '');
        }
      });
    }
  }

  List<Map<String, dynamic>> get _visibleTournaments {
    if (_selectedSportApi == 'All') return _tournaments;
    return _tournaments
        .where((t) => CourtSport.fromApiValue(t['sportType']?.toString()).apiValue == _selectedSportApi)
        .toList();
  }

  void _openActivationPayment(Map<String, dynamic> tournament) {
    final profile = CustomerSession.authNotifier.value;
    final fee = tournament['activationFeeAmount'] ?? 100;
    final payload = <String, dynamic>{
      'id': tournament['id'],
      'tournamentActivationId': tournament['id'],
      'courtName': tournament['courtName'],
      'courtPaymentPhone': tournament['courtPaymentPhone'],
      'date': tournament['date'],
      'fromHour': tournament['fromHour'],
      'toHour': tournament['toHour'],
      'price': fee,
      'totalPrice': fee,
      'customerName': profile?.name ?? tournament['title'],
      'customerPhone': profile?.phone ?? '',
      'status': tournament['status'],
      'paymentStatus': tournament['activationPaymentStatus'],
      'createdAtUtc': tournament['createdAtUtc'],
    };

    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => PaymentTransferPage(
              reservation: payload,
              customerSessionId: _sessionId,
            ),
          ),
        )
        .then((_) {
      if (mounted) _loadTournaments(forceRefresh: true);
    });
  }

  void _openTeamPayment(Map<String, dynamic> tournament, Map<String, dynamic> team) {
    final payload = <String, dynamic>{
      'id': team['id'],
      'tournamentId': tournament['id'],
      'teamId': team['id'],
      'courtName': tournament['courtName'],
      'courtPaymentPhone': tournament['courtPaymentPhone'],
      'date': tournament['date'],
      'fromHour': tournament['fromHour'],
      'toHour': tournament['toHour'],
      'price': team['amountDue'] ?? tournament['teamShareAmount'],
      'totalPrice': team['amountDue'] ?? tournament['teamShareAmount'],
      'customerName': team['captainName'] ?? team['teamName'],
      'customerPhone': team['captainPhone'],
      'status': team['status'],
      'paymentStatus': team['paymentStatus'],
      'trackingCode': team['trackingCode'],
      'qrToken': team['qrToken'],
      'createdAtUtc': team['joinedAtUtc'],
    };

    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => PaymentTransferPage(
              reservation: payload,
              customerSessionId: _sessionId,
            ),
          ),
        )
        .then((_) {
      if (mounted) _loadTournaments();
    });
  }

  void _openSignInRequiredDialog() {
    final isAr = AppLanguageManager.isArabic;
    showLiquidGlassDialog<void>(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: const Color(0xFFEF4444).withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: const Color(0xFFEF4444).withValues(alpha: 0.50)),
                ),
                child: const Icon(Icons.error_outline_rounded, color: Color(0xFFFCA5A5), size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  isAr ? 'لازم يكون عندك حساب' : 'Account Required',
                  style: const TextStyle(color: Color(0xFFFCA5A5), fontSize: 17, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFEF4444).withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFEF4444).withValues(alpha: 0.30)),
            ),
            child: Text(
              isAr
                  ? 'لا يمكن تنظيم أو إنشاء مسابقة كضيف. لازم تسجل دخول أو تعمل حساب لاعب الأول.'
                  : 'Guests cannot create a tournament. You must have a player account and sign in first.',
              style: const TextStyle(color: Colors.white, fontSize: 13.5, height: 1.5, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _TournamentGlassButton(
                  label: isAr ? 'إلغاء' : 'Cancel',
                  isPrimary: false,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _TournamentGlassButton(
                  label: isAr ? 'تسجيل / إنشاء حساب' : 'Sign In / Sign Up',
                  isPrimary: true,
                  onPressed: () {
                    Navigator.of(context).pop();
                    Navigator.of(context)
                        .push(
                          MaterialPageRoute(
                            builder: (_) => const CustomerAuthPage(initialIsSignUp: false),
                          ),
                        )
                        .then((_) {
                      if (mounted) _loadTournaments();
                    });
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<Map<String, dynamic>?> _showCourtPickerSheet(
    BuildContext parentCtx, {
    required List<Map<String, dynamic>> courts,
    required Map<String, dynamic> selectedCourt,
  }) {
    final isAr = AppLanguageManager.isArabic;
    final searchCtrl = TextEditingController();
    String sportFilter = 'All';

    return showLiquidGlassModalSheet<Map<String, dynamic>>(
      context: parentCtx,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return SizedBox(
              height: MediaQuery.of(ctx).size.height * 0.65,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 42,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.white24,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      isAr ? 'اختر الملعب' : 'Choose Court',
                      style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 10),
                    LiquidGlassTextField(
                      controller: searchCtrl,
                      label: '',
                      hint: isAr ? 'ابحث باسم الملعب أو المنطقة...' : 'Search court or area...',
                      icon: Icons.search_rounded,
                      externalLabel: false,
                      borderRadius: 18,
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 34,
                      child: ValueListenableBuilder<TextEditingValue>(
                        valueListenable: searchCtrl,
                        builder: (_, _, _) => ListView(
                          scrollDirection: Axis.horizontal,
                          children: [
                            _SheetFilterChip(
                              label: isAr ? 'الكل' : 'All',
                              selected: sportFilter == 'All',
                              onTap: () => setSheetState(() => sportFilter = 'All'),
                            ),
                            ...CourtSport.values.map(
                              (s) => Padding(
                                padding: const EdgeInsetsDirectional.only(start: 6),
                                child: _SheetFilterChip(
                                  label: isAr ? s.arabicLabel : s.label,
                                  selected: sportFilter == s.apiValue,
                                  onTap: () => setSheetState(() => sportFilter = s.apiValue),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: ValueListenableBuilder<TextEditingValue>(
                        valueListenable: searchCtrl,
                        builder: (_, _, _) {
                          final query = searchCtrl.text.trim().toLowerCase();
                          final list = courts.where((c) {
                            final sport = CourtSport.fromApiValue(c['sportType']?.toString());
                            if (sportFilter != 'All' && sport.apiValue != sportFilter) return false;
                            if (query.isEmpty) return true;
                            final name = (c['name'] ?? '').toString().toLowerCase();
                            final place = (c['place'] ?? '').toString().toLowerCase();
                            return name.contains(query) || place.contains(query);
                          }).toList();

                          if (list.isEmpty) {
                            return Center(
                              child: Text(
                                isAr ? 'لا توجد ملاعب مطابقة' : 'No matching courts',
                                style: const TextStyle(color: Colors.white60, fontSize: 13.5),
                              ),
                            );
                          }

                          return ListView.separated(
                            itemCount: list.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 8),
                            itemBuilder: (_, idx) {
                              final court = list[idx];
                              final active = court['id'] == selectedCourt['id'];
                              final sport = CourtSport.fromApiValue(court['sportType']?.toString());
                              return GestureDetector(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  Navigator.of(sheetCtx).pop(court);
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
                                  decoration: BoxDecoration(
                                    color: active
                                        ? AppTheme.turfGreen.withValues(alpha: 0.16)
                                        : Colors.white.withValues(alpha: 0.05),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: active
                                          ? AppTheme.turfGreen.withValues(alpha: 0.55)
                                          : Colors.white.withValues(alpha: 0.12),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(sport.icon, color: AppTheme.turfGreenLight, size: 20),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              court['name']?.toString() ?? '',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 14,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              '${court['place'] ?? ''} · ${isAr ? sport.arabicLabel : sport.label}',
                                              style: const TextStyle(color: Colors.white60, fontSize: 11.5),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Text(
                                        'EGP ${(court['price'] as num?)?.round() ?? 0}/hr',
                                        style: const TextStyle(
                                          color: AppTheme.turfGreenLight,
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      if (active) ...[
                                        const SizedBox(width: 8),
                                        const Icon(Icons.check_circle_rounded,
                                            color: AppTheme.turfGreenLight, size: 18),
                                      ],
                                    ],
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(() => searchCtrl.dispose());
  }

  Future<void> _openCreateFriendlyDialog() async {
    if (CustomerSession.authNotifier.value == null) {
      _openSignInRequiredDialog();
      return;
    }

    final isAr = AppLanguageManager.isArabic;
    List<Map<String, dynamic>> courts = [];
    try {
      var raw = await ApiService.getCourts();
      if (raw.isEmpty) {
        raw = await ApiService.getCourts(forceRefresh: true);
      }
      courts = raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    } catch (_) {}

    if (!mounted) return;
    if (courts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isAr ? 'لا توجد ملاعب متاحة حالياً' : 'No active courts available right now'),
        ),
      );
      return;
    }

    final titleCtrl = TextEditingController();
    final teamCtrl = TextEditingController();
    final maxTeamsCtrl = TextEditingController(text: '8');
    final minDate = DateTime.now().add(const Duration(days: 3));
    DateTime selectedDate = minDate;

    Map<String, dynamic> selectedCourt = courts.first;
    int fromHour = 20;
    int toHour = 21;
    int durationDays = 1;
    String format = 'League (Round Robin)';
    String schedulingMode = 'AllAtOnce';
    String matchDays = isAr ? 'يوم واحد' : 'Single Day';
    bool isSubmitting = false;
    String? errorText;

    final dayOptions = isAr
        ? ['يوم واحد', 'الجمعة والسبت', 'نهاية الأسبوع', 'يومي']
        : ['Single Day', 'Fri & Sat', 'Weekends', 'Daily'];
    final formatOptions = [
      ('League (Round Robin)', isAr ? 'دوري (الكل يلاعب بعض)' : 'League (All play all)'),
      ('Knockout', isAr ? 'خروج المغلوب' : 'Knockout'),
      ('Groups + Knockout', isAr ? 'مجموعات + نوك أوت' : 'Groups + Knockout'),
    ];

    showLiquidGlassDialog<void>(
      context: context,
      child: StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          final r = AppResponsive.of(dialogCtx);
          final hoursCount = (toHour - fromHour + 1).clamp(1, 12);
          final courtPrice = ((selectedCourt['price'] as num?)?.toDouble() ?? 0) * hoursCount;
          final halfShare = (courtPrice / 2).round();
          final dateLabel =
              '${selectedDate.year}-${selectedDate.month.toString().padLeft(2, '0')}-${selectedDate.day.toString().padLeft(2, '0')}';

          return SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  isAr ? 'نظّم مسابقة ودية' : 'Host a friendly cup',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: r.scaled(17, min: 15, max: 19.5),
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                // Selected Court card + searchable picker sheet
                GestureDetector(
                  onTap: () async {
                    HapticFeedback.selectionClick();
                    final picked = await _showCourtPickerSheet(
                      dialogCtx,
                      courts: courts,
                      selectedCourt: selectedCourt,
                    );
                    if (picked != null) {
                      setDialogState(() => selectedCourt = picked);
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
                    decoration: BoxDecoration(
                      color: AppTheme.turfGreen.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppTheme.turfGreen.withValues(alpha: 0.40)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: AppTheme.turfGreen.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            CourtSport.fromApiValue(selectedCourt['sportType']?.toString()).icon,
                            color: AppTheme.turfGreenLight,
                            size: 19,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                selectedCourt['name']?.toString() ?? '',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${selectedCourt['place'] ?? ''} · EGP ${(selectedCourt['price'] as num?)?.round() ?? 0}/hr',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white60, fontSize: 11.5),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        StatusPillBadge(
                          label: isAr ? 'تغيير' : 'Change',
                          tone: StatusPillTone.emerald,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                LiquidGlassTextField(
                  controller: titleCtrl,
                  label: '',
                  hint: isAr ? 'اسم المسابقة (مثلاً: دوري الأصدقاء)' : 'Competition title',
                  icon: Icons.emoji_events_outlined,
                  externalLabel: false,
                  borderRadius: 16,
                ),
                const SizedBox(height: 8),
                LiquidGlassTextField(
                  controller: teamCtrl,
                  label: '',
                  hint: isAr ? 'اسم فريقك (اختياري للدفع الآن)' : 'Your team name (optional)',
                  icon: Icons.groups_2_outlined,
                  externalLabel: false,
                  borderRadius: 16,
                ),
                const SizedBox(height: 10),
                // Start Date Picker Button
                GestureDetector(
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: dialogCtx,
                      initialDate: selectedDate,
                      firstDate: minDate,
                      lastDate: DateTime.now().add(const Duration(days: 90)),
                    );
                    if (picked != null) {
                      setDialogState(() => selectedDate = picked);
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.calendar_today_outlined, color: AppTheme.turfGreenLight, size: 18),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            isAr ? 'تاريخ البداية: $dateLabel' : 'Start date: $dateLabel',
                            style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                        Text(
                          isAr ? 'تغيير' : 'Pick',
                          style: const TextStyle(color: AppTheme.turfGreenLight, fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                // Match Days chips
                SizedBox(
                  height: 34,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: dayOptions.map((opt) {
                      final active = matchDays == opt;
                      return Padding(
                        padding: const EdgeInsetsDirectional.only(end: 6),
                        child: GestureDetector(
                          onTap: () => setDialogState(() => matchDays = opt),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: active
                                  ? AppTheme.turfGreen.withValues(alpha: 0.22)
                                  : Colors.white.withValues(alpha: 0.05),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: active
                                    ? AppTheme.turfGreen.withValues(alpha: 0.65)
                                    : Colors.white.withValues(alpha: 0.14),
                              ),
                            ),
                            child: Text(
                              opt,
                              style: TextStyle(
                                color: active ? AppTheme.turfGreenLight : Colors.white70,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 10),
                // Start Hour & End Hour steppers
                Row(
                  children: [
                    Expanded(
                      child: _HourStepper(
                        label: isAr ? 'من الساعة' : 'From',
                        hour: fromHour,
                        onDecrement: fromHour > 0
                            ? () => setDialogState(() {
                                  fromHour -= 1;
                                  if (toHour < fromHour) toHour = fromHour;
                                })
                            : null,
                        onIncrement: fromHour < 23
                            ? () => setDialogState(() {
                                  fromHour += 1;
                                  if (toHour < fromHour) toHour = fromHour;
                                })
                            : null,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _HourStepper(
                        label: isAr ? 'إلى الساعة' : 'To',
                        hour: (toHour + 1).clamp(1, 24),
                        onDecrement: toHour > fromHour
                            ? () => setDialogState(() => toHour -= 1)
                            : null,
                        onIncrement: toHour < 23
                            ? () => setDialogState(() => toHour += 1)
                            : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                // Tournament Format selector
                Text(
                  isAr ? 'نظام البطولة' : 'Tournament format',
                  style: const TextStyle(color: Colors.white70, fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 34,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: formatOptions.map((opt) {
                      final active = format == opt.$1;
                      return Padding(
                        padding: const EdgeInsetsDirectional.only(end: 6),
                        child: GestureDetector(
                          onTap: () => setDialogState(() => format = opt.$1),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: active
                                  ? AppTheme.turfGreen.withValues(alpha: 0.22)
                                  : Colors.white.withValues(alpha: 0.05),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: active
                                    ? AppTheme.turfGreen.withValues(alpha: 0.65)
                                    : Colors.white.withValues(alpha: 0.14),
                              ),
                            ),
                            child: Text(
                              opt.$2,
                              style: TextStyle(
                                color: active ? AppTheme.turfGreenLight : Colors.white70,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 10),
                // Scheduling mode selector
                Text(
                  isAr ? 'مواعيد الماتشات' : 'Match scheduling',
                  style: const TextStyle(color: Colors.white70, fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setDialogState(() => schedulingMode = 'AllAtOnce'),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                          decoration: BoxDecoration(
                            color: schedulingMode == 'AllAtOnce'
                                ? AppTheme.turfGreen.withValues(alpha: 0.22)
                                : Colors.white.withValues(alpha: 0.05),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: schedulingMode == 'AllAtOnce'
                                  ? AppTheme.turfGreen.withValues(alpha: 0.65)
                                  : Colors.white.withValues(alpha: 0.14),
                            ),
                          ),
                          child: Text(
                            isAr ? 'كل المواعيد مرة واحدة' : 'All at once',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: schedulingMode == 'AllAtOnce' ? AppTheme.turfGreenLight : Colors.white70,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setDialogState(() => schedulingMode = 'PerMatch'),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                          decoration: BoxDecoration(
                            color: schedulingMode == 'PerMatch'
                                ? AppTheme.turfGreen.withValues(alpha: 0.22)
                                : Colors.white.withValues(alpha: 0.05),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: schedulingMode == 'PerMatch'
                                  ? AppTheme.turfGreen.withValues(alpha: 0.65)
                                  : Colors.white.withValues(alpha: 0.14),
                            ),
                          ),
                          child: Text(
                            isAr ? 'تحديد كل معاد لوحده' : 'Per match later',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: schedulingMode == 'PerMatch' ? AppTheme.turfGreenLight : Colors.white70,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                // Duration Days stepper
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      isAr ? 'مدة الدورة (بالأيام)' : 'Duration (days)',
                      style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    Row(
                      children: [
                        GestureDetector(
                          onTap: durationDays > 1 ? () => setDialogState(() => durationDays -= 1) : null,
                          child: Icon(
                            Icons.remove_circle_outline,
                            size: 20,
                            color: durationDays > 1 ? AppTheme.turfGreenLight : Colors.white24,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text(
                            isAr ? '$durationDays يوم' : '$durationDays d',
                            style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w800),
                          ),
                        ),
                        GestureDetector(
                          onTap: durationDays < 90 ? () => setDialogState(() => durationDays += 1) : null,
                          child: Icon(
                            Icons.add_circle_outline,
                            size: 20,
                            color: durationDays < 90 ? AppTheme.turfGreenLight : Colors.white24,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                // Custom Max Teams input + quick chips
                Row(
                  children: [
                    Expanded(
                      child: LiquidGlassTextField(
                        controller: maxTeamsCtrl,
                        label: '',
                        hint: isAr ? 'عدد الفرق (2 - 32)' : 'Teams count (2 - 32)',
                        icon: Icons.groups_outlined,
                        keyboardType: TextInputType.number,
                        externalLabel: false,
                        borderRadius: 16,
                      ),
                    ),
                    const SizedBox(width: 8),
                    ...[4, 8, 12, 16].map((count) {
                      final active = int.tryParse(maxTeamsCtrl.text.trim()) == count;
                      return Padding(
                        padding: const EdgeInsetsDirectional.only(start: 4),
                        child: GestureDetector(
                          onTap: () => setDialogState(() => maxTeamsCtrl.text = '$count'),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
                            decoration: BoxDecoration(
                              color: active
                                  ? AppTheme.turfGreen.withValues(alpha: 0.22)
                                  : Colors.white.withValues(alpha: 0.05),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: active
                                    ? AppTheme.turfGreen.withValues(alpha: 0.65)
                                    : Colors.white.withValues(alpha: 0.14),
                              ),
                            ),
                            child: Text(
                              '$count',
                              style: TextStyle(
                                color: active ? AppTheme.turfGreenLight : Colors.white70,
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: AppTheme.turfGreen.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppTheme.turfGreen.withValues(alpha: 0.35)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isAr
                            ? 'حجز $hoursCount س: ${courtPrice.round()} ج.م · نصيب الفريق (50%): $halfShare ج.م'
                            : '$hoursCount hr booking: EGP ${courtPrice.round()} · Team share (50%): EGP $halfShare',
                        style: const TextStyle(color: AppTheme.turfGreenLight, fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        isAr
                            ? 'رسوم تفعيل المسابقة: 100 ج.م (تُدفع الآن لتفعيل ونشر المسابقة)'
                            : 'Activation fee: EGP 100 (required to publish tournament)',
                        style: const TextStyle(color: Colors.amberAccent, fontSize: 11.5, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isAr
                            ? 'تُلغى تلقائياً إذا لم تكتمل قبلها بـ 48 س أو لم يُدفع قبلها بـ 24 س'
                            : 'Auto-cancels if roster < full 48h prior or unpaid 24h prior',
                        style: const TextStyle(color: Colors.white60, fontSize: 11, fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
                if (errorText != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    errorText!,
                    style: const TextStyle(color: Color(0xFFFCA5A5), fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _TournamentGlassButton(
                        label: isAr ? 'إلغاء' : 'Cancel',
                        isPrimary: false,
                        onPressed: () {
                          Navigator.of(dialogCtx).pop();
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _TournamentGlassButton(
                        label: isSubmitting
                            ? (isAr ? 'جاري النشر...' : 'Publishing...')
                            : (isAr ? 'نشر المسابقة' : 'Publish'),
                        isPrimary: true,
                        onPressed: isSubmitting
                            ? () {}
                            : () async {
                                final title = titleCtrl.text.trim();
                                final teamName = teamCtrl.text.trim();
                                final maxTeams = int.tryParse(maxTeamsCtrl.text.trim()) ?? 0;
                                if (title.length < 3) {
                                  setDialogState(() => errorText = isAr ? 'اكتب اسم المسابقة' : 'Enter a valid title');
                                  return;
                                }
                                if (maxTeams < 2 || maxTeams > 32) {
                                  setDialogState(() => errorText = isAr ? 'عدد الفرق بين 2 و 32' : 'Teams count must be 2-32');
                                  return;
                                }
                                setDialogState(() {
                                  isSubmitting = true;
                                  errorText = null;
                                });
                                try {
                                  final session = _sessionId.isNotEmpty
                                      ? _sessionId
                                      : await CustomerSession.getOrCreate();
                                  final profile = CustomerSession.authNotifier.value;
                                  var created = await ApiService.createFriendlyTournament(
                                    courtId: selectedCourt['id'].toString(),
                                    customerSessionId: session,
                                    title: title,
                                    format: format,
                                    level: 'All levels',
                                    matchDays: matchDays,
                                    schedulingMode: schedulingMode,
                                    durationDays: durationDays,
                                    date: dateLabel,
                                    fromHour: fromHour,
                                    toHour: toHour,
                                    maxTeams: maxTeams,
                                    teamName: teamName.isEmpty ? null : teamName,
                                    captainName: profile?.name,
                                    captainPhone: profile?.phone,
                                  );
                                  if (schedulingMode == 'AllAtOnce') {
                                    try {
                                      created = await ApiService.generateTournamentFixtures(
                                        tournamentId: created['id'].toString(),
                                        customerSessionId: session,
                                      );
                                    } catch (_) {}
                                  }
                                  if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();
                                  await _loadTournaments(forceRefresh: true);
                                  if (mounted) {
                                    _openActivationPayment(created);
                                  }
                                } catch (e) {
                                  setDialogState(() {
                                    isSubmitting = false;
                                    errorText = e.toString().replaceFirst('Exception: ', '');
                                  });
                                }
                              },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    ).whenComplete(() {
      titleCtrl.dispose();
      teamCtrl.dispose();
      maxTeamsCtrl.dispose();
    });
  }

  void _openJoinDialog(Map<String, dynamic> tournament) {
    final isAr = AppLanguageManager.isArabic;
    final profile = CustomerSession.authNotifier.value;
    final hasAccount = profile != null;
    final teamController = TextEditingController();
    final phoneController = TextEditingController(text: profile?.phone ?? '');
    final sport = CourtSport.fromApiValue(tournament['sportType']?.toString());
    final teamShare = (tournament['teamShareAmount'] as num?)?.round() ?? 0;
    final courtTotal = (tournament['courtBookingPrice'] as num?)?.round() ?? 0;
    bool isSubmitting = false;
    String? errorText;

    showLiquidGlassDialog<void>(
      context: context,
      child: StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          final r = AppResponsive.of(dialogCtx);
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppTheme.turfGreen.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppTheme.turfGreen.withValues(alpha: 0.45)),
                    ),
                    child: Icon(sport.icon, color: AppTheme.turfGreenLight, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tournament['title']?.toString() ?? '',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: r.scaled(16, min: 14, max: 18.5),
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${tournament['courtName'] ?? ''} · ${tournament['date'] ?? ''} ${tournament['fromHour']}:00',
                          style: const TextStyle(color: Colors.white60, fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: AppTheme.turfGreen.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppTheme.turfGreen.withValues(alpha: 0.38)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.payments_outlined, color: AppTheme.turfGreenLight, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        isAr
                            ? 'نصيب فريقك: $teamShare ج.م (50% من حجز $courtTotal ج.م)'
                            : 'Your team share: EGP $teamShare (50% of EGP $courtTotal court)',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              LiquidGlassTextField(
                controller: teamController,
                label: '',
                hint: isAr ? 'اسم الفريق' : 'Team name',
                icon: Icons.groups_2_outlined,
                externalLabel: false,
                borderRadius: 18,
              ),
              if (!hasAccount) ...[
                const SizedBox(height: 8),
                LiquidGlassTextField(
                  controller: phoneController,
                  label: '',
                  hint: isAr ? 'رقم كابتن الفريق (مطلوب)' : 'Captain phone (required)',
                  icon: Icons.phone_outlined,
                  keyboardType: TextInputType.phone,
                  externalLabel: false,
                  borderRadius: 18,
                ),
              ],
              if (errorText != null) ...[
                const SizedBox(height: 8),
                Text(
                  errorText!,
                  style: const TextStyle(color: Color(0xFFFCA5A5), fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _TournamentGlassButton(
                      label: isAr ? 'إلغاء' : 'Cancel',
                      isPrimary: false,
                      onPressed: () {
                        Navigator.of(dialogCtx).pop();
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _TournamentGlassButton(
                      label: isSubmitting
                          ? (isAr ? 'جاري التسجيل...' : 'Joining...')
                          : (isAr ? 'سجّل فريقك' : 'Join Team'),
                      isPrimary: true,
                      onPressed: isSubmitting
                          ? () {}
                          : () async {
                              final teamName = teamController.text.trim();
                              final captainPhone = phoneController.text.trim();
                              if (teamName.length < 2) {
                                setDialogState(() {
                                  errorText = isAr ? 'اكتب اسم الفريق أولاً' : 'Enter a valid team name';
                                });
                                return;
                              }
                              if (!hasAccount) {
                                final phoneErr = validateEgyptianMobile(captainPhone, required: true);
                                if (phoneErr != null) {
                                  setDialogState(() => errorText = phoneErr);
                                  return;
                                }
                              }
                              setDialogState(() {
                                isSubmitting = true;
                                errorText = null;
                              });
                              try {
                                final session = _sessionId.isNotEmpty
                                    ? _sessionId
                                    : await CustomerSession.getOrCreate();
                                final updated = await ApiService.joinFriendlyTournament(
                                  tournamentId: tournament['id'].toString(),
                                  customerSessionId: session,
                                  teamName: teamName,
                                  captainName: profile?.name,
                                  captainPhone: hasAccount ? profile.phone : captainPhone,
                                );
                                if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();
                                await _loadTournaments();
                                final myTeam = updated['myTeam'];
                                if (mounted && myTeam is Map<String, dynamic>) {
                                  if (myTeam['matchScheduled'] == true) {
                                    _openTeamPayment(updated, myTeam);
                                  } else {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          isAr
                                              ? 'تم تسجيل فريقك! تقدر تدفع الـ 50% أول ما يتحدد موعد ماتشك.'
                                              : 'Team registered! Payment unlocks once your match is scheduled.',
                                        ),
                                      ),
                                    );
                                  }
                                }
                              } catch (e) {
                                setDialogState(() {
                                  isSubmitting = false;
                                  errorText = e.toString().replaceFirst('Exception: ', '');
                                });
                              }
                            },
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    ).whenComplete(() {
      teamController.dispose();
      phoneController.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    final isAr = AppLanguageManager.isArabic;
    final openCount = _tournaments
        .where((t) => t['status']?.toString() != 'Full' && t['status']?.toString() != 'Ongoing')
        .length;

    return Scaffold(
      backgroundColor: AppTheme.bg,
      extendBody: true,
      bottomNavigationBar: buildYallaBottomNav(context, 2),
      body: AmbientBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              YallaTabHeader(
                title: isAr ? 'المسابقات' : 'Tournaments',
                allowBack: false,
              ),
              Expanded(
                child: ResponsiveBody(
                  maxWidth: 780,
                  child: RefreshIndicator(
                    onRefresh: () => _loadTournaments(forceRefresh: true),
                    color: AppTheme.turfGreen,
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(
                        r.pageHorizontalPadding,
                        r.scaled(6, min: 4, max: 10),
                        r.pageHorizontalPadding,
                        r.bottomNavClearance,
                      ),
                      children: [
                        // Friendly Community Banner + Host CTA
                        LiquidGlassBarSurface(
                          borderRadius: 24,
                          padding: EdgeInsets.all(r.scaled(15, min: 12, max: 18)),
                          child: Row(
                            children: [
                              Container(
                                width: r.scaled(44, min: 38, max: 50),
                                height: r.scaled(44, min: 38, max: 50),
                                decoration: BoxDecoration(
                                  color: AppTheme.turfGreen.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: AppTheme.turfGreen.withValues(alpha: 0.45),
                                  ),
                                ),
                                child: Icon(
                                  Icons.handshake_outlined,
                                  color: AppTheme.turfGreenLight,
                                  size: r.scaled(22, min: 19, max: 26),
                                ),
                              ),
                              SizedBox(width: r.scaled(12, min: 10, max: 15)),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      isAr ? 'مباريات وبطولات ودية' : 'Friendly Cups & Splits',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: r.scaled(15.5, min: 14, max: 18),
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      isAr
                                          ? '$openCount مسابقات مفتوحة · كل فريق يدفع نص الحجز'
                                          : '$openCount open · each team pays 50% court fee',
                                      style: TextStyle(
                                        color: Colors.white70,
                                        fontSize: r.scaled(12, min: 11, max: 13.5),
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              StatusPillBadge(
                                label: isAr ? 'نظّم' : 'Host',
                                leadingIcon: Icons.add_rounded,
                                tone: StatusPillTone.emerald,
                                padding: EdgeInsets.symmetric(
                                  horizontal: r.scaled(12, min: 10, max: 14),
                                  vertical: 7,
                                ),
                                onTap: _openCreateFriendlyDialog,
                              ),
                            ],
                          ),
                        ),

                        SizedBox(height: r.scaled(13, min: 10, max: 16)),

                        // Sport filter chips
                        SizedBox(
                          height: r.scaled(40, min: 36, max: 46),
                          child: ListView(
                            scrollDirection: Axis.horizontal,
                            children: [
                              _SportFilterChip(
                                label: isAr ? 'الكل' : 'All',
                                icon: Icons.grid_view_rounded,
                                isSelected: _selectedSportApi == 'All',
                                onTap: () => setState(() => _selectedSportApi = 'All'),
                              ),
                              ...CourtSport.values.map(
                                (sport) => Padding(
                                  padding: EdgeInsetsDirectional.only(start: r.scaled(8, min: 6, max: 10)),
                                  child: _SportFilterChip(
                                    label: isAr ? sport.arabicLabel : sport.label,
                                    icon: sport.icon,
                                    isSelected: _selectedSportApi == sport.apiValue,
                                    onTap: () => setState(() => _selectedSportApi = sport.apiValue),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        SizedBox(height: r.scaled(13, min: 10, max: 16)),

                        if (_isLoading)
                          Padding(
                            padding: EdgeInsets.symmetric(vertical: r.scaled(40, min: 28, max: 56)),
                            child: const Center(
                              child: CircularProgressIndicator(color: AppTheme.turfGreen),
                            ),
                          )
                        else if (_errorMessage != null)
                          LiquidGlassBarSurface(
                            borderRadius: 22,
                            tintColor: Colors.redAccent,
                            padding: EdgeInsets.all(r.scaled(18, min: 14, max: 22)),
                            child: Column(
                              children: [
                                Text(
                                  _errorMessage!,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: Color(0xFFFCA5A5), fontWeight: FontWeight.w600),
                                ),
                                const SizedBox(height: 12),
                                _TournamentGlassButton(
                                  label: isAr ? 'إعادة المحاولة' : 'Retry',
                                  isPrimary: true,
                                  compact: true,
                                  onPressed: _loadTournaments,
                                ),
                              ],
                            ),
                          )
                        else if (_visibleTournaments.isEmpty)
                          LiquidGlassBarSurface(
                            borderRadius: 22,
                            padding: EdgeInsets.symmetric(
                              horizontal: r.scaled(18, min: 14, max: 22),
                              vertical: r.scaled(28, min: 22, max: 34),
                            ),
                            child: Column(
                              children: [
                                Icon(
                                  Icons.emoji_events_outlined,
                                  color: Colors.white38,
                                  size: r.scaled(36, min: 30, max: 42),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  isAr
                                      ? 'لا توجد مسابقات ودية لهذه الرياضة حالياً'
                                      : 'No friendly competitions for this sport yet',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: r.scaled(14, min: 12.5, max: 15.5),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          )
                        else
                          ..._visibleTournaments.map(
                            (item) {
                              final myTeam = item['myTeam'] as Map<String, dynamic>?;
                              final isPendingActivation = item['status']?.toString() == 'PendingActivation';
                              final activationStatus = item['activationPaymentStatus']?.toString() ?? 'NotUploaded';
                              final needsActivationPay = isPendingActivation &&
                                  item['isOrganizer'] == true &&
                                  (activationStatus == 'NotUploaded' || activationStatus == 'Rejected');
                              final needsPayment =
                                  !isPendingActivation &&
                                  myTeam != null &&
                                  myTeam['paymentStatus']?.toString() == 'NotUploaded' &&
                                  myTeam['matchScheduled'] == true;
                              return Padding(
                                padding: EdgeInsets.only(bottom: r.scaled(12, min: 9, max: 15)),
                                child: _FriendlyTournamentCard(
                                  item: item,
                                  onJoin: () => _openJoinDialog(item),
                                  onPayNow: needsActivationPay
                                      ? () => _openActivationPayment(item)
                                      : (needsPayment ? () => _openTeamPayment(item, myTeam) : null),
                                  payLabel: needsActivationPay ? (isAr ? 'ادفع التفعيل' : 'Pay Activation') : null,
                                  onDetails: () {
                                    Navigator.of(context)
                                        .push(
                                          MaterialPageRoute(
                                            builder: (_) => TournamentDetailsPage(
                                              tournamentId: item['id'].toString(),
                                              initialTournament: item,
                                            ),
                                          ),
                                        )
                                        .then((_) {
                                      if (mounted) _loadTournaments();
                                    });
                                  },
                                ),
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

class _HourStepper extends StatelessWidget {
  final String label;
  final int hour;
  final VoidCallback? onDecrement;
  final VoidCallback? onIncrement;

  const _HourStepper({
    required this.label,
    required this.hour,
    this.onDecrement,
    this.onIncrement,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          GestureDetector(
            onTap: onDecrement,
            child: Icon(
              Icons.remove_circle_outline,
              size: 18,
              color: onDecrement != null ? AppTheme.turfGreenLight : Colors.white24,
            ),
          ),
          Column(
            children: [
              Text(label, style: const TextStyle(color: Colors.white54, fontSize: 10)),
              Text(
                '${hour.toString().padLeft(2, '0')}:00',
                style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800),
              ),
            ],
          ),
          GestureDetector(
            onTap: onIncrement,
            child: Icon(
              Icons.add_circle_outline,
              size: 18,
              color: onIncrement != null ? AppTheme.turfGreenLight : Colors.white24,
            ),
          ),
        ],
      ),
    );
  }
}

class _SheetFilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SheetFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppTheme.turfGreen.withValues(alpha: 0.22) : Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? AppTheme.turfGreen.withValues(alpha: 0.65) : Colors.white.withValues(alpha: 0.14),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? AppTheme.turfGreenLight : Colors.white70,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _SportFilterChip extends StatefulWidget {
  final String label;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  const _SportFilterChip({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  @override
  State<_SportFilterChip> createState() => _SportFilterChipState();
}

class _SportFilterChipState extends State<_SportFilterChip> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    return GestureDetector(
      onTapDown: (_) {
        HapticFeedback.selectionClick();
        setState(() => _pressed = true);
      },
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () {
        if (_pressed) setState(() => _pressed = false);
      },
      child: AnimatedScale(
        scale: _pressed ? 0.96 : 1.0,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        child: LiquidGlassBarSurface(
          borderRadius: 20,
          elevated: widget.isSelected,
          tintColor: widget.isSelected ? AppTheme.turfGreen : null,
          padding: EdgeInsets.symmetric(
            horizontal: r.scaled(13, min: 10, max: 16),
            vertical: r.scaled(8, min: 6, max: 10),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                widget.icon,
                size: r.scaled(16, min: 14, max: 18),
                color: widget.isSelected ? AppTheme.turfGreenLight : Colors.white70,
              ),
              const SizedBox(width: 6),
              Text(
                widget.label,
                style: TextStyle(
                  color: widget.isSelected ? Colors.white : Colors.white70,
                  fontSize: r.scaled(12.5, min: 11.5, max: 14),
                  fontWeight: widget.isSelected ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FriendlyTournamentCard extends StatefulWidget {
  final Map<String, dynamic> item;
  final VoidCallback onJoin;
  final VoidCallback? onPayNow;
  final String? payLabel;
  final VoidCallback onDetails;

  const _FriendlyTournamentCard({
    required this.item,
    required this.onJoin,
    required this.onPayNow,
    this.payLabel,
    required this.onDetails,
  });

  @override
  State<_FriendlyTournamentCard> createState() => _FriendlyTournamentCardState();
}

class _FriendlyTournamentCardState extends State<_FriendlyTournamentCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    final isAr = AppLanguageManager.isArabic;
    final item = widget.item;
    final sport = CourtSport.fromApiValue(item['sportType']?.toString());
    final myTeam = item['myTeam'] as Map<String, dynamic>?;
    final isJoined = myTeam != null;
    final currentTeams = (item['registeredTeamsCount'] as num?)?.toInt() ?? 0;
    final maxTeams = ((item['maxTeams'] as num?)?.toInt() ?? 8).clamp(1, 32);
    final spotsLeft = (maxTeams - currentTeams).clamp(0, maxTeams);
    final fillRatio = (currentTeams / maxTeams).clamp(0.0, 1.0);
    final teamShare = (item['teamShareAmount'] as num?)?.round() ?? 0;
    final courtTotal = (item['courtBookingPrice'] as num?)?.round() ?? 0;
    final statusRaw = item['status']?.toString() ?? 'Open';
    final paymentStatus = myTeam?['paymentStatus']?.toString();
    final matchDays = item['matchDays']?.toString() ?? '';

    String statusLabel;
    StatusPillTone statusTone;
    if (statusRaw == 'PendingActivation') {
      final actStatus = item['activationPaymentStatus']?.toString() ?? 'NotUploaded';
      statusLabel = actStatus == 'PendingVerification'
          ? (isAr ? 'مراجعة التفعيل' : 'Activation Review')
          : (isAr ? 'بانتظار التفعيل' : 'Pending Activation');
      statusTone = StatusPillTone.amber;
    } else if (isJoined) {
      if (paymentStatus == 'Approved') {
        statusLabel = isAr ? 'مؤكد' : 'Confirmed';
        statusTone = StatusPillTone.emerald;
      } else if (paymentStatus == 'PendingVerification') {
        statusLabel = isAr ? 'قيد المراجعة' : 'Pending Review';
        statusTone = StatusPillTone.amber;
      } else if (myTeam['matchScheduled'] == true) {
        statusLabel = isAr ? 'ادفع 50%' : 'Pay 50%';
        statusTone = StatusPillTone.amber;
      } else {
        statusLabel = isAr ? 'بانتظار الموعد' : 'Match TBD';
        statusTone = StatusPillTone.neutral;
      }
    } else if (statusRaw == 'AlmostFull') {
      statusLabel = isAr ? 'أماكن محدودة' : 'Almost Full';
      statusTone = StatusPillTone.amber;
    } else if (statusRaw == 'Full' || statusRaw == 'Ongoing') {
      statusLabel = isAr ? 'مكتملة' : statusRaw;
      statusTone = StatusPillTone.neutral;
    } else {
      statusLabel = isAr ? 'مفتوحة' : 'Open';
      statusTone = StatusPillTone.emerald;
    }

    final canJoin = !isJoined && statusRaw != 'PendingActivation' && statusRaw != 'Full' && statusRaw != 'Ongoing' && spotsLeft > 0;

    return GestureDetector(
      onTapDown: (_) {
        HapticFeedback.selectionClick();
        setState(() => _pressed = true);
      },
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onDetails();
      },
      onTapCancel: () {
        if (_pressed) setState(() => _pressed = false);
      },
      child: AnimatedScale(
        scale: _pressed ? 0.985 : 1.0,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        child: LiquidGlassBarSurface(
          borderRadius: 24,
          elevated: isJoined || _pressed,
          padding: EdgeInsets.all(r.scaled(16, min: 13, max: 19)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: r.scaled(42, min: 38, max: 48),
                    height: r.scaled(42, min: 38, max: 48),
                    decoration: BoxDecoration(
                      color: AppTheme.turfGreen.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: AppTheme.turfGreen.withValues(alpha: 0.42),
                      ),
                    ),
                    child: Icon(
                      sport.icon,
                      color: AppTheme.turfGreenLight,
                      size: r.scaled(21, min: 18, max: 24),
                    ),
                  ),
                  SizedBox(width: r.scaled(12, min: 10, max: 14)),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item['title']?.toString() ?? '',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: r.scaled(15.5, min: 14, max: 17.5),
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${item['format'] ?? ''}${matchDays.isNotEmpty ? ' · $matchDays' : ''}',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: r.scaled(12.5, min: 11, max: 13.5),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  StatusPillBadge(label: statusLabel, tone: statusTone),
                ],
              ),
              SizedBox(height: r.scaled(12, min: 10, max: 14)),
              Row(
                children: [
                  const Icon(Icons.location_on_outlined, color: Colors.white54, size: 15),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      item['courtName']?.toString() ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: r.scaled(12.5, min: 11.5, max: 13.5),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Icon(Icons.schedule_rounded, color: Colors.white54, size: 14),
                  const SizedBox(width: 4),
                  Text(
                    '${item['date'] ?? ''} · ${item['fromHour']}:00-${(item['toHour'] as num? ?? 0).toInt() + 1}:00',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: r.scaled(12, min: 11, max: 13),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              SizedBox(height: r.scaled(12, min: 10, max: 14)),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    isAr ? '$currentTeams / $maxTeams فرق مشاركة' : '$currentTeams / $maxTeams teams joined',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: r.scaled(12, min: 11, max: 13),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    isJoined
                        ? (isAr ? 'فريقك: ${myTeam['teamName']}' : 'Team: ${myTeam['teamName']}')
                        : spotsLeft == 0
                            ? (isAr ? 'اكتمل العدد' : 'Full')
                            : (isAr ? 'متاح $spotsLeft أماكن' : '$spotsLeft spots left'),
                    style: TextStyle(
                      color: isJoined ? AppTheme.turfGreenLight : Colors.white60,
                      fontSize: r.scaled(11.5, min: 10.5, max: 13),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: fillRatio,
                  minHeight: 5.5,
                  backgroundColor: Colors.white.withValues(alpha: 0.10),
                  valueColor: AlwaysStoppedAnimation<Color>(
                    fillRatio >= 1.0 ? const Color(0xFFF59E0B) : AppTheme.turfGreen,
                  ),
                ),
              ),
              SizedBox(height: r.scaled(13, min: 10, max: 15)),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isAr ? 'نصيب كل فريق (50% حجز)' : 'Team share (50% court)',
                          style: TextStyle(
                            color: Colors.white54,
                            fontSize: r.scaled(11, min: 10, max: 12),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Text(
                              isAr ? '$teamShare ج.م' : 'EGP $teamShare',
                              style: TextStyle(
                                color: AppTheme.turfGreenLight,
                                fontSize: r.scaled(15, min: 13.5, max: 17),
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              isAr ? 'من $courtTotal ج.م' : 'of EGP $courtTotal',
                              style: TextStyle(
                                color: Colors.white54,
                                fontSize: r.scaled(11.5, min: 10.5, max: 13),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  _TournamentGlassButton(
                    label: widget.onPayNow != null
                        ? (widget.payLabel ?? (isAr ? 'ادفع النص' : 'Pay 50%'))
                        : isJoined
                            ? (isAr ? 'فريقك ✓' : 'Joined ✓')
                            : canJoin
                                ? (isAr ? 'شارك بفريقك' : 'Join')
                                : (isAr ? 'التفاصيل' : 'Details'),
                    isPrimary: canJoin || widget.onPayNow != null,
                    compact: true,
                    onPressed: widget.onPayNow ?? (canJoin ? widget.onJoin : widget.onDetails),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TournamentGlassButton extends StatefulWidget {
  final String label;
  final bool isPrimary;
  final bool compact;
  final VoidCallback onPressed;

  const _TournamentGlassButton({
    required this.label,
    required this.isPrimary,
    this.compact = false,
    required this.onPressed,
  });

  @override
  State<_TournamentGlassButton> createState() => _TournamentGlassButtonState();
}

class _TournamentGlassButtonState extends State<_TournamentGlassButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    Color? tint;
    Color fg = Colors.white;
    if (widget.isPrimary) {
      tint = AppTheme.turfGreen;
      fg = AppTheme.turfGreenLight;
    }

    return GestureDetector(
      onTapDown: (_) {
        HapticFeedback.selectionClick();
        setState(() => _pressed = true);
      },
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onPressed();
      },
      onTapCancel: () {
        if (_pressed) setState(() => _pressed = false);
      },
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOutCubic,
        child: LiquidGlassBarSurface(
          borderRadius: 16,
          elevated: _pressed || widget.isPrimary,
          tintColor: tint,
          padding: EdgeInsets.symmetric(
            horizontal: widget.compact ? r.scaled(16, min: 13, max: 20) : r.scaled(12, min: 10, max: 16),
            vertical: r.scaled(10, min: 8, max: 12),
          ),
          child: Center(
            child: Text(
              widget.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: r.scaled(13.5, min: 12, max: 15),
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
