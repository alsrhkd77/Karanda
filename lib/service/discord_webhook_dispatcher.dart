import 'dart:async';
import 'dart:collection';

import 'package:karanda/data_source/discord_webhook_api.dart';
import 'package:karanda/enums/discord_webhook_result_kind.dart';
import 'package:karanda/model/discord_webhook.dart';
import 'package:karanda/repository/discord_webhook_repository.dart';
import 'package:karanda/utils/discord_webhook_url.dart';
import 'package:logging/logging.dart';

final _log = Logger('discord_webhook');

typedef DiscordWebhookDelay = Future<void> Function(Duration duration);

/// 웹훅별 직렬 전송 큐 (스펙 "전송 큐 · 레이트리밋 · 실패 처리").
///
/// Discord 레이트리밋이 웹훅 단위라 웹훅마다 큐를 따로 두고, 한 웹훅에는 한 번에 한 요청만 보낸다.
class DiscordWebhookDispatcher {
  static const int queueLimit = 50;
  static const List<Duration> retryDelays = [
    Duration(seconds: 2),
    Duration(seconds: 4),
    Duration(seconds: 8),
  ];

  /// 429 본문에 `retry_after`가 없을 때 기다릴 시간
  static const Duration _defaultRetryAfter = Duration(seconds: 1);

  final DiscordWebhookRepository _repository;
  final DiscordWebhookApi _api;
  final void Function(DiscordWebhook webhook) _onInvalidated;
  final DiscordWebhookDelay _delay;

  final Map<String, _WebhookQueue> _queues = {};

  DiscordWebhookDispatcher({
    required DiscordWebhookRepository repository,
    required DiscordWebhookApi api,
    required void Function(DiscordWebhook webhook) onInvalidated,
    DiscordWebhookDelay? delay,
  })  : _repository = repository,
        _api = api,
        _onInvalidated = onInvalidated,
        _delay = delay ?? Future.delayed;

  /// [label]은 로그용 식별자(`news <newsId>`)다. 본문·주소는 로그에 남기지 않는다.
  void enqueue(String webhookId, String label, Map<String, dynamic> body) {
    final queue = _queues.putIfAbsent(webhookId, _WebhookQueue.new);
    queue.items.add(_Item(label, body));
    if (queue.items.length > queueLimit) {
      final dropped = queue.items.removeFirst();
      _log.warning('Discord webhook queue full, dropped (${DiscordWebhookUrl.logId(webhookId)}, ${dropped.label})');
    }
    queue.running ??= _run(webhookId, queue);
  }

  /// [activeIds]에 없는 웹훅(삭제·꺼짐·무효)의 남은 큐를 버린다
  void retainOnly(Set<String> activeIds) {
    for (final entry in _queues.entries) {
      if (!activeIds.contains(entry.key)) entry.value.items.clear();
    }
  }

  /// 모든 큐가 빌 때까지 기다린다 (테스트용)
  Future<void> whenIdle() async {
    while (true) {
      final running = [for (final q in _queues.values) if (q.running != null) q.running!];
      if (running.isEmpty) return;
      await Future.wait(running);
    }
  }

  Future<void> _run(String id, _WebhookQueue queue) async {
    final logId = DiscordWebhookUrl.logId(id);
    // 한 번 양보한다. 동기로 끝나 버리면 finally의 `running = null`이
    // enqueue의 `running ??= _run(...)` 대입보다 먼저 실행돼 큐가 "실행 중"으로 굳는다.
    await Future<void>.value();
    try {
      while (queue.items.isNotEmpty) {
        final webhook = _repository.find(id);
        final url = _repository.urlOf(id);
        if (webhook == null || url == null || !webhook.active) {
          queue.items.clear();
          break;
        }
        final wait = queue.notBefore?.difference(DateTime.now());
        queue.notBefore = null;
        if (wait != null && wait > Duration.zero) {
          await _delay(wait);
          continue; // 기다리는 동안 웹훅 상태가 바뀌었을 수 있다
        }

        final item = queue.items.first;
        final response = await _api.post(url, item.body);
        if (queue.items.isEmpty || !identical(queue.items.first, item)) continue;

        if (response.rateLimitRemaining == 0 && response.rateLimitResetAfter != null) {
          queue.waitFor(response.rateLimitResetAfter!);
        }
        switch (response.kind) {
          case DiscordWebhookResultKind.success:
            queue.items.removeFirst();
            _log.info('Discord webhook sent ($logId, ${item.label})');
            await _repository.recordResult(
              id,
              DiscordWebhookRepository.result(response.kind, test: false),
            );
          case DiscordWebhookResultKind.rateLimited:
            // 같은 항목 재시도. 횟수 제한에 넣지 않는다
            queue.waitFor(response.retryAfter ?? _defaultRetryAfter);
            _log.fine('Discord webhook rate limited ($logId)');
          case DiscordWebhookResultKind.notFound:
            queue.items.clear();
            _log.warning('Discord webhook failed, disabled ($logId, ${response.describe})');
            await _repository.markInvalidated(
              id,
              DiscordWebhookRepository.result(response.kind, test: false),
            );
            _onInvalidated(webhook);
          case DiscordWebhookResultKind.badRequest:
            queue.items.removeFirst();
            _log.warning('Discord webhook failed, dropped ($logId, ${response.describe}, ${item.label})');
            await _repository.recordResult(
              id,
              DiscordWebhookRepository.result(response.kind, test: false),
            );
          case DiscordWebhookResultKind.server:
          case DiscordWebhookResultKind.network:
            item.attempts++;
            if (item.attempts > retryDelays.length) {
              queue.items.removeFirst();
              _log.warning('Discord webhook failed, dropped ($logId, ${response.describe}, ${item.label})');
              await _repository.recordResult(
                id,
                DiscordWebhookRepository.result(response.kind, test: false),
              );
            } else {
              queue.waitFor(retryDelays[item.attempts - 1]);
              _log.fine('Discord webhook retry ${item.attempts} ($logId, ${response.describe})');
            }
        }
      }
    } catch (e, s) {
      // 저장 실패 등 예상 밖 오류. 주소가 섞일 수 있는 http 예외는 api에서 이미 걸렀다
      queue.items.clear();
      _log.severe('Discord webhook queue stopped ($logId)', e, s);
    } finally {
      queue.running = null;
    }
  }
}

class _WebhookQueue {
  final ListQueue<_Item> items = ListQueue();
  Future<void>? running;

  /// 이 시각 전에는 보내지 않는다 (레이트리밋·재시도 대기). 큐가 비어도 유지된다
  DateTime? notBefore;

  void waitFor(Duration duration) {
    final until = DateTime.now().add(duration);
    if (notBefore == null || until.isAfter(notBefore!)) notBefore = until;
  }
}

class _Item {
  final String label;
  final Map<String, dynamic> body;
  int attempts = 0;

  _Item(this.label, this.body);
}
