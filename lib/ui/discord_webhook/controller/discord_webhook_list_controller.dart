import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:karanda/enums/bdo_news_category.dart';
import 'package:karanda/enums/bdo_region.dart';
import 'package:karanda/enums/discord_webhook_result_kind.dart';
import 'package:karanda/model/discord_webhook.dart';
import 'package:karanda/service/discord_webhook_service.dart';

/// 웹훅 목록 화면 상태
class DiscordWebhookListController extends ChangeNotifier {
  final DiscordWebhookService _service;
  late final StreamSubscription _webhooks;

  List<DiscordWebhook>? _items;
  final Set<String> _testing = {};

  DiscordWebhookListController({required DiscordWebhookService service})
      : _service = service {
    _webhooks = _service.webhooksStream.listen((value) {
      _items = value;
      notifyListeners();
    });
  }

  bool get loading => _items == null;

  List<DiscordWebhook> get webhooks => _items ?? const [];

  bool get canAdd => webhooks.length < DiscordWebhook.maxCount;

  BDORegion get appRegion => _service.appRegion;

  bool isTesting(String id) => _testing.contains(id);

  /// 카테고리마다 실제로 받는 웹훅(켜짐·유효) 이름. 비어 있으면 그 카테고리는 보내지 않는다
  Map<BdoNewsCategory, List<String>> get routes => {
        for (final category in BdoNewsCategory.values)
          category: [
            for (final webhook in webhooks)
              if (webhook.receivesNews(category)) webhook.name,
          ],
      };

  void setEnabled(String id, bool value) {
    _service.setEnabled(id, value);
  }

  Future<DiscordWebhookResultKind> sendTest(String id) async {
    _testing.add(id);
    notifyListeners();
    final result = await _service.sendTestTo(id);
    _testing.remove(id);
    notifyListeners();
    return result;
  }

  /// 비동기 작업이 화면을 닫은 뒤 끝나도 알리지 않는다
  bool _disposed = false;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _webhooks.cancel();
    super.dispose();
  }
}
