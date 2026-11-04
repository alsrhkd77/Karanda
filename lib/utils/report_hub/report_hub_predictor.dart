import 'package:karanda/enums/report_kind.dart';
import 'package:karanda/model/report_hub/report_hub_policy.dart';
import 'package:karanda/model/report_hub/report_hub_state.dart';
import 'package:karanda/model/report_hub/report_hub_status.dart';

/// 표시 단계
enum ReportHubPhase {
  /// 출현 중 / 버프 활성
  active,

  /// 재출현 대기 (SHARED: 최소 쿨타임 전, 마레타: 사망 후 재출현 전)
  waiting,

  /// SHARED: 출현 가능 구간 (최소~최대 쿨타임)
  possible,

  /// 마레타: 재출현 시각이 지났는데 사망 제보가 없음 → 지금 살아있을 가능성이 높음
  presumed,

  /// SHARED 채널: 처치됨 또는 소멸
  ended,

  /// 정보 없음 (제보 없음, 최대 쿨타임 경과, 점검으로 무효)
  unknown,
}

/// 메커니즘별 예측 결과.
class ReportHubPrediction {
  final ReportHubPhase phase;

  /// 이 단계의 기준 시각 (출현·사망·활성·출현 가능 시작)
  final DateTime? since;

  /// 다음 경계 시각 (소멸·출현 가능·최대 쿨타임·버프 종료·재출현)
  final DateTime? until;

  /// 마지막으로 제보(동조 포함)된 시각. 모든 상태에 "마지막 확인 N분 전"으로 표시한다.
  final DateTime? lastConfirmedAt;
  final int confirmCount;
  final int? reporterId;

  /// 기준 시각 뒤에 아직 확정되지 않은 점검 제보가 있다 → 흐리게 표시
  final bool uncertain;

  const ReportHubPrediction({
    required this.phase,
    this.since,
    this.until,
    this.lastConfirmedAt,
    this.confirmCount = 0,
    this.reporterId,
    this.uncertain = false,
  });

  static const unknown = ReportHubPrediction(phase: ReportHubPhase.unknown);
}

/// 서버는 상태 전이만 알고, 대기·출현 가능·남은 시간 같은 예측은 여기서 계산한다.
/// 메커니즘마다 규칙이 달라 일반화하지 않는다(게임 대상별 규칙이 일관되지 않음).
abstract final class ReportHubPredictor {
  /// SHARED_SCHEDULE 대상 단위 예측 (현재 회차 기준)
  static ReportHubPrediction shared(
    ReportTargetPolicy policy,
    ReportHubState state,
    DateTime now,
  ) {
    final session = state.currentSession(policy.target);
    final lifetime = policy.lifetime ?? Duration.zero;
    if (session == null || _invalidatedByMaintenance(state, session.anchorAt)) {
      return ReportHubPrediction.unknown;
    }
    final anchor = session.anchorAt;
    final despawn = anchor.add(lifetime);
    final min =
        policy.respawnMin == null ? null : anchor.add(policy.respawnMin!);
    final max =
        policy.respawnMax == null ? null : anchor.add(policy.respawnMax!);
    ReportHubPrediction base(
            ReportHubPhase phase, DateTime? since, DateTime? until) =>
        ReportHubPrediction(
          phase: phase,
          since: since,
          until: until,
          lastConfirmedAt: session.updatedAt,
          confirmCount: session.confirmCount,
          reporterId: session.reporterId,
          uncertain: _uncertainAfter(state, anchor),
        );
    if (now.isBefore(despawn)) {
      return base(ReportHubPhase.active, anchor, despawn);
    }
    if (min != null && now.isBefore(min)) {
      return base(ReportHubPhase.waiting, anchor, min);
    }
    if (max != null && now.isBefore(max)) {
      return base(ReportHubPhase.possible, min, max);
    }
    return ReportHubPrediction.unknown;
  }

  /// SHARED 대상의 현재 회차에서 출현/처치가 제보된 채널들
  static Map<String, ReportHubPrediction> sharedChannels(
    ReportTargetPolicy policy,
    ReportHubState state,
    DateTime now,
  ) {
    final session = state.currentSession(policy.target);
    if (session == null || _invalidatedByMaintenance(state, session.anchorAt)) {
      return {};
    }
    final despawn = session.anchorAt.add(policy.lifetime ?? Duration.zero);
    final result = <String, ReportHubPrediction>{};
    for (final status in state.channelsOf(policy.target)) {
      if (status.sessionId != session.id || status.kind == null) continue;
      final alive = status.kind == ReportKind.spotted && now.isBefore(despawn);
      result[status.channel] = _fromStatus(
        status,
        alive ? ReportHubPhase.active : ReportHubPhase.ended,
        since: status.eventAt,
        until: alive ? despawn : null,
        state: state,
      );
    }
    return result;
  }

  /// 마레타(CHANNEL_RESPAWN) 채널 예측
  static ReportHubPrediction channelRespawn(
    ReportTargetPolicy policy,
    ReportChannelStatus? status,
    ReportHubState state,
    DateTime now,
  ) {
    final eventAt = status?.eventAt;
    if (status == null || status.kind == null || eventAt == null) {
      return ReportHubPrediction.unknown;
    }
    if (_invalidatedByMaintenance(state, eventAt)) {
      return ReportHubPrediction.unknown;
    }
    if (status.kind == ReportKind.spotted) {
      return _fromStatus(status, ReportHubPhase.active,
          since: eventAt, state: state);
    }
    final respawn = eventAt.add(policy.respawnDelay ?? Duration.zero);
    if (now.isBefore(respawn)) {
      return _fromStatus(status, ReportHubPhase.waiting,
          since: eventAt, until: respawn, state: state);
    }
    return _fromStatus(status, ReportHubPhase.presumed,
        since: respawn, state: state);
  }

  /// 버프 채널 예측
  static ReportHubPrediction buff(
    ReportTargetPolicy policy,
    ReportChannelStatus? status,
    ReportHubState state,
    DateTime now,
  ) {
    final eventAt = status?.eventAt;
    if (status == null ||
        status.kind != ReportKind.activated ||
        eventAt == null) {
      return ReportHubPrediction.unknown;
    }
    if (_invalidatedByMaintenance(state, eventAt)) {
      return ReportHubPrediction.unknown;
    }
    final end = eventAt.add(policy.lifetime ?? Duration.zero);
    if (!now.isBefore(end)) return ReportHubPrediction.unknown;
    return _fromStatus(status, ReportHubPhase.active,
        since: eventAt, until: end, state: state);
  }

  /// 마레타 채널 정렬: 출현 중 → 출현 추정(경과 짧은 순) → 대기(남은 시간 짧은 순) → 정보 없음
  static int compareRespawn(ReportHubPrediction a, ReportHubPrediction b) {
    int rank(ReportHubPhase phase) => switch (phase) {
          ReportHubPhase.active => 0,
          ReportHubPhase.presumed => 1,
          ReportHubPhase.waiting => 2,
          _ => 3,
        };
    final byRank = rank(a.phase).compareTo(rank(b.phase));
    if (byRank != 0) return byRank;
    return switch (a.phase) {
      // 늦게 시작한 쪽(경과가 짧은 쪽)이 먼저
      ReportHubPhase.active ||
      ReportHubPhase.presumed =>
        _compareNullable(b.since, a.since),
      ReportHubPhase.waiting => _compareNullable(a.until, b.until),
      _ => 0,
    };
  }

  /// 확정된 점검이 진행 중인지 (시작만 있고 종료가 없음, 24시간 이내)
  static bool isMaintenanceInProgress(ReportHubState state, DateTime now) {
    final latest = state.latestMaintenance;
    final startedAt = latest?.startedAt;
    return latest != null &&
        latest.confirmed &&
        latest.endedAt == null &&
        startedAt != null &&
        now.difference(startedAt) < const Duration(hours: 24);
  }

  /// 정기점검일(지역 기준)인데 오늘 서버 열림 제보가 아직 없음 → "서버가 열렸나요?" 유도
  static bool shouldAskServerOpen(
      ReportHubPolicy policy, ReportHubState state, DateTime now) {
    final weekday = policy.regularMaintenanceWeekday;
    if (weekday == null) return false;
    final today = policy.regionLocal(now);
    if (today.weekday != weekday) return false;
    final latest = state.latestMaintenance;
    final endedAt = latest?.endedAt;
    if (endedAt == null) return true;
    final ended = policy.regionLocal(endedAt);
    return !(ended.year == today.year &&
        ended.month == today.month &&
        ended.day == today.day);
  }

  static ReportHubPrediction _fromStatus(
    ReportChannelStatus status,
    ReportHubPhase phase, {
    DateTime? since,
    DateTime? until,
    required ReportHubState state,
  }) {
    return ReportHubPrediction(
      phase: phase,
      since: since,
      until: until,
      lastConfirmedAt: status.updatedAt,
      confirmCount: status.confirmCount,
      reporterId: status.reporterId,
      uncertain:
          status.eventAt != null && _uncertainAfter(state, status.eventAt!),
    );
  }

  /// 확정된 점검이 [basis] 뒤에 있으면 그 예측은 무효
  static bool _invalidatedByMaintenance(ReportHubState state, DateTime basis) {
    final boundary = state.confirmedMaintenanceBoundary;
    return boundary != null && boundary.isAfter(basis);
  }

  /// 미확정 점검 제보가 [basis] 뒤에 있으면 흐리게 표시
  static bool _uncertainAfter(ReportHubState state, DateTime basis) {
    for (final item in state.maintenances.values) {
      final boundary = item.boundary;
      if (!item.canceled &&
          !item.confirmed &&
          boundary != null &&
          boundary.isAfter(basis)) {
        return true;
      }
    }
    return false;
  }

  static int _compareNullable(DateTime? a, DateTime? b) {
    if (a == null && b == null) return 0;
    if (a == null) return 1;
    if (b == null) return -1;
    return a.compareTo(b);
  }
}
