import 'package:kit/kit.dart' show AppLanguage;
import 'package:kit/kit_ui.dart' show AppStrings, AppStringsScope;
import 'package:material_ui/material_ui.dart';

part 'dayget_strings_en_ja.dart';

/// DayGet 自有文案 —— 按 `docs/I18N.md` 的 AppStrings 方案（ADR-0009）：
/// 抽象类每条文案一个抽象成员，漏翻译编译期就炸；每门语言一个 const 子类；
/// 入口（`DayGetAppShell` 的 `KitAppShell(appStrings: ...)`）注入，
/// 页面与组件用 `DayGetStrings.of(context)` 读取。
abstract class DayGetStrings extends AppStrings {
  const DayGetStrings();

  static DayGetStrings of(BuildContext context) =>
      AppStringsScope.of<DayGetStrings>(context);

  static DayGetStrings forLanguage(AppLanguage language) => switch (language) {
    AppLanguage.english => english,
    AppLanguage.traditionalChinese => traditionalChinese,
    AppLanguage.japanese => japanese,
    AppLanguage.system || AppLanguage.chinese => chinese,
  };

  static const DayGetStrings chinese = _ZhDayGetStrings();
  static const DayGetStrings traditionalChinese = _ZhHantDayGetStrings();
  static const DayGetStrings english = _EnDayGetStrings();
  static const DayGetStrings japanese = _JaDayGetStrings();

  // 导航外壳 / 侧边栏
  String get navHome;
  String get navChat;
  String get navAnnotations;
  String get navImport;
  String get navSettings;
  String get navGroupLearn;
  String get navGroupApp;
  String get sidebarTooltip;

  // 首页
  String get homeTagline;
  String get startChat;

  // 对话页
  String get consentTitle;
  String get consentMessage;
  String get consentAgree;
  String get consentDeny;
  String explainQuotePrompt(String quote);
  String askAboutQuote(String quote, String question);
  String get pickerUnavailable;
  String get pickerOpenFailed;
  String get micNotReady;
  String get chatTitle;
  String get importFileTooltip;
  String get importFileShort;
  String get annotationListTitle;
  String get composerPlaceholder;
  String get micDescription;
  String get emptyChatBusy;
  String get emptyChatTitle;
  String get emptyChatSubtitle;
  String get exampleReselectNotice;
  String get exampleAnswerLabel;
  String get exampleTapHint;
  String get exampleAnswerMarkdown;
  String get exampleHighlightSentence;
  String get exampleQuestion;
  String get exampleAnswerShort;
  List<String> get emptyChatPresets;
  String get examplePresetsLabel;

  // 标注 / 选区菜单 / 详情
  String get menuAskAnnotation;
  String get highlightLabel;
  String get reselectOnDocumentNotice;
  String get batchAsking;
  String batchAskButton(int count);
  String get deleteAction;
  String get questionLabel;
  String get answerLabel;
  String get pureHighlightNoQuestion;
  String get noAnswerYetPrompt;
  String orphanSectionTitle(int count);
  String questionLine(String question);
  String answerLine(String answer);
  String get orphanCannotLocate;
  String get batchQuestionTag;
  String get deleteAnnotationTitle;
  String get deleteAnnotationMessage;
  String get locateOriginal;
  String get retryAction;
  String get answerGenerating;
  String conversationSource(int seq);
  String get todayLabel;
  String get yesterdayLabel;

  // 提问框
  String get composerTitle;
  String get composerReselect;
  String get composerHint;
  String get composerContentDescription;
  String get composerCancel;
  String get composerHighlightOnly;
  String get composerSubmit;
  String get composerNeedQuestionHint;
  List<String> get composerQuickQuestions;

  // 文档消息
  String get importDocumentLabel;
  String charCount(int count);

  // 标注清单页
  String get annotationListEmptyHint;
  String get pureHighlightListLabel;
  String get noAnswerYet;

  // 对话控制器系统消息 / 批问结果
  String get aiEmptyReply;
  String get busyRetry;
  String get messageNotFound;
  String get messageNotAnnotatable;
  String get noAnnotationsToAsk;
  String get cancelled;
  String batchFailed(String errorMessage);
  String get batchParseFailed;
  String batchInfo(int answered, int missing, int extra);

  // 文件导入校验
  String importTruncatedNotice(int kept, int original);
  String get importNoExtension;
  String get importPdfUnsupported;
  String importUnsupportedFormat(String ext);
  String get importTooLarge;
  String get importNotUtf8;
  String get importEmpty;

  // 设置页 AI 分组
  String get aiSectionTitle;
  String get aiStatusTitle;
  String get aiStatusAvailable;
  String get aiStatusNotConfigured;
  String get aiStatusNotConsented;
  String get aiStatusUnavailable;
  String get aiStatusAvailableDetail;
  String get aiStatusNotConfiguredDetail;
  String get aiStatusNotConsentedDetail;
  String get aiStatusUnavailableDetail;
  String get aiProviderTitle;
  String get aiModelTitle;
  String get aiModelUnselected;
  String get aiModelCustom;
  String get aiModelHint;
  String get aiModelInputTitle;
  String get aiApiKeyTitle;
  String get aiApiKeyNotSet;
  String get aiApiKeyInputTitle;
  String get aiApiKeyHint;
  String get aiKeyEmptyNotSaved;
  String get aiKeySaved;
  String get aiKeySaveFailed;
  String get aiDesktopStorageNotice;
  String get aiClearKey;
  String get aiClearKeyTitle;
  String get aiClearKeyMessage;
  String get aiKeyCleared;
  String get aiConnectionTestTitle;
  String get aiTesting;
  String get aiTestSuccess;
  String get aiTestAuthFailed;
  String get aiTestNetwork;
  String get aiTestTimeout;
  String get aiTestServerError;
  String aiTestServerErrorCode(int code);
  String get aiTestInvalidConfig;
  String get aiConnectionSuccessMessage;
  String aiConnectionFailedMessage(String reason);
  String get aiNeedKeyFirst;
  String get aiNeedModelFirst;
  String get aiConsentRowTitle;
  String get aiConsentGiven;
  String get aiConsentNotGiven;
  String get aiConsentDialogTitle;
  String get aiConsentRevoke;
  String get aiGoToSettings;
}

class _ZhDayGetStrings extends DayGetStrings {
  const _ZhDayGetStrings();

  @override
  String get navHome => '首页';
  @override
  String get navChat => '对话';
  @override
  String get navAnnotations => '标注清单';
  @override
  String get navImport => '导入';
  @override
  String get navSettings => '设置';
  @override
  String get navGroupLearn => '学习';
  @override
  String get navGroupApp => '应用';
  @override
  String get sidebarTooltip => '侧边栏';

  @override
  String get homeTagline => '和 AI 一起学习';
  @override
  String get startChat => '开始对话';

  @override
  String get consentTitle => '使用 AI 前请确认';
  @override
  String get consentMessage =>
      '你在对话里输入的内容会发送给 AI 服务，用于生成回复。拒绝后仅 AI 对话不可用，本地记录照常保留。';
  @override
  String get consentAgree => '同意';
  @override
  String get consentDeny => '拒绝';
  @override
  String explainQuotePrompt(String quote) =>
      '请解释这句话的意思、原因或作用，补充原文没有的信息，不要复述原文：「$quote」';
  @override
  String askAboutQuote(String quote, String question) => '关于「$quote」：$question';
  @override
  String get pickerUnavailable => '当前环境不支持选择文件';
  @override
  String get pickerOpenFailed => '无法打开文件选择器，请稍后重试';
  @override
  String get micNotReady => '语音输入暂未接入';
  @override
  String get chatTitle => 'AI 对话';
  @override
  String get importFileTooltip => '导入文件';
  @override
  String get importFileShort => '导入';
  @override
  String get annotationListTitle => '标注清单';
  @override
  String get composerPlaceholder => '说点什么…';
  @override
  String get micDescription => '语音输入';
  @override
  String get emptyChatBusy => 'AI 正在思考…';
  @override
  String get emptyChatTitle => '划线提问';
  @override
  String get emptyChatSubtitle => '在 AI 的回答上划一句，追问看不懂的地方';
  @override
  String get exampleReselectNotice => '请在示例上重新划选要引用的句子';
  @override
  String get exampleAnswerLabel => '示例回答';
  @override
  String get exampleTapHint => '试试划一下上面高亮这句';
  @override
  String get exampleAnswerMarkdown =>
      '租房合同常约定：租期届满前 30 天未书面提出不续租的，自动续期一年。押金应在退租验收后 7 个工作日内退还。提前退租违约金一般不超过一个月租金；但房屋有漏水、甲醛超标等影响居住安全的问题时，租客可随时解约且无需付违约金。';
  @override
  String get exampleHighlightSentence =>
      '提前退租违约金一般不超过一个月租金；但房屋有漏水、甲醛超标等影响居住安全的问题时，租客可随时解约且无需付违约金。';
  @override
  String get exampleQuestion => '什么情况下退租可以不用付违约金？';
  @override
  String get exampleAnswerShort =>
      '原文只说「影响居住安全的问题」可不付违约金，没讲怎么认定。实务上通常要：已书面通知房东并给合理维修期；保留检测报告、照片或聊天记录等证据。小修小补一般不支持免除。';
  @override
  List<String> get emptyChatPresets => const [
    '复利和单利差在哪？',
    '尿酸偏高要紧吗？',
    '违约金条款怎么看？',
  ];
  @override
  String get examplePresetsLabel => '也可以直接问';

  @override
  String get menuAskAnnotation => '标注提问';
  @override
  String get highlightLabel => '高亮';
  @override
  String get reselectOnDocumentNotice => '请在原文上重新划选要引用的句子';
  @override
  String get batchAsking => '批问中…';
  @override
  String batchAskButton(int count) => '批问 $count 条';
  @override
  String get deleteAction => '删除';
  @override
  String get questionLabel => '问题';
  @override
  String get answerLabel => '回答';
  @override
  String get pureHighlightNoQuestion => '纯高亮（没有问题，不参与批问）';
  @override
  String get noAnswerYetPrompt => '还没有回答，点「批问」可一起问';
  @override
  String orphanSectionTitle(int count) => '未定位标注（$count）';
  @override
  String questionLine(String question) => '问题：$question';
  @override
  String answerLine(String answer) => '回答：$answer';
  @override
  String get orphanCannotLocate => '原文已变化，无法定位';
  @override
  String get batchQuestionTag => '问';
  @override
  String get deleteAnnotationTitle => '删除这条标注？';
  @override
  String get deleteAnnotationMessage => '删除后问题和回答会一并移除。';
  @override
  String get locateOriginal => '定位原文';
  @override
  String get retryAction => '重试';
  @override
  String get answerGenerating => '生成中…';
  @override
  String conversationSource(int seq) => '对话 #$seq';
  @override
  String get todayLabel => '今天';
  @override
  String get yesterdayLabel => '昨天';

  @override
  String get composerTitle => '标注提问';
  @override
  String get composerReselect => '重新划选';
  @override
  String get composerHint => '关于这句话，你想问什么？';
  @override
  String get composerContentDescription => '提问内容';
  @override
  String get composerCancel => '取消';
  @override
  String get composerHighlightOnly => '仅高亮';
  @override
  String get composerSubmit => '标注';
  @override
  String get composerNeedQuestionHint => '写下问题后点标注';
  @override
  List<String> get composerQuickQuestions => const ['解释一下', '举个例子', '为什么'];

  @override
  String get importDocumentLabel => '导入文档';
  @override
  String charCount(int count) => '$count 字';

  @override
  String get annotationListEmptyHint => '还没有标注：在 AI 回答上划一句试试';
  @override
  String get pureHighlightListLabel => '纯高亮（没有问题）';
  @override
  String get noAnswerYet => '还没有回答';

  @override
  String get aiEmptyReply => 'AI 没有返回内容，请重试';
  @override
  String get busyRetry => '当前正忙，请稍后再试';
  @override
  String get messageNotFound => '找不到这条消息';
  @override
  String get messageNotAnnotatable => '这条消息暂不可标注';
  @override
  String get noAnnotationsToAsk => '没有可批问的标注';
  @override
  String get cancelled => '已取消';
  @override
  String batchFailed(String errorMessage) =>
      '批问失败：$errorMessage（标注和问题已保留，可稍后重试）';
  @override
  String get batchParseFailed => '无法解析批问结果（标注和问题已保留，可稍后重试）';
  @override
  String batchInfo(int answered, int missing, int extra) {
    final buffer = StringBuffer('已回填 $answered 条');
    if (missing > 0) buffer.write('，缺少 $missing 条（已保留未回填）');
    if (extra > 0) buffer.write('，忽略多余 $extra 条');
    return buffer.toString();
  }

  @override
  String importTruncatedNotice(int kept, int original) =>
      '内容较长，已截取前 $kept 字（原文共 $original 字）';
  @override
  String get importNoExtension => '不支持的文件格式（缺少扩展名），目前仅支持 txt / md';
  @override
  String get importPdfUnsupported =>
      '暂不支持导入 PDF 文件：当前底座缺少 PDF 解析能力（已登记底座优化点），目前仅支持 txt / md';
  @override
  String importUnsupportedFormat(String ext) =>
      '不支持的文件格式：.$ext（目前仅支持 txt / md）';
  @override
  String get importTooLarge => '文件过大（上限 5 MB），未导入，请拆分后再试';
  @override
  String get importNotUtf8 => '无法读取文件内容：不是有效的 UTF-8 文本';
  @override
  String get importEmpty => '文件内容为空，未导入';

  // 设置页 AI 分组
  @override
  String get aiSectionTitle => 'AI';
  @override
  String get aiStatusTitle => 'AI 状态';
  @override
  String get aiStatusAvailable => '已配置可用';
  @override
  String get aiStatusNotConfigured => '未配置';
  @override
  String get aiStatusNotConsented => '未同意';
  @override
  String get aiStatusUnavailable => '不可用';
  @override
  String get aiStatusAvailableDetail => 'AI 已配置并已同意，可在对话中使用';
  @override
  String get aiStatusNotConfiguredDetail => '请填写 API Key 并选择模型';
  @override
  String get aiStatusNotConsentedDetail => '已配置完成，但尚未同意 AI 数据使用说明';
  @override
  String get aiStatusUnavailableDetail => 'AI 当前不可用，可在对话页查看具体原因';
  @override
  String get aiProviderTitle => '服务商';
  @override
  String get aiModelTitle => '模型';
  @override
  String get aiModelUnselected => '未选择';
  @override
  String get aiModelCustom => '自定义…';
  @override
  String get aiModelHint => '输入模型 ID，例如 gpt-5';
  @override
  String get aiModelInputTitle => '填写模型 ID';
  @override
  String get aiApiKeyTitle => 'API Key';
  @override
  String get aiApiKeyNotSet => '未设置';
  @override
  String get aiApiKeyInputTitle => '填写 API Key';
  @override
  String get aiApiKeyHint => '粘贴你的 API Key';
  @override
  String get aiKeyEmptyNotSaved => '未填写 API Key，未保存';
  @override
  String get aiKeySaved => 'API Key 已保存';
  @override
  String get aiKeySaveFailed => 'API Key 保存失败，请重试';
  @override
  String get aiDesktopStorageNotice =>
      '桌面端安全存储（Keychain / Keystore）尚未接入：API Key 仅暂存在本次会话内存，不写入磁盘。';
  @override
  String get aiClearKey => '清除 API Key';
  @override
  String get aiClearKeyTitle => '清除 API Key？';
  @override
  String get aiClearKeyMessage => '清除后 AI 状态将回到未配置，需要重新填写 API Key 才能对话。';
  @override
  String get aiKeyCleared => '已清除 API Key';
  @override
  String get aiConnectionTestTitle => '连接测试';
  @override
  String get aiTesting => '测试中…';
  @override
  String get aiTestSuccess => '连接成功';
  @override
  String get aiTestAuthFailed => '鉴权失败';
  @override
  String get aiTestNetwork => '网络错误';
  @override
  String get aiTestTimeout => '请求超时';
  @override
  String get aiTestServerError => '服务端错误';
  @override
  String aiTestServerErrorCode(int code) => '服务端错误（$code）';
  @override
  String get aiTestInvalidConfig => '配置不完整';
  @override
  String get aiConnectionSuccessMessage => '连接测试成功，AI 服务可访问';
  @override
  String aiConnectionFailedMessage(String reason) => '连接测试失败：$reason';
  @override
  String get aiNeedKeyFirst => '请先保存 API Key 再测试连接';
  @override
  String get aiNeedModelFirst => '请先选择模型再测试连接';
  @override
  String get aiConsentRowTitle => 'AI 数据使用同意';
  @override
  String get aiConsentGiven => '已同意';
  @override
  String get aiConsentNotGiven => '未同意';
  @override
  String get aiConsentDialogTitle => 'AI 数据使用说明';
  @override
  String get aiConsentRevoke => '撤回同意';
  @override
  String get aiGoToSettings => '去设置';
}

/// 繁中：继承简中，只覆盖用词差异。
class _ZhHantDayGetStrings extends _ZhDayGetStrings {
  const _ZhHantDayGetStrings();

  @override
  String get navHome => '首頁';
  @override
  String get navAnnotations => '標註清單';
  @override
  String get navImport => '匯入';
  @override
  String get navSettings => '設定';
  @override
  String get navGroupLearn => '學習';
  @override
  String get navGroupApp => '應用';
  @override
  String get sidebarTooltip => '側邊欄';
  @override
  String get homeTagline => '和 AI 一起學習';
  @override
  String get startChat => '開始對話';
  @override
  String get consentTitle => '使用 AI 前請確認';
  @override
  String get consentMessage =>
      '你在對話裡輸入的內容會發送給 AI 服務，用於生成回覆。拒絕後僅 AI 對話不可用，本地記錄照常保留。';
  @override
  String get consentAgree => '同意';
  @override
  String get consentDeny => '拒絕';
  @override
  String explainQuotePrompt(String quote) =>
      '請解釋這句話的意思、原因或作用，補充原文沒有的資訊，不要複述原文：「$quote」';
  @override
  String askAboutQuote(String quote, String question) => '關於「$quote」：$question';
  @override
  String get pickerUnavailable => '目前環境不支援選擇檔案';
  @override
  String get pickerOpenFailed => '無法開啟檔案選擇器，請稍後重試';
  @override
  String get micNotReady => '語音輸入尚未接入';
  @override
  String get chatTitle => 'AI 對話';
  @override
  String get importFileTooltip => '匯入檔案';
  @override
  String get importFileShort => '匯入';
  @override
  String get annotationListTitle => '標註清單';
  @override
  String get composerPlaceholder => '說點什麼…';
  @override
  String get micDescription => '語音輸入';
  @override
  String get emptyChatBusy => 'AI 正在思考…';
  @override
  String get emptyChatTitle => '劃線提問';
  @override
  String get emptyChatSubtitle => '在 AI 的回答上劃一句，追問看不懂的地方';
  @override
  String get exampleReselectNotice => '請在範例上重新劃選要引用的句子';
  @override
  String get exampleAnswerLabel => '範例回答';
  @override
  String get exampleTapHint => '試試劃一下上面高亮這句';
  @override
  String get exampleAnswerMarkdown =>
      '租房合約常約定：租期屆滿前 30 天未書面提出不續租的，自動續期一年。押金應在退租驗收後 7 個工作日內退還。提前退租違約金一般不超過一個月租金；但房屋有漏水、甲醛超標等影響居住安全的問題時，租客可隨時解約且無需付違約金。';
  @override
  String get exampleHighlightSentence =>
      '提前退租違約金一般不超過一個月租金；但房屋有漏水、甲醛超標等影響居住安全的問題時，租客可隨時解約且無需付違約金。';
  @override
  String get exampleQuestion => '什麼情況下退租可以不用付違約金？';
  @override
  String get exampleAnswerShort =>
      '原文只說「影響居住安全的問題」可不付違約金，沒講怎麼認定。實務上通常要：已書面通知房東並給合理維修期；保留檢測報告、照片或聊天紀錄等證據。小修小補一般不支援免除。';
  @override
  List<String> get emptyChatPresets => const [
    '複利和單利差在哪？',
    '尿酸偏高要緊嗎？',
    '違約金條款怎麼看？',
  ];
  @override
  String get examplePresetsLabel => '也可以直接問';
  @override
  String get menuAskAnnotation => '標註提問';
  @override
  String get highlightLabel => '高亮';
  @override
  String get reselectOnDocumentNotice => '請在原文上重新劃選要引用的句子';
  @override
  String get batchAsking => '批問中…';
  @override
  String batchAskButton(int count) => '批問 $count 條';
  @override
  String get deleteAction => '刪除';
  @override
  String get questionLabel => '問題';
  @override
  String get answerLabel => '回答';
  @override
  String get pureHighlightNoQuestion => '純高亮（沒有問題，不參與批問）';
  @override
  String get noAnswerYetPrompt => '還沒有回答，點「批問」可一起問';
  @override
  String orphanSectionTitle(int count) => '未定位標註（$count）';
  @override
  String questionLine(String question) => '問題：$question';
  @override
  String answerLine(String answer) => '回答：$answer';
  @override
  String get orphanCannotLocate => '原文已變化，無法定位';
  @override
  String get batchQuestionTag => '問';
  @override
  String get deleteAnnotationTitle => '刪除這條標註？';
  @override
  String get deleteAnnotationMessage => '刪除後問題和回答會一併移除。';
  @override
  String get locateOriginal => '定位原文';
  @override
  String get retryAction => '重試';
  @override
  String get answerGenerating => '生成中…';
  @override
  String conversationSource(int seq) => '對話 #$seq';
  @override
  String get todayLabel => '今天';
  @override
  String get yesterdayLabel => '昨天';
  @override
  String get composerTitle => '標註提問';
  @override
  String get composerReselect => '重新劃選';
  @override
  String get composerHint => '關於這句話，你想問什麼？';
  @override
  String get composerContentDescription => '提問內容';
  @override
  String get composerHighlightOnly => '僅高亮';
  @override
  String get composerSubmit => '標註';
  @override
  String get composerNeedQuestionHint => '寫下問題後點標註';
  @override
  List<String> get composerQuickQuestions => const ['解釋一下', '舉個例子', '為什麼'];
  @override
  String get importDocumentLabel => '匯入文件';
  @override
  String get annotationListEmptyHint => '還沒有標註：在 AI 回答上劃一句試試';
  @override
  String get pureHighlightListLabel => '純高亮（沒有問題）';
  @override
  String get noAnswerYet => '還沒有回答';
  @override
  String get aiEmptyReply => 'AI 沒有返回內容，請重試';
  @override
  String get busyRetry => '目前正忙，請稍後再試';
  @override
  String get messageNotAnnotatable => '這則訊息暫不可標註';
  @override
  String get noAnnotationsToAsk => '沒有可批問的標註';
  @override
  String batchFailed(String errorMessage) =>
      '批問失敗：$errorMessage（標註和問題已保留，可稍後重試）';
  @override
  String get batchParseFailed => '無法解析批問結果（標註和問題已保留，可稍後重試）';
  @override
  String importTruncatedNotice(int kept, int original) =>
      '內容較長，已截取前 $kept 字（原文共 $original 字）';
  @override
  String get importNoExtension => '不支援的檔案格式（缺少副檔名），目前僅支援 txt / md';
  @override
  String get importPdfUnsupported =>
      '暫不支援匯入 PDF 檔案：目前底座缺少 PDF 解析能力（已登記底座最佳化點），目前僅支援 txt / md';
  @override
  String importUnsupportedFormat(String ext) =>
      '不支援的檔案格式：.$ext（目前僅支援 txt / md）';
  @override
  String get importTooLarge => '檔案過大（上限 5 MB），未匯入，請拆分後再試';
  @override
  String get importNotUtf8 => '無法讀取檔案內容：不是有效的 UTF-8 文字';
  @override
  String get importEmpty => '檔案內容為空，未匯入';

  // 设置页 AI 分组
  @override
  String get aiStatusTitle => 'AI 狀態';
  @override
  String get aiStatusAvailable => '已設定可用';
  @override
  String get aiStatusNotConfigured => '未設定';
  @override
  String get aiStatusUnavailable => '不可用';
  @override
  String get aiStatusAvailableDetail => 'AI 已設定並已同意，可在對話中使用';
  @override
  String get aiStatusNotConfiguredDetail => '請填寫 API Key 並選擇模型';
  @override
  String get aiStatusNotConsentedDetail => '已設定完成，但尚未同意 AI 資料使用說明';
  @override
  String get aiStatusUnavailableDetail => 'AI 目前不可用，可在對話頁查看具體原因';
  @override
  String get aiProviderTitle => '服務商';
  @override
  String get aiModelTitle => '模型';
  @override
  String get aiModelUnselected => '未選擇';
  @override
  String get aiModelCustom => '自訂…';
  @override
  String get aiModelHint => '輸入模型 ID，例如 gpt-5';
  @override
  String get aiModelInputTitle => '填寫模型 ID';
  @override
  String get aiApiKeyTitle => 'API Key';
  @override
  String get aiApiKeyNotSet => '未設定';
  @override
  String get aiApiKeyInputTitle => '填寫 API Key';
  @override
  String get aiApiKeyHint => '貼上你的 API Key';
  @override
  String get aiKeyEmptyNotSaved => '未填寫 API Key，未儲存';
  @override
  String get aiKeySaved => 'API Key 已儲存';
  @override
  String get aiKeySaveFailed => 'API Key 儲存失敗，請重試';
  @override
  String get aiDesktopStorageNotice =>
      '桌面端安全儲存（Keychain / Keystore）尚未接入：API Key 僅暫存在本次工作階段記憶體，不寫入磁碟。';
  @override
  String get aiClearKey => '清除 API Key';
  @override
  String get aiClearKeyTitle => '清除 API Key？';
  @override
  String get aiClearKeyMessage => '清除後 AI 狀態將回到未設定，需要重新填寫 API Key 才能對話。';
  @override
  String get aiKeyCleared => '已清除 API Key';
  @override
  String get aiConnectionTestTitle => '連線測試';
  @override
  String get aiTesting => '測試中…';
  @override
  String get aiTestSuccess => '連線成功';
  @override
  String get aiTestAuthFailed => '驗證失敗';
  @override
  String get aiTestNetwork => '網路錯誤';
  @override
  String get aiTestTimeout => '請求逾時';
  @override
  String get aiTestServerError => '伺服器錯誤';
  @override
  String aiTestServerErrorCode(int code) => '伺服器錯誤（$code）';
  @override
  String get aiTestInvalidConfig => '設定不完整';
  @override
  String get aiConnectionSuccessMessage => '連線測試成功，AI 服務可連線';
  @override
  String aiConnectionFailedMessage(String reason) => '連線測試失敗：$reason';
  @override
  String get aiNeedKeyFirst => '請先儲存 API Key 再測試連線';
  @override
  String get aiNeedModelFirst => '請先選擇模型再測試連線';
  @override
  String get aiConsentRowTitle => 'AI 資料使用同意';
  @override
  String get aiConsentGiven => '已同意';
  @override
  String get aiConsentNotGiven => '未同意';
  @override
  String get aiConsentDialogTitle => 'AI 資料使用說明';
  @override
  String get aiConsentRevoke => '撤回同意';
  @override
  String get aiGoToSettings => '前往設定';
}
