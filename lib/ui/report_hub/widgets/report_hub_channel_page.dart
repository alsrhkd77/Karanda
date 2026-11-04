import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:karanda/enums/report_mechanism.dart';
import 'package:karanda/model/report_hub/report_hub_policy.dart';
import 'package:karanda/model/report_hub/report_hub_state.dart';
import 'package:karanda/ui/core/theme/dimens.dart';
import 'package:karanda/ui/core/ui/karanda_app_bar.dart';
import 'package:karanda/ui/core/ui/loading_indicator.dart';
import 'package:karanda/ui/report_hub/controllers/report_hub_controller.dart';
import 'package:karanda/ui/report_hub/widgets/report_action_sheet.dart';
import 'package:karanda/ui/report_hub/widgets/report_hub_common.dart';
import 'package:karanda/ui/report_hub/widgets/report_hub_target_icon.dart';
import 'package:karanda/ui/report_hub/widgets/report_hub_page.dart';
import 'package:karanda/utils/report_hub/report_hub_alert_formatter.dart';
import 'package:karanda/utils/report_hub/report_hub_predictor.dart';
import 'package:provider/provider.dart';

/// 채널별 현황: 채널 중심. "그럼 어느 채널로 갈까"에 답한다.
/// 전체 보기는 채널×대상 표(지역별 묶음), 대상을 고르면 켜진 채널만 순서대로 보여준다.
class ReportHubChannelPage extends StatelessWidget {
  final String? target;
  final String? channel;

  const ReportHubChannelPage({super.key, this.target, this.channel});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => ReportHubController(
        service: context.read(),
        initialTarget: target,
        focusChannel: channel,
      ),
      child: Scaffold(
        appBar: KarandaAppBar(title: context.tr("reportHub.channels")),
        body: Consumer<ReportHubController>(
          builder: (context, controller, child) {
            final policy = controller.policy;
            if (controller.available == null ||
                controller.state == null ||
                policy == null) {
              return const LoadingIndicator();
            }
            if (!policy.enabled) return const ReportHubNotAvailable();
            return _ChannelView(controller: controller, policy: policy);
          },
        ),
      ),
    );
  }
}

/// 채널 독립형 대상 (필드·수렵 보스는 현황판에서 본다)
List<ReportTargetPolicy> reportHubChannelTargets(ReportHubPolicy policy) =>
    policy.targets
        .where((item) =>
            item.mechanism == ReportMechanism.channelRespawn ||
            item.mechanism == ReportMechanism.buff)
        .toList();

ReportHubPrediction reportHubChannelPrediction(ReportTargetPolicy target,
        ReportHubState state, String channel, DateTime now) =>
    target.mechanism == ReportMechanism.buff
        ? ReportHubPredictor.buff(
            target, state.channelOf(target.target, channel), state, now)
        : ReportHubPredictor.channelRespawn(
            target, state.channelOf(target.target, channel), state, now);

/// 채널 하나를 눌렀을 때: 대상이 하나면 바로 제보 시트, 여럿이면 대상을 먼저 고른다.
Future<void> openReportHubChannel(
  BuildContext context, {
  required ReportHubController controller,
  required List<ReportTargetPolicy> targets,
  required String channel,
}) async {
  if (targets.length == 1) {
    await showReportActionSheet(context,
        controller: controller, target: targets.single, channel: channel);
    return;
  }
  final now = controller.utcNow;
  final state = controller.state!;
  final selected = await showModalBottomSheet<ReportTargetPolicy>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          ListTile(
            title: Text(reportHubChannelName(context, channel),
                style: Theme.of(context).textTheme.titleLarge),
          ),
          for (final target in targets)
            ListTile(
              leading: ReportHubTargetVisual.hasIcon(target.target)
                  ? ReportHubTargetIcon(target: target.target, size: 20)
                  : null,
              title: Text(reportHubTargetName(context, target.target)),
              trailing: ReportHubPhaseChip(
                phase: reportHubChannelPrediction(target, state, channel, now)
                    .phase,
                buffTarget: target.mechanism == ReportMechanism.buff
                    ? target.target
                    : null,
                dense: true,
              ),
              onTap: () => Navigator.of(sheetContext).pop(target),
            ),
        ],
      ),
    ),
  );
  if (selected != null && context.mounted) {
    await showReportActionSheet(context,
        controller: controller, target: selected, channel: channel);
  }
}

class _ChannelView extends StatelessWidget {
  final ReportHubController controller;
  final ReportHubPolicy policy;

  const _ChannelView({required this.controller, required this.policy});

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final horizontal = Dimens.pageHorizontalPaddingValue(width);
    final targets = reportHubChannelTargets(policy);
    final filterTarget = controller.filter.target == null
        ? null
        : policy.policyOf(controller.filter.target!);
    return ReportHubTicker(
      controller: controller,
      builder: (context, now) {
        final state = controller.state!;
        final activeCount = policy.channels
            .where((channel) => targets.any((target) =>
                reportHubChannelPrediction(target, state, channel, now).phase !=
                ReportHubPhase.unknown))
            .length;
        final caption = switch (filterTarget?.mechanism) {
          null => context.tr("reportHub.caption.table"),
          ReportMechanism.channelRespawn =>
            context.tr("reportHub.sortByRespawn"),
          _ => context.tr("reportHub.caption.byRemaining"),
        };
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(horizontal, 8, horizontal, 0),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    label: Text(context.tr("reportHub.filter.all")),
                    selected: filterTarget == null,
                    onSelected: (_) =>
                        controller.setFilter(ReportHubChannelFilter.all),
                  ),
                  for (final target in targets)
                    ChoiceChip(
                      // 아이콘이 있으면 체크 표시가 아이콘을 가리므로 선택은 배경색으로만 보인다
                      showCheckmark:
                          !ReportHubTargetVisual.hasIcon(target.target),
                      avatar: ReportHubTargetVisual.hasIcon(target.target)
                          ? ReportHubTargetIcon(target: target.target, size: 14)
                          : null,
                      label: Text(reportHubTargetName(context, target.target)),
                      selected: filterTarget?.target == target.target,
                      onSelected: (_) => controller
                          .setFilter(ReportHubChannelFilter(target.target)),
                    ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(horizontal, 4, horizontal + 4, 4),
              child: Row(
                children: [
                  if (filterTarget == null) ...[
                    Checkbox(
                      value: controller.onlyActive,
                      onChanged: (value) =>
                          controller.setOnlyActive(value ?? false),
                    ),
                    GestureDetector(
                      onTap: () =>
                          controller.setOnlyActive(!controller.onlyActive),
                      child: Text(context.tr("reportHub.onlyActive")),
                    ),
                  ] else
                    Flexible(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(caption,
                            style: reportHubMutedStyle(context),
                            overflow: TextOverflow.ellipsis),
                      ),
                    ),
                  const Spacer(),
                  Text(
                    context.tr("reportHub.activeChannels", namedArgs: {
                      "n": activeCount.toString(),
                      "total": policy.channels.length.toString(),
                    }),
                    style: reportHubNumber(reportHubSubStyle(context)),
                  ),
                ],
              ),
            ),
            Expanded(
              child: filterTarget == null
                  ? ReportHubChannelTable(
                      controller: controller,
                      policy: policy,
                      now: now,
                      onlyActive: controller.onlyActive,
                      padding: Dimens.constrainedPagePadding(width),
                    )
                  : _ChannelList(
                      controller: controller,
                      policy: policy,
                      target: filterTarget,
                      now: now,
                      padding: Dimens.constrainedPagePadding(width),
                    ),
            ),
          ],
        );
      },
    );
  }
}

/// 채널×대상 표. 채널은 지역(area)별로 묶고, 버프 칸은 남은 분, 꺼진 칸은 점이다.
/// 현황판 넓은 화면에서도 같은 표를 쓴다.
class ReportHubChannelTable extends StatelessWidget {
  final ReportHubController controller;
  final ReportHubPolicy policy;
  final DateTime now;
  final bool onlyActive;
  final EdgeInsetsGeometry? padding;

  /// false면 스크롤 없이 펼친다(바깥 페이지가 스크롤할 때)
  final bool scrollable;

  const ReportHubChannelTable({
    super.key,
    required this.controller,
    required this.policy,
    required this.now,
    this.onlyActive = false,
    this.padding,
    this.scrollable = true,
  });

  static const double _buffCellWidth = 40;

  @override
  Widget build(BuildContext context) {
    final state = controller.state!;
    final targets = reportHubChannelTargets(policy);
    final respawnTargets = targets
        .where((item) => item.mechanism == ReportMechanism.channelRespawn)
        .toList();
    final buffTargets = targets
        .where((item) => item.mechanism == ReportMechanism.buff)
        .toList();
    final translate = reportHubTranslate(context);
    final sub = reportHubSubStyle(context);
    return LayoutBuilder(builder: (context, constraints) {
      // 넓으면 "마지막 확인" 칸을 붙인다
      final wide = constraints.maxWidth >= 720;
      final children = <Widget>[
        SizedBox(
          height: 36,
          child: Row(
            children: [
              Expanded(
                  flex: 130,
                  child:
                      Text(context.tr("reportHub.column.channel"), style: sub)),
              for (final target in respawnTargets)
                Expanded(
                  flex: 120,
                  child: Text(reportHubTargetName(context, target.target),
                      style: sub, overflow: TextOverflow.ellipsis),
                ),
              for (final target in buffTargets)
                SizedBox(
                  width: _buffCellWidth,
                  child: Center(
                    child: Tooltip(
                      message: reportHubTargetName(context, target.target),
                      child:
                          ReportHubTargetIcon(target: target.target, size: 15),
                    ),
                  ),
                ),
              if (wide)
                Expanded(
                  flex: 80,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: Text(context.tr("reportHub.column.lastConfirmed"),
                        style: sub),
                  ),
                ),
            ],
          ),
        ),
        const Divider(height: 1),
      ];
      final areaSizes = <String, int>{};
      for (final channel in policy.channels) {
        final area = ReportHubText.area(channel, translate);
        areaSizes[area] = (areaSizes[area] ?? 0) + 1;
      }
      var started = false;
      String? currentGroup;
      for (final channel in policy.channels) {
        final predictions = {
          for (final target in targets)
            target: reportHubChannelPrediction(target, state, channel, now),
        };
        final known = predictions.entries
            .where((entry) => entry.value.phase != ReportHubPhase.unknown)
            .toList();
        final active = known.isNotEmpty;
        if (onlyActive && !active) continue;
        // 채널이 하나뿐인 지역(올비아·아르샤 등)은 채널 이름이 곧 지역 이름이라
        // 제목 없이 이어지는 것끼리 한 묶음으로 둔다
        final area = ReportHubText.area(channel, translate);
        final group = areaSizes[area] == 1 ? null : area;
        if (!started || group != currentGroup) {
          started = true;
          currentGroup = group;
          children.add(group == null
              ? const SizedBox(height: 16)
              : Padding(
                  padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
                  child: Text(group,
                      style: reportHubMutedStyle(context)
                          ?.copyWith(fontWeight: FontWeight.bold)),
                ));
        }
        children.add(_TableRow(
          controller: controller,
          channel: channel,
          targets: targets,
          respawnTargets: respawnTargets,
          buffTargets: buffTargets,
          predictions: predictions,
          active: active,
          followed: known
              .any((entry) => controller.isFollowing(entry.value.reporterId)),
          latest: known
              .map((entry) => entry.value.lastConfirmedAt)
              .whereType<DateTime>()
              .fold<DateTime?>(
                  null, (a, b) => a == null || b.isAfter(a) ? b : a),
          now: now,
          wide: wide,
        ));
      }
      children.add(Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
        child: Text(context.tr("reportHub.caption.table"),
            textAlign: TextAlign.end, style: reportHubMutedStyle(context)),
      ));
      if (!scrollable) {
        return Padding(
          padding: padding ?? EdgeInsets.zero,
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children),
        );
      }
      return ListView(padding: padding, children: children);
    });
  }
}

class _TableRow extends StatelessWidget {
  final ReportHubController controller;
  final String channel;
  final List<ReportTargetPolicy> targets;
  final List<ReportTargetPolicy> respawnTargets;
  final List<ReportTargetPolicy> buffTargets;
  final Map<ReportTargetPolicy, ReportHubPrediction> predictions;
  final bool active;
  final bool followed;
  final DateTime? latest;
  final DateTime now;
  final bool wide;

  const _TableRow({
    required this.controller,
    required this.channel,
    required this.targets,
    required this.respawnTargets,
    required this.buffTargets,
    required this.predictions,
    required this.active,
    required this.followed,
    required this.latest,
    required this.now,
    required this.wide,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final focused = controller.focusChannel == channel;
    final row = Row(
      children: [
        Expanded(
          flex: 130,
          child: Row(
            children: [
              Flexible(
                child: Text(
                  reportHubChannelName(context, channel),
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context)
                      .textTheme
                      .titleSmall
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
              ),
              if (followed)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Icon(Icons.star, size: 13, color: scheme.primary),
                ),
            ],
          ),
        ),
        for (final target in respawnTargets)
          Expanded(
            flex: 120,
            child: _respawnCell(context, predictions[target]!),
          ),
        for (final target in buffTargets)
          SizedBox(
            width: ReportHubChannelTable._buffCellWidth,
            height: 30,
            child: _buffCell(context, target, predictions[target]!, brightness),
          ),
        if (wide)
          Expanded(
            flex: 80,
            child: Padding(
              padding: const EdgeInsets.only(left: 12),
              child: latest == null
                  ? const SizedBox.shrink()
                  : Text(
                      context.tr("reportHub.time.ago", namedArgs: {
                        "time":
                            reportHubDuration(context, now.difference(latest!))
                      }),
                      style: reportHubMutedStyle(context),
                      overflow: TextOverflow.ellipsis,
                    ),
            ),
          ),
      ],
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: focused
              ? scheme.primary.withValues(alpha: 0.08)
              : Colors.transparent,
          child: InkWell(
            onTap: () => openReportHubChannel(context,
                controller: controller, targets: targets, channel: channel),
            child: Opacity(
              opacity: active ? 1 : 0.55,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 46),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: row,
                ),
              ),
            ),
          ),
        ),
        const Divider(height: 1),
      ],
    );
  }

  Widget _respawnCell(BuildContext context, ReportHubPrediction prediction) {
    if (prediction.phase == ReportHubPhase.unknown) {
      return Text("–",
          style:
              TextStyle(color: Theme.of(context).colorScheme.outlineVariant));
    }
    final time = reportHubCountdown(context, prediction, now);
    return Row(
      children: [
        ReportHubPhaseChip(
          phase: prediction.phase,
          dense: true,
          label: context.tr("reportHub.phaseShort.${prediction.phase.name}"),
        ),
        if (time != null)
          Flexible(
            child: Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Text(
                time.value,
                overflow: TextOverflow.ellipsis,
                style: reportHubNumber(reportHubSubStyle(context)),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buffCell(BuildContext context, ReportTargetPolicy target,
      ReportHubPrediction prediction, Brightness brightness) {
    final until = prediction.until;
    final color = ReportHubTargetVisual.colorOf(target.target, brightness);
    if (prediction.phase != ReportHubPhase.active ||
        until == null ||
        color == null) {
      return Center(
        child: Text("·",
            style:
                TextStyle(color: Theme.of(context).colorScheme.outlineVariant)),
      );
    }
    final minutes = (until.difference(now).inSeconds / 60).ceil();
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 2),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: ReportHubTargetVisual.tintOf(color, brightness),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        "$minutes",
        style: reportHubNumber(Theme.of(context).textTheme.bodyMedium)
            ?.copyWith(color: color, fontWeight: FontWeight.bold),
      ),
    );
  }
}

/// 대상 하나로 거른 목록: 켜진 채널만. 마레타는 다음 출현 순, 버프는 남은 시간 순.
class _ChannelList extends StatelessWidget {
  final ReportHubController controller;
  final ReportHubPolicy policy;
  final ReportTargetPolicy target;
  final DateTime now;
  final EdgeInsetsGeometry padding;

  const _ChannelList({
    required this.controller,
    required this.policy,
    required this.target,
    required this.now,
    required this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final state = controller.state!;
    final buff = target.mechanism == ReportMechanism.buff;
    final order = {
      for (final (index, channel) in policy.channels.indexed) channel: index
    };
    final rows = [
      for (final channel in policy.channels)
        (
          channel: channel,
          prediction: reportHubChannelPrediction(target, state, channel, now)
        ),
    ].where((row) => row.prediction.phase != ReportHubPhase.unknown).toList()
      // List.sort는 안정 정렬이 아니므로 동순위는 원래 채널 순서를 유지하도록 인덱스로 비교한다
      ..sort((a, b) {
        final compared = buff
            ? b.prediction.until!.compareTo(a.prediction.until!)
            : ReportHubPredictor.compareRespawn(a.prediction, b.prediction);
        return compared != 0
            ? compared
            : order[a.channel]!.compareTo(order[b.channel]!);
      });
    final rest = policy.channels.length - rows.length;
    return ListView(
      padding: padding,
      children: [
        for (final row in rows)
          _ListCard(
            controller: controller,
            target: target,
            channel: row.channel,
            prediction: row.prediction,
            now: now,
          ),
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(context.tr("reportHub.noActiveChannelHint"),
                textAlign: TextAlign.center, style: reportHubSubStyle(context)),
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: Text(
              context.tr("reportHub.restUnknown",
                  namedArgs: {"n": rest.toString()}),
              style: reportHubMutedStyle(context),
            ),
          ),
      ],
    );
  }
}

class _ListCard extends StatelessWidget {
  final ReportHubController controller;
  final ReportTargetPolicy target;
  final String channel;
  final ReportHubPrediction prediction;
  final DateTime now;

  const _ListCard({
    required this.controller,
    required this.target,
    required this.channel,
    required this.prediction,
    required this.now,
  });

  @override
  Widget build(BuildContext context) {
    final buff = target.mechanism == ReportMechanism.buff;
    final brightness = Theme.of(context).brightness;
    final buffColor =
        buff ? ReportHubTargetVisual.colorOf(target.target, brightness) : null;
    final time = reportHubCountdown(context, prediction, now, buff: buff);
    final lifetime = target.lifetime;
    final until = prediction.until;
    final focused = controller.focusChannel == channel;
    return Card(
      shape: focused
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                  color: Theme.of(context).colorScheme.primary, width: 2),
            )
          : null,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showReportActionSheet(context,
            controller: controller, target: target, channel: channel),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      reportHubChannelName(context, channel),
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                  ),
                  ReportHubPhaseChip(
                    phase: prediction.phase,
                    buffTarget: buff ? target.target : null,
                  ),
                  if (time != null)
                    ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 72),
                      child: Text(
                        time.value,
                        textAlign: TextAlign.end,
                        style: reportHubNumber(
                                Theme.of(context).textTheme.titleLarge)
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ),
                ],
              ),
              if (buffColor != null && lifetime != null && until != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: LinearProgressIndicator(
                    value:
                        (until.difference(now).inSeconds / lifetime.inSeconds)
                            .clamp(0.0, 1.0),
                    color: buffColor,
                    minHeight: 6,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              const SizedBox(height: 8),
              ReportHubReporterLine(
                reporter: controller.reporter(prediction.reporterId),
                confirmCount: prediction.confirmCount,
                followed: controller.isFollowing(prediction.reporterId),
                lastConfirmedAt: prediction.lastConfirmedAt,
                now: now,
                uncertain: prediction.uncertain,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
