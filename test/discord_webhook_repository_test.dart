import 'package:flutter_test/flutter_test.dart';
import 'package:karanda/enums/bdo_news_category.dart';
import 'package:karanda/enums/discord_webhook_result_kind.dart';
import 'package:karanda/model/discord_webhook.dart';
import 'package:karanda/repository/discord_webhook_repository.dart';
import 'package:karanda/utils/discord_webhook_url.dart';

import 'support/fake_discord_webhook_settings_data_source.dart';

String _url(String id) => "https://discord.com/api/webhooks/$id/token_$id";

DiscordWebhookUrl _parsed(String id) => DiscordWebhookUrl.tryParse(_url(id))!;

final _ok = DiscordWebhookRepository.result(DiscordWebhookResultKind.success, test: true);

DiscordWebhook _webhook(String id, {bool enabled = true, bool invalidated = false}) =>
    DiscordWebhook(
      id: id,
      name: "hook $id",
      newsCategories: {BdoNewsCategory.notice},
      enabled: enabled,
      invalidated: invalidated,
      createdAt: DateTime.utc(2026, 11, 1).add(Duration(minutes: int.parse(id))),
    );

void main() {
  test("저장된 목록과 주소를 불러온다", () async {
    final source = FakeDiscordWebhookSettingsDataSource(
      webhooks: [_webhook("200"), _webhook("100")],
      urls: {"100": _url("100"), "200": _url("200")},
    );
    final repository = DiscordWebhookRepository(dataSource: source);
    await repository.ready;
    expect(repository.webhooks.map((e) => e.id), ["100", "200"]);
    expect(repository.urlOf("100"), _url("100"));
  });

  test("주소를 잃은 웹훅은 자동 비활성화로 불러온다", () async {
    final source = FakeDiscordWebhookSettingsDataSource(
      webhooks: [_webhook("100"), _webhook("200")],
      urls: {"100": _url("100"), "200": _url("999")},
    );
    final repository = DiscordWebhookRepository(dataSource: source);
    await repository.ready;
    expect(repository.find("100")!.active, isTrue);
    expect(repository.find("200")!.invalidated, isTrue);
    expect(repository.find("200")!.enabled, isFalse);
    expect(repository.urlOf("200"), isNull);
    expect(source.savedList.last["invalidated"], isTrue);
  });

  test("추가하면 켜진 상태로 저장되고 주소는 목록 JSON에 들어가지 않는다", () async {
    final source = FakeDiscordWebhookSettingsDataSource();
    final repository = DiscordWebhookRepository(dataSource: source);
    await repository.add(
      url: _parsed("100"),
      name: "길드",
      newsCategories: {BdoNewsCategory.event},
      lastResult: _ok,
    );
    expect(repository.find("100")!.enabled, isTrue);
    expect(source.urls["100"], _url("100"));
    expect(source.savedList.toString().contains("token_100"), isFalse);
  });

  test("같은 웹훅과 최대 개수 초과는 추가할 수 없다", () async {
    final source = FakeDiscordWebhookSettingsDataSource(
      webhooks: [for (var i = 1; i <= 4; i++) _webhook("$i")],
      urls: {for (var i = 1; i <= 4; i++) "$i": _url("$i")},
    );
    final repository = DiscordWebhookRepository(dataSource: source);
    expect(
      () => repository.add(url: _parsed("1"), name: "a", newsCategories: {BdoNewsCategory.lab}, lastResult: _ok),
      throwsStateError,
    );
    await repository.add(url: _parsed("5"), name: "a", newsCategories: {BdoNewsCategory.lab}, lastResult: _ok);
    expect(
      () => repository.add(url: _parsed("6"), name: "a", newsCategories: {BdoNewsCategory.lab}, lastResult: _ok),
      throwsStateError,
    );
  });

  test("주소를 바꾸면 id가 바뀌고 이전 주소는 지우며 자동 비활성화가 풀린다", () async {
    final source = FakeDiscordWebhookSettingsDataSource(
      webhooks: [_webhook("100", enabled: false, invalidated: true)],
      urls: {"100": _url("100")},
    );
    final repository = DiscordWebhookRepository(dataSource: source);
    await repository.replaceUrl("100", url: _parsed("300"), lastResult: _ok);
    expect(repository.find("100"), isNull);
    final replaced = repository.find("300")!;
    expect(replaced.active, isTrue);
    expect(replaced.name, "hook 100");
    expect(source.urls.keys, ["300"]);
  });

  test("다른 웹훅과 같은 주소로는 바꿀 수 없다", () async {
    final source = FakeDiscordWebhookSettingsDataSource(
      webhooks: [_webhook("100"), _webhook("200")],
      urls: {"100": _url("100"), "200": _url("200")},
    );
    final repository = DiscordWebhookRepository(dataSource: source);
    expect(() => repository.replaceUrl("100", url: _parsed("200"), lastResult: _ok),
        throwsStateError);
  });

  test("자동 비활성화된 웹훅은 스위치로 켤 수 없다", () async {
    final source = FakeDiscordWebhookSettingsDataSource(
      webhooks: [_webhook("100")],
      urls: {"100": _url("100")},
    );
    final repository = DiscordWebhookRepository(dataSource: source);
    await repository.markInvalidated(
      "100",
      DiscordWebhookRepository.result(DiscordWebhookResultKind.notFound, test: false),
    );
    await repository.setEnabled("100", true);
    expect(repository.find("100")!.active, isFalse);
  });

  test("삭제하면 주소도 지운다", () async {
    final source = FakeDiscordWebhookSettingsDataSource(
      webhooks: [_webhook("100")],
      urls: {"100": _url("100")},
    );
    final repository = DiscordWebhookRepository(dataSource: source);
    await repository.delete("100");
    expect(repository.webhooks, isEmpty);
    expect(source.urls, isEmpty);
    expect(repository.urlOf("100"), isNull);
  });
}
