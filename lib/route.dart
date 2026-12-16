import 'package:karanda/ui/overlay/widgets/report_hub_overlay_settings_page.dart';
import 'package:karanda/ui/report_hub/widgets/report_hub_channel_page.dart';
import 'package:karanda/ui/report_hub/widgets/report_hub_notification_settings_page.dart';
import 'package:karanda/ui/report_hub/widgets/report_hub_page.dart';
import 'package:karanda/ui/report_hub/widgets/reporter_list_page.dart';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:karanda/enums/bdo_region.dart';
import 'package:karanda/enums/overlay_features.dart';
import 'package:karanda/obs_widgets/obs_bdo_timer/obs_bdo_timer_page.dart';
import 'package:karanda/obs_widgets/partrigio_page.dart';
import 'package:karanda/service/auth_service.dart';
import 'package:karanda/service/trade_market_service.dart';
import 'package:karanda/ui/auth/widgets/auth_error_page.dart';
import 'package:karanda/ui/auth/widgets/auth_info_page.dart';
import 'package:karanda/ui/auth/widgets/auth_page.dart';
import 'package:karanda/ui/auth/widgets/authenticate_page.dart';
import 'package:karanda/ui/bartering/widget/bartering_page.dart';
import 'package:karanda/ui/color_counter/color_counter_page.dart';
import 'package:karanda/ui/core/ui/loading_indicator_page.dart';
import 'package:karanda/ui/desktop_download/widget/desktop_download_page.dart';
import 'package:karanda/ui/core/ui/not_found_page.dart';
import 'package:karanda/ui/home/widget/home_page.dart';
import 'package:karanda/ui/lightstone_combination/widget/lightstone_combination_page.dart';
import 'package:karanda/ui/news/widget/news_page.dart';
import 'package:karanda/ui/overlay/controllers/overlay_controller.dart';
import 'package:karanda/ui/overlay/widgets/overlay_page.dart';
import 'package:karanda/ui/overlay/widgets/mirroring_overlay_settings_page.dart';
import 'package:karanda/ui/overlay/widgets/overlay_widget_settings_page.dart';
import 'package:karanda/ui/overlay/widgets/world_boss_overlay_settings_page.dart';
import 'package:karanda/ui/party_finder/widgets/party_finder_page.dart';
import 'package:karanda/ui/party_finder/widgets/recruitment_post_page.dart';
import 'package:karanda/ui/settings/widget/change_log_page.dart';
import 'package:karanda/ui/settings/widget/karanda_info_page.dart';
import 'package:karanda/ui/settings/widget/operation_log_page.dart';
import 'package:karanda/ui/settings/widget/settings_page.dart';
import 'package:karanda/ui/settings/widget/style_settings_page.dart';
import 'package:karanda/ui/settings/widget/support_karanda_page.dart';
import 'package:karanda/ui/settings/widget/windows_settings_page.dart';
import 'package:karanda/ui/discord_webhook/widget/discord_webhook_editor_page.dart';
import 'package:karanda/ui/discord_webhook/widget/discord_webhook_list_page.dart';
import 'package:karanda/ui/ship_upgrading/widget/ship_upgrading_page.dart';
import 'package:karanda/ui/shutdown_scheduler/widget/shutdown_scheduler_page.dart';
import 'package:karanda/ui/trade_market/presets/widgets/trade_market_cooking_box_preset_page.dart';
import 'package:karanda/ui/trade_market/templates/widgets/trade_market_template_editor_page.dart';
import 'package:karanda/ui/trade_market/templates/widgets/trade_market_template_view_page.dart';
import 'package:karanda/ui/trade_market/widgets/trade_market_detail_page.dart';
import 'package:karanda/ui/trade_market/widgets/trade_market_page.dart';
import 'package:karanda/ui/trade_market/widgets/trade_market_queued_page.dart';
import 'package:karanda/ui/welcome/widgets/welcome_page.dart';
import 'package:karanda/ui/windows_initializer/widgets/windows_initializer_page.dart';
import 'package:karanda/utils/feature_availability.dart';
import 'package:karanda/ui/world_boss/widgets/world_boss_page.dart'
    show WorldBossPage;
import 'package:karanda/ui/core/ui/loading_page.dart';
import 'package:logging/logging.dart';
import 'package:provider/provider.dart';


/// 라우팅 운영 로그. 쿼리스트링에 토큰이 실릴 수 있으므로 경로(path)만 기록한다.
final _log = Logger('router');

final GoRouter router = GoRouter(
  initialLocation: '/window-init',
  //debugLogDiagnostics: kDebugMode,
  onException: (_, GoRouterState state, GoRouter router) {
    // state.uri 전체를 남기면 /auth/authenticate 의 토큰 쿼리까지 저장되므로 path만 남긴다.
    _log.warning('No route matched: ${state.uri.path}');
    router.go("/not-found");
  },
  routes: [
    GoRoute(
      path: '/not-found',
      builder: (context, state) => const NotFoundPage(),
    ),
    GoRoute(
      path: '/window-init',
      builder: (context, state) => const WindowsInitializerPage(),
      redirect: (BuildContext context, GoRouterState state) {
        if (kIsWeb || !Platform.isWindows) {
          return '/';
        }
        return null;
      },
    ),
    GoRoute(
      path: '/welcome',
      builder: (context, state) => const WelcomePage(),
    ),
    GoRoute(
      path: '/desktop-download',
      builder: (context, state) => const DesktopDownloadPage(),
      redirect: (BuildContext context, GoRouterState state) {
        // 데스크톱 설치 파일 다운로드는 웹에서만 의미가 있다.
        if (!kIsWeb) {
          return '/not-found';
        }
        return null;
      },
    ),
    GoRoute(
      path: '/',
      builder: (context, state) => const HomePage(),
      routes: [
        GoRoute(
          path: 'auth',
          builder: (context, state) {
            if (context.watch<AuthService>().waitResponse) {
              return const LoadingIndicatorPage();
            }
            return context.watch<AuthService>().authenticated
                ? const AuthInfoPage()
                : const AuthPage();
          },
          routes: [
            GoRoute(
              path: 'authenticate',
              builder: (context, state) => AuthenticatePage(
                token: state.uri.queryParameters['token']!,
                refreshToken: state.uri.queryParameters['refresh-token']!,
              ),
              redirect: (BuildContext context, GoRouterState state) {
                if (!state.uri.queryParameters.containsKey('token') ||
                    !state.uri.queryParameters.containsKey('refresh-token')) {
                  return '/not-found';
                }
                return null;
              },
            ),
            GoRoute(
              path: 'error',
              builder: (context, state) => const AuthErrorPage(),
            ),
          ],
        ),
        GoRoute(
          path: 'settings',
          builder: (context, state) => const SettingsPage(),
          routes: [
            GoRoute(
              path: 'styles',
              builder: (context, state) => const StyleSettingsPage(),
            ),
            GoRoute(
                path: 'windows-settings',
                builder: (context, state) => const WindowsSettingsPage(),
                redirect: (BuildContext context, GoRouterState state) {
                  if (kIsWeb || !Platform.isWindows) {
                    return '/not-found';
                  }
                  return null;
                }),
            GoRoute(
              path: 'discord-webhook',
              builder: (context, state) => const DiscordWebhookListPage(),
              redirect: (BuildContext context, GoRouterState state) {
                if (!FeatureAvailability.discordWebhook ||
                    kIsWeb ||
                    !Platform.isWindows) {
                  return '/not-found';
                }
                return null;
              },
              routes: [
                GoRoute(
                  path: 'add',
                  builder: (context, state) => const DiscordWebhookEditorPage(),
                ),
                GoRoute(
                  path: ':id',
                  builder: (context, state) => DiscordWebhookEditorPage(
                    webhookId: state.pathParameters['id'],
                    changeUrl: state.uri.queryParameters['changeUrl'] == 'true',
                  ),
                ),
              ],
            ),
            GoRoute(
              path: 'support-karanda',
              builder: (context, state) => const SupportKarandaPage(),
            ),
            GoRoute(
              path: 'change-log',
              builder: (context, state) => const ChangeLogPage(),
            ),
            GoRoute(
              path: 'karanda-info',
              builder: (context, state) => const KarandaInfoPage(),
            ),
            GoRoute(
              path: 'operation-log',
              builder: (context, state) => const OperationLogPage(),
            ),
          ],
        ),
        GoRoute(
          path: 'trade-market',
          builder: (context, state) => const TradeMarketPage(),
          routes: [
            GoRoute(
              path: ':region/detail/:code',
              builder: (context, state) {
                final region =
                    BDORegion.values.byName(state.pathParameters["region"]!);
                return TradeMarketDetailPage(
                  code: state.pathParameters['code']!,
                  region: region,
                );
              },
              redirect: (BuildContext context, GoRouterState state) {
                if (!state.pathParameters.containsKey("region") ||
                    !BDORegion.gameRegions
                        .map((value) => value.name)
                        .contains(state.pathParameters["region"]) ||
                    !state.pathParameters.containsKey("code")) {
                  return '/not-found';
                }
                return null;
              },
            ),
            GoRoute(
              path: ':region/queued',
              builder: (context, state) {
                final region =
                    BDORegion.values.byName(state.pathParameters["region"]!);
                return TradeMarketQueuedPage(region: region);
              },
              redirect: (BuildContext context, GoRouterState state) {
                if (!state.pathParameters.containsKey("region") ||
                    !BDORegion.gameRegions
                        .map((value) => value.name)
                        .contains(state.pathParameters["region"])) {
                  return '/not-found';
                }
                return null;
              },
            ),
            GoRoute(
              path: ':region/templates/new',
              builder: (context, state) {
                final region =
                    BDORegion.values.byName(state.pathParameters["region"]!);
                return TradeMarketTemplateEditorPage(region: region);
              },
              redirect: (BuildContext context, GoRouterState state) {
                if (!TradeMarketService.userTemplatesEnabled ||
                    !state.pathParameters.containsKey("region") ||
                    !BDORegion.gameRegions
                        .map((value) => value.name)
                        .contains(state.pathParameters["region"])) {
                  return '/not-found';
                }
                return null;
              },
            ),
            GoRoute(
              path: ':region/templates/:templateId/edit',
              builder: (context, state) {
                final region =
                    BDORegion.values.byName(state.pathParameters["region"]!);
                return TradeMarketTemplateEditorPage(
                  region: region,
                  templateId: state.pathParameters['templateId'],
                );
              },
              redirect: (BuildContext context, GoRouterState state) {
                if (!TradeMarketService.userTemplatesEnabled ||
                    !state.pathParameters.containsKey("region") ||
                    !BDORegion.gameRegions
                        .map((value) => value.name)
                        .contains(state.pathParameters["region"]) ||
                    !state.pathParameters.containsKey("templateId")) {
                  return '/not-found';
                }
                return null;
              },
            ),
            GoRoute(
              path: ':region/templates/:templateId',
              builder: (context, state) {
                final region =
                    BDORegion.values.byName(state.pathParameters["region"]!);
                return TradeMarketTemplateViewPage(
                  region: region,
                  templateId: state.pathParameters['templateId']!,
                );
              },
              redirect: (BuildContext context, GoRouterState state) {
                if (!state.pathParameters.containsKey("region") ||
                    !BDORegion.gameRegions
                        .map((value) => value.name)
                        .contains(state.pathParameters["region"]) ||
                    !state.pathParameters.containsKey("templateId") ||
                    !TradeMarketService.isTemplateAccessible(
                        state.pathParameters["templateId"]!)) {
                  return '/not-found';
                }
                return null;
              },
            ),
            GoRoute(
              path: ':region/cooking-box',
              builder: (context, state) {
                final region =
                    BDORegion.values.byName(state.pathParameters["region"]!);
                return TradeMarketCookingBoxPresetPage(region: region);
              },
              redirect: (BuildContext context, GoRouterState state) {
                if (!state.pathParameters.containsKey("region") ||
                    !BDORegion.gameRegions
                        .map((value) => value.name)
                        .contains(state.pathParameters["region"])) {
                  return '/not-found';
                }
                return null;
              },
            ),
          ],
        ),
        GoRoute(
          path: 'world-boss',
          builder: (context, state) => const WorldBossPage(),
        ),
        GoRoute(
          path: 'report-hub',
          builder: (context, state) => ReportHubPage(
            target: state.uri.queryParameters["target"],
            channel: state.uri.queryParameters["channel"],
          ),
          // 상위 redirect는 하위 경로에도 적용된다
          redirect: (BuildContext context, GoRouterState state) {
            if (!FeatureAvailability.reportHub) {
              return '/not-found';
            }
            return null;
          },
          routes: [
            GoRoute(
              path: 'channels',
              builder: (context, state) => ReportHubChannelPage(
                target: state.uri.queryParameters["target"],
                channel: state.uri.queryParameters["channel"],
              ),
            ),
            GoRoute(
              path: 'reporters',
              builder: (context, state) => const ReporterListPage(),
            ),
            GoRoute(
              path: 'notifications',
              builder: (context, state) => const ReportHubNotificationSettingsPage(),
            ),
          ],
        ),
        GoRoute(
            path: 'overlay',
            builder: (context, state) => const OverlayPage(),
            redirect: (BuildContext context, GoRouterState state) {
              if (kIsWeb || !Platform.isWindows) {
                return '/';
              }
              return null;
            },
            routes: [
              GoRoute(
                path: 'world-boss',
                builder: (context, state) {
                  return WorldBossOverlaySettingsPage(
                    overlayController: state.extra as OverlayController,
                  );
                },
                redirect: (BuildContext context, GoRouterState state) {
                  if (kIsWeb || !Platform.isWindows) {
                    return '/';
                  }
                  return null;
                },
              ),
              GoRoute(
                path: 'report-hub',
                builder: (context, state) {
                  return ReportHubOverlaySettingsPage(
                    overlayController: state.extra as OverlayController,
                  );
                },
                redirect: (BuildContext context, GoRouterState state) {
                  if (!FeatureAvailability.reportHub ||
                      kIsWeb ||
                      !Platform.isWindows) {
                    return '/';
                  }
                  return null;
                },
              ),
              GoRoute(
                path: 'clock',
                builder: (context, state) {
                  return OverlayWidgetSettingsPage(
                    feature: OverlayFeatures.clock,
                    overlayController: state.extra as OverlayController,
                  );
                },
                redirect: (BuildContext context, GoRouterState state) {
                  if (kIsWeb || !Platform.isWindows) {
                    return '/';
                  }
                  return null;
                },
              ),
              GoRoute(
                path: 'hp-indicator',
                builder: (context, state) {
                  return OverlayWidgetSettingsPage(
                    feature: OverlayFeatures.bossHpScaleIndicator,
                    overlayController: state.extra as OverlayController,
                  );
                },
                redirect: (BuildContext context, GoRouterState state) {
                  if (kIsWeb || !Platform.isWindows) {
                    return '/';
                  }
                  return null;
                },
              ),
              GoRoute(
                path: 'party-finder',
                builder: (context, state) {
                  return OverlayWidgetSettingsPage(
                    feature: OverlayFeatures.partyFinder,
                    overlayController: state.extra as OverlayController,
                  );
                },
                redirect: (BuildContext context, GoRouterState state) {
                  if (kIsWeb || !Platform.isWindows) {
                    return '/';
                  }
                  return null;
                },
              ),
              GoRoute(
                path: 'bdo-time',
                builder: (context, state) {
                  return OverlayWidgetSettingsPage(
                    feature: OverlayFeatures.bdoTime,
                    overlayController: state.extra as OverlayController,
                  );
                },
                redirect: (BuildContext context, GoRouterState state) {
                  if (kIsWeb || !Platform.isWindows) {
                    return '/';
                  }
                  return null;
                },
              ),
              GoRoute(
                path: 'mirroring',
                builder: (context, state) {
                  return MirroringOverlaySettingsPage(
                    overlayController: state.extra as OverlayController,
                  );
                },
                redirect: (BuildContext context, GoRouterState state) {
                  if (kIsWeb || !Platform.isWindows) {
                    return '/';
                  }
                  return null;
                },
              ),
            ]),
        GoRoute(
          path: 'party-finder',
          builder: (context, state) {
            if (context.watch<AuthService>().waitResponse) {
              return const LoadingPage();
            }
            return const PartyFinderPage();
          },
          routes: [
            GoRoute(
              path: 'recruit/:postId',
              builder: (context, state) {
                if (context.watch<AuthService>().waitResponse) {
                  return const LoadingPage();
                }
                return RecruitmentPostPage(
                  postId: int.parse(state.pathParameters['postId']!),
                );
              },
              redirect: (BuildContext context, GoRouterState state) {
                if (!state.pathParameters.containsKey("postId") ||
                    int.tryParse(state.pathParameters['postId']!) == null) {
                  return '/not-found';
                }
                return null;
              },
            )
          ],
        ),
        GoRoute(
          path: 'shutdown-scheduler',
          builder: (context, state) => const ShutdownSchedulerPage(),
          redirect: (BuildContext context, GoRouterState state) {
            if (kIsWeb || !Platform.isWindows) {
              return '/not-found';
            }
            return null;
          },
        ),
        GoRoute(
          path: 'ship-upgrading',
          builder: (context, state) => const ShipUpgradingPage(),
        ),
        GoRoute(
          path: 'bartering',
          builder: (context, state) => const BarteringPage(),
        ),
        GoRoute(
          path: 'color-counter',
          builder: (context, state) => const ColorCounterPage(),
        ),
        GoRoute(
          path: 'lightstone-combination',
          builder: (context, state) => const LightstoneCombinationPage(),
        ),
        GoRoute(
          path: 'news',
          builder: (context, state) => const NewsPage(),
        ),
        GoRoute(
          path: 'event-calendar',
          redirect: (context, state) => '/news',
        ),
        GoRoute(
          path: 'artifact',
          redirect: (context, state) => '/lightstone-combination',
        ),
        GoRoute(
          path: 'ship-extension',
          redirect: (context, state) => '/ship-upgrading',
        ),
        GoRoute(
          path: 'trade-calculator',
          redirect: (context, state) => '/bartering',
        ),
        GoRoute(
          path: 'broadcast-widget/bdo-timer',
          builder: (context, state) => const ObsBdoTimerPage(),
        ),
        GoRoute(
          path: 'broadcast-widget/partrigio',
          builder: (context, state) => PartrigioPage(),
        ),
      ],
    ),
  ],
);
