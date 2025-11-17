import 'package:flutter/material.dart';
import 'services/firebase_service.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'firebase_options.dart';
import 'services/notification_service.dart';
import 'chatApp/login_page.dart';
import 'chatApp/conversations.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Firebase initialization - only once
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );

    // Initialize simple notification service
    await NotificationService.initialize();

    // Test Firestore connection
    await _testFirestoreConnection();

    print('✅ Firebase initialized successfully for chatappsujal');
  } catch (e) {
    // If Firebase is already initialized, ignore the error
    if (e.toString().contains('duplicate-app')) {
      print('ℹ️ Firebase already initialized, continuing...');
      // Test Firestore connection even if app was already initialized
      await _testFirestoreConnection();
    } else {
      print('❌ Firebase initialization error: $e');
    }
  }

  // FirebaseService initialization
  try {
    await FirebaseService.initialize();
    print('✅ FirebaseService initialized successfully');
  } catch (e) {
    print('❌ FirebaseService initialization error: $e');
  }

  runApp(const MyApp());
}

// Test Firestore connection (keep the same as before)
Future<void> _testFirestoreConnection() async {
  try {
    print('🔧 Testing Firestore connection...');

    // Try to write a test document
    await FirebaseFirestore.instance
        .collection('test_connection')
        .doc('firebase_setup')
        .set({
      'status': 'connected',
      'timestamp': FieldValue.serverTimestamp(),
      'project': 'sujaldai-688a6',
    });

    // Try to read it back
    final doc = await FirebaseFirestore.instance
        .collection('test_connection')
        .doc('firebase_setup')
        .get();

    if (doc.exists) {
      print('✅ Firestore connection test: SUCCESS');
      print('📊 Database: ${FirebaseFirestore.instance.app.options.projectId}');
    } else {
      print('❌ Firestore connection test: Document not found');
    }
  } catch (e) {
    print('❌ Firestore connection test FAILED: $e');

    // Provide helpful error information
    if (e.toString().contains('NOT_FOUND')) {
      print('''
🔧 DATABASE SETUP REQUIRED:
1. Go to: https://console.firebase.google.com/project/sujaldai-688a6/firestore
2. Click "Create Database" 
3. Choose "Start in test mode"
4. Select your preferred location
5. Use the default database name
6. Update Firestore rules to:
   
   rules_version = '2';
   service cloud.firestore {
     match /databases/{database}/documents {
       match /{document=**} {
         allow read, write: if true;
       }
     }
   }
''');
    } else if (e.toString().contains('PERMISSION_DENIED')) {
      print('''
🔧 FIREBASE RULES ISSUE:
1. Go to: https://console.firebase.google.com/project/sujaldai-688a6/firestore/rules
2. Replace rules with:
   
   rules_version = '2';
   service cloud.firestore {
     match /databases/{database}/documents {
       match /{document=**} {
         allow read, write: if true;
       }
     }
   }
3. Click "Publish"
''');
    }
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ChatApp Sujal',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
      ),
      home: const AuthWrapper(),
    );
  }
}

class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  bool _isCheckingAuth = true;
  bool _isLoggedIn = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _checkAuthStatus();
  }

  Future<void> _checkAuthStatus() async {
    try {
      print('🔍 Checking authentication status for chatappsujal...');

      // Use a simpler approach to check auth status
      final currentUser = FirebaseService.getCurrentUser();
      bool isAuthenticated = currentUser != null && currentUser.uid.isNotEmpty;

      if (isAuthenticated) {
        print('✅ User is authenticated: ${currentUser.uid}');
        // Save user notification preferences
        await NotificationService.saveUserToken(currentUser.uid);
      } else {
        print('ℹ️ User is not authenticated');
        // Try the service method as fallback
        try {
          isAuthenticated = await FirebaseService.isUserAuthenticated();
          print('🔧 Service auth check: $isAuthenticated');
        } catch (e) {
          print('⚠️ Service auth check failed: $e');
        }
      }

      if (mounted) {
        setState(() {
          _isLoggedIn = isAuthenticated;
          _isCheckingAuth = false;
        });
      }
    } catch (e) {
      print('❌ Error checking auth status: $e');
      if (mounted) {
        setState(() {
          _isLoggedIn = false;
          _isCheckingAuth = false;
          _errorMessage = 'Authentication check failed';
        });
      }
    }
  }

  void _retryAuthCheck() {
    setState(() {
      _isCheckingAuth = true;
      _errorMessage = null;
    });
    _checkAuthStatus();
  }

  void _continueToLogin() {
    setState(() {
      _isLoggedIn = false;
      _isCheckingAuth = false;
      _errorMessage = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_isCheckingAuth) {
      return Scaffold(
        backgroundColor: Colors.white,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 20),
              Text(
                'Checking authentication...',
                style: TextStyle(
                  fontSize: 16,
                  color: Colors.grey[600],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Testing Firestore connection...',
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.grey[500],
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_errorMessage != null) {
      return Scaffold(
        backgroundColor: Colors.white,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.error_outline,
                size: 64,
                color: Colors.red[400],
              ),
              const SizedBox(height: 20),
              Text(
                'Authentication Error',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey[800],
                ),
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 40),
                child: Text(
                  _errorMessage!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    color: Colors.grey[600],
                  ),
                ),
              ),
              const SizedBox(height: 30),
              ElevatedButton(
                onPressed: _retryAuthCheck,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Retry Authentication Check'),
              ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: _continueToLogin,
                child: const Text('Continue to Login Page'),
              ),
            ],
          ),
        ),
      );
    }

    return _isLoggedIn ? const Conversation() : const LoginPage();
  }
}