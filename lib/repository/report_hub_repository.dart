import 'dart:async';
import 'dart:convert';

import 'package:karanda/data_source/report_hub_api.dart';
import 'package:karanda/data_source/report_hub_settings_data_source.dart';
import 'package:karanda/data_source/web_socket_manager.dart';
import 'package:karanda/enums/bdo_region.dart';
import 'package:karanda/enums/report_hub_relation_type.dart';
import 'package:karanda/enums/report_kind.dart';
import 'package:karanda/model/report_hub/report_hub_alert.dart';
import 'package:karanda/model/report_hub/report_hub_policy.dart';
import 'package:karanda/model/report_hub/report_hub_relation.dart';
import 'package:karanda/model/report_hub/report_hub_settings.dart';
import 'package:karanda/model/report_hub/report_hub_state.dart';
import 'package:karanda/model/report_hub/report_hub_status.dart';
import 'package:karanda/utils/result.dart';
import 'package:logging/logging.dart';
import 'package:rxdart/rxdart.dart';
import 'package:stomp_dart_client/stomp_dart_client.dart';

/// Reporter Hub 운영 로그.
final _log = Logger('report_hub');

/// Reporter Hub 데이터: 정책, 병합된 현황, 내 관계, 로컬 설정, 실시간 알림.
///
/// 현황은 **WS 구독을 먼저 걸고 스냅샷을 받은 뒤 행별 version으로 병합**한다.
/// 재연결(웹 탭 복귀 포함) 시에는 끊긴 동안 놓친 델타를 메우기 위해 스냅샷을 다시 받는다.
class ReportHubRepository {
  final ReportHubApi _api;
  final ReportHubSettingsDataSource _settingsDataSource;
  final WebSocketManager _webSocketManager;

  final _policy = BehaviorSubject<ReportHubPolicy?>();
  final _state = BehaviorSubject<ReportHubState>();
  final _relations = BehaviorSubject<List<ReportHubRelation>>.seeded(const []);
  final _settings = BehaviorSubject<ReportHubSettings>();
  final _alerts = PublishSubject<ReportHubAlert>();

  BDORegion? _region;
  StreamSubscription? _connectedSubscription;

  static const String _statusDestination = "/report-hub/REGION/status";
  static const String _alertDestination = "/report-hub/REGION/alert";

  ReportHubRepository({
    required ReportHubApi api,
    required ReportHubSettingsDataSource settingsDataSource,
    required WebSocketManager webSocketManager,
  })  : _api = api,
        _settingsDataSource = settingsDataSource,
        _webSocketManager = webSocketManager {
    _settingsDataSource.load().then(_settings.sink.add);
  }

  Stream<ReportHubPolicy?> get policyStream => _policy.stream;

  ReportHubPolicy? get policy => _policy.valueOrNull;

  Stream<ReportHubState> get stateStream => _state.stream;

  ReportHubState? get state => _state.valueOrNull;

  Stream<List<ReportHubRelation>> get relationsStream => _relations.stream;

  List<ReportHubRelation> get relations => _relations.value;

  Stream<ReportHubSettings> get settingsStream => _settings.stream;

  ReportHubSettings? get settings => _settings.valueOrNull;

  /// Windows용 실시간 알림 이벤트 (수신 여부는 서비스가 판단)
  Stream<ReportHubAlert> get alertStream => _alerts.stream;

  BDORegion? get region => _region;

  // ---------------------------------------------------------------- 연결

  /// 지역 현황 연결. 정책을 받고, 활성 지역이면 WS 구독 → 스냅샷 순서로 연결한다.
  Future<void> connect(BDORegion region, {required bool withAlerts}) async {
    disconnect();
    _region = region;
    _state.sink.add(ReportHubState.empty(region));
    final policy = await _api.getPolicy(region);
    if (_region != region) return; // 그 사이 지역이 바뀜
    _policy.sink.add(policy);
    if (policy == null || !policy.enabled) return;

    _webSocketManager.register(
      destination: _statusDestination,
      region: region,
      callback: _onStatusFrame,
    );
    if (withAlerts) {
      _webSocketManager.register(
        destination: _alertDestination,
        region: region,
        callback: _onAlertFrame,
      );
    }
    _connectedSubscription = _webSocketManager.connectedStream
        .debounceTime(const Duration(milliseconds: 300))
        .listen((_) => refreshSnapshot());
    await refreshSnapshot();
  }

  void disconnect() {
    _connectedSubscription?.cancel();
    _connectedSubscription = null;
    _webSocketManager.unregister(destination: _statusDestination);
    _webSocketManager.unregister(destination: _alertDestination);
  }

  Future<void> refreshSnapshot() async {
    final region = _region;
    if (region == null) return;
    final snapshot = await _api.getStatus(region);
    if (snapshot == null || _region != region) return;
    _merge(snapshot);
  }

  void _merge(ReportHubStatus status) {
    final current = _state.valueOrNull;
    if (current == null || current.region != status.region) return;
    _state.sink.add(current.merge(status));
  }

  void _onStatusFrame(StompFrame frame) {
    final body = frame.body;
    if (body == null || body.isEmpty) return;
    try {
      _merge(ReportHubStatus.fromJson(jsonDecode(body)));
    } catch (e, s) {
      _log.warning('Failed to parse report hub status delta', e, s);
    }
  }

  void _onAlertFrame(StompFrame frame) {
    final body = frame.body;
    if (body == null || body.isEmpty) return;
    try {
      final alert = ReportHubAlert.tryParse(jsonDecode(body));
      if (alert != null) _alerts.sink.add(alert);
    } catch (e, s) {
      _log.warning('Failed to parse report hub alert', e, s);
    }
  }

  // ---------------------------------------------------------------- 제보

  Future<Result<ReportHubReportResult>> addReport({
    String? target,
    String? channel,
    required ReportKind kind,
    DateTime? eventAt,
    int? remainingMinutes,
  }) async {
    final region = _region;
    if (region == null) {
      return Result.error(const ReportHubException(ReportHubFailure.failed));
    }
    final result = await _api.addReport(
      region: region,
      target: target,
      channel: channel,
      kind: kind,
      eventAt: eventAt,
      remainingMinutes: remainingMinutes,
    );
    // 서버가 같은 델타를 WS로도 보내지만, 응답으로 바로 반영해 1탭 직후 화면이 바뀌게 한다(버전 병합이라 중복 무해)
    if (result case Ok(:final value)) _merge(value.status);
    return result;
  }

  Future<Result<ReportHubStatus>> cancelReport(int reportId) async {
    final result = await _api.cancelReport(reportId);
    if (result case Ok(:final value)) _merge(value);
    return result;
  }

  Future<ReportHubReportList?> getReports(String target, String channel) async {
    final region = _region;
    if (region == null) return null;
    return _api.getReports(region: region, target: target, channel: channel);
  }

  Future<List<ReporterSummary>> getReporters() async {
    final region = _region;
    if (region == null) return [];
    return _api.getReporters(region);
  }

  Future<ReporterProfile?> getReporterProfile(int reporterId) async {
    final region = _region;
    if (region == null) return null;
    return _api.getReporterProfile(region, reporterId);
  }

  // ---------------------------------------------------------------- 관계

  Future<void> loadRelations() async {
    final region = _region;
    if (region == null) return;
    final result = await _api.getRelations(region);
    if (_region == region) _relations.sink.add(result ?? const []);
  }

  void clearRelations() => _relations.sink.add(const []);

  Future<Result<ReportHubRelation>> setRelation(
      int reporterId, ReportHubRelationType type) async {
    final region = _region;
    if (region == null) {
      return Result.error(const ReportHubException(ReportHubFailure.failed));
    }
    final result = await _api.setRelation(
        region: region, reporterId: reporterId, type: type);
    if (result case Ok(:final value)) {
      _relations.sink.add([
        ...relations.where((item) => item.reporterId != reporterId),
        value,
      ]);
    }
    return result;
  }

  Future<Result<void>> removeRelation(int reporterId) async {
    final region = _region;
    if (region == null) {
      return Result.error(const ReportHubException(ReportHubFailure.failed));
    }
    final result =
        await _api.removeRelation(region: region, reporterId: reporterId);
    if (result is Ok) {
      _relations.sink.add(
          relations.where((item) => item.reporterId != reporterId).toList());
    }
    return result;
  }

  // ---------------------------------------------------------------- 설정

  Future<void> updateSettings(ReportHubSettings value) async {
    _settings.sink.add(value);
    await _settingsDataSource.save(value);
  }

  Future<bool> saveNotificationSettingsToServer({
    required String token,
    required bool notify,
    required Set<String> targets,
  }) =>
      _api.saveNotificationSettings(
          token: token, notify: notify, targets: targets);
}
