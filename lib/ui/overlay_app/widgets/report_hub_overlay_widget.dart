import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:karanda/enums/overlay_features.dart';
import 'package:karanda/ui/overlay_app/controllers/report_hub_overlay_controller.dart';
import 'package:karanda/ui/overlay_app/widgets/overlay_widget.dart';
import 'package:karanda/ui/report_hub/widgets/report_hub_common.dart';
import 'package:karanda/ui/report_hub/widgets/report_hub_target_icon.dart';
import 'package:karanda/utils/report_hub/report_hub_alert_formatter.dart';
import 'package:karanda/utils/report_hub/report_hub_overlay_entries.dart';
import 'package:karanda/utils/report_hub/report_hub_predictor.dart';
import 'package:provider/provider.dart';

/// Reporter Hub 오버레이 (표시 전용). 대상 · 상태 배지 · 시간, 보조 줄에 출현 채널/설명.
/// 색은 오버레이 테마(overlayAppTheme, 다크 고정)를 그대로 따른다.
class ReportHubOverlayWidget extends StatelessWidget {
  final double height;

  const ReportHubOverlayWidget({super.key, required this.height});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => ReportHubOverlayController(
        key: OverlayFeatures.reportHub,
        defaultRect: Rect.fromLTWH(2, height / 2 - 100, 320, 200),
        constraints: const BoxConstraints(minWidth: 200, minHeight: 80),
        service: context.read(),
        timeRepository: context.read(),
      ),
      child: Consumer(
        builder: (context, ReportHubOverlayController controller, child) {
          return OverlayWidget(
            resizable: controller.editMode,
            show: controller.show,
            opacity: controller.opacity,
            feature: controller.key,
            boxController: controller.boxController,
            contentBuilder: (context, rect, flip) {
              if (controller.entries.isEmpty) {
                return Center(
                    child: Text(context.tr("reportHub.overlayEmpty")));
              }
              return ListView(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  for (final entry in controller.entries)
                    _EntryRow(entry: entry, now: controller.now),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  final ReportHubOverlayEntry entry;
  final DateTime now;

  const _EntryRow({required this.entry, required this.now});

  @override
  Widget build(BuildContext context) {
    final phase = entry.phaseAt(now);
    if (phase == ReportHubPhase.unknown) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final passed = entry.until != null && !now.isBefore(entry.until!);
    final String? time = switch (phase) {
      ReportHubPhase.waiting ||
      ReportHubPhase.active ||
      ReportHubPhase.possible when entry.until != null && !passed =>
        ReportHubText.clock(entry.until!.difference(now)),
      ReportHubPhase.presumed when passed && entry.until != null =>
        "+${ReportHubText.clock(now.difference(entry.until!))}",
      ReportHubPhase.presumed ||
      ReportHubPhase.active when entry.since != null =>
        "+${ReportHubText.clock(now.difference(entry.since!))}",
      _ => null,
    };
    final caption = switch (phase) {
      ReportHubPhase.active => context.tr("reportHub.caption.despawn"),
      ReportHubPhase.waiting => context.tr("reportHub.caption.untilPossible"),
      ReportHubPhase.possible when entry.until != null => context
            .tr("reportHub.time.possibleUntil", namedArgs: {
          "time": DateFormat("HH:mm").format(entry.until!.toLocal())
        }),
      _ => null,
    };
    // 출현 중일 때 출현이 제보된 채널을 설명 앞에 붙인다
    final sub = [
      if (phase == ReportHubPhase.active && entry.detail.isNotEmpty)
        entry.detail,
      if (caption != null) caption,
    ].join(" · ");
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              if (ReportHubTargetVisual.hasIcon(entry.target))
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ReportHubTargetIcon(
                      target: entry.target, size: 18, color: scheme.onSurface),
                ),
              Expanded(
                child: Text(
                  entry.label,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodyLarge
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(width: 8),
              ReportHubPhaseChip(phase: phase, dense: true),
              if (time != null)
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 72),
                  child: Text(
                    time,
                    textAlign: TextAlign.end,
                    style: reportHubNumber(textTheme.bodyLarge)?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: phase == ReportHubPhase.possible
                          ? scheme.primary
                          : null,
                    ),
                  ),
                ),
            ],
          ),
          if (sub.isNotEmpty)
            Text(
              sub,
              overflow: TextOverflow.ellipsis,
              style: reportHubSubStyle(context),
            ),
        ],
      ),
    );
  }
}
