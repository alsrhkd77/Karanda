import 'package:karanda/enums/bdo_region.dart';
import 'package:karanda/enums/report_kind.dart';
import 'package:karanda/enums/report_mechanism.dart';

/// 지역에서 쓰는 대상 정책. 서버 코드가 원본이며 API로 내려받는다(수치 변경에 클라이언트 배포 불필요).
class ReportTargetPolicy {
  /// 서버 대상 코드 (예: `MARETTA`)
  final String target;
  final ReportMechanism mechanism;
  final List<ReportKind> kinds;

  /// SHARED: 이전 출현 시각으로부터 최소/최대 재출현 시간
  final Duration? respawnMin;
  final Duration? respawnMax;

  /// CHANNEL_RESPAWN: 사망 후 같은 채널 재출현까지
  final Duration? respawnDelay;

  /// SHARED: 출현 후 자연 소멸까지, BUFF: 지속 시간
  final Duration? lifetime;

  const ReportTargetPolicy({
    required this.target,
    required this.mechanism,
    required this.kinds,
    this.respawnMin,
    this.respawnMax,
    this.respawnDelay,
    this.lifetime,
  });

  factory ReportTargetPolicy.fromJson(Map json) {
    return ReportTargetPolicy(
      target: json["target"],
      mechanism: ReportMechanism.byServerName(json["mechanism"])!,
      kinds: List<String>.from(json["kinds"] ?? [])
          .map(ReportKind.byServerName)
          .whereType<ReportKind>()
          .toList(),
      respawnMin: _minutes(json["respawnMinMinutes"]),
      respawnMax: _minutes(json["respawnMaxMinutes"]),
      respawnDelay: _minutes(json["respawnDelayMinutes"]),
      lifetime: _minutes(json["lifetimeMinutes"]),
    );
  }

  static Duration? _minutes(dynamic value) =>
      value == null ? null : Duration(minutes: (value as num).toInt());
}

/// 지역 정책. [enabled]가 false면 아직 서비스하지 않는 지역이다("준비 중" 화면).
class ReportHubPolicy {
  final BDORegion region;
  final bool enabled;
  final String timezone;

  /// 정책을 받은 시점의 지역 UTC 오프셋. "그 지역 기준 오늘 요일" 판단에 쓴다.
  final Duration utcOffset;

  /// 정기점검 요일(`WEDNESDAY` 등). null이면 미상.
  final String? regularMaintenanceDay;

  /// 그 지역의 채널 코드. 코드는 지역 무관 이름 코드(`{area}_{nn}`)다.
  final List<String> channels;
  final List<ReportTargetPolicy> targets;

  /// 검증 배지·검증 알림 기준이 되는 서로 다른 제보자 수
  final int verifiedThreshold;

  const ReportHubPolicy({
    required this.region,
    required this.enabled,
    required this.timezone,
    required this.utcOffset,
    this.regularMaintenanceDay,
    required this.channels,
    required this.targets,
    required this.verifiedThreshold,
  });

  factory ReportHubPolicy.fromJson(Map json) {
    return ReportHubPolicy(
      region: BDORegion.values.byName(json["region"]),
      enabled: json["enabled"] ?? false,
      timezone: json["timezone"] ?? "UTC",
      utcOffset: Duration(minutes: json["utcOffsetMinutes"] ?? 0),
      regularMaintenanceDay: json["regularMaintenanceDay"],
      channels: List<String>.from(json["channels"] ?? []),
      targets: [
        for (Map item in json["targets"] ?? [])
          ReportTargetPolicy.fromJson(item),
      ],
      verifiedThreshold: json["verifiedThreshold"] ?? 2,
    );
  }

  /// 정기점검 요일 (DateTime.monday = 1 ... sunday = 7). 미상이면 null.
  int? get regularMaintenanceWeekday {
    const days = [
      "MONDAY",
      "TUESDAY",
      "WEDNESDAY",
      "THURSDAY",
      "FRIDAY",
      "SATURDAY",
      "SUNDAY"
    ];
    final index = days.indexOf(regularMaintenanceDay ?? "");
    return index < 0 ? null : index + 1;
  }

  /// [utc] 시각의 그 지역 현지 날짜·시각 (요일 판단용)
  DateTime regionLocal(DateTime utc) => utc.toUtc().add(utcOffset);

  ReportTargetPolicy? policyOf(String target) {
    for (final policy in targets) {
      if (policy.target == target) return policy;
    }
    return null;
  }

  List<ReportTargetPolicy> targetsOf(ReportMechanism mechanism) =>
      targets.where((policy) => policy.mechanism == mechanism).toList();
}
