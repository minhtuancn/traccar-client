import 'package:firebase_messaging/firebase_messaging.dart';

class PushService {
  static Future<void> init() async {
    // Preserve the existing visible notification permission flow. Legacy
    // FCM command strings and token registration remain disabled until an
    // authenticated, scoped and replay-protected control plane is available.
    await FirebaseMessaging.instance.requestPermission();
  }

  static Future<void> refreshRegistration() async {
    // No token sent to a user-configurable GPS ingestion URL.
  }
}
