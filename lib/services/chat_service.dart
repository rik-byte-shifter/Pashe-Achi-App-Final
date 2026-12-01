import 'dart:async';

import '../core/di/backend_locator.dart';
import '../core/models/geo_types.dart';
import '../core/feature_flags.dart';
import '../models/chat_contact.dart';
import '../models/chat_message.dart';
import '../models/chat_thread.dart';
import 'notification_service.dart';
import 'synthetic_data_service.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

/// In-memory Sample chat for FairDemo peers (no Firestore writes).
class _DemoChatStore {
  _DemoChatStore._();
  static final _DemoChatStore instance = _DemoChatStore._();

  final Map<String, List<ChatMessage>> _messages = {};
  final Map<String, StreamController<List<ChatMessage>>> _controllers = {};

  bool isDemoThread(String threadId) =>
      threadId.startsWith('syn_') || threadId.contains('demo_user_');

  void ensureSeeded(String threadId, String myUid, String peerId) {
    if (_messages.containsKey(threadId)) return;
    final now = DateTime.now();
    _messages[threadId] = [
      ChatMessage(
        id: 'syn_msg_1',
        senderId: peerId,
        text: 'Hi — this is a Sample demo chat for the project fair.',
        createdAt: Timestamp.fromDate(now.subtract(const Duration(minutes: 12))),
        isRead: true,
      ),
      ChatMessage(
        id: 'syn_msg_2',
        senderId: peerId,
        text: 'Are you on the safer route around the waterlogging?',
        createdAt: Timestamp.fromDate(now.subtract(const Duration(minutes: 8))),
        isRead: true,
      ),
      ChatMessage(
        id: 'syn_msg_3',
        senderId: myUid,
        text: 'Yes, checking the map now.',
        createdAt: Timestamp.fromDate(now.subtract(const Duration(minutes: 6))),
        isRead: true,
      ),
    ];
  }

  Stream<List<ChatMessage>> watch(String threadId, String myUid, String peerId) {
    ensureSeeded(threadId, myUid, peerId);
    final existing = _controllers[threadId];
    if (existing != null && !existing.isClosed) {
      // Replay current list to new listeners via a broadcast wrapper.
      return Stream.multi((listener) {
        final list = List<ChatMessage>.from(_messages[threadId] ?? const []);
        list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        listener.add(list);
        final sub = existing.stream.listen(
          listener.add,
          onError: listener.addError,
          onDone: listener.close,
        );
        listener.onCancel = sub.cancel;
      });
    }
    final controller = StreamController<List<ChatMessage>>.broadcast();
    _controllers[threadId] = controller;
    controller.onListen = () {
      final list = List<ChatMessage>.from(_messages[threadId] ?? const []);
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      controller.add(list);
    };
    return controller.stream;
  }

  Future<void> send({
    required String threadId,
    required String myUid,
    required String peerId,
    required String text,
  }) async {
    ensureSeeded(threadId, myUid, peerId);
    final list = _messages[threadId]!;
    list.add(
      ChatMessage(
        id: 'syn_local_${DateTime.now().millisecondsSinceEpoch}',
        senderId: myUid,
        text: text,
        createdAt: Timestamp.now(),
        isRead: true,
      ),
    );
    final sorted = List<ChatMessage>.from(list)..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    _controllers[threadId]?.add(sorted);
    // Auto Sample reply so the booth looks interactive.
    await Future<void>.delayed(const Duration(milliseconds: 700));
    list.add(
      ChatMessage(
        id: 'syn_reply_${DateTime.now().millisecondsSinceEpoch}',
        senderId: peerId,
        text: 'Sample reply: stay on lit roads and avoid knee-deep water.',
        createdAt: Timestamp.now(),
        isRead: true,
      ),
    );
    final sorted2 = List<ChatMessage>.from(list)..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    _controllers[threadId]?.add(sorted2);
  }
}

class ChatService {
  String? get currentUserId => BackendLocator.instance.authRepository.currentUser?.id;

  static bool isDemoThread(String threadId) => _DemoChatStore.instance.isDemoThread(threadId);

  List<ChatThread> _withSampleThreads(String uid, List<ChatThread> threads) {
    if (SyntheticDataService.allowSamples &&
        !threads.any((t) => t.id.startsWith('syn_'))) {
      return [SyntheticDataService.instance.getSyntheticChatThread(uid), ...threads];
    }
    return threads;
  }

  static final Map<String, void Function()> _activeThreadRefreshers = {};

  ChatThread _threadFromJson(Map<String, dynamic> json, String myUid) {
    final id = (json['id'] ?? '').toString();
    final rawMembers = (json['participants'] as List?) ?? (json['member_ids'] as List?);
    final participants = rawMembers?.map((e) => e.toString()).toList() ??
        <String>[
          myUid,
          if (json['peer_id'] != null) json['peer_id'].toString(),
        ];
    final names = <String, String>{};
    if (json['participant_names'] is Map) {
      (json['participant_names'] as Map).forEach((k, v) {
        names[k.toString()] = v?.toString() ?? '';
      });
    } else if (json['peer_name'] != null && json['peer_id'] != null) {
      names[myUid] = 'You';
      names[json['peer_id'].toString()] = json['peer_name'].toString();
    }
    final photos = <String, String>{};
    if (json['participant_photos'] is Map) {
      (json['participant_photos'] as Map).forEach((k, v) {
        photos[k.toString()] = v?.toString() ?? '';
      });
    }
    final unread = <String, int>{};
    if (json['unread_counts'] is Map) {
      (json['unread_counts'] as Map).forEach((k, v) {
        unread[k.toString()] = (v as num?)?.toInt() ?? 0;
      });
    }
    final lastAtRaw = json['last_message_at'] ?? json['updated_at'] ?? json['created_at'];
    final lastAt = lastAtRaw != null
        ? Timestamp.fromDate(DateTime.tryParse(lastAtRaw.toString()) ?? DateTime.now())
        : Timestamp.now();
    return ChatThread(
      id: id,
      participants: participants,
      participantNames: names,
      participantPhotos: photos,
      lastMessage: (json['last_message'] as String?) ?? '',
      lastMessageSenderId: (json['last_message_sender_id'] as String?) ?? '',
      lastMessageAt: lastAt,
      unreadCounts: unread,
    );
  }

  ChatMessage _messageFromJson(Map<String, dynamic> json) {
    final createdRaw = json['created_at'] ?? json['createdAt'];
    final createdAt = createdRaw != null
        ? Timestamp.fromDate(DateTime.tryParse(createdRaw.toString()) ?? DateTime.now())
        : Timestamp.now();
    final msgType = (json['type'] ?? json['message_type'] ?? 'text').toString();
    final rawText = (json['text'] ?? json['ciphertext'] ?? '').toString();
    final rawImg = (json['image_url'] ?? json['imageUrl']) as String?;
    return ChatMessage(
      id: (json['id'] ?? '').toString(),
      senderId: (json['sender_id'] ?? json['senderId'] ?? '').toString(),
      text: msgType == 'image' ? '' : rawText,
      type: msgType,
      imageUrl: msgType == 'image' ? (rawImg ?? rawText) : rawImg,
      createdAt: createdAt,
      isRead: (json['is_read'] as bool?) ?? (json['isRead'] as bool?) ?? false,
    );
  }

  Stream<List<ChatThread>> getMyThreads() {
    final uid = currentUserId;
    if (uid == null) return Stream.value(const <ChatThread>[]);
    late final StreamController<List<ChatThread>> controller;
    StreamSubscription? wsSub;
    Timer? pollTimer;

    Future<void> refresh() async {
      try {
        final raw = await BackendLocator.instance.chatRepository.listConversations();
        final threads = raw.map((e) => _threadFromJson(e, uid)).toList();
        if (!controller.isClosed) controller.add(_withSampleThreads(uid, threads));
      } catch (_) {
        if (!controller.isClosed) controller.add(_withSampleThreads(uid, const []));
      }
    }

    controller = StreamController<List<ChatThread>>.broadcast(
      onListen: () {
        if (SyntheticDataService.allowSamples) {
          controller.add(_withSampleThreads(uid, const []));
        }
        refresh();
        wsSub = BackendLocator.instance.wsClient.events.listen((event) {
          if (event.eventType == 'chat.message.created' ||
              event.eventType == 'connection_accepted' ||
              event.eventType == 'circle_added') {
            refresh();
          }
        });
        pollTimer = Timer.periodic(const Duration(seconds: 10), (_) => refresh());
      },
      onCancel: () async {
        await wsSub?.cancel();
        pollTimer?.cancel();
      },
    );
    return controller.stream;
  }

  Stream<List<ChatMessage>> getThreadMessages(String threadId, {String? peerId}) {
    final uid = currentUserId ?? '';
    if (_DemoChatStore.instance.isDemoThread(threadId)) {
      return _DemoChatStore.instance.watch(
        threadId,
        uid,
        peerId ?? 'demo_user_02',
      );
    }
    late final StreamController<List<ChatMessage>> controller;
    StreamSubscription? wsSub;
    Timer? pollTimer;
    Future<void> refresh() async {
      try {
        final raw = await BackendLocator.instance.chatRepository.fetchMessages(threadId, limit: 200);
        final list = raw.map(_messageFromJson).toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        if (!controller.isClosed) controller.add(list);
      } catch (_) {
        if (!controller.isClosed) controller.add(const <ChatMessage>[]);
      }
    }

    controller = StreamController<List<ChatMessage>>.broadcast(
      onListen: () {
        _activeThreadRefreshers[threadId] = refresh;
        BackendLocator.instance.wsClient.subscribe('chat:$threadId');
        refresh();
        wsSub = BackendLocator.instance.wsClient.events.listen((event) {
          final convId = event.resourceId.isNotEmpty
              ? event.resourceId
              : (event.data['conversation_id']?.toString() ?? event.data['thread_id']?.toString());
          if (convId == threadId || event.eventType == 'chat.message.created') {
            refresh();
          }
        });
        pollTimer = Timer.periodic(const Duration(seconds: 4), (_) => refresh());
      },
      onCancel: () async {
        if (_activeThreadRefreshers[threadId] == refresh) {
          _activeThreadRefreshers.remove(threadId);
        }
        BackendLocator.instance.wsClient.unsubscribe('chat:$threadId');
        await wsSub?.cancel();
        pollTimer?.cancel();
      },
    );
    return controller.stream;
  }

  Stream<List<ChatContact>> getChatContacts() async* {
    final uid = currentUserId;
    if (uid == null) {
      yield const <ChatContact>[];
      return;
    }
    final contacts = <ChatContact>[];
    try {
      final res = await BackendLocator.instance.apiClient.get<dynamic>('/users/contacts');
      if (res is List) {
        for (final item in res.whereType<Map>()) {
          final data = Map<String, dynamic>.from(item);
          final id = (data['id'] ?? data['uid'] ?? '').toString();
          if (id.isEmpty || id == uid) continue;
          contacts.add(
            ChatContact(
              uid: id,
              name: ((data['display_name'] ?? data['name']) as String? ?? 'User').trim(),
              email: ((data['email'] as String?) ?? '').trim(),
              photoUrl: (data['photo_url'] ?? data['photoUrl']) as String?,
            ),
          );
        }
      }
    } catch (_) {}
    if (SyntheticDataService.allowSamples) {
      final sample = SyntheticDataService.instance.getSyntheticChatContact();
      if (!contacts.any((c) => c.uid == sample.uid)) {
        contacts.insert(0, sample);
      }
    }
    yield contacts;
  }

  Future<ChatThread> getOrCreateDirectThread(ChatContact peer) async {
    final uid = currentUserId;
    if (uid == null) throw Exception('User not authenticated');
    if (peer.uid.startsWith('demo_user_')) {
      return SyntheticDataService.instance.getSyntheticChatThread(uid);
    }
    final resp = await BackendLocator.instance.apiClient.post<Map<String, dynamic>>(
      '/chats',
      data: {'peer_user_id': peer.uid},
    );
    return _threadFromJson(resp, uid);
  }

  Future<void> sendTextMessage({
    required String threadId,
    required String peerId,
    required String text,
  }) async {
    final uid = currentUserId;
    if (uid == null) throw Exception('User not authenticated');
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    if (_DemoChatStore.instance.isDemoThread(threadId) || peerId.startsWith('demo_user_')) {
      final demoId = _DemoChatStore.instance.isDemoThread(threadId)
          ? threadId
          : 'syn_thread_$uid';
      await _DemoChatStore.instance.send(
        threadId: demoId,
        myUid: uid,
        peerId: peerId,
        text: trimmed,
      );
      return;
    }

    await BackendLocator.instance.chatRepository.sendMessage(threadId, text: trimmed);
    _activeThreadRefreshers[threadId]?.call();

    if (!FeatureFlags.instance.serverPushFanout) {
      await NotificationService.sendNotificationToUser(
        targetUserId: peerId,
        title: L10n.t('New message'),
        body: trimmed,
        data: <String, dynamic>{
          'type': 'chat_message',
          'threadId': threadId,
          'senderId': uid,
        },
      );
    }
  }

  Future<void> sendImageMessage({
    required String threadId,
    required String peerId,
    required String imageUrl,
  }) async {
    final uid = currentUserId;
    if (uid == null) throw Exception('User not authenticated');
    await BackendLocator.instance.apiClient.post<Map<String, dynamic>>(
      '/chats/$threadId/messages',
      data: {
        'message_type': 'image',
        'ciphertext': imageUrl,
      },
    );
    _activeThreadRefreshers[threadId]?.call();
  }

  Future<void> markThreadAsRead(String threadId) async {
    final uid = currentUserId;
    if (uid == null || _DemoChatStore.instance.isDemoThread(threadId)) return;
    try {
      await BackendLocator.instance.apiClient.post<void>(
        '/chats/$threadId/read',
      );
    } catch (_) {}
  }

  Future<void> blockPeer(String peerId) async {
    final uid = currentUserId;
    if (uid == null || peerId.isEmpty) return;
    await BackendLocator.instance.chatRepository.blockUser(peerId);
  }
}
