import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:karanda/enums/overlay_features.dart';
import 'package:karanda/enums/report_mechanism.dart';
import 'package:karanda/service/report_hub_service.dart';
import 'package:karanda/ui/core/ui/karanda_app_bar.dart';
import 'package:karanda/ui/core/ui/loading_indicator.dart';
import 'package:karanda/ui/core/ui/page_base.dart';
import 'package:karanda/ui/core/ui/section.dart';
import 'package:karanda/ui/overlay/controllers/overlay_controller.dart';
import 'package:karanda/ui/overlay/widgets/opacity_slider.dart';
import 'package:karanda/ui/report_hub/widgets/report_hub_common.dart';
import 'package:provider/provider.dart';

/// Reporter Hub 오버레이 설정: 사용 여부, 불투명도, 표시할 대상.
/// 오버레이는 클릭 통과 창이라 표시 전용이다(제보는 메인 앱에서).
class ReportHubOverlaySettingsPage extends StatelessWidget {
  final OverlayController overlayController;

  const ReportHubOverlaySettingsPage(
      {super.key, required this.overlayController});

  @override
  Widget build(BuildContext context) {
    final service = context.read<ReportHubService>();
    return ChangeNotifierProvider.value(
      value: overlayController,
      child: Scaffold(
        appBar: KarandaAppBar(
          icon: FontAwesomeIcons.layerGroup,
          title: context.tr("overlay.overlay"),
        ),
        body: Consumer(
          builder: (context, OverlayController controller, child) {
            if (controller.overlaySettings == null) {
              return const LoadingIndicator();
            }
            return PageBase(
              children: [
                SwitchListTile(
                  title: Text(context.tr("overlay.use overlay")),
                  value: controller.overlaySettings!.activatedFeatures
                      .contains(OverlayFeatures.reportHub),
                  onChanged: (value) => controller.switchActivation(
                      OverlayFeatures.reportHub, value),
                ),
                OpacitySlider(
                  opacity: controller.overlaySettings
                          ?.opacity[OverlayFeatures.reportHub] ??
                      0,
                  onChanged: (value) =>
                      controller.setOpacity(OverlayFeatures.reportHub, value),
                ),
                StreamBuilder(
                  stream: service.policyStream,
                  builder: (context, policySnapshot) {
                    final policy = policySnapshot.data;
                    if (policy == null || !policy.enabled) {
                      return const SizedBox.shrink();
                    }
                    return StreamBuilder(
                      stream: service.settingsStream,
                      builder: (context, settingsSnapshot) {
                        final selected =
                            settingsSnapshot.data?.overlayTargets ??
                                const <String>{};
                        return Section(
                          title: context.tr("reportHub.overlayTargets"),
                          child: Column(
                            children: [
                              // 오버레이에는 필드·수렵 보스만 표시한다
                              for (final target in policy
                                  .targetsOf(ReportMechanism.sharedSchedule))
                                CheckboxListTile(
                                  title: Text(reportHubTargetName(
                                      context, target.target)),
                                  value: selected.contains(target.target),
                                  onChanged: (value) {
                                    final next = {...selected};
                                    value == true
                                        ? next.add(target.target)
                                        : next.remove(target.target);
                                    service.updateOverlayTargets(next);
                                  },
                                ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
