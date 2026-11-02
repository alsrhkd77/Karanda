import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/widgets.dart';
import 'package:karanda/model/trade_market_template.dart';
import 'package:karanda/utils/extension/build_context_extension.dart';

/// 템플릿 글자 표시. 템플릿 문자열을 번역하는 곳은 여기뿐이다.
extension TradeMarketTemplateTextDisplay on TemplateText {
  String resolve(BuildContext context, {List<String>? args}) {
    return switch (this) {
      TemplateTextKey(:final key) => context.tr(key, args: args),
      TemplateTextLiteral(:final text) => text,
    };
  }
}

/// 템플릿 아이템의 표시 이름.
/// 슬롯은 최저가로 골라진 후보가 있으면 그 이름을, 없으면 자리 이름을 보여준다.
String tradeMarketTemplateItemName(
  BuildContext context,
  TradeMarketTemplateItem item,
) {
  return switch (item) {
    TradeMarketCatalogItem() =>
      context.itemName(item.code.toString(), item.enhancementLevel),
    TradeMarketCustomItem() => item.name.resolve(context),
    TradeMarketBundleItem(:final name?) => name.resolve(context),
    TradeMarketBundleItem() =>
      tradeMarketTemplateItemName(context, item.components.first),
    TradeMarketSlotItem(:final slotResolution?) =>
      tradeMarketTemplateItemName(context, slotResolution),
    TradeMarketSlotItem() => item.label.resolve(context),
  };
}
