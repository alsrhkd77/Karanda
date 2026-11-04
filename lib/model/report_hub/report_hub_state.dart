import 'package:karanda/enums/bdo_region.dart';
import 'package:karanda/model/report_hub/report_hub_status.dart';

/// 스냅샷과 실시간 델타를 병합한 지역 현황.
///
/// 행마다 서버 `version`이 큰 쪽을 채택하므로 WS 델타와 REST 스냅샷의 도착 순서가 뒤바뀌거나
/// 같은 델타가 두 번 와도 같은 결과로 수렴한다. 불변 객체이며 [merge]는 새 객체를 돌려준다.
class ReportHubState {
  final BDORegion region;
  final Map<int, ReportHubSession> sessions;
  final Map<String, ReportChannelStatus> channels;
  final Map<int, ReportHubMaintenance> maintenances;
  final Map<int, ReporterSummary> reporters;

  const ReportHubState({
    required this.region,
    required this.sessions,
    required this.channels,
    required this.maintenances,
    required this.reporters,
  });

  ReportHubState.empty(this.region)
      : sessions = const {},
        channels = const {},
        maintenances = const {},
        reporters = const {};

  ReportHubState merge(ReportHubStatus status) {
    if (status.region != region) return this;
    final nextSessions = Map<int, ReportHubSession>.of(sessions);
    for (final item in status.sessions) {
      final current = nextSessions[item.id];
      if (current == null || item.version > current.version) {
        nextSessions[item.id] = item;
      }
    }
    final nextChannels = Map<String, ReportChannelStatus>.of(channels);
    for (final item in status.channels) {
      final current = nextChannels[item.key];
      if (current == null || item.version > current.version) {
        nextChannels[item.key] = item;
      }
    }
    final nextMaintenances = Map<int, ReportHubMaintenance>.of(maintenances);
    for (final item in status.maintenances) {
      final current = nextMaintenances[item.id];
      if (current == null || item.version > current.version) {
        nextMaintenances[item.id] = item;
      }
    }
    // 제보자 요약은 버전이 없고 서버가 보낸 시점의 최신 값이므로 그대로 덮어쓴다
    final nextReporters = Map<int, ReporterSummary>.of(reporters)
      ..addEntries(status.reporters.map((item) => MapEntry(item.id, item)));
    return ReportHubState(
      region: region,
      sessions: nextSessions,
      channels: nextChannels,
      maintenances: nextMaintenances,
      reporters: nextReporters,
    );
  }

  /// 대상의 현재 회차: 취소되지 않은 회차 중 기준 출현 시각이 가장 늦은 것
  ReportHubSession? currentSession(String target) {
    ReportHubSession? result;
    for (final session in sessions.values) {
      if (session.target != target || session.canceled) continue;
      if (result == null ||
          session.anchorAt.isAfter(result.anchorAt) ||
          (session.anchorAt == result.anchorAt && session.id > result.id)) {
        result = session;
      }
    }
    return result;
  }

  List<ReportChannelStatus> channelsOf(String target) =>
      channels.values.where((status) => status.target == target).toList();

  ReportChannelStatus? channelOf(String target, String channel) =>
      channels[ReportChannelStatus.keyOf(target, channel)];

  /// 가장 최근 점검 기록 (취소된 것 제외)
  ReportHubMaintenance? get latestMaintenance {
    ReportHubMaintenance? result;
    for (final item in maintenances.values) {
      if (item.canceled) continue;
      if (result == null || item.id > result.id) result = item;
    }
    return result;
  }

  /// 확정된 점검 중 가장 늦은 경계 시각. 이 시각 이전의 예측은 무효다.
  DateTime? get confirmedMaintenanceBoundary {
    DateTime? result;
    for (final item in maintenances.values) {
      final boundary = item.boundary;
      if (item.canceled || !item.confirmed || boundary == null) continue;
      if (result == null || boundary.isAfter(result)) result = boundary;
    }
    return result;
  }
}
