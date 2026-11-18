import 'package:flutter/material.dart';

class Section extends StatelessWidget {
  final IconData? icon;
  final String title;
  final Widget child;

  /// 제목 아래 보조 문구 (선택)
  final String? subtitle;

  /// 제목 줄 오른쪽 위젯 (선택, 예: 개수 + 추가 버튼)
  final Widget? trailing;

  /// false면 [child]를 카드로 감싸지 않는다. 항목마다 카드를 두는 목록은 [Section.card]로 카드를 만든다
  final bool wrapInCard;

  /// Section 안 카드의 여백 (항목별 카드도 같은 값을 쓴다)
  static const EdgeInsets cardMargin = EdgeInsets.symmetric(horizontal: 4.0);

  const Section({
    super.key,
    this.icon,
    required this.title,
    required this.child,
    this.subtitle,
    this.trailing,
    this.wrapInCard = true,
  });

  /// Section과 같은 모양의 카드
  static Widget card({Key? key, required Widget child}) {
    return Card(
      key: key,
      margin: cardMargin,
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(4.0),
      child: Column(
        children: [
          ListTile(
            leading: icon == null ? null : Icon(icon),
            title: Text(title),
            subtitle: subtitle == null ? null : Text(subtitle!),
            trailing: trailing,
          ),
          wrapInCard ? Section.card(child: child) : child,
        ],
      ),
    );
  }
}
