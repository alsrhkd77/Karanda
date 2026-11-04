import 'package:karanda/enums/bdo_region.dart';
import 'package:karanda/enums/report_hub_alert_reason.dart';
import 'package:karanda/enums/report_kind.dart';

/// Reporter Hub 알림 페이로드. FCM 데이터 메시지와 Windows WS 알림이 같은 형태다.
/// 문구는 담겨 있지 않다 — 사용자가 앱에서 설정한 언어로 기기에서 만든다.
class ReportHubAlert {
  static const String type = "REPORT_HUB";

  /// 같은 이벤트 중복 표시를 거르는 키
  final String eventKey;
  final BDORegion region;

  /// null = 서버 열림(점검 종료)
  final String? target;
  final String? channel;
  final ReportKind kind;
  final DateTime eventAt;
  final ReportHubAlertReason reason;
  final int reporterId;
  final String? reporterName;

  const ReportHubAlert({
    required this.eventKey,
    required this.region,
    this.target,
    this.channel,
    required this.kind,
    required this.eventAt,
    required this.reason,
    required this.reporterId,
    this.reporterName,
  });

  /// WS 메시지(JSON) 또는 FCM data(모든 값이 문자열)에서 만든다. 형식이 맞지 않으면 null.
  static ReportHubAlert? tryParse(Map data) {
    try {
      if (data["type"] != type) return null;
      final kind = ReportKind.byServerName(data["kind"]);
      final reason = ReportHubAlertReason.byServerName(data["reason"]);
      if (kind == null || reason == null) return null;
      String? emptyToNull(dynamic value) =>
          (value == null || value.toString().isEmpty) ? null : value.toString();
      return ReportHubAlert(
        eventKey: data["eventKey"].toString(),
        region: BDORegion.values.byName(data["region"].toString()),
        target: emptyToNull(data["target"]),
        channel: emptyToNull(data["channel"]),
        kind: kind,
        eventAt: DateTime.parse(data["eventAt"].toString()).toUtc(),
        reason: reason,
        reporterId: int.parse(data["reporterId"].toString()),
        reporterName: emptyToNull(data["reporterName"]),
      );
    } catch (_) {
      return null;
    }
  }

  /// 알림을 눌렀을 때 이동할 경로.
  /// 필드·수렵 보스 출현과 서버 열림은 현황판, 마레타 사망·버프는 채널별 현황(해당 채널 강조)으로 간다.
  String get route {
    if (target == null || kind == ReportKind.spotted) return "/report-hub";
    final query = Uri(queryParameters: {
      "target": target!,
      if (channel != null) "channel": channel!,
    }).query;
    return "/report-hub/channels?$query";
  }
}
