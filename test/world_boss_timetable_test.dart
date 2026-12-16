import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karanda/enums/bdo_region.dart';
import 'package:karanda/model/world_boss.dart';
import 'package:karanda/model/world_boss_schedule.dart';

/// `assets/data/world_boss_timetable.json`의 정합성 검사.
///
/// 이벤트 보스는 패치 때마다 JSON만 손으로 갱신하므로, 특정 이벤트의 날짜가 아니라
/// 어떤 이벤트가 들어와도 지켜져야 하는 조건만 검사한다.
void main() {
  List<Map> loadList(String path) =>
      (jsonDecode(File(path).readAsStringSync()) as List).cast<Map>();

  final timetable = loadList('assets/data/world_boss_timetable.json');

  int minutesOfWeek(int weekday, String time) {
    final parts = time.split(':').map(int.parse).toList();
    return (weekday * 24 * 60 + parts[0] * 60 + parts[1]) % (7 * 24 * 60);
  }

  test('KR 시간표는 KST와 UTC 값이 9시간 차이로 일치한다', () {
    for (final item in timetable.where((item) => item['region'] == 'KR')) {
      final kst = minutesOfWeek(item['weekday'], item['spawn time']);
      final utc = minutesOfWeek(item['utc weekday'], item['utc spawn time']);
      expect((kst - utc) % (7 * 24 * 60), 9 * 60, reason: '$item');
    }
  });

  test('같은 지역·시각에 같은 보스가 중복되지 않는다', () {
    final keys = timetable
        .map((item) => [
              item['region'],
              item['name'],
              item['utc weekday'],
              item['utc spawn time'],
            ].join('|'))
        .toList();
    expect(keys.toSet().length, keys.length);
  });

  test('이벤트 보스는 시작일과 종료일이 올바르고 이름이 번역되어 있다', () {
    final translations = ['ko-KR', 'en-US']
        .map((locale) => jsonDecode(
            File('assets/translations/$locale.json').readAsStringSync()) as Map)
        .toList();
    final events =
        timetable.where((item) => item['start'] != '' || item['end'] != '');

    for (final item in events) {
      final boss = WorldBoss.fromJson(item);
      expect(boss.isEventBoss, isTrue, reason: '$item');
      expect(boss.start!.isBefore(boss.end!), isTrue, reason: '$item');
      for (final translation in translations) {
        expect(translation.containsKey(boss.name), isTrue, reason: boss.name);
      }
    }
  });

  test('이벤트 보스는 시작일부터 종료일 전날까지만 시간표에 나온다', () {
    final boss = WorldBoss(
      name: 'event',
      weekday: 3,
      spawnTime: const TimeOfDay(hour: 12, minute: 0),
      region: BDORegion.KR,
      start: DateTime.parse('2026-12-16'),
      end: DateTime.parse('2026-12-30'),
    );
    bool isShown(DateTime spawnTime) =>
        WorldBossSchedule(spawnTime: spawnTime, bosses: [boss])
            .activatedBosses
            .isNotEmpty;

    expect(isShown(DateTime(2026, 12, 15, 23, 25)), isFalse);
    expect(isShown(DateTime(2026, 12, 16, 12)), isTrue);
    expect(isShown(DateTime(2026, 12, 29, 23, 25)), isTrue);
    // 종료일은 정기점검으로 이벤트가 끝나는 날이라 점검 후 첫 출현 시각부터 빠져야 한다.
    expect(isShown(DateTime(2026, 12, 30, 12)), isFalse);
  });
}
