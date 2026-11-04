/// Reporter Hub 알림을 받는 이유
enum ReportHubAlertReason {
  /// 팔로우한 제보자가 이벤트를 만들거나 동조함
  followed('FOLLOWED'),

  /// 서로 다른 제보자 수가 검증 기준에 도달함 (팔로우가 0명인 사용자 대상)
  verified('VERIFIED'),

  /// 서버 전체 점검 종료 확정
  maintenance('MAINTENANCE');

  const ReportHubAlertReason(this.serverName);

  final String serverName;

  static ReportHubAlertReason? byServerName(String? value) {
    for (final item in values) {
      if (item.serverName == value) return item;
    }
    return null;
  }
}
