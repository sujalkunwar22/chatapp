import 'package:cloud_firestore/cloud_firestore.dart';

class NotificationService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Initialize notifications (simplified)
  static Future<void> initialize() async {
    print('🔔 Notification service initialized');
  }

  // Save user token (placeholder for FCM)
  static Future<void> saveUserToken(String userId) async {
    try {
      await _firestore.collection('users').doc(userId).update({
        'notificationEnabled': true,
        'lastActive': FieldValue.serverTimestamp(),
      });
      print('✅ User notification preferences saved: $userId');
    } catch (e) {
      print('❌ Error saving user token: $e');
    }
  }

  // Send in-app notification to recipient
  static Future<void> sendMessageNotification({
    required String recipientId,
    required String senderId,
    required String senderName,
    required String conversationId,
    required String conversationName,
    required String message,
  }) async {
    try {
      // Create notification in Firestore (for in-app notifications)
      await _firestore.collection('notifications').add({
        'recipientId': recipientId,
        'senderId': senderId,
        'senderName': senderName,
        'conversationId': conversationId,
        'conversationName': conversationName,
        'message': message.length > 50 ? '${message.substring(0, 50)}...' : message,
        'timestamp': FieldValue.serverTimestamp(),
        'read': false,
        'type': 'new_message',
      });

      print('📲 In-app notification sent to recipient: $recipientId');
    } catch (e) {
      print('❌ Error sending in-app notification: $e');
    }
  }

  // Listen for new message notifications
  static Stream<QuerySnapshot> getNotificationsStream(String userId) {
    return _firestore
        .collection('notifications')
        .where('recipientId', isEqualTo: userId)
        .where('read', isEqualTo: false)
        .orderBy('timestamp', descending: true)
        .snapshots();
  }

  // Mark notification as read
  static Future<void> markNotificationAsRead(String notificationId) async {
    try {
      await _firestore.collection('notifications').doc(notificationId).update({
        'read': true,
        'readAt': FieldValue.serverTimestamp(),
      });
      print('✅ Notification marked as read: $notificationId');
    } catch (e) {
      print('❌ Error marking notification as read: $e');
    }
  }

  // Mark all notifications as read for a conversation
  static Future<void> markConversationNotificationsAsRead(String userId, String conversationId) async {
    try {
      final notifications = await _firestore
          .collection('notifications')
          .where('recipientId', isEqualTo: userId)
          .where('conversationId', isEqualTo: conversationId)
          .where('read', isEqualTo: false)
          .get();

      final batch = _firestore.batch();
      for (final doc in notifications.docs) {
        batch.update(doc.reference, {
          'read': true,
          'readAt': FieldValue.serverTimestamp(),
        });
      }

      if (notifications.docs.isNotEmpty) {
        await batch.commit();
        print('✅ Marked ${notifications.docs.length} notifications as read for conversation: $conversationId');
      }
    } catch (e) {
      print('❌ Error marking conversation notifications as read: $e');
    }
  }

  // Get unread notification count
  static Stream<int> getUnreadNotificationCount(String userId) {
    return _firestore
        .collection('notifications')
        .where('recipientId', isEqualTo: userId)
        .where('read', isEqualTo: false)
        .snapshots()
        .map((snapshot) => snapshot.docs.length);
  }
}