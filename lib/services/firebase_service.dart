import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:flutter/widgets.dart';
import 'dart:io';

class FirebaseService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static final FirebaseAuth _auth = FirebaseAuth.instance;
  static final FirebaseAnalytics _analytics = FirebaseAnalytics.instance;
  static final FirebaseStorage _storage = FirebaseStorage.instance;
  static GoogleSignIn? _googleSignIn;

  // Session management
  static bool _isInitialized = false;
  static User? _cachedUser;
  static String? _currentFirestoreUserId;
  static Map<String, dynamic>? _currentFirestoreUserData;

  // Lazy initialization of GoogleSignIn
  static GoogleSignIn _getGoogleSignIn() {
    _googleSignIn ??= GoogleSignIn(
      scopes: ['email', 'profile'],
    );
    return _googleSignIn!;
  }

  // Initialize Firebase service
  static Future<void> initialize() async {
    if (_isInitialized) return;

    try {
      _auth.authStateChanges().listen((User? user) {
        _cachedUser = user;
        print('Auth state changed: ${user != null ? 'Logged in as ${user.email}' : 'Logged out'}');
      });

      _isInitialized = true;
      print('FirebaseService initialized successfully');
    } catch (e) {
      print('FirebaseService initialization error: $e');
    }
  }

  // Safe data extraction methods
  static dynamic _safeExtract(dynamic value, {dynamic defaultValue = ''}) {
    if (value == null) return defaultValue;
    return value;
  }

  static String _safeString(dynamic value, {String defaultValue = ''}) {
    if (value is String) return value;
    if (value != null) return value.toString();
    return defaultValue;
  }

  static bool _safeBool(dynamic value, {bool defaultValue = false}) {
    if (value is bool) return value;
    if (value is String) {
      return value.toLowerCase() == 'true';
    }
    if (value is num) return value != 0;
    return defaultValue;
  }

  static dynamic _safeGet(Map<String, dynamic> map, String key, [dynamic defaultValue]) {
    if (map is! Map<String, dynamic>) return defaultValue;
    if (!map.containsKey(key)) return defaultValue;
    return map[key] ?? defaultValue;
  }

  static String _safeGetString(Map<String, dynamic> map, String key, [String defaultValue = '']) {
    final value = _safeGet(map, key, defaultValue);
    return _safeString(value, defaultValue: defaultValue);
  }

  static bool _safeGetBool(Map<String, dynamic> map, String key, [bool defaultValue = false]) {
    final value = _safeGet(map, key, defaultValue);
    return _safeBool(value, defaultValue: defaultValue);
  }

  // FIXED: Direct email login method - bypasses search issues
  static Future<Map<String, dynamic>> loginUser(String usernameOrEmail, String password) async {
    try {
      await initialize();

      print('🔐 Attempting login for: $usernameOrEmail');

      // Try Firebase Auth directly first (most reliable)
      User? user;
      String? usedEmail;

      try {
        // First, try if the input is an email
        if (usernameOrEmail.contains('@')) {
          print('📧 Treating as email login');
          final userCredential = await _auth.signInWithEmailAndPassword(
            email: usernameOrEmail.trim(),
            password: password.trim(),
          );
          user = userCredential.user;
          usedEmail = usernameOrEmail.trim();
        } else {
          // If it's a username, we need to find the email first
          print('👤 Treating as username login, searching for email...');
          final userData = await _findUserByUsernameOrEmail(usernameOrEmail);

          if (userData == null) {
            return {'success': false, 'error': 'Invalid username/email or password'};
          }

          usedEmail = userData['email'];
          print('📧 Found email for username: $usedEmail');

          final userCredential = await _auth.signInWithEmailAndPassword(
            email: usedEmail!,
            password: password.trim(),
          );
          user = userCredential.user;
        }

        print('✅ Firebase Auth successful for user: ${user?.uid}');
      } catch (authError) {
        final errorString = authError.toString();
        print('❌ Firebase Auth error: $authError');

        // Handle specific auth errors with better messages
        if (errorString.contains('wrong-password') ||
            errorString.contains('invalid-credential')) {
          return {'success': false, 'error': 'Invalid password'};
        } else if (errorString.contains('user-not-found')) {
          return {'success': false, 'error': 'No account found with this email/username'};
        } else if (errorString.contains('too-many-requests')) {
          return {'success': false, 'error': 'Too many attempts. Please try again later.'};
        } else if (errorString.contains('network-request-failed')) {
          return {'success': false, 'error': 'Network error. Please check your connection.'};
        } else if (errorString.contains('invalid-email')) {
          return {'success': false, 'error': 'Invalid email format'};
        }

        // BYPASS PigeonUserDetails error
        if (errorString.contains("List<Object?>") && errorString.contains("PigeonUserDetails")) {
          print('🔄 BYPASSING PigeonUserDetails error - checking if login succeeded...');
          user = _auth.currentUser;
          if (user != null && user.uid.isNotEmpty) {
            print('✅ Login SUCCEEDED despite PigeonUserDetails error! User: ${user.uid}');
          } else {
            return {'success': false, 'error': 'Invalid username/email or password'};
          }
        } else {
          return {'success': false, 'error': 'Authentication failed: $authError'};
        }
      }

      if (user == null || user.uid.isEmpty) {
        return {'success': false, 'error': 'Login failed - no user returned'};
      }

      // Ensure user document exists in Firestore
      await ensureUserDocumentExists(user.uid);

      // Update user data in Firestore
      try {
        await _firestore.collection('users').doc(user.uid).update({
          'lastLogin': FieldValue.serverTimestamp(),
          'loginCount': FieldValue.increment(1),
          'isActive': true,
          'lastUpdated': FieldValue.serverTimestamp(),
        });
      } catch (updateError) {
        print('⚠️ Could not update user document: $updateError');
        // Continue anyway - the user can still login
      }

      // Update cached user data
      _currentFirestoreUserId = user.uid;

      // Get updated user data
      final userDoc = await _firestore.collection('users').doc(user.uid).get();
      if (userDoc.exists) {
        _currentFirestoreUserData = userDoc.data() as Map<String, dynamic>?;
      }

      print('🎉 Login completed successfully for user: ${user.uid}');
      return {'success': true, 'message': 'Login successful'};
    } catch (e) {
      final errorMessage = _safeString(e);
      print('❌ Login error: $errorMessage');
      return {'success': false, 'error': 'Login failed: $errorMessage'};
    }
  }

  // Helper method to find user by username or email
  static Future<Map<String, dynamic>?> _findUserByUsernameOrEmail(String query) async {
    try {
      final allUsersQuery = await _firestore.collection('users').get();
      final searchQuery = query.toLowerCase().trim();

      for (final doc in allUsersQuery.docs) {
        final data = doc.data();
        final username = _safeGetString(data, 'username', '').toLowerCase().trim();
        final email = _safeGetString(data, 'email', '').toLowerCase().trim();

        if (username == searchQuery || email == searchQuery) {
          return {
            'uid': doc.id,
            'email': _safeGetString(data, 'email'),
            'username': _safeGetString(data, 'username'),
          };
        }
      }
      return null;
    } catch (e) {
      print('❌ Error finding user: $e');
      return null;
    }
  }

  // ULTRA-SAFE User Search Method - Never fails
  static Future<List<Map<String, dynamic>>> searchUsers(String query) async {
    try {
      await initialize();

      final safeQuery = _safeString(query).trim().toLowerCase();

      if (safeQuery.isEmpty) {
        return [];
      }

      print('🔍 Ultra-safe search for: "$safeQuery"');

      // Use a timeout to prevent hanging
      final searchFuture = _performSearch(safeQuery);
      final result = await searchFuture.timeout(const Duration(seconds: 10), onTimeout: () {
        print('⏰ Search timeout, returning empty results');
        return [];
      });

      return result;
    } catch (e) {
      print('❌ Search completely failed, returning empty: ${_safeString(e)}');
      return [];
    }
  }

  static Future<List<Map<String, dynamic>>> _performSearch(String query) async {
    try {
      final currentUserId = getCurrentUserId();
      final results = <Map<String, dynamic>>[];

      print('📊 Starting local search with query: "$query"');

      // Get all users and filter locally (most reliable method)
      final allUsersQuery = await _firestore
          .collection('users')
          .limit(100)
          .get();

      print('📥 Retrieved ${allUsersQuery.docs.length} total users from database');

      for (final doc in allUsersQuery.docs) {
        final data = doc.data();
        final userId = doc.id;

        // Skip current user
        if (userId == currentUserId) continue;

        final username = _safeGetString(data, 'username', '').toLowerCase();
        final email = _safeGetString(data, 'email', '').toLowerCase();

        // Check if username or email contains the query
        if (username.contains(query) || email.contains(query)) {
          results.add({
            'uid': userId,
            'email': _safeGetString(data, 'email'),
            'username': _safeGetString(data, 'username'),
            'photoUrl': _safeGetString(data, 'photoUrl'),
          });
        }
      }

      print('✅ Ultra-safe search found ${results.length} users');
      return results;
    } catch (e) {
      print('❌ _performSearch error: $e');
      return [];
    }
  }

  // Enhanced Authentication methods
  static Future<Map<String, dynamic>> registerUser(String username, String email, String password) async {
    try {
      await initialize();

      print('🔄 Starting registration for: $username, $email');

      // Use the fixed search method to check for existing users
      final existingUsers = await searchUsers(username);
      final usernameExists = existingUsers.any((user) =>
      _safeString(user['username']).toLowerCase() == username.toLowerCase());

      if (usernameExists) {
        return {'success': false, 'error': 'Username already exists'};
      }

      // Check email separately
      final emailUsers = await searchUsers(email);
      final emailExists = emailUsers.any((user) =>
      _safeString(user['email']).toLowerCase() == email.toLowerCase());

      if (emailExists) {
        return {'success': false, 'error': 'Email already exists'};
      }

      // Create user with Firebase Auth
      User? user;
      try {
        final userCredential = await _auth.createUserWithEmailAndPassword(
          email: email,
          password: password,
        );
        user = userCredential.user;
      } catch (authError) {
        final errorString = authError.toString();
        if (errorString.contains("List<Object?>") && errorString.contains("PigeonUserDetails")) {
          print('🔄 BYPASSING PigeonUserDetails error - checking if user was created...');
          user = _auth.currentUser;
          if (user != null && user.uid.isNotEmpty) {
            print('✅ User creation SUCCEEDED despite PigeonUserDetails error! User: ${user.uid}');
          } else {
            return {'success': false, 'error': 'Failed to create user account'};
          }
        } else {
          if (errorString.contains('email-already-in-use')) {
            return {'success': false, 'error': 'Email is already in use'};
          } else if (errorString.contains('weak-password')) {
            return {'success': false, 'error': 'Password is too weak'};
          } else if (errorString.contains('invalid-email')) {
            return {'success': false, 'error': 'Invalid email address'};
          }
          return {'success': false, 'error': 'Registration failed: $authError'};
        }
      }

      if (user == null) {
        return {'success': false, 'error': 'Failed to create user'};
      }

      print('✅ Firebase Auth user created: ${user.uid}');

      // Create user document in Firestore
      final userData = {
        'username': username,
        'email': email,
        'uid': user.uid,
        'provider': 'email',
        'createdAt': FieldValue.serverTimestamp(),
        'lastLogin': FieldValue.serverTimestamp(),
        'isActive': true,
        'loginCount': 1,
        'lastUpdated': FieldValue.serverTimestamp(),
      };

      await _firestore.collection('users').doc(user.uid).set(userData);

      // Update cached user data
      _currentFirestoreUserId = user.uid;
      _currentFirestoreUserData = userData;

      return {'success': true, 'message': 'User registered successfully'};
    } catch (e) {
      final errorMessage = _safeString(e);
      print('❌ Registration error: $errorMessage');
      return {'success': false, 'error': 'Registration failed: $errorMessage'};
    }
  }

  // Enhanced Auth Status Check
  static Future<bool> isUserAuthenticated() async {
    try {
      await initialize();

      final authUser = _auth.currentUser;
      if (authUser != null) {
        try {
          await authUser.getIdToken();
        } catch (e) {
          if (e.toString().contains('PigeonUserDetails') || e.toString().contains('List<Object?>')) {
            print('🔄 Ignoring PigeonUserDetails error in auth check');
          } else {
            rethrow;
          }
        }

        await ensureUserDocumentExists(authUser.uid);
        _currentFirestoreUserId = authUser.uid;

        final userDoc = await _firestore.collection('users').doc(authUser.uid).get();
        if (userDoc.exists) {
          _currentFirestoreUserData = userDoc.data() as Map<String, dynamic>?;
        }

        return true;
      }

      return false;
    } catch (e) {
      print('❌ Auth check error: $e');
      return false;
    }
  }

  // Get current Firestore user ID
  static String? getCurrentFirestoreUserId() {
    return _currentFirestoreUserId;
  }

  // Get current Firestore user data
  static Map<String, dynamic>? getCurrentFirestoreUserData() {
    return _currentFirestoreUserData;
  }

  // Enhanced get current user with caching
  static User? getCurrentUser() {
    try {
      return _cachedUser ?? _auth.currentUser;
    } catch (e) {
      print('Error getting current user: $e');
      return null;
    }
  }

  // Get current user ID (works with both Firestore and Firebase Auth)
  static String? getCurrentUserId() {
    if (_currentFirestoreUserId != null) {
      return _currentFirestoreUserId;
    }

    final authUser = getCurrentUser();
    if (authUser != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ensureUserDocumentExists(authUser.uid);
      });
      return authUser.uid;
    }

    return null;
  }

  // Enhanced sign out with proper cleanup
  static Future<Map<String, dynamic>> signOut() async {
    try {
      await initialize();

      print('Starting sign out process...');

      _currentFirestoreUserId = null;
      _currentFirestoreUserData = null;

      try {
        await _auth.signOut();
      } catch (e) {
        print('Firebase Auth sign out error (may be normal): $e');
      }

      try {
        if (_googleSignIn != null) {
          await _googleSignIn!.signOut();
        }
      } catch (e) {
        print('Google Sign Out error (may be normal): $e');
      }

      _cachedUser = null;

      print('Sign out completed successfully');

      return {'success': true, 'message': 'Signed out successfully'};
    } catch (e) {
      final errorMessage = _safeString(e);
      print('Sign out error: $errorMessage');

      _currentFirestoreUserId = null;
      _currentFirestoreUserData = null;
      _cachedUser = null;

      return {'success': false, 'error': 'Sign out failed: $errorMessage'};
    }
  }

  // Ensure user document exists in Firestore
  static Future<void> ensureUserDocumentExists(String userId) async {
    try {
      final userDoc = await _firestore.collection('users').doc(userId).get();

      if (!userDoc.exists) {
        print('🔄 Creating missing user document for: $userId');
        final currentUser = _auth.currentUser;

        if (currentUser != null) {
          final userData = <String, dynamic>{
            'username': currentUser.displayName ?? currentUser.email?.split('@')[0] ?? 'User',
            'email': currentUser.email ?? '',
            'uid': userId,
            'provider': 'firebase',
            'createdAt': FieldValue.serverTimestamp(),
            'lastLogin': FieldValue.serverTimestamp(),
            'isActive': true,
            'loginCount': 1,
            'lastUpdated': FieldValue.serverTimestamp(),
          };

          await _firestore.collection('users').doc(userId).set(userData);
          print('✅ Created missing user document for: $userId');
        }
      } else {
        print('✅ User document already exists for: $userId');
      }
    } catch (e) {
      print('❌ Error ensuring user document exists: $e');
    }
  }

  // Create Private Chat with better error handling
  static Future<Map<String, dynamic>> createPrivateChat(String currentUserId, String targetUserId) async {
    try {
      await initialize();

      final safeCurrentUserId = _safeString(currentUserId);
      final safeTargetUserId = _safeString(targetUserId);

      if (safeTargetUserId.isEmpty) {
        return {'success': false, 'error': 'Target user ID is required'};
      }

      print('🤝 Creating private chat between: $safeCurrentUserId and $safeTargetUserId');

      // Generate unique conversation ID
      final conversationId = _generateConversationId(safeCurrentUserId, safeTargetUserId);

      // Check if conversation already exists
      final existingConversation = await _firestore
          .collection('conversations')
          .doc(conversationId)
          .get();

      if (existingConversation.exists) {
        print('💬 Conversation already exists: $conversationId');
        final data = existingConversation.data()!;
        final participantNames = List<String>.from(data['participantNames'] ?? []);

        String conversationName = 'Unknown User';
        for (int i = 0; i < participantNames.length; i++) {
          final participants = List<String>.from(data['participants'] ?? []);
          if (participants[i] != safeCurrentUserId) {
            conversationName = participantNames[i];
            break;
          }
        }

        return {
          'success': true,
          'conversationId': conversationId,
          'conversationName': conversationName,
          'message': 'Conversation already exists',
          'alreadyExists': true
        };
      }

      // Get both users' data
      DocumentSnapshot currentUserDoc;
      DocumentSnapshot targetUserDoc;

      try {
        currentUserDoc = await _firestore.collection('users').doc(safeCurrentUserId).get();
        targetUserDoc = await _firestore.collection('users').doc(safeTargetUserId).get();
      } catch (e) {
        print('❌ Error fetching user documents: $e');
        return {'success': false, 'error': 'Failed to fetch user data. Please try again.'};
      }

      if (!currentUserDoc.exists) {
        return {'success': false, 'error': 'Current user not found'};
      }

      if (!targetUserDoc.exists) {
        return {'success': false, 'error': 'Target user not found'};
      }

      final currentUserData = currentUserDoc.data() as Map<String, dynamic>? ?? {};
      final targetUserData = targetUserDoc.data() as Map<String, dynamic>? ?? {};

      final currentUsername = _safeGetString(currentUserData, 'username', 'Current User');
      final currentEmail = _safeGetString(currentUserData, 'email', '');
      final targetUsername = _safeGetString(targetUserData, 'username', 'Unknown User');
      final targetEmail = _safeGetString(targetUserData, 'email', '');

      if (safeCurrentUserId == safeTargetUserId) {
        return {'success': false, 'error': 'Cannot start chat with yourself'};
      }

      // Create conversation document
      final conversationData = {
        'id': conversationId,
        'participants': [safeCurrentUserId, safeTargetUserId],
        'participantNames': [currentUsername, targetUsername],
        'participantEmails': [currentEmail, targetEmail],
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'lastMessage': 'Chat started',
        'lastMessageTime': FieldValue.serverTimestamp(),
        'lastMessageSender': safeCurrentUserId,
        'lastMessageSenderName': currentUsername,
        'type': 'private',
        'createdBy': safeCurrentUserId,
        'unreadCount': {
          safeCurrentUserId: 0,
          safeTargetUserId: 1,
        },
        'isActive': true,
      };

      // Save conversation to database
      await _firestore.collection('conversations').doc(conversationId).set(conversationData);

      // Create initial welcome message
      await _firestore.collection('messages').add({
        'senderId': 'system',
        'senderName': 'System',
        'message': 'Chat created. Start chatting!',
        'conversationId': conversationId,
        'timestamp': FieldValue.serverTimestamp(),
        'readBy': [safeCurrentUserId],
        'type': 'system',
        'status': 'delivered',
      });

      print('✅ Private chat created successfully: $conversationId');
      return {
        'success': true,
        'conversationId': conversationId,
        'conversationName': targetUsername,
        'message': 'Private chat created successfully with $targetUsername',
        'alreadyExists': false
      };
    } catch (e) {
      final errorMessage = _safeString(e, defaultValue: 'Unknown error');
      print('❌ Create private chat error: $errorMessage');
      return {'success': false, 'error': 'Failed to create chat: $errorMessage'};
    }
  }

  // FIXED: Get private conversations with proper error handling and index fallback
  static Future<List<Map<String, dynamic>>> getPrivateConversations(String userId) async {
    try {
      await initialize();

      final safeUserId = _safeString(userId);

      print('🔍 Fetching private conversations for user: $safeUserId');

      // Try the optimized query first (requires index)
      try {
        final conversationsQuery = await _firestore
            .collection('conversations')
            .where('participants', arrayContains: safeUserId)
            .where('type', isEqualTo: 'private')
            .orderBy('lastMessageTime', descending: true)
            .get();

        print('🔒 Found ${conversationsQuery.docs.length} private conversations');

        final conversations = <Map<String, dynamic>>[];

        for (final doc in conversationsQuery.docs) {
          final data = doc.data();

          final participants = List<String>.from(data['participants'] ?? []);
          final participantNames = List<String>.from(data['participantNames'] ?? []);
          final participantEmails = List<String>.from(data['participantEmails'] ?? []);
          final unreadCount = Map<String, dynamic>.from(data['unreadCount'] ?? {});

          String conversationName = 'Unknown User';
          String otherUserEmail = '';
          String otherUserId = '';

          // Find the other user in the conversation
          for (int i = 0; i < participants.length; i++) {
            if (participants[i] != safeUserId) {
              conversationName = participantNames.isNotEmpty && i < participantNames.length
                  ? participantNames[i]
                  : 'Unknown User';
              otherUserId = participants[i];
              if (i < participantEmails.length) {
                otherUserEmail = participantEmails[i];
              }
              break;
            }
          }

          // If we couldn't find a name, try to get it from Firestore
          // In the getPrivateConversations method, replace these lines:
          if (conversationName == 'Unknown User' && otherUserId.isNotEmpty) {
            try {
              final otherUserDoc = await _firestore.collection('users').doc(otherUserId).get();
              if (otherUserDoc.exists) {
                final otherUserData = otherUserDoc.data() as Map<String, dynamic>?;
                // FIX: Add null check before accessing the map
                if (otherUserData != null) {
                  conversationName = _safeGetString(otherUserData, 'username', 'Unknown User');
                  otherUserEmail = _safeGetString(otherUserData, 'email', '');
                }
              }
            } catch (e) {
              print('⚠️ Error fetching user data for $otherUserId: $e');
            }
          }

          final userUnreadCount = (unreadCount[safeUserId] as int?) ?? 0;
          final lastMessage = _safeGetString(data, 'lastMessage', 'Start a conversation');
          final lastMessageTime = data['lastMessageTime']?.toDate() ?? data['createdAt']?.toDate() ?? DateTime.now();
          final lastMessageSender = _safeGetString(data, 'lastMessageSender');

          final conversation = {
            'id': doc.id,
            'name': conversationName,
            'email': otherUserEmail,
            'otherUserId': otherUserId,
            'status': lastMessage,
            'unread': userUnreadCount,
            'lastMessageTime': lastMessageTime,
            'lastMessageSender': lastMessageSender,
            'type': 'private',
            'participants': participants,
            'createdAt': data['createdAt']?.toDate(),
          };

          conversations.add(conversation);
        }

        print('📨 Loaded ${conversations.length} private conversations for user: $safeUserId');
        return conversations;

      } catch (indexError) {
        // If index is not ready, use fallback query
        if (indexError.toString().contains('index') || indexError.toString().contains('failed-precondition')) {
          print('⚠️ Index not ready, using fallback query...');
          return await _getPrivateConversationsFallback(safeUserId);
        } else {
          rethrow;
        }
      }

    } catch (e) {
      print('❌ Get private conversations error: ${_safeString(e)}');

      // Provide detailed error information
      if (e.toString().contains('PERMISSION_DENIED')) {
        print('🔧 Firestore permission denied. Check your Firestore rules.');
      } else if (e.toString().contains('NOT_FOUND')) {
        print('🔧 Collection not found. Make sure conversations collection exists.');
      }

      return [];
    }
  }

  // Fallback method without complex ordering
  static Future<List<Map<String, dynamic>>> _getPrivateConversationsFallback(String userId) async {
    try {
      print('🔄 Using fallback query for conversations...');

      // Simple query without ordering that doesn't require composite index
      final conversationsQuery = await _firestore
          .collection('conversations')
          .where('participants', arrayContains: userId)
          .where('type', isEqualTo: 'private')
          .get();

      final conversations = <Map<String, dynamic>>[];

      for (final doc in conversationsQuery.docs) {
        final data = doc.data();

        final participants = List<String>.from(data['participants'] ?? []);
        final participantNames = List<String>.from(data['participantNames'] ?? []);
        final participantEmails = List<String>.from(data['participantEmails'] ?? []);
        final unreadCount = Map<String, dynamic>.from(data['unreadCount'] ?? {});

        String conversationName = 'Unknown User';
        String otherUserEmail = '';
        String otherUserId = '';

        for (int i = 0; i < participants.length; i++) {
          if (participants[i] != userId) {
            conversationName = participantNames.isNotEmpty && i < participantNames.length
                ? participantNames[i]
                : 'Unknown User';
            otherUserId = participants[i];
            if (i < participantEmails.length) {
              otherUserEmail = participantEmails[i];
            }
            break;
          }
        }

        final userUnreadCount = (unreadCount[userId] as int?) ?? 0;
        final lastMessage = _safeGetString(data, 'lastMessage', 'Start a conversation');
        final lastMessageTime = data['lastMessageTime']?.toDate() ?? data['createdAt']?.toDate() ?? DateTime.now();
        final lastMessageSender = _safeGetString(data, 'lastMessageSender');

        conversations.add({
          'id': doc.id,
          'name': conversationName,
          'email': otherUserEmail,
          'otherUserId': otherUserId,
          'status': lastMessage,
          'unread': userUnreadCount,
          'lastMessageTime': lastMessageTime,
          'lastMessageSender': lastMessageSender,
          'type': 'private',
          'participants': participants,
          'createdAt': data['createdAt']?.toDate(),
        });
      }

      // Sort manually by lastMessageTime
      conversations.sort((a, b) {
        final timeA = a['lastMessageTime'] ?? DateTime(0);
        final timeB = b['lastMessageTime'] ?? DateTime(0);
        return timeB.compareTo(timeA); // Descending order
      });

      print('📨 Fallback loaded ${conversations.length} private conversations');
      return conversations;

    } catch (e) {
      print('❌ Fallback query also failed: $e');
      return [];
    }
  }

  // Enhanced real-time conversations stream
  static Stream<List<Map<String, dynamic>>> getConversationsStream(String userId) {
    final safeUserId = _safeString(userId);

    print('🎯 Setting up real-time conversations stream for user: $safeUserId');

    return _firestore
        .collection('conversations')
        .where('participants', arrayContains: safeUserId)
        .where('type', isEqualTo: 'private')
        .orderBy('lastMessageTime', descending: true)
        .snapshots()
        .asyncMap((snapshot) async {
      final conversations = <Map<String, dynamic>>[];

      for (final doc in snapshot.docs) {
        final data = doc.data();

        final participants = List<String>.from(data['participants'] ?? []);
        final participantNames = List<String>.from(data['participantNames'] ?? []);
        final participantEmails = List<String>.from(data['participantEmails'] ?? []);
        final unreadCount = Map<String, dynamic>.from(data['unreadCount'] ?? {});

        String conversationName = 'Unknown User';
        String otherUserEmail = '';
        String otherUserId = '';

        for (int i = 0; i < participants.length; i++) {
          if (participants[i] != safeUserId) {
            conversationName = participantNames[i];
            otherUserId = participants[i];
            if (i < participantEmails.length) {
              otherUserEmail = participantEmails[i];
            }
            break;
          }
        }

        final userUnreadCount = (unreadCount[safeUserId] as int?) ?? 0;
        final lastMessage = _safeGetString(data, 'lastMessage', 'Start a conversation');
        final lastMessageTime = data['lastMessageTime']?.toDate() ?? data['createdAt']?.toDate() ?? DateTime.now();
        final lastMessageSender = _safeGetString(data, 'lastMessageSender');

        conversations.add({
          'id': doc.id,
          'name': conversationName,
          'email': otherUserEmail,
          'otherUserId': otherUserId,
          'status': lastMessage,
          'unread': userUnreadCount,
          'lastMessageTime': lastMessageTime,
          'lastMessageSender': lastMessageSender,
          'type': 'private',
          'participants': participants,
          'createdAt': data['createdAt']?.toDate(),
        });
      }

      // Add general conversations
      final generalConversations = await getConversations();
      return [...conversations, ...generalConversations];
    }).handleError((error) {
      print('❌ Error in conversations stream: ${_safeString(error)}');

      // If index error, use fallback
      if (error.toString().contains('index') || error.toString().contains('failed-precondition')) {
        print('⚠️ Stream index not ready, using fallback for conversations stream');
        return _getPrivateConversationsFallback(safeUserId);
      }

      throw error;
    });
  }

  static Future<List<Map<String, dynamic>>> getAllConversations(String userId) async {
    try {
      print('🔄 Getting all conversations for user: $userId');

      final privateConversations = await getPrivateConversations(userId);
      final generalConversations = await getConversations();

      print('📊 Private: ${privateConversations.length}, General: ${generalConversations.length}');

      return [...privateConversations, ...generalConversations];
    } catch (e) {
      print('❌ Get all conversations error: ${_safeString(e)}');

      // Return at least general conversations if private ones fail
      final generalConversations = await getConversations();
      return generalConversations;
    }
  }

  // Enhanced real-time messages stream
  static Stream<List<Map<String, dynamic>>> getMessagesStream(String conversationId) {
    final safeConversationId = _safeString(conversationId);

    print('🎯 Setting up real-time messages stream for: $safeConversationId');

    return _firestore
        .collection('messages')
        .where('conversationId', isEqualTo: safeConversationId)
        .orderBy('timestamp', descending: false)
        .snapshots()
        .map((snapshot) {
      final messages = <Map<String, dynamic>>[];

      for (final doc in snapshot.docs) {
        final data = doc.data();
        final message = <String, dynamic>{
          'id': _safeString(doc.id),
          'senderId': _safeGetString(data, 'senderId'),
          'senderName': _safeGetString(data, 'senderName'),
          'text': _safeGetString(data, 'message'),
          'timestamp': data['timestamp']?.toDate() ?? DateTime.now(),
          'type': _safeGetString(data, 'type', 'text'),
          'conversationId': _safeGetString(data, 'conversationId'),
          'fileUrl': _safeGetString(data, 'fileUrl'),
          'fileName': _safeGetString(data, 'fileName'),
        };
        messages.add(message);
      }

      print('🔄 Real-time update: ${messages.length} messages in conversation: $safeConversationId');
      return messages;
    }).handleError((error) {
      print('❌ Error in message stream: ${_safeString(error)}');

      // Don't return empty list on error, let the stream rebuild
      throw error;
    });
  }

  // Update the saveMessage method to ensure real-time updates
  static Future<Map<String, dynamic>> saveMessage(
      String conversationId, String senderId, String senderName, String message) async {
    try {
      await initialize();

      final safeConversationId = _safeString(conversationId);
      final safeSenderId = _safeString(senderId);
      final safeSenderName = _safeString(senderName);
      final safeMessage = _safeString(message).trim();

      if (safeMessage.isEmpty) {
        return {'success': false, 'error': 'Message cannot be empty'};
      }

      if (safeSenderId.isEmpty) {
        return {'success': false, 'error': 'Sender ID is required'};
      }

      final messageData = <String, dynamic>{
        'senderId': safeSenderId,
        'senderName': safeSenderName,
        'message': safeMessage,
        'conversationId': safeConversationId,
        'timestamp': FieldValue.serverTimestamp(),
        'readBy': [safeSenderId],
        'type': 'text',
        'status': 'delivered',
      };

      // Use batch write to ensure both message and conversation update happen together
      final batch = _firestore.batch();

      // Add message
      final messageRef = _firestore.collection('messages').doc();
      batch.set(messageRef, messageData);

      // Update conversation last message
      final conversationRef = _firestore.collection('conversations').doc(safeConversationId);
      batch.update(conversationRef, {
        'lastMessage': safeMessage,
        'lastMessageTime': FieldValue.serverTimestamp(),
        'lastMessageSender': safeSenderId,
        'lastMessageSenderName': safeSenderName,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      await batch.commit();

      print('✅ Message saved and conversation updated: $safeConversationId');

      return {
        'success': true,
        'messageId': messageRef.id,
        'timestamp': DateTime.now().toIso8601String(),
      };
    } catch (e) {
      final errorMessage = _safeString(e, defaultValue: 'Unknown error');
      print('❌ Save message error: $errorMessage');
      return {'success': false, 'error': 'Failed to save message: $errorMessage'};
    }
  }

  // Mark messages as read
  static Future<void> markMessagesAsRead(String conversationId, String userId) async {
    try {
      final safeConversationId = _safeString(conversationId);
      final safeUserId = _safeString(userId);

      print('📖 Marking messages as read for user: $safeUserId in conversation: $safeConversationId');

      final unreadMessagesQuery = await _firestore
          .collection('messages')
          .where('conversationId', isEqualTo: safeConversationId)
          .where('senderId', isNotEqualTo: safeUserId)
          .get();

      final batch = _firestore.batch();
      int markedAsReadCount = 0;

      for (final doc in unreadMessagesQuery.docs) {
        final data = doc.data();
        final readBy = List<String>.from(data['readBy'] ?? []);

        if (!readBy.contains(safeUserId)) {
          batch.update(doc.reference, {
            'readBy': FieldValue.arrayUnion([safeUserId])
          });
          markedAsReadCount++;
        }
      }

      if (markedAsReadCount > 0) {
        await batch.commit();
        print('✅ Marked $markedAsReadCount messages as read for user: $safeUserId');
      } else {
        print('ℹ️ No unread messages found to mark as read');
      }

      final conversationRef = _firestore.collection('conversations').doc(safeConversationId);
      final conversationDoc = await conversationRef.get();

      if (conversationDoc.exists) {
        final data = conversationDoc.data()!;
        final unreadCount = Map<String, dynamic>.from(data['unreadCount'] ?? {});
        unreadCount[safeUserId] = 0;

        await conversationRef.update({
          'unreadCount': unreadCount,
          'updatedAt': FieldValue.serverTimestamp(),
        });

        print('🔄 Reset unread count to 0 for user: $safeUserId in conversation: $safeConversationId');
      }

    } catch (e) {
      print('❌ Mark messages as read error: $e');
    }
  }

  // Get messages for a conversation
  static Future<List<Map<String, dynamic>>> getMessages(String conversationId) async {
    try {
      await initialize();

      final safeConversationId = _safeString(conversationId);

      final messagesQuery = await _firestore
          .collection('messages')
          .where('conversationId', isEqualTo: safeConversationId)
          .orderBy('timestamp', descending: false)
          .get();

      final messages = <Map<String, dynamic>>[];

      for (final doc in messagesQuery.docs) {
        final data = doc.data();
        final message = <String, dynamic>{
          'id': _safeString(doc.id),
          'senderId': _safeGetString(data, 'senderId'),
          'senderName': _safeGetString(data, 'senderName'),
          'text': _safeGetString(data, 'message'),
          'timestamp': data['timestamp']?.toDate() ?? DateTime.now(),
          'type': _safeGetString(data, 'type', 'text'),
          'conversationId': _safeGetString(data, 'conversationId'),
          'fileUrl': _safeGetString(data, 'fileUrl'),
          'fileName': _safeGetString(data, 'fileName'),
        };
        messages.add(message);
      }

      print('📨 Loaded ${messages.length} messages for conversation: $safeConversationId');
      return messages;
    } catch (e) {
      print('❌ Get messages error: ${_safeString(e)}');
      return [];
    }
  }

  // Get general conversations
  static Future<List<Map<String, dynamic>>> getConversations() async {
    return [
      {
        'id': 'general_chat',
        'name': 'General Chat',
        'status': 'Welcome to the chat app',
        'unread': 0,
        'type': 'general',
        'lastMessageTime': DateTime.now(),
      },
      {
        'id': 'random_chat',
        'name': 'Random Chat',
        'status': 'Share your thoughts',
        'unread': 0,
        'type': 'general',
        'lastMessageTime': DateTime.now(),
      },
    ];
  }

  // Helper method to generate consistent conversation ID
  static String _generateConversationId(String userId1, String userId2) {
    final sortedIds = [userId1, userId2]..sort();
    return 'private_chat_${sortedIds[0]}_${sortedIds[1]}';
  }

  // Safe result checking methods
  static bool isSuccess(Map<String, dynamic> result) {
    return _safeGetBool(result, 'success');
  }

  static String getErrorMessage(Map<String, dynamic> result) {
    return _safeGetString(result, 'error', 'Unknown error occurred');
  }

  static String getSuccessMessage(Map<String, dynamic> result) {
    return _safeGetString(result, 'message', 'Operation completed successfully');
  }

  // Google Sign-In methods
  static Future<Map<String, dynamic>> signInWithGoogle() async {
    try {
      await initialize();
      final googleSignIn = _getGoogleSignIn();
      final googleUser = await googleSignIn.signIn();

      if (googleUser == null) {
        return {'success': false, 'error': 'Google sign-in cancelled'};
      }

      final googleAuth = await googleUser.authentication;
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      User? user;
      try {
        final userCredential = await _auth.signInWithCredential(credential);
        user = userCredential.user;
      } catch (authError) {
        final errorString = authError.toString();
        if (errorString.contains("List<Object?>") && errorString.contains("PigeonUserDetails")) {
          print('🔄 BYPASSING PigeonUserDetails error during Google sign-in');
          user = _auth.currentUser;
          if (user != null && user.uid.isNotEmpty) {
            print('✅ Google Sign-In SUCCEEDED despite PigeonUserDetails error! User: ${user.uid}');
          } else {
            return {'success': false, 'error': 'Google sign-in failed'};
          }
        } else {
          rethrow;
        }
      }

      if (user == null) {
        return {'success': false, 'error': 'Google sign-in failed'};
      }

      final userDoc = await _firestore.collection('users').doc(user.uid).get();

      if (!userDoc.exists) {
        final userData = {
          'username': user.displayName ?? user.email?.split('@')[0] ?? 'Google User',
          'email': user.email ?? '',
          'uid': user.uid,
          'provider': 'google',
          'photoUrl': user.photoURL,
          'createdAt': FieldValue.serverTimestamp(),
          'lastLogin': FieldValue.serverTimestamp(),
          'isActive': true,
          'loginCount': 1,
          'lastUpdated': FieldValue.serverTimestamp(),
        };

        await _firestore.collection('users').doc(user.uid).set(userData);
        _currentFirestoreUserData = userData;
      } else {
        await _firestore.collection('users').doc(user.uid).update({
          'lastLogin': FieldValue.serverTimestamp(),
          'loginCount': FieldValue.increment(1),
          'isActive': true,
        });
        _currentFirestoreUserData = userDoc.data() as Map<String, dynamic>?;
      }

      _currentFirestoreUserId = user.uid;

      return {'success': true, 'message': 'Google sign-in successful'};
    } catch (e) {
      final errorMessage = _safeString(e, defaultValue: 'Unknown error');
      print('Google Sign-In error: $errorMessage');

      if (errorMessage.contains('cancelled') || errorMessage.contains('canceled')) {
        return {'success': false, 'error': 'Google sign-in cancelled'};
      }

      return {
        'success': false,
        'error': 'Google sign-in failed: $errorMessage'
      };
    }
  }
}