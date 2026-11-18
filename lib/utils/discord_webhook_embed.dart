import 'package:flutter/widgets.dart';
import 'package:karanda/enums/bdo_news_category.dart';
import 'package:karanda/enums/bdo_region.dart';
import 'package:karanda/model/bdo_news.dart';
import 'package:karanda/ui/core/theme/app_colors.dart';

/// Discord 웹훅 메시지 본문 생성 (스펙 "메시지 형식").
///
/// 번역 문구는 호출하는 쪽이 넘긴다(서비스는 `tr()`, 테스트는 고정 문자열).
/// `allowed_mentions.parse = []`는 모든 메시지에 넣는다 — 외부 문자열의 `@everyone` 등이 울리면 안 된다.
class DiscordWebhookEmbed {
  static const int titleLimit = 256;
  static const int descriptionLimit = 4096;

  static Map<String, dynamic> news(
    BdoNews news, {
    required BDORegion appRegion,
    required String categoryName,
    String? untilText,
  }) {
    final description =
        news.category == BdoNewsCategory.event && news.deadline != null ? untilText : null;
    return _message({
      "title": _limit(news.title, titleLimit),
      "url": news.resolveUrl(appRegion),
      "color": colorOf(news.category),
      if (description != null) "description": _limit(description, descriptionLimit),
      if (news.thumbnail != null) "image": {"url": news.thumbnail},
      "footer": {"text": "${news.region.name} · $categoryName"},
      "timestamp": news.publishedAt.toUtc().toIso8601String(),
    });
  }

  static Map<String, dynamic> test({
    required String title,
    required String description,
  }) {
    return _message({
      "title": _limit(title, titleLimit),
      "description": _limit(description, descriptionLimit),
      "color": colorOf(BdoNewsCategory.notice),
      "timestamp": DateTime.now().toUtc().toIso8601String(),
    });
  }

  /// 카테고리 색의 RGB 정수 (Discord embed color)
  static int colorOf(BdoNewsCategory category) =>
      AppColors.bdoNewsCategoryColor(category).toARGB32() & 0xFFFFFF;

  static Map<String, dynamic> _message(Map<String, dynamic> embed) {
    return {
      "allowed_mentions": {"parse": <String>[]},
      "embeds": [embed],
    };
  }

  static String _limit(String value, int limit) {
    final characters = value.characters;
    if (characters.length <= limit) return value;
    return "${characters.take(limit - 1)}…";
  }
}
