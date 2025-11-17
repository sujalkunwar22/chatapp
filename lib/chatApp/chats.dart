import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/firebase_service.dart';
import '../services/notification_service.dart';

class Chats extends StatefulWidget {
  final String conversationId;
  final String conversationName;
  final String? otherUserId;
  final String? otherUserEmail;
  const Chats({
    super.key,
    required this.conversationId,
    required this.conversationName,
    this.otherUserId,
    this.otherUserEmail,
  });

  @override
  State<Chats> createState() => _ChatsState();
}

class _ChatsState extends State<Chats> {
  final TextEditingController _controller = TextEditingController();
  String? _currentUserId;
  String? _currentUsername;
  Stream<List<Map<String, dynamic>>>? _messagesStream;
  final ScrollController _scrollController = ScrollController();
  bool _isSending = false;
  final FocusNode _focusNode = FocusNode();
  bool _showAppBar = false;
  bool _hasNewMessage = false;

  @override
  void initState() {
    super.initState();
    _loadCurrentUser();
    _setupRealTimeMessages();

    _focusNode.addListener(() {
      if (_focusNode.hasFocus) {
        _scrollToBottom();
      }
    });

    _scrollController.addListener(_scrollListener);
  }

  void _scrollListener() {
    if (_scrollController.hasClients) {
      final scrollOffset = _scrollController.offset;

      if (scrollOffset > 50 && !_showAppBar) {
        setState(() {
          _showAppBar = true;
        });
      } else if (scrollOffset <= 50 && _showAppBar) {
        setState(() {
          _showAppBar = false;
        });
      }
    }
  }

  void _setupRealTimeMessages() {
    print('🔄 Setting up real-time messages for conversation: ${widget.conversationId}');
    _messagesStream = FirebaseService.getMessagesStream(widget.conversationId);

    // Mark messages as read when opening chat
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_currentUserId != null) {
        FirebaseService.markMessagesAsRead(widget.conversationId, _currentUserId!);
        // Mark notifications as read
        NotificationService.markConversationNotificationsAsRead(_currentUserId!, widget.conversationId);
      }
    });
  }

  Future<void> _loadCurrentUser() async {
    final currentUserId = FirebaseService.getCurrentUserId();
    final currentUserData = FirebaseService.getCurrentFirestoreUserData();

    setState(() {
      _currentUserId = currentUserId;
      if (currentUserData != null) {
        _currentUsername = currentUserData['username'] ?? currentUserData['email']?.split('@')[0] ?? 'User';
      } else {
        final currentUser = FirebaseService.getCurrentUser();
        _currentUsername = currentUser?.displayName ?? currentUser?.email?.split('@')[0] ?? 'User';
      }
    });

    print('👤 Current user loaded: $_currentUsername (ID: $_currentUserId)');
  }

  Future<void> _sendMessage() async {
    if (_controller.text.trim().isEmpty || _isSending) return;

    final currentUserId = _currentUserId;
    final currentUsername = _currentUsername;

    if (currentUserId == null || currentUsername == null) {
      print('❌ Cannot send message: User not loaded properly');
      return;
    }

    setState(() {
      _isSending = true;
    });

    try {
      final messageText = _controller.text.trim();
      print('📤 Sending message: $messageText');

      final result = await FirebaseService.saveMessage(
        widget.conversationId,
        currentUserId,
        currentUsername,
        messageText,
      );

      if (FirebaseService.isSuccess(result)) {
        _controller.clear();
        _scrollToBottom();
        print('✅ Message sent successfully');

        // Send notification to recipient
        if (widget.otherUserId != null) {
          await NotificationService.sendMessageNotification(
            recipientId: widget.otherUserId!,
            senderId: currentUserId,
            senderName: currentUsername,
            conversationId: widget.conversationId,
            conversationName: widget.conversationName,
            message: messageText,
          );
        }
      } else {
        final error = FirebaseService.getErrorMessage(result);
        _showSnackBar('Error sending message: $error', isError: true);
        print('❌ Failed to send message: $error');
      }
    } catch (e) {
      _showSnackBar('Error sending message: $e', isError: true);
      print('❌ Error sending message: $e');
    } finally {
      setState(() {
        _isSending = false;
      });
    }
  }

  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.green,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Widget _buildMessageBubble(Map<String, dynamic> message, bool isMe) {
    final messageText = message['text'] ?? '';
    final timestamp = message['timestamp'];
    final senderName = message['senderName'] ?? 'Unknown';
    final messageType = message['type'] ?? 'text';

    DateTime messageTime;
    if (timestamp is DateTime) {
      messageTime = timestamp;
    } else if (timestamp is Timestamp) {
      messageTime = timestamp.toDate();
    } else if (timestamp is String) {
      messageTime = DateTime.parse(timestamp);
    } else {
      messageTime = DateTime.now();
    }

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 16),
      child: Row(
        mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isMe) ...[
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: Colors.blue[100],
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Text(
                  senderName.isNotEmpty ? senderName[0].toUpperCase() : '?',
                  style: TextStyle(
                    color: Colors.blue[800],
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Column(
              crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                if (!isMe)
                  Padding(
                    padding: const EdgeInsets.only(left: 12.0, bottom: 4),
                    child: Text(
                      senderName,
                      style: TextStyle(
                        color: Colors.grey[600],
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                  decoration: BoxDecoration(
                    color: isMe ? Colors.blue : Colors.grey[100],
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(16),
                      topRight: const Radius.circular(16),
                      bottomLeft: isMe ? const Radius.circular(16) : const Radius.circular(4),
                      bottomRight: isMe ? const Radius.circular(4) : const Radius.circular(16),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black12,
                        blurRadius: 2,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        messageText,
                        style: TextStyle(
                          color: isMe ? Colors.white : Colors.black87,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        DateFormat('HH:mm').format(messageTime),
                        style: TextStyle(
                          color: isMe ? Colors.white70 : Colors.grey[600],
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (isMe) ...[
            const SizedBox(width: 8),
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: Colors.blue[100],
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Text(
                  _currentUsername != null && _currentUsername!.isNotEmpty
                      ? _currentUsername![0].toUpperCase()
                      : '?',
                  style: TextStyle(
                    color: Colors.blue[800],
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMessagesList(List<Map<String, dynamic>> messages) {
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.all(8),
      itemCount: messages.length,
      itemBuilder: (context, index) {
        final message = messages[index];
        final senderId = message['senderId'] ?? '';
        final isMe = senderId == _currentUserId;

        return _buildMessageBubble(message, isMe);
      },
    );
  }

  Widget _buildLoadingState() {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 16),
          Text(
            'Loading messages...',
            style: TextStyle(fontSize: 16, color: Colors.grey),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.chat_bubble_outline, size: 80, color: Colors.grey[400]),
          const SizedBox(height: 16),
          const Text(
            'No messages yet',
            style: TextStyle(fontSize: 18, color: Colors.grey),
          ),
          const SizedBox(height: 8),
          const Text(
            'Start the conversation by sending a message!',
            style: TextStyle(fontSize: 14, color: Colors.grey),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildCustomAppBar() {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      height: _showAppBar ? 60 : 0,
      decoration: BoxDecoration(
        color: Colors.blue,
        boxShadow: [
          BoxShadow(
            color: Colors.black26,
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: _showAppBar
          ? Padding(
        padding: const EdgeInsets.only(top: 30, left: 16, right: 16),
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.arrow_back, color: Colors.white),
              onPressed: () => Navigator.of(context).pop(),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                widget.conversationName,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      )
          : const SizedBox.shrink(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Column(
        children: [
          // Custom AppBar that appears on scroll
          _buildCustomAppBar(),

          // Messages Section
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.blue.shade50,
                    Colors.grey.shade50,
                  ],
                ),
              ),
              child: StreamBuilder<List<Map<String, dynamic>>>(
                stream: _messagesStream,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    print('❌ Stream error: ${snapshot.error}');
                    return Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.error_outline, size: 64, color: Colors.red[400]),
                          const SizedBox(height: 16),
                          const Text(
                            'Error loading messages',
                            style: TextStyle(fontSize: 16, color: Colors.grey),
                          ),
                          const SizedBox(height: 8),
                          ElevatedButton(
                            onPressed: _setupRealTimeMessages,
                            child: const Text('Retry Connection'),
                          ),
                        ],
                      ),
                    );
                  }

                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return _buildLoadingState();
                  }

                  final messages = snapshot.data ?? [];

                  if (messages.isEmpty) {
                    return _buildEmptyState();
                  }

                  // Auto-scroll to bottom when new messages arrive
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    _scrollToBottom();
                  });

                  return _buildMessagesList(messages);
                },
              ),
            ),
          ),

          // Message Input Section
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: Colors.grey.shade300)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black12,
                  blurRadius: 4,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            child: Row(
              children: [
                // Emoji Button
                IconButton(
                  icon: Icon(Icons.emoji_emotions_outlined, color: Colors.grey[600]),
                  onPressed: () {},
                ),

                // Message Input Field
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.grey[50],
                      borderRadius: BorderRadius.circular(25),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: Row(
                      children: [
                        const SizedBox(width: 16),
                        Expanded(
                          child: TextField(
                            controller: _controller,
                            focusNode: _focusNode,
                            decoration: const InputDecoration(
                              hintText: "Type a message...",
                              border: InputBorder.none,
                              contentPadding: EdgeInsets.symmetric(vertical: 12),
                            ),
                            maxLines: null,
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) => _sendMessage(),
                          ),
                        ),
                        IconButton(
                          icon: Icon(Icons.mic, color: Colors.grey[600]),
                          onPressed: () {},
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(width: 8),

                // Send Button
                Container(
                  decoration: BoxDecoration(
                    color: _isSending ? Colors.grey : Colors.blue,
                    shape: BoxShape.circle,
                  ),
                  child: IconButton(
                    icon: _isSending
                        ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                        : const Icon(Icons.send, color: Colors.white),
                    onPressed: _isSending ? null : _sendMessage,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }
}