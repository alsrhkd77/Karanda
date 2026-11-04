/// Reporter Hub 제보 대상의 출현/지속 메커니즘. 서버 정책 API가 대상별로 내려준다.
enum ReportMechanism {
  /// 출현 타이밍은 서버 공통, 출현 채널은 랜덤(여러 채널 동시). 재출현 기준 = 회차 출현 시각.
  sharedSchedule('SHARED_SCHEDULE'),

  /// 채널별 독립. 재출현 기준 = 그 채널의 사망 시각 (마레타).
  channelRespawn('CHANNEL_RESPAWN'),

  /// 채널별 독립 버프. 다시 활성되면 지속 시간 초기화.
  buff('BUFF');

  const ReportMechanism(this.serverName);

  /// 서버(API·STOMP·FCM)에서 쓰는 이름
  final String serverName;

  static ReportMechanism? byServerName(String? value) {
    for (final item in values) {
      if (item.serverName == value) return item;
    }
    return null;
  }
}
