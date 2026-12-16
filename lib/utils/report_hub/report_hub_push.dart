import 'dart:convert';
import 'dart:ui';

import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:karanda/model/report_hub/report_hub_alert.dart';
import 'package:karanda/utils/feature_availability.dart';
import 'package:karanda/utils/report_hub/report_hub_alert_formatter.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 메인 isolate의 easy_localization 번역. 키가 없으면 null(→ 코드 다듬기·영어 기본 문구).
String? reportHubTr(String key) {
  final value = tr(key);
  return value == key ? null : value;
}

/// Android 백그라운드(앱 종료·백그라운드) FCM 데이터 메시지 처리.
///
/// 별도 isolate에서 실행되어 easy_localization 컨텍스트가 없으므로, 앱에 저장된 언어를 직접 읽고
/// 번역 JSON을 불러와 [ReportHubAlertFormatter]로 문구를 만든다. 반드시 최상위 함수여야 한다.
@pragma('vm:entry-point')
Future<void> reportHubBackgroundMessageHandler(RemoteMessage message) async {
  if (!FeatureAvailability.reportHub) return;
  final alert = ReportHubAlert.tryParse(message.data);
  if (alert == null) return;
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  await ReportHubPush.initialize();
  await ReportHubPush.show(alert, await ReportHubPush.loadTranslate());
}

/// Reporter Hub 로컬 알림 (Android). 서버가 수신자를 이미 골랐으므로 여기서는 거르지 않는다.
abstract final class ReportHubPush {
  static const String _channelId = "report_hub";
  static const String _channelName = "Reporter Hub";

  /// easy_localization 지원 로케일 → 번역 파일명 (fallback: en-US)
  static const Map<String, String> _translationFiles = {
    "ko": "ko-KR",
    "en": "en-US"
  };

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _initialized = false;

  /// [onTap]: 알림을 눌렀을 때 이동할 경로를 받는다(메인 isolate에서만 지정).
  static Future<void> initialize({void Function(String route)? onTap}) async {
    if (_initialized && onTap == null) return;
    await _plugin.initialize(
      const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher')),
      onDidReceiveNotificationResponse: onTap == null
          ? null
          : (response) {
              final route = response.payload;
              if (route != null && route.isNotEmpty) onTap(route);
            },
    );
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(const AndroidNotificationChannel(
          _channelId,
          _channelName,
          importance: Importance.high,
        ));
    _initialized = true;
  }

  /// 알림을 눌러 앱이 시작됐으면 그 경로
  static Future<String?> launchRoute() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details?.didNotificationLaunchApp != true) return null;
    final route = details?.notificationResponse?.payload;
    return (route == null || route.isEmpty) ? null : route;
  }

  static Future<void> show(
      ReportHubAlert alert, ReportHubTranslate translate) async {
    final text = ReportHubAlertFormatter.format(alert, translate);
    await _plugin.show(
      // 같은 이벤트는 같은 id라 중복 도착해도 덮어쓴다
      alert.eventKey.hashCode & 0x7fffffff,
      text.title,
      text.body,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
      payload: alert.route,
    );
  }

  /// 앱에서 설정한 언어(easy_localization이 SharedPreferences `locale`에 저장, 예: `ko_KR`)의 번역.
  /// 저장값이 없으면 기기 언어, 지원하지 않는 언어면 en-US.
  static Future<ReportHubTranslate> loadTranslate() async {
    Map<String, dynamic> translations = {};
    try {
      final preferences = await SharedPreferences.getInstance();
      final locale = preferences.getString('locale') ??
          PlatformDispatcher.instance.locale.toString();
      final file =
          _translationFiles[locale.split(RegExp('[_-]')).first] ?? "en-US";
      translations = jsonDecode(
          await rootBundle.loadString("assets/translations/$file.json"));
    } catch (_) {
      // 번역을 못 읽으면 formatter의 영어 기본 문구를 쓴다
    }
    return (key) {
      dynamic node = translations;
      for (final part in key.split('.')) {
        if (node is! Map) return null;
        node = node[part];
      }
      return node is String ? node : null;
    };
  }
}
