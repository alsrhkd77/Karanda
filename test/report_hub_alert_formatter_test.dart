import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:karanda/enums/bdo_region.dart';
import 'package:karanda/enums/report_hub_alert_reason.dart';
import 'package:karanda/enums/report_kind.dart';
import 'package:karanda/model/report_hub/report_hub_alert.dart';
import 'package:karanda/utils/report_hub/report_hub_alert_formatter.dart';

ReportHubTranslate _translator(String file) {
  final Map<String, dynamic> json =
      jsonDecode(File("assets/translations/$file.json").readAsStringSync());
  return (key) {
    dynamic node = json;
    for (final part in key.split('.')) {
      if (node is! Map) return null;
      node = node[part];
    }
    return node is String ? node : null;
  };
}

String? _none(String key) => null;

void main() {
  final eventAt = DateTime.utc(2026, 11, 4, 12, 5);
  final time = DateFormat("HH:mm").format(eventAt.toLocal());
  final killed = ReportHubAlert(
    eventKey: "C:1:1",
    region: BDORegion.KR,
    target: "MARETTA",
    channel: "balenos_01",
    kind: ReportKind.killed,
    eventAt: eventAt,
    reason: ReportHubAlertReason.followed,
    reporterId: 1,
    reporterName: "가문",
  );

  test('korean text uses translated target, channel area and number', () {
    final text = ReportHubAlertFormatter.format(killed, _translator("ko-KR"));
    expect(text.title, "Reporter Hub");
    expect(text.body, "공허한 마레타 처치 · 발레노스 1 · $time · 가문 제보");
  });

  test('english text', () {
    final text = ReportHubAlertFormatter.format(killed, _translator("en-US"));
    expect(text.body, "Maretta killed · Balenos 1 · $time · by 가문");
  });

  test('missing translations fall back to humanized codes and english template',
      () {
    final text = ReportHubAlertFormatter.format(killed, _none);
    expect(text.body, "Maretta killed · Balenos 1 · $time · by 가문");
  });

  test(
      'channel area without translation is humanized (server added a new region area)',
      () {
    final tr = _translator("ko-KR");
    expect(ReportHubText.channel("grana_01", tr), "Grana 1");
    expect(ReportHubText.channel("season_03", tr), "시즌 3");
    expect(ReportHubText.target("NEW_TARGET", tr), "New Target");
  });

  test('single-channel areas are named without a number', () {
    final tr = _translator("ko-KR");
    expect(ReportHubText.channel("olvia", tr), "올비아");
    expect(ReportHubText.channel("arsha_nameless", tr), "아르샤: 무명");
    expect(ReportHubText.channel("heidel_02", tr), "하이델 2");
    expect(ReportHubText.area("arsha_nameless", tr), "아르샤: 무명");
    expect(ReportHubText.area("heidel_02", tr), "하이델");
  });

  test('same channel code is the same name in every region', () {
    final na = ReportHubAlert.tryParse({
      "type": "REPORT_HUB",
      "eventKey": "C:2:1",
      "region": "NA",
      "target": "SUN",
      "channel": "balenos_01",
      "kind": "ACTIVATED",
      "eventAt": eventAt.toIso8601String(),
      "reason": "VERIFIED",
      "reporterId": "7",
      "reporterName": "",
    })!;
    expect(na.region, BDORegion.NA);
    expect(na.reporterName, isNull);
    expect(ReportHubAlertFormatter.format(na, _translator("ko-KR")).body,
        "해 활성 · 발레노스 1 · $time부터");
  });

  test('server open alert', () {
    final open = ReportHubAlert.tryParse({
      "type": "REPORT_HUB",
      "eventKey": "M:3",
      "region": "KR",
      "target": "",
      "channel": "",
      "kind": "SERVER_OPEN",
      "eventAt": eventAt.toIso8601String(),
      "reason": "MAINTENANCE",
      "reporterId": "7",
      "reporterName": "가문",
    })!;
    expect(ReportHubAlertFormatter.format(open, _translator("ko-KR")).body,
        "서버 열림 · $time");
    expect(open.route, "/report-hub");
    expect(
        killed.route, "/report-hub/channels?target=MARETTA&channel=balenos_01");
  });

  test('non report hub data is ignored', () {
    expect(ReportHubAlert.tryParse({"type": "BDO_NEWS"}), isNull);
    expect(ReportHubAlert.tryParse({"type": "REPORT_HUB", "kind": "UNKNOWN"}),
        isNull);
  });
}
