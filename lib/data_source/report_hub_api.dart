import 'dart:convert';

import 'package:karanda/enums/bdo_region.dart';
import 'package:karanda/enums/report_hub_relation_type.dart';
import 'package:karanda/enums/report_kind.dart';
import 'package:karanda/model/report_hub/report_hub_policy.dart';
import 'package:karanda/model/report_hub/report_hub_relation.dart';
import 'package:karanda/model/report_hub/report_hub_status.dart';
import 'package:karanda/utils/api_endpoints/karanda_api.dart';
import 'package:karanda/utils/extension/http_response_extension.dart';
import 'package:karanda/utils/http_status.dart';
import 'package:karanda/utils/rest_client.dart';
import 'package:karanda/utils/result.dart';
import 'package:http/http.dart' as http;

/// Reporter Hub 요청 실패 사유
enum ReportHubFailure {
  /// 로그인 필요 (401·403)
  needLogin,

  /// 레이트 리밋 (429)
  tooManyRequests,

  /// 잘못된 요청 또는 기타 실패
  failed,
}

class ReportHubException implements Exception {
  final ReportHubFailure failure;

  const ReportHubException(this.failure);

  factory ReportHubException.fromStatus(int statusCode) {
    return ReportHubException(switch (statusCode) {
      HttpStatus.unauthorized ||
      HttpStatus.forbidden =>
        ReportHubFailure.needLogin,
      HttpStatus.tooManyRequests => ReportHubFailure.tooManyRequests,
      _ => ReportHubFailure.failed,
    });
  }

  @override
  String toString() => "ReportHubException(${failure.name})";
}

/// 제보 결과: 저장된 제보(취소용 id)와 이 제보로 바뀐 상태 델타
class ReportHubReportResult {
  final ReportHubReport report;
  final ReportHubStatus status;

  const ReportHubReportResult({required this.report, required this.status});
}

class ReporterProfile {
  final ReporterSummary reporter;
  final List<ReportHubReport> recentReports;

  const ReporterProfile({required this.reporter, required this.recentReports});
}

class ReportHubReportList {
  final List<ReportHubReport> reports;
  final Map<int, ReporterSummary> reporters;

  const ReportHubReportList({required this.reports, required this.reporters});
}

/// Reporter Hub REST API. 조회는 로그인 없이 가능하고, 제보·취소·관계는 로그인이 필요하다.
class ReportHubApi {
  Future<ReportHubPolicy?> getPolicy(BDORegion region) async {
    final response = await RestClient.get(
      KarandaApi.reportHubPolicy,
      parameters: {"region": region.name},
      retry: true,
    );
    if (response.statusCode == HttpStatus.ok) {
      return ReportHubPolicy.fromJson(jsonDecode(response.bodyUTF));
    }
    return null;
  }

  Future<ReportHubStatus?> getStatus(BDORegion region) async {
    final response = await RestClient.get(
      KarandaApi.reportHubStatus,
      parameters: {"region": region.name},
      retry: true,
    );
    if (response.statusCode == HttpStatus.ok) {
      return ReportHubStatus.fromJson(jsonDecode(response.bodyUTF));
    }
    return null;
  }

  Future<ReportHubReportList?> getReports({
    required BDORegion region,
    required String target,
    required String channel,
  }) async {
    final response = await RestClient.get(
      KarandaApi.reportHubReports,
      parameters: {"region": region.name, "target": target, "channel": channel},
    );
    if (response.statusCode != HttpStatus.ok) return null;
    final json = jsonDecode(response.bodyUTF);
    return ReportHubReportList(
      reports: [
        for (Map item in json["reports"] ?? []) ReportHubReport.fromJson(item)
      ],
      reporters: {
        for (Map item in json["reporters"] ?? [])
          item["id"] as int: ReporterSummary.fromJson(item),
      },
    );
  }

  /// 제보. 버프는 [remainingMinutes], 그 외는 [eventAt]을 보낸다.
  Future<Result<ReportHubReportResult>> addReport({
    required BDORegion region,
    String? target,
    String? channel,
    required ReportKind kind,
    DateTime? eventAt,
    int? remainingMinutes,
  }) async {
    try {
      final response = await RestClient.post(
        KarandaApi.reportHubReport,
        json: true,
        body: jsonEncode({
          "region": region.name,
          "target": target,
          "channel": channel,
          "kind": kind.serverName,
          "eventAt": eventAt?.toUtc().toIso8601String(),
          "remainingMinutes": remainingMinutes,
        }),
      );
      if (response.statusCode != HttpStatus.created) {
        return Result.error(ReportHubException.fromStatus(response.statusCode));
      }
      final json = jsonDecode(response.bodyUTF);
      return Result.ok(ReportHubReportResult(
        report: ReportHubReport.fromJson(json["report"]),
        status: ReportHubStatus.fromJson(json["status"]),
      ));
    } on Exception catch (e) {
      return Result.error(e);
    }
  }

  Future<Result<ReportHubStatus>> cancelReport(int reportId) async {
    try {
      final response = await RestClient.patch(
        KarandaApi.reportHubCancel,
        parameters: {"reportId": reportId.toString()},
      );
      if (response.statusCode != HttpStatus.ok) {
        return Result.error(ReportHubException.fromStatus(response.statusCode));
      }
      return Result.ok(ReportHubStatus.fromJson(jsonDecode(response.bodyUTF)));
    } on Exception catch (e) {
      return Result.error(e);
    }
  }

  Future<List<ReporterSummary>> getReporters(BDORegion region) async {
    final response = await RestClient.get(
      KarandaApi.reportHubReporters,
      parameters: {"region": region.name},
    );
    if (response.statusCode != HttpStatus.ok) return [];
    return [
      for (Map item in jsonDecode(response.bodyUTF))
        ReporterSummary.fromJson(item)
    ];
  }

  Future<ReporterProfile?> getReporterProfile(
      BDORegion region, int reporterId) async {
    final response = await RestClient.get(
      "${KarandaApi.reportHubReporters}/$reporterId",
      parameters: {"region": region.name},
    );
    if (response.statusCode != HttpStatus.ok) return null;
    final json = jsonDecode(response.bodyUTF);
    return ReporterProfile(
      reporter: ReporterSummary.fromJson(json["reporter"]),
      recentReports: [
        for (Map item in json["recentReports"] ?? [])
          ReportHubReport.fromJson(item),
      ],
    );
  }

  Future<List<ReportHubRelation>?> getRelations(BDORegion region) async {
    final response = await RestClient.get(
      KarandaApi.reportHubRelations,
      parameters: {"region": region.name},
    );
    if (response.statusCode != HttpStatus.ok) return null;
    return [
      for (Map item in jsonDecode(response.bodyUTF))
        ReportHubRelation.fromJson(item)
    ];
  }

  Future<Result<ReportHubRelation>> setRelation({
    required BDORegion region,
    required int reporterId,
    required ReportHubRelationType type,
  }) async {
    try {
      final response = await RestClient.put(
        "${KarandaApi.reportHubRelations}/$reporterId",
        parameters: {"region": region.name},
        json: true,
        body: jsonEncode({"type": type.serverName}),
      );
      if (response.statusCode != HttpStatus.ok) {
        return Result.error(ReportHubException.fromStatus(response.statusCode));
      }
      return Result.ok(
          ReportHubRelation.fromJson(jsonDecode(response.bodyUTF)));
    } on Exception catch (e) {
      return Result.error(e);
    }
  }

  Future<Result<void>> removeRelation(
      {required BDORegion region, required int reporterId}) async {
    try {
      final http.Response response = await RestClient.delete(
        "${KarandaApi.reportHubRelations}/$reporterId",
        parameters: {"region": region.name},
      );
      if (response.statusCode != HttpStatus.noContent &&
          response.statusCode != HttpStatus.ok) {
        return Result.error(ReportHubException.fromStatus(response.statusCode));
      }
      return const Result.ok(null);
    } on Exception catch (e) {
      return Result.error(e);
    }
  }

  /// (Web·Android) 알림 설정을 서버 FCM 설정에 저장. 서버 값이 발송 대상 판단의 원본이다.
  Future<bool> saveNotificationSettings({
    required String token,
    required bool notify,
    required Set<String> targets,
  }) async {
    final response = await RestClient.patch(
      KarandaApi.saveReportHubNotificationSettings,
      json: true,
      body: jsonEncode(
          {"token": token, "notify": notify, "targets": targets.toList()}),
    );
    return response.statusCode == HttpStatus.ok;
  }
}
