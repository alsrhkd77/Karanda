import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:karanda/data_source/report_hub_api.dart';
import 'package:karanda/enums/report_hub_relation_type.dart';
import 'package:karanda/model/report_hub/report_hub_relation.dart';
import 'package:karanda/model/report_hub/report_hub_status.dart';
import 'package:karanda/service/report_hub_service.dart';
import 'package:karanda/utils/result.dart';

/// 제보자 리더보드·프로필. 신규 사용자가 누구를 팔로우할지 고르는 주 진입점이다.
class ReporterController extends ChangeNotifier {
  final ReportHubService _service;
  late final StreamSubscription _relations;
  late final StreamSubscription _state;
  late final StreamSubscription _policy;

  List<ReporterSummary>? reporters;

  /// 팔로우가 0명일 때 알림을 받는 확인 인원 (지역 정책)
  int? verifiedThreshold;
  List<ReportHubRelation> relations = const [];

  ReporterController({required ReportHubService service}) : _service = service {
    _relations = _service.relationsStream.listen((value) {
      relations = value;
      notifyListeners();
    });
    // 지역 연결(정책·현황) 이후에 목록을 받아야 하므로 현황 스트림 첫 값에서 불러온다
    _state = _service.stateStream.listen((_) {
      if (reporters == null) load();
    });
    _policy = _service.policyStream.listen((value) {
      verifiedThreshold = value?.verifiedThreshold;
      notifyListeners();
    });
  }

  bool get authenticated => _service.authenticated;

  Future<void> load() async {
    reporters = await _service.getReporters();
    notifyListeners();
  }

  ReportHubRelationType? relationOf(int reporterId) {
    for (final item in relations) {
      if (item.reporterId == reporterId) return item.type;
    }
    return null;
  }

  Future<ReporterProfile?> profile(int reporterId) =>
      _service.getReporterProfile(reporterId);

  Future<Result<void>> setRelation(
      int reporterId, ReportHubRelationType? type) async {
    final result = await _service.setRelation(reporterId, type);
    if (result is Ok) await load(); // 팔로워 수 갱신
    return result;
  }

  @override
  void dispose() {
    _relations.cancel();
    _state.cancel();
    _policy.cancel();
    super.dispose();
  }
}
