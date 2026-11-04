import 'package:intl/intl.dart';
import 'package:karanda/enums/report_kind.dart';
import 'package:karanda/model/report_hub/report_hub_alert.dart';

/// 번역 조회 함수. 키가 없으면 null.
///
/// UI에서는 easy_localization, Android 백그라운드 isolate에서는 직접 읽은 번역 JSON을 쓴다
/// (백그라운드 isolate에는 easy_localization 컨텍스트가 없다).
typedef ReportHubTranslate = String? Function(String key);

/// Reporter Hub 표시 이름. 대상·채널은 서버 코드 문자열이며 번역이 없으면 코드를 다듬어 보여준다
/// (서버 설정이 먼저 바뀌고 클라이언트가 아직 배포되지 않아도 깨지지 않게).
abstract final class ReportHubText {
  static String target(String code, ReportHubTranslate tr) =>
      tr("reportHub.target.$code") ?? _humanize(code.toLowerCase());

  /// 채널 코드 `{area}_{nn}` → "{area 번역} {번호}". 번역은 채널이 아니라 area 단위다.
  /// 채널이 하나뿐인 area(올비아·아르샤 등)는 코드에 번호가 없고(`olvia`, `arsha_nameless`) area 이름만 쓴다.
  static String channel(String code, ReportHubTranslate tr) {
    final (:area, :number) = _parse(code);
    final areaName = tr("reportHub.channelArea.$area") ?? _humanize(area);
    return number == null ? areaName : "$areaName $number";
  }

  /// 채널 코드의 area 부분만 ("balenos_01" → "발레노스"). 채널 표의 지역 묶음 제목용.
  static String area(String code, ReportHubTranslate tr) {
    final area = _parse(code).area;
    return tr("reportHub.channelArea.$area") ?? _humanize(area);
  }

  static final _numbered = RegExp(r'^(.+)_(\d+)$');

  static ({String area, int? number}) _parse(String code) {
    final match = _numbered.firstMatch(code);
    if (match == null) return (area: code, number: null);
    return (area: match.group(1)!, number: int.parse(match.group(2)!));
  }

  /// 카운트다운 시계 표기: 1시간 이상 "H:MM:SS", 미만 "M:SS". 음수는 0.
  static String clock(Duration value) {
    final seconds = value.isNegative ? 0 : value.inSeconds;
    final h = seconds ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    final s = (seconds % 60).toString().padLeft(2, '0');
    return h > 0 ? "$h:${m.toString().padLeft(2, '0')}:$s" : "$m:$s";
  }

  static String _humanize(String value) => value
      .split('_')
      .where((part) => part.isNotEmpty)
      .map((part) => part[0].toUpperCase() + part.substring(1))
      .join(' ');
}

/// 알림 제목·본문 생성. Windows(WS)·Android(FCM)·웹 포그라운드가 모두 이 함수를 쓰고,
/// 웹 서비스 워커(`web/firebase-messaging-sw.js`)는 같은 키·치환 규칙을 JS로 한 번 더 구현한다.
/// 그래서 치환 규칙은 `{target}`·`{channel}`·`{time}`·`{reporter}` 네 개로 단순하게 유지한다.
abstract final class ReportHubAlertFormatter {
  static ({String title, String body}) format(
      ReportHubAlert alert, ReportHubTranslate tr) {
    final title = tr("reportHub.alert.title") ?? "Reporter Hub";
    final template =
        tr("reportHub.alert.${_templateKey(alert)}") ?? _fallback(alert);
    var body = template
        .replaceAll("{target}",
            alert.target == null ? "" : ReportHubText.target(alert.target!, tr))
        .replaceAll(
            "{channel}",
            alert.channel == null
                ? ""
                : ReportHubText.channel(alert.channel!, tr))
        .replaceAll(
            "{time}", DateFormat("HH:mm").format(alert.eventAt.toLocal()));
    final reporter = alert.reporterName;
    if (reporter != null && alert.target != null) {
      final by = tr("reportHub.alert.by") ?? "by {reporter}";
      body = "$body · ${by.replaceAll("{reporter}", reporter)}";
    }
    return (title: title, body: body);
  }

  static String _templateKey(ReportHubAlert alert) {
    if (alert.target == null) return "serverOpen";
    return switch (alert.kind) {
      ReportKind.spotted => alert.channel == null ? "spawned" : "spawnedAt",
      ReportKind.killed => "killed",
      ReportKind.activated => "activated",
      _ => "serverOpen",
    };
  }

  /// 번역을 못 읽었을 때(예: 번역 파일 로드 실패) 쓰는 영어 기본 문구
  static String _fallback(ReportHubAlert alert) {
    if (alert.target == null) return "Server is open · {time}";
    return switch (alert.kind) {
      ReportKind.spotted => "{target} spawned · {channel} · {time}",
      ReportKind.killed => "{target} killed · {channel} · {time}",
      ReportKind.activated => "{target} active · {channel} · from {time}",
      _ => "Server is open · {time}",
    };
  }
}
