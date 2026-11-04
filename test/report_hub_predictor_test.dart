import 'package:flutter_test/flutter_test.dart';
import 'package:karanda/enums/bdo_region.dart';
import 'package:karanda/enums/report_kind.dart';
import 'package:karanda/enums/report_mechanism.dart';
import 'package:karanda/model/report_hub/report_hub_policy.dart';
import 'package:karanda/model/report_hub/report_hub_state.dart';
import 'package:karanda/model/report_hub/report_hub_status.dart';
import 'package:karanda/utils/report_hub/report_hub_predictor.dart';

final _now = DateTime.utc(2026, 11, 4, 12); // KST 수요일 21:00

ReportHubStatus _status({
  List<ReportHubSession> sessions = const [],
  List<ReportChannelStatus> channels = const [],
  List<ReportHubMaintenance> maintenances = const [],
}) =>
    ReportHubStatus(
      region: BDORegion.KR,
      serverTime: _now,
      sessions: sessions,
      channels: channels,
      maintenances: maintenances,
      reporters: const [],
    );

ReportHubSession _session(int id, DateTime anchor,
        {int version = 0, bool canceled = false}) =>
    ReportHubSession(
      id: id,
      region: BDORegion.KR,
      target: "WHALE",
      anchorAt: anchor,
      confirmCount: 1,
      reporterId: 1,
      canceled: canceled,
      updatedAt: anchor,
      version: version,
    );

ReportChannelStatus _channel(
        String target, String channel, ReportKind? kind, DateTime? at,
        {int version = 0, int? sessionId}) =>
    ReportChannelStatus(
      id: channel.hashCode,
      region: BDORegion.KR,
      target: target,
      channel: channel,
      kind: kind,
      eventAt: at,
      updatedAt: at ?? _now,
      confirmCount: 1,
      reporterId: 1,
      sessionId: sessionId,
      version: version,
    );

ReportHubMaintenance _maintenance(int id,
        {DateTime? start, DateTime? end, bool confirmed = true}) =>
    ReportHubMaintenance(
      id: id,
      region: BDORegion.KR,
      startedAt: start,
      endedAt: end,
      startConfirmCount: start == null ? 0 : 1,
      endConfirmCount: end == null ? 0 : 1,
      confirmed: confirmed,
      canceled: false,
      updatedAt: end ?? start ?? _now,
      version: 0,
    );

const _whale = ReportTargetPolicy(
  target: "WHALE",
  mechanism: ReportMechanism.sharedSchedule,
  kinds: [ReportKind.spotted, ReportKind.killed],
  respawnMin: Duration(hours: 14),
  respawnMax: Duration(hours: 25),
  lifetime: Duration(minutes: 30),
);
const _maretta = ReportTargetPolicy(
  target: "MARETTA",
  mechanism: ReportMechanism.channelRespawn,
  kinds: [ReportKind.spotted, ReportKind.killed],
  respawnDelay: Duration(hours: 1),
);
const _sun = ReportTargetPolicy(
  target: "SUN",
  mechanism: ReportMechanism.buff,
  kinds: [ReportKind.activated],
  lifetime: Duration(hours: 1),
);

void main() {
  group('state merge', () {
    test('higher version wins regardless of arrival order', () {
      final newer = _channel("MARETTA", "balenos_01", ReportKind.killed, _now,
          version: 2);
      final older = _channel("MARETTA", "balenos_01", ReportKind.spotted, _now,
          version: 1);
      final a = ReportHubState.empty(BDORegion.KR)
          .merge(_status(channels: [newer]))
          .merge(_status(channels: [older]));
      final b = ReportHubState.empty(BDORegion.KR)
          .merge(_status(channels: [older]))
          .merge(_status(channels: [newer]));
      expect(a.channelOf("MARETTA", "balenos_01")!.kind, ReportKind.killed);
      expect(b.channelOf("MARETTA", "balenos_01")!.kind, ReportKind.killed);
    });

    test('duplicate delta is harmless', () {
      final row =
          _channel("SUN", "balenos_01", ReportKind.activated, _now, version: 3);
      final state = ReportHubState.empty(BDORegion.KR)
          .merge(_status(channels: [row]))
          .merge(_status(channels: [row]));
      expect(state.channels.length, 1);
    });

    test('canceled session falls back to previous session', () {
      final previous = _session(1, _now.subtract(const Duration(hours: 20)));
      final latest = _session(2, _now.subtract(const Duration(minutes: 5)));
      var state = ReportHubState.empty(BDORegion.KR)
          .merge(_status(sessions: [previous, latest]));
      expect(state.currentSession("WHALE")!.id, 2);
      state = state.merge(_status(sessions: [
        _session(2, latest.anchorAt, version: 1, canceled: true)
      ]));
      expect(state.currentSession("WHALE")!.id, 1);
    });

    test('delta of another region is ignored', () {
      final na = ReportHubStatus(
        region: BDORegion.NA,
        serverTime: _now,
        sessions: const [],
        channels: [_channel("MARETTA", "balenos_01", ReportKind.killed, _now)],
        maintenances: const [],
        reporters: const [],
      );
      expect(ReportHubState.empty(BDORegion.KR).merge(na).channels, isEmpty);
    });
  });

  group('shared schedule', () {
    ReportHubState stateWith(DateTime anchor,
            {List<ReportHubMaintenance> maintenances = const []}) =>
        ReportHubState.empty(BDORegion.KR).merge(_status(
          sessions: [_session(1, anchor)],
          channels: [
            _channel("WHALE", "serendia_05", ReportKind.spotted, anchor,
                sessionId: 1)
          ],
          maintenances: maintenances,
        ));

    test('active within lifetime, then waiting, possible, unknown', () {
      expect(
          ReportHubPredictor.shared(_whale,
                  stateWith(_now.subtract(const Duration(minutes: 10))), _now)
              .phase,
          ReportHubPhase.active);
      expect(
          ReportHubPredictor.shared(_whale,
                  stateWith(_now.subtract(const Duration(hours: 2))), _now)
              .phase,
          ReportHubPhase.waiting);
      expect(
          ReportHubPredictor.shared(_whale,
                  stateWith(_now.subtract(const Duration(hours: 15))), _now)
              .phase,
          ReportHubPhase.possible);
      expect(
          ReportHubPredictor.shared(_whale,
                  stateWith(_now.subtract(const Duration(hours: 26))), _now)
              .phase,
          ReportHubPhase.unknown);
    });

    test('spawned channel ends after despawn', () {
      final anchor = _now.subtract(const Duration(minutes: 10));
      expect(
          ReportHubPredictor.sharedChannels(
                  _whale, stateWith(anchor), _now)["serendia_05"]!
              .phase,
          ReportHubPhase.active);
      expect(
        ReportHubPredictor.sharedChannels(_whale, stateWith(anchor),
                _now.add(const Duration(minutes: 25)))["serendia_05"]!
            .phase,
        ReportHubPhase.ended,
      );
    });

    test('confirmed maintenance after anchor invalidates prediction', () {
      final anchor = _now.subtract(const Duration(hours: 2));
      final state = stateWith(anchor, maintenances: [
        _maintenance(1, start: _now.subtract(const Duration(hours: 1)))
      ]);
      expect(ReportHubPredictor.shared(_whale, state, _now).phase,
          ReportHubPhase.unknown);
    });

    test('unconfirmed maintenance only dims prediction', () {
      final anchor = _now.subtract(const Duration(hours: 2));
      final state = stateWith(anchor, maintenances: [
        _maintenance(1,
            start: _now.subtract(const Duration(hours: 1)), confirmed: false)
      ]);
      final prediction = ReportHubPredictor.shared(_whale, state, _now);
      expect(prediction.phase, ReportHubPhase.waiting);
      expect(prediction.uncertain, isTrue);
    });
  });

  group('maretta', () {
    ReportHubPrediction predict(ReportKind kind, Duration ago) {
      final status =
          _channel("MARETTA", "balenos_01", kind, _now.subtract(ago));
      final state =
          ReportHubState.empty(BDORegion.KR).merge(_status(channels: [status]));
      return ReportHubPredictor.channelRespawn(
          _maretta, state.channelOf("MARETTA", "balenos_01"), state, _now);
    }

    test('killed: waiting until respawn, then presumed', () {
      final waiting = predict(ReportKind.killed, const Duration(minutes: 20));
      expect(waiting.phase, ReportHubPhase.waiting);
      expect(waiting.until, _now.add(const Duration(minutes: 40)));
      expect(predict(ReportKind.killed, const Duration(minutes: 70)).phase,
          ReportHubPhase.presumed);
    });

    test('spotted is active', () {
      expect(predict(ReportKind.spotted, const Duration(minutes: 3)).phase,
          ReportHubPhase.active);
    });

    test('no report is unknown', () {
      final state = ReportHubState.empty(BDORegion.KR);
      expect(
          ReportHubPredictor.channelRespawn(_maretta, null, state, _now).phase,
          ReportHubPhase.unknown);
    });

    test(
        'sort: active, presumed (recent first), waiting (soonest first), unknown',
        () {
      final items = [
        const ReportHubPrediction(phase: ReportHubPhase.unknown),
        ReportHubPrediction(
            phase: ReportHubPhase.waiting,
            until: _now.add(const Duration(minutes: 30))),
        ReportHubPrediction(
            phase: ReportHubPhase.presumed,
            since: _now.subtract(const Duration(minutes: 40))),
        ReportHubPrediction(
            phase: ReportHubPhase.waiting,
            until: _now.add(const Duration(minutes: 5))),
        ReportHubPrediction(
            phase: ReportHubPhase.presumed,
            since: _now.subtract(const Duration(minutes: 5))),
        ReportHubPrediction(phase: ReportHubPhase.active, since: _now),
      ]..sort(ReportHubPredictor.compareRespawn);
      expect(items.map((item) => item.phase).toList(), [
        ReportHubPhase.active,
        ReportHubPhase.presumed,
        ReportHubPhase.presumed,
        ReportHubPhase.waiting,
        ReportHubPhase.waiting,
        ReportHubPhase.unknown,
      ]);
      expect(items[1].since, _now.subtract(const Duration(minutes: 5)));
      expect(items[3].until, _now.add(const Duration(minutes: 5)));
    });
  });

  group('buff', () {
    test('active until lifetime ends', () {
      final status = _channel("SUN", "balenos_01", ReportKind.activated,
          _now.subtract(const Duration(minutes: 20)));
      final state =
          ReportHubState.empty(BDORegion.KR).merge(_status(channels: [status]));
      final active = ReportHubPredictor.buff(
          _sun, state.channelOf("SUN", "balenos_01"), state, _now);
      expect(active.phase, ReportHubPhase.active);
      expect(active.until, _now.add(const Duration(minutes: 40)));
      expect(
        ReportHubPredictor.buff(_sun, state.channelOf("SUN", "balenos_01"),
                state, _now.add(const Duration(minutes: 41)))
            .phase,
        ReportHubPhase.unknown,
      );
    });

    test('confirmed maintenance clears buffs', () {
      final status = _channel("SUN", "balenos_01", ReportKind.activated,
          _now.subtract(const Duration(minutes: 20)));
      final state = ReportHubState.empty(BDORegion.KR).merge(_status(
        channels: [status],
        maintenances: [
          _maintenance(1, start: _now.subtract(const Duration(minutes: 10)))
        ],
      ));
      expect(
          ReportHubPredictor.buff(
                  _sun, state.channelOf("SUN", "balenos_01"), state, _now)
              .phase,
          ReportHubPhase.unknown);
    });
  });

  group('maintenance', () {
    final policy = ReportHubPolicy.fromJson({
      "region": "KR",
      "enabled": true,
      "timezone": "Asia/Seoul",
      "utcOffsetMinutes": 540,
      "regularMaintenanceDay": "WEDNESDAY",
      "channels": ["balenos_01"],
      "targets": [],
      "verifiedThreshold": 2,
    });

    test('ask server open on regular day in region time', () {
      final empty = ReportHubState.empty(BDORegion.KR);
      expect(
          ReportHubPredictor.shouldAskServerOpen(policy, empty, _now), isTrue);
      // UTC 수요일 16:00 = KST 목요일 01:00 → 정기점검일 아님
      expect(
          ReportHubPredictor.shouldAskServerOpen(
              policy, empty, DateTime.utc(2026, 11, 4, 16)),
          isFalse);
      final opened = empty.merge(_status(maintenances: [
        _maintenance(1, end: _now.subtract(const Duration(hours: 2)))
      ]));
      expect(ReportHubPredictor.shouldAskServerOpen(policy, opened, _now),
          isFalse);
    });

    test('in progress when confirmed start without end', () {
      final state = ReportHubState.empty(BDORegion.KR).merge(_status(
          maintenances: [
            _maintenance(1, start: _now.subtract(const Duration(hours: 1)))
          ]));
      expect(ReportHubPredictor.isMaintenanceInProgress(state, _now), isTrue);
    });
  });
}
