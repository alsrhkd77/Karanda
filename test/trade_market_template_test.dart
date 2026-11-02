import 'package:flutter_test/flutter_test.dart';
import 'package:karanda/data_source/trade_market_data_source.dart';
import 'package:karanda/model/trade_market_price_data.dart';
import 'package:karanda/model/trade_market_template.dart';
import 'package:karanda/service/trade_market_service.dart';

TradeMarketPriceData _price(int code, int price, {int enhancementLevel = 0}) {
  return TradeMarketPriceData(
    itemCode: code,
    enhancementLevel: enhancementLevel,
    price: price,
    cumulativeVolume: 0,
    currentStock: 1,
    date: DateTime(2026, 8, 17),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('표시 글자(TemplateText)', () {
    test('번역 키와 사용자 글자는 JSON 형태로 구분된다', () {
      const key = TemplateTextKey("trade market.builtin.method 1");
      const literal = TemplateTextLiteral("내 제작법");

      expect(key.toJson(), {"key": "trade market.builtin.method 1"});
      expect(literal.toJson(), "내 제작법");
      expect(TemplateText.fromJson(key.toJson()), key);
      expect(TemplateText.fromJson(literal.toJson()), literal);
    });

    test('키 문자열과 같은 사용자 글자도 사용자 글자로 남는다', () {
      // 문자열만 보고 키인지 추측하지 않는다.
      final text = TemplateText.fromJson("trade market.builtin.method 1");

      expect(text, isA<TemplateTextLiteral>());
    });
  });

  group('아이템 종류별 JSON', () {
    test('종류와 값이 왕복 후에도 보존된다', () {
      final template = TradeMarketTemplate(
        id: "round",
        name: const TemplateTextLiteral("왕복"),
        type: TradeMarketTemplateType.profit,
        items: [
          TradeMarketCatalogItem(code: 1, enhancementLevel: 2, quantity: 3),
          TradeMarketCatalogItem(
            code: 2,
            tradable: false,
            manualPrice: 70,
            role: TradeMarketTemplateItemRole.result,
          ),
          TradeMarketCustomItem(
              name: const TemplateTextLiteral("태초의 불꽃"), price: 500),
          TradeMarketBundleItem(
            name: const TemplateTextKey("trade market.builtin.twilight gem"),
            components: [TradeMarketCatalogItem(code: 4918, quantity: 100)],
          ),
          TradeMarketSlotItem(
            label: const TemplateTextKey("trade market.builtin.blackstar slot"),
            candidates: const [
              TradeMarketSlotCandidate(mainCategory: 1, prefixes: ["검은별"]),
            ],
          ),
        ],
      );

      final round = TradeMarketTemplate.fromJson(template.toJson());

      expect(round.name, const TemplateTextLiteral("왕복"));
      final items = round.items;
      expect(items[0], isA<TradeMarketCatalogItem>());
      expect((items[0] as TradeMarketCatalogItem).enhancementLevel, 2);
      expect(items[0].quantity, 3);
      expect((items[1] as TradeMarketCatalogItem).tradable, isFalse);
      expect((items[1] as TradeMarketCatalogItem).manualPrice, 70);
      expect(items[1].role, TradeMarketTemplateItemRole.result);
      expect((items[2] as TradeMarketCustomItem).price, 500);
      expect((items[3] as TradeMarketBundleItem).name,
          const TemplateTextKey("trade market.builtin.twilight gem"));
      expect((items[3] as TradeMarketBundleItem).components.single.code, 4918);
      expect((items[4] as TradeMarketSlotItem).candidates.single.prefixes,
          ["검은별"]);
    });

    test('모르는 종류는 조용히 다른 종류로 읽지 않는다', () {
      expect(
        () => TradeMarketTemplateItem.fromJson({"kind": "unknown"}),
        throwsFormatException,
      );
    });
  });

  group('아이템 종류별 가격 계산', () {
    test('거래 가능 아이템은 조회된 최신가를 쓴다', () {
      final item = TradeMarketCatalogItem(code: 1, quantity: 3)
        ..marketPrice = _price(1, 100);

      expect(item.unitCost, 100);
      expect(item.totalCost, 300);
    });

    test('조회 전에는 null이라 합계에서 구분할 수 있다', () {
      final item = TradeMarketCatalogItem(code: 1, quantity: 3);

      expect(item.unitCost, isNull);
      expect(item.totalCost, isNull);
    });

    test('거래 불가 카탈로그 아이템은 직접 넣은 가격을 쓰고 조회 대상에서 빠진다', () {
      final item = TradeMarketCatalogItem(
        code: 3,
        tradable: false,
        manualPrice: 70,
        quantity: 2,
      );

      expect(item.unitCost, 70);
      expect(item.marketTargets, isEmpty);
    });

    test('사용자 정의 아이템은 지정 가격을 쓰고 조회 대상에서 빠진다', () {
      final item = TradeMarketCustomItem(
        name: const TemplateTextLiteral("태초의 불꽃"),
        quantity: 2,
        price: 500,
      );

      expect(item.unitCost, 500);
      expect(item.totalCost, 1000);
      expect(item.marketTargets, isEmpty);
    });

    test('번들은 구성품 합계를 가격으로 쓴다', () {
      // 황혼의 보석 = 마력의 파편 100 + 카프라스의 돌 20,000
      final gem = TradeMarketBundleItem(
        name: const TemplateTextLiteral("황혼의 보석"),
        quantity: 2,
        components: [
          TradeMarketCatalogItem(code: 4918, quantity: 100)
            ..marketPrice = _price(4918, 10),
          TradeMarketCatalogItem(code: 721003, quantity: 20000)
            ..marketPrice = _price(721003, 2),
        ],
      );

      expect(gem.unitCost, 100 * 10 + 20000 * 2);
      expect(gem.totalCost, (100 * 10 + 20000 * 2) * 2);
    });

    test('구성품 하나라도 조회 전이면 번들 가격도 null이다', () {
      final gem = TradeMarketBundleItem(
        components: [
          TradeMarketCatalogItem(code: 4918, quantity: 100)
            ..marketPrice = _price(4918, 10),
          TradeMarketCatalogItem(code: 721003, quantity: 20000),
        ],
      );

      expect(gem.unitCost, isNull);
    });
  });

  group('조회 대상 수집', () {
    test('구성품과 제작법까지 훑어 한 번에 조회할 목록을 만든다', () {
      final template = TradeMarketTemplate(
        name: const TemplateTextLiteral("군왕 보조무기"),
        type: TradeMarketTemplateType.recipeCompare,
        items: [
          TradeMarketBundleItem(
            components: [
              TradeMarketCatalogItem(code: 4918, quantity: 100),
              TradeMarketCatalogItem(code: 721003, quantity: 20000),
            ],
          ),
        ],
        variants: [
          TradeMarketRecipeVariant(
            name: const TemplateTextLiteral("방법 1"),
            items: [TradeMarketCatalogItem(code: 715001, quantity: 2)],
          ),
        ],
      );

      final codes = template.marketItems.map((item) => item.code).toList();

      expect(codes, containsAll([4918, 721003, 715001]));
      // 번들 자신은 조회 대상이 아니다.
      expect(template.marketItems.length, 3);
    });

    test('거래소 밖 아이템은 조회 목록에서 빠진다', () {
      final template = TradeMarketTemplate(
        name: const TemplateTextLiteral("테스트"),
        items: [
          TradeMarketCatalogItem(code: 1),
          TradeMarketCustomItem(
            name: const TemplateTextLiteral("거래 불가"),
            price: 10,
          ),
        ],
      );

      expect(template.marketItems.length, 1);
      expect(template.marketItems.first.code, 1);
    });
  });

  group('빌트인 복제', () {
    test('복제본은 새 id를 받고 편집 가능해진다', () {
      final builtIn = TradeMarketTemplate(
        id: "melody_of_stars",
        name: const TemplateTextKey("trade market.melody_of_stars"),
        type: TradeMarketTemplateType.unitPrice,
        items: [TradeMarketCatalogItem(code: 11609, yieldAmount: 5)],
        isBuiltIn: true,
      );

      final copied = builtIn.copyAsUserTemplate(
          name: const TemplateTextLiteral("내 별의 선율"));

      expect(copied.id, isNot("melody_of_stars"));
      expect(copied.isBuiltIn, isFalse);
      expect(copied.type, TradeMarketTemplateType.unitPrice);
      expect(copied.items.first.yieldAmount, 5);
    });

    test('복제본은 번역 키를 그대로 가져 앱 언어를 따라간다', () {
      const unitLabel = TemplateTextKey("trade market.melody_of_starsEfficiency");
      const variantName = TemplateTextKey("trade market.builtin.method 1");
      const slotLabel = TemplateTextKey("trade market.builtin.blackstar slot");
      final builtIn = TradeMarketTemplate(
        name: const TemplateTextKey("trade market.sovereign_main_weapon"),
        type: TradeMarketTemplateType.recipeCompare,
        unitLabel: unitLabel,
        variants: [
          TradeMarketRecipeVariant(
            name: variantName,
            items: [TradeMarketSlotItem(label: slotLabel)],
          ),
        ],
        isBuiltIn: true,
      );

      final copied = builtIn.copyAsUserTemplate(name: builtIn.name);

      expect(copied.name, builtIn.name);
      expect(copied.unitLabel, unitLabel);
      expect(copied.variants.single.name, variantName);
      expect(
          (copied.variants.single.items.single as TradeMarketSlotItem).label,
          slotLabel);
    });

    test('복제본 아이템은 원본과 분리되어 런타임 가격을 공유하지 않는다', () {
      final builtIn = TradeMarketTemplate(
        name: const TemplateTextLiteral("원본"),
        items: [TradeMarketCatalogItem(code: 1)],
        isBuiltIn: true,
      );

      final copied =
          builtIn.copyAsUserTemplate(name: const TemplateTextLiteral("사본"));
      (copied.items.first as TradeMarketCatalogItem).marketPrice =
          _price(1, 100);

      expect((builtIn.items.first as TradeMarketCatalogItem).marketPrice,
          isNull);
    });
  });

  group('화면 노출', () {
    test('숨긴 빌트인과 사용자 템플릿은 들어갈 수 없다', () {
      expect(TradeMarketService.isTemplateAccessible('melody_of_stars'), isTrue);
      for (final key in TradeMarketService.hiddenBuiltInTemplateKeys) {
        expect(TradeMarketService.isTemplateAccessible(key), isFalse,
            reason: key);
      }
      // 사용자 템플릿 id는 uuid다. 기능이 꺼져 있으면 막힌다.
      expect(
        TradeMarketService.isTemplateAccessible(
            '01a196ea-bb57-7f92-959a-43d2610de9c9'),
        TradeMarketService.userTemplatesEnabled,
      );
    });

    test('숨긴 빌트인도 로직은 유지되어 에셋 목록에 남아 있다', () {
      expect(
        TradeMarketService.builtInTemplateKeys,
        containsAll(TradeMarketService.hiddenBuiltInTemplateKeys),
      );
    });
  });

  group('빌트인 에셋', () {
    // 실제 에셋을 읽어 구조가 깨지지 않았는지 확인한다.
    final dataSource = TradeMarketDataSource();

    test('빌트인 8종이 모두 읽힌다', () async {
      for (final key in const [
        "melody_of_stars",
        "dehkias_light",
        "magical_lightstone_crystal",
        "essence_of_dawn",
        "sovereign_main_weapon",
        "sovereign_sub_weapon",
        "sovereign_awakening_weapon",
        "crescent_incense_burner",
      ]) {
        final template = await dataSource.getBuiltInTemplate(key);
        expect(template.name, TemplateTextKey("trade market.$key"),
            reason: key);
      }
    });

    test('배열 형식 빌트인은 단가 문구 키를 갖는다', () async {
      final template = await dataSource.getBuiltInTemplate('melody_of_stars');

      expect(template.unitLabel,
          const TemplateTextKey("trade market.melody_of_starsEfficiency"));
      expect(template.items.first, isA<TradeMarketCatalogItem>());
    });

    test('군왕 주무기는 제작법 3종을 갖는다', () async {
      final template =
          await dataSource.getBuiltInTemplate('sovereign_main_weapon');

      expect(template.type, TradeMarketTemplateType.recipeCompare);
      expect(template.isBuiltIn, isTrue);
      expect(template.variants.length, 3);
      expect(template.variants.first.name,
          const TemplateTextKey("trade market.builtin.method 1"));
    });

    test('군왕 보조무기만 제작법이 4종이다', () async {
      final sub = await dataSource.getBuiltInTemplate('sovereign_sub_weapon');
      final awakening =
          await dataSource.getBuiltInTemplate('sovereign_awakening_weapon');

      expect(sub.variants.length, 4);
      expect(awakening.variants.length, 3);
    });

    test('방법 1은 검은별 무기 2개를 쓴다', () async {
      final template =
          await dataSource.getBuiltInTemplate('sovereign_main_weapon');
      final item = template.variants.first.items.single as TradeMarketSlotItem;

      expect(item.quantity, 2);
      expect(item.label,
          const TemplateTextKey("trade market.builtin.blackstar slot"));
      expect(item.candidates.single.prefixes, ['검은별']);
      expect(item.candidates.single.enhancementLevel, 20);
    });

    test('방법 3의 우두머리 무기는 카프라스 20단계를 요구한다', () async {
      final template =
          await dataSource.getBuiltInTemplate('sovereign_main_weapon');
      final boss = template.variants[2].items[1] as TradeMarketSlotItem;

      expect(boss.candidates.single.caphrasLevel, 20);
      expect(boss.candidates.single.prefixes, ['크자카', '오핀 테트의 빛']);
    });

    test('황혼의 보석은 마력의 파편 100 + 카프라스의 돌 20,000으로 계산된다', () async {
      final template =
          await dataSource.getBuiltInTemplate('sovereign_main_weapon');
      final gem = template.variants[2].items[2] as TradeMarketBundleItem;

      expect(gem.name,
          const TemplateTextKey("trade market.builtin.twilight gem"));
      expect(gem.components.length, 2);
      expect(gem.components[0].code, 4918);
      expect(gem.components[0].quantity, 100);
      expect(gem.components[1].code, 721003);
      expect(gem.components[1].quantity, 20000);
    });

    test('그믐달 향로는 가공식 3종을 갖는다', () async {
      final template =
          await dataSource.getBuiltInTemplate('crescent_incense_burner');

      expect(template.variants.length, 3);
      // 카탈로그에 없는 재료는 사용자 정의 아이템이고 이름은 번역 키다.
      final custom = template.variants.first.items
          .whereType<TradeMarketCustomItem>()
          .toList();
      expect(custom, isNotEmpty);
      expect(custom.every((item) => item.name is TemplateTextKey), isTrue);
    });
  });
}
