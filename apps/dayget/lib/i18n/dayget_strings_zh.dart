part of 'dayget_strings.dart';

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
  String consentMessageFor(String providerName) =>
      '你输入的问题、划选的句子和导入的文本会发送给 $providerName，用于生成回复。'
      '拒绝后仅 AI 对话不可用，本地记录照常保留；切换服务商后会重新征求同意。';
  @override
  String get referenceMaterialLabel => '参考资料';
  @override
  String referenceMaterialDetail(String name, int charCount) =>
      '$name · $charCount 字';
  @override
  String get removeReferenceMaterial => '移除参考资料';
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
  String get composerPlaceholder => '问点什么，或者划一句试试';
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
  String get demoStripLabel => '示例 · 划线就能问';
  @override
  String get demoStripText => '植物用光能合成有机物，把光能变成化学能。';
  @override
  String get demoStripHighlight => '把光能变成化学能';
  @override
  String get demoStripQuestion => '这里说的化学能是什么？';
  @override
  String get exampleAnswerMarkdown =>
      '租房合同常约定：租期届满前 30 天未书面提出不续租的，自动续期一年。提前退租违约金一般不超过一个月租金；但房屋有漏水、甲醛超标等影响居住安全的问题时，租客可随时解约且无需付违约金。';
  @override
  String get exampleHighlightSentence =>
      '提前退租违约金一般不超过一个月租金；但房屋有漏水、甲醛超标等影响居住安全的问题时，租客可随时解约且无需付违约金。';
  @override
  String get exampleQuestion => '什么情况下退租可以不用付违约金？';
  @override
  String get exampleAnswerShort =>
      '原文只提到「影响居住安全的问题」可不付违约金，没说明怎么认定。实务中通常需要：书面通知房东并给合理维修期，保留检测报告、照片或聊天记录等证据；小修小补一般较难主张免除。';
  @override
  List<String> get emptyChatPresets => const [
    '劳动合同试用期？',
    '社保断缴有影响吗？',
    '天空为什么是蓝的？',
  ];
  @override
  String get examplePresetsLabel => '也可以直接问';
  @override
  String get expandAction => '展开';
  @override
  String get collapseAction => '收起';
  @override
  String get answerDisclaimer => '仅供参考，不构成专业意见';
  @override
  String get basisLabel => '依据';
  @override
  String get continueAsk => '继续问这句';
  @override
  String get followUpHint => '就这句话继续追问…';

  @override
  String get menuAskAnnotation => '标注提问';
  @override
  String get highlightLabel => '高亮';
  @override
  String get reselectOnDocumentNotice => '请在原文上重新划选要引用的句子';
  @override
  String get batchAsking => '正在一起回答…';
  @override
  String batchAskTogether(int count) => '一起问这$count个';
  @override
  String get deleteAction => '删除';
  @override
  String get questionLabel => '问题';
  @override
  String get answerLabel => '回答';
  @override
  String get noQuestionYetLabel => '还没问过';
  @override
  String get noAnswerYetPrompt => '还没回答，可在下方一起提问';
  @override
  String orphanSectionTitle(int count) => '找不到原文的标注（$count）';
  @override
  String questionLine(String question) => '问题：$question';
  @override
  String answerLine(String answer) => '回答：$answer';
  @override
  String get orphanCannotLocate => '原文已变化，无法定位';
  @override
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
  String get quoteExpandLabel => '展开完整引用';
  @override
  List<String> get composerQuickQuestions => const ['解释一下', '举个例子', '为什么'];

  @override
  String get importDocumentLabel => '导入文档';
  @override
  String get documentDefaultQuestion => '请总结这份资料的主要内容';
  @override
  String charCount(int count) => '$count 字';

  @override
  String get annotationListEmptyHint => '还没有标注：在 AI 回答上划一句试试';
  @override
  String get noAnswerYet => '还没回答';
  @override
  String get unansweredLabel => '还没答';
  @override
  String get unreadLabel => '未读';
  @override
  String get readLabel => '已读';
  @override
  String get swipeDeleteHint => '左滑标注可删除';
  @override
  String get deleteHintDismiss => '知道了';
  @override
  String get reviewSummaryTitle => '复习小结';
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
  ) => '共 $total 条标注：$answered 条已回答 · $unanswered 条还没答 · $highlights 条还没问过';
  @override
  String get reviewOnlyUnanswered => '只看还没答';
  @override
  String get reviewShowAll => '显示全部';
  @override
  String get reviewNoUnanswered => '所有标注都回答过了';

  @override
  String get aiEmptyReply => 'AI 没有返回内容，请重试';
  @override
  String get aiErrorAuth => 'API Key 无效或没有权限，请到设置检查后重试';
  @override
  String get aiErrorRateLimit => '请求太频繁或额度不足，请稍后再试';
  @override
  String get aiErrorNetwork => '网络连接失败，请检查网络后重试';
  @override
  String get aiErrorServer => 'AI 服务暂时不可用，请稍后再试';
  @override
  String get aiErrorGeneric => '发送失败，请重试';
  @override
  String get stopGenerating => '停止生成';
  @override
  String get busyRetry => '当前正忙，请稍后再试';
  @override
  String get messageNotFound => '找不到这条消息';
  @override
  String get messageNotAnnotatable => '这条消息不能划线提问';
  @override
  String get noAnnotationsToAsk => '还没有带问题的标注';
  @override
  String get cancelled => '已取消';
  @override
  String batchFailed(String errorMessage) =>
      '一起回答失败：$errorMessage（标注和问题已保留，可稍后重试）';
  @override
  String get batchParseFailed => '无法解析一起回答的结果（标注和问题已保留，可稍后重试）';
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
  String aiConsentGivenFor(String providerName) => '$providerName · 已同意';
  @override
  String aiConsentNotGivenFor(String providerName) => '$providerName · 未同意';
  @override
  String get aiConsentDialogTitle => 'AI 数据使用说明';
  @override
  String get aiConsentRevoke => '撤回同意';
  @override
  String get aiGoToSettings => '去设置';
  @override
  String get aiSetupGuideTitle => '首次配置 AI';
  @override
  String get aiSetupSteps => '三步完成：① 选择服务商 ② 粘贴该服务商的 API Key ③ 点「连接测试」确认可用。';
  @override
  String aiKeySourceGuide(String providerName, String consoleHost) =>
      '还没有 $providerName 的 API Key？到官方控制台 $consoleHost 登录后创建，再粘贴到上方。Key 只保存在本机安全存储，不会上传到我们的服务器。';
  @override
  String get storageLoadFailed => '历史记录读取失败，原文件未被覆盖；新对话仍可正常使用。如需恢复，请联系支持并保留应用数据。';
  @override
  String get storageMemoryNotice => '当前无法访问本地存储，本次记录不会保存，重启应用后将丢失。';
  @override
  String get aiBaseUrlTitle => '端点地址';
  @override
  String get aiBaseUrlNotSet => '未填写';
  @override
  String get newConversationTitle => '新对话';
  @override
  String get legacyConversationTitle => '历史对话';
  @override
  String get conversationListTitle => '对话列表';
  @override
  String get deleteAllData => '删除全部本地数据';
  @override
  String get deleteAllDataMessage => '将删除全部对话、标注与参考资料，不可恢复。AI 配置与 API Key 不受影响。';
  @override
  String get deleteAllDataDone => '本地数据已删除';
  @override
  String get privacyPolicy => '隐私政策';
  @override
  String get privacyPolicyPending => '隐私政策页面即将上线';

  @override
  String get homeContinueTitle => '继续学习';
  @override
  String get newChatAction => '新建对话';
  @override
  String get homeEmptyGuide => '还没有对话，从下面选个问题开始，或新建一个对话。';
  @override
  String homeAnnotationCounts(int pending, int answered) =>
      '还没答 $pending · 已回答 $answered';
  @override
  String get sidebarNoConversations => '还没有对话';
  @override
  String get pinConversation => '置顶';
  @override
  String get pinnedSectionTitle => '置顶';
  @override
  String get recentSectionTitle => '最近';
  @override
  String get unpinConversation => '取消置顶';
  @override
  String get renameConversation => '重命名';
  @override
  String get deleteConversationConfirmTitle => '删除这个对话？';
  @override
  String get deleteConversationConfirmMessage =>
      '将删除该对话的全部消息、标注与参考资料，不可恢复。';

  @override
  String get copyAnswerAction => '复制整答';
  @override
  String get copiedFeedback => '已复制';
  @override
  String get regenerateAction => '重新生成';
  @override
  String get readAloudAction => '朗读';
  @override
  String get stopAloudAction => '停止朗读';
  @override
  String get speakingIndicator => '正在朗读…';
  @override
  String get ttsNothingToRead => '这条回答没有可朗读的文字';
  @override
  String get ttsUnavailable => '当前设备不支持系统朗读';
  @override
  String get editQuestionAction => '编辑提问';
  @override
  String get editQuestionHint => '修改你的提问';
  @override
  String get editCancelAction => '取消';
  @override
  String get editSaveAction => '改好，重新回答';
  @override
  String get regenerateConfirmTitle => '重新生成这条回答？';
  @override
  String regenerateConfirmMessage(int count) =>
      '新回答会替换这条回答及其后的 $count 条消息，原回答和后续内容会被删除。此操作不能撤销。';
  @override
  String get editConfirmTitle => '改好，重新回答？';
  @override
  String editConfirmMessage(int count) =>
      '将删除此提问之后的 $count 条消息（包含原回答）。新回答会替换原回答及后续内容，此操作不能撤销。';
  @override
  String get confirmEditAction => '删除并重答';
  @override
  String get detachedSourceMissing => '来源回答已删除';
  // 播客（批 2：生成 + 播客库）
  @override
  String get homePodcastSubtitle => '输入主题，生成可听的口播稿';
  @override
  String get podcastLibraryTitle => '播客';
  @override
  String get podcastCreateAction => '生成播客';
  @override
  String get podcastGenerateTitle => '生成播客';
  @override
  String get podcastEmptyTitle => '还没有播客';
  @override
  String get podcastEmptySubtitle => '输入一个主题，让 AI 写成可直接朗读的口播稿。';
  @override
  String podcastStorageUsage(int count, String size) => '共 $count 期 · 占用 $size';
  @override
  String get podcastTopicLabel => '主题';
  @override
  String get podcastTopicHint => '例如：为什么天空是蓝的';
  @override
  String get podcastTopicRequired => '请先填写主题';
  @override
  String get podcastDurationTitle => '时长';
  @override
  String get podcastDepthTitle => '深度';
  @override
  String podcastDurationMinutes(int minutes) => '$minutes 分钟';
  @override
  String podcastDurationTag(int minutes, String expected) =>
      '$minutes 分钟 · 预计 $expected';
  @override
  String get podcastDepthIntro => '入门';
  @override
  String get podcastDepthAdvanced => '进阶';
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
  String podcastTopicLine(String topic) => '主题：$topic';
  @override
  String get podcastGenerateAction => '生成脚本';
  @override
  String get podcastGeneratingTitle => '正在生成脚本…';
  @override
  String get podcastGeneratingHint =>
      '正在按所选时长和深度写口播稿，通常需要几十秒。可以先离开，完成后会出现在播客库。';
  @override
  String get podcastErrorNotConfigured => '还没有完成 AI 配置或同意，请先到设置检查后再试';
  @override
  String get podcastErrorNetwork => '网络连接失败，请检查网络后重试';
  @override
  String get podcastErrorModel => '模型生成失败，请稍后重试';
  @override
  String get podcastErrorModelAuth => 'API Key 无效或没有权限，请到设置检查后重试';
  @override
  String get podcastGeneratedNotice => '已生成并保存到播客库';
  @override
  String get podcastDeletedNotice => '已删除这期播客';
  @override
  String get podcastEpisodeMissing => '这期播客已删除或不存在';
  @override
  String get podcastDeleteConfirmTitle => '删除这期播客？';
  @override
  String podcastDeleteConfirmMessage(String title) =>
      '《$title》将从播客库中移除，不可恢复。';

  // 播客（批 3：播放页）
  @override
  String get podcastPlayAction => '播放';
  @override
  String get podcastPauseAction => '暂停';
  @override
  String get podcastResumeAction => '继续';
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
      '预计已播 $elapsed / 共 $total';
  @override
  String podcastResumeFromSentence(int sentence) => '从第 $sentence 句继续';
  @override
  String podcastResumeHashMismatch(int sentence) =>
      '文稿有变化，已从第 $sentence 句（所在段落开头）继续';
  @override
  String podcastResumeClamped(int sentence) => '上次进度超出范围，已定位到第 $sentence 句';
  @override
  String get podcastFinishedNotice => '已播完，进度已清除';
  @override
  String get podcastAnnotateHint => '长按或拖选文稿可标注、提问';
  @override
  String get podcastAndroidPauseNote =>
      '当前系统的朗读不支持句中暂停：暂停后再播放会从本句开头重读';
  @override
  String get podcastNotReady => '这期播客还没准备好，完整生成后才能播放';
  @override
  String get podcastProgressLabel => '播放进度';
  @override
  String get podcastNotificationDeniedNotice =>
      '未开启通知权限：播放不受影响，媒体控制可能不会显示在通知栏或锁屏';

}
