import 'dart:convert';

import 'package:karanda/model/report_hub/report_hub_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ReportHubSettingsDataSource {
  final String _key = "report-hub";

  Future<ReportHubSettings> load() async {
    final pref = SharedPreferencesAsync();
    final data = await pref.getString(_key);
    if (data != null) {
      return ReportHubSettings.fromJson(jsonDecode(data));
    }
    return ReportHubSettings();
  }

  Future<void> save(ReportHubSettings value) async {
    final pref = SharedPreferencesAsync();
    await pref.setString(_key, jsonEncode(value.toJson()));
  }
}
