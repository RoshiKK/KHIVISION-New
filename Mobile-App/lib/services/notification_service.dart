import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:incident_reporting_app/firebase_options.dart';
import 'package:incident_reporting_app/services/auth_service.dart';
import 'package:incident_reporting_app/constants/route_names.dart';
import 'package:incident_reporting_app/services/navigation_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'dart:async';
import 'dart:convert';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  print("Handling a background message: ${message.messageId}");
}

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  factory NotificationService() => _instance;

  NotificationService._internal();

  final FirebaseMessaging _firebaseMessaging = FirebaseMessaging.instance;

  // ── Global FCM message stream — screens subscribe to this for real-time UI updates ──
  static final StreamController<Map<String, dynamic>> _messageStreamController =
      StreamController<Map<String, dynamic>>.broadcast();

  /// Stream that any screen can listen to for immediate FCM-triggered refreshes.
  static Stream<Map<String, dynamic>> get onFcmMessage =>
      _messageStreamController.stream;

  // ── Channel ID must match what backend sends (android.notification.channelId) ──
  static const String _channelId   = 'khivision_alerts';
  static const String _channelName = 'KHIVISION Alerts';
  static const String _channelDesc = 'Emergency and incident notifications.';

  Future<void> initialize() async {
    // ── Local-notifications setup ─────────────────────────────────────────────
    const AndroidInitializationSettings initAndroid =
        AndroidInitializationSettings('@mipmap/launcher_icon');

    await flutterLocalNotificationsPlugin.initialize(
      settings: const InitializationSettings(android: initAndroid),
      onDidReceiveNotificationResponse: (NotificationResponse response) {
        if (response.payload != null) {
          try {
            final data = jsonDecode(response.payload!);
            _handleNotificationTap(data);
          } catch (e) {
            print('Error decoding notification payload: $e');
          }
        }
      },
    );

    // ── Create the Android channel ────────────────────────────────────────────
    // CRITICAL: 'khivision_alerts' must match what backend sends as channelId.
    const AndroidNotificationChannel channel = AndroidNotificationChannel(
      _channelId,
      _channelName,
      description: _channelDesc,
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
    );

    await flutterLocalNotificationsPlugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);

    // Request Android 13+ POST_NOTIFICATIONS runtime permission
    await flutterLocalNotificationsPlugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();

    // ── Request FCM permission (iOS + Android 13+) ────────────────────────────
    final NotificationSettings settings =
        await _firebaseMessaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );

    print('FCM auth status: ${settings.authorizationStatus}');

    if (settings.authorizationStatus == AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional) {
      print('✅ Notification permission granted');

      // Make FCM show heads-up banners while app is in the foreground
      await FirebaseMessaging.instance
          .setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );

      // Fetch token and send to backend
      await _fetchAndSaveToken();

      // Re-send whenever the token rotates
      _firebaseMessaging.onTokenRefresh.listen((newToken) {
        print('🔄 FCM token refreshed');
        _saveTokenToBackend(newToken);
      });

      // ── Foreground messages ───────────────────────────────────────────────
      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        print('📬 Foreground FCM received: ${message.notification?.title}');

        // Use notification block if present; fall back to data fields.
        final String title =
            message.notification?.title ?? message.data['title'] ?? 'KHIVISION';
        final String body =
            message.notification?.body ?? message.data['body'] ?? '';

        // Always show a local notification for foreground messages.
        flutterLocalNotificationsPlugin.show(
          id: message.hashCode,
          title: title,
          body: body,
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(
              _channelId,
              _channelName,
              channelDescription: _channelDesc,
              icon: '@mipmap/launcher_icon',
              importance: Importance.max,
              priority: Priority.high,
              playSound: true,
              enableVibration: true,
            ),
          ),
          payload: jsonEncode(message.data),
        );

        // 🔔 Broadcast to all listening screens so they can refresh immediately
        _messageStreamController.add({
          ...message.data,
          'title': title,
          'body': body,
        });
      });

      // ── Background message handler ────────────────────────────────────────
      FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

      // ── App opened from background via tap ───────────────────────────────
      FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
        print('🔔 onMessageOpenedApp: ${message.data}');
        _handleNotificationTap(message.data);
      });

      // ── App launched from terminated state via tap ───────────────────────
      final RemoteMessage? initialMessage =
          await FirebaseMessaging.instance.getInitialMessage();
      if (initialMessage != null) {
        print('🚀 App cold-started via notification tap');
        Future.delayed(const Duration(seconds: 1), () {
          _handleNotificationTap(initialMessage.data);
        });
      }
    } else {
      print('❌ Notification permission denied');
    }
  }

  /// Call this immediately after a successful login so the backend always has
  /// the latest FCM token linked to the authenticated user.
  Future<void> sendTokenAfterLogin() async {
    await _fetchAndSaveToken();
  }

  Future<void> _fetchAndSaveToken() async {
    try {
      final String? token = await _firebaseMessaging.getToken();
      print('📱 FCM Token: $token');
      if (token != null) {
        await _saveTokenToBackend(token);
      }
    } catch (e) {
      print('❌ Error fetching FCM token: $e');
    }
  }

  void _handleNotificationTap(Map<String, dynamic> data) async {
    print('Handling notification tap: $data');
    if (!data.containsKey('type')) return;

    final String type = data['type'] ?? '';

    final storedResult = await AuthService.getStoredUser();
    if (!storedResult['success']) return;
    final String role = storedResult['data']['role'] ?? '';

    if (type == 'new_incident') {
      if (role == 'admin') {
        NavigationService.navigateWithReplacement(RouteNames.adminDashboard);
      } else if (role == 'department') {
        NavigationService.navigateWithReplacement(RouteNames.departmentScreen);
      } else if (role == 'superadmin') {
        NavigationService.navigateWithReplacement(RouteNames.superAdminScreen);
      }
    } else if (type == 'driver_assignment') {
      if (role == 'driver') {
        NavigationService.navigateWithReplacement(RouteNames.driverScreen);
      }
    } else if (type == 'status_update') {
      if (role == 'citizen') {
        NavigationService.navigateWithReplacement(RouteNames.citizenDashboard);
      } else if (role == 'driver') {
        NavigationService.navigateWithReplacement(RouteNames.driverScreen);
      } else if (role == 'department') {
        NavigationService.navigateWithReplacement(RouteNames.departmentScreen);
      }
    } else if (type == 'hospital_request') {
      if (role == 'hospital') {
        NavigationService.navigateWithReplacement(RouteNames.hospitalScreen);
      }
    } else if (type == 'hospital_response' || data['response'] != null) {
      if (role == 'driver') {
        NavigationService.navigateWithReplacement(RouteNames.driverScreen);
      }
    }
  }

  Future<void> _saveTokenToBackend(String token) async {
    final bool loggedIn = await AuthService.hasToken();
    if (loggedIn) {
      try {
        await AuthService.updateDetails({'fcmToken': token});
        print('✅ FCM token saved to backend');
      } catch (e) {
        print('❌ Error saving FCM token: $e');
      }
    } else {
      // Token will be sent once user logs in via sendTokenAfterLogin().
      print('ℹ️ FCM token obtained but user not logged in — will resend after login');
    }
  }
}

