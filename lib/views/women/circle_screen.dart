import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/app_colors.dart';
import '../../core/auth_errors.dart';
import '../../core/di/backend_locator.dart';
import '../../core/network/ws_client.dart';
import '../../services/connection_service.dart';
import '../../services/women/circle_service.dart';
import '../home/circle_sos_detail_screen.dart';
import '../home/connections_screen.dart';
import 'quick_exit.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class CircleScreen extends StatefulWidget {
  const CircleScreen({super.key});

  @override
  State<CircleScreen> createState() => _CircleScreenState();
}

class _CircleScreenState extends State<CircleScreen> {
  final _service = CircleService();
  String? _code;
  String? _shortCode;
  bool _loading = true;
  CloseCircleOverview? _overview;
  List<Map<String, dynamic>> _activeSos = const [];

  Future<void> _invite() async {
    try {
      final invite = await _service.createInviteWithCode();
      if (mounted) {
        setState(() {
          _code = invite.qr;
          _shortCode = invite.code;
        });
      }
      await _refresh();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(localizedAuthError(e))),
        );
      }
    }
  }

  Future<void> _enterCode() async {
    final controller = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.tr('Join a Close Circle')),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: InputDecoration(
            hintText: 'e.g. K7PQ2MXA',
            labelText: context.tr('Invite code'),
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(context.tr('Cancel'))),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: Text(context.tr('Join')),
          ),
        ],
      ),
    );
    if (code == null || code.trim().isEmpty) return;
    try {
      await _service.join(code);
      Fluttertoast.showToast(msg: L10n.t('You joined their circle.'));
      await _refresh();
    } catch (e) {
      Fluttertoast.showToast(msg: e is FormatException ? L10n.t('That code is not valid.') : localizedAuthError(e));
    }
  }

  Future<void> _refresh() async {
    final uid = BackendLocator.instance.authRepository.currentUser?.id;
    if (uid == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final overview = await _service.getOverview();
      List<Map<String, dynamic>> sosFeed = const [];
      try {
        final rawFeed = await BackendLocator.instance.apiClient
            .get<List<dynamic>>('/sos/circle/feed', queryParameters: {'active_only': true});
        sosFeed = rawFeed.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _overview = overview;
        _activeSos = sosFeed;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addFromConnectionsSheet() async {
    try {
      final snap = await ConnectionService.instance.getConnections();
      if (!mounted) return;
      final candidates = snap.connections.where((c) => !c.inMyCloseCircle).toList();
      if (candidates.isEmpty) {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const ConnectionsScreen()),
        );
        await _refresh();
        return;
      }
      await showModalBottomSheet<void>(
        context: context,
        backgroundColor: AppColors.surfaceDark,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 12),
              Text(
                context.tr('Add from Connections'),
                style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: candidates.length,
                  itemBuilder: (_, idx) {
                    final u = candidates[idx];
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: AppColors.primary,
                        child: Text(u.displayName.isNotEmpty ? u.displayName[0].toUpperCase() : '?'),
                      ),
                      title: Text(u.displayName, style: const TextStyle(color: Colors.white)),
                      subtitle: Text(u.email ?? '', style: const TextStyle(color: Colors.white54)),
                      trailing: FilledButton(
                        onPressed: () async {
                          await _service.addMember(u.userId);
                          if (ctx.mounted) Navigator.pop(ctx);
                          Fluttertoast.showToast(msg: '${u.displayName} added to Close Circle');
                          await _refresh();
                        },
                        child: Text(context.tr('Add')),
                      ),
                    );
                  },
                ),
              ),
              TextButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const ConnectionsScreen()),
                  ).then((_) => _refresh());
                },
                icon: const Icon(Icons.person_search),
                label: Text(context.tr('Find New Users')),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      );
    } catch (e) {
      Fluttertoast.showToast(msg: 'Failed to load connections: $e');
    }
  }

  StreamSubscription<WsEvent>? _wsSub;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _refresh();
    _wsSub = BackendLocator.instance.wsClient.events.listen((event) {
      const live = {
        'sos_alert',
        'sos.created',
        'sos.resolved',
        'sos.acknowledged',
        'notification',
        'connection_accepted',
        'circle_added',
      };
      if (live.contains(event.eventType)) _refresh();
    });
    _pollTimer = Timer.periodic(const Duration(seconds: 8), (_) => _refresh());
  }

  @override
  void dispose() {
    _wsSub?.cancel();
    _pollTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final myMembers = _overview?.myMembers ?? const [];
    final joinedCircles = _overview?.joinedCircles ?? const [];

    return WomenScaffold(
      title: context.tr('Close Circle'),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (_activeSos.isNotEmpty) ...[
              Card(
                color: Colors.red.shade900.withValues(alpha: 0.9),
                margin: const EdgeInsets.only(bottom: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                clipBehavior: Clip.antiAlias,
                child: ExpansionTile(
                  initiallyExpanded: true,
                  iconColor: Colors.white,
                  collapsedIconColor: Colors.white,
                  leading: const Icon(Icons.sos, color: Colors.white, size: 28),
                  title: Text(
                    'Active SOS Alerts (${_activeSos.length})',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    context.tr('Tap to expand or collapse circle emergencies'),
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                  children: [
                    for (final sos in _activeSos)
                      Builder(
                        builder: (context) {
                          final myId = BackendLocator.instance.authRepository.currentUser?.id;
                          final acks = (sos['acknowledgements'] as List?) ?? const [];
                          final iAcked = myId != null &&
                              acks.any((a) => a is Map && a['user_id']?.toString() == myId);
                          return ListTile(
                            tileColor: Colors.black.withValues(alpha: 0.2),
                            leading: Icon(
                              iAcked ? Icons.check_circle : Icons.warning_amber_rounded,
                              color: iAcked ? Colors.greenAccent : Colors.amberAccent,
                            ),
                            title: Text(
                              '🚨 ${sos['sender_name'] ?? 'Circle Member'} needs help!',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text(
                              iAcked
                                  ? 'Responded · ${sos['description'] ?? 'Tap to view live location'}'
                                  : (sos['description']?.toString() ?? 'Tap to view live location and respond.'),
                              style: const TextStyle(color: Colors.white70, fontSize: 12),
                            ),
                            trailing: const Icon(Icons.arrow_forward_ios, color: Colors.white, size: 15),
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => CircleSosDetailScreen(
                                    sosId: sos['id'].toString(),
                                    initialData: sos,
                                  ),
                                ),
                              ).then((_) => _refresh());
                            },
                          );
                        },
                      ),
                  ],
                ),
              ),
            ],
            Text(
              context.tr('Whenever you push SOS, everyone in your Close Circle is notified immediately with your live location.'),
              style: const TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _addFromConnectionsSheet,
                    icon: const Icon(Icons.person_add),
                    label: Text(context.tr('Add Member')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const ConnectionsScreen()),
                      ).then((_) => _refresh());
                    },
                    icon: const Icon(Icons.people_outline),
                    label: Text(context.tr('Connections')),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              'My Close Circle (${myMembers.length})',
              style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            if (_loading)
              const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()))
            else if (myMembers.isEmpty)
              Card(
                color: AppColors.surfaceCard,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    context.tr('Your Close Circle is empty. Tap "Add Member" to add trusted people.'),
                    style: const TextStyle(color: Colors.white70),
                  ),
                ),
              )
            else
              for (final member in myMembers)
                Card(
                  color: AppColors.surfaceCard,
                  child: ListTile(
                    leading: Stack(
                      children: [
                        CircleAvatar(
                          backgroundColor: AppColors.primary,
                          child: Text(
                            member.displayName.isNotEmpty ? member.displayName[0].toUpperCase() : '?',
                            style: const TextStyle(color: Colors.white),
                          ),
                        ),
                        if (member.isOnline)
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: Colors.greenAccent,
                                shape: BoxShape.circle,
                                border: Border.all(color: AppColors.surfaceCard, width: 1.5),
                              ),
                            ),
                          ),
                      ],
                    ),
                    title: Text(member.displayName, style: const TextStyle(color: Colors.white)),
                    subtitle: Text(
                      member.phoneNumber ?? member.email ?? (member.isOnline ? 'Online' : 'Offline'),
                      style: const TextStyle(color: Colors.white54, fontSize: 12),
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.remove_circle_outline, color: Colors.redAccent),
                      onPressed: () async {
                        await _service.removeMember(member.userId);
                        Fluttertoast.showToast(msg: '${member.displayName} removed');
                        await _refresh();
                      },
                    ),
                  ),
                ),
            const SizedBox(height: 20),
            Text(
              'Circles You Are In (${joinedCircles.length})',
              style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              context.tr('You will receive instant SOS alerts if any of these people trigger SOS.'),
              style: const TextStyle(color: Colors.white54, fontSize: 12),
            ),
            const SizedBox(height: 8),
            if (joinedCircles.isEmpty)
              Card(
                color: AppColors.surfaceCard,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    context.tr('Nobody has added you to their Close Circle yet.'),
                    style: const TextStyle(color: Colors.white54),
                  ),
                ),
              )
            else
              for (final jc in joinedCircles)
                Card(
                  color: AppColors.surfaceCard,
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: Colors.teal,
                      child: Text(
                        jc.ownerName.isNotEmpty ? jc.ownerName[0].toUpperCase() : '?',
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                    title: Text(jc.ownerName, style: const TextStyle(color: Colors.white)),
                    subtitle: Text(
                      '${jc.name} · ${jc.isOnline ? 'Online' : 'Offline'}',
                      style: const TextStyle(color: Colors.white54, fontSize: 12),
                    ),
                    trailing: TextButton(
                      onPressed: () async {
                        await _service.leave(jc.circleId);
                        Fluttertoast.showToast(msg: 'Left ${jc.ownerName}\'s circle');
                        await _refresh();
                      },
                      child: Text(context.tr('Leave')),
                    ),
                  ),
                ),
            const Divider(height: 32, color: Colors.white12),
            Text(
              context.tr('QR Code Invite (In-Person)'),
              style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _invite,
                    child: Text(context.tr('Show invite code')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const _ScanScreen()),
                    ).then((_) => _refresh()),
                    child: Text(context.tr('Scan code')),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _enterCode,
              icon: const Icon(Icons.keyboard),
              label: Text(context.tr('Enter invite code')),
            ),
            if (_code != null)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: QrImageView(data: _code!, size: 200, backgroundColor: Colors.white),
                ),
              ),
            if (_shortCode != null && _shortCode!.isNotEmpty)
              Center(
                child: Column(
                  children: [
                    Text(context.tr('Or type this code on the other device (valid 10 minutes):'),
                        style: const TextStyle(color: Colors.white70), textAlign: TextAlign.center),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SelectableText(
                          _shortCode!,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 4,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.copy, color: Colors.white70),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: _shortCode!));
                            Fluttertoast.showToast(msg: L10n.t('Code copied'));
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ScanScreen extends StatefulWidget {
  const _ScanScreen();

  @override
  State<_ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<_ScanScreen> {
  bool _done = false;

  @override
  Widget build(BuildContext context) {
    return WomenScaffold(
      title: context.tr('Scan invite'),
      body: MobileScanner(
        onDetect: (capture) async {
          if (_done) return;
          final raw = capture.barcodes.isEmpty ? '' : (capture.barcodes.first.rawValue ?? '');
          if (!raw.startsWith('pashe-circle:')) return;
          _done = true;
          try {
            await CircleService().join(raw);
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(context.tr('You joined their circle.'))),
              );
              Navigator.pop(context);
            }
          } catch (error) {
            _done = false;
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(localizedAuthError(error))),
              );
            }
          }
        },
      ),
    );
  }
}
