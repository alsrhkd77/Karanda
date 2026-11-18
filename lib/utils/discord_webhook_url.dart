/// Discord 웹훅 주소 검증 · id 추출 · 가림 표시.
///
/// 허용 형식(스펙 docs/features/discord-webhook.md "주소 검증"):
/// `https://{discord.com|discordapp.com|ptb.discord.com|canary.discord.com}/api[/v{n}]/webhooks/{숫자 id}/{토큰}`
/// 쿼리 문자열·프래그먼트·사용자 정보·포트는 허용하지 않는다.
class DiscordWebhookUrl {
  /// Discord 웹훅 id (숫자 문자열)
  final String id;

  /// 앞뒤 공백을 제거한 원본 주소. 토큰을 포함하므로 로그·화면에 쓰지 않는다.
  final String url;

  const DiscordWebhookUrl._(this.id, this.url);

  static const Set<String> _hosts = {
    "discord.com",
    "discordapp.com",
    "ptb.discord.com",
    "canary.discord.com",
  };

  static final RegExp _path =
      RegExp(r'^/api(?:/v\d+)?/webhooks/(\d+)/([A-Za-z0-9_\-]+)/?$');

  static final RegExp _invite =
      RegExp(r'^(?:https?://)?(?:www\.)?(?:discord\.gg|discord(?:app)?\.com/invite)/', caseSensitive: false);

  /// 형식이 맞으면 [DiscordWebhookUrl], 아니면 null
  static DiscordWebhookUrl? tryParse(String input) {
    final value = input.trim();
    final uri = Uri.tryParse(value);
    if (uri == null ||
        uri.scheme != "https" ||
        !_hosts.contains(uri.host.toLowerCase()) ||
        uri.userInfo.isNotEmpty ||
        uri.hasPort ||
        uri.hasQuery ||
        uri.hasFragment) {
      return null;
    }
    final match = _path.firstMatch(uri.path);
    if (match == null) return null;
    return DiscordWebhookUrl._(match.group(1)!, value);
  }

  /// 서버 초대 링크(`discord.gg/...`, `discord.com/invite/...`)처럼 보이는지
  static bool looksLikeInvite(String input) => _invite.hasMatch(input.trim());

  /// 화면 표시용 가린 주소. id만으로 만든다(토큰을 읽지 않는다).
  static String mask(String id) {
    final shortened =
        id.length > 8 ? "${id.substring(0, 4)}…${id.substring(id.length - 4)}" : id;
    return "discord.com/api/webhooks/$shortened/••••••••";
  }

  /// 로그용 짧은 식별자 (`#4417`)
  static String logId(String id) =>
      "#${id.length > 4 ? id.substring(id.length - 4) : id}";
}
