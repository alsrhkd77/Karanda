import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

/// Reporter Hub 대상 아이콘·색 (디자인 결정 2026-11-01).
///
/// - 버프: 해=해 아이콘 빨강, 달=달 아이콘 파랑, 땅=산 아이콘 초록, 골든벨=벨 아이콘 노랑
/// - 대왕 고래: 직접 그린 벡터 아이콘(`assets/image/report_hub/whale.svg`, 단색이라 색을 입힐 수 있음)
/// - 베그·진흙·마레타: 아이콘 없이 이름만 쓴다(공식 이미지는 알아보기 어려움)
///
/// 버프 색은 앱 테마에 없는 유일한 고정 색이라 여기서만 정의한다. 라이트에서는 밝은 바탕 대비를 위해
/// 한 단계 진하게 쓴다(골든벨은 노랑 대신 앰버). 그 외 색은 모두 테마(ColorScheme)를 따른다.
abstract final class ReportHubTargetVisual {
  static const String whaleAsset = "assets/image/report_hub/whale.svg";

  /// 대상의 고유 색. 없으면 null(테마 색 사용).
  static Color? colorOf(String target, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    return switch (target) {
      "SUN" => dark ? const Color(0xFFEF5350) : const Color(0xFFD32F2F),
      "MOON" => dark ? const Color(0xFF42A5F5) : const Color(0xFF1565C0),
      "EARTH" => dark ? const Color(0xFF66BB6A) : const Color(0xFF2E7D32),
      "GOLDEN_BELL" => dark ? const Color(0xFFFDD835) : const Color(0xFFB45309),
      _ => null,
    };
  }

  /// 버프 색을 깐 배경(아이콘 상자·채널 칸)
  static Color tintOf(Color color, Brightness brightness) =>
      color.withValues(alpha: brightness == Brightness.dark ? 0.16 : 0.12);

  static bool hasIcon(String target) =>
      const {"SUN", "MOON", "EARTH", "GOLDEN_BELL", "WHALE"}.contains(target);
}

/// 대상 아이콘. 아이콘이 없는 대상(베그·진흙·마레타)은 빈 위젯이다.
class ReportHubTargetIcon extends StatelessWidget {
  final String target;
  final double size;

  /// 지정하지 않으면 대상 고유 색, 고유 색이 없으면 현재 아이콘 테마 색
  final Color? color;

  const ReportHubTargetIcon({
    super.key,
    required this.target,
    this.size = 16,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final resolved = color ??
        ReportHubTargetVisual.colorOf(target, Theme.of(context).brightness) ??
        IconTheme.of(context).color ??
        Theme.of(context).colorScheme.onSurfaceVariant;
    final IconData? icon = switch (target) {
      "SUN" => FontAwesomeIcons.solidSun,
      "MOON" => FontAwesomeIcons.solidMoon,
      "EARTH" => FontAwesomeIcons.mountain,
      "GOLDEN_BELL" => FontAwesomeIcons.solidBell,
      _ => null,
    };
    if (icon != null) return FaIcon(icon, size: size, color: resolved);
    if (target == "WHALE") {
      return SvgPicture.asset(
        ReportHubTargetVisual.whaleAsset,
        width: size,
        height: size,
        colorFilter: ColorFilter.mode(resolved, BlendMode.srcIn),
      );
    }
    return const SizedBox.shrink();
  }
}

/// 버프 아이콘을 옅은 버프 색 상자에 담은 것 (버프 카드·제보 시트 머리)
class ReportHubTargetIconBox extends StatelessWidget {
  final String target;
  final double size;

  const ReportHubTargetIconBox(
      {super.key, required this.target, this.size = 32});

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final color = ReportHubTargetVisual.colorOf(target, brightness);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color == null
            ? Theme.of(context).colorScheme.surfaceContainerHigh
            : ReportHubTargetVisual.tintOf(color, brightness),
        borderRadius: BorderRadius.circular(size / 4),
      ),
      child: ReportHubTargetIcon(target: target, size: size * 0.56),
    );
  }
}
