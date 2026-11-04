/// Reporter Hub 제보 종류
enum ReportKind {
  spotted('SPOTTED'),
  killed('KILLED'),
  activated('ACTIVATED'),

  /// 서버 전체 점검 시작 (대상·채널 없음)
  maintenanceStart('MAINTENANCE_START'),

  /// 서버 전체 점검 종료 = 서버 열림 (대상·채널 없음)
  serverOpen('SERVER_OPEN');

  const ReportKind(this.serverName);

  /// 서버(API·STOMP·FCM)에서 쓰는 이름
  final String serverName;

  bool get isMaintenance => this == maintenanceStart || this == serverOpen;

  static ReportKind? byServerName(String? value) {
    for (final item in values) {
      if (item.serverName == value) return item;
    }
    return null;
  }
}
