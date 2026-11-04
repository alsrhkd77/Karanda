import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:karanda/enums/report_hub_relation_type.dart';
import 'package:karanda/model/report_hub/report_hub_status.dart';
import 'package:karanda/ui/core/ui/karanda_app_bar.dart';
import 'package:karanda/ui/core/ui/loading_indicator.dart';
import 'package:karanda/ui/core/ui/page_base.dart';
import 'package:karanda/ui/report_hub/controllers/reporter_controller.dart';
import 'package:karanda/ui/report_hub/widgets/report_action_sheet.dart';
import 'package:karanda/ui/report_hub/widgets/report_hub_common.dart';
import 'package:karanda/ui/report_hub/widgets/reporter_profile_sheet.dart';
import 'package:karanda/utils/result.dart';
import 'package:provider/provider.dart';

/// 제보자 리더보드. 최근 7일 활동순으로 정렬해 고인물이 고정되지 않게 한다.
/// "이름"보다 "이름 · 제보 142회"가 팔로우 판단의 근거가 된다.
class ReporterListPage extends StatefulWidget {
  const ReporterListPage({super.key});

  @override
  State<ReporterListPage> createState() => _ReporterListPageState();
}

class _ReporterListPageState extends State<ReporterListPage> {
  /// true = 팔로우 중인 제보자만
  bool _followingOnly = false;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => ReporterController(service: context.read()),
      child: Scaffold(
        appBar: KarandaAppBar(title: context.tr("reportHub.reporters")),
        body: Consumer<ReporterController>(
          builder: (context, controller, child) {
            final reporters = controller.reporters;
            if (reporters == null) return const LoadingIndicator();
            final following = reporters
                .where((item) =>
                    controller.relationOf(item.id) ==
                    ReportHubRelationType.follow)
                .toList();
            final visible = _followingOnly ? following : reporters;
            final maxRecent = reporters.fold<int>(
                0,
                (max, item) => (item.recentReportCount ?? 0) > max
                    ? item.recentReportCount ?? 0
                    : max);
            return RefreshIndicator(
              onRefresh: controller.load,
              child: PageBase(
                children: [
                  _FollowHint(threshold: controller.verifiedThreshold),
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                    child: SegmentedButton<bool>(
                      segments: [
                        ButtonSegment(
                          value: false,
                          label: Text(context.tr("reportHub.tab.recent")),
                        ),
                        ButtonSegment(
                          value: true,
                          label: Text(
                            context.tr("reportHub.tab.following",
                                namedArgs: {"n": following.length.toString()}),
                            style: reportHubNumber(null),
                          ),
                        ),
                      ],
                      selected: {_followingOnly},
                      onSelectionChanged: (value) =>
                          setState(() => _followingOnly = value.first),
                    ),
                  ),
                  if (visible.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(context.tr("reportHub.noReporters"),
                          textAlign: TextAlign.center,
                          style: reportHubSubStyle(context)),
                    ),
                  for (final reporter in visible)
                    _ReporterCard(
                      rank: reporters.indexOf(reporter) + 1,
                      reporter: reporter,
                      maxRecent: maxRecent,
                      relation: controller.relationOf(reporter.id),
                      onRelation: (type) async {
                        final result =
                            await controller.setRelation(reporter.id, type);
                        if (result case Error(:final error)) {
                          if (context.mounted) {
                            showReportHubFailure(context, error);
                          }
                        }
                      },
                      onTap: () => showReporterProfileSheet(
                        context,
                        reporter: reporter,
                        relation: controller.relationOf(reporter.id),
                        onRelation: (type) =>
                            controller.setRelation(reporter.id, type),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// 팔로우가 왜 필요한지: 팔로우한 사람의 제보만 알림으로 받는다.
class _FollowHint extends StatelessWidget {
  final int? threshold;

  const _FollowHint({required this.threshold});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Card(
      color: scheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.star, size: 20, color: scheme.onSecondaryContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr("reportHub.followHint.title"),
                    style: textTheme.bodyLarge?.copyWith(
                        color: scheme.onSecondaryContainer,
                        fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    context.tr("reportHub.followHint.body",
                        namedArgs: {"n": "${threshold ?? 2}"}),
                    style: textTheme.bodySmall
                        ?.copyWith(color: scheme.onSecondaryContainer),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReporterCard extends StatelessWidget {
  final int rank;
  final ReporterSummary reporter;
  final int maxRecent;
  final ReportHubRelationType? relation;
  final void Function(ReportHubRelationType? type) onRelation;
  final VoidCallback onTap;

  const _ReporterCard({
    required this.rank,
    required this.reporter,
    required this.maxRecent,
    required this.relation,
    required this.onRelation,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final recent = reporter.recentReportCount ?? 0;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              SizedBox(
                width: 24,
                child: Text(
                  "$rank",
                  textAlign: TextAlign.center,
                  style: reportHubNumber(textTheme.titleMedium)?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: rank <= 3 ? scheme.primary : scheme.outline,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              CircleAvatar(
                radius: 20,
                backgroundImage: reporter.avatar == null
                    ? null
                    : NetworkImage(reporter.avatar!),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            reporter.name,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodyLarge
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ),
                        if (relation == ReportHubRelationType.follow)
                          Padding(
                            padding: const EdgeInsets.only(left: 4),
                            child: Icon(Icons.star,
                                size: 14, color: scheme.primary),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: LinearProgressIndicator(
                            value: maxRecent == 0 ? 0 : recent / maxRecent,
                            minHeight: 4,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        ConstrainedBox(
                          constraints: const BoxConstraints(minWidth: 48),
                          child: Text(
                            context.tr("reportHub.recentShort",
                                namedArgs: {"n": "$recent"}),
                            textAlign: TextAlign.end,
                            style: reportHubNumber(reportHubSubStyle(context)),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      context.tr("reportHub.totalAndFollowers", namedArgs: {
                        "total": "${reporter.reportCount}",
                        "followers": "${reporter.followerCount}",
                      }),
                      style: reportHubNumber(reportHubMutedStyle(context)),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              ReportHubFollowButton(relation: relation, onPressed: onRelation),
            ],
          ),
        ),
      ),
    );
  }
}
