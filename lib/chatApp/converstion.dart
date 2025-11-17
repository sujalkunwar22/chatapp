import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'chats.dart';

class Conversation extends StatefulWidget {
  const Conversation({super.key});

  @override
  State<Conversation> createState() => _ConversationState();
}

class _ConversationState extends State<Conversation> {
  String? _selectedConversation;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Widget _buildConversationItem(Map<String, dynamic> conversation, int index) {
    final isSelected = _selectedConversation == conversation['name'];

    return Container(
      color: isSelected ? Colors.blue[50] : null,
      child: ListTile(
        leading: Stack(
          children: [
            CircleAvatar(
              backgroundColor: Colors.grey[300],
              child: Icon(Icons.person, color: Colors.grey[600]),
            ),
            if (conversation['unread'] > 0)
              Positioned(
                right: 0,
                top: 0,
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: const BoxDecoration(
                    color: Colors.red,
                    shape: BoxShape.circle,
                  ),
                  constraints: const BoxConstraints(
                    minWidth: 16,
                    minHeight: 16,
                  ),
                  child: Text(
                    conversation['unread'].toString(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
          ],
        ),
        title: Text(
          conversation['name'],
          style: TextStyle(
            fontWeight: conversation['unread'] > 0 ? FontWeight.bold : FontWeight.normal,
          ),
        ),
        subtitle: Text(conversation['status']),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '2:30 PM',
              style: TextStyle(
                fontSize: 12,
                color: conversation['unread'] > 0 ? Colors.blue : Colors.grey,
              ),
            ),
          ],
        ),
        onTap: () {
          setState(() {
            _selectedConversation = conversation['name'];
            // Clear unread count when conversation is selected
            if (conversation['unread'] > 0) {
              conversation['unread'] = 0;
            }
          });
        },
      ),
    );
  }

  Widget _conversationListItem() {
    return Expanded(
      flex: 1,
      child: Column(
        children: [
          // Search Bar
          Container(
            padding: EdgeInsets.all(16),
            child: TextField(
              decoration: InputDecoration(
                hintText: 'Search conversations...',
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(25),
                  borderSide: BorderSide.none,
                ),
                filled: true,
                fillColor: Colors.grey[200],
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
              ),
            ),
          ),
          // Conversations List
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: _firestore.collection('conversations').snapshots(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final conversations = snapshot.data!.docs;
                return ListView.separated(
                  itemCount: conversations.length,
                  separatorBuilder: (context, index) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final conversationData = conversations[index].data() as Map<String, dynamic>;
                    return _buildConversationItem(conversationData, index);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Chat App'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: Icon(Icons.more_vert),
            onPressed: () {
              // Add menu functionality
            },
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          // For mobile/small screens, show only conversations list or chat
          if (constraints.maxWidth < 600) {
            return _selectedConversation == null
                ? _conversationListItem()
                : _buildChatView();
          }
          
          // For larger screens, show split view
          return Row(
            children: [
              // Left Panel - Conversations List
              _conversationListItem(),
              
              // Right Panel - Chat View
              Expanded(
                flex: 2,
                child: _buildChatView(),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildChatView() {
    if (_selectedConversation == null) {
      return Container(
        color: Colors.grey[100],
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.chat_bubble_outline,
                size: 64,
                color: Colors.grey[400],
              ),
              const SizedBox(height: 16),
              Text(
                'Select a conversation',
                style: TextStyle(
                  fontSize: 18,
                  color: Colors.grey[600],
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Choose a conversation from the list to start chatting',
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.grey[500],
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }
    
    // For mobile view, return a full screen chat with proper back handling
    return PopScope(
      canPop: false,
      onPopInvoked: (didPop) {
        if (!didPop) {
          // When back button is pressed, clear selection instead of popping
          setState(() {
            _selectedConversation = null;
          });
        }
      },
      child: Chats(conversationName: _selectedConversation!, conversationId: '',),
    );
  }
}
