import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:karanda/data_source/bdo_item_info_data_source.dart';
import 'package:karanda/data_source/bdo_news_api.dart';
import 'package:karanda/data_source/bdo_news_topic_subscriber.dart';
import 'package:karanda/data_source/discord_webhook_api.dart';
import 'package:karanda/data_source/discord_webhook_settings_data_source.dart';
import 'package:karanda/data_source/party_finder_api.dart';
import 'package:karanda/data_source/report_hub_api.dart';
import 'package:karanda/data_source/report_hub_settings_data_source.dart';
import 'package:karanda/data_source/app_settings_data_source.dart';
import 'package:karanda/data_source/audio_player_data_source.dart';
import 'package:karanda/data_source/auth_api.dart';
import 'package:karanda/data_source/bdo_family_api.dart';
import 'package:karanda/data_source/overlay_api.dart';
import 'package:karanda/data_source/overlay_settings_data_source.dart';
import 'package:karanda/data_source/caphras_requirement_data_source.dart';
import 'package:karanda/data_source/lifeskill_mastery_data_source.dart';
import 'package:karanda/data_source/trade_market_api.dart';
import 'package:karanda/data_source/trade_market_data_source.dart';
import 'package:karanda/data_source/trade_market_template_data_source.dart';
import 'package:karanda/data_source/user_fcm_settings_api.dart';
import 'package:karanda/data_source/version_data_source.dart';
import 'package:karanda/data_source/web_socket_manager.dart';
import 'package:karanda/data_source/world_boss_data_source.dart';
import 'package:karanda/repository/party_finder_repository.dart';
import 'package:karanda/repository/report_hub_repository.dart';
import 'package:karanda/repository/app_notification_repository.dart';
import 'package:karanda/repository/app_settings_repository.dart';
import 'package:karanda/repository/audio_player_repository.dart';
import 'package:karanda/repository/auth_repository.dart';
import 'package:karanda/repository/bdo_item_info_repository.dart';
import 'package:karanda/repository/bdo_news_repository.dart';
import 'package:karanda/repository/discord_webhook_repository.dart';
import 'package:karanda/repository/overlay_repository.dart';
import 'package:karanda/repository/user_fc_settings_repository.dart';
import 'package:karanda/repository/time_repository.dart';
import 'package:karanda/repository/caphras_requirement_repository.dart';
import 'package:karanda/repository/lifeskill_mastery_repository.dart';
import 'package:karanda/repository/trade_market_repository.dart';
import 'package:karanda/repository/version_repository.dart';
import 'package:karanda/repository/world_boss_repository.dart';
import 'package:karanda/route.dart';
import 'package:karanda/service/party_finder_service.dart';
import 'package:karanda/service/report_hub_service.dart';
import 'package:karanda/service/app_notification_service.dart';
import 'package:karanda/service/app_settings_service.dart';
import 'package:karanda/service/auth_service.dart';
import 'package:karanda/service/bdo_item_info_service.dart';
import 'package:karanda/service/bdo_news_service.dart';
import 'package:karanda/service/desktop_service.dart';
import 'package:karanda/service/discord_webhook_service.dart';
import 'package:karanda/service/initializer_service.dart';
import 'package:karanda/service/trade_market_service.dart';
import 'package:karanda/service/version_service.dart';
import 'package:karanda/service/world_boss_service.dart';
import 'package:karanda/ui/core/theme/app_theme.dart';
import 'package:karanda/ui/settings/controller/settings_controller.dart';
import 'package:karanda/utils/feature_availability.dart';
import 'package:karanda/utils/report_hub/locale_bridge/report_hub_locale_bridge.dart';
import 'package:provider/provider.dart';

class KarandaApp extends StatelessWidget {
  final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey;

  const KarandaApp({super.key, required this.scaffoldMessengerKey});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider(create: (context) => AppSettingsDataSource()),
        Provider(
          create: (context) => AppSettingsRepository(
            settingsDataSource: context.read(),
          ),
        ),
        Provider(create: (context) => VersionDataSource()),
        Provider(
            create: (context) => VersionRepository(dataSource: context.read())),
        Provider(create: (context) => AudioPlayerDataSource()),
        Provider(
          create: (context) => AudioPlayerRepository(
            dataSource: context.read(),
          ),
          lazy: false,
        ),
        Provider(create: (context) => OverlaySettingsDataSource()),
        Provider(create: (context) => OverlayApi()),
        Provider(
          create: (context) => OverlayRepository(
            overlaySettingsDataSource: context.read(),
            overlayApi: context.read(),
          ),
        ),
        Provider(create: (context) => AuthApi()),
        Provider(create: (context) => BDOFamilyApi()),
        Provider(
          create: (context) => AuthRepository(
            authApi: context.read(),
            familyApi: context.read(),
          ),
        ),
        ChangeNotifierProvider(
          create: (context) => AuthService(
            authRepository: context.read(),
            router: router,
          ),
        ),
        Provider(create: (context) => UserFcmSettingsApi()),
        Provider(
          create: (context) => UserFcmSettingsRepository(
            userFcmSettingsApi: context.read(),
          ),
        ),
        Provider(
          create: (context) => AppSettingsService(
            authRepository: context.read(),
            audioPlayerRepository: context.read(),
            settingsRepository: context.read(),
            userFcmSettingsRepository: context.read(),
          ),
        ),
        ChangeNotifierProvider(
          create: (context) => SettingsController(
            settingsService: context.read(),
          ),
        ),
        // DesktopService·VersionService는 InitializerService가 생성자에서 참조하므로
        // 반드시 그보다 먼저 등록되어야 한다.
        Provider(
          create: (context) => DesktopService(
            appSettingsRepository: context.read(),
            overlayRepository: context.read(),
          ),
          lazy: kIsWeb || !Platform.isWindows,
        ),
        ChangeNotifierProvider(
          create: (context) => VersionService(
            versionRepository: context.read(),
            desktopService: context.read(),
          ),
          lazy: kIsWeb || !Platform.isWindows,
        ),
        Provider(
          create: (context) => InitializerService(
            appSettingsRepository: context.read(),
            overlayRepository: context.read(),
            versionRepository: context.read(),
            versionService: context.read(),
            authRepository: context.read(),
            audioPlayerRepository: context.read(),
            scaffoldMessengerKey: scaffoldMessengerKey,
            router: router,
          ),
          lazy: false,
        ),
        Provider(create: (context) => BDOItemInfoDataSource()),
        Provider(
          create: (context) => BDOItemInfoRepository(
            dataSource: context.read(),
          ),
        ),
        ChangeNotifierProvider(
          create: (context) => BDOItemInfoService(
            itemInfoRepository: context.read(),
          ),
          lazy: false,
        ),
        /* 후행 */
        Provider(create: (context) => TimeRepository()),
        Provider(create: (context) => WebSocketManager()),
        Provider(
          create: (context) => AppNotificationRepository(
            webSocketManager: context.read(),
          ),
        ),
        Provider(create: (context) => PartyFinderApi()),
        Provider(
          create: (context) => PartyFinderRepository(
            webSocketManager: context.read(),
            partyFinderApi: context.read(),
          ),
        ),
        Provider(
          create: (context) => AppNotificationService(
            appNotificationRepository: context.read(),
            audioPlayerRepository: context.read(),
            overlayRepository: context.read(),
            appSettingsRepository: context.read(),
            authRepository: context.read(),
            partyFinderRepository: context.read(),
            scaffoldMessengerKey: scaffoldMessengerKey,
          ),
          lazy: false,
        ),
        Provider(create: (context) => BdoNewsApi()),
        Provider(create: (context) => BdoNewsTopicSubscriber()),
        Provider(
          create: (context) => BdoNewsRepository(
            webSocketManager: context.read(),
            bdoNewsApi: context.read(),
          ),
        ),
        Provider(
          create: (context) => BdoNewsService(
            bdoNewsRepository: context.read(),
            appNotificationRepository: context.read(),
            appSettingsRepository: context.read(),
            topicSubscriber: context.read(),
          ),
          lazy: false,
        ),
        // Discord 웹훅 (Windows 전용) — BdoNewsRepository 아래에 둔다
        Provider(create: (context) => DiscordWebhookSettingsDataSource()),
        Provider(create: (context) => DiscordWebhookApi()),
        Provider(
          create: (context) => DiscordWebhookRepository(
            dataSource: context.read(),
          ),
          lazy: !FeatureAvailability.discordWebhook ||
              kIsWeb ||
              !Platform.isWindows,
        ),
        Provider(
          create: (context) => DiscordWebhookService(
            repository: context.read(),
            api: context.read(),
            bdoNewsRepository: context.read(),
            appSettingsRepository: context.read(),
            appNotificationRepository: context.read(),
          ),
          dispose: (context, service) => service.dispose(),
          lazy: !FeatureAvailability.discordWebhook ||
              kIsWeb ||
              !Platform.isWindows,
        ),
        Provider(create: (context) => WorldBossDataSource()),
        Provider(
          create: (context) => WorldBossRepository(
            worldBossDataSource: context.read(),
          ),
        ),
        Provider(
          create: (context) => WorldBossService(
            settingsRepository: context.read(),
            worldBossRepository: context.read(),
            timeRepository: context.read(),
            notificationRepository: context.read(),
            overlayRepository: context.read(),
          ),
          lazy: false,
        ),
        Provider(create: (context) => TradeMarketApi()),
        Provider(create: (context) => LifeskillMasteryDataSource()),
        Provider(create: (context) => CaphrasRequirementDataSource()),
        Provider(
          create: (context) => CaphrasRequirementRepository(
            dataSource: context.read(),
          ),
        ),
        Provider(
          create: (context) => LifeskillMasteryRepository(
            dataSource: context.read(),
          ),
        ),
        Provider(create: (context) => TradeMarketDataSource()),
        Provider(create: (context) => TradeMarketTemplateDataSource()),
        Provider(
          create: (context) => TradeMarketRepository(
            tradeMarketApi: context.read(),
            tradeMarketDataSource: context.read(),
            tradeMarketTemplateDataSource: context.read(),
            webSocketManager: context.read(),
          ),
        ),
        Provider(
          create: (context) => TradeMarketService(
              tradeMarketRepository: context.read(),
              settingsRepository: context.read(),
              itemInfoRepository: context.read(),
              masteryRepository: context.read(),
              caphrasRepository: context.read()),
          lazy: !kIsWeb && Platform.isWindows,
        ),
        Provider(
          create: (context) => PartyFinderService(
            authRepository: context.read(),
            appSettingsRepository: context.read(),
            partyFinderRepository: context.read(),
            overlayRepository: context.read(),
          ),
          lazy: kIsWeb || !Platform.isWindows,
        ),
        Provider(create: (context) => ReportHubApi()),
        Provider(create: (context) => ReportHubSettingsDataSource()),
        Provider(
          create: (context) => ReportHubRepository(
            api: context.read(),
            settingsDataSource: context.read(),
            webSocketManager: context.read(),
          ),
        ),
        // Windows는 알림(WS)·오버레이 때문에 즉시 생성, Web·Android는 화면이 구독할 때 연결한다
        Provider(
          create: (context) => ReportHubService(
            repository: context.read(),
            appSettingsRepository: context.read(),
            authRepository: context.read(),
            notificationRepository: context.read(),
            overlayRepository: context.read(),
            userFcmSettingsRepository: context.read(),
            timeRepository: context.read(),
          ),
          lazy: !FeatureAvailability.reportHub || kIsWeb || !Platform.isWindows,
        ),
      ],
      child: Consumer(
        builder: (context, SettingsController controller, child) {
          // (Web) Reporter Hub 백그라운드 알림을 사용자 언어로 만들 수 있게 서비스 워커에 언어를 알린다
          if (kIsWeb) publishReportHubLocale(context.locale.toString());
          return MaterialApp.router(
            debugShowCheckedModeBanner: false,
            scaffoldMessengerKey: scaffoldMessengerKey,
            localizationsDelegates: context.localizationDelegates,
            supportedLocales: context.supportedLocales,
            locale: context.locale,
            routerConfig: router,
            title: 'Karanda - 카란다',
            themeMode: controller.themeMode,
            theme: AppTheme.lightTheme.copyWith(
              textTheme: controller.textTheme(AppTheme.lightTheme.textTheme),
            ),
            darkTheme: AppTheme.darkTheme.copyWith(
              textTheme: controller.textTheme(AppTheme.darkTheme.textTheme),
            ),
          );
        },
      ),
    );
  }
}
