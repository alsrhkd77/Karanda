import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:karanda/enums/bdo_news_category.dart';
import 'package:karanda/enums/bdo_region.dart';
import 'package:karanda/ui/core/theme/app_colors.dart';
import 'package:karanda/ui/core/ui/section.dart';

/// 디스코드에 도착할 메시지 미리보기. 실제 전송 임베드(DiscordWebhookEmbed.news)와 같은 항목 순서를 따른다.
/// 스타일 규칙은 discord_webhook_common.dart 참고 — 테마 색은 ColorScheme 역할로만 참조한다.
class DiscordWebhookPreviewWidget extends StatelessWidget {
  final List<BdoNewsCategory> categories;
  final BdoNewsCategory selected;
  final ValueChanged<BdoNewsCategory> onSelected;
  final String webhookName;
  final BDORegion appRegion;

  const DiscordWebhookPreviewWidget({
    super.key,
    required this.categories,
    required this.selected,
    required this.onSelected,
    required this.webhookName,
    required this.appRegion,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Section(
      icon: FontAwesomeIcons.discord,
      title: context.tr("discordWebhook.previewTitle"),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<BdoNewsCategory>(
              segments: [
                for (final category in categories)
                  ButtonSegment(
                    value: category,
                    label: Text(
                      context.tr("news.${category.name}"),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              selected: {selected},
              onSelectionChanged: (value) => onSelected(value.first),
            ),
            const SizedBox(height: 20),
            _Message(category: selected, webhookName: webhookName, appRegion: appRegion),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, size: 18, color: theme.colorScheme.onSurfaceVariant),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.tr("discordWebhook.previewNote"),
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  final BdoNewsCategory category;
  final String webhookName;
  final BDORegion appRegion;

  const _Message({
    required this.category,
    required this.webhookName,
    required this.appRegion,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    final now = DateTime.now();
    final locale = context.locale.toString();
    final region = category == BdoNewsCategory.lab ? BDORegion.LAB : appRegion;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          backgroundColor: scheme.primaryContainer,
          foregroundColor: scheme.onPrimaryContainer,
          child: const Icon(Icons.webhook),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(webhookName, style: theme.textTheme.titleSmall),
                  Text(DateFormat.jm(locale).format(now), style: muted),
                ],
              ),
              const SizedBox(height: 6),
              // Discord 임베드 모양: 왼쪽 카테고리 색 띠
              DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.surfaceContainer,
                  border: Border(
                    left: BorderSide(color: AppColors.bdoNewsCategoryColor(category), width: 4),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        context.tr("discordWebhook.previewSample.${category.name}"),
                        style: theme.textTheme.titleSmall?.copyWith(color: scheme.primary),
                      ),
                      if (category == BdoNewsCategory.event) ...[
                        const SizedBox(height: 6),
                        Text(
                          context.tr("news.until", args: [
                            DateFormat('yyyy.MM.dd').format(now.add(const Duration(days: 14))),
                          ]),
                          style: theme.textTheme.bodyMedium,
                        ),
                      ],
                      const SizedBox(height: 8),
                      AspectRatio(
                        aspectRatio: 16 / 9,
                        child: ColoredBox(
                          color: scheme.surfaceContainerHighest,
                          child: Icon(Icons.image_outlined, size: 40, color: scheme.onSurfaceVariant),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        "${region.name} · ${context.tr("news.${category.name}")}"
                        "  •  ${DateFormat.yMd(locale).add_jm().format(now)}",
                        style: muted,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
