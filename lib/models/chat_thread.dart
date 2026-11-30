import '../core/models/geo_types.dart';

class ChatThread {
  final String id;
  final List<String> participants;
  final String lastMessage;
  final String lastMessageSenderId;
  final Timestamp lastMessageAt;
  final Map<String, int> unreadCounts;
  final Map<String, String> participantNames;
  final Map<String, String> participantPhotos;

  const ChatThread({
    required this.id,
    required this.participants,
    required this.lastMessage,
    required this.lastMessageSenderId,
    required this.lastMessageAt,
    required this.unreadCounts,
    required this.participantNames,
    required this.participantPhotos,
  });

  factory ChatThread.fromMap(String id, Map<String, dynamic> data) {
    final unreadRaw = data['unreadCounts'] as Map<String, dynamic>? ?? <String, dynamic>{};
    final namesRaw = data['participantNames'] as Map<String, dynamic>? ?? <String, dynamic>{};
    final photosRaw = data['participantPhotos'] as Map<String, dynamic>? ?? <String, dynamic>{};
    final rawAt = data['lastMessageAt'] ?? data['created_at'];
    final ts = rawAt is Timestamp
        ? rawAt
        : rawAt is String
            ? Timestamp.fromDate(DateTime.tryParse(rawAt) ?? DateTime.now())
            : Timestamp.now();

    return ChatThread(
      id: id,
      participants: List<String>.from(data['participants'] ?? data['member_ids'] ?? const <String>[]),
      lastMessage: (data['lastMessage'] as String?) ?? '',
      lastMessageSenderId: (data['lastMessageSenderId'] as String?) ?? '',
      lastMessageAt: ts,
      unreadCounts: unreadRaw.map((k, v) => MapEntry(k, (v as num?)?.toInt() ?? 0)),
      participantNames: namesRaw.map((k, v) => MapEntry(k, (v as String?) ?? '')),
      participantPhotos: photosRaw.map((k, v) => MapEntry(k, (v as String?) ?? '')),
    );
  }
}
