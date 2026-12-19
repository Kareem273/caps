import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:yalla_match/core/localization/app_language.dart';
import 'package:yalla_match/core/network/api_service.dart';
import 'package:yalla_match/core/session/customer_session.dart';
import 'package:yalla_match/core/theme/app_theme.dart';
import 'package:yalla_match/core/theme/responsive.dart';
import 'package:yalla_match/core/utils/phone_validation.dart';
import 'package:yalla_match/features/bookings/presentation/payment_transfer_page.dart';
import 'package:yalla_match/shared/models/court_sport.dart';
import 'package:yalla_match/shared/widgets/liquid_glass_nav_bar.dart';
import 'package:yalla_match/shared/widgets/yalla_ui_kit.dart';

class TournamentDetailsPage extends StatefulWidget {
  final String tournamentId;
  final Map<String, dynamic>? initialTournament;

  const TournamentDetailsPage({
    super.key,
    required this.tournamentId,
    this.initialTournament,
  });

  @override
  State<TournamentDetailsPage> createState() => _TournamentDetailsPageState();
}

class _TournamentDetailsPageState extends State<TournamentDetailsPage> {
  Map<String, dynamic>? _tournament;
  bool _isLoading = true;
  bool _isBusy = false;
  String _sessionId = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    _tournament = widget.initialTournament;
    _loadDetails();
  }

  Future<void> _loadDetails({bool forceRefresh = false}) async {
    setState(() {
      _isLoading = _tournament == null;
      _error = null;
    });
    try {
      final session = await CustomerSession.getOrCreate();
      final data = await ApiService.getTournamentById(
        tournamentId: widget.tournamentId,
        customerSessionId: session,
        forceRefresh: forceRefresh,
      );
      if (!mounted) return;
      setState(() {
        _sessionId = session;
        _tournament = data;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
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
      if (mounted) _loadDetails(forceRefresh: true);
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
      if (mounted) _loadDetails();
    });
  }

  Future<void> _generateFixtures() async {
    setState(() => _isBusy = true);
    try {
      final session = _sessionId.isNotEmpty ? _sessionId : await CustomerSession.getOrCreate();
      final updated = await ApiService.generateTournamentFixtures(
        tournamentId: widget.tournamentId,
        customerSessionId: session,
      );
      if (!mounted) return;
      setState(() {
        _tournament = updated;
        _isBusy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  void _openMatchEditor({Map<String, dynamic>? existingMatch}) {
    final isAr = AppLanguageManager.isArabic;
    final t = _tournament;
    if (t == null) return;

    final labelCtrl = TextEditingController(
      text: existingMatch?['matchLabel']?.toString() ??
          (isAr ? 'ماتش ${(t['matches'] as List? ?? []).length + 1}' : 'Match ${(t['matches'] as List? ?? []).length + 1}'),
    );
    final homeCtrl = TextEditingController(text: existingMatch?['homeTeamName']?.toString() ?? '');
    final awayCtrl = TextEditingController(text: existingMatch?['awayTeamName']?.toString() ?? '');

    final baseDate = DateTime.tryParse(t['date']?.toString() ?? '') ?? DateTime.now().add(const Duration(days: 3));
    DateTime matchDate = DateTime.tryParse(existingMatch?['date']?.toString() ?? '') ?? baseDate;
    int fromHour = (existingMatch?['fromHour'] as num?)?.toInt() ?? (t['fromHour'] as num?)?.toInt() ?? 20;
    int toHour = (existingMatch?['toHour'] as num?)?.toInt() ?? (t['toHour'] as num?)?.toInt() ?? fromHour;
    int roundNumber = (existingMatch?['roundNumber'] as num?)?.toInt() ?? 1;
    bool saving = false;
    String? err;

    showLiquidGlassDialog<void>(
      context: context,
      child: StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          final dateStr =
              '${matchDate.year}-${matchDate.month.toString().padLeft(2, '0')}-${matchDate.day.toString().padLeft(2, '0')}';
          return SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  existingMatch == null
                      ? (isAr ? 'إضافة موعد ماتش' : 'Schedule New Match')
                      : (isAr ? 'تعديل موعد الماتش' : 'Edit Match Schedule'),
                  style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                LiquidGlassTextField(
                  controller: labelCtrl,
                  label: '',
                  hint: isAr ? 'وصف الماتش (مثلاً: الجولة 1)' : 'Match label (e.g. Round 1)',
                  icon: Icons.flag_outlined,
                  externalLabel: false,
                  borderRadius: 16,
                ),
                const SizedBox(height: 8),
                LiquidGlassTextField(
                  controller: homeCtrl,
                  label: '',
                  hint: isAr ? 'الفريق الأول' : 'Home team',
                  icon: Icons.shield_outlined,
                  externalLabel: false,
                  borderRadius: 16,
                ),
                const SizedBox(height: 8),
                LiquidGlassTextField(
                  controller: awayCtrl,
                  label: '',
                  hint: isAr ? 'الفريق الثاني' : 'Away team',
                  icon: Icons.shield_outlined,
                  externalLabel: false,
                  borderRadius: 16,
                ),
                const SizedBox(height: 10),
                GestureDetector(
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: dialogCtx,
                      initialDate: matchDate,
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 120)),
                    );
                    if (picked != null) setDialogState(() => matchDate = picked);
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
                        const Icon(Icons.calendar_today_outlined, color: AppTheme.turfGreenLight, size: 17),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            dateStr,
                            style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                        Text(
                          isAr ? 'تغيير اليوم' : 'Pick day',
                          style: const TextStyle(color: AppTheme.turfGreenLight, fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _DetailHourStepper(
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
                      child: _DetailHourStepper(
                        label: isAr ? 'إلى' : 'To',
                        hour: (toHour + 1).clamp(1, 24),
                        onDecrement: toHour > fromHour ? () => setDialogState(() => toHour -= 1) : null,
                        onIncrement: toHour < 23 ? () => setDialogState(() => toHour += 1) : null,
                      ),
                    ),
                  ],
                ),
                if (err != null) ...[
                  const SizedBox(height: 8),
                  Text(err!, style: const TextStyle(color: Color(0xFFFCA5A5), fontSize: 12.5)),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _DetailGlassButton(
                        label: isAr ? 'إلغاء' : 'Cancel',
                        isPrimary: false,
                        onPressed: () {
                          Navigator.of(dialogCtx).pop();
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _DetailGlassButton(
                        label: saving ? (isAr ? 'حفظ...' : 'Saving...') : (isAr ? 'حفظ الموعد' : 'Save'),
                        isPrimary: true,
                        onPressed: saving
                            ? () {}
                            : () async {
                                setDialogState(() {
                                  saving = true;
                                  err = null;
                                });
                                try {
                                  final session = _sessionId.isNotEmpty
                                      ? _sessionId
                                      : await CustomerSession.getOrCreate();
                                  final updated = await ApiService.upsertTournamentMatch(
                                    tournamentId: widget.tournamentId,
                                    customerSessionId: session,
                                    matchId: existingMatch?['id']?.toString(),
                                    roundNumber: roundNumber,
                                    matchLabel: labelCtrl.text.trim(),
                                    homeTeamName: homeCtrl.text.trim().isEmpty ? 'TBD' : homeCtrl.text.trim(),
                                    awayTeamName: awayCtrl.text.trim().isEmpty ? 'TBD' : awayCtrl.text.trim(),
                                    date: dateStr,
                                    fromHour: fromHour,
                                    toHour: toHour,
                                    isScheduled: true,
                                  );
                                  if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();
                                  if (mounted) setState(() => _tournament = updated);
                                } catch (e) {
                                  setDialogState(() {
                                    saving = false;
                                    err = e.toString().replaceFirst('Exception: ', '');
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
      labelCtrl.dispose();
      homeCtrl.dispose();
      awayCtrl.dispose();
    });
  }

  void _openJoinDialog(Map<String, dynamic> tournament) {
    final isAr = AppLanguageManager.isArabic;
    final profile = CustomerSession.authNotifier.value;
    final hasAccount = profile != null;
    final teamController = TextEditingController();
    final phoneController = TextEditingController(text: profile?.phone ?? '');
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
                isAr ? 'انضم للمسابقة' : 'Join Competition',
                style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800),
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
                Text(errorText!, style: const TextStyle(color: Color(0xFFFCA5A5), fontSize: 12.5)),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _DetailGlassButton(
                      label: isAr ? 'إلغاء' : 'Cancel',
                      isPrimary: false,
                      onPressed: () {
                        Navigator.of(dialogCtx).pop();
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _DetailGlassButton(
                      label: isSubmitting
                          ? (isAr ? 'جاري التسجيل...' : 'Joining...')
                          : (isAr ? 'سجّل فريقك' : 'Join Team'),
                      isPrimary: true,
                      onPressed: isSubmitting
                          ? () {}
                          : () async {
                              final name = teamController.text.trim();
                              final captainPhone = phoneController.text.trim();
                              if (name.length < 2) {
                                setDialogState(() => errorText = isAr ? 'اكتب اسم الفريق' : 'Enter team name');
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
                                  teamName: name,
                                  captainName: profile?.name,
                                  captainPhone: hasAccount ? profile.phone : captainPhone,
                                );
                                if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();
                                if (mounted) {
                                  setState(() => _tournament = updated);
                                  final myTeam = updated['myTeam'];
                                  if (myTeam is Map<String, dynamic>) {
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
    final t = _tournament;

    final sport = CourtSport.fromApiValue(t?['sportType']?.toString());
    final teams = (t?['teams'] as List?)?.whereType<Map<String, dynamic>>().toList() ?? [];
    final matches = (t?['matches'] as List?)?.whereType<Map<String, dynamic>>().toList() ?? [];
    final myTeam = t?['myTeam'] as Map<String, dynamic>?;
    final isOrganizer = t?['isOrganizer'] == true;
    final teamShare = (t?['teamShareAmount'] as num?)?.round() ?? 0;
    final courtTotal = (t?['courtBookingPrice'] as num?)?.round() ?? 0;
    final durationDays = (t?['durationDays'] as num?)?.toInt() ?? 1;
    final schedulingMode = t?['schedulingMode']?.toString() ?? 'AllAtOnce';
    final statusRaw = t?['status']?.toString() ?? 'Open';
    final maxTeams = (t?['maxTeams'] as num?)?.toInt() ?? 8;
    final registeredCount = (t?['registeredTeamsCount'] as num?)?.toInt() ?? teams.length;
    final paymentStatus = myTeam?['paymentStatus']?.toString();
    final matchScheduled = myTeam?['matchScheduled'] == true;
    final isPendingActivation = statusRaw == 'PendingActivation';
    final activationStatus = t?['activationPaymentStatus']?.toString() ?? 'NotUploaded';
    final activationFee = (t?['activationFeeAmount'] as num?)?.round() ?? 100;
    final needsActivationPay =
        isOrganizer && isPendingActivation && (activationStatus == 'NotUploaded' || activationStatus == 'Rejected');
    final needsPayment = !isPendingActivation && myTeam != null && paymentStatus == 'NotUploaded' && matchScheduled;
    final waitingSchedule = !isPendingActivation && myTeam != null && paymentStatus == 'NotUploaded' && !matchScheduled;
    final canJoin = !isPendingActivation && myTeam == null && statusRaw != 'Full' && statusRaw != 'Ongoing' && registeredCount < maxTeams;

    return Scaffold(
      backgroundColor: AppTheme.bg,
      body: AmbientBackground(
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              YallaTabHeader(
                title: isAr ? 'تفاصيل المسابقة' : 'Tournament Details',
                showLogo: false,
                showAccountButton: false,
              ),
              Expanded(
                child: _isLoading
                    ? const Center(child: CircularProgressIndicator(color: AppTheme.turfGreen))
                    : t == null
                        ? Center(
                            child: Text(
                              _error ?? (isAr ? 'تعذر تحميل المسابقة' : 'Could not load tournament'),
                              style: const TextStyle(color: Colors.white70),
                            ),
                          )
                        : ResponsiveBody(
                            maxWidth: 780,
                            child: RefreshIndicator(
                              onRefresh: () => _loadDetails(forceRefresh: true),
                              color: AppTheme.turfGreen,
                              child: ListView(
                                padding: EdgeInsets.fromLTRB(
                                  r.pageHorizontalPadding,
                                  r.scaled(6, min: 4, max: 10),
                                  r.pageHorizontalPadding,
                                  r.scaled(28, min: 20, max: 36),
                                ),
                                children: [
                                  // Hero Overview Card
                                  LiquidGlassBarSurface(
                                    borderRadius: 24,
                                    padding: EdgeInsets.all(r.scaled(16, min: 13, max: 20)),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Container(
                                              width: 46,
                                              height: 46,
                                              decoration: BoxDecoration(
                                                color: AppTheme.turfGreen.withValues(alpha: 0.16),
                                                borderRadius: BorderRadius.circular(14),
                                                border: Border.all(
                                                  color: AppTheme.turfGreen.withValues(alpha: 0.45),
                                                ),
                                              ),
                                              child: Icon(sport.icon, color: AppTheme.turfGreenLight, size: 24),
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    t['title']?.toString() ?? '',
                                                    style: TextStyle(
                                                      color: Colors.white,
                                                      fontSize: r.scaled(17.5, min: 15.5, max: 20),
                                                      fontWeight: FontWeight.w900,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 3),
                                                  Text(
                                                    '${t['format'] ?? ''} · ${isAr ? sport.arabicLabel : sport.label}',
                                                    style: const TextStyle(
                                                      color: AppTheme.turfGreenLight,
                                                      fontSize: 12.5,
                                                      fontWeight: FontWeight.w700,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            StatusPillBadge(
                                              label: statusRaw,
                                              tone: statusRaw == 'Open'
                                                  ? StatusPillTone.emerald
                                                  : statusRaw == 'AlmostFull'
                                                      ? StatusPillTone.amber
                                                      : StatusPillTone.neutral,
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 14),
                                        _InfoRow(
                                          icon: Icons.location_on_outlined,
                                          text: '${t['courtName'] ?? ''} · ${t['courtPlace'] ?? ''}',
                                        ),
                                        const SizedBox(height: 7),
                                        _InfoRow(
                                          icon: Icons.date_range_rounded,
                                          text: isAr
                                              ? 'المدة: $durationDays يوم (${t['date']} ← ${t['endDate'] ?? t['date']})'
                                              : 'Duration: $durationDays day(s) (${t['date']} → ${t['endDate'] ?? t['date']})',
                                        ),
                                        const SizedBox(height: 7),
                                        _InfoRow(
                                          icon: Icons.schedule_rounded,
                                          text: isAr
                                              ? 'ساعات اللعب: ${t['fromHour']}:00 - ${(t['toHour'] as num? ?? 0).toInt() + 1}:00 (${t['matchDays'] ?? ''})'
                                              : 'Match hours: ${t['fromHour']}:00 - ${(t['toHour'] as num? ?? 0).toInt() + 1}:00 (${t['matchDays'] ?? ''})',
                                        ),
                                        const SizedBox(height: 7),
                                        _InfoRow(
                                          icon: Icons.event_note_outlined,
                                          text: schedulingMode == 'PerMatch'
                                              ? (isAr ? 'الجدول: تحديد كل ماتش لوحده' : 'Scheduling: Per match')
                                              : (isAr ? 'الجدول: تحديد المواعيد مرة واحدة' : 'Scheduling: All at once'),
                                        ),
                                        const SizedBox(height: 7),
                                        _InfoRow(
                                          icon: Icons.timer_outlined,
                                          text: isAr
                                              ? 'ديدلاين التسجيل: قبلها بـ 48 س · ديدلاين الدفع: قبلها بـ 24 س'
                                              : 'Reg deadline: 48h prior · Payment deadline: 24h prior',
                                        ),
                                        const SizedBox(height: 12),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                          decoration: BoxDecoration(
                                            color: AppTheme.turfGreen.withValues(alpha: 0.12),
                                            borderRadius: BorderRadius.circular(14),
                                            border: Border.all(
                                              color: AppTheme.turfGreen.withValues(alpha: 0.35),
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: [
                                              Text(
                                                isAr
                                                    ? 'نصيب كل فريق (50% حجز)'
                                                    : 'Team share (50% court)',
                                                style: const TextStyle(
                                                  color: Colors.white70,
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                              Text(
                                                isAr
                                                    ? '$teamShare ج.م (من $courtTotal ج.م)'
                                                    : 'EGP $teamShare (of EGP $courtTotal)',
                                                style: const TextStyle(
                                                  color: AppTheme.turfGreenLight,
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w900,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),

                                  const SizedBox(height: 14),

                                  // Activation Fee Banner (when PendingActivation)
                                  if (isPendingActivation)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 12),
                                      child: LiquidGlassBarSurface(
                                        borderRadius: 16,
                                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                                        child: Row(
                                          children: [
                                            const Icon(Icons.verified_outlined, color: Colors.amberAccent, size: 18),
                                            const SizedBox(width: 9),
                                            Expanded(
                                              child: Text(
                                                activationStatus == 'PendingVerification'
                                                    ? (isAr
                                                        ? 'تم رفع إيصال رسوم التفعيل ($activationFee ج.م) وبانتظار مراجعة الإدارة.'
                                                        : 'Activation receipt (EGP $activationFee) uploaded and pending review.')
                                                    : (isAr
                                                        ? 'يجب دفع رسوم تفعيل المسابقة ($activationFee ج.م) لتظهر للفرق.'
                                                        : 'Pay the activation fee (EGP $activationFee) to publish this tournament.'),
                                                style: const TextStyle(
                                                  color: Colors.white70,
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  if (needsActivationPay)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 14),
                                      child: _DetailGlassButton(
                                        label: isAr
                                            ? 'ادفع رسوم التفعيل ($activationFee ج.م)'
                                            : 'Pay Activation Fee (EGP $activationFee)',
                                        isPrimary: true,
                                        onPressed: () => _openActivationPayment(t),
                                      ),
                                    ),
                                  // Action Bar (Join / Pay 50% / Waiting Schedule / Leave)
                                  if (waitingSchedule)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 12),
                                      child: LiquidGlassBarSurface(
                                        borderRadius: 16,
                                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                                        child: Row(
                                          children: [
                                            const Icon(Icons.schedule_rounded, color: Colors.amberAccent, size: 18),
                                            const SizedBox(width: 9),
                                            Expanded(
                                              child: Text(
                                                isAr
                                                    ? 'تم تسجيل فريقك — سيُفتح دفع الـ 50% فور تحديد موعد ماتشك.'
                                                    : 'Team registered — 50% payment opens once your match is scheduled.',
                                                style: const TextStyle(
                                                  color: Colors.white70,
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  if (canJoin || needsPayment || (myTeam != null && myTeam['status']?.toString() != 'Approved'))
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 14),
                                      child: Row(
                                        children: [
                                          if (canJoin)
                                            Expanded(
                                              child: _DetailGlassButton(
                                                label: isAr ? 'سجّل فريقك' : 'Join Team',
                                                isPrimary: true,
                                                onPressed: () => _openJoinDialog(t),
                                              ),
                                            ),
                                          if (needsPayment)
                                            Expanded(
                                              child: _DetailGlassButton(
                                                label: isAr ? 'ادفع نص الحجز الآن' : 'Pay 50% Now',
                                                isPrimary: true,
                                                onPressed: () => _openTeamPayment(t, myTeam),
                                              ),
                                            ),
                                          if (myTeam != null && myTeam['status']?.toString() != 'Approved') ...[
                                            if (needsPayment) const SizedBox(width: 10),
                                            Expanded(
                                              child: _DetailGlassButton(
                                                label: isAr ? 'انسحاب' : 'Leave',
                                                isPrimary: false,
                                                isDestructive: true,
                                                onPressed: () async {
                                                  await ApiService.withdrawTournamentTeam(
                                                    tournamentId: t['id'].toString(),
                                                    teamId: myTeam['id'].toString(),
                                                    customerSessionId: _sessionId,
                                                  );
                                                  await _loadDetails();
                                                },
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),

                                  // Teams Section
                                  LiquidGlassBarSurface(
                                    borderRadius: 24,
                                    padding: EdgeInsets.all(r.scaled(16, min: 13, max: 20)),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              isAr
                                                  ? 'الفرق المشاركة ($registeredCount / $maxTeams)'
                                                  : 'Registered Teams ($registeredCount / $maxTeams)',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 15.5,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 10),
                                        if (teams.isEmpty)
                                          Text(
                                            isAr ? 'لم ينضم أي فريق بعد.' : 'No teams joined yet.',
                                            style: const TextStyle(color: Colors.white60, fontSize: 13),
                                          )
                                        else
                                          ...teams.map(
                                            (team) => Padding(
                                              padding: const EdgeInsets.only(bottom: 8),
                                              child: Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                                decoration: BoxDecoration(
                                                  color: Colors.white.withValues(alpha: 0.04),
                                                  borderRadius: BorderRadius.circular(14),
                                                  border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
                                                ),
                                                child: Row(
                                                  children: [
                                                    const Icon(Icons.shield_outlined,
                                                        color: AppTheme.turfGreenLight, size: 18),
                                                    const SizedBox(width: 10),
                                                    Expanded(
                                                      child: Text(
                                                        team['teamName']?.toString() ?? '',
                                                        style: const TextStyle(
                                                          color: Colors.white,
                                                          fontSize: 13.5,
                                                          fontWeight: FontWeight.w700,
                                                        ),
                                                      ),
                                                    ),
                                                    StatusPillBadge(
                                                      label: team['paymentStatus']?.toString() ?? 'NotUploaded',
                                                      tone: team['paymentStatus'] == 'Approved'
                                                          ? StatusPillTone.emerald
                                                          : StatusPillTone.amber,
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),

                                  const SizedBox(height: 14),

                                  // Matches / Fixtures Section
                                  LiquidGlassBarSurface(
                                    borderRadius: 24,
                                    padding: EdgeInsets.all(r.scaled(16, min: 13, max: 20)),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                isAr
                                                    ? 'جدول الماتشات (${matches.length})'
                                                    : 'Match Schedule (${matches.length})',
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 15.5,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ),
                                            if (isOrganizer) ...[
                                              StatusPillBadge(
                                                label: _isBusy
                                                    ? '...'
                                                    : (isAr ? 'توليد الجدول' : 'Auto-Generate'),
                                                tone: StatusPillTone.emerald,
                                                onTap: _isBusy ? null : _generateFixtures,
                                              ),
                                              const SizedBox(width: 6),
                                              StatusPillBadge(
                                                label: isAr ? '+ ماتش' : '+ Match',
                                                tone: StatusPillTone.neutral,
                                                onTap: () => _openMatchEditor(),
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 10),
                                        if (matches.isEmpty)
                                          Text(
                                            isOrganizer
                                                ? (isAr
                                                    ? 'لم يتم تحديد مواعيد الماتشات بعد. اضغط "توليد الجدول" أو "+ ماتش".'
                                                    : 'No matches scheduled yet. Tap "Auto-Generate" or "+ Match".')
                                                : (isAr
                                                    ? 'سيتم نشر جدول الماتشات من المنظم قريباً.'
                                                    : 'Match schedule will be published by the organizer soon.'),
                                            style: const TextStyle(color: Colors.white60, fontSize: 13),
                                          )
                                        else
                                          ...matches.map((m) {
                                            final isScheduled = m['isScheduled'] == true;
                                            return Padding(
                                              padding: const EdgeInsets.only(bottom: 8),
                                              child: GestureDetector(
                                                onTap: isOrganizer ? () => _openMatchEditor(existingMatch: m) : null,
                                                child: Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                                  decoration: BoxDecoration(
                                                    color: Colors.white.withValues(alpha: 0.04),
                                                    borderRadius: BorderRadius.circular(14),
                                                    border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
                                                  ),
                                                  child: Row(
                                                    children: [
                                                      Expanded(
                                                        child: Column(
                                                          crossAxisAlignment: CrossAxisAlignment.start,
                                                          children: [
                                                            Text(
                                                              m['matchLabel']?.toString() ?? '',
                                                              style: const TextStyle(
                                                                color: AppTheme.turfGreenLight,
                                                                fontSize: 11,
                                                                fontWeight: FontWeight.w700,
                                                              ),
                                                            ),
                                                            const SizedBox(height: 2),
                                                            Text(
                                                              '${m['homeTeamName']}  vs  ${m['awayTeamName']}',
                                                              style: const TextStyle(
                                                                color: Colors.white,
                                                                fontSize: 13.5,
                                                                fontWeight: FontWeight.w800,
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                      Column(
                                                        crossAxisAlignment: CrossAxisAlignment.end,
                                                        children: [
                                                          Text(
                                                            isScheduled
                                                                ? '${m['date']} · ${m['fromHour']}:00'
                                                                : (isAr ? 'يتحدد لاحقاً' : 'TBD'),
                                                            style: TextStyle(
                                                              color: isScheduled ? Colors.white70 : Colors.amberAccent,
                                                              fontSize: 12,
                                                              fontWeight: FontWeight.w700,
                                                            ),
                                                          ),
                                                          if (isOrganizer)
                                                            Text(
                                                              isAr ? 'تعديل' : 'Edit',
                                                              style: const TextStyle(
                                                                color: AppTheme.turfGreenLight,
                                                                fontSize: 11,
                                                              ),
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

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String text;

  const _InfoRow({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: AppTheme.turfGreenLight, size: 16),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

class _DetailHourStepper extends StatelessWidget {
  final String label;
  final int hour;
  final VoidCallback? onDecrement;
  final VoidCallback? onIncrement;

  const _DetailHourStepper({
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

class _DetailGlassButton extends StatefulWidget {
  final String label;
  final bool isPrimary;
  final bool isDestructive;
  final VoidCallback onPressed;

  const _DetailGlassButton({
    required this.label,
    required this.isPrimary,
    this.isDestructive = false,
    required this.onPressed,
  });

  @override
  State<_DetailGlassButton> createState() => _DetailGlassButtonState();
}

class _DetailGlassButtonState extends State<_DetailGlassButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    Color? tint;
    Color fg = Colors.white;
    if (widget.isDestructive) {
      tint = const Color(0xFFEF4444);
      fg = const Color(0xFFFCA5A5);
    } else if (widget.isPrimary) {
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
            horizontal: r.scaled(14, min: 10, max: 18),
            vertical: r.scaled(11, min: 9, max: 13),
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
