/// Reporter Hub 로컬 설정.
///
/// 알림 설정([notify]·[alertTargets])은 Windows에서는 이 값이 원본이고(클라이언트가 WS 알림을 거름),
/// Web·Android에서는 서버의 FCM 설정이 원본이다(서버가 수신자를 고름). 후자도 화면 표시를 위해 여기에 함께 둔다.
class ReportHubSettings {
  /// 알림 수신 여부 (옵트인, 기본 off)
  bool notify;

  /// 알림을 받을 대상 코드 + 서버 열림 알림 [maintenanceCode]
  final Set<String> alertTargets;

  /// 오버레이에 표시할 대상 코드
  final Set<String> overlayTargets;

  /// 최근 제보한 채널(최신 순). "다른 채널에서 발견" 목록 정렬에 쓴다.
  final List<String> recentChannels;

  static const String maintenanceCode = "MAINTENANCE";
  static const int recentChannelLimit = 6;

  ReportHubSettings({
    this.notify = false,
    Set<String>? alertTargets,
    Set<String>? overlayTargets,
    List<String>? recentChannels,
  })  : alertTargets = alertTargets ?? {},
        overlayTargets = overlayTargets ?? {},
        recentChannels = recentChannels ?? [];

  factory ReportHubSettings.fromJson(Map json) {
    return ReportHubSettings(
      notify: json["notify"] ?? false,
      alertTargets: Set<String>.from(json["alertTargets"] ?? []),
      overlayTargets: Set<String>.from(json["overlayTargets"] ?? []),
      recentChannels: List<String>.from(json["recentChannels"] ?? []),
    );
  }

  Map toJson() {
    return {
      "notify": notify,
      "alertTargets": alertTargets.toList(),
      "overlayTargets": overlayTargets.toList(),
      "recentChannels": recentChannels,
    };
  }

  void addRecentChannel(String channel) {
    recentChannels
      ..remove(channel)
      ..insert(0, channel);
    if (recentChannels.length > recentChannelLimit) {
      recentChannels.removeRange(recentChannelLimit, recentChannels.length);
    }
  }
}
