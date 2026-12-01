import 'package:flutter/material.dart';
import '../../core/app_colors.dart';
import '../../models/chat_contact.dart';
import '../../models/chat_thread.dart';
import '../../services/chat_service.dart';
import '../home/connections_screen.dart';
import 'chat_thread_screen.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class ChatListScreen extends StatefulWidget {
  const ChatListScreen({super.key});

  @override
  State<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends State<ChatListScreen> {
  final ChatService _chatService = ChatService();
  final TextEditingController _searchController = TextEditingController();

  String _searchQuery = '';
  late Stream<List<ChatContact>> _contactsStream;
  late Stream<List<ChatThread>> _threadsStream;

  @override
  void initState() {
    super.initState();
    _contactsStream = _chatService.getChatContacts();
    _threadsStream = _chatService.getMyThreads();
  }

  void _reloadStreams() {
    if (!mounted) return;
    setState(() {
      _contactsStream = _chatService.getChatContacts();
      _threadsStream = _chatService.getMyThreads();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF1B1B1F), Color(0xFF111114)],
          ),
        ),
        child: SafeArea(
          child: StreamBuilder<List<ChatContact>>(
            stream: _contactsStream,
            builder: (context, contactsSnapshot) {
              final contacts = contactsSnapshot.data ?? const <ChatContact>[];
              return StreamBuilder<List<ChatThread>>(
                stream: _threadsStream,
                builder: (context, threadsSnapshot) {
                  final threads = threadsSnapshot.data ?? const <ChatThread>[];
                  return Column(
                    children: [
                      _buildTopBar(contacts),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                        child: _buildSearchField(),
                      ),
                      _buildActiveSection(contacts),
                      const SizedBox(height: 6),
                      Expanded(child: _buildRecentsList(threads)),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar(List<ChatContact> contacts) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 12, 2),
      child: Row(
        children: [
          Text(context.tr('Messages'),
            style: TextStyle(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.w700,
            ),
          ),
          const Spacer(),
          IconButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ConnectionsScreen()),
              ).then((_) => _reloadStreams());
            },
            icon: const Icon(Icons.person_add_alt_1, color: Colors.white70),
            tooltip: context.tr('Connections & Find People'),
          ),
          IconButton(
            onPressed: contacts.isEmpty ? null : () => _showAllPeopleSheet(contacts),
            icon: const Icon(Icons.grid_view_rounded, color: Colors.white70),
            tooltip: context.tr('Connect with people'),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchField() {
    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: AppColors.surfaceCard,
        borderRadius: BorderRadius.circular(24),
      ),
      child: TextField(
        controller: _searchController,
        style: const TextStyle(color: Colors.white),
        onChanged: (value) {
          setState(() {
            _searchQuery = value.trim().toLowerCase();
          });
        },
        decoration: InputDecoration(
          hintText: context.tr('Search...'),
          hintStyle: TextStyle(color: Colors.white38),
          prefixIcon: Icon(Icons.search_rounded, color: Colors.white54),
          border: InputBorder.none,
          contentPadding: EdgeInsets.only(top: 12),
        ),
      ),
    );
  }

  Widget _buildActiveSection(List<ChatContact> contacts) {
    final filtered = contacts
        .where((c) => ('${c.name} ${c.email}').toLowerCase().contains(_searchQuery))
        .take(10)
        .toList();

    if (filtered.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: AppColors.success,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(context.tr('Currently Active'),
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 98,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: filtered.length,
            itemBuilder: (context, index) {
              final contact = filtered[index];
              return GestureDetector(
                onTap: () => _openChatWithContact(contact),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Column(
                    children: [
                      Stack(
                        children: [
                          CircleAvatar(
                            radius: 28,
                            backgroundColor: AppColors.success,
                            child: CircleAvatar(
                              radius: 26,
                              backgroundImage:
                                  (contact.photoUrl != null && contact.photoUrl!.isNotEmpty)
                                      ? NetworkImage(contact.photoUrl!)
                                      : null,
                              child:
                                  (contact.photoUrl == null || contact.photoUrl!.isEmpty)
                                      ? const Icon(Icons.person, color: Colors.white)
                                      : null,
                            ),
                          ),
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                color: AppColors.success,
                                shape: BoxShape.circle,
                                border: Border.all(color: const Color(0xFF111114), width: 2),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      SizedBox(
                        width: 58,
                        child: Text(
                          contact.name,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white70, fontSize: 11),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildRecentsList(List<ChatThread> threads) {
    final me = _chatService.currentUserId;
    if (me == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final filtered = threads.where((thread) {
      final peerId = thread.participants.firstWhere((id) => id != me, orElse: () => '');
      final peerName = thread.participantNames[peerId] ?? 'User';
      final searchable = '$peerName ${thread.lastMessage}'.toLowerCase();
      return searchable.contains(_searchQuery);
    }).toList();

    if (filtered.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(context.tr('No conversations yet.'),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white54,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 6),
            Text(context.tr('Tap an active user to start chatting.'),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white38,
                fontSize: 14,
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.9),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(context.tr('Recents'),
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            itemCount: filtered.length,
            itemBuilder: (context, index) {
              final thread = filtered[index];
              final peerId = thread.participants.firstWhere((id) => id != me, orElse: () => '');
              final peerName = thread.participantNames[peerId] ?? 'User';
              final peerPhoto = thread.participantPhotos[peerId];
              final unread = thread.unreadCounts[me] ?? 0;

              return GestureDetector(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ChatThreadScreen(
                        threadId: thread.id,
                        peerId: peerId,
                        peerName: peerName,
                        peerPhotoUrl: peerPhoto,
                      ),
                    ),
                  ).then((_) => _reloadStreams());
                },
                child: Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceCard,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white10),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 24,
                        backgroundColor: AppColors.primary,
                        backgroundImage:
                            (peerPhoto != null && peerPhoto.isNotEmpty) ? NetworkImage(peerPhoto) : null,
                        child: (peerPhoto == null || peerPhoto.isEmpty)
                            ? const Icon(Icons.person, color: Colors.white)
                            : null,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              peerName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              thread.lastMessage.isNotEmpty ? thread.lastMessage : 'No messages yet',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white70, fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            _formatRelativeTime(thread.lastMessageAt.toDate()),
                            style: const TextStyle(
                              color: AppColors.accentLight,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 6),
                          if (unread > 0)
                            Container(
                              width: 20,
                              height: 20,
                              decoration: const BoxDecoration(
                                color: AppColors.accent,
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                unread > 9 ? '9+' : unread.toString(),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _openChatWithContact(ChatContact contact) async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final me = _chatService.currentUserId;
    if (contact.uid.startsWith('demo_user_') && me != null) {
      navigator.push(
        MaterialPageRoute(
          builder: (_) => ChatThreadScreen(
            threadId: 'syn_thread_$me',
            peerId: contact.uid,
            peerName: contact.name,
            peerPhotoUrl: contact.photoUrl,
          ),
        ),
      );
      return;
    }
    try {
      final thread = await _chatService.getOrCreateDirectThread(contact);
      if (!mounted) return;
      navigator.push(
        MaterialPageRoute(
          builder: (_) => ChatThreadScreen(
            threadId: thread.id,
            peerId: contact.uid,
            peerName: contact.name,
            peerPhotoUrl: contact.photoUrl,
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text(context.tr('Unable to open chat right now.'))),
      );
    }
  }

  void _showAllPeopleSheet(List<ChatContact> contacts) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surfaceDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        final filtered = contacts
            .where((c) => ('${c.name} ${c.email}').toLowerCase().contains(_searchQuery))
            .toList();
        return SafeArea(
          child: Column(
            children: [
              const SizedBox(height: 12),
              Text(context.tr('People'),
                style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView.builder(
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final contact = filtered[index];
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundImage:
                            (contact.photoUrl != null && contact.photoUrl!.isNotEmpty)
                                ? NetworkImage(contact.photoUrl!)
                                : null,
                        child: (contact.photoUrl == null || contact.photoUrl!.isEmpty)
                            ? const Icon(Icons.person)
                            : null,
                      ),
                      title: Text(contact.name, style: const TextStyle(color: Colors.white)),
                      subtitle: Text(
                        contact.email,
                        style: const TextStyle(color: Colors.white70),
                      ),
                      trailing: const Icon(Icons.chat_bubble_outline, color: Colors.white70),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        _openChatWithContact(contact);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  String _formatRelativeTime(DateTime time) {
    final now = DateTime.now();
    final diff = now.difference(time);
    final sameDay = time.year == now.year && time.month == now.month && time.day == now.day;
    if (sameDay && diff.inMinutes < 1) return 'Now';
    if (sameDay && diff.inMinutes < 60) return '${diff.inMinutes} min';
    if (sameDay) return 'Today';
    if (diff.inDays == 1) return 'Yesterday';
    if (diff.inDays < 7) return '${diff.inDays} d';
    return '${time.day}/${time.month}';
  }
}
