import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karanda/data_source/discord_webhook_api.dart';
import 'package:karanda/enums/bdo_news_category.dart';
import 'package:karanda/enums/bdo_region.dart';
import 'package:karanda/enums/discord_webhook_result_kind.dart';
import 'package:karanda/model/bdo_news.dart';
import 'package:karanda/model/discord_webhook.dart';
import 'package:karanda/repository/discord_webhook_repository.dart';
import 'package:karanda/service/discord_webhook_dispatcher.dart';
import 'package:karanda/utils/discord_webhook_embed.dart';
import 'package:logging/logging.dart';

import 'support/fake_discord_webhook_settings_data_source.dart';

String _url(String id) => "https://discord.com/api/webhooks/$id/secret_token_$id";

/// 웹훅 id별로 정해 둔 응답을 차례로 돌려준다. 다 쓰면 204
class _FakeApi implements DiscordWebhookApi {
  final Map<String, List<DiscordWebhookResponse>> scripts;
  final List<(String id, String title)> posts = [];

  _FakeApi([Map<String, List<DiscordWebhookResponse>>? scripts]) : scripts = scripts ?? {};

  @override
  Future<DiscordWebhookResponse> post(String url, Map<String, dynamic> body) async {
    final id = url.split("/")[5];
    posts.add((id, (body["embeds"] as List).first["title"]));
    final script = scripts[id];
    if (script == null || script.isEmpty) return const DiscordWebhookResponse(statusCode: 204);
    return script.removeAt(0);
  }

  @override
  Future<String?> fetchName(String url) async => null;
}

DiscordWebhook _webhook(String id) => DiscordWebhook(
      id: id,
      name: "hook $id",
      newsCategories: {BdoNewsCategory.notice},
      enabled: true,
      createdAt: DateTime.utc(2026, 11, 1),
    );

Map<String, dynamic> _body(String title) => {
      "allowed_mentions": {"parse": <String>[]},
      "embeds": [
        {"title": title}
      ],
    };

void main() {
  late DiscordWebhookRepository repository;
  late List<Duration> delays;
  late List<DiscordWebhook> invalidated;
  late List<String> logs;
  StreamSubscription<LogRecord>? logSubscription;

  Future<DiscordWebhookDispatcher> setUpDispatcher(_FakeApi api, List<String> ids) async {
    repository = DiscordWebhookRepository(
      dataSource: FakeDiscordWebhookSettingsDataSource(
        webhooks: [for (final id in ids) _webhook(id)],
        urls: {for (final id in ids) id: _url(id)},
      ),
    );
    await repository.ready;
    return DiscordWebhookDispatcher(
      repository: repository,
      api: api,
      onInvalidated: invalidated.add,
      delay: (d) async => delays.add(d),
    );
  }

  setUp(() {
    delays = [];
    invalidated = [];
    logs = [];
    Logger.root.level = Level.ALL;
    logSubscription = Logger.root.onRecord.listen((r) => logs.add("${r.message} ${r.error ?? ""}"));
  });

  tearDown(() => logSubscription?.cancel());

  test("웹훅마다 순서대로 보내고 결과를 기록한다", () async {
    final api = _FakeApi();
    final dispatcher = await setUpDispatcher(api, ["111", "222"]);
    dispatcher.enqueue("111", "news a", _body("a"));
    dispatcher.enqueue("222", "news a", _body("a"));
    dispatcher.enqueue("111", "news b", _body("b"));
    await dispatcher.whenIdle();
    expect(api.posts.where((e) => e.$1 == "111").map((e) => e.$2), ["a", "b"]);
    expect(api.posts.where((e) => e.$1 == "222").map((e) => e.$2), ["a"]);
    expect(repository.find("111")!.lastResult!.kind, DiscordWebhookResultKind.success);
  });

  test("429는 retry_after만큼 기다린 뒤 같은 항목을 다시 보낸다(횟수 제한 없음)", () async {
    final api = _FakeApi({
      "111": [
        for (var i = 0; i < 5; i++)
          const DiscordWebhookResponse(statusCode: 429, retryAfter: Duration(milliseconds: 1500)),
      ],
    });
    final dispatcher = await setUpDispatcher(api, ["111"]);
    dispatcher.enqueue("111", "news a", _body("a"));
    await dispatcher.whenIdle();
    expect(api.posts.length, 6);
    expect(delays.length, 5);
    expect(delays.every((d) => d > const Duration(milliseconds: 1000)), isTrue);
  });

  test("Remaining 0이면 Reset-After만큼 기다린다", () async {
    final api = _FakeApi({
      "111": [
        const DiscordWebhookResponse(
          statusCode: 204,
          rateLimitRemaining: 0,
          rateLimitResetAfter: Duration(seconds: 2),
        ),
      ],
    });
    final dispatcher = await setUpDispatcher(api, ["111"]);
    dispatcher.enqueue("111", "news a", _body("a"));
    dispatcher.enqueue("111", "news b", _body("b"));
    await dispatcher.whenIdle();
    expect(api.posts.length, 2);
    expect(delays.single > const Duration(seconds: 1), isTrue);
  });

  test("404면 그 웹훅만 무효로 바꾸고 남은 큐를 버린다", () async {
    final api = _FakeApi({
      "111": [const DiscordWebhookResponse(statusCode: 404)],
    });
    final dispatcher = await setUpDispatcher(api, ["111", "222"]);
    dispatcher.enqueue("111", "news a", _body("a"));
    dispatcher.enqueue("111", "news b", _body("b"));
    dispatcher.enqueue("222", "news a", _body("a"));
    dispatcher.enqueue("222", "news b", _body("b"));
    await dispatcher.whenIdle();
    expect(api.posts.where((e) => e.$1 == "111").length, 1);
    expect(api.posts.where((e) => e.$1 == "222").length, 2);
    expect(repository.find("111")!.invalidated, isTrue);
    expect(repository.find("111")!.enabled, isFalse);
    expect(repository.find("222")!.active, isTrue);
    expect(invalidated.map((e) => e.id), ["111"]);
  });

  test("5xx·네트워크 오류는 2·4·8초 뒤 최대 3번 다시 보내고 버린다", () async {
    final api = _FakeApi({
      "111": [
        const DiscordWebhookResponse(statusCode: 502),
        const DiscordWebhookResponse(errorType: Exception),
        const DiscordWebhookResponse(statusCode: 500),
        const DiscordWebhookResponse(statusCode: 503),
      ],
    });
    final dispatcher = await setUpDispatcher(api, ["111"]);
    dispatcher.enqueue("111", "news a", _body("a"));
    dispatcher.enqueue("111", "news b", _body("b"));
    await dispatcher.whenIdle();
    expect(api.posts.map((e) => e.$2), ["a", "a", "a", "a", "b"]);
    expect(delays.length, 3);
    expect(delays[0] <= const Duration(seconds: 2), isTrue);
    expect(delays[2] > const Duration(seconds: 7), isTrue);
  });

  test("400은 재시도 없이 버린다", () async {
    final api = _FakeApi({
      "111": [const DiscordWebhookResponse(statusCode: 400)],
    });
    final dispatcher = await setUpDispatcher(api, ["111"]);
    dispatcher.enqueue("111", "news a", _body("a"));
    dispatcher.enqueue("111", "news b", _body("b"));
    await dispatcher.whenIdle();
    expect(api.posts.map((e) => e.$2), ["a", "b"]);
    expect(repository.find("111")!.active, isTrue);
  });

  test("큐는 웹훅당 50건까지만 둔다", () async {
    final api = _FakeApi();
    final dispatcher = await setUpDispatcher(api, ["111"]);
    for (var i = 0; i < 60; i++) {
      dispatcher.enqueue("111", "news $i", _body("$i"));
    }
    await dispatcher.whenIdle();
    // 넘친 10건(0~9)은 오래된 것부터 버려진다
    expect(api.posts.length, 50);
    expect(api.posts.first.$2, "10");
    expect(api.posts.last.$2, "59");
  });

  test("꺼진 웹훅에는 보내지 않는다", () async {
    final api = _FakeApi();
    final dispatcher = await setUpDispatcher(api, ["111"]);
    await repository.setEnabled("111", false);
    dispatcher.enqueue("111", "news a", _body("a"));
    await dispatcher.whenIdle();
    expect(api.posts, isEmpty);
  });

  test("로그에는 토큰이 남지 않는다", () async {
    final api = _FakeApi({
      "111": [const DiscordWebhookResponse(statusCode: 404)],
      "222": [const DiscordWebhookResponse(errorType: Exception), const DiscordWebhookResponse(statusCode: 400)],
    });
    final dispatcher = await setUpDispatcher(api, ["111", "222"]);
    dispatcher.enqueue("111", "news a", _body("a"));
    dispatcher.enqueue("222", "news a", _body("a"));
    await dispatcher.whenIdle();
    expect(logs, isNotEmpty);
    expect(logs.any((e) => e.contains("secret_token") || e.contains("discord.com")), isFalse);
  });

  group("DiscordWebhookEmbed.news", () {
    final event = BdoNews(
      id: "n1",
      region: BDORegion.KR,
      category: BdoNewsCategory.event,
      title: "@everyone ${"가" * 300}",
      url: "https://www.kr.playblackdesert.com/ko-KR/News/Detail?boardNo=1",
      thumbnail: "https://s1.pearlcdn.com/a.jpg",
      publishedAt: DateTime.utc(2026, 11, 7, 5, 2),
      deadline: DateTime(2026, 11, 26),
    );

    test("멘션을 막고 제목·설명·색·푸터를 채운다", () {
      final body = DiscordWebhookEmbed.news(
        event,
        appRegion: BDORegion.KR,
        categoryName: "이벤트",
        untilText: "2026.11.26 까지",
      );
      expect(body["allowed_mentions"], {"parse": []});
      final embed = (body["embeds"] as List).single as Map;
      expect((embed["title"] as String).characters.length, 256);
      expect(embed["description"], "2026.11.26 까지");
      expect(embed["color"], 0xFF9800);
      expect(embed["image"], {"url": "https://s1.pearlcdn.com/a.jpg"});
      expect(embed["footer"], {"text": "KR · 이벤트"});
      expect(embed["timestamp"], "2026-11-07T05:02:00.000Z");
      expect(body.containsKey("username"), isFalse);
    });

    test("이벤트가 아니면 기간 문구와 빈 썸네일을 넣지 않는다", () {
      final notice = BdoNews(
        id: "n2",
        region: BDORegion.LAB,
        category: BdoNewsCategory.lab,
        title: "연구소",
        url: "https://blackdesert.pearlabyss.com/ko-KR/News/1",
        publishedAt: DateTime.utc(2026, 11, 7),
      );
      final embed = (DiscordWebhookEmbed.news(notice,
              appRegion: BDORegion.NA, categoryName: "Lab", untilText: "x")["embeds"] as List)
          .single as Map;
      expect(embed.containsKey("description"), isFalse);
      expect(embed.containsKey("image"), isFalse);
      expect(embed["url"], "https://blackdesert.pearlabyss.com/en-US/News/1");
    });
  });
}
