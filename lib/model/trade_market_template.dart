import 'package:karanda/model/trade_market_price_data.dart';
import 'package:uuid/uuid.dart';

/// 템플릿 계산 방식.
///
/// 하나의 템플릿으로 모든 계산을 커버할 수 없어 타입으로 나눈다.
/// 타입마다 아이템의 `quantity`/`yieldAmount` 중 어느 쪽을 쓰는지가 다르다.
enum TradeMarketTemplateType {
  /// 단가 비교형. `가격 ÷ yieldAmount` 오름차순. (기존 고정 프리셋)
  unitPrice,

  /// 준비물 총액형. `가격 × quantity` 합계.
  shoppingList,

  /// 재료→결과물 차익형. 역할별 합계와 차익.
  profit,

  /// 제작법 비교형. 제작법(variant)별 총 원가를 비교한다.
  recipeCompare;

  static TradeMarketTemplateType fromName(String? name) {
    return TradeMarketTemplateType.values.firstWhere(
      (type) => type.name == name,
      orElse: () => TradeMarketTemplateType.profit,
    );
  }
}

/// 결과물 산출량에 영향을 주는 생활 종류. 숙련도 테이블 선택에 쓰인다.
enum TradeMarketLifeskill {
  none,
  cooking,
  alchemy,
  processing;

  static TradeMarketLifeskill fromName(String? name) {
    return TradeMarketLifeskill.values.firstWhere(
      (value) => value.name == name,
      orElse: () => TradeMarketLifeskill.none,
    );
  }
}

enum TradeMarketTemplateItemRole {
  material,
  result;

  static TradeMarketTemplateItemRole fromName(String? name) {
    return TradeMarketTemplateItemRole.values.firstWhere(
      (role) => role.name == name,
      orElse: () => TradeMarketTemplateItemRole.material,
    );
  }
}

/// 거래소 판매 수수료 옵션. 차익형(`profit`)에서 결과물 합계에만 적용한다.
///
/// 게임 사양(2026-08-17 확인):
/// - 수수료는 **35% 고정**이라 기본 수령액은 판매액의 **65%**다.
/// - 추가 수령액은 **판매액이 아니라 기본 수령액에 곱해지고**, 항목끼리는 **합연산**이다.
///   밸류 패키지 +30%, 거상의 반지 +5%, 그믐달 거래 우대권 +5%,
///   가문 명성 1000 이상 +0.5% / 4000 이상 +1% / 7000 이상 +1.5%.
/// - 즉 `최종 수령액 = 판매액 × 0.65 × (1 + 추가 수령액 합)`.
///   (예: 밸류 패키지 + 가문 명성 7000 → `× 0.65 × 1.315`)
///
/// 계수는 패치 이력이 있으므로 이 클래스 한곳에만 둔다.
class TradeMarketTaxOption {
  /// 수수료 35%를 뗀 기본 수령 비율.
  static const double baseReceiptRate = 0.65;

  static const double valuePackageBonus = 0.30;
  static const double merchantRingBonus = 0.05;
  static const double crescentPassBonus = 0.05;

  /// 가문 명성 구간별 추가 수령 비율. 구간 경계값을 포함한다.
  static double familyFameBonusOf(int fame) {
    if (fame >= 7000) {
      return 0.015;
    }
    if (fame >= 4000) {
      return 0.01;
    }
    if (fame >= 1000) {
      return 0.005;
    }
    return 0.0;
  }

  /// 수수료 반영 여부. 타입 도입 이전 템플릿은 미적용으로 읽어 기존 수치를 유지한다.
  final bool enabled;

  /// 밸류 패키지
  final bool valuePackage;

  /// 거상의 반지
  final bool merchantRing;

  /// 그믐달 거래 우대권
  final bool crescentPass;

  /// 가문 명성
  final int familyFame;

  const TradeMarketTaxOption({
    this.enabled = false,
    this.valuePackage = false,
    this.merchantRing = false,
    this.crescentPass = false,
    this.familyFame = 0,
  });

  /// 추가 수령 비율의 합. 각 항목은 합연산이다.
  double get bonusRate {
    double bonus = familyFameBonusOf(familyFame);
    if (valuePackage) {
      bonus += valuePackageBonus;
    }
    if (merchantRing) {
      bonus += merchantRingBonus;
    }
    if (crescentPass) {
      bonus += crescentPassBonus;
    }
    return bonus;
  }

  /// 판매액에 곱할 최종 수령 비율. 미적용이면 1.0이라 기존 수치가 그대로 유지된다.
  double get receiptRate =>
      enabled ? baseReceiptRate * (1 + bonusRate) : 1.0;

  /// 판매액에서 실제로 손에 들어오는 금액.
  int receiptOf(int saleAmount) => (saleAmount * receiptRate).round();

  /// 수수료로 빠지는 금액.
  int feeOf(int saleAmount) => saleAmount - receiptOf(saleAmount);

  factory TradeMarketTaxOption.fromJson(Map json) {
    return TradeMarketTaxOption(
      enabled: json["enabled"] ?? false,
      valuePackage: json["value package"] ?? false,
      merchantRing: json["merchant ring"] ?? false,
      crescentPass: json["crescent pass"] ?? false,
      familyFame: json["family fame"] ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      "enabled": enabled,
      "value package": valuePackage,
      "merchant ring": merchantRing,
      "crescent pass": crescentPass,
      "family fame": familyFame,
    };
  }
}

/// 템플릿 화면에 보이는 글자. 번역 키인지 사용자가 쓴 글자인지를 **타입으로** 구분한다.
///
/// 문자열 하나에 둘을 섞으면 화면이 `tr()`로 찔러봐야 구분할 수 있다(없는 키 경고,
/// 사용자 글자가 우연히 키와 같으면 번역문으로 바뀌는 문제). 표시는 UI의 `resolve` 확장 한 곳에서만 한다.
///
/// JSON: 번역 키는 `{"key": "..."}`, 사용자 글자는 문자열 그대로.
sealed class TemplateText {
  const TemplateText();

  factory TemplateText.fromJson(Object? json) {
    if (json is Map) {
      return TemplateTextKey(json["key"] as String);
    }
    return TemplateTextLiteral(json as String? ?? "");
  }

  Object toJson();
}

/// 빌트인이 담는 번역 키. 복제본도 키를 그대로 가지므로 앱 언어를 따라간다.
final class TemplateTextKey extends TemplateText {
  final String key;

  const TemplateTextKey(this.key);

  @override
  Object toJson() => {"key": key};

  @override
  bool operator ==(Object other) =>
      other is TemplateTextKey && other.key == key;

  @override
  int get hashCode => Object.hash(TemplateTextKey, key);
}

/// 사용자가 직접 쓴 글자. 번역하지 않는다.
final class TemplateTextLiteral extends TemplateText {
  final String text;

  const TemplateTextLiteral(this.text);

  @override
  Object toJson() => text;

  @override
  bool operator ==(Object other) =>
      other is TemplateTextLiteral && other.text == text;

  @override
  int get hashCode => Object.hash(TemplateTextLiteral, text);
}

/// 슬롯 후보 한 묶음. 카탈로그에서 실제 아이템 목록으로 펼쳐진다.
class TradeMarketSlotCandidate {
  /// 검색 범위. prefix 매칭은 **반드시 이 값으로 좁힌다**(동명 재료 혼입 방지).
  final int mainCategory;

  /// 규칙형 판정. 신규 직업이 추가돼도 카탈로그만 갱신되면 자동으로 포함된다.
  final List<String> prefixes;

  /// 명시형 판정. 이름 규칙이 없는 방어구용.
  final List<int> codes;

  final int enhancementLevel;

  /// 0보다 크면 카프라스 돌파 장비다. 장비별 누적 개수를 카프라스의 돌 가격과 곱해 더한다.
  /// 카프라스 돌파 장비는 거래소에 등록하면 개방치가 초기화되므로 직접 살 수 없다.
  final int caphrasLevel;

  const TradeMarketSlotCandidate({
    this.mainCategory = 0,
    this.prefixes = const [],
    this.codes = const [],
    this.enhancementLevel = 0,
    this.caphrasLevel = 0,
  });

  factory TradeMarketSlotCandidate.fromJson(Map json) {
    return TradeMarketSlotCandidate(
      mainCategory: json["main category"] ?? 0,
      prefixes: (json["prefixes"] as List?)?.cast<String>() ?? const [],
      codes: (json["codes"] as List?)?.cast<int>() ?? const [],
      enhancementLevel: json["enhancement level"] ?? 0,
      caphrasLevel: json["caphras level"] ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      "main category": mainCategory,
      "prefixes": prefixes,
      "codes": codes,
      "enhancement level": enhancementLevel,
      "caphras level": caphrasLevel,
    };
  }
}

/// 템플릿에 담기는 아이템 한 줄. 종류마다 가격·이름을 얻는 방법이 달라 타입을 나눈다.
///
/// - [TradeMarketCatalogItem]: 카탈로그 아이템(이름은 코드로 찾는다)
/// - [TradeMarketCustomItem]: 카탈로그에 없어 이름·가격을 직접 정한 아이템
/// - [TradeMarketBundleItem]: 구성품 가격의 합으로 계산하는 아이템
/// - [TradeMarketSlotItem]: 후보 중 최저가를 앱이 고르는 자리
///
/// JSON은 `kind`로 종류를 구분한다.
sealed class TradeMarketTemplateItem {
  /// 필요 수량. `shoppingList`·`profit`·`recipeCompare`에서 사용한다.
  final int quantity;

  /// 이 아이템 1개가 만들어 내는 산출량. `unitPrice`에서 사용한다.
  final int yieldAmount;

  /// `profit`에서만 유효하다.
  final TradeMarketTemplateItemRole role;

  TradeMarketTemplateItem({
    this.quantity = 1,
    this.yieldAmount = 1,
    this.role = TradeMarketTemplateItemRole.material,
  });

  factory TradeMarketTemplateItem.fromJson(Map json) {
    final quantity = json["quantity"] as int? ?? 1;
    final yieldAmount = json["yield amount"] as int? ?? 1;
    final role = TradeMarketTemplateItemRole.fromName(json["role"]);
    return switch (json["kind"]) {
      "custom" => TradeMarketCustomItem(
          name: TemplateText.fromJson(json["name"]),
          price: json["price"],
          quantity: quantity,
          yieldAmount: yieldAmount,
          role: role,
        ),
      "bundle" => TradeMarketBundleItem(
          name: json["name"] == null ? null : TemplateText.fromJson(json["name"]),
          components: (json["components"] as List)
              .map((item) => TradeMarketCatalogItem.fromJson(item))
              .toList(),
          quantity: quantity,
          yieldAmount: yieldAmount,
          role: role,
        ),
      "slot" => TradeMarketSlotItem(
          label: TemplateText.fromJson(json["label"]),
          candidates: (json["candidates"] as List)
              .map((item) => TradeMarketSlotCandidate.fromJson(item))
              .toList(),
          quantity: quantity,
          yieldAmount: yieldAmount,
          role: role,
        ),
      "catalog" => TradeMarketCatalogItem.fromJson(json),
      _ => throw FormatException("Unknown template item kind: ${json["kind"]}"),
    };
  }

  /// 아이템 1개 가격. 아직 조회되지 않았으면 null.
  int? get unitCost;

  /// 수량까지 반영한 가격. 아직 조회되지 않았으면 null.
  int? get totalCost {
    final unit = unitCost;
    return unit == null ? null : unit * quantity;
  }

  /// 거래소 최신가 조회가 필요한 카탈로그 아이템(구성품 포함).
  /// 한 템플릿의 모든 코드를 모아 **한 번에** 조회하기 위한 것이다.
  /// 슬롯은 후보를 따로 펼쳐 조회하므로 비어 있다.
  Iterable<TradeMarketCatalogItem> get marketTargets;

  Map<String, dynamic> toJson();

  Map<String, dynamic> _commonJson(String kind) => {
        "kind": kind,
        "quantity": quantity,
        "yield amount": yieldAmount,
        "role": role.name,
      };
}

/// 카탈로그 아이템. 거래 가능하면 시세를, 거래 불가면 사용자가 넣은 가격을 쓴다.
final class TradeMarketCatalogItem extends TradeMarketTemplateItem {
  final int code;
  final int enhancementLevel;

  /// 거래소에서 살 수 있는지. 아니면 [manualPrice]를 쓴다.
  final bool tradable;

  /// 거래 불가 아이템의 가격. 시세가 없으므로 사용자가 직접 넣는다.
  final int? manualPrice;

  /// 조회한 거래소 최신가. 영속되지 않는 런타임 값.
  TradeMarketPriceData? marketPrice;

  TradeMarketCatalogItem({
    required this.code,
    this.enhancementLevel = 0,
    this.tradable = true,
    this.manualPrice,
    super.quantity,
    super.yieldAmount,
    super.role,
  });

  factory TradeMarketCatalogItem.fromJson(Map json) {
    return TradeMarketCatalogItem(
      code: json["code"],
      enhancementLevel: json["enhancement level"] ?? 0,
      tradable: json["tradable"] ?? true,
      manualPrice: json["manual price"],
      quantity: json["quantity"] ?? 1,
      yieldAmount: json["yield amount"] ?? 1,
      role: TradeMarketTemplateItemRole.fromName(json["role"]),
    );
  }

  /// 최신가 조회 키.
  String get key => "${code}_$enhancementLevel";

  @override
  int? get unitCost => tradable ? marketPrice?.price : manualPrice;

  @override
  Iterable<TradeMarketCatalogItem> get marketTargets =>
      tradable ? [this] : const [];

  @override
  Map<String, dynamic> toJson() => {
        ..._commonJson("catalog"),
        "code": code,
        "enhancement level": enhancementLevel,
        "tradable": tradable,
        "manual price": manualPrice,
      };
}

/// 카탈로그에 없는 아이템. 이름과 가격을 직접 정한다.
final class TradeMarketCustomItem extends TradeMarketTemplateItem {
  final TemplateText name;

  /// 빌트인이 제공하는 기본값이거나 사용자가 입력한 값.
  final int? price;

  TradeMarketCustomItem({
    required this.name,
    this.price,
    super.quantity,
    super.yieldAmount,
    super.role,
  });

  @override
  int? get unitCost => price;

  @override
  Iterable<TradeMarketCatalogItem> get marketTargets => const [];

  @override
  Map<String, dynamic> toJson() => {
        ..._commonJson("custom"),
        "name": name.toJson(),
        "price": price,
      };
}

/// 거래소에 없지만 구성품으로 가격을 계산할 수 있는 아이템.
/// (예: 카프라스 돌파 우두머리 무기 = 동 우두머리 무기 + 카프라스의 돌 × N)
///
/// 구성품은 카탈로그 아이템만 받는다. 중첩을 허용하면 조회가 반복되고 순환 참조 위험이 생긴다.
final class TradeMarketBundleItem extends TradeMarketTemplateItem {
  /// 표시 이름. null이면 첫 구성품의 이름을 쓴다(슬롯이 만든 카프라스 후보).
  final TemplateText? name;
  final List<TradeMarketCatalogItem> components;

  TradeMarketBundleItem({
    this.name,
    required this.components,
    super.quantity,
    super.yieldAmount,
    super.role,
  });

  @override
  int? get unitCost {
    int total = 0;
    for (final component in components) {
      final cost = component.totalCost;
      if (cost == null) {
        return null;
      }
      total += cost;
    }
    return total;
  }

  @override
  Iterable<TradeMarketCatalogItem> get marketTargets =>
      components.expand((component) => component.marketTargets);

  @override
  Map<String, dynamic> toJson() => {
        ..._commonJson("bundle"),
        "name": name?.toJson(),
        "components": components.map((item) => item.toJson()).toList(),
      };
}

/// 후보 여럿 중 **총원가가 가장 싼 것을 앱이 자동으로 고르는** 자리.
///
/// 군왕 무기는 자기 클래스 장비를 쓸 필요가 없고 카테고리만 맞으면 되므로,
/// 사용자가 무기 종류를 고르는 대신 카테고리 전체를 조회해 최저가를 찾는다.
final class TradeMarketSlotItem extends TradeMarketTemplateItem {
  final TemplateText label;
  final List<TradeMarketSlotCandidate> candidates;

  /// 최저가로 뽑힌 후보(카탈로그 또는 카프라스 번들). 영속되지 않는 런타임 값.
  TradeMarketTemplateItem? slotResolution;

  TradeMarketSlotItem({
    required this.label,
    this.candidates = const [],
    super.quantity,
    super.yieldAmount,
    super.role,
  });

  @override
  int? get unitCost => slotResolution?.totalCost;

  @override
  Iterable<TradeMarketCatalogItem> get marketTargets => const [];

  @override
  Map<String, dynamic> toJson() => {
        ..._commonJson("slot"),
        "label": label.toJson(),
        "candidates": candidates.map((item) => item.toJson()).toList(),
      };
}

/// `recipeCompare`에서 비교 대상이 되는 제작법 하나.
class TradeMarketRecipeVariant {
  final TemplateText name;
  final List<TradeMarketTemplateItem> items;

  const TradeMarketRecipeVariant({
    required this.name,
    required this.items,
  });

  factory TradeMarketRecipeVariant.fromJson(Map json) {
    return TradeMarketRecipeVariant(
      name: TemplateText.fromJson(json["name"]),
      items: (json["items"] as List?)
              ?.map((item) => TradeMarketTemplateItem.fromJson(item))
              .toList() ??
          const [],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      "name": name.toJson(),
      "items": items.map((item) => item.toJson()).toList(),
    };
  }
}

class TradeMarketTemplate {
  /// 빌트인은 에셋 키(`melody_of_stars` 등)로 라우트 경로가 된다. 사용자 생성은 uuid v7.
  final String id;
  final TemplateText name;
  final TradeMarketTemplateType type;
  final TradeMarketTaxOption tax;
  final TradeMarketLifeskill lifeskill;

  /// 단가 비교형의 단가 문구("결정 1개당 {}"). 없으면 일반 문구를 쓴다.
  final TemplateText? unitLabel;

  /// `recipeCompare`를 제외한 타입의 아이템 목록.
  final List<TradeMarketTemplateItem> items;

  /// `recipeCompare`의 제작법 목록.
  final List<TradeMarketRecipeVariant> variants;

  /// 앱이 기본 제공하는 템플릿인지. 원본은 읽기 전용이며 복제해서만 편집한다.
  /// 에셋에서 읽을 때만 true가 되고 사용자 저장소에는 남지 않는다.
  final bool isBuiltIn;

  TradeMarketTemplate({
    String? id,
    required this.name,
    this.type = TradeMarketTemplateType.profit,
    this.tax = const TradeMarketTaxOption(),
    this.lifeskill = TradeMarketLifeskill.none,
    this.unitLabel,
    this.items = const [],
    this.variants = const [],
    this.isBuiltIn = false,
  }) : id = id ?? const Uuid().v7();

  List<TradeMarketTemplateItem> get materials => items
      .where((item) => item.role == TradeMarketTemplateItemRole.material)
      .toList();

  List<TradeMarketTemplateItem> get results => items
      .where((item) => item.role == TradeMarketTemplateItemRole.result)
      .toList();

  /// 템플릿 전체에서 최신가 조회가 필요한 아이템.
  /// 구성품과 제작법까지 모두 훑어 **한 번의 배치 조회**로 처리하기 위한 목록이다.
  List<TradeMarketCatalogItem> get marketItems => [
        for (final item in items) ...item.marketTargets,
        for (final variant in variants)
          for (final item in variant.items) ...item.marketTargets,
      ];

  factory TradeMarketTemplate.fromJson(Map json, {bool isBuiltIn = false}) {
    return TradeMarketTemplate(
      id: json["id"],
      name: TemplateText.fromJson(json["name"]),
      type: TradeMarketTemplateType.fromName(json["type"]),
      tax: json["tax"] == null
          ? const TradeMarketTaxOption()
          : TradeMarketTaxOption.fromJson(json["tax"]),
      lifeskill: TradeMarketLifeskill.fromName(json["lifeskill"]),
      unitLabel: json["unit label"] == null
          ? null
          : TemplateText.fromJson(json["unit label"]),
      items: (json["items"] as List?)
              ?.map((item) => TradeMarketTemplateItem.fromJson(item))
              .toList() ??
          [],
      variants: (json["variants"] as List?)
              ?.map((item) => TradeMarketRecipeVariant.fromJson(item))
              .toList() ??
          const [],
      isBuiltIn: isBuiltIn,
    );
  }

  /// 사용자 저장소에 기록할 형식. [isBuiltIn]은 저장하지 않는다.
  Map<String, dynamic> toJson() {
    return {
      "id": id,
      "name": name.toJson(),
      "type": type.name,
      "tax": tax.toJson(),
      "lifeskill": lifeskill.name,
      "unit label": unitLabel?.toJson(),
      "items": items.map((item) => item.toJson()).toList(),
      "variants": variants.map((variant) => variant.toJson()).toList(),
    };
  }

  /// 빌트인을 "내 템플릿"으로 복제한다. 새 id를 받고 편집 가능해진다.
  /// 번역 키([TemplateTextKey])는 그대로 옮기므로 복제본도 앱 언어를 따라간다.
  TradeMarketTemplate copyAsUserTemplate({required TemplateText name}) {
    return TradeMarketTemplate(
      name: name,
      type: type,
      tax: tax,
      lifeskill: lifeskill,
      unitLabel: unitLabel,
      items: items
          .map((item) => TradeMarketTemplateItem.fromJson(item.toJson()))
          .toList(),
      variants: variants
          .map((variant) =>
              TradeMarketRecipeVariant.fromJson(variant.toJson()))
          .toList(),
    );
  }
}
