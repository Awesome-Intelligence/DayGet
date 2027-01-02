part of 'dayget_strings.dart';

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
  String consentMessageFor(String providerName) =>
      '你輸入的問題、劃選的句子和匯入的文本會發送給 $providerName，用於生成回覆。'
      '拒絕後僅 AI 對話不可用，本地記錄照常保留；切換服務商後會重新徵求同意。';
  @override
  String get referenceMaterialLabel => '參考資料';
  @override
  String referenceMaterialDetail(String name, int charCount) =>
      '$name · $charCount 字';
  @override
  String get removeReferenceMaterial => '移除參考資料';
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
  String get composerPlaceholder => '問點什麼，或者劃一句試試';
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
  String get demoStripLabel => '範例 · 劃線就能問';
  @override
  String get demoStripText => '植物用光能合成有機物，把光能變成化學能。';
  @override
  String get demoStripHighlight => '把光能變成化學能';
  @override
  String get demoStripQuestion => '這裡說的化學能是什麼？';
  @override
  String get exampleAnswerMarkdown =>
      '租房合約常約定：租期屆滿前 30 天未書面提出不續租的，自動續期一年。提前退租違約金一般不超過一個月租金；但房屋有漏水、甲醛超標等影響居住安全的問題時，租客可隨時解約且無需付違約金。';
  @override
  String get exampleHighlightSentence =>
      '提前退租違約金一般不超過一個月租金；但房屋有漏水、甲醛超標等影響居住安全的問題時，租客可隨時解約且無需付違約金。';
  @override
  String get exampleQuestion => '什麼情況下退租可以不用付違約金？';
  @override
  String get exampleAnswerShort =>
      '原文只提到「影響居住安全的問題」可不付違約金，沒說明怎麼認定。實務中通常需要：書面通知房東並給合理維修期，保留檢測報告、照片或聊天紀錄等證據；小修小補一般較難主張免除。';
  @override
  List<String> get emptyChatPresets => const [
    '勞動合約試用期？',
    '社保斷繳有影響嗎？',
    '天空為什麼是藍的？',
  ];
  @override
  String get examplePresetsLabel => '也可以直接問';
  @override
  String get expandAction => '展開';
  @override
  String get collapseAction => '收起';
  @override
  String get answerDisclaimer => '僅供參考，不構成專業意見';
  @override
  String get basisLabel => '依據';
  @override
  String get continueAsk => '繼續問這句';
  @override
  String get followUpHint => '就這句話繼續追問…';
  @override
  String get menuAskAnnotation => '標註提問';
  @override
  String get highlightLabel => '高亮';
  @override
  String get reselectOnDocumentNotice => '請在原文上重新劃選要引用的句子';
  @override
  String get batchAsking => '正在一起回答…';
  @override
  String batchAskTogether(int count) => '一起問這$count個';
  @override
  String get deleteAction => '刪除';
  @override
  String get questionLabel => '問題';
  @override
  String get answerLabel => '回答';
  @override
  String get noQuestionYetLabel => '還沒問過';
  @override
  String get noAnswerYetPrompt => '還沒回答，可在下方一起提問';
  @override
  String orphanSectionTitle(int count) => '找不到原文的標註（$count）';
  @override
  String questionLine(String question) => '問題：$question';
  @override
  String answerLine(String answer) => '回答：$answer';
  @override
  String get orphanCannotLocate => '原文已變化，無法定位';
  @override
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
  String get quoteExpandLabel => '展開完整引用';
  @override
  List<String> get composerQuickQuestions => const ['解釋一下', '舉個例子', '為什麼'];
  @override
  String get importDocumentLabel => '匯入文件';
  @override
  String get documentDefaultQuestion => '請總結這份資料的主要內容';
  @override
  String get annotationListEmptyHint => '還沒有標註：在 AI 回答上劃一句試試';
  @override
  String get noAnswerYet => '還沒回答';
  @override
  String get unansweredLabel => '還沒答';
  @override
  String get unreadLabel => '未讀';
  @override
  String get readLabel => '已讀';
  @override
  String get swipeDeleteHint => '左滑標註可刪除';
  @override
  String get deleteHintDismiss => '知道了';
  @override
  String get reviewSummaryTitle => '複習小結';
  @override
  String get reviewTotalLabel => '全部';
  @override
  String get reviewAnsweredLabel => '已回答';
  @override
  String reviewSummary(
    int total,
    int answered,
    int unanswered,
    int highlights,
  ) => '共 $total 條標註：$answered 條已回答 · $unanswered 條還沒答 · $highlights 條還沒問過';
  @override
  String get reviewOnlyUnanswered => '只看還沒答';
  @override
  String get reviewShowAll => '顯示全部';
  @override
  String get reviewNoUnanswered => '所有標註都回答過了';
  @override
  String get aiEmptyReply => 'AI 沒有返回內容，請重試';
  @override
  String get aiErrorAuth => 'API Key 無效或沒有權限，請到設定檢查後重試';
  @override
  String get aiErrorRateLimit => '請求太頻繁或額度不足，請稍後再試';
  @override
  String get aiErrorNetwork => '網路連線失敗，請檢查網路後重試';
  @override
  String get aiErrorServer => 'AI 服務暫時不可用，請稍後再試';
  @override
  String get aiErrorGeneric => '發送失敗，請重試';
  @override
  String get stopGenerating => '停止生成';
  @override
  String get busyRetry => '目前正忙，請稍後再試';
  @override
  String get messageNotAnnotatable => '這則訊息不能劃線提問';
  @override
  String get noAnnotationsToAsk => '還沒有帶問題的標註';
  @override
  String batchFailed(String errorMessage) =>
      '一起回答失敗：$errorMessage（標註和問題已保留，可稍後重試）';
  @override
  String get batchParseFailed => '無法解析一起回答的結果（標註和問題已保留，可稍後重試）';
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
  String aiConsentGivenFor(String providerName) => '$providerName · 已同意';
  @override
  String aiConsentNotGivenFor(String providerName) => '$providerName · 未同意';
  @override
  String get aiConsentDialogTitle => 'AI 資料使用說明';
  @override
  String get aiConsentRevoke => '撤回同意';
  @override
  String get aiGoToSettings => '前往設定';
  @override
  String get aiSetupGuideTitle => '首次設定 AI';
  @override
  String get aiSetupSteps => '三步完成：① 選擇服務商 ② 貼上該服務商的 API Key ③ 點「連線測試」確認可用。';
  @override
  String aiKeySourceGuide(String providerName, String consoleHost) =>
      '還沒有 $providerName 的 API Key？到官方控制台 $consoleHost 登入後建立，再貼到上方。Key 只保存在本機安全儲存，不會上傳到我們的伺服器。';
  @override
  String get storageLoadFailed => '歷史記錄讀取失敗，原檔案未被覆蓋；新對話仍可正常使用。如需恢復，請聯絡支援並保留應用資料。';
  @override
  String get storageMemoryNotice => '目前無法存取本機儲存，本次記錄不會保存，重新啟動應用後將遺失。';
  @override
  String get aiBaseUrlTitle => '端點地址';
  @override
  String get aiBaseUrlNotSet => '未填寫';
  @override
  String get newConversationTitle => '新對話';
  @override
  String get legacyConversationTitle => '歷史對話';
  @override
  String get conversationListTitle => '對話列表';
  @override
  String get deleteAllData => '刪除全部本機資料';
  @override
  String get deleteAllDataMessage => '將刪除全部對話、標註與參考資料，不可恢復。AI 設定與 API Key 不受影響。';
  @override
  String get deleteAllDataDone => '本機資料已刪除';
  @override
  String get privacyPolicy => '隱私政策';
  @override
  String get privacyPolicyPending => '隱私政策頁面即將上線';

  @override
  String get homeContinueTitle => '繼續學習';
  @override
  String get newChatAction => '新增對話';
  @override
  String get homeEmptyGuide => '還沒有對話，從下面選個問題開始，或新增一個對話。';
  @override
  String homeAnnotationCounts(int pending, int answered) =>
      '還沒答 $pending · 已回答 $answered';
  @override
  String get sidebarNoConversations => '還沒有對話';
  @override
  String get pinConversation => '釘選';
  @override
  String get pinnedSectionTitle => '釘選';
  @override
  String get recentSectionTitle => '最近';
  @override
  String get unpinConversation => '取消釘選';
  @override
  String get renameConversation => '重新命名';
  @override
  String get deleteConversationConfirmTitle => '刪除這個對話？';
  @override
  String get deleteConversationConfirmMessage =>
      '將刪除此對話的全部訊息、標註與參考資料，不可復原。';

  @override
  String get copyAnswerAction => '複製整答';
  @override
  String get copiedFeedback => '已複製';
  @override
  String get regenerateAction => '重新產生';
  @override
  String get readAloudAction => '朗讀';
  @override
  String get stopAloudAction => '停止朗讀';
  @override
  String get speakingIndicator => '朗讀中…';
  @override
  String get ttsNothingToRead => '這則回答沒有可朗讀的文字';
  @override
  String get ttsUnavailable => '目前裝置不支援系統朗讀';
  @override
  String get editQuestionAction => '編輯提問';
  @override
  String get editQuestionHint => '修改你的提問';
  @override
  String get editCancelAction => '取消';
  @override
  String get editSaveAction => '改好，重新回答';
  @override
  String get regenerateConfirmTitle => '重新產生這則回答？';
  @override
  String regenerateConfirmMessage(int count) =>
      '新回答會替換這則回答及其後的 $count 則訊息，原回答與後續內容會被刪除。此操作無法復原。';
  @override
  String get editConfirmTitle => '改好，重新回答？';
  @override
  String editConfirmMessage(int count) =>
      '將刪除此提問之後的 $count 則訊息（包含原回答）。新回答會替換原回答及後續內容，此操作無法復原。';
  @override
  String get confirmEditAction => '刪除並重答';
  @override
  String get detachedSourceMissing => '來源回答已刪除';
  // 播客（批 2：生成 + 播客庫）
  @override
  String get homePodcastSubtitle => '輸入主題，生成可聽的口播稿';
  @override
  String get podcastLibraryTitle => '播客';
  @override
  String get podcastCreateAction => '生成播客';
  @override
  String get podcastGenerateTitle => '生成播客';
  @override
  String get podcastEmptyTitle => '還沒有播客';
  @override
  String get podcastEmptySubtitle => '輸入一個主題，讓 AI 寫成可直接朗讀的口播稿。';
  @override
  String podcastStorageUsage(int count, String size) => '共 $count 期 · 佔用 $size';
  @override
  String get podcastTopicLabel => '主題';
  @override
  String get podcastTopicHint => '例如：為什麼天空是藍的';
  @override
  String get podcastTopicRequired => '請先填寫主題';
  @override
  String get podcastDurationTitle => '時長';
  @override
  String get podcastDepthTitle => '深度';
  @override
  String podcastDurationMinutes(int minutes) => '$minutes 分鐘';
  @override
  String podcastDurationTag(int minutes, String expected) =>
      '$minutes 分鐘 · 預計 $expected';
  @override
  String get podcastDepthIntro => '入門';
  @override
  String get podcastDepthAdvanced => '進階';
  @override
  String podcastItemMeta(String? topic, String dateLabel, int sentences) {
    final parts = <String>[
      if (topic != null && topic.trim().isNotEmpty) topic,
      dateLabel,
      '$sentences 句',
    ];
    return parts.join(' · ');
  }
  @override
  String podcastDetailStats(String dateLabel, int sentences, int chars) =>
      '$dateLabel · $sentences 句 · $chars 字';
  @override
  String podcastTopicLine(String topic) => '主題：$topic';
  @override
  String get podcastGenerateAction => '生成腳本';
  @override
  String get podcastGeneratingTitle => '正在生成腳本…';
  @override
  String get podcastGeneratingHint =>
      '正在按所選時長和深度寫口播稿，通常需要幾十秒。可以先離開，完成後會出現在播客庫。';
  @override
  String get podcastErrorNotConfigured => '還沒有完成 AI 設定或同意，請先到設定檢查後再試';
  @override
  String get podcastErrorNetwork => '網路連線失敗，請檢查網路後重試';
  @override
  String get podcastErrorModel => '模型生成失敗，請稍後重試';
  @override
  String get podcastErrorModelAuth => 'API Key 無效或沒有權限，請到設定檢查後重試';
  @override
  String get podcastGeneratedNotice => '已生成並儲存到播客庫';
  @override
  String get podcastDeletedNotice => '已刪除這期播客';
  @override
  String get podcastEpisodeMissing => '這期播客已刪除或不存在';
  @override
  String get podcastDeleteConfirmTitle => '刪除這期播客？';
  @override
  String podcastDeleteConfirmMessage(String title) =>
      '《$title》將從播客庫中移除，無法復原。';

  // 播客（批 3：播放頁）
  @override
  String get podcastPlayAction => '播放';
  @override
  String get podcastPauseAction => '暫停';
  @override
  String get podcastResumeAction => '繼續';
  @override
  String get podcastPreviousSentence => '上一句';
  @override
  String get podcastNextSentence => '下一句';
  @override
  String get podcastRateLabel => '倍速';
  @override
  String podcastSentenceCounter(int current, int total) => '第 $current / $total 句';
  @override
  String podcastPlaybackTime(String elapsed, String total) =>
      '預計已播 $elapsed / 共 $total';
  @override
  String podcastResumeFromSentence(int sentence) => '從第 $sentence 句繼續';
  @override
  String podcastResumeHashMismatch(int sentence) =>
      '文稿有變化，已從第 $sentence 句（所在段落開頭）繼續';
  @override
  String podcastResumeClamped(int sentence) => '上次進度超出範圍，已定位到第 $sentence 句';
  @override
  String get podcastFinishedNotice => '已播完，進度已清除';
  @override
  String get podcastAnnotateHint => '長按或拖選文稿可標註、提問';
  @override
  String get podcastAndroidPauseNote =>
      '目前系統的朗讀不支援句中暫停：暫停後再播放會從本句開頭重讀';
  @override
  String get podcastNotReady => '這期播客還沒準備好，完整生成後才能播放';
  @override
  String get podcastProgressLabel => '播放進度';
  @override
  String get podcastNotificationDeniedNotice =>
      '未開啟通知權限：播放不受影響，媒體控制可能不會顯示在通知列或鎖定畫面';

}
