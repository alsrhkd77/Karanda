/// 제보자 팔로우/차단. 지역 단위이며 한 제보자에 대해 둘 중 하나만 가진다.
enum ReportHubRelationType {
  follow('FOLLOW'),
  block('BLOCK');

  const ReportHubRelationType(this.serverName);

  final String serverName;

  static ReportHubRelationType? byServerName(String? value) {
    for (final item in values) {
      if (item.serverName == value) return item;
    }
    return null;
  }
}
