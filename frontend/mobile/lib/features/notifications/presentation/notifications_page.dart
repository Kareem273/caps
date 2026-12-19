import 'package:flutter/material.dart';
import 'package:yalla_match/core/localization/app_language.dart';
import 'package:yalla_match/core/network/api_service.dart';
import 'package:yalla_match/core/session/customer_session.dart';
import 'package:yalla_match/core/theme/app_theme.dart';
import 'package:yalla_match/core/theme/responsive.dart';
import 'package:yalla_match/shared/widgets/liquid_glass_nav_bar.dart';
import 'package:yalla_match/shared/widgets/yalla_ui_kit.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  bool _loading = true;
  String? _error;
  int _unreadCount = 0;
  List<Map<String, dynamic>> _items = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final sessionId = await CustomerSession.getOrCreate();
      final res = await ApiService.getNotifications(customerSessionId: sessionId);
      final rawList = (res['items'] as List<dynamic>? ?? const []);
      if (!mounted) return;
      setState(() {
        _unreadCount = (res['unreadCount'] as num?)?.toInt() ?? 0;
        _items = rawList.whereType<Map<String, dynamic>>().toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  Future<void> _markRead(String id) async {
    try {
      final sessionId = await CustomerSession.getOrCreate();
      await ApiService.markNotificationRead(
        customerSessionId: sessionId,
        notificationId: id,
      );
      await _load();
    } catch (_) {}
  }

  Future<void> _markAllRead() async {
    try {
      final sessionId = await CustomerSession.getOrCreate();
      await ApiService.markAllNotificationsRead(customerSessionId: sessionId);
      await _load();
    } catch (_) {}
  }

  IconData _iconForType(String type) {
    switch (type.toUpperCase()) {
      case 'REFEREE_ASSIGNED':
        return Icons.sports_rounded;
      case 'OPEN_MATCH_CANCELLED':
        return Icons.cancel_outlined;
      case 'MATCH_VIDEO_PUBLISHED':
        return Icons.play_circle_outline_rounded;
      default:
        return Icons.notifications_active_outlined;
    }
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
                title: isAr ? 'الإشعارات' : 'Notifications',
                showLogo: false,
                showAccountButton: false,
              ),
              Expanded(
                child: ResponsiveBody(
                  maxWidth: 680,
                  child: _loading
                      ? const Center(child: CircularProgressIndicator(color: AppTheme.turfGreen))
                      : _error != null
                          ? Center(
                              child: Padding(
                                padding: EdgeInsets.all(r.pageHorizontalPadding),
                                child: LiquidGlassBarSurface(
                                  borderRadius: 24,
                                  padding: const EdgeInsets.all(24),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        _error!,
                                        style: const TextStyle(color: Colors.redAccent, fontSize: 13.5),
                                        textAlign: TextAlign.center,
                                      ),
                                      const SizedBox(height: 14),
                                      OutlinedButton(
                                        onPressed: _load,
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
                            )
                          : RefreshIndicator(
                              color: AppTheme.turfGreenLight,
                              onRefresh: _load,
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
                                            Icons.notifications_none_rounded,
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
                                                isAr ? 'صندوق الإشعارات' : 'Notification Inbox',
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 17,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                              const SizedBox(height: 3),
                                              Text(
                                                isAr
                                                    ? '$_unreadCount غير مقروء من أصل ${_items.length}'
                                                    : '$_unreadCount unread of ${_items.length} total',
                                                style: const TextStyle(color: Colors.white60, fontSize: 12.5),
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (_unreadCount > 0)
                                          GestureDetector(
                                            onTap: _markAllRead,
                                            child: StatusPillBadge(
                                              label: isAr ? 'قراءة الكل' : 'Mark all read',
                                              tone: StatusPillTone.emerald,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  if (_items.isEmpty)
                                    LiquidGlassBarSurface(
                                      borderRadius: 20,
                                      padding: const EdgeInsets.all(20),
                                      child: Center(
                                        child: Text(
                                          isAr ? 'لا توجد إشعارات حالياً.' : 'No notifications yet.',
                                          style: const TextStyle(color: Colors.white60, fontSize: 13.5),
                                        ),
                                      ),
                                    )
                                  else
                                    ..._items.map((item) {
                                      final id = item['id']?.toString() ?? '';
                                      final type = item['type']?.toString() ?? 'ANNOUNCEMENT';
                                      final title = item['title']?.toString() ?? '';
                                      final body = item['body']?.toString() ?? '';
                                      final isRead = item['isRead'] == true;
                                      final createdAt = item['createdAtUtc']?.toString() ?? '';

                                      return Padding(
                                        padding: const EdgeInsets.only(bottom: 10),
                                        child: GestureDetector(
                                          onTap: isRead || id.isEmpty ? null : () => _markRead(id),
                                          child: LiquidGlassBarSurface(
                                            borderRadius: 20,
                                            elevated: !isRead,
                                            padding: const EdgeInsets.all(15),
                                            child: Row(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Container(
                                                  width: 42,
                                                  height: 42,
                                                  decoration: BoxDecoration(
                                                    color: (isRead ? Colors.white : AppTheme.turfGreen)
                                                        .withValues(alpha: 0.14),
                                                    borderRadius: BorderRadius.circular(14),
                                                    border: Border.all(
                                                      color: (isRead ? Colors.white24 : AppTheme.turfGreen)
                                                          .withValues(alpha: 0.42),
                                                    ),
                                                  ),
                                                  child: Icon(
                                                    _iconForType(type),
                                                    color: isRead ? Colors.white70 : AppTheme.turfGreenLight,
                                                    size: 20,
                                                  ),
                                                ),
                                                const SizedBox(width: 12),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment: CrossAxisAlignment.start,
                                                    children: [
                                                      Row(
                                                        children: [
                                                          Expanded(
                                                            child: Text(
                                                              title,
                                                              style: TextStyle(
                                                                color: Colors.white,
                                                                fontWeight: isRead ? FontWeight.w600 : FontWeight.w800,
                                                                fontSize: 14.5,
                                                              ),
                                                            ),
                                                          ),
                                                          if (!isRead)
                                                            StatusPillBadge(
                                                              label: isAr ? 'جديد' : 'New',
                                                              tone: StatusPillTone.emerald,
                                                            ),
                                                        ],
                                                      ),
                                                      const SizedBox(height: 5),
                                                      Text(
                                                        body,
                                                        style: const TextStyle(
                                                          color: Colors.white70,
                                                          fontSize: 13,
                                                          height: 1.35,
                                                        ),
                                                      ),
                                                      if (createdAt.isNotEmpty) ...[
                                                        const SizedBox(height: 6),
                                                        Text(
                                                          createdAt.split('T').first,
                                                          style: const TextStyle(
                                                            color: Colors.white54,
                                                            fontSize: 11.5,
                                                          ),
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
