import 'dart:async';
import 'dart:collection';

import 'package:easy_localization/easy_localization.dart';
import 'package:karanda/data_source/discord_webhook_api.dart';
import 'package:karanda/enums/bdo_news_action.dart';
import 'package:karanda/enums/bdo_news_category.dart';
import 'package:karanda/enums/bdo_region.dart';
import 'package:karanda/enums/discord_webhook_result_kind.dart';
import 'package:karanda/enums/features.dart';
import 'package:karanda/model/app_notification_message.dart';
import 'package:karanda/model/bdo_news.dart';
import 'package:karanda/model/discord_webhook.dart';
import 'package:karanda/repository/app_notification_repository.dart';
import 'package:karanda/repository/app_settings_repository.dart';
import 'package:karanda/repository/bdo_news_repository.dart';
import 'package:karanda/repository/discord_webhook_repository.dart';
import 'package:karanda/service/discord_webhook_dispatcher.dart';
import 'package:karanda/utils/discord_webhook_embed.dart';
import 'package:karanda/utils/discord_webhook_url.dart';
import 'package:logging/logging.dart';

final _log = Logger('discord_webhook');

/// Discord 웹훅 전송 (Windows 전용, docs/features/discord-webhook.md).
///
/// 의존 방향은 웹훅 → 기능이다. 뉴스 쪽은 웹훅을 모르고, 이 서비스가 [BdoNewsRepository.realtimeMessageStream]을 구독한다.
/// 생성자에서는 스트림 구독만 한다. 뉴스 STOMP 연결은 `BdoNewsService`가 관리한다.
class DiscordWebhookService {
  static const int _rememberedNewsLimit = 200;

  final DiscordWebhookRepository _repository;
  final DiscordWebhookApi _api;
  final AppSettingsRepository _appSettingsRepository;
  final AppNotificationRepository _appNotificationRepository;

  late final DiscordWebhookDispatcher _dispatcher = DiscordWebhookDispatcher(
    repository: _repository,
    api: _api,
    onInvalidated: _notifyInvalidated,
  );

  /// 이미 처리한 뉴스 id (재연결 시 중복 수신 대비)
  final LinkedHashSet<String> _handledNews = LinkedHashSet();

  StreamSubscription? _newsSubscription;
  StreamSubscription? _webhooksSubscription;

  DiscordWebhookService({
    required DiscordWebhookRepository repository,
    required DiscordWebhookApi api,
    required BdoNewsRepository bdoNewsRepository,
    required AppSettingsRepository appSettingsRepository,
    required AppNotificationRepository appNotificationRepository,
  })  : _repository = repository,
        _api = api,
        _appSettingsRepository = appSettingsRepository,
        _appNotificationRepository = appNotificationRepository {
    _newsSubscription = bdoNewsRepository.realtimeMessageStream.listen(_onNews);
    _webhooksSubscription = _repository.webhooksStream.listen((value) {
      _dispatcher.retainOnly({for (final e in value) if (e.active) e.id});
    });
  }

  Stream<List<DiscordWebhook>> get webhooksStream => _repository.webhooksStream;

  List<DiscordWebhook> get webhooks => _repository.webhooks;

  Future<void> get ready => _repository.ready;

  DiscordWebhook? find(String id) => _repository.find(id);

  /// 앱 리전 (뉴스 웹훅은 앱 리전 + LAB을 보낸다)
  BDORegion get appRegion => _appSettingsRepository.region ?? BDORegion.KR;

  // ---------------------------------------------------------------- 전송

  void _onNews(BdoNewsMessage message) {
    if (message.action != BdoNewsAction.created) return;
    final news = message.news;
    if (!_remember(news.id)) return;
    final targets = _repository.webhooks.where((e) => e.receivesNews(news.category));
    if (targets.isEmpty) return;
    final body = DiscordWebhookEmbed.news(
      news,
      appRegion: _appSettingsRepository.region ?? BDORegion.KR,
      categoryName: categoryName(news.category),
      untilText: news.deadline == null
          ? null
          : "news.until".tr(args: [DateFormat('yyyy.MM.dd').format(news.deadline!)]),
    );
    for (final webhook in targets) {
      _dispatcher.enqueue(webhook.id, "news ${news.id}", body);
    }
  }

  bool _remember(String newsId) {
    if (!_handledNews.add(newsId)) return false;
    if (_handledNews.length > _rememberedNewsLimit) {
      _handledNews.remove(_handledNews.first);
    }
    return true;
  }

  void _notifyInvalidated(DiscordWebhook webhook) {
    _appNotificationRepository.addNotification(AppNotificationMessage(
      feature: Features.notifications,
      contentsKey: "discordWebhookStopped",
      contentsArgs: [webhook.name],
      route: "/settings/discord-webhook",
      mdContents: false,
    ));
  }

  static String categoryName(BdoNewsCategory category) => "news.${category.name}".tr();

  // ---------------------------------------------------------------- 테스트 전송

  /// 입력한 주소로 테스트 메시지를 보낸다. 큐를 거치지 않고, 결과가 404여도 무효 처리하지 않는다.
  Future<DiscordWebhookResultKind> sendTest(DiscordWebhookUrl url) async {
    final response = await _api.post(url.url, _testBody());
    _logTest(url.id, response);
    return response.kind;
  }

  /// 등록한 웹훅으로 테스트 메시지를 보내고 결과를 기록한다 (목록 카드)
  Future<DiscordWebhookResultKind> sendTestTo(String id) async {
    final url = _repository.urlOf(id);
    if (url == null) return DiscordWebhookResultKind.notFound;
    final response = await _api.post(url, _testBody());
    _logTest(id, response);
    await _repository.recordResult(
      id,
      DiscordWebhookRepository.result(response.kind, test: true),
    );
    return response.kind;
  }

  /// Discord에서 웹훅에 정한 이름 (추가 화면의 이름 기본값)
  Future<String?> fetchName(DiscordWebhookUrl url) => _api.fetchName(url.url);

  Map<String, dynamic> _testBody() => DiscordWebhookEmbed.test(
        title: "discordWebhook.testMessageTitle".tr(),
        description: "discordWebhook.testMessageDescription".tr(),
      );

  void _logTest(String id, DiscordWebhookResponse response) {
    final logId = DiscordWebhookUrl.logId(id);
    if (response.kind == DiscordWebhookResultKind.success) {
      _log.info('Discord webhook test sent ($logId)');
    } else {
      _log.info('Discord webhook test failed ($logId, ${response.describe})');
    }
  }

  // ---------------------------------------------------------------- 설정 변경

  Future<void> add({
    required DiscordWebhookUrl url,
    required String name,
    required Set<BdoNewsCategory> newsCategories,
  }) {
    return _repository.add(
      url: url,
      name: name,
      newsCategories: newsCategories,
      lastResult: DiscordWebhookRepository.result(DiscordWebhookResultKind.success, test: true),
    );
  }

  Future<void> updateSettings(
    String id, {
    required String name,
    required Set<BdoNewsCategory> newsCategories,
  }) {
    return _repository.updateSettings(id, name: name, newsCategories: newsCategories);
  }

  Future<void> replaceUrl(String id, DiscordWebhookUrl url) {
    return _repository.replaceUrl(
      id,
      url: url,
      lastResult: DiscordWebhookRepository.result(DiscordWebhookResultKind.success, test: true),
    );
  }

  Future<void> setEnabled(String id, bool value) => _repository.setEnabled(id, value);

  Future<void> delete(String id) => _repository.delete(id);

  void dispose() {
    _newsSubscription?.cancel();
    _webhooksSubscription?.cancel();
  }
}
