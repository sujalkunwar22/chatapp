import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'add_chat_page.dart';
import 'chats.dart';
import '../services/firebase_service.dart';
import '../services/notification_service.dart';
import 'login_page.dart';

class Conversation extends StatefulWidget {
  const Conversation({super.key});

  @override
  State<Conversation> createState() => _ConversationState();
}

class _ConversationState extends State<Conversation> {
  String? _selectedConversationId;
  String? _selectedConversationName;
  String? _selectedOtherUserId;
  String? _selectedOtherUserEmail;
  List<Map<String, dynamic>> _conversations = [];
  bool _isLoading = true;
  String? _currentUsername;
  String? _currentUserId;
  StreamSubscription? _conversationsSubscription;
  StreamSubscription? _notificationsSubscription;
  final TextEditingController _searchController = TextEditingController();
  List<Map<String, dynamic>> _filteredConversations = [];
  Timer? _searchDebounceTimer;

  @override
  void initState() {
    super.initState();
    _loadCurrentUser();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadConversations();
      _setupConversationsStream();
    });
  }

  @override
  void dispose() {
    _conversationsSubscription?.cancel();
    _notificationsSubscription?.cancel();
    _searchController.dispose();
    _searchDebounceTimer?.cancel();
    super.dispose();
  }

  Widget _buildConversationItem(Map<String, dynamic> conversation, int index) {
    final isSelected = _selectedConversationId == conversation['id'];
    final isPrivate = conversation['type'] == 'private';
    final unreadCount = conversation['unread'] ?? 0;
    final lastMessageSender = conversation['lastMessageSender'] ?? '';
    final isLastMessageFromMe = lastMessageSender == _currentUserId;

    dynamic lastMessageTime = conversation['lastMessageTime'];
    if (lastMessageTime is Timestamp) {
      lastMessageTime = lastMessageTime.toDate();
    }

    return Container(
      color: isSelected ? Colors.blue.shade50 : Colors.transparent,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        leading: Stack(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: isPrivate ? Colors.blue.shade100 : Colors.grey.shade300,
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Text(
                  conversation['name'] != null && conversation['name'].isNotEmpty
                      ? conversation['name'][0].toUpperCase()
                      : '?',
                  style: TextStyle(
                    color: isPrivate ? Colors.blue.shade800 : Colors.grey.shade700,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            if (unreadCount > 0)
              Positioned(
                right: 0,
                top: 0,
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.red,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                  child: Text(
                    unreadCount > 9 ? '9+' : unreadCount.toString(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
          ],
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                conversation['name'] ?? 'Unknown',
                style: TextStyle(
                  fontWeight: unreadCount > 0 ? FontWeight.bold : FontWeight.w600,
                  fontSize: 16,
                  color: Colors.black87,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Text(
              _formatTime(lastMessageTime),
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey.shade600,
              ),
            ),
          ],
        ),
        subtitle: Row(
          children: [
            if (isLastMessageFromMe && isPrivate)
              Icon(Icons.done_all, size: 16, color: Colors.blue.shade600),
            if (isLastMessageFromMe && isPrivate) const SizedBox(width: 4),
            Expanded(
              child: Text(
                conversation['status'] ?? 'No messages yet',
                style: TextStyle(
                  color: unreadCount > 0 ? Colors.black87 : Colors.grey.shade600,
                  fontSize: 14,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        onTap: () {
          setState(() {
            _selectedConversationId = conversation['id'];
            _selectedConversationName = conversation['name'];
            _selectedOtherUserId = conversation['otherUserId'];
            _selectedOtherUserEmail = conversation['email'];
          });

          final unreadCount = conversation['unread'] ?? 0;
          if (unreadCount > 0 && _currentUserId != null) {
            FirebaseService.markMessagesAsRead(conversation['id'], _currentUserId!);
            setState(() {
              conversation['unread'] = 0;
            });
          }
        },
      ),
    );
  }

  String _formatTime(dynamic timestamp) {
    try {
      DateTime messageTime;

      if (timestamp is DateTime) {
        messageTime = timestamp;
      } else if (timestamp is Timestamp) {
        messageTime = timestamp.toDate();
      } else if (timestamp is String) {
        messageTime = DateTime.parse(timestamp);
      } else {
        return '';
      }

      final now = DateTime.now();
      final difference = now.difference(messageTime);

      if (difference.inMinutes < 1) return 'Now';
      if (difference.inMinutes < 60) return '${difference.inMinutes}m';
      if (difference.inHours < 24) return '${difference.inHours}h';
      if (difference.inDays < 7) return '${difference.inDays}d';

      return '${messageTime.month}/${messageTime.day}';
    } catch (e) {
      return '';
    }
  }

  void _filterConversations(String query) {
    _searchDebounceTimer?.cancel();
    _searchDebounceTimer = Timer(const Duration(milliseconds: 300), () {
      if (query.isEmpty) {
        setState(() {
          _filteredConversations = _conversations;
        });
        return;
      }

      final filtered = _conversations.where((conversation) {
        final name = conversation['name']?.toString().toLowerCase() ?? '';
        final email = conversation['email']?.toString().toLowerCase() ?? '';
        final status = conversation['status']?.toString().toLowerCase() ?? '';

        return name.contains(query.toLowerCase()) ||
            email.contains(query.toLowerCase()) ||
            status.contains(query.toLowerCase());
      }).toList();

      setState(() {
        _filteredConversations = filtered;
      });
    });
  }

  Widget _conversationListItem() {
    final displayConversations = _searchController.text.isEmpty ? _conversations : _filteredConversations;

    if (_isLoading) {
      return const Expanded(
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text(
                'Loading conversations...',
                style: TextStyle(
                  fontSize: 16,
                  color: Colors.grey,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        // Custom Header without AppBar
        Container(
          padding: const EdgeInsets.only(top: 50, left: 16, right: 16, bottom: 16),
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
          child: Row(
            children: [
              // Back Button (hidden in main screen)
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Chats - ${_currentUsername ?? "User"}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.add_comment, color: Colors.white),
                onPressed: _navigateToAddChat,
              ),
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert, color: Colors.white),
                onSelected: (value) {
                  if (value == 'logout') {
                    _logout();
                  } else if (value == 'settings') {
                    // TODO: Add settings page
                  }
                },
                itemBuilder: (BuildContext context) => [
                  const PopupMenuItem<String>(
                    value: 'settings',
                    child: Text('Settings'),
                  ),
                  const PopupMenuItem<String>(
                    value: 'logout',
                    child: Text('Logout'),
                  ),
                ],
              ),
            ],
          ),
        ),

        // Search Bar
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                color: Colors.black12,
                blurRadius: 2,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: BorderRadius.circular(25),
              border: Border.all(color: Colors.grey.shade300),
            ),
            child: TextField(
              controller: _searchController,
              decoration: const InputDecoration(
                hintText: 'Search conversations...',
                prefixIcon: Icon(Icons.search),
                border: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(vertical: 12),
              ),
              onChanged: _filterConversations,
            ),
          ),
        ),

        // Conversations List
        Expanded(
          child: displayConversations.isEmpty
              ? _buildEmptyState()
              : RefreshIndicator(
            onRefresh: _loadConversations,
            child: ListView.separated(
              itemCount: displayConversations.length,
              separatorBuilder: (context, index) => Divider(height: 1, indent: 72, color: Colors.grey.shade200),
              itemBuilder: (context, index) {
                return _buildConversationItem(displayConversations[index], index);
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState() {
    final isSearching = _searchController.text.isNotEmpty;

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            isSearching ? Icons.search_off : Icons.chat_bubble_outline,
            size: 80,
            color: Colors.grey.shade400,
          ),
          const SizedBox(height: 16),
          Text(
            isSearching ? 'No conversations found' : 'No conversations yet',
            style: const TextStyle(
              fontSize: 18,
              color: Colors.grey,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 40),
            child: Text(
              isSearching
                  ? 'Try adjusting your search terms'
                  : 'Start a conversation to begin chatting',
              style: const TextStyle(
                fontSize: 14,
                color: Colors.grey,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _navigateToAddChat,
            icon: const Icon(Icons.add),
            label: const Text('Start New Chat'),
          ),
        ],
      ),
    );
  }

  void _navigateToAddChat() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const AddChatPage()),
    );

    if (result == true && mounted) {
      _loadConversations();
    }
  }

  void _setupConversationsStream() {
    if (_currentUserId == null) return;

    print('🎯 Setting up real-time conversations stream');

    _conversationsSubscription = FirebaseService.getConversationsStream(_currentUserId!)
        .listen((conversations) {
      if (mounted) {
        setState(() {
          _conversations = conversations;
          _filteredConversations = conversations;
          _isLoading = false;
        });
        print('🔄 Real-time conversations update: ${conversations.length} conversations');
      }
    }, onError: (error) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
      print('❌ Conversations stream error: $error');
    });

    // Also listen for notifications
    _setupNotificationsStream();
  }

  void _setupNotificationsStream() {
    if (_currentUserId == null) return;

    _notificationsSubscription = NotificationService.getNotificationsStream(_currentUserId!).listen((snapshot) {
      if (snapshot.docs.isNotEmpty && mounted) {
        print('📲 New notification received');
        _showNewMessageNotification();
      }
    });
  }

  void _showNewMessageNotification() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('New message received!'),
        backgroundColor: Colors.green,
        behavior: SnackBarBehavior.floating,
        action: SnackBarAction(
          label: 'View',
          textColor: Colors.white,
          onPressed: () {
            // Refresh conversations to show new messages
            _loadConversations();
          },
        ),
      ),
    );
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

    // Save user notification preferences (not FCM token)
    if (_currentUserId != null) {
      await NotificationService.saveUserToken(_currentUserId!);
    }
  }

  Future<void> _loadConversations() async {
    try {
      if (_currentUserId == null) {
        setState(() {
          _isLoading = false;
        });
        return;
      }

      final conversations = await FirebaseService.getAllConversations(_currentUserId!);

      if (mounted) {
        setState(() {
          _conversations = conversations;
          _filteredConversations = conversations;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _logout() async {
    try {
      final result = await FirebaseService.signOut();

      if (FirebaseService.isSuccess(result)) {
        if (mounted) {
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(builder: (context) => const LoginPage()),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Sign out error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: _selectedConversationId == null
          ? _conversationListItem()
          : _buildChatView(),
    );
  }

  Widget _buildChatView() {
    if (_selectedConversationId == null || _selectedConversationName == null) {
      return _conversationListItem();
    }

    return Stack(
      children: [
        Chats(
          conversationId: _selectedConversationId!,
          conversationName: _selectedConversationName!,
          otherUserId: _selectedOtherUserId,
          otherUserEmail: _selectedOtherUserEmail,
        ),
        // Back Button Overlay
        Positioned(
          top: 40,
          left: 16,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black26,
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: IconButton(
              icon: const Icon(Icons.arrow_back, color: Colors.blue),
              onPressed: () {
                setState(() {
                  _selectedConversationId = null;
                  _selectedConversationName = null;
                  _selectedOtherUserId = null;
                  _selectedOtherUserEmail = null;
                });
              },
            ),
          ),
        ),
      ],
    );
  }
}