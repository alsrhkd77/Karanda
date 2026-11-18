import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:karanda/enums/bdo_news_category.dart';
import 'package:karanda/enums/discord_webhook_result_kind.dart';
import 'package:karanda/model/discord_webhook.dart';
import 'package:karanda/ui/core/theme/features_icon.dart';
import 'package:karanda/ui/core/ui/button_loading_indicator.dart';
import 'package:karanda/ui/core/ui/karanda_app_bar.dart';
import 'package:karanda/ui/core/ui/loading_indicator.dart';
import 'package:karanda/ui/core/ui/page_base.dart';
import 'package:karanda/ui/core/ui/section.dart';
import 'package:karanda/ui/core/ui/snack_bar_kit.dart';
import 'package:karanda/ui/discord_webhook/controller/discord_webhook_list_controller.dart';
import 'package:karanda/ui/discord_webhook/widget/discord_webhook_common.dart';
import 'package:karanda/utils/extension/go_router_extension.dart';
import 'package:provider/provider.dart';

/// 디스코드 웹훅 목록 (Windows 전용). 스타일 규칙은 discord_webhook_common.dart 참고.
class DiscordWebhookListPage extends StatelessWidget {
  static const String path = "/settings/discord-webhook";

  const DiscordWebhookListPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: KarandaAppBar(
        icon: Icons.webhook,
        title: context.tr("discordWebhook.title"),
      ),
      body: ChangeNotifierProvider(
        create: (context) => DiscordWebhookListController(service: context.read()),
        child: Consumer<DiscordWebhookListController>(
          builder: (context, controller, child) {
            if (controller.loading) return const LoadingIndicator();
            return PageBase(children: [
              DiscordWebhookTwoColumn(
                start: _WebhookListSection(controller: controller),
                end: _RouteSection(controller: controller),
              ),
            ]);
          },
        ),
      ),
    );
  }
}

class _WebhookListSection extends StatelessWidget {
  final DiscordWebhookListController controller;

  const _WebhookListSection({required this.controller});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final webhooks = controller.webhooks;
    final full = !controller.canAdd;
    return Section(
      icon: Icons.webhook,
      title: context.tr("discordWebhook.myWebhooks"),
      subtitle: context.tr(full ? "discordWebhook.limitReached" : "discordWebhook.listDescription",
          args: [DiscordWebhook.maxCount.toString()]),
      trailing: webhooks.isEmpty
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  "${webhooks.length} / ${DiscordWebhook.maxCount}",
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: full ? theme.colorScheme.error : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 12),
                _AddButton(enabled: !full),
              ],
            ),
      // 웹훅마다 카드 하나 (Section.card로 Section과 같은 모양)
      wrapInCard: false,
      child: webhooks.isEmpty
          ? Section.card(child: const _EmptyState())
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (index, webhook) in webhooks.indexed) ...[
                  if (index > 0) const SizedBox(height: 8),
                  Section.card(
                    key: ValueKey(webhook.id),
                    child: _WebhookItem(webhook: webhook, controller: controller),
                  ),
                ],
              ],
            ),
    );
  }
}

class _AddButton extends StatelessWidget {
  final bool enabled;

  const _AddButton({this.enabled = true});

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: enabled
          ? () => context.goWithGa("${DiscordWebhookListPage.path}/add")
          : null,
      icon: const Icon(Icons.add),
      label: Text(context.tr("discordWebhook.add")),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 40, 24, 32),
      child: Column(
        children: [
          CircleAvatar(
            radius: 36,
            backgroundColor: theme.colorScheme.secondaryContainer,
            foregroundColor: theme.colorScheme.onSecondaryContainer,
            child: const Icon(Icons.webhook, size: 36),
          ),
          const SizedBox(height: 16),
          Text(
            context.tr("discordWebhook.emptyTitle"),
            style: theme.textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            context.tr("discordWebhook.emptyDescription"),
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          const Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [DiscordWebhookGuideButton(), _AddButton()],
          ),
        ],
      ),
    );
  }
}

class _WebhookItem extends StatelessWidget {
  final DiscordWebhook webhook;
  final DiscordWebhookListController controller;

  /// ListTile 앞 아이콘 영역 너비 (내용 여백 16 + 아이콘 24 + 간격 16) — 아래 줄을 제목에 맞춘다
  static const double _contentStart = 56;

  const _WebhookItem({required this.webhook, required this.controller});

  Future<void> _sendTest(BuildContext context) async {
    final result = await controller.sendTest(webhook.id);
    if (!context.mounted) return;
    if (result == DiscordWebhookResultKind.success) {
      SnackBarKit.of(context).success(context.tr("discordWebhook.testSentTo", args: [webhook.name]));
    } else {
      SnackBarKit.of(context).failed(discordWebhookFailureText(context, result));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final active = webhook.active;
    final testing = controller.isTesting(webhook.id);
    final editPath = "${DiscordWebhookListPage.path}/${webhook.id}";
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (webhook.invalidated)
          ColoredBox(
            color: theme.colorScheme.errorContainer,
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 8, 4),
              child: Row(
                children: [
                  Icon(Icons.error_outline, color: theme.colorScheme.onErrorContainer),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      context.tr("discordWebhook.stoppedBanner"),
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(color: theme.colorScheme.onErrorContainer),
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: theme.colorScheme.onErrorContainer,
                    ),
                    onPressed: () => context.goWithGa("$editPath?changeUrl=true"),
                    child: Text(context.tr("discordWebhook.registerNewUrl")),
                  ),
                ],
              ),
            ),
          ),
        ListTile(
          leading: const Icon(Icons.webhook),
          title: Text(webhook.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(webhook.maskedUrl, maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: Switch(
            value: active,
            onChanged: webhook.invalidated
                ? null
                : (value) => controller.setEnabled(webhook.id, value),
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.only(start: _contentStart, end: 16),
          child: NewsCategoryLabels(categories: webhook.newsCategories, enabled: active),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(_contentStart, 4, 8, 4),
          child: Row(
            children: [
              Expanded(child: _StatusLine(webhook: webhook)),
              TextButton.icon(
                onPressed: active && !testing ? () => _sendTest(context) : null,
                icon: const Icon(Icons.send_outlined),
                label: testing
                    ? const ButtonLoadingIndicator()
                    : Text(context.tr("discordWebhook.test")),
              ),
              TextButton.icon(
                onPressed: () => context.goWithGa(editPath),
                icon: const Icon(Icons.edit_outlined),
                label: Text(context.tr("discordWebhook.edit")),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StatusLine extends StatelessWidget {
  final DiscordWebhook webhook;

  const _StatusLine({required this.webhook});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (!webhook.invalidated && !webhook.enabled) {
      return Text(
        context.tr("discordWebhook.off"),
        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
      );
    }
    final result = webhook.lastResult;
    if (result == null) return const SizedBox.shrink();
    return DiscordWebhookResultLine(result: result);
  }
}

class _RouteSection extends StatelessWidget {
  final DiscordWebhookListController controller;

  const _RouteSection({required this.controller});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final routes = controller.routes;
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return Section(
      icon: FeaturesIcon.news,
      title: context.tr("discordWebhook.routesTitle"),
      subtitle: context.tr("discordWebhook.newsScope", args: [controller.appRegion.name]),
      child: Column(
        children: [
          for (final category in BdoNewsCategory.values)
            ListTile(
              leading: NewsCategoryDot(category: category),
              minLeadingWidth: 8,
              title: Text(context.tr("news.${category.name}")),
              subtitle: routes[category]!.isEmpty
                  ? Row(
                      children: [
                        Icon(Icons.block, size: 16, color: theme.colorScheme.onSurfaceVariant),
                        const SizedBox(width: 4),
                        Text(context.tr("discordWebhook.notSent")),
                      ],
                    )
                  : Text(routes[category]!.join(", "), maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: Text(context.tr("discordWebhook.routesNote"), style: muted),
          ),
        ],
      ),
    );
  }
}
