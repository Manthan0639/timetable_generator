import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tz;
import 'package:flutter_timezone/flutter_timezone.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter/services.dart' show rootBundle;
import 'package:googleapis_auth/auth_io.dart' as auth;

class NotificationService {
  static final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  static final FlutterLocalNotificationsPlugin _localNotifications = FlutterLocalNotificationsPlugin();

  // The Scopes required for FCM v1
  static const _scopes = ['https://www.googleapis.com/auth/firebase.messaging'];

  static Future<String> _getAccessToken() async {
    try {
      final String response = await rootBundle.loadString('assets/service-account.json');
      final data = jsonDecode(response);
      
      final client = await auth.clientViaServiceAccount(
        auth.ServiceAccountCredentials.fromJson(data),
        _scopes,
      );
      
      final credentials = await auth.obtainAccessCredentialsViaServiceAccount(
        auth.ServiceAccountCredentials.fromJson(data),
        _scopes,
        client,
      );

      client.close();
      return credentials.accessToken.data;
    } catch (e) {
      print("Error getting access token: $e");
      return "";
    }
  }

  static Future<void> initialize() async {
    // Initialize Timezones
    tz.initializeTimeZones();
    try {
      final String timeZoneName = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(timeZoneName));
    } catch (e) {
      print("Could not set local location, defaulting to UTC: $e");
    }
    
    // Request permissions (Android 13+)
    await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    // Initialize local notifications
    const AndroidInitializationSettings initializationSettingsAndroid = AndroidInitializationSettings('@mipmap/ic_launcher');
    const InitializationSettings initializationSettings = InitializationSettings(android: initializationSettingsAndroid);
    
    await _localNotifications.initialize(initializationSettings);

    // Create Notification Channel for Reminders
    const AndroidNotificationChannel lectureChannel = AndroidNotificationChannel(
      'lecture_reminders',
      'Lecture Reminders',
      description: 'Reminders before your next class',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
    );

    // Create Notification Channel for Timetable Updates
    const AndroidNotificationChannel timetableChannel = AndroidNotificationChannel(
      'timetable_channel',
      'Timetable Updates',
      description: 'Notifications when timetable changes',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
    );

    final localNotificationsPlugin = _localNotifications.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await localNotificationsPlugin?.createNotificationChannel(lectureChannel);
    await localNotificationsPlugin?.createNotificationChannel(timetableChannel);

    // Subscribe to timetable updates topic
    await _messaging.subscribeToTopic('timetable_updates');

    // Handle foreground messages from FCM
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      RemoteNotification? notification = message.notification;
      if (notification != null) {
        _localNotifications.show(
          notification.hashCode,
          notification.title,
          notification.body,
          const NotificationDetails(
            android: AndroidNotificationDetails(
              'timetable_channel',
              'Timetable Updates',
              importance: Importance.max,
              priority: Priority.high,
              icon: '@mipmap/ic_launcher',
            ),
          ),
        );
      }
    });

    await saveTokenToDatabase();
  }

  static Future<void> scheduleLectureNotification({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledTime,
  }) async {
    final now = DateTime.now();
    final reminderTime = scheduledTime.subtract(const Duration(minutes: 10));
    
    if (scheduledTime.isBefore(now)) return; // Class already started

    if (reminderTime.isBefore(now)) {
      // If we missed the 10-min mark but class hasn't started, show it NOW
      print("Showing immediate notification for $id: $title");
      await _localNotifications.show(
        id,
        title,
        body,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'lecture_reminders',
            'Lecture Reminders',
            importance: Importance.max,
            priority: Priority.high,
            showWhen: true,
          ),
        ),
      );
    } else {
      // Schedule for the future
      print("Scheduling future notification $id for: $reminderTime");
      await _localNotifications.zonedSchedule(
        id,
        title,
        body,
        tz.TZDateTime.from(reminderTime, tz.local),
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'lecture_reminders',
            'Lecture Reminders',
            importance: Importance.max,
            priority: Priority.high,
            showWhen: true,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
      );
    }
  }

  static Future<void> cancelAllNotifications() async {
    await _localNotifications.cancelAll();
  }

  static Future<void> saveTokenToDatabase() async {
    try {
      String? token = await _messaging.getToken();
      User? user = FirebaseAuth.instance.currentUser;
      if (token != null && user != null) {
        await FirebaseFirestore.instance.collection('users').doc(user.uid).update({
          'fcmToken': token,
        });
      }
    } catch (e) {
      print("Error saving FCM token: $e");
    }
  }

  static Future<void> sendBroadcastNotification({
    required String title,
    required String body,
    String? topic,
  }) async {
    try {
      final token = await _getAccessToken();
      if (token.isEmpty) {
        print("Failed to get access token, cannot send notification");
        return;
      }

      // FCM HTTP v1 Endpoint
      const String projectId = 'project-timetable-c678e';
      const String url = 'https://fcm.googleapis.com/v1/projects/$projectId/messages:send';

      final response = await http.post(
        Uri.parse(url),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({
          'message': {
            'topic': topic ?? 'timetable_updates',
            'notification': {
              'title': title,
              'body': body,
            },
            'android': {
              'priority': 'high',
              'notification': {
                'channel_id': 'timetable_channel',
                'sound': 'default',
              },
            },
          },
        }),
      );

      if (response.statusCode == 200) {
        print("Notification sent successfully via HTTP v1");
      } else {
        print("Failed to send notification: ${response.body}");
      }
    } catch (e) {
      print("Error sending broadcast: $e");
    }
  }

  static Future<void> sendDirectNotification({
    required String recipientToken,
    required String title,
    required String body,
  }) async {
    try {
      final token = await _getAccessToken();
      if (token.isEmpty) return;

      const String projectId = 'project-timetable-c678e';
      const String url = 'https://fcm.googleapis.com/v1/projects/$projectId/messages:send';

      final response = await http.post(
        Uri.parse(url),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({
          'message': {
            'token': recipientToken,
            'notification': {
              'title': title,
              'body': body,
            },
            'android': {
              'priority': 'high',
              'notification': {
                'channel_id': 'timetable_channel',
              },
            },
          },
        }),
      );

      if (response.statusCode != 200) {
        print("Failed to send direct notification: ${response.body}");
      }
    } catch (e) {
      print("Error sending direct notification: $e");
    }
  }
}
