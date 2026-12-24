import 'package:flutter/material.dart';
import 'package:yalla_match/core/localization/app_language.dart';
import 'package:yalla_match/core/network/api_service.dart';
import 'package:yalla_match/core/theme/app_theme.dart';
import 'package:yalla_match/features/auth/presentation/customer_auth_page.dart';
import 'package:yalla_match/shared/widgets/liquid_glass_nav_bar.dart';
import 'package:yalla_match/shared/widgets/yalla_ui_kit.dart';

class RefereeMatchesPage extends StatefulWidget {
  final String refereeToken;
  const RefereeMatchesPage({super.key, required this.refereeToken});

  @override
  State<RefereeMatchesPage> createState() => _RefereeMatchesPageState();
}

class _RefereeMatchesPageState extends State<RefereeMatchesPage> {
  int _tabIndex = 0;
  late Future<List<dynamic>> _availableFuture;
  late Future<List<dynamic>> _myMatchesFuture;
  String? _claimingId;

  @override
  void initState() {
    super.initState();
    _reloadAll();
  }

  void _reloadAll() {
    setState(() {
      _availableFuture = ApiService.getAvailableRefereeMatches(widget.refereeToken);
      _myMatchesFuture = ApiService.getRefereeMatches(widget.refereeToken);
    });
  }

  Future<void> _claimMatch(String matchId) async {
    final isAr = AppLanguageManager.isArabic;
    setState(() => _claimingId = matchId);
    try {
      await ApiService.claimRefereeMatch(matchId, widget.refereeToken);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isAr
                ? 'تم حجز المباراة للتحكيم بنجاح ✓'
                : 'Match claimed for refereeing ✓',
          ),
        ),
      );
      _reloadAll();
      setState(() => _tabIndex = 1);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _claimingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAr = AppLanguageManager.isArabic;
    final titles = [
      isAr ? 'مباريات متاحة للتحكيم' : 'Available Matches',
      isAr ? 'مبارياتي' : 'My Matches',
      isAr ? 'بوابة الحكم' : 'Referee Account',
    ];

    return Scaffold(
      backgroundColor: AppTheme.bg,
      extendBody: true,
      body: Container(
        decoration: AppTheme.ambientBackgroundDecoration(),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              YallaTabHeader(
                title: titles[_tabIndex],
                allowBack: false,
                showAccountButton: false,
              ),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 240),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, anim) => FadeTransition(
                    opacity: anim,
                    child: ScaleTransition(
                      scale: Tween<double>(begin: 0.985, end: 1.0).animate(anim),
                      child: child,
                    ),
                  ),
                  child: KeyedSubtree(
                    key: ValueKey(_tabIndex),
                    child: _tabIndex == 0
                        ? _buildAvailableTab(isAr)
                        : _tabIndex == 1
                            ? _buildMyMatchesTab(isAr)
                            : _buildAccountTab(isAr),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: LiquidGlassNavBar(
            currentIndex: _tabIndex,
            onTap: (idx) => setState(() => _tabIndex = idx),
            items: [
              LiquidGlassNavItem(
                icon: Icons.sports_soccer_rounded,
                label: isAr ? 'المتاحة' : 'Available',
              ),
              LiquidGlassNavItem(
                icon: Icons.assignment_turned_in_rounded,
                label: isAr ? 'مبارياتي' : 'My Matches',
              ),
              LiquidGlassNavItem(
                icon: Icons.settings_rounded,
                label: isAr ? 'الحساب' : 'Account',
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAvailableTab(bool isAr) {
    return RefreshIndicator(
      onRefresh: () async => _reloadAll(),
      child: FutureBuilder<List<dynamic>>(
        future: _availableFuture,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(
              child: LiquidGlassButton(
                label: isAr ? 'إعادة المحاولة' : 'Retry',
                onPressed: _reloadAll,
              ),
            );
          }

          final items = (snap.data ?? const [])
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();

          if (items.isEmpty) {
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 48, 16, 110),
              children: [
                LiquidGlassCard(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    children: [
                      const Icon(Icons.sports_rounded, color: AppTheme.turfGreenLight, size: 38),
                      const SizedBox(height: 10),
                      Text(
                        isAr
                            ? 'لا توجد مباريات بدون حكم حالياً.'
                            : 'No unassigned matches available right now.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white70, fontSize: 14),
                      ),
                    ],
                  ),
                ),
              ],
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
            itemCount: items.length,
            itemBuilder: (context, i) {
              final m = items[i];
              final matchId = m['matchId']?.toString() ?? '';
              final fromH = int.tryParse(m['fromHour']?.toString() ?? '') ?? 0;
              final toH = int.tryParse(m['toHour']?.toString() ?? '') ?? fromH;
              final isClaiming = _claimingId == matchId;

              return YallaAnimatedEntrance(
                index: i,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: LiquidGlassCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${m['courtName']} • ${m['area']}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppTheme.turfGreen.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: AppTheme.turfGreenLight.withValues(alpha: 0.45)),
                            ),
                            child: Text(
                              m['isOpenMatch'] == true
                                  ? (isAr ? 'أوبن بلاي' : 'Open Play')
                                  : (isAr ? 'حجز ملعب' : 'Booking'),
                              style: const TextStyle(
                                color: AppTheme.turfGreenLight,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${m['date']}  •  $fromH:00–${toH + 1}:00',
                        style: const TextStyle(color: Colors.white70, fontSize: 13),
                      ),
                      const SizedBox(height: 12),
                      LiquidGlassButton(
                        label: isClaiming
                            ? (isAr ? 'جاري الحجز...' : 'Claiming...')
                            : (isAr ? 'اختر للتحكيم' : 'Claim Match'),
                        icon: Icons.check_circle_outline_rounded,
                        height: 42,
                        borderRadius: 14,
                        onPressed: isClaiming ? null : () => _claimMatch(matchId),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
        },
      ),
    );
  }

  Widget _buildMyMatchesTab(bool isAr) {
    return RefreshIndicator(
      onRefresh: () async => _reloadAll(),
      child: FutureBuilder<List<dynamic>>(
        future: _myMatchesFuture,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(
              child: LiquidGlassButton(
                label: isAr ? 'إعادة المحاولة' : 'Retry',
                onPressed: _reloadAll,
              ),
            );
          }

          final items = (snap.data ?? const [])
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
          if (items.isEmpty) {
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 48, 16, 110),
              children: [
                LiquidGlassCard(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    children: [
                      const Icon(Icons.assignment_outlined, color: Colors.white54, size: 38),
                      const SizedBox(height: 10),
                      Text(
                        isAr
                            ? 'لا توجد مباريات مسندة لك حتى الآن. اختر من تبويب المتاحة!'
                            : 'No matches assigned to you yet. Claim one from Available!',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white70, fontSize: 14),
                      ),
                    ],
                  ),
                ),
              ],
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
            itemCount: items.length,
            itemBuilder: (context, i) {
              final m = items[i];
              final fromH = int.tryParse(m['fromHour']?.toString() ?? '') ?? 0;
              final toH = int.tryParse(m['toHour']?.toString() ?? '') ?? fromH;
              return YallaAnimatedEntrance(
                index: i,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: LiquidGlassCard(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      '${m['courtName']} • ${m['area']}',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      '${m['date']} ($fromH:00-${toH + 1}:00) • ${m['status']}',
                      style: const TextStyle(color: Colors.white60),
                    ),
                    trailing: const Icon(Icons.chevron_right, color: Colors.white70),
                    onTap: () async {
                      final saved = await Navigator.of(context).push<bool>(
                        MaterialPageRoute(
                          builder: (_) => _RefereeResultEditorPage(
                            refereeToken: widget.refereeToken,
                            match: m,
                          ),
                        ),
                      );
                      if (saved == true) _reloadAll();
                    },
                  ),
                ),
              ),
            );
          },
        );
        },
      ),
    );
  }

  Widget _buildAccountTab(bool isAr) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
      children: [
        LiquidGlassCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.turfGreen.withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.sports_rounded, color: AppTheme.turfGreenLight, size: 26),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isAr ? 'حساب حكم Yalla Match' : 'Yalla Match Referee',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          isAr
                              ? 'تصفح المباريات المتاحة وسجّل النتائج والإحصائيات'
                              : 'Claim matches, finish games, and record player stats',
                          style: const TextStyle(color: Colors.white60, fontSize: 12.5),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              LiquidGlassButton(
                label: isAr ? 'تغيير اللغة (English)' : 'Switch Language (العربية)',
                isPrimary: false,
                icon: Icons.language_rounded,
                height: 44,
                borderRadius: 14,
                onPressed: () {
                  AppLanguageManager.setLanguage(isAr ? 'English' : 'Arabic');
                  setState(() {});
                },
              ),
              const SizedBox(height: 10),
              LiquidGlassButton(
                label: isAr ? 'تسجيل الخروج' : 'Sign Out',
                isPrimary: false,
                icon: Icons.logout_rounded,
                height: 44,
                borderRadius: 14,
                onPressed: () {
                  Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute(builder: (_) => const CustomerAuthPage()),
                    (route) => false,
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RefereeResultEditorPage extends StatefulWidget {
  final String refereeToken;
  final Map<String, dynamic> match;
  const _RefereeResultEditorPage({required this.refereeToken, required this.match});

  @override
  State<_RefereeResultEditorPage> createState() => _RefereeResultEditorPageState();
}

class _RefereeResultEditorPageState extends State<_RefereeResultEditorPage> {
  late String _status;
  String _winningTeam = 'TeamA';
  final _playerIdCtrl = TextEditingController();
  final _guestNameCtrl = TextEditingController();
  String _playerTeam = 'TeamA';
  int _goals = 0;
  int _assists = 0;
  final _videoUrlCtrl = TextEditingController();
  final _videoTitleCtrl = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _status = widget.match['status']?.toString() ?? 'Scheduled';
    _winningTeam = widget.match['winningTeam']?.toString() ?? 'TeamA';
  }

  @override
  void dispose() {
    _playerIdCtrl.dispose();
    _guestNameCtrl.dispose();
    _videoUrlCtrl.dispose();
    _videoTitleCtrl.dispose();
    super.dispose();
  }

  Future<void> _finishMatch() async {
    setState(() => _saving = true);
    try {
      await ApiService.finishRefereeMatch(widget.match['matchId'].toString(), widget.refereeToken);
      if (mounted) setState(() => _status = 'Finished');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveResultAndVideo() async {
    setState(() => _saving = true);
    try {
      final players = <Map<String, dynamic>>[];
      if (_playerIdCtrl.text.trim().isNotEmpty || _guestNameCtrl.text.trim().isNotEmpty) {
        players.add({
          if (_playerIdCtrl.text.trim().isNotEmpty) 'customerId': _playerIdCtrl.text.trim(),
          if (_guestNameCtrl.text.trim().isNotEmpty) 'guestName': _guestNameCtrl.text.trim(),
          'team': _playerTeam,
          'goals': _goals,
          'assists': _assists,
        });
      }
      await ApiService.recordRefereeResult(
        matchId: widget.match['matchId'].toString(),
        refereeToken: widget.refereeToken,
        winningTeam: _winningTeam,
        players: players,
      );

      if (_videoUrlCtrl.text.trim().isNotEmpty) {
        await ApiService.addRefereeVideo(
          matchId: widget.match['matchId'].toString(),
          refereeToken: widget.refereeToken,
          youtubeUrl: _videoUrlCtrl.text.trim(),
          title: _videoTitleCtrl.text.trim().isEmpty
              ? '${widget.match['courtName']} Highlights'
              : _videoTitleCtrl.text.trim(),
        );
      }

      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isFinished = _status == 'Finished';
    return Scaffold(
      backgroundColor: AppTheme.bg,
      body: Container(
        decoration: AppTheme.ambientBackgroundDecoration(),
        child: SafeArea(
          child: Column(
            children: [
              LiquidGlassPillHeader(
                title: '${widget.match['courtName']}',
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    LiquidGlassCard(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Status: $_status', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                          if (!isFinished)
                            LiquidGlassButton(
                              label: 'Finish Match',
                              height: 38,
                              borderRadius: 12,
                              onPressed: _saving ? null : _finishMatch,
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (!isFinished)
                      const Text(
                        'Finish the match first to record results and stats.',
                        style: TextStyle(color: Colors.amber),
                      ),
                    if (isFinished) ...[
                      DropdownButtonFormField<String>(
                        initialValue: _winningTeam,
                        dropdownColor: const Color(0xFF161B18),
                        style: const TextStyle(color: Colors.white),
                        decoration: const InputDecoration(labelText: 'Winning Team'),
                        items: const [
                          DropdownMenuItem(value: 'TeamA', child: Text('Team A')),
                          DropdownMenuItem(value: 'TeamB', child: Text('Team B')),
                          DropdownMenuItem(value: 'Draw', child: Text('Draw')),
                        ],
                        onChanged: (v) => setState(() => _winningTeam = v ?? 'TeamA'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _playerIdCtrl,
                        style: const TextStyle(color: Colors.white),
                        decoration: const InputDecoration(labelText: 'Player UUID (optional)'),
                      ),
                      TextField(
                        controller: _guestNameCtrl,
                        style: const TextStyle(color: Colors.white),
                        decoration: const InputDecoration(labelText: 'Or Guest Player Name'),
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: _playerTeam,
                              dropdownColor: const Color(0xFF161B18),
                              style: const TextStyle(color: Colors.white),
                              decoration: const InputDecoration(labelText: 'Team'),
                              items: const [
                                DropdownMenuItem(value: 'TeamA', child: Text('Team A')),
                                DropdownMenuItem(value: 'TeamB', child: Text('Team B')),
                              ],
                              onChanged: (v) => setState(() => _playerTeam = v ?? 'TeamA'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextFormField(
                              initialValue: '0',
                              keyboardType: TextInputType.number,
                              style: const TextStyle(color: Colors.white),
                              decoration: const InputDecoration(labelText: 'Goals'),
                              onChanged: (v) => _goals = int.tryParse(v) ?? 0,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextFormField(
                              initialValue: '0',
                              keyboardType: TextInputType.number,
                              style: const TextStyle(color: Colors.white),
                              decoration: const InputDecoration(labelText: 'Assists'),
                              onChanged: (v) => _assists = int.tryParse(v) ?? 0,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _videoUrlCtrl,
                        style: const TextStyle(color: Colors.white),
                        decoration: const InputDecoration(labelText: 'YouTube Video URL (optional)'),
                      ),
                      TextField(
                        controller: _videoTitleCtrl,
                        style: const TextStyle(color: Colors.white),
                        decoration: const InputDecoration(labelText: 'Video Title'),
                      ),
                      const SizedBox(height: 20),
                      LiquidGlassButton(
                        label: _saving ? 'Saving...' : 'Save Result & Video',
                        height: 46,
                        borderRadius: 16,
                        onPressed: _saving ? null : _saveResultAndVideo,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
