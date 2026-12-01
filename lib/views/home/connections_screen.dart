import 'dart:async';

import 'package:flutter/material.dart';
import 'package:fluttertoast/fluttertoast.dart';

import '../../core/app_colors.dart';
import '../../models/chat_contact.dart';
import '../../services/chat_service.dart';
import '../../services/connection_service.dart';
import '../../services/women/circle_service.dart';
import '../chat/chat_thread_screen.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class ConnectionsScreen extends StatefulWidget {
  const ConnectionsScreen({super.key});

  @override
  State<ConnectionsScreen> createState() => _ConnectionsScreenState();
}

class _ConnectionsScreenState extends State<ConnectionsScreen> {
  final _connService = ConnectionService.instance;
  final _circleService = CircleService();
  final _searchController = TextEditingController();
  Timer? _debounce;

  bool _loading = true;
  bool _searching = false;
  ConnectionsSnapshot _snapshot = const ConnectionsSnapshot(
    connections: [],
    incoming: [],
    outgoing: [],
  );
  List<SearchUserResult> _searchResults = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final snap = await _connService.getConnections();
      if (!mounted) return;
      setState(() {
        _snapshot = snap;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    final q = value.trim();
    if (q.isEmpty) {
      setState(() {
        _searchResults = const [];
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final results = await _connService.searchUsers(q);
        if (!mounted) return;
        setState(() {
          _searchResults = results;
          _searching = false;
        });
      } catch (_) {
        if (!mounted) return;
        setState(() => _searching = false);
      }
    });
  }

  Future<void> _sendRequest(String userId) async {
    try {
      final status = await _connService.sendRequest(targetUserId: userId);
      Fluttertoast.showToast(
        msg: status == 'accepted' ? 'Connected!' : 'Connection request sent',
      );
      await _load();
      if (_searchController.text.trim().isNotEmpty) {
        _onSearchChanged(_searchController.text);
      }
    } catch (e) {
      Fluttertoast.showToast(msg: 'Failed: $e');
    }
  }

  Future<void> _addByIdentifierDialog() async {
    final ctrl = TextEditingController();
    final identifier = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceCard,
        title: Text(context.tr('Add User by Email or Phone'),
            style: const TextStyle(color: Colors.white)),
        content: TextField(
          controller: ctrl,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            hintText: 'email@example.com or +8801...',
            hintStyle: const TextStyle(color: Colors.white38),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(context.tr('Cancel'))),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: Text(context.tr('Send Request')),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (identifier == null || identifier.isEmpty) return;
    try {
      final status = await _connService.sendRequest(identifier: identifier);
      Fluttertoast.showToast(
        msg: status == 'accepted' ? 'Connected!' : 'Connection request sent',
      );
      await _load();
    } catch (e) {
      Fluttertoast.showToast(msg: 'User not found or request failed');
    }
  }

  Future<void> _toggleCloseCircle(ConnectedUser user) async {
    try {
      if (user.inMyCloseCircle) {
        await _circleService.removeMember(user.userId);
        Fluttertoast.showToast(msg: '${user.displayName} removed from Close Circle');
      } else {
        await _circleService.addMember(user.userId);
        Fluttertoast.showToast(msg: '${user.displayName} added to Close Circle');
      }
      await _load();
    } catch (e) {
      Fluttertoast.showToast(msg: 'Failed: $e');
    }
  }

  Future<void> _openChat(ConnectedUser user) async {
    try {
      final thread = await ChatService().getOrCreateDirectThread(
        ChatContact(
          uid: user.userId,
          name: user.displayName,
          email: user.email ?? '',
          photoUrl: user.photoUrl,
        ),
      );
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatThreadScreen(
            threadId: thread.id,
            peerId: user.userId,
            peerName: user.displayName,
            peerPhotoUrl: user.photoUrl,
          ),
        ),
      );
    } catch (e) {
      Fluttertoast.showToast(msg: 'Could not open chat');
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasSearch = _searchController.text.trim().isNotEmpty;
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(
        backgroundColor: AppColors.backgroundDark,
        title: Text(context.tr('Connections & Close Circle')),
        actions: [
          IconButton(
            tooltip: context.tr('Add by email or phone'),
            icon: const Icon(Icons.person_add_alt_1),
            onPressed: _addByIdentifierDialog,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              controller: _searchController,
              style: const TextStyle(color: Colors.white),
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                hintText: context.tr('Search users by name, email, or phone...'),
                hintStyle: const TextStyle(color: Colors.white38),
                prefixIcon: const Icon(Icons.search, color: Colors.white54),
                suffixIcon: hasSearch
                    ? IconButton(
                        icon: const Icon(Icons.clear, color: Colors.white54),
                        onPressed: () {
                          _searchController.clear();
                          _onSearchChanged('');
                        },
                      )
                    : null,
                filled: true,
                fillColor: AppColors.surfaceCard,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (hasSearch) ...[
              Text(
                context.tr('Search Results'),
                style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              if (_searching)
                const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()))
              else if (_searchResults.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(context.tr('No matching users found.'), style: const TextStyle(color: Colors.white54)),
                )
              else
                for (final u in _searchResults)
                  Card(
                    color: AppColors.surfaceCard,
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: AppColors.primary,
                        child: Text(
                          u.displayName.isNotEmpty ? u.displayName[0].toUpperCase() : '?',
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                      title: Text(u.displayName, style: const TextStyle(color: Colors.white)),
                      subtitle: Text(
                        u.email ?? '',
                        style: const TextStyle(color: Colors.white54, fontSize: 12),
                      ),
                      trailing: _buildSearchTrailing(u),
                    ),
                  ),
              const Divider(height: 28, color: Colors.white12),
            ],
            if (_loading)
              const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
            else ...[
              if (_snapshot.incoming.isNotEmpty) ...[
                Text(
                  'Incoming Requests (${_snapshot.incoming.length})',
                  style: const TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                for (final req in _snapshot.incoming)
                  Card(
                    color: AppColors.surfaceCard,
                    child: ListTile(
                      leading: const CircleAvatar(child: Icon(Icons.person_add)),
                      title: Text(req.displayName, style: const TextStyle(color: Colors.white)),
                      subtitle: Text(req.email ?? '', style: const TextStyle(color: Colors.white54, fontSize: 12)),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.check_circle, color: Colors.greenAccent),
                            onPressed: () async {
                              await _connService.acceptRequest(req.connectionId);
                              Fluttertoast.showToast(msg: 'Connected with ${req.displayName}');
                              await _load();
                            },
                          ),
                          IconButton(
                            icon: const Icon(Icons.cancel, color: Colors.redAccent),
                            onPressed: () async {
                              await _connService.declineRequest(req.connectionId);
                              await _load();
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
              ],
              Text(
                'Connected People (${_snapshot.connections.length})',
                style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                context.tr('Toggle "Close Circle" on anyone you want notified when you push SOS.'),
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
              const SizedBox(height: 10),
              if (_snapshot.connections.isEmpty)
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceCard,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    context.tr('No connections yet. Search by name, email, or phone above to add people.'),
                    style: const TextStyle(color: Colors.white70),
                  ),
                )
              else
                for (final c in _snapshot.connections)
                  Card(
                    color: AppColors.surfaceCard,
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Stack(
                                children: [
                                  CircleAvatar(
                                    backgroundColor: AppColors.primary,
                                    child: Text(
                                      c.displayName.isNotEmpty ? c.displayName[0].toUpperCase() : '?',
                                      style: const TextStyle(color: Colors.white),
                                    ),
                                  ),
                                  if (c.isOnline)
                                    Positioned(
                                      right: 0,
                                      bottom: 0,
                                      child: Container(
                                        width: 11,
                                        height: 11,
                                        decoration: BoxDecoration(
                                          color: Colors.greenAccent,
                                          shape: BoxShape.circle,
                                          border: Border.all(color: AppColors.surfaceCard, width: 2),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      c.displayName,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 15,
                                      ),
                                    ),
                                    if (c.email != null && c.email!.isNotEmpty)
                                      Text(
                                        c.email!,
                                        style: const TextStyle(color: Colors.white54, fontSize: 12),
                                      ),
                                    if (c.iAmInTheirCloseCircle)
                                      const Text(
                                        'Added you to their Close Circle',
                                        style: TextStyle(color: Colors.lightBlueAccent, fontSize: 11),
                                      ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: context.tr('Chat'),
                                icon: const Icon(Icons.chat_bubble_outline, color: Colors.white70),
                                onPressed: () => _openChat(c),
                              ),
                              PopupMenuButton<String>(
                                icon: const Icon(Icons.more_vert, color: Colors.white54),
                                onSelected: (val) async {
                                  if (val == 'remove') {
                                    await _connService.removeConnection(c.userId);
                                    Fluttertoast.showToast(msg: 'Connection removed');
                                    await _load();
                                  }
                                },
                                itemBuilder: (_) => [
                                  PopupMenuItem(
                                    value: 'remove',
                                    child: Text(context.tr('Remove connection')),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const Divider(height: 16, color: Colors.white10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    Icons.shield,
                                    size: 16,
                                    color: c.inMyCloseCircle ? Colors.redAccent : Colors.white38,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    c.inMyCloseCircle ? 'In my Close Circle' : 'Add to Close Circle',
                                    style: TextStyle(
                                      color: c.inMyCloseCircle ? Colors.redAccent : Colors.white70,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                              Switch(
                                value: c.inMyCloseCircle,
                                activeColor: Colors.redAccent,
                                onChanged: (_) => _toggleCloseCircle(c),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              if (_snapshot.outgoing.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  'Sent Requests (${_snapshot.outgoing.length})',
                  style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                for (final req in _snapshot.outgoing)
                  Card(
                    color: AppColors.surfaceCard,
                    child: ListTile(
                      title: Text(req.displayName, style: const TextStyle(color: Colors.white)),
                      subtitle: const Text('Pending acceptance', style: TextStyle(color: Colors.white54, fontSize: 12)),
                      trailing: TextButton(
                        onPressed: () async {
                          await _connService.declineRequest(req.connectionId);
                          await _load();
                        },
                        child: Text(context.tr('Cancel')),
                      ),
                    ),
                  ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSearchTrailing(SearchUserResult u) {
    if (u.connectionStatus == 'accepted') {
      return Chip(
        label: Text(u.inCloseCircle ? 'Close Circle' : 'Connected', style: const TextStyle(fontSize: 11)),
        backgroundColor: u.inCloseCircle ? Colors.red.withValues(alpha: 0.25) : Colors.green.withValues(alpha: 0.25),
      );
    }
    if (u.connectionStatus == 'pending') {
      return const Chip(label: Text('Pending', style: TextStyle(fontSize: 11)));
    }
    return FilledButton(
      onPressed: () => _sendRequest(u.id),
      child: Text(context.tr('Add')),
    );
  }
}
