import 'package:karanda/enums/bdo_region.dart';
import 'package:karanda/enums/report_kind.dart';

DateTime _parse(String value) => DateTime.parse(value).toUtc();

DateTime? _parseNullable(String? value) => value == null ? null : _parse(value);

/// SHARED_SCHEDULE 대상의 출현 회차. 출현 타이밍은 서버 공통, 출현 채널은 랜덤이다.
class ReportHubSession {
  final int id;
  final BDORegion region;
  final String target;

  /// 회차의 가장 이른 출현 시각 = 재출현 계산 기준
  final DateTime anchorAt;
  final int confirmCount;
  final int reporterId;
  final bool canceled;
  final DateTime updatedAt;
  final int version;

  const ReportHubSession({
    required this.id,
    required this.region,
    required this.target,
    required this.anchorAt,
    required this.confirmCount,
    required this.reporterId,
    required this.canceled,
    required this.updatedAt,
    required this.version,
  });

  factory ReportHubSession.fromJson(Map json) {
    return ReportHubSession(
      id: json["id"],
      region: BDORegion.values.byName(json["region"]),
      target: json["target"],
      anchorAt: _parse(json["anchorAt"]),
      confirmCount: json["confirmCount"],
      reporterId: json["reporterId"],
      canceled: json["canceled"] ?? false,
      updatedAt: _parse(json["updatedAt"]),
      version: json["version"],
    );
  }
}

/// 대상·채널별 현재 상태. [kind]가 null이면 정보 없음(유효 제보가 모두 취소됨).
class ReportChannelStatus {
  final int id;
  final BDORegion region;
  final String target;
  final String channel;
  final ReportKind? kind;
  final DateTime? eventAt;

  /// 마지막으로 새 상태가 되거나 동조된 시각 (신선도 표시용)
  final DateTime updatedAt;
  final int confirmCount;
  final int? reporterId;

  /// SHARED 대상만: 이 상태가 속한 회차
  final int? sessionId;
  final int version;

  const ReportChannelStatus({
    required this.id,
    required this.region,
    required this.target,
    required this.channel,
    this.kind,
    this.eventAt,
    required this.updatedAt,
    required this.confirmCount,
    this.reporterId,
    this.sessionId,
    required this.version,
  });

  /// 병합 키
  String get key => keyOf(target, channel);

  static String keyOf(String target, String channel) => "$target:$channel";

  factory ReportChannelStatus.fromJson(Map json) {
    return ReportChannelStatus(
      id: json["id"],
      region: BDORegion.values.byName(json["region"]),
      target: json["target"],
      channel: json["channel"],
      kind: ReportKind.byServerName(json["kind"]),
      eventAt: _parseNullable(json["eventAt"]),
      updatedAt: _parse(json["updatedAt"]),
      confirmCount: json["confirmCount"] ?? 0,
      reporterId: json["reporterId"],
      sessionId: json["sessionId"],
      version: json["version"],
    );
  }
}

/// 서버 전체 점검 기록. 시작·종료 제보가 하나의 기록에 붙는다.
class ReportHubMaintenance {
  final int id;
  final BDORegion region;
  final DateTime? startedAt;
  final DateTime? endedAt;
  final int startConfirmCount;
  final int endConfirmCount;
  final bool confirmed;
  final bool canceled;
  final DateTime updatedAt;
  final int version;

  const ReportHubMaintenance({
    required this.id,
    required this.region,
    this.startedAt,
    this.endedAt,
    required this.startConfirmCount,
    required this.endConfirmCount,
    required this.confirmed,
    required this.canceled,
    required this.updatedAt,
    required this.version,
  });

  /// 예측을 무효로 만드는 경계 시각. 시작이 있으면 시작, 없으면 종료.
  DateTime? get boundary => startedAt ?? endedAt;

  factory ReportHubMaintenance.fromJson(Map json) {
    return ReportHubMaintenance(
      id: json["id"],
      region: BDORegion.values.byName(json["region"]),
      startedAt: _parseNullable(json["startedAt"]),
      endedAt: _parseNullable(json["endedAt"]),
      startConfirmCount: json["startConfirmCount"] ?? 0,
      endConfirmCount: json["endConfirmCount"] ?? 0,
      confirmed: json["confirmed"] ?? false,
      canceled: json["canceled"] ?? false,
      updatedAt: _parse(json["updatedAt"]),
      version: json["version"],
    );
  }
}

/// 제보자 공개 정보. [id]는 서버 users.id.
class ReporterSummary {
  final int id;
  final String name;
  final String? avatar;
  final int reportCount;
  final int followerCount;
  final DateTime? lastReportedAt;

  /// 리더보드에서만: 최근 7일 유효 제보 수
  final int? recentReportCount;

  const ReporterSummary({
    required this.id,
    required this.name,
    this.avatar,
    required this.reportCount,
    required this.followerCount,
    this.lastReportedAt,
    this.recentReportCount,
  });

  factory ReporterSummary.fromJson(Map json) {
    return ReporterSummary(
      id: json["id"],
      name: json["name"],
      avatar: json["avatar"],
      reportCount: json["reportCount"] ?? 0,
      followerCount: json["followerCount"] ?? 0,
      lastReportedAt: _parseNullable(json["lastReportedAt"]),
      recentReportCount: json["recentReportCount"],
    );
  }
}

/// 현황 스냅샷 또는 실시간 델타. 서버는 둘을 같은 형태로 보낸다.
class ReportHubStatus {
  final BDORegion region;
  final DateTime serverTime;
  final List<ReportHubSession> sessions;
  final List<ReportChannelStatus> channels;
  final List<ReportHubMaintenance> maintenances;
  final List<ReporterSummary> reporters;

  const ReportHubStatus({
    required this.region,
    required this.serverTime,
    required this.sessions,
    required this.channels,
    required this.maintenances,
    required this.reporters,
  });

  factory ReportHubStatus.fromJson(Map json) {
    return ReportHubStatus(
      region: BDORegion.values.byName(json["region"]),
      serverTime: _parse(json["serverTime"]),
      sessions: [
        for (Map item in json["sessions"] ?? []) ReportHubSession.fromJson(item)
      ],
      channels: [
        for (Map item in json["channels"] ?? [])
          ReportChannelStatus.fromJson(item)
      ],
      maintenances: [
        for (Map item in json["maintenances"] ?? [])
          ReportHubMaintenance.fromJson(item),
      ],
      reporters: [
        for (Map item in json["reporters"] ?? []) ReporterSummary.fromJson(item)
      ],
    );
  }
}

/// 저장된 제보 (상세 시트·프로필용)
class ReportHubReport {
  final int id;
  final BDORegion region;
  final String? target;
  final String? channel;
  final ReportKind kind;
  final DateTime eventAt;
  final DateTime reportedAt;
  final int reporterId;
  final bool canceled;

  const ReportHubReport({
    required this.id,
    required this.region,
    this.target,
    this.channel,
    required this.kind,
    required this.eventAt,
    required this.reportedAt,
    required this.reporterId,
    required this.canceled,
  });

  factory ReportHubReport.fromJson(Map json) {
    return ReportHubReport(
      id: json["id"],
      region: BDORegion.values.byName(json["region"]),
      target: json["target"],
      channel: json["channel"],
      kind: ReportKind.byServerName(json["kind"])!,
      eventAt: _parse(json["eventAt"]),
      reportedAt: _parse(json["reportedAt"]),
      reporterId: json["reporterId"],
      canceled: json["canceled"] ?? false,
    );
  }
}
