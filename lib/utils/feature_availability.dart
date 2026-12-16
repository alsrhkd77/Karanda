/// 개발 중인 기능의 공개 여부.
///
/// `false`면 진입점(타일·라우트)을 숨기고 백그라운드 동작(실시간 연결·전송·알림·오버레이)도 하지 않는다.
/// 로직과 사용자가 저장한 설정은 유지하므로, 기능이 완성되면 값만 `true`로 바꾸면 된다.
abstract final class FeatureAvailability {
  /// Reporter Hub (docs/features/report-hub.md)
  static const bool reportHub = false;

  /// Discord 웹훅 (docs/features/discord-webhook.md)
  static const bool discordWebhook = false;
}
