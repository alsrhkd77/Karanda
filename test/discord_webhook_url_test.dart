import 'package:flutter_test/flutter_test.dart';
import 'package:karanda/enums/bdo_news_category.dart';
import 'package:karanda/enums/discord_webhook_result_kind.dart';
import 'package:karanda/model/discord_webhook.dart';
import 'package:karanda/model/discord_webhook_result.dart';
import 'package:karanda/utils/discord_webhook_url.dart';

const _token = "Xk3fQ9vLm2Rt8wPz-bN4cYh7JdS1aE6u_KoV0iTgW5qHnZxM";

void main() {
  group("DiscordWebhookUrl.tryParse", () {
    test("허용 형식에서 id를 꺼낸다", () {
      for (final host in [
        "discord.com",
        "discordapp.com",
        "ptb.discord.com",
        "canary.discord.com",
        "DISCORD.COM",
      ]) {
        final parsed = DiscordWebhookUrl.tryParse(
            "https://$host/api/webhooks/1290384756120394417/$_token");
        expect(parsed?.id, "1290384756120394417", reason: host);
      }
      expect(
        DiscordWebhookUrl.tryParse(
                "  https://discord.com/api/v10/webhooks/123456789/$_token/  ")
            ?.id,
        "123456789",
      );
    });

    test("앞뒤 공백을 지운 주소를 보관한다", () {
      final parsed = DiscordWebhookUrl.tryParse(
          " https://discord.com/api/webhooks/123456789/$_token ");
      expect(parsed?.url, "https://discord.com/api/webhooks/123456789/$_token");
    });

    test("그 외 형식은 거부한다", () {
      for (final value in [
        "",
        "discord.com/api/webhooks/123/$_token",
        "http://discord.com/api/webhooks/123/$_token",
        "https://discord.gg/karanda",
        "https://evil.com/api/webhooks/123/$_token",
        "https://discord.com.evil.com/api/webhooks/123/$_token",
        "https://discord.com/api/webhooks/abc/$_token",
        "https://discord.com/api/webhooks/123",
        "https://discord.com/api/webhooks/123/$_token?wait=true",
        "https://discord.com/api/webhooks/123/$_token#x",
        "https://discord.com:8443/api/webhooks/123/$_token",
        "https://user@discord.com/api/webhooks/123/$_token",
        "https://discord.com/api/webhooks/123/$_token/slack",
      ]) {
        expect(DiscordWebhookUrl.tryParse(value), isNull, reason: value);
      }
    });

    test("호스트가 달라도 같은 웹훅은 같은 id다", () {
      final a = DiscordWebhookUrl.tryParse(
          "https://discord.com/api/webhooks/123456789/$_token");
      final b = DiscordWebhookUrl.tryParse(
          "https://discordapp.com/api/webhooks/123456789/$_token");
      expect(a!.id, b!.id);
    });
  });

  test("초대 링크를 알아본다", () {
    expect(DiscordWebhookUrl.looksLikeInvite("https://discord.gg/karanda"), isTrue);
    expect(DiscordWebhookUrl.looksLikeInvite("discord.gg/karanda"), isTrue);
    expect(DiscordWebhookUrl.looksLikeInvite("https://discord.com/invite/abc"), isTrue);
    expect(
        DiscordWebhookUrl.looksLikeInvite(
            "https://discord.com/api/webhooks/123/$_token"),
        isFalse);
  });

  test("가림 표시와 로그 id에는 토큰이 없다", () {
    expect(DiscordWebhookUrl.mask("1290384756120394417"),
        "discord.com/api/webhooks/1290…4417/••••••••");
    expect(DiscordWebhookUrl.mask("1234"), "discord.com/api/webhooks/1234/••••••••");
    expect(DiscordWebhookUrl.logId("1290384756120394417"), "#4417");
  });

  test("결과 종류는 상태 코드로 정한다", () {
    expect(DiscordWebhookResultKind.fromStatus(204), DiscordWebhookResultKind.success);
    expect(DiscordWebhookResultKind.fromStatus(401), DiscordWebhookResultKind.notFound);
    expect(DiscordWebhookResultKind.fromStatus(403), DiscordWebhookResultKind.notFound);
    expect(DiscordWebhookResultKind.fromStatus(404), DiscordWebhookResultKind.notFound);
    expect(DiscordWebhookResultKind.fromStatus(429), DiscordWebhookResultKind.rateLimited);
    expect(DiscordWebhookResultKind.fromStatus(400), DiscordWebhookResultKind.badRequest);
    expect(DiscordWebhookResultKind.fromStatus(503), DiscordWebhookResultKind.server);
  });

  test("DiscordWebhook JSON 왕복", () {
    final webhook = DiscordWebhook(
      id: "1290384756120394417",
      name: "길드 공지 채널",
      newsCategories: {BdoNewsCategory.notice, BdoNewsCategory.update},
      enabled: true,
      invalidated: true,
      lastResult: DiscordWebhookResult(
        kind: DiscordWebhookResultKind.notFound,
        at: DateTime.utc(2026, 11, 8, 0, 12),
        test: false,
      ),
      createdAt: DateTime.utc(2026, 11, 7, 5, 2),
    );
    final restored = DiscordWebhook.fromJson(webhook.toJson());
    expect(restored.id, webhook.id);
    expect(restored.name, webhook.name);
    expect(restored.newsCategories, webhook.newsCategories);
    expect(restored.enabled, isTrue);
    expect(restored.invalidated, isTrue);
    expect(restored.active, isFalse);
    expect(restored.lastResult?.kind, DiscordWebhookResultKind.notFound);
    expect(restored.createdAt, webhook.createdAt);
    expect(restored.toJson().toString().contains("token"), isFalse);
  });

  test("알 수 없는 카테고리 이름은 버린다", () {
    final restored = DiscordWebhook.fromJson({
      "id": "1",
      "name": "a",
      "newsCategories": ["notice", "unknown"],
      "createdAt": "2026-11-07T00:00:00.000Z",
    });
    expect(restored.newsCategories, {BdoNewsCategory.notice});
    expect(restored.enabled, isFalse);
  });
}
