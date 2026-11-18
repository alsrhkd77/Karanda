import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:karanda/model/discord_webhook.dart';
import 'package:logging/logging.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _log = Logger('discord_webhook');

/// Discord 웹훅 설정 저장소.
///
/// - 웹훅 목록(메타데이터): SharedPreferences `discord-webhooks` (JSON 배열)
/// - 웹훅 주소(토큰 포함): secure storage `discord-webhook-url-{id}`
///
/// 주소는 어떤 로그에도 남기지 않는다. 예외 객체에도 값이 섞일 수 있어 타입만 남긴다.
class DiscordWebhookSettingsDataSource {
  final String _listKey = "discord-webhooks";
  final String _urlKeyPrefix = "discord-webhook-url-";

  Future<List<DiscordWebhook>> loadWebhooks() async {
    final pref = SharedPreferencesAsync();
    final data = await pref.getString(_listKey);
    if (data == null) return [];
    try {
      return [
        for (final json in jsonDecode(data) as List) DiscordWebhook.fromJson(json),
      ];
    } catch (e) {
      _log.warning('Failed to parse discord webhook settings (${e.runtimeType})');
      return [];
    }
  }

  Future<void> saveWebhooks(List<DiscordWebhook> value) async {
    final pref = SharedPreferencesAsync();
    await pref.setString(
      _listKey,
      jsonEncode(value.map((e) => e.toJson()).toList()),
    );
  }

  /// 저장된 주소. 없거나 읽지 못하면 null
  Future<String?> readUrl(String id) async {
    try {
      const storage = FlutterSecureStorage();
      return await storage.read(key: "$_urlKeyPrefix$id");
    } catch (e) {
      _log.warning('Failed to read discord webhook address (${e.runtimeType})');
      return null;
    }
  }

  Future<void> writeUrl(String id, String url) async {
    const storage = FlutterSecureStorage();
    await storage.write(key: "$_urlKeyPrefix$id", value: url);
  }

  Future<void> deleteUrl(String id) async {
    try {
      const storage = FlutterSecureStorage();
      await storage.delete(key: "$_urlKeyPrefix$id");
    } catch (e) {
      _log.warning('Failed to delete discord webhook address (${e.runtimeType})');
    }
  }
}
