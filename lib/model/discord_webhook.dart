import 'package:karanda/enums/bdo_news_category.dart';
import 'package:karanda/model/discord_webhook_result.dart';
import 'package:karanda/utils/discord_webhook_url.dart';

/// 등록한 Discord 웹훅 하나의 설정.
///
/// 주소(토큰 포함)는 secure storage에만 두고 이 모델에는 담지 않는다.
class DiscordWebhook {
  /// 최대 등록 개수
  static const int maxCount = 5;

  /// Discord 웹훅 id (주소 경로의 숫자)
  final String id;

  /// 목록 표시 이름. 기본값은 Discord 웹훅 이름
  final String name;

  /// 받을 뉴스 카테고리 (1개 이상)
  final Set<BdoNewsCategory> newsCategories;

  /// 전송 켜기 (목록 스위치)
  final bool enabled;

  /// 401·403·404로 자동 비활성화됨. 주소를 다시 저장해야 풀린다
  final bool invalidated;

  final DiscordWebhookResult? lastResult;
  final DateTime createdAt;

  const DiscordWebhook({
    required this.id,
    required this.name,
    required this.newsCategories,
    required this.enabled,
    this.invalidated = false,
    this.lastResult,
    required this.createdAt,
  });

  /// 지금 전송 대상이 될 수 있는지
  bool get active => enabled && !invalidated;

  bool receivesNews(BdoNewsCategory category) =>
      active && newsCategories.contains(category);

  String get maskedUrl => DiscordWebhookUrl.mask(id);

  String get logId => DiscordWebhookUrl.logId(id);

  /// 이름을 정하지 않았을 때 쓰는 기본 이름 (`웹훅 4417` 형식의 숫자 부분)
  static String fallbackNameSuffix(String id) =>
      id.length > 4 ? id.substring(id.length - 4) : id;

  DiscordWebhook copyWith({
    String? id,
    String? name,
    Set<BdoNewsCategory>? newsCategories,
    bool? enabled,
    bool? invalidated,
    DiscordWebhookResult? lastResult,
  }) {
    return DiscordWebhook(
      id: id ?? this.id,
      name: name ?? this.name,
      newsCategories: newsCategories ?? this.newsCategories,
      enabled: enabled ?? this.enabled,
      invalidated: invalidated ?? this.invalidated,
      lastResult: lastResult ?? this.lastResult,
      createdAt: createdAt,
    );
  }

  factory DiscordWebhook.fromJson(Map json) {
    return DiscordWebhook(
      id: json["id"],
      name: json["name"] ?? "",
      newsCategories: {
        for (final name in List<String>.from(json["newsCategories"] ?? []))
          if (BdoNewsCategory.values.any((e) => e.name == name))
            BdoNewsCategory.values.byName(name),
      },
      enabled: json["enabled"] ?? false,
      invalidated: json["invalidated"] ?? false,
      lastResult: json["lastResult"] == null
          ? null
          : DiscordWebhookResult.fromJson(json["lastResult"]),
      createdAt: DateTime.parse(json["createdAt"]),
    );
  }

  Map toJson() {
    return {
      "id": id,
      "name": name,
      "newsCategories": newsCategories.map((e) => e.name).toList(),
      "enabled": enabled,
      "invalidated": invalidated,
      "lastResult": lastResult?.toJson(),
      "createdAt": createdAt.toIso8601String(),
    };
  }
}
