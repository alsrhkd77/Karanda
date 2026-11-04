import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:karanda/data_source/report_hub_api.dart';
import 'package:karanda/model/report_hub/report_hub_status.dart';
import 'package:karanda/ui/core/ui/snack_bar_kit.dart';
import 'package:karanda/ui/report_hub/controllers/report_hub_controller.dart';
import 'package:karanda/ui/report_hub/widgets/report_hub_target_icon.dart';
import 'package:karanda/utils/report_hub/report_hub_alert_formatter.dart';
import 'package:karanda/utils/report_hub/report_hub_predictor.dart';
import 'package:karanda/utils/result.dart';

// 색 규칙: 테마(ColorScheme)에 있는 색은 직접 정하지 않고 위젯 기본값이나 colorScheme을 참조한다.
// 상태는 primary 계열(출현 중=primary, 출현 추정=primaryContainer, 출현 가능=primary 점선),
// 대기는 surfaceContainerHigh. 테마에 없는 고정 색은 버프 색뿐이다(ReportHubTargetVisual).
// 글꼴은 사용자 설정(textTheme)을 따르므로 fontFamily를 지정하지 않고 textTheme에서 copyWith한다.

/// 화면용 번역 조회 (키가 없으면 null → 코드를 다듬어 표시)
ReportHubTranslate reportHubTranslate(BuildContext context) {
  return (key) {
    final value = context.tr(key);
    return value == key ? null : value;
  };
}

String reportHubTargetName(BuildContext context, String code) =>
    ReportHubText.target(code, reportHubTranslate(context));

String reportHubChannelName(BuildContext context, String code) =>
    ReportHubText.channel(code, reportHubTranslate(context));

/// "1시간 5분" / "12분" 형식. 1분 미만은 1분으로 올린다(카운트다운이 0으로 보이지 않게).
String reportHubDuration(BuildContext context, Duration value) {
  final minutes = value.isNegative ? 0 : (value.inSeconds / 60).ceil();
  if (minutes >= 60) {
    return context.tr("reportHub.time.hoursMinutes", namedArgs: {
      "h": (minutes ~/ 60).toString(),
      "m": (minutes % 60).toString(),
    });
  }
  return context
      .tr("reportHub.time.minutes", namedArgs: {"n": minutes.toString()});
}

/// 시간·숫자는 고정폭 글꼴 대신 tabular figures로 자리를 고정한다(사용자 글꼴 유지).
TextStyle? reportHubNumber(TextStyle? style) => (style ?? const TextStyle())
    .copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

/// 보조 글자 (onSurfaceVariant)
TextStyle? reportHubSubStyle(BuildContext context, [TextStyle? base]) =>
    (base ?? Theme.of(context).textTheme.bodySmall)
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);

/// 흐린 글자 (outline)
TextStyle? reportHubMutedStyle(BuildContext context, [TextStyle? base]) =>
    (base ?? Theme.of(context).textTheme.bodySmall)
        ?.copyWith(color: Theme.of(context).colorScheme.outline);

/// 시계 스트림을 구독해 [builder]만 다시 그린다(페이지 전체를 매초 다시 그리지 않도록).
class ReportHubTicker extends StatelessWidget {
  final ReportHubController controller;
  final Widget Function(BuildContext context, DateTime now) builder;

  const ReportHubTicker(
      {super.key, required this.controller, required this.builder});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DateTime>(
      stream: controller.utcTimeStream,
      initialData: controller.utcNow,
      builder: (context, snapshot) =>
          builder(context, snapshot.data ?? controller.utcNow),
    );
  }
}

String reportHubPhaseLabel(BuildContext context, ReportHubPhase phase,
    {bool buff = false}) {
  if (buff && phase == ReportHubPhase.active) {
    return context.tr("reportHub.phase.buffActive");
  }
  return context.tr("reportHub.phase.${phase.name}");
}

/// 단계별 시간 설명 ("재출현까지 12분" 등)
String? reportHubTimeText(
  BuildContext context,
  ReportHubPrediction prediction,
  DateTime now, {
  bool buff = false,
  bool shared = false,
}) {
  final until = prediction.until;
  final since = prediction.since;
  String time(Duration value) => reportHubDuration(context, value);
  return switch (prediction.phase) {
    ReportHubPhase.active when buff && until != null => context.tr(
        "reportHub.time.remaining",
        namedArgs: {"time": time(until.difference(now))}),
    ReportHubPhase.active when until != null => context.tr(
        "reportHub.time.despawnIn",
        namedArgs: {"time": time(until.difference(now))}),
    ReportHubPhase.active when since != null => context.tr(
        "reportHub.time.elapsed",
        namedArgs: {"time": time(now.difference(since))}),
    ReportHubPhase.waiting when until != null && shared => context.tr(
        "reportHub.time.untilPossible",
        namedArgs: {"time": time(until.difference(now))}),
    ReportHubPhase.waiting when until != null => context.tr(
        "reportHub.time.respawnIn",
        namedArgs: {"time": time(until.difference(now))}),
    ReportHubPhase.possible when until != null => context.tr(
        "reportHub.time.possibleUntil",
        namedArgs: {"time": DateFormat("HH:mm").format(until.toLocal())}),
    ReportHubPhase.presumed when since != null => context.tr(
        "reportHub.time.elapsed",
        namedArgs: {"time": time(now.difference(since))}),
    _ => null,
  };
}

/// 큰 시간 표기와 설명. 카운트다운은 "27:14", 경과는 "+12분", 버프는 "42분".
({String value, String? caption})? reportHubCountdown(
  BuildContext context,
  ReportHubPrediction prediction,
  DateTime now, {
  bool buff = false,
  bool shared = false,
}) {
  final until = prediction.until;
  final since = prediction.since;
  return switch (prediction.phase) {
    ReportHubPhase.active when buff && until != null => (
        value: reportHubDuration(context, until.difference(now)),
        caption: context.tr("reportHub.caption.remaining"),
      ),
    ReportHubPhase.active when until != null => (
        value: ReportHubText.clock(until.difference(now)),
        caption: context.tr("reportHub.caption.despawn"),
      ),
    ReportHubPhase.active when since != null => (
        value: "+${reportHubDuration(context, now.difference(since))}",
        caption: context.tr("reportHub.caption.sinceSpotted"),
      ),
    ReportHubPhase.waiting when until != null => (
        value: ReportHubText.clock(until.difference(now)),
        caption: context.tr(shared
            ? "reportHub.caption.untilPossible"
            : "reportHub.caption.respawn"),
      ),
    ReportHubPhase.possible when until != null => (
        value: ReportHubText.clock(until.difference(now)),
        caption: context.tr("reportHub.caption.possible", namedArgs: {
          "time": DateFormat("HH:mm").format(until.toLocal()),
        }),
      ),
    ReportHubPhase.presumed when since != null => (
        value: "+${reportHubDuration(context, now.difference(since))}",
        caption: context.tr("reportHub.caption.sinceRespawn"),
      ),
    _ => null,
  };
}

/// 상태 배지. 누를 수 없는 표시라 작은 알약 모양만 쓴다(버튼과 구분).
class ReportHubPhaseChip extends StatelessWidget {
  final ReportHubPhase phase;

  /// 버프 대상 코드. 지정하면 활성 상태를 버프 색으로 그린다.
  final String? buffTarget;
  final bool dense;

  /// 기본 단계 이름 대신 쓸 문구 (좁은 칸의 짧은 이름 등)
  final String? label;

  const ReportHubPhaseChip({
    super.key,
    required this.phase,
    this.buffTarget,
    this.dense = false,
    this.label,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final buffColor = buffTarget == null
        ? null
        : ReportHubTargetVisual.colorOf(buffTarget!, brightness);
    final (Color? background, Color foreground, BoxBorder? border) =
        switch (phase) {
      ReportHubPhase.active when buffColor != null => (
          ReportHubTargetVisual.tintOf(buffColor, brightness),
          buffColor,
          null
        ),
      ReportHubPhase.active => (scheme.primary, scheme.onPrimary, null),
      ReportHubPhase.presumed => (
          scheme.primaryContainer,
          scheme.onPrimaryContainer,
          null
        ),
      ReportHubPhase.possible => (null, scheme.primary, null),
      ReportHubPhase.waiting => (
          scheme.surfaceContainerHigh,
          scheme.onSurfaceVariant,
          null
        ),
      ReportHubPhase.ended => (
          null,
          scheme.outline,
          Border.all(color: scheme.outlineVariant)
        ),
      ReportHubPhase.unknown => (null, scheme.outline, null),
    };
    final text = Text(
      label ?? reportHubPhaseLabel(context, phase, buff: buffTarget != null),
      maxLines: 1,
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: foreground,
            fontWeight:
                phase == ReportHubPhase.unknown ? null : FontWeight.bold,
            decoration: phase == ReportHubPhase.ended
                ? TextDecoration.lineThrough
                : null,
            decorationColor: foreground,
          ),
    );
    final child = Container(
      height: dense ? 24 : 26,
      padding: EdgeInsets.symmetric(horizontal: dense ? 8 : 10),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(13),
        border: border,
      ),
      // 너비는 글자만큼 (Wrap 안에서 늘어나지 않게)
      child: Center(widthFactor: 1, child: text),
    );
    if (phase != ReportHubPhase.possible) return child;
    return CustomPaint(
      painter: ReportHubDashedBorderPainter(color: scheme.primary),
      child: child,
    );
  }
}

/// 점선 둥근 테두리 ("출현 가능" 배지, "+ 다른 채널" 버튼)
class ReportHubDashedBorderPainter extends CustomPainter {
  final Color color;
  final double radius;

  const ReportHubDashedBorderPainter({required this.color, this.radius = 999});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final r = radius.clamp(0, size.height / 2).toDouble();
    final path = Path()
      ..addRRect(
          RRect.fromRectAndRadius(rect.deflate(0.5), Radius.circular(r)));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        canvas.drawPath(metric.extractPath(distance, distance + 4), paint);
        distance += 7;
      }
    }
  }

  @override
  bool shouldRepaint(ReportHubDashedBorderPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}

/// 큰 시간 + 설명 ("27:14 후 소멸")
class ReportHubBigTime extends StatelessWidget {
  final String value;
  final String? caption;
  final TextStyle? style;
  final Color? color;

  const ReportHubBigTime({
    super.key,
    required this.value,
    this.caption,
    this.style,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Wrap(
      spacing: 8,
      crossAxisAlignment: WrapCrossAlignment.end,
      children: [
        Text(
          value,
          style: reportHubNumber(style ?? textTheme.headlineMedium)?.copyWith(
              fontWeight: FontWeight.bold, color: color, height: 1.1),
        ),
        if (caption != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Text(caption!,
                style: reportHubSubStyle(context, textTheme.bodyMedium)),
          ),
      ],
    );
  }
}

/// 제보자 줄: 이름 · 제보 N회 +동조 ··· 마지막 확인. 팔로우한 제보자는 별(primary).
/// 신뢰 판단 근거(누가, 얼마나 제보했고, 몇 명이 확인했나)를 한 줄에 모은다.
class ReportHubReporterLine extends StatelessWidget {
  final ReporterSummary? reporter;
  final int confirmCount;
  final bool followed;
  final DateTime? lastConfirmedAt;
  final DateTime now;
  final bool uncertain;

  const ReportHubReporterLine({
    super.key,
    this.reporter,
    this.confirmCount = 0,
    this.followed = false,
    this.lastConfirmedAt,
    required this.now,
    this.uncertain = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final sub = reportHubSubStyle(context);
    final fresh = <String>[
      if (lastConfirmedAt != null)
        context.tr("reportHub.time.lastConfirmed", namedArgs: {
          "time": reportHubDuration(context, now.difference(lastConfirmedAt!))
        }),
      if (uncertain) context.tr("reportHub.uncertain"),
    ].join(" · ");
    if (reporter == null && fresh.isEmpty) return const SizedBox.shrink();
    // 좁으면 신선도가 다음 줄로 내려간다(이름이 잘리지 않게)
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 2,
      children: [
        if (reporter != null)
          Row(mainAxisSize: MainAxisSize.min, children: [
            if (followed)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Icon(Icons.star, size: 14, color: scheme.primary),
              ),
            CircleAvatar(
              radius: 9,
              backgroundImage: reporter!.avatar == null
                  ? null
                  : NetworkImage(reporter!.avatar!),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                reporter!.name,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            Text(
              " · ${context.tr("reportHub.reportCount", namedArgs: {
                    "n": reporter!.reportCount.toString()
                  })}",
              style: reportHubNumber(sub),
            ),
            if (confirmCount > 1)
              Text(
                " ${context.tr("reportHub.confirmed", namedArgs: {
                      "n": (confirmCount - 1).toString()
                    })}",
                style: reportHubNumber(sub)?.copyWith(color: scheme.primary),
              ),
          ]),
        if (fresh.isNotEmpty) Text(fresh, style: sub),
      ],
    );
  }
}

/// 섹션 제목 + "채널별 보기 ›"
class ReportHubSectionHeader extends StatelessWidget {
  final String title;
  final VoidCallback? onMore;

  const ReportHubSectionHeader({super.key, required this.title, this.onMore});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 0, 0),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
          ),
          if (onMore != null)
            TextButton(
              onPressed: onMore,
              child: Text("${context.tr("reportHub.viewChannels")} ›"),
            ),
        ],
      ),
    );
  }
}

/// 제보 결과 처리: 성공이면 5초 취소 스낵바(확인 다이얼로그 대신), 실패면 사유 표시.
void showReportHubReportResult(
  BuildContext context,
  ReportHubController controller,
  Result<ReportHubReportResult> result,
) {
  final messenger = ScaffoldMessenger.of(context);
  switch (result) {
    case Ok(:final value):
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(
        duration: const Duration(seconds: 5),
        content: Text(context.tr("reportHub.reported")),
        action: SnackBarAction(
          label: context.tr("reportHub.undo"),
          onPressed: () async {
            final canceled = await controller.cancel(value.report.id);
            if (canceled is Ok && context.mounted) {
              messenger.showSnackBar(
                  SnackBar(content: Text(context.tr("reportHub.canceled"))));
            }
          },
        ),
      ));
    case Error(:final error):
      showReportHubFailure(context, error);
  }
}

void showReportHubFailure(BuildContext context, Exception error) {
  final failure =
      error is ReportHubException ? error.failure : ReportHubFailure.failed;
  switch (failure) {
    case ReportHubFailure.needLogin:
      SnackBarKit.of(context).needLogin();
    case ReportHubFailure.tooManyRequests:
      SnackBarKit.of(context).failed(context.tr("reportHub.tooManyRequests"));
    case ReportHubFailure.failed:
      SnackBarKit.of(context).failed(context.tr("requestFailed"));
  }
}
