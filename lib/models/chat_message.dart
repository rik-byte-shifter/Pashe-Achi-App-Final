import '../core/models/geo_types.dart';

class ChatMessage {
  final String id;
  final String senderId;
  final String text;
  final Timestamp createdAt;
  final bool isRead;
  final String type;
  final String? imageUrl;

  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.text,
    required this.createdAt,
    required this.isRead,
    this.type = 'text',
    this.imageUrl,
  });

  bool get isImage => type == 'image' && (imageUrl != null && imageUrl!.isNotEmpty);

  factory ChatMessage.fromMap(String id, Map<String, dynamic> data) {
    final rawCreated = data['createdAt'] ?? data['created_at'];
    final ts = rawCreated is Timestamp
        ? rawCreated
        : rawCreated is String
            ? Timestamp.fromDate(DateTime.tryParse(rawCreated) ?? DateTime.now())
            : Timestamp.now();
    return ChatMessage(
      id: id,
      senderId: (data['senderId'] ?? data['sender_id'] ?? '') as String,
      text: (data['text'] ?? data['ciphertext'] ?? '') as String,
      createdAt: ts,
      isRead: (data['isRead'] as bool?) ?? false,
      type: (data['type'] ?? data['message_type'] ?? 'text') as String,
      imageUrl: data['imageUrl'] as String?,
    );
  }
}
