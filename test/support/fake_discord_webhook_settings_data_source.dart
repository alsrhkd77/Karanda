import 'package:karanda/data_source/discord_webhook_settings_data_source.dart';
import 'package:karanda/model/discord_webhook.dart';

/// 메모리 저장소 (SharedPreferences · secure storage 대체)
class FakeDiscordWebhookSettingsDataSource implements DiscordWebhookSettingsDataSource {
  List<Map> savedList;
  final Map<String, String> urls;
  int saveCount = 0;

  FakeDiscordWebhookSettingsDataSource({
    List<DiscordWebhook> webhooks = const [],
    Map<String, String>? urls,
  })  : savedList = webhooks.map((e) => e.toJson()).toList(),
        urls = urls ?? {};

  @override
  Future<List<DiscordWebhook>> loadWebhooks() async =>
      savedList.map(DiscordWebhook.fromJson).toList();

  @override
  Future<void> saveWebhooks(List<DiscordWebhook> value) async {
    saveCount++;
    savedList = value.map((e) => e.toJson()).toList();
  }

  @override
  Future<String?> readUrl(String id) async => urls[id];

  @override
  Future<void> writeUrl(String id, String url) async => urls[id] = url;

  @override
  Future<void> deleteUrl(String id) async => urls.remove(id);
}
