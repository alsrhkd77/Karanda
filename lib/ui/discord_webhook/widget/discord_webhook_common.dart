import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:karanda/enums/bdo_news_category.dart';
import 'package:karanda/enums/discord_webhook_result_kind.dart';
import 'package:karanda/model/discord_webhook_result.dart';
import 'package:karanda/ui/core/theme/app_colors.dart';
import 'package:karanda/utils/external_links.dart';
import 'package:karanda/utils/launch_url.dart';

// 스타일 규칙 (docs/features/discord-webhook.md "스타일 규칙"):
// - 테마와 같은 값(색·모서리·여백·글자 크기)은 지정하지 않고 위젯 기본값을 쓴다. 테마를 고치면 이 화면도 같이 바뀐다.
// - 위젯 기본값이 아닌 테마 색은 ColorScheme 역할로 참조한다.
// - 글꼴은 사용자 설정(textTheme)을 따른다. fontFamily·GoogleFonts를 쓰지 않고 TextTheme 역할에서 copyWith만 한다.
// - 테마에 없는 색은 AppColors(카테고리 색, 성공 색)만 쓴다.

/// 설정(왼쪽) · 미리보기·경로(오른쪽) 2단. 폭이 좁으면 1단으로 쌓는다.
class DiscordWebhookTwoColumn extends StatelessWidget {
  static const double _breakpoint = 840;

  final Widget start;
  final Widget end;

  const DiscordWebhookTwoColumn({super.key, required this.start, required this.end});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      if (constraints.maxWidth < _breakpoint) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [start, end],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 7, child: start),
          Expanded(flex: 5, child: end),
        ],
      );
    });
  }
}

/// 뉴스 카테고리 색 점 (AppColors.bdoNewsCategoryColor)
class NewsCategoryDot extends StatelessWidget {
  final BdoNewsCategory category;
  final bool enabled;

  const NewsCategoryDot({super.key, required this.category, this.enabled = true});

  @override
  Widget build(BuildContext context) {
    final color = AppColors.bdoNewsCategoryColor(category);
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: enabled ? color : color.withValues(alpha: 0.38),
      ),
    );
  }
}

/// 받는 카테고리 표시 (읽기 전용)
class NewsCategoryLabels extends StatelessWidget {
  final Set<BdoNewsCategory> categories;
  final bool enabled;

  const NewsCategoryLabels({super.key, required this.categories, this.enabled = true});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = enabled
        ? theme.textTheme.bodyMedium
        : theme.textTheme.bodyMedium?.copyWith(color: theme.disabledColor);
    return Wrap(
      spacing: 16,
      runSpacing: 4,
      children: [
        for (final category in BdoNewsCategory.values)
          if (categories.contains(category))
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                NewsCategoryDot(category: category, enabled: enabled),
                const SizedBox(width: 6),
                Text(context.tr("news.${category.name}"), style: style),
              ],
            ),
      ],
    );
  }
}

/// 받을 카테고리 선택 (FilterChip, 테마 기본값)
class NewsCategoryFilterChips extends StatelessWidget {
  final Set<BdoNewsCategory> selected;
  final void Function(BdoNewsCategory category, bool selected)? onChanged;

  const NewsCategoryFilterChips({super.key, required this.selected, this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final category in BdoNewsCategory.values)
          FilterChip(
            avatar: NewsCategoryDot(category: category, enabled: onChanged != null),
            label: Text(context.tr("news.${category.name}")),
            selected: selected.contains(category),
            onSelected: onChanged == null ? null : (value) => onChanged!(category, value),
          ),
      ],
    );
  }
}

/// "받을 카테고리" 제목 + 칩 + 0개일 때 오류 문구
class NewsCategoryField extends StatelessWidget {
  final Set<BdoNewsCategory> selected;
  final void Function(BdoNewsCategory category, bool selected)? onChanged;

  const NewsCategoryField({super.key, required this.selected, this.onChanged});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final empty = selected.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr("discordWebhook.categoriesLabel"),
          style: theme.textTheme.labelMedium?.copyWith(
            color: empty ? theme.colorScheme.error : theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        NewsCategoryFilterChips(selected: selected, onChanged: onChanged),
        if (empty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              context.tr("discordWebhook.categoriesRequired"),
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
            ),
          ),
      ],
    );
  }
}

/// 마지막 테스트/전송 결과 한 줄
class DiscordWebhookResultLine extends StatelessWidget {
  final DiscordWebhookResult result;

  const DiscordWebhookResultLine({super.key, required this.result});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final time = DateFormat.MMMd(context.locale.toString()).add_jm().format(result.at);
    if (result.success) {
      return Row(
        children: [
          const Icon(Icons.check_circle_outline, size: 14, color: AppColors.success),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              context.tr(
                result.test ? "discordWebhook.lastTestSuccess" : "discordWebhook.lastSendSuccess",
                args: [time],
              ),
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      );
    }
    return Text(
      context.tr("discordWebhook.lastFailed", args: [time, discordWebhookFailureText(context, result.kind)]),
      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }
}

/// 실패 종류별 문구
String discordWebhookFailureText(BuildContext context, DiscordWebhookResultKind kind) {
  return context.tr(switch (kind) {
    DiscordWebhookResultKind.notFound => "discordWebhook.failure.notFound",
    DiscordWebhookResultKind.rateLimited => "discordWebhook.failure.rateLimited",
    DiscordWebhookResultKind.network => "discordWebhook.failure.network",
    DiscordWebhookResultKind.server => "discordWebhook.failure.server",
    _ => "discordWebhook.failure.badRequest",
  });
}

/// "웹훅 만드는 방법" (Discord 고객센터)
class DiscordWebhookGuideButton extends StatelessWidget {
  const DiscordWebhookGuideButton({super.key});

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: () => launchURL(ExternalLinks.discordWebhookGuide),
      icon: const Icon(Icons.open_in_new),
      label: Text(context.tr("discordWebhook.guide")),
    );
  }
}
