import 'dart:async';
import 'package:flutter/material.dart';
import '../services/firebase_service.dart';

class AddChatPage extends StatefulWidget {
  const AddChatPage({super.key});

  @override
  State<AddChatPage> createState() => _AddChatPageState();
}

class _AddChatPageState extends State<AddChatPage> {
  final TextEditingController _searchController = TextEditingController();
  bool _isLoading = false;
  String? _errorMessage;
  String? _successMessage;
  List<Map<String, dynamic>> _searchResults = [];
  Timer? _debounceTimer;
  bool _isCreatingChat = false;

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _searchUsers() async {
    final query = _searchController.text.trim();
    if (query.isEmpty) {
      setState(() {
        _searchResults = [];
        _errorMessage = null;
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _successMessage = null;
      _searchResults = []; // Clear previous results
    });

    try {
      final results = await FirebaseService.searchUsers(query);
      if (mounted) {
        setState(() {
          _searchResults = results;
          _isLoading = false;

          if (results.isEmpty && query.isNotEmpty) {
            _errorMessage = 'No users found for "$query". Try a different username or email.';
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          // More user-friendly error message
          if (e.toString().contains('PERMISSION_DENIED')) {
            _errorMessage = 'Search temporarily unavailable. Please check your connection and try again.';
          } else {
            _errorMessage = 'Search failed. Please try again.';
          }
        });
      }
    }
  }

  Future<void> _createPrivateChat(Map<String, dynamic> user) async {
    final currentUserId = FirebaseService.getCurrentUserId();
    if (currentUserId == null) {
      setState(() {
        _errorMessage = 'You must be logged in to create a chat';
      });
      return;
    }

    setState(() {
      _isCreatingChat = true;
      _errorMessage = null;
      _successMessage = null;
    });

    try {
      // Use the user's UID from search results
      final targetUserId = user['uid'];

      if (targetUserId == null) {
        setState(() {
          _errorMessage = 'Invalid user data - user ID not found';
        });
        return;
      }

      print('🚀 Creating chat with user: ${user['username']} (ID: $targetUserId)');

      final result = await FirebaseService.createPrivateChat(
        currentUserId,
        targetUserId,
      );

      if (!mounted) return;

      if (FirebaseService.isSuccess(result)) {
        final conversationId = result['conversationId'];
        final conversationName = result['conversationName'];
        final alreadyExists = result['alreadyExists'] ?? false;

        if (alreadyExists) {
          setState(() {
            _successMessage = '✅ Chat already exists with ${user['username']}!\n\nOpening existing conversation.';
          });
        } else {
          setState(() {
            _successMessage = '✅ Chat created successfully with ${user['username']}!\n\nYou can now start chatting in your conversations list.';
          });
        }

        print('✅ Chat ${alreadyExists ? 'found' : 'created'}! Conversation ID: $conversationId');
        print('👤 Chat with: $conversationName');

        // Navigate back after a short delay to show success message
        await Future.delayed(const Duration(seconds: 2));
        if (mounted) {
          Navigator.of(context).pop(true); // Return true to refresh conversations
        }
      } else {
        final errorMsg = FirebaseService.getErrorMessage(result);
        setState(() {
          _errorMessage = errorMsg;
        });
        print('❌ Chat creation failed: $errorMsg');
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Failed to create chat: $e';
        });
      }
      print('❌ Chat creation error: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isCreatingChat = false;
        });
      }
    }
  }

  void _clearSearch() {
    setState(() {
      _searchController.clear();
      _searchResults.clear();
      _errorMessage = null;
      _successMessage = null;
    });
  }

  // FIXED: Safe method to get user ID display
  String _getUserIdDisplay(String? userId) {
    if (userId == null || userId.isEmpty) {
      return 'No ID';
    }

    // Safely get substring without causing RangeError
    final endIndex = userId.length >= 8 ? 8 : userId.length;
    final displayId = userId.substring(0, endIndex);

    return userId.length > 8 ? '$displayId...' : displayId;
  }

  Widget _buildUserCard(Map<String, dynamic> user, int index) {
    final username = user['username'] ?? 'Unknown';
    final email = user['email'] ?? '';
    final userId = user['uid'];
    final isCreating = _isCreatingChat;

    // FIX: Safe username handling to prevent RangeError
    final displayName = username.isNotEmpty ? username : 'Unknown';
    final firstChar = displayName.isNotEmpty ? displayName[0].toUpperCase() : '?';

    // FIX: Safe user ID display
    final userIdDisplay = _getUserIdDisplay(userId);

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 0),
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(
            color: Colors.blue[100],
            shape: BoxShape.circle,
          ),
          child: Center(
            child: Text(
              firstChar, // FIX: Use the safe first character
              style: const TextStyle(
                color: Colors.blue,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
        title: Text(
          displayName, // FIX: Use the safe display name
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (email.isNotEmpty)
              Text(
                email,
                style: const TextStyle(
                  fontSize: 14,
                  color: Colors.grey,
                ),
              ),
            const SizedBox(height: 4),
            Text(
              'User ID: $userIdDisplay', // FIX: Use safe user ID display
              style: const TextStyle(
                fontSize: 12,
                color: Colors.grey,
              ),
            ),
          ],
        ),
        trailing: isCreating
            ? const SizedBox(
          height: 20,
          width: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        )
            : ElevatedButton(
          onPressed: () => _createPrivateChat(user),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.blue,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
          ),
          child: const Text(
            'Start Chat',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('New Private Chat'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
        actions: [
          if (_searchController.text.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.clear),
              onPressed: _clearSearch,
              tooltip: 'Clear search',
            ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header Section
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.blue[50],
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.person_add, color: Colors.blue, size: 24),
                      SizedBox(width: 8),
                      Text(
                        'Start a Private Chat',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Colors.blue,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Search for users by username or email to start a private conversation',
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey[700],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Search Input Section
            TextField(
              controller: _searchController,
              decoration: InputDecoration(
                labelText: 'Search Users',
                hintText: 'Enter username or email address...',
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                filled: true,
                fillColor: Colors.grey[50],
                contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 16),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                  icon: const Icon(Icons.clear),
                  onPressed: _clearSearch,
                )
                    : null,
              ),
              keyboardType: TextInputType.text,
              textCapitalization: TextCapitalization.none,
              onChanged: (value) {
                setState(() {
                  _errorMessage = null;
                  _successMessage = null;
                });

                // Debounce search for better performance
                _debounceTimer?.cancel();
                _debounceTimer = Timer(const Duration(milliseconds: 500), () {
                  if (value.trim().isNotEmpty) {
                    _searchUsers();
                  } else {
                    setState(() {
                      _searchResults = [];
                    });
                  }
                });
              },
              onSubmitted: (_) => _searchUsers(),
            ),
            const SizedBox(height: 16),

            // Search Button
            ElevatedButton(
              onPressed: _isLoading ? null : _searchUsers,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: _isLoading
                  ? const SizedBox(
                height: 20,
                width: 20,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2,
                ),
              )
                  : const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.search, size: 20),
                  SizedBox(width: 8),
                  Text(
                    'Search Users',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Messages Section
            if (_errorMessage != null || _successMessage != null)
              Container(
                margin: const EdgeInsets.only(bottom: 16),
                child: _errorMessage != null
                    ? _buildErrorMessage()
                    : _buildSuccessMessage(),
              ),

            // Loading Indicator
            if (_isLoading && _searchController.text.isNotEmpty)
              Container(
                padding: const EdgeInsets.all(16),
                child: const Column(
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 8),
                    Text(
                      'Searching users...',
                      style: TextStyle(
                        color: Colors.grey,
                      ),
                    ),
                  ],
                ),
              ),

            // Search Results Section
            if (_searchResults.isNotEmpty)
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                      child: Row(
                        children: [
                          const Text(
                            'Search Results',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Colors.black87,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.blue,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '${_searchResults.length}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: ListView.builder(
                        itemCount: _searchResults.length,
                        itemBuilder: (context, index) {
                          return _buildUserCard(_searchResults[index], index);
                        },
                      ),
                    ),
                  ],
                ),
              ),

            // No Results State
            if (_searchResults.isEmpty &&
                _searchController.text.isNotEmpty &&
                !_isLoading &&
                _errorMessage == null)
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.person_search,
                        size: 80,
                        color: Colors.grey[400],
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'No users found',
                        style: TextStyle(
                          fontSize: 18,
                          color: Colors.grey,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 40),
                        child: Text(
                          'No users found for "${_searchController.text}"\nTry searching with a different username or email',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 14,
                            color: Colors.grey,
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      ElevatedButton(
                        onPressed: _clearSearch,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.blue,
                          foregroundColor: Colors.white,
                        ),
                        child: const Text('Clear Search'),
                      ),
                    ],
                  ),
                ),
              ),

            // Initial State - No Search
            if (_searchResults.isEmpty && _searchController.text.isEmpty)
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.chat_bubble_outline,
                        size: 100,
                        color: Colors.grey[400],
                      ),
                      const SizedBox(height: 24),
                      const Text(
                        'Find People to Chat With',
                        style: TextStyle(
                          fontSize: 20,
                          color: Colors.grey,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 40),
                        child: Text(
                          'Enter a username or email address above to search for users and start new conversations',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.grey,
                          ),
                        ),
                      ),
                      const SizedBox(height: 32),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.grey[50],
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Column(
                          children: [
                            Row(
                              children: [
                                Icon(Icons.info_outline, size: 16, color: Colors.blue),
                                SizedBox(width: 8),
                                Text(
                                  'Search Tips:',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: Colors.blue,
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: 8),
                            Text(
                              '• Search by exact username\n• Search by email address\n• Partial matches will be shown',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorMessage() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.red[50],
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.red[200]!),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: Colors.red[700], size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Error',
                  style: TextStyle(
                    color: Colors.red[700],
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _errorMessage!,
                  style: TextStyle(
                    color: Colors.red[700],
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(Icons.close, color: Colors.red[700], size: 20),
            onPressed: () {
              setState(() {
                _errorMessage = null;
              });
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSuccessMessage() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.green[50],
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.green[200]!),
      ),
      child: Row(
        children: [
          Icon(Icons.check_circle, color: Colors.green[700], size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Success!',
                  style: TextStyle(
                    color: Colors.green[700],
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _successMessage!,
                  style: TextStyle(
                    color: Colors.green[700],
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Redirecting to conversations...',
                  style: TextStyle(
                    color: Colors.green[700],
                    fontSize: 12,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}