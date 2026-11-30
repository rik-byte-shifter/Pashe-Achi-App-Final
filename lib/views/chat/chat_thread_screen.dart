import 'dart:io';

import '../../core/di/backend_locator.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_colors.dart';
import '../../core/feature_flags.dart';
import '../../core/logger.dart';
import '../../models/chat_message.dart';
import '../../services/ai/ai_consent.dart';
import '../../services/chat_service.dart';
import '../../services/cloudinary_storage_service.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class ChatThreadScreen extends StatefulWidget {
  final String threadId;
  final String peerId;
  final String peerName;
  final String? peerPhotoUrl;
  final bool fromAlert;

  const ChatThreadScreen({
    super.key,
    required this.threadId,
    required this.peerId,
    required this.peerName,
    this.peerPhotoUrl,
    this.fromAlert = false,
  });

  @override
  State<ChatThreadScreen> createState() => _ChatThreadScreenState();
}

class _ChatThreadScreenState extends State<ChatThreadScreen> {
  final ChatService _chatService = ChatService();
  final TextEditingController _messageController = TextEditingController();
  bool _isSending = false;
  bool _isMarkingRead = false;
  String? _peerPhone;

  @override
  void initState() {
    super.initState();
    _chatService.markThreadAsRead(widget.threadId);
    _loadPeerPhone();
  }

  Future<void> _loadPeerPhone() async {
    try {
      final data = await BackendLocator.instance.apiClient
          .get<Map<String, dynamic>>('/users/${widget.peerId}');
      final phone = ((data['phone_number'] ?? data['phoneNumber']) as String?)?.trim();
      if (!mounted) return;
      setState(() => _peerPhone = (phone == null || phone.isEmpty) ? null : phone);
    } catch (error, stack) {
      appLog('Could not load peer phone', error, stack);
    }
  }

  Future<void> _callPeer() async {
    final phone = _peerPhone;
    if (phone == null) return;
    final uri = Uri(scheme: 'tel', path: phone);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  Future<void> _attachImage() async {
    if (_isSending) return;
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (picked == null) return;
    setState(() => _isSending = true);
    try {
      final url = await CloudinaryStorageService.uploadChatImage(File(picked.path));
      if (!mounted) return;
      if (url == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr('Could not upload the photo'))),
        );
        return;
      }
      await _chatService.sendImageMessage(
        threadId: widget.threadId,
        peerId: widget.peerId,
        imageUrl: url,
      );
    } catch (error, stack) {
      appLog('Chat image send failed', error, stack);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr('Could not send the photo'))),
        );
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _sendMessage() async {
    if (_isSending) return;
    final text = _messageController.text.trim();
    if (text.isEmpty) return;

    setState(() => _isSending = true);
    _messageController.clear();
    try {
      await _chatService.sendTextMessage(
        threadId: widget.threadId,
        peerId: widget.peerId,
        text: text,
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr('Could not send message. Try again.'))),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSending = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final myUid = _chatService.currentUserId ?? '';

    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(
        backgroundColor: AppColors.surfaceDark,
        elevation: 0,
        titleSpacing: 0,
        title: Row(
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: AppColors.surfaceCardAlt,
              backgroundImage:
                  (widget.peerPhotoUrl != null && widget.peerPhotoUrl!.isNotEmpty)
                      ? NetworkImage(widget.peerPhotoUrl!)
                      : null,
              child: (widget.peerPhotoUrl == null || widget.peerPhotoUrl!.isEmpty)
                  ? const Icon(Icons.person, color: Colors.white70, size: 28)
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    widget.peerName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 17,
                    ),
                  ),
                  Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        margin: const EdgeInsets.only(right: 6),
                        decoration: const BoxDecoration(
                          color: AppColors.success,
                          shape: BoxShape.circle,
                        ),
                      ),
                      Text(context.tr('Active'),
                        style: TextStyle(
                          color: AppColors.success,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (_peerPhone != null)
            IconButton(
              tooltip: context.tr('Call'),
              onPressed: _callPeer,
              icon: const Icon(Icons.call, color: Colors.white70, size: 24),
            ),
          IconButton(
            tooltip: context.tr('Block'),
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              await _chatService.blockPeer(widget.peerId);
              messenger.showSnackBar(
                SnackBar(content: Text(context.tr('This person is blocked.'))),
              );
            },
            icon: const Icon(Icons.block, color: Colors.white70, size: 24),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          if (widget.fromAlert ||
              FeatureFlags.instance.safetyAssistant ||
              AiConsent.instance.chatSafety)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                context.tr('Don\'t share your address, OTP, or money details.'),
                style: const TextStyle(color: Colors.white70),
              ),
            ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: AppColors.surfaceCardAlt,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(context.tr('Today'),
              style: TextStyle(color: Colors.white54, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: StreamBuilder<List<ChatMessage>>(
              stream: _chatService.getThreadMessages(widget.threadId, peerId: widget.peerId),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(child: Text(context.tr('Failed to load messages.')));
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final messages = snapshot.data!;
                final hasUnreadFromPeer = messages.any(
                  (m) => m.senderId != myUid && !m.isRead,
                );

                if (hasUnreadFromPeer && !_isMarkingRead) {
                  _isMarkingRead = true;
                  _chatService.markThreadAsRead(widget.threadId).whenComplete(() {
                    _isMarkingRead = false;
                  });
                }

                if (messages.isEmpty) {
                  return Center(
                    child: Text(context.tr('Say hello and start the conversation.')),
                  );
                }

                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final message = messages[index];
                    final isMe = message.senderId == myUid;
                    return _MessageBubble(
                      text: message.text,
                      isMe: isMe,
                      isRead: message.isRead,
                      timeLabel: _formatMessageTime(message.createdAt.toDate()),
                      peerPhotoUrl: widget.peerPhotoUrl,
                      imageUrl: message.isImage ? message.imageUrl : null,
                    );
                  },
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.surfaceCardLight,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: context.tr('Attach photo'),
                      onPressed: _isSending ? null : _attachImage,
                      icon: const Icon(Icons.attach_file, color: Colors.white54, size: 24),
                    ),
                    Expanded(
                      child: TextField(
                        controller: _messageController,
                        textCapitalization: TextCapitalization.sentences,
                        style: const TextStyle(color: Colors.white),
                        minLines: 1,
                        maxLines: 4,
                        onSubmitted: (_) => _sendMessage(),
                        decoration: InputDecoration(
                          hintText: context.tr('Type your message'),
                          hintStyle: TextStyle(color: Colors.white38),
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(vertical: 10),
                        ),
                      ),
                    ),
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: _isSending ? null : _sendMessage,
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: const BoxDecoration(
                            color: AppColors.accent,
                            shape: BoxShape.circle,
                          ),
                          child: _isSending
                              ? const Padding(
                                  padding: EdgeInsets.all(14),
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.send_rounded, color: Colors.white, size: 22),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatMessageTime(DateTime dateTime) {
    final hour = dateTime.hour % 12 == 0 ? 12 : dateTime.hour % 12;
    final minute = dateTime.minute.toString().padLeft(2, '0');
    final period = dateTime.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$minute $period';
  }
}

class _MessageBubble extends StatelessWidget {
  final String text;
  final bool isMe;
  final bool isRead;
  final String timeLabel;
  final String? peerPhotoUrl;
  final String? imageUrl;

  const _MessageBubble({
    required this.text,
    required this.isMe,
    required this.isRead,
    required this.timeLabel,
    this.peerPhotoUrl,
    this.imageUrl,
  });

  @override
  Widget build(BuildContext context) {
    final bubbleColor = isMe ? AppColors.accent : AppColors.surfaceCardAlt;
    final radius = BorderRadius.only(
      topLeft: const Radius.circular(18),
      topRight: const Radius.circular(18),
      bottomLeft: Radius.circular(isMe ? 18 : 4),
      bottomRight: Radius.circular(isMe ? 4 : 18),
    );

    final bubble = Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      constraints: const BoxConstraints(maxWidth: 280),
      decoration: BoxDecoration(
        color: bubbleColor,
        borderRadius: radius,
      ),
      child: Column(
        crossAxisAlignment:
            isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          if (imageUrl != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(
                  imageUrl!,
                  width: 220,
                  height: 160,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Text(context.tr('Photo unavailable'),
                    style: TextStyle(color: Colors.white70),
                  ),
                ),
              ),
            ),
          if (text.isNotEmpty)
            Text(
              text,
              style: const TextStyle(color: Colors.white, fontSize: 15, height: 1.35),
            ),
          const SizedBox(height: 4),
          Text(
            isMe ? (isRead ? '$timeLabel • Seen' : '$timeLabel • Sent') : timeLabel,
            style: TextStyle(
              color: isMe ? Colors.white70 : Colors.white54,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );

    if (isMe) {
      return Align(
        alignment: Alignment.centerRight,
        child: bubble,
      );
    }

    return Align(
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          CircleAvatar(
            radius: 14,
            backgroundColor: AppColors.surfaceCard,
            backgroundImage: (peerPhotoUrl != null && peerPhotoUrl!.isNotEmpty)
                ? NetworkImage(peerPhotoUrl!)
                : null,
            child: (peerPhotoUrl == null || peerPhotoUrl!.isEmpty)
                ? const Icon(Icons.person, size: 14, color: Colors.white54)
                : null,
          ),
          const SizedBox(width: 8),
          bubble,
        ],
      ),
    );
  }
}
