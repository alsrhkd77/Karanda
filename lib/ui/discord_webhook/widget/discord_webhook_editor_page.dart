import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:karanda/enums/discord_webhook_result_kind.dart';
import 'package:karanda/ui/core/theme/features_icon.dart';
import 'package:karanda/ui/core/ui/button_loading_indicator.dart';
import 'package:karanda/ui/core/ui/dialog_kit.dart';
import 'package:karanda/ui/core/ui/karanda_app_bar.dart';
import 'package:karanda/ui/core/ui/loading_indicator.dart';
import 'package:karanda/ui/core/ui/page_base.dart';
import 'package:karanda/ui/core/ui/section.dart';
import 'package:karanda/ui/core/ui/snack_bar_kit.dart';
import 'package:karanda/ui/discord_webhook/controller/discord_webhook_editor_controller.dart';
import 'package:karanda/ui/discord_webhook/widget/discord_webhook_common.dart';
import 'package:karanda/ui/discord_webhook/widget/discord_webhook_list_page.dart';
import 'package:karanda/ui/discord_webhook/widget/discord_webhook_preview_widget.dart';
import 'package:karanda/utils/extension/go_router_extension.dart';
import 'package:provider/provider.dart';

/// 디스코드 웹훅 추가(단계형) · 편집. 스타일 규칙은 discord_webhook_common.dart 참고.
class DiscordWebhookEditorPage extends StatelessWidget {
  /// 편집할 웹훅 id. null이면 추가
  final String? webhookId;

  /// 편집 화면을 주소 바꾸기 상태로 연다 (목록의 "새 주소 등록")
  final bool changeUrl;

  const DiscordWebhookEditorPage({super.key, this.webhookId, this.changeUrl = false});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: KarandaAppBar(
        icon: Icons.webhook,
        title: context.tr(webhookId == null ? "discordWebhook.addTitle" : "discordWebhook.editTitle"),
      ),
      body: ChangeNotifierProvider(
        create: (context) => DiscordWebhookEditorController(
          service: context.read(),
          webhookId: webhookId,
          changeUrl: changeUrl,
        ),
        child: Consumer<DiscordWebhookEditorController>(
          builder: (context, controller, child) {
            if (controller.loading) return const LoadingIndicator();
            if (controller.notFound) return const _NotFound();
            return PageBase(children: [
              DiscordWebhookTwoColumn(
                start: controller.isAdd
                    ? _AddSection(controller: controller)
                    : _EditSection(controller: controller),
                end: DiscordWebhookPreviewWidget(
                  categories: controller.previewCategories,
                  selected: controller.previewCategory,
                  onSelected: controller.setPreviewCategory,
                  webhookName: controller.displayName,
                  appRegion: controller.appRegion,
                ),
              ),
            ]);
          },
        ),
      ),
    );
  }
}

void _goToList(BuildContext context) => context.goWithGa(DiscordWebhookListPage.path);

class _NotFound extends StatelessWidget {
  const _NotFound();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(context.tr("discordWebhook.notFound")),
          const SizedBox(height: 12),
          TextButton(
            onPressed: () => _goToList(context),
            child: Text(context.tr("discordWebhook.backToList")),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- 추가

class _AddSection extends StatelessWidget {
  final DiscordWebhookEditorController controller;

  const _AddSection({required this.controller});

  Future<void> _save(BuildContext context) async {
    final saved = await controller.save();
    if (!context.mounted) return;
    if (saved) {
      SnackBarKit.of(context).success(context.tr("discordWebhook.saved"));
      _goToList(context);
    } else {
      SnackBarKit.of(context).failed(context.tr("discordWebhook.saveFailed"));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tested = controller.testSucceeded;
    return Section(
      icon: FeaturesIcon.news,
      title: context.tr("discordWebhook.newWebhook"),
      subtitle: context.tr("discordWebhook.newsScope", args: [controller.appRegion.name]),
      trailing: const DiscordWebhookGuideButton(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stepper(
            physics: const NeverScrollableScrollPhysics(),
            currentStep: controller.currentStep,
            onStepTapped: (index) {
              if (index == 1 && tested) controller.backToUrl();
            },
            controlsBuilder: (context, details) => const SizedBox.shrink(),
            steps: [
              Step(
                title: Text(context.tr("discordWebhook.step1Title")),
                subtitle: Text(context.tr("discordWebhook.step1Path")),
                content: const SizedBox.shrink(),
                state: controller.urlFormatValid ? StepState.complete : StepState.indexed,
                isActive: true,
              ),
              Step(
                title: Text(context.tr("discordWebhook.step2Title")),
                subtitle: tested
                    ? Text(
                        "${controller.inputMaskedUrl ?? ""}"
                        "\n${context.tr("discordWebhook.testSucceeded")}",
                      )
                    : null,
                content: _UrlInput(controller: controller, showTestButton: true),
                state: tested
                    ? StepState.complete
                    : controller.urlIssue != null ||
                            (controller.testResult != null && !tested)
                        ? StepState.error
                        : StepState.indexed,
                isActive: true,
              ),
              Step(
                title: Text(context.tr("discordWebhook.step3Title")),
                content: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 8),
                    _NameField(controller: controller, helper: true),
                    const SizedBox(height: 20),
                    NewsCategoryField(
                      selected: controller.categories,
                      onChanged: controller.setCategory,
                    ),
                  ],
                ),
                isActive: tested,
              ),
            ],
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    context.tr(tested ? "discordWebhook.saveHint" : "discordWebhook.testRequiredHint"),
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ),
                TextButton(
                  onPressed: () => _goToList(context),
                  child: Text(context.tr("cancel")),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: controller.canSave ? () => _save(context) : null,
                  child: Text(context.tr("discordWebhook.saveAndEnable")),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- 주소 입력 (추가 2단계 · 편집 주소 바꾸기)

class _UrlInput extends StatelessWidget {
  final DiscordWebhookEditorController controller;
  final bool showTestButton;
  final String? label;

  const _UrlInput({required this.controller, required this.showTestButton, this.label});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        TextField(
          controller: controller.urlController,
          onChanged: controller.onUrlChanged,
          enabled: !controller.testing,
          decoration: InputDecoration(
            labelText: label ?? context.tr("discordWebhook.urlLabel"),
            helperText: context.tr("discordWebhook.urlHelper"),
            helperMaxLines: 2,
            errorText: _errorText(context),
            errorMaxLines: 3,
            suffixIcon: controller.urlEntered
                ? IconButton(
                    tooltip: context.tr("discordWebhook.clear"),
                    onPressed: controller.clearUrl,
                    icon: const Icon(Icons.close),
                  )
                : IconButton(
                    tooltip: context.tr("discordWebhook.paste"),
                    onPressed: controller.pasteUrl,
                    icon: const Icon(Icons.content_paste),
                  ),
          ),
        ),
        if (showTestButton) ...[
          const SizedBox(height: 12),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: _TestButton(controller: controller, filled: true),
          ),
        ],
      ],
    );
  }

  String? _errorText(BuildContext context) {
    switch (controller.urlIssue) {
      case DiscordWebhookUrlIssue.invalid:
        return context.tr("discordWebhook.urlInvalid");
      case DiscordWebhookUrlIssue.invite:
        return context.tr("discordWebhook.urlInvite");
      case DiscordWebhookUrlIssue.duplicate:
        return context.tr("discordWebhook.urlDuplicate", args: [controller.duplicateName ?? ""]);
      case null:
        break;
    }
    final result = controller.testResult;
    if (result != null && result != DiscordWebhookResultKind.success) {
      return discordWebhookFailureText(context, result);
    }
    return null;
  }
}

/// 입력한 주소로 테스트 전송. 전송 중에는 ButtonLoadingIndicator를 보인다
class _TestButton extends StatelessWidget {
  final DiscordWebhookEditorController controller;
  final bool filled;

  const _TestButton({required this.controller, required this.filled});

  Future<void> _send(BuildContext context) async {
    if (controller.testing) return;
    final result = await controller.sendTest();
    if (!context.mounted || result != DiscordWebhookResultKind.success) return;
    SnackBarKit.of(context).success(context.tr("discordWebhook.testSent"));
  }

  @override
  Widget build(BuildContext context) {
    final failed = controller.testResult != null && !controller.testSucceeded;
    final onPressed = controller.canTest || controller.testing ? () => _send(context) : null;
    final icon = const Icon(Icons.send_outlined);
    final label = controller.testing
        ? const ButtonLoadingIndicator()
        : Text(context.tr(failed ? "discordWebhook.resend" : "discordWebhook.testSend"));
    return filled
        ? FilledButton.icon(onPressed: onPressed, icon: icon, label: label)
        : OutlinedButton.icon(onPressed: onPressed, icon: icon, label: label);
  }
}

class _NameField extends StatelessWidget {
  final DiscordWebhookEditorController controller;
  final bool helper;

  const _NameField({required this.controller, this.helper = false});

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller.nameController,
      maxLength: 40,
      decoration: InputDecoration(
        labelText: context.tr("discordWebhook.nameLabel"),
        helperText: helper ? context.tr("discordWebhook.nameHelper") : null,
        helperMaxLines: 2,
        counterText: "",
      ),
    );
  }
}

// ---------------------------------------------------------------- 편집

class _EditSection extends StatelessWidget {
  final DiscordWebhookEditorController controller;

  const _EditSection({required this.controller});

  Future<void> _save(BuildContext context) async {
    final saved = await controller.save();
    if (!context.mounted) return;
    if (saved) {
      SnackBarKit.of(context).success(context.tr("discordWebhook.saved"));
      _goToList(context);
    } else {
      SnackBarKit.of(context).failed(context.tr("discordWebhook.saveFailed"));
    }
  }

  Future<void> _testSaved(BuildContext context) async {
    final result = await controller.sendTestToSaved();
    if (!context.mounted || result == null) return;
    if (result == DiscordWebhookResultKind.success) {
      SnackBarKit.of(context).success(context.tr("discordWebhook.testSent"));
    } else {
      SnackBarKit.of(context).failed(discordWebhookFailureText(context, result));
    }
  }

  Future<void> _delete(BuildContext context) async {
    final webhook = controller.webhook!;
    final confirmed = await DialogKit.of(context).doubleCheck(
      icon: const Icon(Icons.delete_outline),
      title: Text(context.tr("discordWebhook.deleteTitle", args: [webhook.name])),
      content: Text(context.tr("discordWebhook.deleteContent")),
    );
    if (confirmed != true || !context.mounted) return;
    await controller.delete();
    if (context.mounted) _goToList(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final webhook = controller.webhook!;
    final changing = controller.changingUrl;
    return Section(
      icon: Icons.webhook,
      title: webhook.name,
      subtitle: webhook.maskedUrl,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _NameField(controller: controller),
                const SizedBox(height: 20),
                if (changing) ...[
                  _UrlInput(
                    controller: controller,
                    showTestButton: false,
                    label: context.tr("discordWebhook.newUrlLabel"),
                  ),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton(
                      onPressed: controller.testing || webhook.invalidated
                          ? null
                          : controller.cancelChangingUrl,
                      child: Text(context.tr("discordWebhook.cancelChangeUrl")),
                    ),
                  ),
                ] else
                  InputDecorator(
                    decoration: InputDecoration(
                      labelText: context.tr("discordWebhook.urlLabel"),
                      helper: webhook.lastResult == null
                          ? null
                          : DiscordWebhookResultLine(result: webhook.lastResult!),
                      suffixIcon: Padding(
                        padding: const EdgeInsetsDirectional.only(end: 4),
                        child: TextButton(
                          onPressed: controller.startChangingUrl,
                          child: Text(context.tr("discordWebhook.changeUrl")),
                        ),
                      ),
                    ),
                    child: Text(webhook.maskedUrl, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                const SizedBox(height: 20),
                NewsCategoryField(
                  selected: controller.categories,
                  onChanged: controller.setCategory,
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: theme.colorScheme.error),
                  onPressed: controller.saving ? null : () => _delete(context),
                  icon: const Icon(Icons.delete_outline),
                  label: Text(context.tr("discordWebhook.delete")),
                ),
                const Spacer(),
                if (changing)
                  _TestButton(controller: controller, filled: false)
                else
                  OutlinedButton.icon(
                    onPressed: controller.testing ? null : () => _testSaved(context),
                    icon: const Icon(Icons.send_outlined),
                    label: controller.testing
                        ? const ButtonLoadingIndicator()
                        : Text(context.tr("discordWebhook.testSend")),
                  ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: controller.canSave ? () => _save(context) : null,
                  child: Text(context.tr("discordWebhook.save")),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
