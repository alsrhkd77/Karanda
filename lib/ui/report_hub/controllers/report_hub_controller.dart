import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:karanda/data_source/report_hub_api.dart';
import 'package:karanda/enums/report_hub_relation_type.dart';
import 'package:karanda/enums/report_kind.dart';
import 'package:karanda/model/report_hub/report_hub_policy.dart';
import 'package:karanda/model/report_hub/report_hub_relation.dart';
import 'package:karanda/model/report_hub/report_hub_settings.dart';
import 'package:karanda/model/report_hub/report_hub_state.dart';
import 'package:karanda/model/report_hub/report_hub_status.dart';
import 'package:karanda/model/user.dart';
import 'package:karanda/service/report_hub_service.dart';
import 'package:karanda/utils/result.dart';

/// 채널별 현황 필터. 대상 코드로 거르거나(마레타·버프 종류) 전체를 본다.
class ReportHubChannelFilter {
  /// null = 전체
  final String? target;

  const ReportHubChannelFilter(this.target);

  static const all = ReportHubChannelFilter(null);
}

/// 현황판·채널별 현황 공용 컨트롤러.
class ReportHubController extends ChangeNotifier {
  final ReportHubService _service;
  late final StreamSubscription _state;
  late final StreamSubscription _policy;
  late final StreamSubscription _relations;
  late final StreamSubscription _settings;
  late final StreamSubscription _user;

  ReportHubState? state;
  ReportHubPolicy? policy;
  List<ReportHubRelation> relations = const [];
  ReportHubSettings? settings;
  User? user;

  /// 채널별 현황: 대상 필터(마레타는 항상 "다음 출현 순", 버프는 "남은 시간 순")와 켜진 채널만 보기
  ReportHubChannelFilter filter;
  bool onlyActive = false;

  /// 알림 등에서 진입했을 때 강조할 채널
  final String? focusChannel;

  ReportHubController({
    required ReportHubService service,
    String? initialTarget,
    this.focusChannel,
  })  : _service = service,
        filter = ReportHubChannelFilter(initialTarget) {
    _state = _service.stateStream.listen((value) {
      state = value;
      notifyListeners();
    });
    _policy = _service.policyStream.listen((value) {
      policy = value;
      notifyListeners();
    });
    _relations = _service.relationsStream.listen((value) {
      relations = value;
      notifyListeners();
    });
    _settings = _service.settingsStream.listen((value) {
      settings = value;
      notifyListeners();
    });
    _user = _service.userStream.listen((value) {
      user = value;
      notifyListeners();
    });
  }

  Stream<DateTime> get utcTimeStream => _service.utcTimeStream;

  DateTime get utcNow => _service.utcNow;

  bool get authenticated => _service.authenticated;

  /// 정책은 받았고 서비스하는 지역인지 (null = 아직 로딩 중)
  bool? get available => policy?.enabled;

  ReporterSummary? reporter(int? id) =>
      id == null ? null : state?.reporters[id];

  ReportHubRelationType? relationOf(int? reporterId) {
    if (reporterId == null) return null;
    for (final item in relations) {
      if (item.reporterId == reporterId) return item.type;
    }
    return null;
  }

  bool isFollowing(int? reporterId) =>
      relationOf(reporterId) == ReportHubRelationType.follow;

  void setFilter(ReportHubChannelFilter value) {
    filter = value;
    notifyListeners();
  }

  void setOnlyActive(bool value) {
    onlyActive = value;
    notifyListeners();
  }

  Future<Result<ReportHubReportResult>> report({
    String? target,
    String? channel,
    required ReportKind kind,
    DateTime? eventAt,
    int? remainingMinutes,
  }) =>
      _service.report(
        target: target,
        channel: channel,
        kind: kind,
        eventAt: eventAt,
        remainingMinutes: remainingMinutes,
      );

  Future<Result<ReportHubStatus>> cancel(int reportId) =>
      _service.cancel(reportId);

  Future<ReportHubReportList?> getReports(String target, String channel) =>
      _service.getReports(target, channel);

  Future<Result<void>> setRelation(
          int reporterId, ReportHubRelationType? type) =>
      _service.setRelation(reporterId, type);

  @override
  void dispose() {
    _state.cancel();
    _policy.cancel();
    _relations.cancel();
    _settings.cancel();
    _user.cancel();
    super.dispose();
  }
}
