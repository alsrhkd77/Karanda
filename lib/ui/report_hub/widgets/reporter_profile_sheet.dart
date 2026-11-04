import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:karanda/enums/report_hub_relation_type.dart';
import 'package:karanda/model/report_hub/report_hub_status.dart';
import 'package:karanda/ui/report_hub/widgets/report_hub_common.dart';
import 'package:karanda/utils/result.dart';

/// 제보자 프로필 시트: 실적(제보 수·팔로워 수)과 팔로우/차단.
/// 팔로우는 신뢰 필터다 — 팔로우한 제보자의 제보만 알림으로 받는다.
Future<void> showReporterProfileSheet(
  BuildContext context, {
  required ReporterSummary reporter,
  required ReportHubRelationType? relation,
  required Future<Result<void>> Function(ReportHubRelationType? type)
      onRelation,
}) {
  return showModalBottomSheet(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => _ReporterProfileSheet(
      pageContext: context,
      reporter: reporter,
      relation: relation,
      onRelation: onRelation,
    ),
  );
}

class _ReporterProfileSheet extends StatefulWidget {
  final BuildContext pageContext;
  final ReporterSummary reporter;
  final ReportHubRelationType? relation;
  final Future<Result<void>> Function(ReportHubRelationType? type) onRelation;

  const _ReporterProfileSheet({
    required this.pageContext,
    required this.reporter,
    required this.relation,
    required this.onRelation,
  });

  @override
  State<_ReporterProfileSheet> createState() => _ReporterProfileSheetState();
}

class _ReporterProfileSheetState extends State<_ReporterProfileSheet> {
  late ReportHubRelationType? _relation = widget.relation;
  bool _sending = false;

  Future<void> _set(ReportHubRelationType? type) async {
    setState(() => _sending = true);
    final result = await widget.onRelation(type);
    if (!mounted) return;
    setState(() {
      _sending = false;
      if (result is Ok) _relation = type;
    });
    if (result case Error(:final error)) {
      // 페이지 스낵바가 시트에 가려지지 않도록 먼저 닫는다
      Navigator.of(context).pop();
      if (widget.pageContext.mounted) {
        showReportHubFailure(widget.pageContext, error);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final reporter = widget.reporter;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundImage: reporter.avatar == null
                    ? null
                    : NetworkImage(reporter.avatar!),
              ),
              title: Text(reporter.name,
                  style: Theme.of(context).textTheme.titleLarge),
              subtitle: Text([
                context.tr("reportHub.reportCount",
                    namedArgs: {"n": reporter.reportCount.toString()}),
                context.tr("reportHub.followerCount",
                    namedArgs: {"n": reporter.followerCount.toString()}),
              ].join(" · ")),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _relation == ReportHubRelationType.follow
                      ? OutlinedButton.icon(
                          onPressed: _sending ? null : () => _set(null),
                          icon: const Icon(Icons.star),
                          label: Text(context.tr("reportHub.unfollow")),
                        )
                      : ElevatedButton.icon(
                          onPressed: _sending
                              ? null
                              : () => _set(ReportHubRelationType.follow),
                          icon: const Icon(Icons.star_border),
                          label: Text(context.tr("reportHub.follow")),
                        ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _sending
                        ? null
                        : () => _set(_relation == ReportHubRelationType.block
                            ? null
                            : ReportHubRelationType.block),
                    icon: const Icon(Icons.block),
                    label: Text(context.tr(
                      _relation == ReportHubRelationType.block
                          ? "reportHub.unblock"
                          : "reportHub.block",
                    )),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
