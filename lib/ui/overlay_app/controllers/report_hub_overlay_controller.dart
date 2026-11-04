import 'dart:async';

import 'package:flutter/services.dart';
import 'package:karanda/repository/time_repository.dart';
import 'package:karanda/ui/overlay_app/controllers/overlay_widget_controller.dart';
import 'package:karanda/utils/report_hub/report_hub_overlay_entries.dart';
import 'package:logging/logging.dart';

/// Reporter Hub 오버레이 운영 로그.
final _log = Logger('report_hub');

/// 메인 앱이 상태가 바뀔 때만 보내는 "지금 갈 곳" 목록을 받아, 카운트다운은 자기 시계로 그린다.
class ReportHubOverlayController extends OverlayWidgetController {
  final TimeRepository _timeRepository;
  late final StreamSubscription _time;

  List<ReportHubOverlayEntry> entries = const [];
  DateTime now = DateTime.now().toUtc();

  ReportHubOverlayController({
    required super.key,
    required super.defaultRect,
    required super.constraints,
    required super.service,
    required TimeRepository timeRepository,
  }) : _timeRepository = timeRepository {
    _time = _timeRepository.utcTimeStream.listen(_onTimeUpdate);
    service.registerCallback(key: key.name, callback: _onMessage);
  }

  void _onMessage(MethodCall call) {
    try {
      entries = ReportHubOverlayEntries.decode(call.arguments);
      notifyListeners();
    } catch (e, s) {
      _log.warning('Failed to parse report hub overlay message', e, s);
    }
  }

  void _onTimeUpdate(DateTime value) {
    // 1초 단위로만 갱신(분 단위 카운트다운이라 500ms 틱마다 그릴 필요 없음)
    if (value.second == now.second) return;
    now = value;
    if (entries.isNotEmpty) notifyIfVisible();
  }

  @override
  void dispose() {
    service.unregisterCallback(key.name);
    _time.cancel();
    super.dispose();
  }
}
