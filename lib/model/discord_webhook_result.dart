import 'package:karanda/enums/discord_webhook_result_kind.dart';

/// 웹훅의 마지막 테스트/전송 결과
class DiscordWebhookResult {
  final DiscordWebhookResultKind kind;
  final DateTime at;

  /// 테스트 전송 결과인지 (false면 실제 소식 전송)
  final bool test;

  const DiscordWebhookResult({
    required this.kind,
    required this.at,
    required this.test,
  });

  bool get success => kind == DiscordWebhookResultKind.success;

  factory DiscordWebhookResult.fromJson(Map json) {
    return DiscordWebhookResult(
      kind: DiscordWebhookResultKind.values.byName(json["kind"]),
      at: DateTime.parse(json["at"]),
      test: json["test"] ?? false,
    );
  }

  Map toJson() {
    return {
      "kind": kind.name,
      "at": at.toIso8601String(),
      "test": test,
    };
  }
}
