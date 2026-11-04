import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:karanda/data_source/report_hub_api.dart';
import 'package:karanda/enums/report_hub_relation_type.dart';
import 'package:karanda/enums/report_kind.dart';
import 'package:karanda/enums/report_mechanism.dart';
import 'package:karanda/model/report_hub/report_hub_policy.dart';
import 'package:karanda/model/report_hub/report_hub_status.dart';
import 'package:karanda/ui/report_hub/controllers/report_hub_controller.dart';
import 'package:karanda/ui/report_hub/widgets/report_hub_common.dart';
import 'package:karanda/ui/report_hub/widgets/report_hub_target_icon.dart';
import 'package:karanda/ui/report_hub/widgets/reporter_profile_sheet.dart';
import 'package:karanda/utils/report_hub/report_hub_predictor.dart';
import 'package:karanda/utils/result.dart';

/// 대상·채널 하나에 대한 제보 시트. 별도 제보 화면은 없다 — 제보는 현황 항목의 1탭 액션이다.
/// 대상·채널은 진입 문맥이 정하고, 시각은 기본 "방금"이라 대부분 버튼 하나로 끝난다.
Future<void> showReportActionSheet(
  BuildContext context, {
  required ReportHubController controller,
  required ReportTargetPolicy target,
  required String channel,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => _ReportActionSheet(
      pageContext: context,
      controller: controller,
      target: target,
      channel: channel,
    ),
  );
}

ReportHubPrediction reportHubPredictionOf(
  ReportHubController controller,
  ReportTargetPolicy target,
  String channel,
  DateTime now,
) {
  final state = controller.state;
  if (state == null) return ReportHubPrediction.unknown;
  return switch (target.mechanism) {
    ReportMechanism.sharedSchedule =>
      ReportHubPredictor.sharedChannels(target, state, now)[channel] ??
          ReportHubPrediction.unknown,
    ReportMechanism.channelRespawn => ReportHubPredictor.channelRespawn(
        target, state.channelOf(target.target, channel), state, now),
    ReportMechanism.buff => ReportHubPredictor.buff(
        target, state.channelOf(target.target, channel), state, now),
  };
}

class _ReportActionSheet extends StatefulWidget {
  final BuildContext pageContext;
  final ReportHubController controller;
  final ReportTargetPolicy target;
  final String channel;

  const _ReportActionSheet({
    required this.pageContext,
    required this.controller,
    required this.target,
    required this.channel,
  });

  @override
  State<_ReportActionSheet> createState() => _ReportActionSheetState();
}

class _ReportActionSheetState extends State<_ReportActionSheet> {
  /// 발생 시각: 0 = 방금, 5·10 = N분 전
  int _minutesAgo = 0;
  bool _sending = false;
  late Future<ReportHubReportList?> _reports;

  ReportHubController get _controller => widget.controller;

  bool get _buff => widget.target.mechanism == ReportMechanism.buff;

  @override
  void initState() {
    super.initState();
    _reports = _controller.getReports(widget.target.target, widget.channel);
  }

  Future<void> _send({required ReportKind kind, int? remainingMinutes}) async {
    if (_sending) return;
    setState(() => _sending = true);
    final result = await _controller.report(
      target: widget.target.target,
      channel: widget.channel,
      kind: kind,
      eventAt: remainingMinutes == null
          ? _controller.utcNow.subtract(Duration(minutes: _minutesAgo))
          : null,
      remainingMinutes: remainingMinutes,
    );
    if (!mounted) return;
    // 결과 스낵바는 페이지 Scaffold에 뜨므로 시트가 열려 있으면 가려진다 — 성공·실패 모두 시트를 먼저 닫는다
    Navigator.of(context).pop();
    if (widget.pageContext.mounted) {
      showReportHubReportResult(widget.pageContext, _controller, result);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: ListenableBuilder(
          listenable: _controller,
          builder: (context, _) => ReportHubTicker(
            controller: _controller,
            builder: (context, now) {
              final prediction = reportHubPredictionOf(
                  _controller, widget.target, widget.channel, now);
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_buff)
                    ..._buffHeader(context, prediction, now)
                  else
                    ..._bossHeader(context, prediction, now),
                  const SizedBox(height: 8),
                  ReportHubReporterLine(
                    reporter: _controller.reporter(prediction.reporterId),
                    confirmCount: prediction.confirmCount,
                    followed: _controller.isFollowing(prediction.reporterId),
                    lastConfirmedAt: prediction.lastConfirmedAt,
                    now: now,
                    uncertain: prediction.uncertain,
                  ),
                  const SizedBox(height: 16),
                  if (_buff)
                    _buffActions(context, prediction, now)
                  else
                    _bossActions(context, prediction),
                  const Divider(height: 32),
                  _RecentReports(
                    future: _reports,
                    controller: _controller,
                    pageContext: widget.pageContext,
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  List<Widget> _bossHeader(
      BuildContext context, ReportHubPrediction prediction, DateTime now) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final time = reportHubCountdown(context, prediction, now,
        shared: widget.target.mechanism == ReportMechanism.sharedSchedule);
    return [
      Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (ReportHubTargetVisual.hasIcon(widget.target.target))
            ReportHubTargetIcon(
                target: widget.target.target,
                size: 22,
                color: scheme.onSurfaceVariant),
          Text(
            reportHubTargetName(context, widget.target.target),
            style: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              border: Border.all(color: scheme.outlineVariant),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              reportHubChannelName(context, widget.channel),
              style: reportHubSubStyle(context, textTheme.labelLarge)
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      Wrap(
        spacing: 10,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ReportHubPhaseChip(phase: prediction.phase),
          if (time != null)
            ReportHubBigTime(
              value: time.value,
              caption: time.caption,
              style: textTheme.headlineSmall,
            ),
        ],
      ),
    ];
  }

  List<Widget> _buffHeader(
      BuildContext context, ReportHubPrediction prediction, DateTime now) {
    final textTheme = Theme.of(context).textTheme;
    final color = ReportHubTargetVisual.colorOf(
        widget.target.target, Theme.of(context).brightness);
    final until = prediction.until;
    final lifetime = widget.target.lifetime;
    final active = prediction.phase == ReportHubPhase.active && until != null;
    return [
      Row(
        children: [
          ReportHubTargetIconBox(target: widget.target.target, size: 42),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr("reportHub.buffName", namedArgs: {
                    "target": reportHubTargetName(context, widget.target.target)
                  }),
                  style: textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                Text(reportHubChannelName(context, widget.channel),
                    style: reportHubSubStyle(context, textTheme.bodyMedium)),
              ],
            ),
          ),
          if (active)
            Text(
              reportHubDuration(context, until.difference(now)),
              style: reportHubNumber(textTheme.headlineSmall)
                  ?.copyWith(color: color, fontWeight: FontWeight.bold),
            )
          else
            ReportHubPhaseChip(phase: prediction.phase),
        ],
      ),
      if (active && lifetime != null) ...[
        const SizedBox(height: 10),
        LinearProgressIndicator(
          value: (until.difference(now).inSeconds / lifetime.inSeconds)
              .clamp(0.0, 1.0),
          color: color,
          minHeight: 8,
          borderRadius: BorderRadius.circular(4),
        ),
      ],
    ];
  }

  Widget _bossActions(BuildContext context, ReportHubPrediction prediction) {
    final maretta = widget.target.mechanism == ReportMechanism.channelRespawn;
    final spottedLabel = context.tr(maretta
        ? "reportHub.action.marettaSpotted"
        : "reportHub.action.spotted");
    final killedLabel = context.tr(
        maretta ? "reportHub.action.marettaKilled" : "reportHub.action.killed");
    // 이미 출현 중이면 다음 사건은 처치, 아니면 출현 — 상태가 주 액션을 정한다
    final alive = prediction.phase == ReportHubPhase.active;
    const size = Size.fromHeight(56);
    final primaryKind = alive ? ReportKind.killed : ReportKind.spotted;
    final secondaryKind = alive ? ReportKind.spotted : ReportKind.killed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(context.tr("reportHub.whenSeen"),
            style: reportHubSubStyle(
                    context, Theme.of(context).textTheme.labelLarge)
                ?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        SegmentedButton<int>(
          segments: [
            for (final minutes in const [0, 5, 10])
              ButtonSegment(
                value: minutes,
                label: Text(minutes == 0
                    ? context.tr("reportHub.chip.now")
                    : context.tr("reportHub.chip.minutesAgo",
                        namedArgs: {"n": minutes.toString()})),
              ),
          ],
          selected: {_minutesAgo},
          onSelectionChanged: (value) =>
              setState(() => _minutesAgo = value.first),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              flex: 14,
              child: FilledButton(
                style: FilledButton.styleFrom(minimumSize: size),
                onPressed: _sending ? null : () => _send(kind: primaryKind),
                child: Text(alive ? killedLabel : spottedLabel),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 10,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: size),
                onPressed: _sending ? null : () => _send(kind: secondaryKind),
                child: Text(alive ? spottedLabel : killedLabel),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(context.tr("reportHub.cancelHint"),
            style: reportHubMutedStyle(context)),
      ],
    );
  }

  Widget _buffActions(
      BuildContext context, ReportHubPrediction prediction, DateTime now) {
    final lifetime = widget.target.lifetime?.inMinutes ?? 60;
    final chips = [
      for (var minutes = lifetime; minutes > 0; minutes -= 10) minutes
    ];
    final active =
        prediction.phase == ReportHubPhase.active && prediction.until != null;
    final color = ReportHubTargetVisual.colorOf(
        widget.target.target, Theme.of(context).brightness);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (active) ...[
          // 이미 활성이면 지금 남은 시간 그대로 동조
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
              backgroundColor: color,
              foregroundColor: color == null
                  ? null
                  : ThemeData.estimateBrightnessForColor(color) ==
                          Brightness.dark
                      ? Colors.white
                      : Colors.black,
            ),
            onPressed: _sending
                ? null
                : () => _send(
                      kind: ReportKind.activated,
                      remainingMinutes:
                          (prediction.until!.difference(now).inSeconds / 60)
                              .ceil()
                              .clamp(1, lifetime),
                    ),
            child: Text(context.tr("reportHub.stillActive")),
          ),
          const SizedBox(height: 16),
        ],
        Text(
          context.tr(active
              ? "reportHub.remainingQuestionNew"
              : "reportHub.remainingQuestion"),
          style:
              reportHubSubStyle(context, Theme.of(context).textTheme.labelLarge)
                  ?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 2.4,
          children: [
            for (final minutes in chips)
              OutlinedButton(
                onPressed: _sending
                    ? null
                    : () => _send(
                        kind: ReportKind.activated, remainingMinutes: minutes),
                child: Text(
                  context.tr("reportHub.time.minutes",
                      namedArgs: {"n": minutes.toString()}),
                  style: reportHubNumber(null),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _RecentReports extends StatelessWidget {
  final Future<ReportHubReportList?> future;
  final ReportHubController controller;
  final BuildContext pageContext;

  const _RecentReports(
      {required this.future,
      required this.controller,
      required this.pageContext});

  Future<void> _setRelation(
      BuildContext context, int reporterId, ReportHubRelationType? type) async {
    final result = await controller.setRelation(reporterId, type);
    if (result case Error(:final error)) {
      if (context.mounted) Navigator.of(context).pop();
      if (pageContext.mounted) showReportHubFailure(pageContext, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.tr("reportHub.recentReports"),
            style: reportHubSubStyle(
                    context, Theme.of(context).textTheme.labelLarge)
                ?.copyWith(fontWeight: FontWeight.bold)),
        FutureBuilder(
          future: future,
          builder: (context, snapshot) {
            final data = snapshot.data;
            if (data == null) {
              return snapshot.connectionState == ConnectionState.done
                  ? const SizedBox.shrink()
                  : const Padding(
                      padding: EdgeInsets.all(8),
                      child: LinearProgressIndicator());
            }
            final reports =
                data.reports.where((item) => !item.canceled).toList();
            return ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 240),
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final report in reports)
                    _RecentReportRow(
                      reporter: data.reporters[report.reporterId],
                      detail: [
                        context.tr(_kindKey(report.kind)),
                        DateFormat("HH:mm").format(report.eventAt.toLocal()),
                        if (data.reporters[report.reporterId] case final r?)
                          context.tr("reportHub.reportCount",
                              namedArgs: {"n": r.reportCount.toString()}),
                      ].join(" · "),
                      relation: controller.relationOf(report.reporterId),
                      onRelation: (type) =>
                          _setRelation(context, report.reporterId, type),
                      onTap: data.reporters[report.reporterId] == null
                          ? null
                          : () => showReporterProfileSheet(
                                pageContext,
                                reporter: data.reporters[report.reporterId]!,
                                relation:
                                    controller.relationOf(report.reporterId),
                                onRelation: (type) => controller.setRelation(
                                    report.reporterId, type),
                              ),
                    ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  static String _kindKey(ReportKind kind) => switch (kind) {
        ReportKind.spotted => "reportHub.phase.spotted",
        ReportKind.killed => "reportHub.phase.killed",
        ReportKind.activated => "reportHub.phase.buffActive",
        ReportKind.maintenanceStart => "reportHub.reportMaintenanceStart",
        ReportKind.serverOpen => "reportHub.reportServerOpen",
      };
}

class _RecentReportRow extends StatelessWidget {
  final ReporterSummary? reporter;
  final String detail;
  final ReportHubRelationType? relation;
  final void Function(ReportHubRelationType? type) onRelation;
  final VoidCallback? onTap;

  const _RecentReportRow({
    required this.reporter,
    required this.detail,
    required this.relation,
    required this.onRelation,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final avatar = reporter?.avatar;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 54),
        child: Row(
          children: [
            CircleAvatar(
              radius: 16,
              backgroundImage: avatar == null ? null : NetworkImage(avatar),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    reporter?.name ?? "-",
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context)
                        .textTheme
                        .bodyLarge
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  Text(detail,
                      overflow: TextOverflow.ellipsis,
                      style: reportHubNumber(reportHubSubStyle(context))),
                ],
              ),
            ),
            if (reporter != null)
              ReportHubFollowButton(relation: relation, onPressed: onRelation),
          ],
        ),
      ),
    );
  }
}

/// 팔로우 버튼: 팔로우 중이면 외곽선, 아니면 앱 기본 주 버튼(ElevatedButton). 차단했으면 글자만.
class ReportHubFollowButton extends StatelessWidget {
  final ReportHubRelationType? relation;
  final void Function(ReportHubRelationType? type) onPressed;

  const ReportHubFollowButton(
      {super.key, required this.relation, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return switch (relation) {
      ReportHubRelationType.follow => OutlinedButton(
          onPressed: () => onPressed(null),
          child: Text(context.tr("reportHub.following")),
        ),
      ReportHubRelationType.block => Text(context.tr("reportHub.blocked"),
          style: reportHubMutedStyle(context)),
      null => ElevatedButton(
          onPressed: () => onPressed(ReportHubRelationType.follow),
          child: Text(context.tr("reportHub.follow")),
        ),
    };
  }
}
