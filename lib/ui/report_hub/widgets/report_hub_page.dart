import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:karanda/enums/report_kind.dart';
import 'package:karanda/enums/report_mechanism.dart';
import 'package:karanda/model/report_hub/report_hub_policy.dart';
import 'package:karanda/ui/core/theme/dimens.dart';
import 'package:karanda/ui/core/theme/features_icon.dart';
import 'package:karanda/ui/core/ui/karanda_app_bar.dart';
import 'package:karanda/ui/core/ui/loading_indicator.dart';
import 'package:karanda/ui/report_hub/controllers/report_hub_controller.dart';
import 'package:karanda/ui/report_hub/widgets/report_action_sheet.dart';
import 'package:karanda/ui/report_hub/widgets/report_hub_channel_page.dart';
import 'package:karanda/ui/report_hub/widgets/report_hub_common.dart';
import 'package:karanda/ui/report_hub/widgets/report_hub_target_icon.dart';
import 'package:karanda/utils/extension/go_router_extension.dart';
import 'package:karanda/utils/report_hub/report_hub_predictor.dart';
import 'package:provider/provider.dart';

/// 현황판: 대상 중심. "지금 뭐가 떴나 / 언제 뜰 수 있나"에 답한다.
/// 채널 독립형(마레타·버프)은 요약만 보여주고 채널별 현황 페이지로 보낸다.
/// 넓은 화면에서는 왼쪽에 보스, 오른쪽에 채널 표를 나란히 둔다.
class ReportHubPage extends StatelessWidget {
  /// 알림 등에서 진입했을 때의 대상·채널
  final String? target;
  final String? channel;

  const ReportHubPage({super.key, this.target, this.channel});

  static const double _wideBreakpoint = 1000;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => ReportHubController(
        service: context.read(),
        initialTarget: target,
        focusChannel: channel,
      ),
      child: Scaffold(
        appBar: KarandaAppBar(
          // 좁은 화면에서는 아이콘+제목+동작 3개가 넘치므로 아이콘을 뺀다(제목은 AppBar가 말줄임)
          icon: MediaQuery.sizeOf(context).width < Dimens.breakpointCompact
              ? null
              : FeaturesIcon.reportHub,
          title: context.tr("reportHub.reportHub"),
          actions: const [_AppBarActions()],
        ),
        body: Consumer<ReportHubController>(
          builder: (context, controller, child) {
            final policy = controller.policy;
            if (controller.available == null ||
                controller.state == null ||
                policy == null) {
              return const LoadingIndicator();
            }
            if (!policy.enabled) return const ReportHubNotAvailable();
            final shared = [
              _MaintenanceBanner(controller: controller, policy: policy),
              _NowSection(controller: controller, policy: policy),
              ReportHubSectionHeader(
                  title: context.tr("reportHub.section.boss")),
              for (final target
                  in policy.targetsOf(ReportMechanism.sharedSchedule))
                _SharedTargetCard(controller: controller, target: target),
            ];
            return LayoutBuilder(builder: (context, constraints) {
              if (constraints.maxWidth >= _wideBreakpoint) {
                return _WideLayout(
                  controller: controller,
                  policy: policy,
                  left: shared,
                );
              }
              final width = constraints.maxWidth;
              return ListView(
                padding: Dimens.constrainedPagePadding(width),
                children: [
                  ...shared,
                  for (final target
                      in policy.targetsOf(ReportMechanism.channelRespawn))
                    _RespawnSummaryCard(controller: controller, target: target),
                  if (policy.targetsOf(ReportMechanism.buff).isNotEmpty) ...[
                    ReportHubSectionHeader(
                      title: context.tr("reportHub.section.buff"),
                      onMore: () => context.goWithGa("/report-hub/channels"),
                    ),
                    _BuffGrid(controller: controller, policy: policy),
                  ],
                ],
              );
            });
          },
        ),
      ),
    );
  }
}

class _WideLayout extends StatelessWidget {
  final ReportHubController controller;
  final ReportHubPolicy policy;
  final List<Widget> left;

  const _WideLayout(
      {required this.controller, required this.policy, required this.left});

  @override
  Widget build(BuildContext context) {
    // 디자인대로 페이지 전체가 한 번에 스크롤한다(영역별로 스크롤을 나누지 않음)
    return ListView(
      padding: Dimens.pagePadding,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 460,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: left,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ReportHubSectionHeader(
                        title: context.tr("reportHub.channels"),
                        onMore: () => context.goWithGa("/report-hub/channels"),
                      ),
                      ReportHubTicker(
                        controller: controller,
                        builder: (context, now) => ReportHubChannelTable(
                          controller: controller,
                          policy: policy,
                          now: now,
                          scrollable: false,
                          padding: const EdgeInsets.only(bottom: 12),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _AppBarActions extends StatelessWidget {
  const _AppBarActions();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          onPressed: () => context.goWithGa("/report-hub/channels"),
          icon: const Icon(Icons.grid_view),
          tooltip: context.tr("reportHub.channels"),
        ),
        IconButton(
          onPressed: () => context.goWithGa("/report-hub/reporters"),
          icon: const Icon(Icons.groups),
          tooltip: context.tr("reportHub.reporters"),
        ),
        IconButton(
          onPressed: () => context.goWithGa("/report-hub/notifications"),
          icon: const Icon(Icons.notifications_outlined),
          tooltip: context.tr("reportHub.notificationSettings"),
        ),
      ],
    );
  }
}

class ReportHubNotAvailable extends StatelessWidget {
  const ReportHubNotAvailable({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.public_off,
                size: 48, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 12),
            Text(context.tr("reportHub.notAvailable"),
                textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

/// 점검 배너: 진행 중 / 미확정 / 정기점검일 서버 열림 유도 / 평상시(점검 제보만).
/// 점검 제보는 서버 전체 예측을 지우므로 다른 제보보다 확정 기준이 엄격하다(서버 규칙).
class _MaintenanceBanner extends StatelessWidget {
  final ReportHubController controller;
  final ReportHubPolicy policy;

  const _MaintenanceBanner({required this.controller, required this.policy});

  Future<void> _report(BuildContext context, ReportKind kind) async {
    final result = await controller.report(kind: kind);
    if (context.mounted) showReportHubReportResult(context, controller, result);
  }

  String _normalText(BuildContext context) {
    final weekday = policy.regularMaintenanceWeekday;
    final normal = context.tr("reportHub.serverNormal");
    if (weekday == null) return normal;
    // 2024-01-01은 월요일 → 요일 번호만큼 더해 그 요일 이름을 얻는다
    final day = DateFormat.EEEE(context.locale.toString())
        .format(DateTime(2024, 1, weekday));
    return "$normal · ${context.tr("reportHub.nextRegularMaintenance", namedArgs: {
          "day": day
        })}";
  }

  @override
  Widget build(BuildContext context) {
    return ReportHubTicker(
      controller: controller,
      builder: (context, now) {
        final state = controller.state!;
        final textTheme = Theme.of(context).textTheme;
        final inProgress =
            ReportHubPredictor.isMaintenanceInProgress(state, now);
        final latest = state.latestMaintenance;
        final unconfirmed = latest != null &&
            !latest.confirmed &&
            latest.boundary != null &&
            now.difference(latest.boundary!) < const Duration(hours: 24);
        final askOpen =
            ReportHubPredictor.shouldAskServerOpen(policy, state, now);
        final openButton = ElevatedButton(
          onPressed: () => _report(context, ReportKind.serverOpen),
          child: Text(context.tr("reportHub.reportServerOpen")),
        );
        if (inProgress || unconfirmed) {
          return Card(
            color: Theme.of(context).colorScheme.surfaceContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.build_outlined, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          context.tr(inProgress
                              ? "reportHub.maintenanceInProgress"
                              : "reportHub.maintenanceUnconfirmed"),
                          style: textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(context.tr("reportHub.maintenanceReset"),
                      style: reportHubSubStyle(context)),
                  const SizedBox(height: 12),
                  openButton,
                ],
              ),
            ),
          );
        }
        if (askOpen) {
          return Card(
            color: Theme.of(context).colorScheme.surfaceContainer,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(context.tr("reportHub.regularMaintenanceToday"),
                            style: textTheme.bodyLarge
                                ?.copyWith(fontWeight: FontWeight.bold)),
                        Text(context.tr("reportHub.askServerOpenShort"),
                            style: reportHubSubStyle(context)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  openButton,
                ],
              ),
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              Expanded(
                child: Text(_normalText(context),
                    style: reportHubSubStyle(context)),
              ),
              OutlinedButton(
                onPressed: () => _report(context, ReportKind.maintenanceStart),
                child: Text(context.tr("reportHub.reportMaintenanceStart")),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// "지금": 켜져 있는 것만 한눈에. 아무것도 없으면 제보를 유도한다.
class _NowSection extends StatelessWidget {
  final ReportHubController controller;
  final ReportHubPolicy policy;

  const _NowSection({required this.controller, required this.policy});

  @override
  Widget build(BuildContext context) {
    return ReportHubTicker(
      controller: controller,
      builder: (context, now) {
        final state = controller.state!;
        final scheme = Theme.of(context).colorScheme;
        final brightness = Theme.of(context).brightness;
        final items = <(String, Color, Color)>[];
        for (final target in policy.targetsOf(ReportMechanism.sharedSchedule)) {
          if (ReportHubPredictor.shared(target, state, now).phase !=
              ReportHubPhase.active) {
            continue;
          }
          final n = ReportHubPredictor.sharedChannels(target, state, now)
              .values
              .where((item) => item.phase == ReportHubPhase.active)
              .length;
          final name = reportHubTargetName(context, target.target);
          items.add((
            n == 0
                ? name
                : context.tr("reportHub.nowShared",
                    namedArgs: {"target": name, "n": n.toString()}),
            scheme.primary,
            scheme.onPrimary,
          ));
        }
        for (final target in reportHubChannelTargets(policy)) {
          final phases = [
            for (final channel in policy.channels)
              reportHubChannelPrediction(target, state, channel, now).phase,
          ];
          final name = reportHubTargetName(context, target.target);
          final active =
              phases.where((phase) => phase == ReportHubPhase.active).length;
          if (target.mechanism == ReportMechanism.buff) {
            final color =
                ReportHubTargetVisual.colorOf(target.target, brightness);
            if (active > 0 && color != null) {
              items.add((
                context.tr("reportHub.nowShared",
                    namedArgs: {"target": name, "n": active.toString()}),
                ReportHubTargetVisual.tintOf(color, brightness),
                color,
              ));
            }
            continue;
          }
          final presumed =
              phases.where((phase) => phase == ReportHubPhase.presumed).length;
          if (active > 0) {
            items.add((
              context.tr("reportHub.nowSpotted",
                  namedArgs: {"target": name, "n": active.toString()}),
              scheme.primary,
              scheme.onPrimary,
            ));
          }
          if (presumed > 0) {
            items.add((
              context.tr("reportHub.nowPresumed",
                  namedArgs: {"target": name, "n": presumed.toString()}),
              scheme.primaryContainer,
              scheme.onPrimaryContainer,
            ));
          }
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.tr("reportHub.now"),
                  style: reportHubSubStyle(
                          context, Theme.of(context).textTheme.labelLarge)
                      ?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              if (items.isEmpty)
                Text(context.tr("reportHub.nowEmpty"),
                    style: reportHubSubStyle(
                        context, Theme.of(context).textTheme.bodyMedium))
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (text, background, foreground) in items)
                      Container(
                        height: 34,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: background,
                          borderRadius: BorderRadius.circular(17),
                        ),
                        child: Center(
                          widthFactor: 1,
                          child: Text(
                            text,
                            style: reportHubNumber(
                                    Theme.of(context).textTheme.labelLarge)
                                ?.copyWith(
                                    color: foreground,
                                    fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }
}

/// 필드·수렵 보스 카드: 회차 상태 + 큰 시간 + 출현 채널. 채널을 누르면 그 채널 제보 시트.
/// 정보가 없으면 한 줄로 접고 "출현 제보"만 둔다.
class _SharedTargetCard extends StatelessWidget {
  final ReportHubController controller;
  final ReportTargetPolicy target;

  const _SharedTargetCard({required this.controller, required this.target});

  Future<void> _reportOtherChannel(
      BuildContext context, Set<String> known) async {
    final policy = controller.policy!;
    final recent = controller.settings?.recentChannels ?? const [];
    final candidates = [
      ...recent.where((channel) =>
          policy.channels.contains(channel) && !known.contains(channel)),
      ...policy.channels.where(
          (channel) => !recent.contains(channel) && !known.contains(channel)),
    ];
    final channel = await showDialog<String>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: Text(context.tr("reportHub.selectChannel")),
        children: [
          SizedBox(
            width: 320,
            height: 420,
            child: ListView(
              children: [
                for (final item in candidates)
                  ListTile(
                    leading: recent.contains(item)
                        ? const Icon(Icons.history)
                        : null,
                    title: Text(reportHubChannelName(context, item)),
                    onTap: () => Navigator.of(dialogContext).pop(item),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    if (channel != null && context.mounted) {
      await showReportActionSheet(context,
          controller: controller, target: target, channel: channel);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ReportHubTicker(
      controller: controller,
      builder: (context, now) {
        final state = controller.state!;
        final prediction = ReportHubPredictor.shared(target, state, now);
        final channels = ReportHubPredictor.sharedChannels(target, state, now);
        final textTheme = Theme.of(context).textTheme;
        final scheme = Theme.of(context).colorScheme;
        final icon = ReportHubTargetVisual.hasIcon(target.target)
            ? Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ReportHubTargetIcon(
                    target: target.target,
                    size: 22,
                    color: scheme.onSurfaceVariant),
              )
            : null;
        final name = Text(
          reportHubTargetName(context, target.target),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
        );
        if (prediction.phase == ReportHubPhase.unknown && channels.isEmpty) {
          // 정보가 없을 때도 카드 구조(머리 줄 + 본문)는 정보가 있을 때와 같게 두고, 동작 버튼은 오른쪽 끝에 둔다
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      if (icon != null) icon,
                      Expanded(child: name),
                      ReportHubPhaseChip(phase: prediction.phase),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Text(context.tr("reportHub.noReportHint"),
                            style: reportHubSubStyle(context,
                                Theme.of(context).textTheme.bodyMedium)),
                      ),
                      const SizedBox(width: 12),
                      OutlinedButton(
                        onPressed: () => _reportOtherChannel(context, const {}),
                        child: Text(context.tr("reportHub.reportSpawn")),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        }
        final time = reportHubCountdown(context, prediction, now, shared: true);
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (icon != null) icon,
                    Expanded(child: name),
                    ReportHubPhaseChip(phase: prediction.phase),
                  ],
                ),
                if (time != null) ...[
                  const SizedBox(height: 10),
                  ReportHubBigTime(value: time.value, caption: time.caption),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final entry in channels.entries)
                      _ChannelChip(
                        label:
                            "${reportHubChannelName(context, entry.key)} · ${reportHubPhaseLabel(context, entry.value.phase)}",
                        alive: entry.value.phase == ReportHubPhase.active,
                        followed:
                            controller.isFollowing(entry.value.reporterId),
                        onPressed: () => showReportActionSheet(
                          context,
                          controller: controller,
                          target: target,
                          channel: entry.key,
                        ),
                      ),
                    CustomPaint(
                      painter: ReportHubDashedBorderPainter(
                          color: scheme.outlineVariant),
                      child: TextButton.icon(
                        onPressed: () =>
                            _reportOtherChannel(context, channels.keys.toSet()),
                        icon: const Icon(Icons.add, size: 18),
                        label: Text(context.tr("reportHub.otherChannel")),
                      ),
                    ),
                  ],
                ),
                const Divider(height: 24),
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
        );
      },
    );
  }
}

/// 출현 채널 버튼. 출현 중은 primaryContainer, 처치·소멸은 테두리+취소선.
class _ChannelChip extends StatelessWidget {
  final String label;
  final bool alive;
  final bool followed;
  final VoidCallback onPressed;

  const _ChannelChip({
    required this.label,
    required this.alive,
    required this.followed,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final foreground = alive ? scheme.onPrimaryContainer : scheme.outline;
    return Material(
      color: alive ? scheme.primaryContainer : Colors.transparent,
      shape: StadiumBorder(
        side:
            alive ? BorderSide.none : BorderSide(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (followed)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Icon(Icons.star, size: 14, color: foreground),
                ),
              Text(
                label,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: foreground,
                      fontWeight: FontWeight.bold,
                      decoration: alive ? null : TextDecoration.lineThrough,
                      decorationColor: foreground,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 마레타 요약: 단계별 채널 수 + "다음 출현 순" 상위 3채널. 전체는 채널별 현황에서 본다.
class _RespawnSummaryCard extends StatelessWidget {
  final ReportHubController controller;
  final ReportTargetPolicy target;

  const _RespawnSummaryCard({required this.controller, required this.target});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: ReportHubTicker(
          controller: controller,
          builder: (context, now) {
            final state = controller.state!;
            final policy = controller.policy!;
            final scheme = Theme.of(context).colorScheme;
            final order = {
              for (final (index, channel) in policy.channels.indexed)
                channel: index
            };
            final rows = [
              for (final channel in policy.channels)
                (
                  channel: channel,
                  prediction:
                      reportHubChannelPrediction(target, state, channel, now)
                ),
            ]
                .where((row) => row.prediction.phase != ReportHubPhase.unknown)
                .toList()
              ..sort((a, b) {
                final compared = ReportHubPredictor.compareRespawn(
                    a.prediction, b.prediction);
                return compared != 0
                    ? compared
                    : order[a.channel]!.compareTo(order[b.channel]!);
              });
            int count(ReportHubPhase phase) =>
                rows.where((row) => row.prediction.phase == phase).length;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        reportHubTargetName(context, target.target),
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ),
                    TextButton(
                      onPressed: () => context.goWithGa(
                        "/report-hub/channels?${Uri(queryParameters: {
                              "target": target.target
                            }).query}",
                      ),
                      child: Text("${context.tr("reportHub.viewChannels")} ›"),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    for (final (index, (phase, background, foreground)) in [
                      (ReportHubPhase.active, scheme.primary, scheme.onPrimary),
                      (
                        ReportHubPhase.presumed,
                        scheme.primaryContainer,
                        scheme.onPrimaryContainer
                      ),
                      (
                        ReportHubPhase.waiting,
                        scheme.surfaceContainerHigh,
                        scheme.onSurfaceVariant
                      ),
                    ].indexed) ...[
                      if (index > 0) const SizedBox(width: 6),
                      Expanded(
                        child: _CountBox(
                          count: count(phase),
                          label: reportHubPhaseLabel(context, phase),
                          background: background,
                          foreground: foreground,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                for (final row in rows.take(3)) ...[
                  const Divider(height: 1),
                  SizedBox(
                    height: 44,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            reportHubChannelName(context, row.channel),
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .bodyLarge
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ),
                        ReportHubPhaseChip(
                            phase: row.prediction.phase, dense: true),
                        ConstrainedBox(
                          constraints: const BoxConstraints(minWidth: 72),
                          child: Text(
                            reportHubCountdown(context, row.prediction, now)
                                    ?.value ??
                                "",
                            textAlign: TextAlign.end,
                            style: reportHubNumber(reportHubSubStyle(context,
                                Theme.of(context).textTheme.bodyLarge)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _CountBox extends StatelessWidget {
  final int count;
  final String label;
  final Color background;
  final Color foreground;

  const _CountBox({
    required this.count,
    required this.label,
    required this.background,
    required this.foreground,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final empty = count == 0;
    final color = empty ? scheme.outline : foreground;
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: empty ? null : background,
        borderRadius: BorderRadius.circular(10),
        border: empty ? Border.all(color: scheme.outlineVariant) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text("$count",
              style: reportHubNumber(textTheme.titleLarge)
                  ?.copyWith(color: color, fontWeight: FontWeight.bold)),
          Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.labelSmall?.copyWith(color: color)),
        ],
      ),
    );
  }
}

/// 버프 요약 격자: 종류별 켜진 채널 수와 남은 시간이 긴 상위 2채널.
class _BuffGrid extends StatelessWidget {
  final ReportHubController controller;
  final ReportHubPolicy policy;

  const _BuffGrid({required this.controller, required this.policy});

  @override
  Widget build(BuildContext context) {
    final targets = policy.targetsOf(ReportMechanism.buff);
    return LayoutBuilder(builder: (context, constraints) {
      final columns = constraints.maxWidth >= Dimens.breakpointMedium ? 4 : 2;
      final rows = <Widget>[];
      for (var i = 0; i < targets.length; i += columns) {
        rows.add(IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var j = i; j < i + columns; j++)
                Expanded(
                  child: j < targets.length
                      ? _BuffCard(controller: controller, target: targets[j])
                      : const SizedBox.shrink(),
                ),
            ],
          ),
        ));
      }
      return Column(children: rows);
    });
  }
}

class _BuffCard extends StatelessWidget {
  final ReportHubController controller;
  final ReportTargetPolicy target;

  const _BuffCard({required this.controller, required this.target});

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final color = ReportHubTargetVisual.colorOf(target.target, brightness);
    final lifetime = target.lifetime;
    final textTheme = Theme.of(context).textTheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.goWithGa(
          "/report-hub/channels?${Uri(queryParameters: {
                "target": target.target
              }).query}",
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: ReportHubTicker(
            controller: controller,
            builder: (context, now) {
              final state = controller.state!;
              final policy = controller.policy!;
              final active = [
                for (final channel in policy.channels)
                  (
                    channel: channel,
                    prediction:
                        reportHubChannelPrediction(target, state, channel, now)
                  ),
              ]
                  .where((row) =>
                      row.prediction.phase == ReportHubPhase.active &&
                      row.prediction.until != null)
                  .toList()
                ..sort((a, b) =>
                    b.prediction.until!.compareTo(a.prediction.until!));
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      ReportHubTargetIconBox(target: target.target),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          reportHubTargetName(context, target.target),
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodyLarge
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ),
                      Text(
                        context.tr("reportHub.channelCount",
                            namedArgs: {"n": active.length.toString()}),
                        style: reportHubNumber(reportHubSubStyle(context)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (active.isEmpty)
                    Text(context.tr("reportHub.noActiveChannel"),
                        style: reportHubMutedStyle(context)),
                  for (final row in active.take(2))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  reportHubChannelName(context, row.channel),
                                  overflow: TextOverflow.ellipsis,
                                  style: textTheme.bodyMedium,
                                ),
                              ),
                              Text(
                                reportHubDuration(context,
                                    row.prediction.until!.difference(now)),
                                style: reportHubNumber(textTheme.bodyMedium)
                                    ?.copyWith(
                                        color: color,
                                        fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                          if (lifetime != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: LinearProgressIndicator(
                                value: (row.prediction.until!
                                            .difference(now)
                                            .inSeconds /
                                        lifetime.inSeconds)
                                    .clamp(0.0, 1.0),
                                color: color,
                                minHeight: 4,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
