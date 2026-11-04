import 'dart:async';
import 'dart:io';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:karanda/data_source/report_hub_api.dart';
import 'package:karanda/enums/bdo_region.dart';
import 'package:karanda/enums/overlay_features.dart';
import 'package:karanda/enums/report_hub_alert_reason.dart';
import 'package:karanda/enums/report_hub_relation_type.dart';
import 'package:karanda/enums/report_kind.dart';
import 'package:karanda/model/app_notification_message.dart';
import 'package:karanda/model/report_hub/report_hub_alert.dart';
import 'package:karanda/model/report_hub/report_hub_policy.dart';
import 'package:karanda/model/report_hub/report_hub_relation.dart';
import 'package:karanda/model/report_hub/report_hub_settings.dart';
import 'package:karanda/model/report_hub/report_hub_state.dart';
import 'package:karanda/model/report_hub/report_hub_status.dart';
import 'package:karanda/model/user.dart';
import 'package:karanda/model/user_fcm_settings.dart';
import 'package:karanda/repository/app_notification_repository.dart';
import 'package:karanda/repository/app_settings_repository.dart';
import 'package:karanda/repository/auth_repository.dart';
import 'package:karanda/repository/overlay_repository.dart';
import 'package:karanda/repository/report_hub_repository.dart';
import 'package:karanda/repository/time_repository.dart';
import 'package:karanda/repository/user_fc_settings_repository.dart';
import 'package:karanda/utils/report_hub/report_hub_alert_formatter.dart';
import 'package:karanda/utils/report_hub/report_hub_overlay_entries.dart';
import 'package:karanda/utils/report_hub/report_hub_push.dart';
import 'package:karanda/utils/result.dart';
import 'package:logging/logging.dart';
import 'package:rxdart/rxdart.dart';

/// Reporter Hub 운영 로그.
final _log = Logger('report_hub');

/// Reporter Hub 서비스.
///
/// - Windows: 알림(WS)과 오버레이 때문에 앱 실행 내내 연결한다(`lazy: false`).
/// - Web·Android: 화면이 구독하는 동안만 연결한다. 알림은 서버가 고른 수신자에게 FCM으로 간다.
/// 연결은 생성자가 아니라 `settingsStream` 콜백에서 한다(_architecture.md §4.1).
class ReportHubService {
  final ReportHubRepository _repository;
  final AppSettingsRepository _appSettingsRepository;
  final AuthRepository _authRepository;
  final AppNotificationRepository _notificationRepository;
  final OverlayRepository _overlayRepository;
  final UserFcmSettingsRepository _userFcmSettingsRepository;
  final TimeRepository _timeRepository;

  final _state = BehaviorSubject<ReportHubState>();
  StreamSubscription? _regionSubscription;
  final Set<String> _shownAlertKeys = {};
  Timer? _overlayTimer;

  static bool get _isWindows => !kIsWeb && Platform.isWindows;

  ReportHubService({
    required ReportHubRepository repository,
    required AppSettingsRepository appSettingsRepository,
    required AuthRepository authRepository,
    required AppNotificationRepository notificationRepository,
    required OverlayRepository overlayRepository,
    required UserFcmSettingsRepository userFcmSettingsRepository,
    required TimeRepository timeRepository,
  })  : _repository = repository,
        _appSettingsRepository = appSettingsRepository,
        _authRepository = authRepository,
        _notificationRepository = notificationRepository,
        _overlayRepository = overlayRepository,
        _userFcmSettingsRepository = userFcmSettingsRepository,
        _timeRepository = timeRepository {
    _state.addStream(_repository.stateStream);
    _authRepository.userStream
        .distinct((a, b) => a?.discordId == b?.discordId)
        .listen(_onUserUpdate);
    if (_isWindows) {
      _connect();
      _repository.alertStream.listen(_onAlert);
      CombineLatestStream.combine3(
        _repository.stateStream,
        _repository.settingsStream,
        _repository.policyStream,
        (state, settings, policy) =>
            (state: state, settings: settings, policy: policy),
      ).debounceTime(const Duration(milliseconds: 500)).listen(
            (value) =>
                _sendToOverlay(value.state, value.settings, value.policy),
          );
    } else {
      _state.onListen = _connect;
      _state.onCancel = _disconnect;
    }
  }

  Stream<ReportHubState> get stateStream => _state.stream;

  Stream<ReportHubPolicy?> get policyStream => _repository.policyStream;

  ReportHubPolicy? get policy => _repository.policy;

  Stream<List<ReportHubRelation>> get relationsStream =>
      _repository.relationsStream;

  List<ReportHubRelation> get relations => _repository.relations;

  Stream<ReportHubSettings> get settingsStream => _repository.settingsStream;

  ReportHubSettings? get settings => _repository.settings;

  Stream<User?> get userStream => _authRepository.userStream;

  bool get authenticated => _authRepository.authenticated;

  Stream<DateTime> get utcTimeStream => _timeRepository.utcTimeStream;

  DateTime get utcNow => _timeRepository.utcTime;

  void _connect() {
    _regionSubscription?.cancel();
    _regionSubscription = _appSettingsRepository.settingsStream
        .map((settings) => settings.region)
        .distinct()
        .listen(_onRegionUpdate);
  }

  Future<void> _disconnect() async {
    await _regionSubscription?.cancel();
    _regionSubscription = null;
    _repository.disconnect();
  }

  Future<void> _onRegionUpdate(BDORegion region) async {
    _log.info('Connect report hub (region: ${region.name})');
    _shownAlertKeys.clear();
    await _repository.connect(region, withAlerts: _isWindows);
    if (_authRepository.authenticated) {
      await _repository.loadRelations();
    } else {
      _repository.clearRelations();
    }
  }

  void _onUserUpdate(User? user) {
    if (_repository.region == null) return;
    if (user == null) {
      _repository.clearRelations();
    } else {
      _repository.loadRelations();
    }
  }

  // ---------------------------------------------------------------- 제보

  Future<Result<ReportHubReportResult>> report({
    String? target,
    String? channel,
    required ReportKind kind,
    DateTime? eventAt,
    int? remainingMinutes,
  }) async {
    if (!_authRepository.authenticated) {
      return Result.error(const ReportHubException(ReportHubFailure.needLogin));
    }
    final result = await _repository.addReport(
      target: target,
      channel: channel,
      kind: kind,
      eventAt: eventAt ?? utcNow,
      remainingMinutes: remainingMinutes,
    );
    final current = settings;
    if (result is Ok && channel != null && current != null) {
      await _repository.updateSettings(current..addRecentChannel(channel));
    }
    return result;
  }

  Future<Result<ReportHubStatus>> cancel(int reportId) =>
      _repository.cancelReport(reportId);

  Future<ReportHubReportList?> getReports(String target, String channel) =>
      _repository.getReports(target, channel);

  Future<List<ReporterSummary>> getReporters() => _repository.getReporters();

  Future<ReporterProfile?> getReporterProfile(int reporterId) =>
      _repository.getReporterProfile(reporterId);

  // ---------------------------------------------------------------- 관계

  ReportHubRelationType? relationOf(int reporterId) {
    for (final item in relations) {
      if (item.reporterId == reporterId) return item.type;
    }
    return null;
  }

  bool get followsAnyone =>
      relations.any((item) => item.type == ReportHubRelationType.follow);

  Future<Result<void>> setRelation(
      int reporterId, ReportHubRelationType? type) async {
    if (!_authRepository.authenticated) {
      return Result.error(const ReportHubException(ReportHubFailure.needLogin));
    }
    if (type == null) return _repository.removeRelation(reporterId);
    final result = await _repository.setRelation(reporterId, type);
    return switch (result) {
      Ok() => const Result.ok(null),
      Error(:final error) => Result.error(error),
    };
  }

  // ---------------------------------------------------------------- 알림 설정

  /// 알림 설정 저장.
  /// Windows는 로컬 설정이 원본이고, Web·Android는 서버 FCM 설정이 원본이라(서버가 수신자를 고름)
  /// 로그인·알림 권한·FCM 토큰이 필요하다.
  Future<Result<void>> saveNotificationSettings({
    required bool notify,
    required Set<String> targets,
  }) async {
    final current = settings ?? ReportHubSettings();
    if (!_isWindows) {
      if (!_authRepository.authenticated) {
        return Result.error(
            const ReportHubException(ReportHubFailure.needLogin));
      }
      try {
        final token = await _ensureFcmToken();
        if (token == null) {
          return Result.error(
              const ReportHubException(ReportHubFailure.failed));
        }
        final saved = await _repository.saveNotificationSettingsToServer(
          token: token,
          notify: notify,
          targets: targets,
        );
        if (!saved) {
          return Result.error(
              const ReportHubException(ReportHubFailure.failed));
        }
      } catch (e, s) {
        _log.warning('Failed to save report hub notification settings', e, s);
        return Result.error(const ReportHubException(ReportHubFailure.failed));
      }
    }
    current
      ..notify = notify
      ..alertTargets.clear()
      ..alertTargets.addAll(targets);
    await _repository.updateSettings(current);
    return const Result.ok(null);
  }

  /// 알림 권한을 받고, 서버에 이 기기의 FCM 설정 행이 없으면 만든다(설정 PATCH는 행이 있어야 한다).
  Future<String?> _ensureFcmToken() async {
    final permission = await FirebaseMessaging.instance.requestPermission();
    if (permission.authorizationStatus == AuthorizationStatus.denied) {
      return null;
    }
    final token = await FirebaseMessaging.instance.getToken(
      vapidKey: kIsWeb ? const String.fromEnvironment('VAPID') : null,
    );
    if (token == null) return null;
    final existing = await _userFcmSettingsRepository.getFcmSettings(token);
    if (existing == null) {
      final region = _repository.region ?? BDORegion.KR;
      await _userFcmSettingsRepository
          .saveFcmSettings(UserFcmSettings(token: token, region: region));
    }
    return token;
  }

  Future<void> updateOverlayTargets(Set<String> targets) async {
    final current = settings ?? ReportHubSettings();
    current.overlayTargets
      ..clear()
      ..addAll(targets);
    await _repository.updateSettings(current);
  }

  // ---------------------------------------------------------------- Windows 알림

  void _onAlert(ReportHubAlert alert) {
    final current = settings;
    if (current == null || !current.notify) return;
    final code = alert.target ?? ReportHubSettings.maintenanceCode;
    if (!current.alertTargets.contains(code)) return;
    final show = switch (alert.reason) {
      ReportHubAlertReason.followed =>
        relationOf(alert.reporterId) == ReportHubRelationType.follow,
      ReportHubAlertReason.verified => !followsAnyone &&
          relationOf(alert.reporterId) != ReportHubRelationType.block,
      ReportHubAlertReason.maintenance => true,
    };
    if (!show || !_shownAlertKeys.add(alert.eventKey)) return;
    final text = ReportHubAlertFormatter.format(alert, reportHubTr);
    _log.info(
        'Report hub alert shown (${alert.eventKey}, ${alert.reason.name})');
    _notificationRepository
        .addNotification(AppNotificationMessage.reportHub(alert, text.body));
  }

  // ---------------------------------------------------------------- 오버레이

  /// 상태가 바뀔 때와, 표시 단계가 바뀌는 가장 가까운 경계 시각에만 보낸다(주기적 전송 없음).
  void _sendToOverlay(ReportHubState state, ReportHubSettings settings,
      ReportHubPolicy? policy) {
    _overlayTimer?.cancel();
    if (policy == null || !policy.enabled) return;
    final now = utcNow;
    final entries = ReportHubOverlayEntries.build(
      policy: policy,
      state: state,
      targets: settings.overlayTargets,
      now: now,
      translate: reportHubTr,
    );
    _overlayRepository.sendToOverlay(
      method: OverlayFeatures.reportHub.name,
      data: ReportHubOverlayEntries.encode(entries),
    );
    final next = entries
        .map((entry) => entry.until)
        .whereType<DateTime>()
        .where((until) => until.isAfter(now))
        .fold<DateTime?>(null, (a, b) => a == null || b.isBefore(a) ? b : a);
    if (next != null) {
      _overlayTimer =
          Timer(next.difference(now) + const Duration(seconds: 1), () {
        final current = _repository.state;
        final currentSettings = _repository.settings;
        if (current != null && currentSettings != null) {
          _sendToOverlay(current, currentSettings, _repository.policy);
        }
      });
    }
  }
}
