import 'package:kit/kit.dart' show AppLanguage;
import 'package:kit/kit_ui.dart' show AppStrings, AppStringsScope;
import 'package:material_ui/material_ui.dart';

part 'dayget_strings_zh.dart';
part 'dayget_strings_en.dart';
part 'dayget_strings_ja.dart';
part 'dayget_strings_zh_hant.dart';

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

  /// 同意文案必须点明具体接收方（服务商名）与发送内容类型，
  /// 不能只写泛称「AI 服务」。
  String consentMessageFor(String providerName);
  String get referenceMaterialLabel;
  String referenceMaterialDetail(String name, int charCount);
  String get removeReferenceMaterial;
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
  String get demoStripLabel;
  String get demoStripText;
  String get demoStripHighlight;
  String get demoStripQuestion;
  String get exampleAnswerMarkdown;
  String get exampleHighlightSentence;
  String get exampleQuestion;
  String get exampleAnswerShort;
  List<String> get emptyChatPresets;
  String get examplePresetsLabel;
  String get expandAction;
  String get collapseAction;
  String get answerDisclaimer;
  String get basisLabel;
  String get continueAsk;
  String get followUpHint;

  // 标注 / 选区菜单 / 详情
  String get menuAskAnnotation;
  String get highlightLabel;
  String get reselectOnDocumentNotice;
  String get batchAsking;

  /// 批问入口文案：N 为当前待问问题数（如「一起问这3个」），跟着增删实时变化。
  String batchAskTogether(int count);
  String get deleteAction;
  String get questionLabel;
  String get answerLabel;
  String get noQuestionYetLabel;
  String get noAnswerYetPrompt;
  String orphanSectionTitle(int count);
  String questionLine(String question);
  String answerLine(String answer);
  String get orphanCannotLocate;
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
  String get quoteExpandLabel;
  List<String> get composerQuickQuestions;

  // 文档消息
  String get importDocumentLabel;

  /// 附件待发送 + 文字为空直接发送时的默认问题（作为用户消息正文发给模型）。
  String get documentDefaultQuestion;
  String charCount(int count);

  // 标注清单页
  String get annotationListEmptyHint;
  String get noAnswerYet;
  String get unansweredLabel;
  String get unreadLabel;
  String get readLabel;
  String get swipeDeleteHint;
  String get deleteHintDismiss;
  String get reviewSummaryTitle;
  String get reviewTotalLabel;
  String get reviewAnsweredLabel;
  String reviewSummary(int total, int answered, int unanswered, int highlights);
  String get reviewOnlyUnanswered;
  String get reviewShowAll;
  String get reviewNoUnanswered;

  // 对话控制器系统消息 / 批问结果
  String get aiEmptyReply;
  String get aiErrorAuth;
  String get aiErrorRateLimit;
  String get aiErrorNetwork;
  String get aiErrorServer;
  String get aiErrorGeneric;
  String get stopGenerating;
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
  String aiConsentGivenFor(String providerName);
  String aiConsentNotGivenFor(String providerName);
  String get aiConsentDialogTitle;
  String get aiConsentRevoke;
  String get aiGoToSettings;
  String get aiSetupGuideTitle;
  String get aiSetupSteps;
  String aiKeySourceGuide(String providerName, String consoleHost);
  String get storageLoadFailed;
  String get aiBaseUrlTitle;
  String get aiBaseUrlNotSet;
  String get newConversationTitle;
  String get legacyConversationTitle;
  String get conversationListTitle;
  String get deleteAllData;
  String get deleteAllDataMessage;
  String get deleteAllDataDone;
  String get privacyPolicy;
  String get privacyPolicyPending;
  String get storageMemoryNotice;

  // 首页「继续学习」/ 侧栏对话历史 / 顶栏模型切换
  String get homeContinueTitle;
  String get newChatAction;
  String get homeEmptyGuide;
  String homeAnnotationCounts(int pending, int answered);
  String get sidebarNoConversations;
  String get pinConversation;
  String get unpinConversation;
  String get pinnedSectionTitle;
  String get recentSectionTitle;
  String get renameConversation;
  String get deleteConversationConfirmTitle;
  String get deleteConversationConfirmMessage;

  // 整答操作行（复制 / 重新生成 / 朗读）与提问编辑
  String get copyAnswerAction;
  String get copiedFeedback;
  String get regenerateAction;
  String get readAloudAction;
  String get stopAloudAction;
  String get speakingIndicator;
  String get ttsNothingToRead;
  String get ttsUnavailable;
  String get editQuestionAction;
  String get editQuestionHint;
  String get editCancelAction;
  String get editSaveAction;
  String get regenerateConfirmTitle;
  String regenerateConfirmMessage(int count);
  String get editConfirmTitle;
  String editConfirmMessage(int count);
  String get confirmEditAction;

  // 被截断回答上的标注快照
  String get detachedSourceMissing;
  // 播客（批 2：生成 + 播客库）
  String get homePodcastSubtitle;
  String get podcastLibraryTitle;
  String get podcastCreateAction;
  String get podcastGenerateTitle;
  String get podcastEmptyTitle;
  String get podcastEmptySubtitle;
  String podcastStorageUsage(int count, String size);
  String get podcastTopicLabel;
  String get podcastTopicHint;
  String get podcastTopicRequired;
  String get podcastDurationTitle;
  String get podcastDepthTitle;
  String podcastDurationMinutes(int minutes);
  String podcastDurationTag(int minutes, String expected);
  String get podcastDepthIntro;
  String get podcastDepthAdvanced;
  String podcastItemMeta(String? topic, String dateLabel, int sentences);
  String podcastDetailStats(String dateLabel, int sentences, int chars);
  String podcastTopicLine(String topic);
  String get podcastGenerateAction;
  String get podcastGeneratingTitle;
  String get podcastGeneratingHint;
  String get podcastErrorNotConfigured;
  String get podcastErrorNetwork;
  String get podcastErrorModel;
  String get podcastErrorModelAuth;
  String get podcastGeneratedNotice;
  String get podcastDeletedNotice;
  String get podcastEpisodeMissing;
  String get podcastDeleteConfirmTitle;
  String podcastDeleteConfirmMessage(String title);

  // 播客（批 3：播放页）
  String get podcastPlayAction;
  String get podcastPauseAction;
  String get podcastResumeAction;
  String get podcastPreviousSentence;
  String get podcastNextSentence;
  String get podcastRateLabel;
  String podcastSentenceCounter(int current, int total);
  String podcastPlaybackTime(String elapsed, String total);
  String podcastResumeFromSentence(int sentence);
  String podcastResumeHashMismatch(int sentence);
  String podcastResumeClamped(int sentence);
  String get podcastFinishedNotice;
  String get podcastAnnotateHint;
  String get podcastAndroidPauseNote;
  String get podcastNotReady;
  String get podcastProgressLabel;
  // 播客（批 4：Android 13+ 缺通知权限时的降级提示，只弹一次）
  String get podcastNotificationDeniedNotice;

}

