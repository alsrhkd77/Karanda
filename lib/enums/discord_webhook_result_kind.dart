/// Discord 웹훅 전송·테스트 결과 종류
enum DiscordWebhookResultKind {
  /// 2xx
  success,

  /// 401 · 403 · 404 — 웹훅 삭제·권한 상실
  notFound,

  /// 429
  rateLimited,

  /// 그 외 4xx — 페이로드 문제
  badRequest,

  /// 5xx
  server,

  /// 연결 실패·시간 초과 등 응답을 받지 못함
  network;

  static DiscordWebhookResultKind fromStatus(int status) {
    if (status >= 200 && status < 300) return success;
    if (status == 401 || status == 403 || status == 404) return notFound;
    if (status == 429) return rateLimited;
    if (status >= 500) return server;
    return badRequest;
  }
}
