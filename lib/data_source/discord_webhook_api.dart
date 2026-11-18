import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:karanda/enums/discord_webhook_result_kind.dart';

/// Discord 웹훅 응답 요약
class DiscordWebhookResponse {
  /// HTTP 상태 코드. 응답을 받지 못했으면 null
  final int? statusCode;

  /// 429일 때 다시 보내기까지 기다릴 시간
  final Duration? retryAfter;

  /// `X-RateLimit-Remaining`
  final int? rateLimitRemaining;

  /// `X-RateLimit-Reset-After`
  final Duration? rateLimitResetAfter;

  /// 응답을 받지 못한 경우의 예외 타입 (로그용, 메시지는 담지 않는다)
  final Type? errorType;

  const DiscordWebhookResponse({
    this.statusCode,
    this.retryAfter,
    this.rateLimitRemaining,
    this.rateLimitResetAfter,
    this.errorType,
  });

  DiscordWebhookResultKind get kind => statusCode == null
      ? DiscordWebhookResultKind.network
      : DiscordWebhookResultKind.fromStatus(statusCode!);

  /// 로그용 요약 (`status 404` / `ClientException`)
  String get describe => statusCode == null ? "$errorType" : "status $statusCode";
}

/// Discord 웹훅 HTTP 클라이언트.
///
/// Karanda 서버용 `RestClient`를 쓰지 않는다(경로 INFO 로그, Karanda 인증 헤더).
/// 주소에 토큰이 들어 있으므로 이 클래스는 로그를 남기지 않고, 예외도 밖으로 내보내지 않는다
/// (`ClientException.toString()`에 주소가 들어 있다).
class DiscordWebhookApi {
  final http.Client _client;

  static const Duration _timeout = Duration(seconds: 10);
  static const Map<String, String> _headers = {
    "Content-Type": "application/json",
  };

  DiscordWebhookApi({http.Client? client}) : _client = client ?? http.Client();

  Future<DiscordWebhookResponse> post(String url, Map<String, dynamic> body) async {
    try {
      final response = await _client
          .post(Uri.parse(url), headers: _headers, body: jsonEncode(body))
          .timeout(_timeout);
      return DiscordWebhookResponse(
        statusCode: response.statusCode,
        retryAfter: response.statusCode == 429 ? _retryAfter(response) : null,
        rateLimitRemaining:
            int.tryParse(response.headers["x-ratelimit-remaining"] ?? ""),
        rateLimitResetAfter:
            _seconds(response.headers["x-ratelimit-reset-after"]),
      );
    } catch (e) {
      return DiscordWebhookResponse(errorType: e.runtimeType);
    }
  }

  /// Discord에서 웹훅에 정한 이름. 실패하면 null
  Future<String?> fetchName(String url) async {
    try {
      final response = await _client.get(Uri.parse(url)).timeout(_timeout);
      if (response.statusCode != 200) return null;
      final name = (jsonDecode(utf8.decode(response.bodyBytes)) as Map)["name"];
      return name is String && name.trim().isNotEmpty ? name.trim() : null;
    } catch (e) {
      return null;
    }
  }

  Duration? _retryAfter(http.Response response) {
    try {
      final value = (jsonDecode(response.body) as Map)["retry_after"];
      if (value is num) return _fromSeconds(value.toDouble());
    } catch (_) {
      // 본문이 JSON이 아니면 헤더를 쓴다
    }
    return _seconds(response.headers["retry-after"]);
  }

  Duration? _seconds(String? value) {
    final seconds = double.tryParse(value ?? "");
    return seconds == null ? null : _fromSeconds(seconds);
  }

  Duration _fromSeconds(double seconds) =>
      Duration(milliseconds: (seconds * 1000).ceil());
}
