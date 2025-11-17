// import 'package:mongo_dart/mongo_dart.dart';
// import 'package:bcrypt/bcrypt.dart';
//
// class MongoDBService {
//   static Db? _db;
//   // For web apps, use MongoDB Atlas or create a backend API
//   // static const String _connectionString = 'mongodb://localhost:27017/';
//   static const String _connectionString = 'mongodb+srv://username:password@cluster0.xxxxx.mongodb.net/';
//   static const String _databaseName = 'chatapp';
//
//   static Future<Db> getDatabase() async {
//     try {
//       if (_db == null || !_db!.isConnected) {
//         _db = await Db.create('$_connectionString$_databaseName');
//         await _db!.open();
//       }
//       return _db!;
//     } catch (e) {
//       // Handle database connection error
//       throw Exception('Database connection failed: $e');
//     }
//   }
//
//   static Future<void> closeDatabase() async {
//     if (_db != null && _db!.isConnected) {
//       await _db!.close();
//     }
//   }
//
//   static Future<Map<String, dynamic>> registerUser(String username, String email, String password) async {
//     try {
//       final db = await getDatabase();
//       final usersCollection = db.collection('users');
//
//       // Check if username already exists
//       final existingUsername = await usersCollection.findOne({'username': username});
//       if (existingUsername != null) {
//         return {'success': false, 'error': 'Username already exists'};
//       }
//
//       // Check if email already exists
//       final existingEmail = await usersCollection.findOne({'email': email});
//       if (existingEmail != null) {
//         return {'success': false, 'error': 'Email already exists'};
//       }
//
//       final hashedPassword = BCrypt.hashpw(password, BCrypt.gensalt());
//
//       await usersCollection.insertOne({
//         'username': username,
//         'email': email,
//         'password': hashedPassword,
//         'createdAt': DateTime.now().toIso8601String(),
//       });
//
//       return {'success': true};
//     } catch (e) {
//       return {'success': false, 'error': 'Registration failed: $e'};
//     }
//   }
//
//   static Future<Map<String, dynamic>?> loginUser(String username, String password) async {
//     try {
//       final db = await getDatabase();
//       final usersCollection = db.collection('users');
//
//       final user = await usersCollection.findOne({'username': username});
//
//       if (user == null) {
//         return null; // User not found
//       }
//
//       if (!BCrypt.checkpw(password, user['password'])) {
//         return null; // Invalid password
//       }
//
//       return {
//         'id': user['_id'].toString(),
//         'username': user['username'],
//         'email': user['email'],
//       };
//     } catch (e) {
//       return null;
//     }
//   }
//
//   static Future<void> saveMessage(String conversationId, String senderId, String senderName, String message) async {
//     try {
//       final db = await getDatabase();
//       final messagesCollection = db.collection('messages');
//
//       await messagesCollection.insertOne({
//         'senderId': senderId,
//         'senderName': senderName,
//         'message': message,
//         'conversationId': conversationId,
//         'timestamp': DateTime.now().toIso8601String(),
//       });
//     } catch (e) {
//       // Handle save message error
//       throw Exception('Failed to save message: $e');
//     }
//   }
//
//   static Future<List<Map<String, dynamic>>> getMessages(String conversationId) async {
//     try {
//       final db = await getDatabase();
//       final messagesCollection = db.collection('messages');
//
//       final messages = await messagesCollection
//           .find(where.eq('conversationId', conversationId))
//           .toList();
//
//       return messages.map((msg) => {
//         'id': msg['_id'].toString(),
//         'senderId': msg['senderId'],
//         'senderName': msg['senderName'],
//         'text': msg['message'],
//         'timestamp': msg['timestamp'],
//       }).toList();
//     } catch (e) {
//       return [];
//     }
//   }
//
//   static Future<List<Map<String, dynamic>>> getConversations() async {
//     try {
//       // For now, return some default conversations
//       // In a real app, this would fetch conversations from the database
//       return [
//         {'name': 'General Chat', 'status': 'Welcome to the chat app', 'unread': 0},
//         {'name': 'Random Chat', 'status': 'Share your thoughts', 'unread': 0},
//       ];
//     } catch (e) {
//       return [];
//     }
//   }
// }