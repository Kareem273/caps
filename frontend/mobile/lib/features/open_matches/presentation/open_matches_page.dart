import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:yalla_match/core/localization/app_language.dart';
import 'package:yalla_match/core/network/api_service.dart';
import 'package:yalla_match/core/session/customer_session.dart';
import 'package:yalla_match/core/theme/app_theme.dart';
import 'package:yalla_match/core/theme/responsive.dart';
import 'package:yalla_match/core/utils/phone_validation.dart';
import 'package:yalla_match/features/bookings/presentation/payment_transfer_page.dart';
import 'package:yalla_match/features/profile/presentation/player_profile_page.dart';
import 'package:yalla_match/shared/models/court_sport.dart';
import 'package:yalla_match/shared/widgets/liquid_glass_nav_bar.dart';
import 'package:yalla_match/shared/widgets/yalla_ui_kit.dart';

class OpenMatchesPage extends StatefulWidget {
  const OpenMatchesPage({super.key});

  @override
  State<OpenMatchesPage> createState() => _OpenMatchesPageState();
}

class _OpenMatchesPageState extends State<OpenMatchesPage> {
  bool _isLoading = true;
  String? _errorMessage;
  String _sessionId = '';
  List<Map<String, dynamic>> _matches = [];

  @override
  void initState() {
    super.initState();
    final cached = ApiService.peekOpenMatchesCache();
    if (cached != null) {
      _matches = cached.whereType<Map<String, dynamic>>().toList();
      _isLoading = false;
      CustomerSession.getOrCreate().then((s) {
        if (mounted) _sessionId = s;
      });
    } else {
      _loadMatches();
    }
  }

  Future<void> _loadMatches({bool forceRefresh = false}) async {
    if (_matches.isEmpty || forceRefresh) {
      setState(() {
        if (_matches.isEmpty) _isLoading = true;
        _errorMessage = null;
      });
    }
    try {
      final session = await CustomerSession.getOrCreate();
      final list = await ApiService.getOpenMatches(
        customerSessionId: session,
        forceRefresh: forceRefresh,
      );
      if (!mounted) return;
      setState(() {
        _sessionId = session;
        _matches = list.whereType<Map<String, dynamic>>().toList();
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        if (_matches.isEmpty) {
          _errorMessage = e.toString().replaceFirst('Exception: ', '');
        }
      });
    }
  }

  List<Map<String, dynamic>> get _visibleMatches {
    return _matches
        .where((m) => CourtSport.fromApiValue(m['sportType']?.toString()) == CourtSport.football)
        .toList();
  }

  void _openPlayerPayment(Map<String, dynamic> match, Map<String, dynamic> player) {
    final fee = player['amountDue'] ?? match['perPlayerPrice'] ?? 0;
    final payload = <String, dynamic>{
      'id': player['id'],
      'openMatchId': match['id'],
      'openMatchPlayerId': player['id'],
      'courtName': match['courtName'],
      'courtPaymentPhone': match['courtPaymentPhone'],
      'date': match['date'],
      'fromHour': match['fromHour'],
      'toHour': match['toHour'],
      'price': fee,
      'totalPrice': fee,
      'customerName': player['playerName'],
      'customerPhone': player['playerPhone'],
      'status': match['status'],
      'paymentStatus': player['paymentStatus'],
      'trackingCode': player['trackingCode'],
      'qrToken': player['qrToken'],
      'createdAtUtc': player['joinedAtUtc'],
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
      if (mounted) _loadMatches(forceRefresh: true);
    });
  }

  Future<void> _showPlayerQuickStatsSheet(Map<String, dynamic> p, bool isAr) async {
    final pName = p['playerName']?.toString() ?? (isAr ? 'لاعب' : 'Player');
    final team = p['assignedTeam']?.toString() ?? 'TeamA';
    final payStatus = p['paymentStatus']?.toString() ?? 'NotUploaded';
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return Container(
          decoration: BoxDecoration(
            color: AppTheme.bg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: AppTheme.turfGreen.withValues(alpha: 0.18),
                    child: Text(
                      pName.isNotEmpty ? pName[0].toUpperCase() : 'P',
                      style: const TextStyle(color: AppTheme.turfGreenLight, fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(pName, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
                        Text('$team • $payStatus', style: const TextStyle(color: Colors.white60, fontSize: 12.5)),
                      ],
                    ),
                  ),
                  const StatusPillBadge(label: '0% Win', tone: StatusPillTone.neutral),
                ],
              ),
              const SizedBox(height: 16),
              LiquidGlassBarSurface(
                borderRadius: 18,
                padding: const EdgeInsets.all(14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _QuickStatCol(label: isAr ? 'أهداف' : 'Goals', value: '0'),
                    _QuickStatCol(label: isAr ? 'أسيست' : 'Assists', value: '0'),
                    _QuickStatCol(label: isAr ? 'فوز' : 'Wins', value: '0'),
                    _QuickStatCol(label: isAr ? 'خسارة' : 'Losses', value: '0'),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                isAr
                    ? 'لا توجد مباريات مسجلة لهذا اللاعب حتى الآن.'
                    : 'No recorded matches for this player yet.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white54, fontSize: 12.5),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _showMatchDetailsSheet(Map<String, dynamic> m) async {
    final isAr = AppLanguageManager.isArabic;
    final players = (m['players'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
    final refName = m['refereeName']?.toString();
    final refArea = m['refereeArea']?.toString();
    final max = ((m['maxPlayers'] as num?)?.toInt() ?? 10).clamp(1, 24);
    final fromHour = (m['fromHour'] as num?)?.toInt() ?? 0;
    final toHour = (m['toHour'] as num?)?.toInt() ?? fromHour;
    final perPlayer = m['perPlayerPrice'] ?? 0;
    final total = m['courtBookingPrice'] ?? 0;
    final isRecorded = m['isRecorded'] == true;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.72,
          minChildSize: 0.45,
          maxChildSize: 0.92,
          expand: false,
          builder: (_, scrollController) {
            return Container(
              decoration: BoxDecoration(
                color: AppTheme.bg,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
              ),
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    m['title']?.toString() ?? (isAr ? 'تفاصيل الماتش' : 'Match Details'),
                    style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${m['courtName']} (${m['courtPlace'] ?? ''}) · ${m['date']} · $fromHour:00–${toHour + 1}:00',
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                  const SizedBox(height: 14),
                  LiquidGlassBarSurface(
                    borderRadius: 18,
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(isAr ? 'الحالة' : 'Status', style: const TextStyle(color: Colors.white60, fontSize: 12.5)),
                            Text(m['status']?.toString() ?? 'Open', style: const TextStyle(color: AppTheme.turfGreenLight, fontWeight: FontWeight.w700)),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(isAr ? 'السعر للفرد' : 'Price per player', style: const TextStyle(color: Colors.white60, fontSize: 12.5)),
                            Text('EGP $perPlayer (${isAr ? 'الإجمالي' : 'Total'} $total)', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(isAr ? 'التصوير' : 'Recording', style: const TextStyle(color: Colors.white60, fontSize: 12.5)),
                            Text(
                              isRecorded
                                  ? (isAr ? 'مُسجلة بالفيديو' : 'Recorded')
                                  : (isAr ? 'بدون تسجيل' : 'Not Recorded'),
                              style: TextStyle(
                                color: isRecorded ? AppTheme.turfGreenLight : Colors.white70,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(isAr ? 'الحكم المعين' : 'Assigned Referee', style: const TextStyle(color: Colors.white60, fontSize: 12.5)),
                            Text(
                              refName != null && refName.isNotEmpty
                                  ? '$refName${refArea != null && refArea.isNotEmpty ? ' ($refArea)' : ''}'
                                  : (isAr ? 'تعيين تلقائي قريباً' : 'Auto-assign pending'),
                              style: TextStyle(
                                color: refName != null && refName.isNotEmpty ? AppTheme.turfGreenLight : Colors.amberAccent,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    isAr ? 'اللاعبون المشاركون (${players.length} / $max)' : 'Joined Players (${players.length} / $max)',
                    style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 10),
                  if (players.isEmpty)
                    LiquidGlassBarSurface(
                      borderRadius: 16,
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        isAr ? 'لا يوجد لاعبون مسجلون حتى الآن.' : 'No players have joined yet.',
                        style: const TextStyle(color: Colors.white60, fontSize: 13),
                        textAlign: TextAlign.center,
                      ),
                    )
                  else
                    ...players.map((p) {
                      final pName = p['playerName']?.toString() ?? 'Player';
                      final myPlayerId = (m['myPlayer'] is Map) ? (m['myPlayer']['id']?.toString()) : null;
                      final isMe = myPlayerId != null && myPlayerId.isNotEmpty && myPlayerId == p['id']?.toString();
                      final myAccountId = CustomerSession.authNotifier.value?.id;
                      final rawCustomerId = p['customerId']?.toString();
                      final customerId = (rawCustomerId != null && rawCustomerId.isNotEmpty)
                          ? rawCustomerId
                          : (isMe && myAccountId != null && myAccountId.isNotEmpty ? myAccountId : null);
                      final hasProfile = customerId != null && customerId.isNotEmpty;
                      final team = p['assignedTeam']?.toString() ?? 'TeamA';
                      final payStatus = p['paymentStatus']?.toString() ?? 'NotUploaded';
                      final isPaid = payStatus == 'Approved';
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: GestureDetector(
                          onTap: () {
                            if (hasProfile) {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => PlayerProfilePage(customerId: customerId),
                                ),
                              );
                            } else {
                              _showPlayerQuickStatsSheet(p, isAr);
                            }
                          },
                          child: LiquidGlassBarSurface(
                            borderRadius: 16,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 16,
                                  backgroundColor: AppTheme.turfGreen.withValues(alpha: 0.18),
                                  child: Text(
                                    pName.isNotEmpty ? pName[0].toUpperCase() : 'P',
                                    style: const TextStyle(color: AppTheme.turfGreenLight, fontWeight: FontWeight.w800),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(pName, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13.5)),
                                      Text(
                                        '$team · ${isAr ? 'اضغط لعرض الإحصائيات' : 'Tap to view stats'}',
                                        style: const TextStyle(color: Colors.white54, fontSize: 11.5),
                                      ),
                                    ],
                                  ),
                                ),
                                StatusPillBadge(
                                  label: payStatus,
                                  tone: isPaid
                                      ? StatusPillTone.emerald
                                      : payStatus == 'Refunded'
                                          ? StatusPillTone.red
                                          : StatusPillTone.amber,
                                ),
                                const SizedBox(width: 6),
                                const Icon(Icons.chevron_right_rounded, color: Colors.white54, size: 18),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                ],
              ),
            );
          },
        );
      },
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
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          _SheetChip(
                            label: isAr ? 'الكل' : 'All',
                            selected: sportFilter == 'All',
                            onTap: () => setSheetState(() => sportFilter = 'All'),
                          ),
                          ...CourtSport.values.map(
                            (s) => Padding(
                              padding: const EdgeInsetsDirectional.only(start: 6),
                              child: _SheetChip(
                                label: isAr ? s.arabicLabel : s.label,
                                selected: sportFilter == s.apiValue,
                                onTap: () => setSheetState(() => sportFilter = s.apiValue),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: ValueListenableBuilder<TextEditingValue>(
                        valueListenable: searchCtrl,
                        builder: (_, _, _) {
                          final q = searchCtrl.text.trim().toLowerCase();
                          final list = courts.where((c) {
                            final sport = CourtSport.fromApiValue(c['sportType']?.toString());
                            if (sportFilter != 'All' && sport.apiValue != sportFilter) return false;
                            if (q.isEmpty) return true;
                            final name = (c['name'] ?? '').toString().toLowerCase();
                            final place = (c['place'] ?? '').toString().toLowerCase();
                            return name.contains(q) || place.contains(q);
                          }).toList();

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

  Future<void> _openCreateMatchDialog() async {
    final isAr = AppLanguageManager.isArabic;
    List<Map<String, dynamic>> courts = [];
    try {
      var raw = await ApiService.getCourts();
      if (raw.isEmpty) raw = await ApiService.getCourts(forceRefresh: true);
      courts = raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    } catch (_) {}

    if (!mounted) return;
    if (courts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isAr ? 'لا توجد ملاعب متاحة حالياً' : 'No active courts available right now')),
      );
      return;
    }

    final profile = CustomerSession.authNotifier.value;
    if (match['isLadiesOnly'] == true &&
        (profile?.gender ?? '').toLowerCase() != 'female') {
      final msg = (profile == null || (profile.gender ?? '').isEmpty)
          ? (isAr
              ? 'هذا الحجز مخصص للبنات فقط (Ladies Only). سجّل دخولك وحدد النوع (أنثى) في حسابك أولاً.'
              : 'This match is Ladies Only. Sign in and set your gender to Female in your profile first.')
          : (isAr
              ? 'عذراً، هذا الحجز مخصص للبنات فقط (Ladies Only) ولا يمكن لحسابات الأولاد الانضمام إليه.'
              : 'Sorry, this Open Play match is Ladies Only.');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg)),
      );
      return;
    }
    final titleCtrl = TextEditingController();
    final nameCtrl = TextEditingController(text: profile?.name ?? '');
    final phoneCtrl = TextEditingController(text: profile?.phone ?? '');
    final maxPlayersCtrl = TextEditingController(text: '10');
    final minDate = DateTime.now().add(const Duration(days: 3));
    DateTime selectedDate = minDate;
    Map<String, dynamic> selectedCourt = courts.first;
    int fromHour = 20;
    int toHour = 21;
    bool isSubmitting = false;
    String? errorText;

    showLiquidGlassDialog<void>(
      context: context,
      child: StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          final r = AppResponsive.of(dialogCtx);
          final hoursCount = (toHour - fromHour + 1).clamp(1, 12);
          final courtPrice = ((selectedCourt['price'] as num?)?.toDouble() ?? 0) * hoursCount;
          final dateLabel =
              '${selectedDate.year}-${selectedDate.month.toString().padLeft(2, '0')}-${selectedDate.day.toString().padLeft(2, '0')}';

          return SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  isAr ? 'افتح حجز للّعيبة الفردي' : 'Create Open Match (Solo)',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: r.scaled(16.5, min: 14.5, max: 19),
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                GestureDetector(
                  onTap: () async {
                    final picked = await _showCourtPickerSheet(
                      dialogCtx,
                      courts: courts,
                      selectedCourt: selectedCourt,
                    );
                    if (picked != null) setDialogState(() => selectedCourt = picked);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppTheme.turfGreen.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppTheme.turfGreen.withValues(alpha: 0.40)),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          CourtSport.fromApiValue(selectedCourt['sportType']?.toString()).icon,
                          color: AppTheme.turfGreenLight,
                          size: 19,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '${selectedCourt['name']} · EGP ${(selectedCourt['price'] as num?)?.round() ?? 0}/hr',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700),
                          ),
                        ),
                        StatusPillBadge(
                          label: isAr ? 'تغيير' : 'Change',
                          tone: StatusPillTone.emerald,
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                LiquidGlassTextField(
                  controller: titleCtrl,
                  label: '',
                  hint: isAr ? 'اسم الماتش (مثلاً: تقسيمة 5×5)' : 'Match title (e.g. 5v5 Casual)',
                  icon: Icons.sports_soccer_rounded,
                  externalLabel: false,
                  borderRadius: 16,
                ),
                const SizedBox(height: 8),
                if (profile == null) ...[
                  LiquidGlassTextField(
                    controller: nameCtrl,
                    label: '',
                    hint: isAr ? 'اسمك' : 'Your name',
                    icon: Icons.person_outline_rounded,
                    externalLabel: false,
                    borderRadius: 16,
                  ),
                  const SizedBox(height: 8),
                  LiquidGlassTextField(
                    controller: phoneCtrl,
                    label: '',
                    hint: isAr ? 'رقم موبايلك' : 'Your phone',
                    icon: Icons.phone_outlined,
                    keyboardType: TextInputType.phone,
                    externalLabel: false,
                    borderRadius: 16,
                  ),
                  const SizedBox(height: 8),
                ],
                GestureDetector(
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: dialogCtx,
                      initialDate: selectedDate,
                      firstDate: minDate,
                      lastDate: DateTime.now().add(const Duration(days: 90)),
                    );
                    if (picked != null) setDialogState(() => selectedDate = picked);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.calendar_today_outlined, color: AppTheme.turfGreenLight, size: 17),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            isAr ? 'اليوم: $dateLabel' : 'Date: $dateLabel',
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
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _OpenHourStepper(
                        label: isAr ? 'من' : 'From',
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
                      child: _OpenHourStepper(
                        label: isAr ? 'إلى' : 'To',
                        hour: (toHour + 1).clamp(1, 24),
                        onDecrement: toHour > fromHour ? () => setDialogState(() => toHour -= 1) : null,
                        onIncrement: toHour < 23 ? () => setDialogState(() => toHour += 1) : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: LiquidGlassTextField(
                        controller: maxPlayersCtrl,
                        label: '',
                        hint: isAr ? 'عدد اللاعيبة (2-24)' : 'Players (2-24)',
                        icon: Icons.groups_outlined,
                        keyboardType: TextInputType.number,
                        externalLabel: false,
                        borderRadius: 16,
                      ),
                    ),
                    const SizedBox(width: 6),
                    ...[4, 10, 14].map((cnt) {
                      return Padding(
                        padding: const EdgeInsetsDirectional.only(start: 4),
                        child: GestureDetector(
                          onTap: () => setDialogState(() => maxPlayersCtrl.text = '$cnt'),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.06),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
                            ),
                            child: Text(
                              '$cnt',
                              style: const TextStyle(color: AppTheme.turfGreenLight, fontSize: 12, fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                ),
                const SizedBox(height: 10),
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: maxPlayersCtrl,
                  builder: (_, _, _) {
                    final mp = (int.tryParse(maxPlayersCtrl.text.trim()) ?? 10).clamp(2, 24);
                    final pp = (courtPrice / mp).round();
                    return Container(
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
                                ? 'حجز $hoursCount س: ${courtPrice.round()} ج.م · نصيب الفرد: $pp ج.م'
                                : '$hoursCount hr court: EGP ${courtPrice.round()} · Per player: EGP $pp',
                            style: const TextStyle(color: AppTheme.turfGreenLight, fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            isAr
                                ? 'لو العدد اكتمل قبل الماتش بـ 48 س يوصلكم إشعار للدفع'
                                : 'Players are notified to pay once full before 48h prior',
                            style: const TextStyle(color: Colors.white60, fontSize: 11),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                if (errorText != null) ...[
                  const SizedBox(height: 8),
                  Text(errorText!, style: const TextStyle(color: Color(0xFFFCA5A5), fontSize: 12.5)),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _OpenGlassButton(
                        label: isAr ? 'إلغاء' : 'Cancel',
                        isPrimary: false,
                        onPressed: () => Navigator.of(dialogCtx).pop(),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _OpenGlassButton(
                        label: isSubmitting ? (isAr ? 'جاري النشر...' : 'Creating...') : (isAr ? 'افتح الحجز' : 'Open Match'),
                        isPrimary: true,
                        onPressed: isSubmitting
                            ? () {}
                            : () async {
                                final title = titleCtrl.text.trim();
                                final name = nameCtrl.text.trim();
                                final phone = phoneCtrl.text.trim();
                                final mp = int.tryParse(maxPlayersCtrl.text.trim()) ?? 0;
                                if (title.length < 3) {
                                  setDialogState(() => errorText = isAr ? 'اكتب اسم الماتش' : 'Enter a valid title');
                                  return;
                                }
                                if (mp < 2 || mp > 24) {
                                  setDialogState(() => errorText = isAr ? 'عدد اللاعيبة بين 2 و 24' : 'Players must be 2-24');
                                  return;
                                }
                                if (profile == null) {
                                  if (name.length < 2) {
                                    setDialogState(() => errorText = isAr ? 'اكتب اسمك' : 'Enter your name');
                                    return;
                                  }
                                  final phoneErr = validateEgyptianMobile(phone, required: true);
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
                                  await ApiService.createOpenMatch(
                                    courtId: selectedCourt['id'].toString(),
                                    customerSessionId: session,
                                    title: title,
                                    date: dateLabel,
                                    fromHour: fromHour,
                                    toHour: toHour,
                                    maxPlayers: mp,
                                    playerName: profile?.name ?? name,
                                    playerPhone: profile?.phone ?? phone,
                                  );
                                  if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();
                                  await _loadMatches(forceRefresh: true);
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
      nameCtrl.dispose();
      phoneCtrl.dispose();
      maxPlayersCtrl.dispose();
    });
  }

  void _openJoinDialog(Map<String, dynamic> match) {
    final isAr = AppLanguageManager.isArabic;
    final profile = CustomerSession.authNotifier.value;
    if (match['isLadiesOnly'] == true &&
        (profile?.gender ?? '').toLowerCase() != 'female') {
      final msg = (profile == null || (profile.gender ?? '').isEmpty)
          ? (isAr
              ? 'هذا الحجز مخصص للبنات فقط (Ladies Only). سجّل دخولك وحدد النوع (أنثى) في حسابك أولاً.'
              : 'This match is Ladies Only. Sign in and set your gender to Female in your profile first.')
          : (isAr
              ? 'عذراً، هذا الحجز مخصص للبنات فقط (Ladies Only) ولا يمكن لحسابات الأولاد الانضمام إليه.'
              : 'Sorry, this Open Play match is Ladies Only.');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg)),
      );
      return;
    }
    final nameCtrl = TextEditingController(text: profile?.name ?? '');
    final phoneCtrl = TextEditingController(text: profile?.phone ?? '');
    final perPlayer = (match['perPlayerPrice'] as num?)?.round() ?? 0;
    bool isSubmitting = false;
    String? errorText;

    showLiquidGlassDialog<void>(
      context: context,
      child: StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                match['title']?.toString() ?? '',
                style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Text(
                isAr
                    ? 'نصيب الفرد: $perPlayer ج.م (يُدفع فقط لما العدد يكتمل قبل الماتش بـ 48 س)'
                    : 'Your share: EGP $perPlayer (paid only once the match fills before 48h prior)',
                style: const TextStyle(color: AppTheme.turfGreenLight, fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              if (profile == null) ...[
                LiquidGlassTextField(
                  controller: nameCtrl,
                  label: '',
                  hint: isAr ? 'اسمك' : 'Your name',
                  icon: Icons.person_outline_rounded,
                  externalLabel: false,
                  borderRadius: 16,
                ),
                const SizedBox(height: 8),
                LiquidGlassTextField(
                  controller: phoneCtrl,
                  label: '',
                  hint: isAr ? 'رقم موبايلك (لإشعار الدفع)' : 'Your phone (for payment alert)',
                  icon: Icons.phone_outlined,
                  keyboardType: TextInputType.phone,
                  externalLabel: false,
                  borderRadius: 16,
                ),
              ],
              if (errorText != null) ...[
                const SizedBox(height: 8),
                Text(errorText!, style: const TextStyle(color: Color(0xFFFCA5A5), fontSize: 12.5)),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _OpenGlassButton(
                      label: isAr ? 'إلغاء' : 'Cancel',
                      isPrimary: false,
                      onPressed: () => Navigator.of(dialogCtx).pop(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _OpenGlassButton(
                      label: isSubmitting ? (isAr ? 'جاري الانضمام...' : 'Joining...') : (isAr ? 'احجز مكاني' : 'Join Spot'),
                      isPrimary: true,
                      onPressed: isSubmitting
                          ? () {}
                          : () async {
                              final name = nameCtrl.text.trim();
                              final phone = phoneCtrl.text.trim();
                              if (profile == null) {
                                if (name.length < 2) {
                                  setDialogState(() => errorText = isAr ? 'اكتب اسمك' : 'Enter your name');
                                  return;
                                }
                                final phoneErr = validateEgyptianMobile(phone, required: true);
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
                                final updated = await ApiService.joinOpenMatch(
                                  openMatchId: match['id'].toString(),
                                  customerSessionId: session,
                                  playerName: profile?.name ?? name,
                                  playerPhone: profile?.phone ?? phone,
                                );
                                if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();
                                await _loadMatches(forceRefresh: true);
                                final myPlayer = updated['myPlayer'];
                                if (mounted &&
                                    updated['status'] == 'ReadyForPayment' &&
                                    myPlayer is Map<String, dynamic>) {
                                  _openPlayerPayment(updated, myPlayer);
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
      nameCtrl.dispose();
      phoneCtrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    final isAr = AppLanguageManager.isArabic;

    final readyToPayMatches = _matches.where((m) {
      final myPlayer = m['myPlayer'] as Map<String, dynamic>?;
      return m['status'] == 'ReadyForPayment' &&
          myPlayer != null &&
          myPlayer['paymentStatus'] == 'NotUploaded';
    }).toList();

    return Scaffold(
      backgroundColor: AppTheme.bg,
      extendBody: true,
      bottomNavigationBar: buildYallaBottomNav(context, 1),
      body: AmbientBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              YallaTabHeader(
                title: isAr ? 'العب فردي' : 'Open Play',
                allowBack: false,
              ),
              Expanded(
                child: ResponsiveBody(
                  maxWidth: 780,
                  child: RefreshIndicator(
                    onRefresh: () => _loadMatches(forceRefresh: true),
                    color: AppTheme.turfGreen,
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(
                        r.pageHorizontalPadding,
                        r.scaled(6, min: 4, max: 10),
                        r.pageHorizontalPadding,
                        r.bottomNavClearance,
                      ),
                      children: [
                        // Notification Banner when any joined match filled up!
                        ...readyToPayMatches.map((m) {
                          final myPlayer = m['myPlayer'] as Map<String, dynamic>;
                          final fee = (myPlayer['amountDue'] as num?)?.round() ?? 0;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: LiquidGlassBarSurface(
                              borderRadius: 20,
                              tintColor: AppTheme.turfGreen,
                              padding: const EdgeInsets.all(14),
                              child: Row(
                                children: [
                                  const Icon(Icons.notifications_active_outlined,
                                      color: AppTheme.turfGreenLight, size: 22),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      isAr
                                          ? 'اكتمل عدد "${m['title']}"! ادفع نصيب الفرد ($fee ج.م) دلوقتي.'
                                          : '"${m['title']}" is full! Pay your EGP $fee share now.',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  StatusPillBadge(
                                    label: isAr ? 'ادفع' : 'Pay',
                                    tone: StatusPillTone.emerald,
                                    onTap: () => _openPlayerPayment(m, myPlayer),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }),

                        // Host Solo Open Match Banner
                        LiquidGlassBarSurface(
                          borderRadius: 24,
                          padding: EdgeInsets.all(r.scaled(15, min: 12, max: 18)),
                          child: Row(
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: AppTheme.turfGreen.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: AppTheme.turfGreen.withValues(alpha: 0.45)),
                                ),
                                child: const Icon(Icons.group_add_outlined,
                                    color: AppTheme.turfGreenLight, size: 22),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      isAr ? 'ماتشات مفتوحة بدون فريق' : 'Play Solo · No Team Needed',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      isAr
                                          ? 'انضم لماتش مفتوح · الدفع لكل لاعب'
                                          : 'Join a daily open match · pay per player',
                                      style: const TextStyle(color: Colors.white70, fontSize: 12),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),

                        SizedBox(height: r.scaled(13, min: 10, max: 16)),

                        if (_isLoading)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 40),
                            child: Center(child: CircularProgressIndicator(color: AppTheme.turfGreen)),
                          )
                        else if (_errorMessage != null)
                          LiquidGlassBarSurface(
                            borderRadius: 22,
                            tintColor: Colors.redAccent,
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              children: [
                                Text(_errorMessage!, style: const TextStyle(color: Color(0xFFFCA5A5))),
                                const SizedBox(height: 10),
                                _OpenGlassButton(
                                  label: isAr ? 'إعادة المحاولة' : 'Retry',
                                  isPrimary: true,
                                  onPressed: () => _loadMatches(forceRefresh: true),
                                ),
                              ],
                            ),
                          )
                        else if (_visibleMatches.isEmpty)
                          LiquidGlassBarSurface(
                            borderRadius: 22,
                            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 28),
                            child: Column(
                              children: [
                                const Icon(Icons.group_add_outlined, color: Colors.white38, size: 36),
                                const SizedBox(height: 10),
                                Text(
                                  isAr
                                      ? 'لا توجد ماتشات مفتوحة حالياً. افتح أول حجز!'
                                      : 'No open matches right now. Host the first one!',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: Colors.white70, fontSize: 13.5),
                                ),
                              ],
                            ),
                          )
                        else
                          ..._visibleMatches.map((m) {
                            final sport = CourtSport.fromApiValue(m['sportType']?.toString());
                            final joined = (m['joinedPlayersCount'] as num?)?.toInt() ?? 0;
                            final max = ((m['maxPlayers'] as num?)?.toInt() ?? 10).clamp(1, 24);
                            final perPlayer = (m['perPlayerPrice'] as num?)?.round() ?? 0;
                            final total = (m['courtBookingPrice'] as num?)?.round() ?? 0;
                            final status = m['status']?.toString() ?? 'Open';
                            final myPlayer = m['myPlayer'] as Map<String, dynamic>?;
                            final pStatus = myPlayer?['paymentStatus']?.toString();

                            final canJoin = myPlayer == null && status == 'Open' && joined < max;
                            final canPay = myPlayer != null &&
                                status == 'ReadyForPayment' &&
                                (pStatus == 'NotUploaded' || pStatus == 'Rejected');

                            String badgeLabel;
                            StatusPillTone badgeTone;
                            if (myPlayer != null) {
                              if (pStatus == 'Approved') {
                                badgeLabel = isAr ? 'مؤكد ✓' : 'Confirmed';
                                badgeTone = StatusPillTone.emerald;
                              } else if (pStatus == 'PendingVerification') {
                                badgeLabel = isAr ? 'قيد المراجعة' : 'Pending Review';
                                badgeTone = StatusPillTone.amber;
                              } else if (status == 'ReadyForPayment') {
                                badgeLabel = isAr ? 'مكتمل · ادفع' : 'Full · Pay';
                                badgeTone = StatusPillTone.amber;
                              } else {
                                badgeLabel = isAr ? 'مسجّل' : 'Joined';
                                badgeTone = StatusPillTone.emerald;
                              }
                            } else if (status == 'ReadyForPayment' || status == 'Confirmed') {
                              badgeLabel = isAr ? 'اكتمل العدد' : 'Full';
                              badgeTone = StatusPillTone.neutral;
                            } else {
                              badgeLabel = isAr ? 'مفتوح' : 'Open';
                              badgeTone = StatusPillTone.emerald;
                            }

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: GestureDetector(
                                onTap: () => _showMatchDetailsSheet(m),
                                child: LiquidGlassBarSurface(
                                borderRadius: 24,
                                elevated: myPlayer != null,
                                padding: EdgeInsets.all(r.scaled(16, min: 13, max: 19)),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    if (m['isLadiesOnly'] == true) ...[
                                      Align(
                                        alignment: AlignmentDirectional.centerStart,
                                        child: Container(
                                          margin: const EdgeInsets.only(bottom: 10),
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: Colors.pinkAccent.withValues(alpha: 0.16),
                                            borderRadius: BorderRadius.circular(999),
                                            border: Border.all(
                                              color: Colors.pinkAccent.withValues(alpha: 0.55),
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(Icons.female_rounded, size: 14, color: Colors.pinkAccent.shade100),
                                              const SizedBox(width: 4),
                                              Text(
                                                isAr ? 'للبنات فقط • Ladies Only' : 'Ladies Only',
                                                style: TextStyle(
                                                  color: Colors.pinkAccent.shade100,
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                    Row(
                                      children: [
                                        Container(
                                          width: 42,
                                          height: 42,
                                          decoration: BoxDecoration(
                                            color: AppTheme.turfGreen.withValues(alpha: 0.14),
                                            borderRadius: BorderRadius.circular(14),
                                            border: Border.all(
                                              color: AppTheme.turfGreen.withValues(alpha: 0.42),
                                            ),
                                          ),
                                          child: Icon(sport.icon, color: AppTheme.turfGreenLight, size: 21),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                m['title']?.toString() ?? '',
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 15.5,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                '${m['courtName']} · ${m['date']} ${m['fromHour']}:00-${(m['toHour'] as num? ?? 0).toInt() + 1}:00',
                                                style: const TextStyle(color: Colors.white70, fontSize: 12),
                                              ),
                                              const SizedBox(height: 6),
                                              Row(
                                                children: [
                                                  Icon(
                                                    m['isRecorded'] == true
                                                        ? Icons.videocam_outlined
                                                        : Icons.videocam_off_outlined,
                                                    size: 13.5,
                                                    color: m['isRecorded'] == true
                                                        ? AppTheme.turfGreenLight
                                                        : Colors.white54,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    m['isRecorded'] == true
                                                        ? (isAr ? 'مُسجلة بالفيديو' : 'Recorded')
                                                        : (isAr ? 'بدون تسجيل' : 'Not Recorded'),
                                                    style: TextStyle(
                                                      color: m['isRecorded'] == true
                                                          ? AppTheme.turfGreenLight
                                                          : Colors.white54,
                                                      fontSize: 11.5,
                                                      fontWeight: FontWeight.w700,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        StatusPillBadge(label: badgeLabel, tone: badgeTone),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          isAr ? '$joined / $max لاعب' : '$joined / $max players',
                                          style: const TextStyle(
                                              color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600),
                                        ),
                                        Text(
                                          isAr ? 'المتبقي: ${max - joined}' : '${max - joined} spots left',
                                          style: const TextStyle(color: Colors.white60, fontSize: 11.5),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(999),
                                      child: LinearProgressIndicator(
                                        value: (joined / max).clamp(0.0, 1.0),
                                        minHeight: 5.5,
                                        backgroundColor: Colors.white.withValues(alpha: 0.10),
                                        valueColor: const AlwaysStoppedAnimation<Color>(AppTheme.turfGreen),
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                isAr ? 'فلوس الفرد' : 'Per player',
                                                style: const TextStyle(color: Colors.white54, fontSize: 11),
                                              ),
                                              Text(
                                                isAr ? '$perPlayer ج.م (من $total ج.م)' : 'EGP $perPlayer (of $total)',
                                                style: const TextStyle(
                                                  color: AppTheme.turfGreenLight,
                                                  fontSize: 14.5,
                                                  fontWeight: FontWeight.w900,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (canPay)
                                          _OpenGlassButton(
                                            label: isAr ? 'ادفع نصيبك' : 'Pay Share',
                                            isPrimary: true,
                                            compact: true,
                                            onPressed: () => _openPlayerPayment(m, myPlayer),
                                          )
                                        else if (canJoin)
                                          _OpenGlassButton(
                                            label: isAr ? 'انضم كلاعب' : 'Join Solo',
                                            isPrimary: true,
                                            compact: true,
                                            onPressed: () => _openJoinDialog(m),
                                          )
                                        else if (myPlayer != null && pStatus == 'NotUploaded')
                                          _OpenGlassButton(
                                            label: isAr ? 'انسحاب' : 'Leave',
                                            isPrimary: false,
                                            compact: true,
                                            onPressed: () async {
                                              await ApiService.leaveOpenMatch(
                                                openMatchId: m['id'].toString(),
                                                playerId: myPlayer['id'].toString(),
                                                customerSessionId: _sessionId,
                                              );
                                              await _loadMatches(forceRefresh: true);
                                            },
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              ),
                            );
                          }),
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

class _SheetChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SheetChip({required this.label, required this.selected, required this.onTap});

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

class _OpenHourStepper extends StatelessWidget {
  final String label;
  final int hour;
  final VoidCallback? onDecrement;
  final VoidCallback? onIncrement;

  const _OpenHourStepper({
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

class _OpenGlassButton extends StatefulWidget {
  final String label;
  final bool isPrimary;
  final bool compact;
  final VoidCallback onPressed;

  const _OpenGlassButton({
    required this.label,
    required this.isPrimary,
    this.compact = false,
    required this.onPressed,
  });

  @override
  State<_OpenGlassButton> createState() => _OpenGlassButtonState();
}

class _OpenGlassButtonState extends State<_OpenGlassButton> {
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
          tintColor: widget.isPrimary ? AppTheme.turfGreen : null,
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
                color: widget.isPrimary ? AppTheme.turfGreenLight : Colors.white,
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

class _QuickStatCol extends StatelessWidget {
  final String label;
  final String value;
  const _QuickStatCol({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: const TextStyle(color: AppTheme.turfGreenLight, fontSize: 19, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(color: Colors.white60, fontSize: 11.5)),
      ],
    );
  }
}
