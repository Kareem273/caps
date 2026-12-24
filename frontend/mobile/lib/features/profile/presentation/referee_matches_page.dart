import 'package:flutter/material.dart';
import 'package:yalla_match/core/network/api_service.dart';
import 'package:yalla_match/shared/widgets/liquid_glass_nav_bar.dart';

class RefereeMatchesPage extends StatefulWidget {
  final String refereeToken;
  const RefereeMatchesPage({super.key, required this.refereeToken});

  @override
  State<RefereeMatchesPage> createState() => _RefereeMatchesPageState();
}

class _RefereeMatchesPageState extends State<RefereeMatchesPage> {
  late Future<List<dynamic>> _future;

  @override
  void initState() {
    super.initState();
    _future = ApiService.getRefereeMatches(widget.refereeToken);
  }

  void _reload() {
    setState(() {
      _future = ApiService.getRefereeMatches(widget.refereeToken);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: const Text('Referee Assigned Matches'),
      ),
      body: FutureBuilder<List<dynamic>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(
              child: ElevatedButton(onPressed: _reload, child: const Text('Retry')),
            );
          }

          final items = (snap.data ?? const [])
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
          if (items.isEmpty) {
            return const Center(
              child: Text('No matches assigned to you yet.', style: TextStyle(color: Colors.white60)),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: items.length,
            itemBuilder: (context, i) {
              final m = items[i];
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: LiquidGlassBarSurface(
                  borderRadius: 18,
                  padding: const EdgeInsets.all(14),
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      '${m['courtName']} • ${m['area']}',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      '${m['date']} (${m['fromHour']}:00-${(int.tryParse(m['toHour']?.toString() ?? '') ?? 0) + 1}:00) • ${m['status']}',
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
                      if (saved == true) _reload();
                    },
                  ),
                ),
              );
            },
          );
        },
      ),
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
    _status = (widget.match['status'] ?? 'Scheduled').toString();
  }

  @override
  void dispose() {
    _playerIdCtrl.dispose();
    _guestNameCtrl.dispose();
    _videoUrlCtrl.dispose();
    _videoTitleCtrl.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    setState(() => _saving = true);
    try {
      await ApiService.finishRefereeMatch(widget.match['matchId'].toString(), widget.refereeToken);
      setState(() => _status = 'Finished');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _save() async {
    if (_status != 'Finished') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Mark the match as Finished first.')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      await ApiService.recordRefereeResult(
        matchId: widget.match['matchId'].toString(),
        refereeToken: widget.refereeToken,
        winningTeam: _winningTeam,
        players: [
          {
            'customerId': _playerIdCtrl.text.trim().isEmpty ? null : _playerIdCtrl.text.trim(),
            'guestName': _guestNameCtrl.text.trim().isEmpty ? null : _guestNameCtrl.text.trim(),
            'team': _playerTeam,
            'goals': _goals,
            'assists': _assists,
          }
        ],
      );

      if (_videoUrlCtrl.text.trim().isNotEmpty) {
        await ApiService.addRefereeVideo(
          matchId: widget.match['matchId'].toString(),
          refereeToken: widget.refereeToken,
          youtubeUrl: _videoUrlCtrl.text,
          title: _videoTitleCtrl.text.trim().isEmpty ? 'Match Video' : _videoTitleCtrl.text,
        );
      }

      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, title: const Text('Record Match Result')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Status: $_status', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
              if (_status != 'Finished')
                ElevatedButton(onPressed: _saving ? null : _finish, child: const Text('Mark Finished')),
            ],
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: _winningTeam,
            decoration: const InputDecoration(labelText: 'Winning Team'),
            items: const [
              DropdownMenuItem(value: 'TeamA', child: Text('Team A')),
              DropdownMenuItem(value: 'TeamB', child: Text('Team B')),
              DropdownMenuItem(value: 'Draw', child: Text('Draw')),
            ],
            onChanged: (v) {
              if (v != null) setState(() => _winningTeam = v);
            },
          ),
          TextField(controller: _playerIdCtrl, decoration: const InputDecoration(labelText: 'Player Customer ID (optional)')),
          TextField(controller: _guestNameCtrl, decoration: const InputDecoration(labelText: 'Guest Name (optional)')),
          DropdownButtonFormField<String>(
            initialValue: _playerTeam,
            decoration: const InputDecoration(labelText: 'Player Team'),
            items: const [
              DropdownMenuItem(value: 'TeamA', child: Text('Team A')),
              DropdownMenuItem(value: 'TeamB', child: Text('Team B')),
            ],
            onChanged: (v) {
              if (v != null) setState(() => _playerTeam = v);
            },
          ),
          TextField(
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Goals'),
            onChanged: (v) => _goals = (int.tryParse(v) ?? 0).clamp(0, 99),
          ),
          TextField(
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Assists'),
            onChanged: (v) => _assists = (int.tryParse(v) ?? 0).clamp(0, 99),
          ),
          const SizedBox(height: 16),
          TextField(controller: _videoUrlCtrl, decoration: const InputDecoration(labelText: 'YouTube URL (optional)')),
          TextField(controller: _videoTitleCtrl, decoration: const InputDecoration(labelText: 'Video Title')),
          const SizedBox(height: 20),
          ElevatedButton(
            onPressed: _saving ? null : _save,
            child: _saving ? const CircularProgressIndicator() : const Text('Save Result'),
          ),
        ],
      ),
    );
  }
}
