import 'dart:convert';

import 'package:karanda/enums/report_mechanism.dart';
import 'package:karanda/model/report_hub/report_hub_policy.dart';
import 'package:karanda/model/report_hub/report_hub_state.dart';
import 'package:karanda/utils/report_hub/report_hub_alert_formatter.dart';
import 'package:karanda/utils/report_hub/report_hub_predictor.dart';

/// 오버레이 한 줄. 오버레이는 별도 엔진이라 메인이 계산한 결과만 받는다.
/// 카운트다운은 오버레이가 자기 시계로 그리고, [until]이 지나면 [nextPhase]로 넘어간다
/// (상태가 바뀔 때만 전송하고 주기적으로 보내지 않기 위해).
class ReportHubOverlayEntry {
  /// 대상 코드 (아이콘 표시용)
  final String target;

  /// 메인에서 사용자 언어로 만든 대상 이름
  final String label;

  /// 보조 줄 (출현 중인 채널 목록). 없으면 빈 문자열.
  final String detail;
  final ReportHubPhase phase;
  final DateTime? since;
  final DateTime? until;
  final ReportHubPhase? nextPhase;

  const ReportHubOverlayEntry({
    required this.target,
    required this.label,
    this.detail = "",
    required this.phase,
    this.since,
    this.until,
    this.nextPhase,
  });

  factory ReportHubOverlayEntry.fromJson(Map json) {
    DateTime? parse(String? value) =>
        value == null ? null : DateTime.parse(value).toUtc();
    return ReportHubOverlayEntry(
      target: json["target"] ?? "",
      label: json["label"],
      detail: json["detail"] ?? "",
      phase: ReportHubPhase.values.byName(json["phase"]),
      since: parse(json["since"]),
      until: parse(json["until"]),
      nextPhase: json["nextPhase"] == null
          ? null
          : ReportHubPhase.values.byName(json["nextPhase"]),
    );
  }

  Map toJson() => {
        "target": target,
        "label": label,
        "detail": detail,
        "phase": phase.name,
        "since": since?.toIso8601String(),
        "until": until?.toIso8601String(),
        "nextPhase": nextPhase?.name,
      };

  /// [now] 기준 실제 표시 단계 (until이 지났으면 다음 단계)
  ReportHubPhase phaseAt(DateTime now) {
    if (until != null && nextPhase != null && !now.isBefore(until!)) {
      return nextPhase!;
    }
    return phase;
  }
}

/// 오버레이 목록 생성.
///
/// 오버레이에는 **필드·수렵 보스(SHARED_SCHEDULE)만** 보여준다. 마레타·버프는 채널을 골라 이동하는
/// 정보라 앱 화면에서 보고, 게임 중 오버레이에는 띄우지 않는다(디자인 결정 2026-11-01).
abstract final class ReportHubOverlayEntries {
  static List<ReportHubOverlayEntry> build({
    required ReportHubPolicy policy,
    required ReportHubState state,
    required Set<String> targets,
    required DateTime now,
    required ReportHubTranslate translate,
  }) {
    final result = <ReportHubOverlayEntry>[];
    for (final target in policy.targets.where((item) =>
        item.mechanism == ReportMechanism.sharedSchedule &&
        targets.contains(item.target))) {
      final prediction = ReportHubPredictor.shared(target, state, now);
      if (prediction.phase == ReportHubPhase.unknown) continue;
      // 출현 중이면 출현이 제보된 채널을 함께 보여준다
      final liveChannels = prediction.phase == ReportHubPhase.active
          ? ReportHubPredictor.sharedChannels(target, state, now)
              .entries
              .where((entry) => entry.value.phase == ReportHubPhase.active)
              .map((entry) => ReportHubText.channel(entry.key, translate))
              .toList()
          : const <String>[];
      result.add(ReportHubOverlayEntry(
        target: target.target,
        label: ReportHubText.target(target.target, translate),
        detail: liveChannels.join(" · "),
        phase: prediction.phase,
        since: prediction.since,
        until: prediction.until,
        nextPhase: switch (prediction.phase) {
          ReportHubPhase.active => ReportHubPhase.waiting,
          ReportHubPhase.waiting => ReportHubPhase.possible,
          ReportHubPhase.possible => ReportHubPhase.unknown,
          _ => null,
        },
      ));
    }
    return result;
  }

  static String encode(List<ReportHubOverlayEntry> entries) =>
      jsonEncode(entries.map((entry) => entry.toJson()).toList());

  static List<ReportHubOverlayEntry> decode(String data) =>
      [for (Map item in jsonDecode(data)) ReportHubOverlayEntry.fromJson(item)];
}
