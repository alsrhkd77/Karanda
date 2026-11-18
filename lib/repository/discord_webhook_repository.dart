import 'dart:async';

import 'package:karanda/data_source/discord_webhook_settings_data_source.dart';
import 'package:karanda/enums/bdo_news_category.dart';
import 'package:karanda/enums/discord_webhook_result_kind.dart';
import 'package:karanda/model/discord_webhook.dart';
import 'package:karanda/model/discord_webhook_result.dart';
import 'package:karanda/utils/discord_webhook_url.dart';
import 'package:logging/logging.dart';
import 'package:rxdart/rxdart.dart';

final _log = Logger('discord_webhook');

/// 등록한 Discord 웹훅 목록과 주소.
///
/// 주소(토큰 포함)는 메모리 캐시 [_urls]에만 두고 스트림·모델로 내보내지 않는다.
/// 로그에는 웹훅 id 끝 4자리([DiscordWebhook.logId])만 남기고, 사용자 입력인 이름은 남기지 않는다.
class DiscordWebhookRepository {
  final DiscordWebhookSettingsDataSource _dataSource;

  final _webhooks = BehaviorSubject<List<DiscordWebhook>>();
  final Map<String, String> _urls = {};
  late final Future<void> ready = _load();

  DiscordWebhookRepository({
    required DiscordWebhookSettingsDataSource dataSource,
  }) : _dataSource = dataSource {
    ready;
  }

  /// 웹훅 목록 (등록 순)
  Stream<List<DiscordWebhook>> get webhooksStream => _webhooks.stream;

  List<DiscordWebhook> get webhooks => _webhooks.valueOrNull ?? const [];

  DiscordWebhook? find(String id) {
    for (final webhook in webhooks) {
      if (webhook.id == id) return webhook;
    }
    return null;
  }

  /// 저장된 주소. 전송에만 쓰고 로그·화면에 쓰지 않는다
  String? urlOf(String id) => _urls[id];

  Future<void> _load() async {
    final loaded = await _dataSource.loadWebhooks();
    final result = <DiscordWebhook>[];
    var changed = false;
    for (final webhook in loaded) {
      final url = await _dataSource.readUrl(webhook.id);
      if (url != null && DiscordWebhookUrl.tryParse(url)?.id == webhook.id) {
        _urls[webhook.id] = url;
        result.add(webhook);
      } else {
        // 주소를 잃은 웹훅은 다시 등록하게 한다
        _log.warning('Discord webhook address missing (${webhook.logId})');
        result.add(webhook.copyWith(enabled: false, invalidated: true));
        changed = true;
      }
    }
    result.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    _webhooks.sink.add(result);
    if (changed) await _dataSource.saveWebhooks(result);
  }

  Future<void> add({
    required DiscordWebhookUrl url,
    required String name,
    required Set<BdoNewsCategory> newsCategories,
    required DiscordWebhookResult lastResult,
  }) async {
    await ready;
    if (find(url.id) != null || webhooks.length >= DiscordWebhook.maxCount) {
      throw StateError('Discord webhook cannot be added');
    }
    await _dataSource.writeUrl(url.id, url.url);
    _urls[url.id] = url.url;
    final webhook = DiscordWebhook(
      id: url.id,
      name: name,
      newsCategories: newsCategories,
      enabled: true,
      lastResult: lastResult,
      createdAt: DateTime.now(),
    );
    await _save([...webhooks, webhook]);
    _log.info('Discord webhook added (${webhook.logId})');
  }

  /// 이름·카테고리 변경 (편집 화면 저장)
  Future<void> updateSettings(
    String id, {
    required String name,
    required Set<BdoNewsCategory> newsCategories,
  }) async {
    await _modify(id, (e) => e.copyWith(name: name, newsCategories: newsCategories));
    _log.info('Discord webhook settings changed (${DiscordWebhookUrl.logId(id)}, '
        'categories = ${newsCategories.map((e) => e.name).join(",")})');
  }

  /// 주소 바꾸기. 테스트 성공한 새 주소만 받는다. 자동 비활성화도 풀린다.
  Future<void> replaceUrl(
    String oldId, {
    required DiscordWebhookUrl url,
    required DiscordWebhookResult lastResult,
  }) async {
    await ready;
    final current = find(oldId);
    if (current == null) return;
    if (url.id != oldId && find(url.id) != null) {
      throw StateError('Discord webhook already registered');
    }
    await _dataSource.writeUrl(url.id, url.url);
    _urls[url.id] = url.url;
    if (url.id != oldId) {
      await _dataSource.deleteUrl(oldId);
      _urls.remove(oldId);
    }
    final replaced = DiscordWebhook(
      id: url.id,
      name: current.name,
      newsCategories: current.newsCategories,
      enabled: current.invalidated ? true : current.enabled,
      lastResult: lastResult,
      createdAt: current.createdAt,
    );
    await _save([for (final e in webhooks) e.id == oldId ? replaced : e]);
    _log.info('Discord webhook address changed (${current.logId} -> ${replaced.logId})');
  }

  Future<void> setEnabled(String id, bool value) async {
    final current = find(id);
    if (current == null || current.invalidated || current.enabled == value) return;
    await _modify(id, (e) => e.copyWith(enabled: value));
    _log.info('Discord webhook ${value ? "enabled" : "disabled"} (${current.logId})');
  }

  /// 401·403·404 응답으로 자동 비활성화
  Future<void> markInvalidated(String id, DiscordWebhookResult result) async {
    await _modify(
      id,
      (e) => e.copyWith(enabled: false, invalidated: true, lastResult: result),
    );
  }

  Future<void> recordResult(String id, DiscordWebhookResult result) async {
    await _modify(id, (e) => e.copyWith(lastResult: result));
  }

  Future<void> delete(String id) async {
    await ready;
    if (find(id) == null) return;
    await _dataSource.deleteUrl(id);
    _urls.remove(id);
    await _save([for (final e in webhooks) if (e.id != id) e]);
    _log.info('Discord webhook removed (${DiscordWebhookUrl.logId(id)})');
  }

  Future<void> _modify(String id, DiscordWebhook Function(DiscordWebhook) update) async {
    await ready;
    if (find(id) == null) return;
    await _save([for (final e in webhooks) e.id == id ? update(e) : e]);
  }

  Future<void> _save(List<DiscordWebhook> value) async {
    _webhooks.sink.add(List.unmodifiable(value));
    await _dataSource.saveWebhooks(value);
  }

  /// 테스트 결과를 기록할 때 쓰는 헬퍼
  static DiscordWebhookResult result(DiscordWebhookResultKind kind, {required bool test}) =>
      DiscordWebhookResult(kind: kind, at: DateTime.now(), test: test);
}
