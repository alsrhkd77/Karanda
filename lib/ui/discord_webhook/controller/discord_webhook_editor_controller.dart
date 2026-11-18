import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:karanda/enums/bdo_news_category.dart';
import 'package:karanda/enums/bdo_region.dart';
import 'package:karanda/enums/discord_webhook_result_kind.dart';
import 'package:karanda/model/discord_webhook.dart';
import 'package:karanda/service/discord_webhook_service.dart';
import 'package:karanda/utils/discord_webhook_url.dart';

/// 입력한 웹훅 주소의 문제
enum DiscordWebhookUrlIssue { invalid, invite, duplicate }

/// 웹훅 추가(단계형)·편집 화면 상태.
///
/// 추가와 주소 바꾸기는 새 주소로 테스트 전송이 성공해야 저장할 수 있다.
class DiscordWebhookEditorController extends ChangeNotifier {
  final DiscordWebhookService _service;

  /// 편집할 웹훅 id. null이면 추가
  final String? webhookId;

  final TextEditingController urlController = TextEditingController();
  final TextEditingController nameController = TextEditingController();

  bool _loading = true;
  DiscordWebhook? _webhook;

  DiscordWebhookUrl? _parsed;
  DiscordWebhookUrlIssue? _urlIssue;
  String? _duplicateName;

  bool _testing = false;
  DiscordWebhookResultKind? _testResult;
  DateTime? _testedAt;

  /// 편집 화면에서 주소 바꾸기 입력 중
  bool _changingUrl = false;

  Set<BdoNewsCategory> _categories = {...BdoNewsCategory.values};
  BdoNewsCategory _previewCategory = BdoNewsCategory.notice;
  bool _saving = false;

  DiscordWebhookEditorController({
    required DiscordWebhookService service,
    this.webhookId,
    bool changeUrl = false,
  }) : _service = service {
    nameController.addListener(notifyListeners);
    _init(changeUrl);
  }

  Future<void> _init(bool changeUrl) async {
    await _service.ready;
    if (webhookId != null) {
      _webhook = _service.find(webhookId!);
      if (_webhook != null) {
        nameController.text = _webhook!.name;
        _categories = {..._webhook!.newsCategories};
        _previewCategory = _orderedCategories.first;
        _changingUrl = changeUrl || _webhook!.invalidated;
      }
    }
    _loading = false;
    notifyListeners();
  }

  // ---------------------------------------------------------------- 상태

  bool get loading => _loading;

  bool get isAdd => webhookId == null;

  /// 편집하려는 웹훅이 없음 (삭제됨 등)
  bool get notFound => !isAdd && !_loading && _webhook == null;

  DiscordWebhook? get webhook => _webhook;

  bool get changingUrl => _changingUrl;

  bool get urlEntered => urlController.text.trim().isNotEmpty;

  /// 형식이 맞는 주소가 들어왔는지 (추가 1단계 완료 표시)
  bool get urlFormatValid => _parsed != null;

  /// 입력한 주소의 가린 표시 (형식이 맞을 때만)
  String? get inputMaskedUrl => _parsed == null ? null : DiscordWebhookUrl.mask(_parsed!.id);

  DiscordWebhookUrlIssue? get urlIssue => _urlIssue;

  String? get duplicateName => _duplicateName;

  bool get testing => _testing;

  DiscordWebhookResultKind? get testResult => _testResult;

  bool get testSucceeded => _testResult == DiscordWebhookResultKind.success;

  DateTime? get testedAt => _testedAt;

  bool get canTest => _parsed != null && _urlIssue == null && !_testing;

  Set<BdoNewsCategory> get categories => _categories;

  bool get categoriesEmpty => _categories.isEmpty;

  bool get saving => _saving;

  BDORegion get appRegion => _service.appRegion;

  /// 추가 화면 Stepper의 현재 단계 (0단계는 안내라 현재 단계가 되지 않는다)
  int get currentStep => testSucceeded ? 2 : 1;

  bool get canSave {
    if (_saving || _categories.isEmpty) return false;
    if (isAdd || _changingUrl) return testSucceeded;
    return true;
  }

  /// 미리보기 이름 (입력한 이름, 없으면 기본 이름)
  String get displayName {
    final name = nameController.text.trim();
    if (name.isNotEmpty) return name;
    final id = _parsed?.id ?? _webhook?.id;
    return id == null
        ? "discordWebhook.previewName".tr()
        : "discordWebhook.defaultName".tr(args: [DiscordWebhook.fallbackNameSuffix(id)]);
  }

  /// 미리보기에서 고를 수 있는 카테고리 (고른 카테고리, 아직 안 골랐으면 전체)
  List<BdoNewsCategory> get previewCategories => _orderedCategories;

  BdoNewsCategory get previewCategory =>
      _orderedCategories.contains(_previewCategory) ? _previewCategory : _orderedCategories.first;

  List<BdoNewsCategory> get _orderedCategories {
    final showAll = (isAdd && !testSucceeded) || _categories.isEmpty;
    return [
      for (final category in BdoNewsCategory.values)
        if (showAll || _categories.contains(category)) category,
    ];
  }

  // ---------------------------------------------------------------- 주소 입력

  void onUrlChanged(String value) {
    _parsed = DiscordWebhookUrl.tryParse(value);
    _duplicateName = null;
    if (value.trim().isEmpty) {
      _urlIssue = null;
    } else if (_parsed == null) {
      _urlIssue = DiscordWebhookUrl.looksLikeInvite(value)
          ? DiscordWebhookUrlIssue.invite
          : DiscordWebhookUrlIssue.invalid;
    } else {
      final existing = _service.find(_parsed!.id);
      if (existing != null && existing.id != webhookId) {
        _urlIssue = DiscordWebhookUrlIssue.duplicate;
        _duplicateName = existing.name;
      } else {
        _urlIssue = null;
      }
    }
    // 주소가 바뀌면 이전 테스트 결과는 쓰지 않는다
    _testResult = null;
    _testedAt = null;
    notifyListeners();
  }

  Future<void> pasteUrl() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim();
    if (text == null || text.isEmpty) return;
    urlController.text = text;
    onUrlChanged(text);
  }

  void clearUrl() {
    urlController.clear();
    onUrlChanged("");
  }

  /// 추가 2단계로 돌아가 주소를 바꾼다
  void backToUrl() {
    _testResult = null;
    _testedAt = null;
    notifyListeners();
  }

  void startChangingUrl() {
    _changingUrl = true;
    urlController.clear();
    onUrlChanged("");
  }

  void cancelChangingUrl() {
    _changingUrl = false;
    urlController.clear();
    onUrlChanged("");
  }

  /// 입력한 주소로 테스트 전송. 추가 화면에서 처음 성공하면 Discord 웹훅 이름을 이름 기본값으로 채운다
  Future<DiscordWebhookResultKind?> sendTest() async {
    final url = _parsed;
    if (url == null || !canTest) return null;
    _testing = true;
    notifyListeners();
    final result = await _service.sendTest(url);
    // 기다리는 동안 주소를 바꿨으면 결과를 버린다
    if (!identical(url, _parsed)) {
      _testing = false;
      notifyListeners();
      return null;
    }
    if (result == DiscordWebhookResultKind.success &&
        isAdd &&
        nameController.text.trim().isEmpty) {
      final name = await _service.fetchName(url);
      if (identical(url, _parsed) && nameController.text.trim().isEmpty) {
        nameController.text = name ??
            "discordWebhook.defaultName".tr(args: [DiscordWebhook.fallbackNameSuffix(url.id)]);
      }
    }
    _testing = false;
    _testResult = result;
    _testedAt = DateTime.now();
    notifyListeners();
    return result;
  }

  /// 저장된 웹훅으로 테스트 전송 (편집 화면, 주소를 바꾸지 않을 때)
  Future<DiscordWebhookResultKind?> sendTestToSaved() async {
    if (_webhook == null || _testing) return null;
    _testing = true;
    notifyListeners();
    final result = await _service.sendTestTo(_webhook!.id);
    _webhook = _service.find(_webhook!.id);
    _testing = false;
    notifyListeners();
    return result;
  }

  // ---------------------------------------------------------------- 이름 · 카테고리

  void setCategory(BdoNewsCategory category, bool selected) {
    _categories = {..._categories};
    selected ? _categories.add(category) : _categories.remove(category);
    if (selected) _previewCategory = category;
    notifyListeners();
  }

  void setPreviewCategory(BdoNewsCategory value) {
    _previewCategory = value;
    notifyListeners();
  }

  // ---------------------------------------------------------------- 저장 · 삭제

  /// 저장 성공 여부
  Future<bool> save() async {
    if (!canSave) return false;
    _saving = true;
    notifyListeners();
    try {
      final name = nameController.text.trim().isEmpty ? displayName : nameController.text.trim();
      if (isAdd) {
        await _service.add(url: _parsed!, name: name, newsCategories: {..._categories});
      } else {
        var id = _webhook!.id;
        if (_changingUrl) {
          await _service.replaceUrl(id, _parsed!);
          id = _parsed!.id;
        }
        await _service.updateSettings(id, name: name, newsCategories: {..._categories});
      }
      return true;
    } on StateError {
      // 그 사이 같은 웹훅이 등록됐거나 개수가 찼다
      return false;
    } finally {
      _saving = false;
      notifyListeners();
    }
  }

  Future<void> delete() async {
    if (_webhook == null) return;
    await _service.delete(_webhook!.id);
  }

  /// 비동기 작업이 화면을 닫은 뒤 끝나도 알리지 않는다
  bool _disposed = false;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    nameController.removeListener(notifyListeners);
    urlController.dispose();
    nameController.dispose();
    super.dispose();
  }
}
