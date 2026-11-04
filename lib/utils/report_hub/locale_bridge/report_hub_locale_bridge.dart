import 'package:karanda/utils/report_hub/locale_bridge/report_hub_locale_bridge_platform.dart'
    if (dart.library.js_interop) 'package:karanda/utils/report_hub/locale_bridge/report_hub_locale_bridge_web.dart';

/// (Web) 앱에서 설정한 언어를 서비스 워커가 읽을 수 있는 곳에 기록한다.
///
/// 서비스 워커는 localStorage(shared_preferences 웹 저장소)를 읽지 못하므로, Reporter Hub 백그라운드 알림을
/// 사용자 언어로 만들기 위해 Cache API에 로케일을 남긴다(`web/firebase-messaging-sw.js`가 읽는다).
/// 웹 외 플랫폼에서는 아무것도 하지 않는다.
void publishReportHubLocale(String locale) =>
    publishReportHubLocalePlatform(locale);
