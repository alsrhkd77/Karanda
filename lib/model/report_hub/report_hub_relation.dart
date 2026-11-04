import 'package:karanda/enums/report_hub_relation_type.dart';
import 'package:karanda/model/report_hub/report_hub_status.dart';

/// 내가 맺은 팔로우/차단 (지역 단위)
class ReportHubRelation {
  final int reporterId;
  final ReportHubRelationType type;

  /// 그 지역에서 제보한 적 없거나 탈퇴했으면 null
  final ReporterSummary? reporter;

  const ReportHubRelation({
    required this.reporterId,
    required this.type,
    this.reporter,
  });

  factory ReportHubRelation.fromJson(Map json) {
    return ReportHubRelation(
      reporterId: json["reporterId"],
      type: ReportHubRelationType.byServerName(json["type"])!,
      reporter: json["reporter"] == null
          ? null
          : ReporterSummary.fromJson(json["reporter"]),
    );
  }
}
