import 'dart:js_interop';

import 'package:web/web.dart';

/// 서비스 워커(`web/firebase-messaging-sw.js`)와 맞춘 캐시 이름·키
const String _cacheName = "karanda-report-hub";
const String _localeKey = "/__report-hub/locale";

String? _published;

void publishReportHubLocalePlatform(String locale) {
  if (_published == locale) return;
  _published = locale;
  _write(locale);
}

Future<void> _write(String locale) async {
  try {
    final cache = await window.caches.open(_cacheName).toDart;
    await cache.put(_localeKey.toJS, Response(locale.toJS)).toDart;
  } catch (_) {
    // 캐시를 쓸 수 없는 환경(사파리 비공개 모드 등)에서는 서비스 워커가 영어 기본 문구를 쓴다
    _published = null;
  }
}
