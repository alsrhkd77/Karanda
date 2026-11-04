import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:karanda/model/report_hub/report_hub_settings.dart';
import 'package:karanda/service/report_hub_service.dart';
import 'package:karanda/ui/core/ui/karanda_app_bar.dart';
import 'package:karanda/ui/core/ui/loading_indicator.dart';
import 'package:karanda/ui/core/ui/page_base.dart';
import 'package:karanda/ui/core/ui/section.dart';
import 'package:karanda/ui/core/ui/snack_bar_kit.dart';
import 'package:karanda/ui/report_hub/widgets/report_hub_common.dart';
import 'package:karanda/utils/result.dart';
import 'package:provider/provider.dart';

/// Reporter Hub 알림 설정. 옵트인(기본 off)이며 받을 대상을 고른다.
/// Windows는 로컬 설정, Web·Android는 서버 FCM 설정(로그인 필요)에 저장한다.
class ReportHubNotificationSettingsPage extends StatefulWidget {
  const ReportHubNotificationSettingsPage({super.key});

  @override
  State<ReportHubNotificationSettingsPage> createState() =>
      _ReportHubNotificationSettingsPageState();
}

class _ReportHubNotificationSettingsPageState
    extends State<ReportHubNotificationSettingsPage> {
  bool? _notify;
  final Set<String> _targets = {};
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final settings = context.read<ReportHubService>().settings;
    if (settings != null) _load(settings);
  }

  void _load(ReportHubSettings settings) {
    _notify = settings.notify;
    _targets
      ..clear()
      ..addAll(settings.alertTargets);
  }

  Future<void> _save(ReportHubService service) async {
    setState(() => _saving = true);
    final result = await service.saveNotificationSettings(
        notify: _notify ?? false, targets: {..._targets});
    if (!mounted) return;
    setState(() => _saving = false);
    switch (result) {
      case Ok():
        SnackBarKit.of(context).success(context.tr("reportHub.saved"));
      case Error(:final error):
        showReportHubFailure(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = context.read<ReportHubService>();
    final windows = !kIsWeb && Platform.isWindows;
    return Scaffold(
      appBar:
          KarandaAppBar(title: context.tr("reportHub.notificationSettings")),
      // Web·Android의 서비스는 현황 스트림을 구독하는 동안만 지역에 연결되므로(정책 로드 포함) 함께 구독한다
      body: StreamBuilder(
        stream: service.stateStream,
        builder: (context, _) => StreamBuilder(
          stream: service.policyStream,
          builder: (context, snapshot) {
            final policy = snapshot.data;
            if (policy == null) return const LoadingIndicator();
            if (_notify == null && service.settings != null) {
              _load(service.settings!);
            }
            if (!policy.enabled) {
              return Center(child: Text(context.tr("reportHub.notAvailable")));
            }
            final codes = [
              ...policy.targets.map((item) => item.target),
              ReportHubSettings.maintenanceCode
            ];
            return PageBase(
              children: [
                Card(
                  child: SwitchListTile(
                    title: Text(context.tr("reportHub.notify")),
                    subtitle: Text(context.tr(
                      "reportHub.notifyDescription",
                      namedArgs: {"n": policy.verifiedThreshold.toString()},
                    )),
                    value: _notify ?? false,
                    onChanged: (value) => setState(() => _notify = value),
                  ),
                ),
                if (!windows && !service.authenticated)
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(context.tr("reportHub.notifyLoginRequired")),
                  ),
                Section(
                  title: context.tr("reportHub.alertTarget"),
                  child: Column(
                    children: [
                      for (final code in codes)
                        CheckboxListTile(
                          title: Text(code == ReportHubSettings.maintenanceCode
                              ? context.tr("reportHub.serverOpenAlert")
                              : reportHubTargetName(context, code)),
                          value: _targets.contains(code),
                          onChanged: (_notify ?? false)
                              ? (value) => setState(() => value == true
                                  ? _targets.add(code)
                                  : _targets.remove(code))
                              : null,
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: FilledButton(
                    onPressed: _saving ? null : () => _save(service),
                    child: Text(context.tr("confirm")),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
