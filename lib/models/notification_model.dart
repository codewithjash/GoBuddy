import 'dart:convert';
import 'dart:io';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart' as jwt;
import 'package:basic_utils/basic_utils.dart' as utils;
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:jose/jose.dart';
import 'package:workmanager/workmanager.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:http/http.dart' as http;
import 'package:pointycastle/export.dart';
import 'package:basic_utils/basic_utils.dart';
import 'dart:typed_data';


FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin = FlutterLocalNotificationsPlugin();

// ✅ Function to fetch booked trips & schedule notification 24 hours before
Future<void> checkTripsAndScheduleNotifications() async {
  FirebaseFirestore firestore = FirebaseFirestore.instance;
  QuerySnapshot bookedTrips = await firestore.collection("booked_trip").get();

  for (var doc in bookedTrips.docs) {
    Timestamp tripStartTime = doc["startDateTime"];
    DateTime startTime = tripStartTime.toDate();
    DateTime notificationTime = startTime.subtract(Duration(hours: 24));

    if (notificationTime.isAfter(DateTime.now())) {
      scheduleNotification(doc.id, notificationTime, doc["title"]);
    }
  }
}

// ✅ Function to schedule a local notification
void scheduleNotification(String tripId, DateTime scheduleTime, String tripTitle) async {
  await flutterLocalNotificationsPlugin.zonedSchedule(
    tripId.hashCode,
    "Upcoming Trip Reminder",
    "Your trip '$tripTitle' starts in 24 hours!",
    tz.TZDateTime.from(scheduleTime, tz.local),
    const NotificationDetails(
      android: AndroidNotificationDetails(
        'trip_channel_id',
        'Trip Reminders',
        importance: Importance.high,
        priority: Priority.high,
      ),
    ),
    androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle, // ✅ Required in latest version
  );
}

// ✅ Function to schedule periodic background checks
void scheduleBackgroundTask() {
  Workmanager().registerPeriodicTask(
    "check_trips_task",
    "checkTripsAndScheduleNotifications",
    frequency: Duration(hours: 1), // Runs every hour
  );
}



class NotificationService {
  final FirebaseMessaging _fcm = FirebaseMessaging.instance;

  /// 🔹 Request Notification Permissions
  Future<void> requestPermission() async {
    NotificationSettings settings = await _fcm.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    if (settings.authorizationStatus == AuthorizationStatus.authorized) {
      print("✅ User granted permission for notifications");
    } else {
      print("❌ User denied notification permissions");
    }
  }

  /// 🔹 Get FCM Token & Save in Firestore
  Future<void> saveFCMToken(String userId) async {
    try {
      String? token = await _fcm.getToken();
      if (token != null) {
        await FirebaseFirestore.instance.collection('users').doc(userId).update(
            {
              'fcmToken': token,
            });
        print("✅ FCM Token saved: $token");
      } else {
        print("❌ FCM Token not generated!");
      }
    } catch (e) {
      print("❌ Error saving FCM Token: $e");
    }
  }

  /// 🔹 Send FCM Notification using Firebase Cloud Messaging V1 API
  // Function to fetch OAuth 2.0 Access Token
  Future<String> getAccessToken() async {
    final serviceAccount = jsonDecode(r'''
  {
      "type": "service_account",
      "project_id": "gobuddy-at1435",
      "private_key_id": "006ffe9961aea946c3e406e0734a554eb9a3e6d9",
      "private_key": "-----BEGIN PRIVATE KEY-----\nMIIEvAIBADANBgkqhkiG9w0BAQEFAASCBKYwggSiAgEAAoIBAQDD1eD3kUMNCOfp\nImJ8SCOOh8NbYEWNBpUeyyJDR9qWl7LqTCDnePyFb/+OGmiyKyyhbCrGe+M819nc\n9zNcDU7lCCMOhcBuZTUx9o1Sju64bsJ6S+CxL9r2STIfcfy1N8w4LXkCZGSZ+R+s\nYbDGwn1a/TC9JV7UIMzCv4c22DC1pnfeFASshkcS2Gk0WJ6270MzbB5x+iAdtDkX\nhLAY+VmNdbQl189A9AMtq2fp1qgit2ILGyCx+op5GSH0OkwNJxQJz1tR+zFmPYjS\nWS6dgjqy9r5/tS0WWr8wLFBS/xCXQX/RKAAiUzGBrTjmWrGzov+gkbe/WsJZBRx4\nZmB86K2BAgMBAAECggEAKs74DGYOmCzYNRg1GyHR0/hNdg4HZhqIQmD5Lmfomn6y\nt5DIqJDD8o9W98NCG6BgczDn8NdoBwbQMwM+kOK/2kT7FNOcCwXIqRFSNzfTazGb\nBYzMoy7o2GmLsWADc8GsvKMEDsfPTfEtQUthjzE4ocky/EXNAuXgnLmtXwnHLA3D\nghrOMTgBorEHmu5tXx8Yxy07LPFSGefmeG3n5foPurlKN5Zn/VNUrUhmRKIY4isw\nxFG72d7i4PfVArlJYw49etGoZaIXqhhdkb/WFAhOcbXloCoTh7cu85WrfO1ps0tU\n1p6OMAPeQ/V6t1YTsnD7JCkng8t3pZZW74Fkb5VwuQKBgQDxBscSHDArG9+YsTXF\njWoMV4nm6JxZMIy13WAK397WAqIKh3O9CaxWH+hcbZ577jz6eH4RIO9MJiTuHh3H\nuyW+Z/ueqdfsOGWIf6f21WlQbTBBY40SF06nIfbfPfcOT60PrIGOUakC2r8wOPxn\n4IUOKB1VxUXz3Q+9xGqMNW2rKwKBgQDQAGUjPX1Dn29I4fOhoarQUXcr9De7XFbJ\n8vrJ9w7nYjV2yCiuHX0I21mxlSirpXLPp3DG4U0Py0+WicRhykY66oAV3+HYIqgn\nBsr0Bb2XyUD6ltrOlu0YnRVB3CdyvQAeMauKdweioQBtcn3dBnZMTJjp+75T4T5g\nNPXu7FkEAwKBgBdXq7HiTvvt0CLOjsGaJ3oYhD97qaCtpgL69JE5CzC4wo64fYoC\nRNF2d59z8lRYR0mOn87y3JoIW60/92xfgJFHKsQ7+LBk6dhlXJP4KSHj4TeD96aX\n4UMoc+s86g9VwhHxh/6LhA3Ft5xo+HDq+pfbZLPozhSHBT5Apnz7s6pPAoGAfx0u\nsbmbOt9NkBnd3RJCpGqUzLzD7nGA7Ivcbd7ZMdiX2c565eVJi0cZ6mfAYh2LK5Il\nXrVDdfqG2fW5mRWXk9vJiRS4HXEYmDkTgMudUQyB9GKKt6QOo3MkEYqsZPdSAiHS\ntp0FgoKoEzrb5l5Tn09UR/I8H2DQ0NSs02WHBOcCgYBxndq8pxzARnwlSHxKcchT\nxYBISkeDqkppe5PKy//VEobjGlBhthLucG7TrzRhVyJ91mt2Vn/mxDaHYm3ESv5d\njmVEMzu3jxna8wBDWmZx/reIssLkAG267BHKJ5rQF2Dm7Vb6eZzMZlsiAZhxS14b\nsCAVFECA2aHfBNTpbi9EUA==\n-----END PRIVATE KEY-----\n",
      "client_email": "firebase-adminsdk-gkkx3@gobuddy-at1435.iam.gserviceaccount.com",
      "token_uri": "https://oauth2.googleapis.com/token"
  }
  ''');

    final jwt = await _createJwt(serviceAccount);

    final url = Uri.parse("https://oauth2.googleapis.com/token");

    final response = await http.post(
      url,
      headers: {"Content-Type": "application/x-www-form-urlencoded"},
      body: {
        "grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer",
        "assertion": jwt,
      },
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body)['access_token'];
    } else {
      throw Exception("❌ Failed to get access token: ${response.body}");
    }
  }

  /// Creates JWT for authentication
  Future<String> _createJwt(Map<String, dynamic> serviceAccount) async {
    final now = DateTime.now().toUtc();
    final exp = now.add(Duration(hours: 1));

    final jwtClaimSet = JsonWebTokenClaims.fromJson({
      "iss": serviceAccount["client_email"],
      "scope": "https://www.googleapis.com/auth/firebase.messaging",
      "aud": serviceAccount["token_uri"],
      "exp": exp.millisecondsSinceEpoch ~/ 1000,
      "iat": now.millisecondsSinceEpoch ~/ 1000,
    });

    final privateKey = serviceAccount["private_key"].replaceAll(r'\n', '\n');
    final key = JsonWebKey.fromPem(privateKey);

    final builder = JsonWebSignatureBuilder()
      ..jsonContent = jwtClaimSet.toJson()
      ..addRecipient(key, algorithm: "RS256");

    final jwt = builder.build();
    return jwt.toCompactSerialization();
  }

  Future<String> _sign(String data, String privateKeyPem) async {
    // Parse private key
    final utils.RSAPrivateKey privateKey = utils.CryptoUtils
        .rsaPrivateKeyFromPem(privateKeyPem);

    // Create RSA Signer
    final signer = Signer(
        RSASigner(SHA256Digest(), '0609608648016503040201') as String);

    // Initialize signer with private key
    signer.init(
        true, utils.PrivateKeyParameter<utils.RSAPrivateKey>(privateKey));

    // Generate Signature
    final signature = signer.generateSignature(
        Uint8List.fromList(utf8.encode(data))) as utils.RSASignature;

    // Return Base64 encoded signature
    return base64Url.encode(signature.bytes);
  }


  Future<void> sendFCMNotification({
    required String token,
    required String title,
    required String body,
  }) async {
    try {
      final String projectId = "gobuddy-at1435"; // Your Firebase Project ID
      final String url =
          "https://fcm.googleapis.com/v1/projects/$projectId/messages:send";

      // Get new Access Token
      final String accessToken = await getAccessToken();

      final Map<String, dynamic> message = {
        "message": {
          "token": token,
          "notification": {
            "title": title,
            "body": body,
          },
          "android": {
            "priority": "high",
          },
          "apns": {
            "payload": {
              "aps": {
                "sound": "default",
              }
            }
          }
        }
      };

      final response = await http.post(
        Uri.parse(url),
        headers: {
          "Authorization": "Bearer $accessToken",
          "Content-Type": "application/json",
        },
        body: jsonEncode(message),
      );

      if (response.statusCode == 200) {
        print("✅ Notification sent successfully!");
      } else {
        print("❌ Failed to send notification: ${response.statusCode} ${response
            .body}");
      }
    } catch (e) {
      print("❌ Error sending notification: $e");
    }
  }
}

  class FirebaseService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final NotificationService _notificationService = NotificationService();

  /// 🔹 Notify Admin when User Requests Trip Approval
  Future<void> sendNotificationToAdmin(String tripId, String userId) async {
    try {
      // Fetch trip details (to get destination)
      DocumentSnapshot tripDoc = await _firestore.collection('trips').doc(tripId).get();
      if (!tripDoc.exists) {
        print("❌ Trip not found!");
        return;
      }
      String destination = tripDoc['destination']; // Fetch destination

      // Fetch user details (to get username)
      DocumentSnapshot userDoc = await _firestore.collection('users').doc(userId).get();
      if (!userDoc.exists) {
        print("❌ User not found!");
        return;
      }
      String username = userDoc['username']; // Fetch username

      // Fetch admin's FCM token
      DocumentSnapshot adminDoc = await _firestore
          .collection('users')
          .doc('vwcaiZdMuXQM1KzgsY1CmWjaZXy1')
          .get();

      if (!adminDoc.exists || !adminDoc.data().toString().contains('fcmToken')) {
        print("❌ Admin FCM token not found!");
        return;
      }

      String? adminFCMToken = adminDoc['fcmToken'];
      if (adminFCMToken != null && adminFCMToken.isNotEmpty) {
        await _notificationService.sendFCMNotification(
          token: adminFCMToken,
          title: "New Trip Approval Request",
          body: "$username has requested approval for a trip to $destination.",
        );
      } else {
        print("❌ Admin does not have a valid FCM token!");
      }
    } catch (e) {
      print("❌ Error notifying admin: $e");
    }
  }


  /// 🔹 Notify User When Admin Approves/Rejects Trip
  Future<void> sendTripStatusNotification(String userId, String status) async {
    try {
      DocumentSnapshot userDoc =
      await _firestore.collection('users').doc(userId).get();

      if (!userDoc.exists || !userDoc.data().toString().contains('fcmToken')) {
        print("❌ User FCM token not found!");
        return;
      }

      String? userFCMToken = userDoc['fcmToken'];
      if (userFCMToken != null && userFCMToken.isNotEmpty) {
        await _notificationService.sendFCMNotification(
          token: userFCMToken,
          title: "Trip Approval Update",
          body: "Your trip request has been $status.",
        );
      } else {
        print("❌ User does not have a valid FCM token!");
      }
    } catch (e) {
      print("❌ Error notifying user: $e");
    }
  }

  /// 🔹 Admin Approves a Trip
  Future<void> approveTrip(String tripId, String userId) async {
    try {
      await _firestore.collection('trips').doc(tripId).update({'isApproved': true});
      await sendTripStatusNotification(userId, "approved");
      print("✅ Trip approved successfully!");
    } catch (e) {
      print("❌ Error approving trip: $e");
    }
  }

  /// 🔹 Admin Rejects a Trip
  Future<void> rejectTrip(String tripId, String userId) async {
    try {
      await _firestore.collection('trips').doc(tripId).delete();
      await sendTripStatusNotification(userId, "rejected");
      print("✅ Trip rejected and deleted successfully!");
    } catch (e) {
      print("❌ Error rejecting trip: $e");
    }
  }
}
