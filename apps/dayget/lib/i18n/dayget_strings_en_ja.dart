part of 'dayget_strings.dart';

class _EnDayGetStrings extends DayGetStrings {
  const _EnDayGetStrings();

  @override
  String get navHome => 'Home';
  @override
  String get navChat => 'Chat';
  @override
  String get navAnnotations => 'Annotations';
  @override
  String get navImport => 'Import';
  @override
  String get navSettings => 'Settings';
  @override
  String get navGroupLearn => 'Learn';
  @override
  String get navGroupApp => 'App';
  @override
  String get sidebarTooltip => 'Sidebar';

  @override
  String get homeTagline => 'Learn with AI';
  @override
  String get startChat => 'Start chat';

  @override
  String get consentTitle => 'Before using AI';
  @override
  String consentMessageFor(String providerName) =>
      'Your questions, highlighted sentences and imported text will be sent to '
      '$providerName to generate replies. If you decline, only AI chat is '
      'unavailable; local records are kept as usual. Switching providers '
      'will ask for consent again.';
  @override
  String get referenceMaterialLabel => 'Reference';
  @override
  String referenceMaterialDetail(String name, int charCount) =>
      '$name · $charCount chars';
  @override
  String get removeReferenceMaterial => 'Remove reference';
  @override
  String get consentAgree => 'Agree';
  @override
  String get consentDeny => 'Decline';
  @override
  String explainQuotePrompt(String quote) =>
      'Explain what this sentence means, why it matters or how it works. Add information not in the original text; do not restate it: "$quote"';
  @override
  String askAboutQuote(String quote, String question) =>
      'About "$quote": $question';
  @override
  String get pickerUnavailable =>
      'Picking files is not supported in this environment';
  @override
  String get pickerOpenFailed =>
      'Could not open the file picker. Please try again.';
  @override
  String get micNotReady => 'Voice input is not available yet';
  @override
  String get chatTitle => 'AI Chat';
  @override
  String get importFileTooltip => 'Import file';
  @override
  String get importFileShort => 'Import';
  @override
  String get annotationListTitle => 'Annotations';
  @override
  String get composerPlaceholder =>
      'Ask something, or highlight a sentence to try';
  @override
  String get micDescription => 'Voice input';
  @override
  String get emptyChatBusy => 'AI is thinking…';
  @override
  String get emptyChatTitle => 'Highlight & ask';
  @override
  String get emptyChatSubtitle =>
      "Highlight any sentence in an AI answer and ask what you don't understand";
  @override
  String get exampleReselectNotice =>
      'Select the sentence to quote again in the example';
  @override
  String get exampleAnswerLabel => 'Example answer';
  @override
  String get exampleTapHint =>
      'Try highlighting the highlighted sentence above';
  @override
  String get exampleAnswerMarkdown =>
      "A rental contract often says the lease renews for another year unless written notice is given 30 days before it ends. An early-termination penalty is usually at most one month's rent; but if the home has leaks, excess formaldehyde or other safety issues, the tenant may end the lease at any time without a penalty.";
  @override
  String get exampleHighlightSentence =>
      "An early-termination penalty is usually at most one month's rent; but if the home has leaks, excess formaldehyde or other safety issues, the tenant may end the lease at any time without a penalty.";
  @override
  String get exampleQuestion =>
      'When can I end a lease without paying a penalty?';
  @override
  String get exampleAnswerShort =>
      "The text only mentions 'issues that affect safe habitation' waive the penalty, without saying how to establish them. In practice you would usually need to: notify the landlord in writing and allow a reasonable repair window, and keep test reports, photos or chat records as evidence; minor defects are usually hard to claim as a waiver.";
  @override
  List<String> get emptyChatPresets => const [
    'Probation period limits?',
    'Social security gap okay?',
    'Why is the sky blue?',
  ];
  @override
  String get examplePresetsLabel => 'Or ask directly';
  @override
  String get expandAction => 'Show more';
  @override
  String get collapseAction => 'Show less';
  @override
  String get answerDisclaimer => 'For reference only — not professional advice';
  @override
  String get basisLabel => 'Basis';
  @override
  String get continueAsk => 'Ask more about this';
  @override
  String get followUpHint => 'Follow up about this sentence…';

  @override
  String get menuAskAnnotation => 'Ask about selection';
  @override
  String get highlightLabel => 'Highlight';
  @override
  String get reselectOnDocumentNotice =>
      'Select the sentence to quote again in the text';
  @override
  String get batchAsking => 'Asking…';
  @override
  String batchAskButton(int count) => 'Ask $count';
  @override
  String get deleteAction => 'Delete';
  @override
  String get questionLabel => 'Question';
  @override
  String get answerLabel => 'Answer';
  @override
  String get noQuestionYetLabel => 'No question yet';
  @override
  String get noAnswerYetPrompt =>
      'No answer yet. Tap "Ask" to ask them together';
  @override
  String orphanSectionTitle(int count) =>
      'Annotations not found in text ($count)';
  @override
  String questionLine(String question) => 'Question: $question';
  @override
  String answerLine(String answer) => 'Answer: $answer';
  @override
  String get orphanCannotLocate => 'Text changed; cannot locate';
  @override
  String get batchQuestionTag => 'Q';
  @override
  String get deleteAnnotationTitle => 'Delete this annotation?';
  @override
  String get deleteAnnotationMessage =>
      'The question and answer will be removed too.';
  @override
  String get locateOriginal => 'Show in text';
  @override
  String get retryAction => 'Retry';
  @override
  String get answerGenerating => 'Generating…';
  @override
  String conversationSource(int seq) => 'Chat #$seq';
  @override
  String get todayLabel => 'Today';
  @override
  String get yesterdayLabel => 'Yesterday';

  @override
  String get composerTitle => 'Ask about this sentence';
  @override
  String get composerReselect => 'Select again';
  @override
  String get composerHint => 'What do you want to ask about this sentence?';
  @override
  String get composerContentDescription => 'Question';
  @override
  String get composerCancel => 'Cancel';
  @override
  String get composerHighlightOnly => 'Highlight only';
  @override
  String get composerSubmit => 'Annotate';
  @override
  String get composerNeedQuestionHint => 'Write a question, then tap Annotate';
  @override
  String get quoteExpandLabel => 'Show full quote';
  @override
  List<String> get composerQuickQuestions => const [
    'Explain',
    'Give an example',
    'Why?',
  ];

  @override
  String get importDocumentLabel => 'Imported document';
  @override
  String charCount(int count) => '$count chars';

  @override
  String get annotationListEmptyHint =>
      'No annotations yet — highlight a sentence in an AI answer to start';
  @override
  String get noAnswerYet => 'No answer yet';
  @override
  String get unansweredLabel => 'Unanswered';
  @override
  String get unreadLabel => 'Unread';
  @override
  String get readLabel => 'Read';
  @override
  String get swipeDeleteHint =>
      'Swipe left or long-press an annotation to delete';
  @override
  String get deleteHintDismiss => 'Got it';
  @override
  String get reviewSummaryTitle => 'Review summary';
  @override
  String reviewSummary(
    int total,
    int answered,
    int unanswered,
    int highlights,
  ) =>
      '$total annotations: $answered answered · $unanswered unanswered · $highlights no question yet';
  @override
  String get reviewOnlyUnanswered => 'Unanswered only';
  @override
  String get reviewShowAll => 'Show all';
  @override
  String get reviewNoUnanswered => 'No unanswered annotations';

  @override
  String get aiEmptyReply => 'AI returned no content. Please try again.';
  @override
  String get aiErrorAuth =>
      'The API key is invalid or lacks permission. Check Settings and try again.';
  @override
  String get aiErrorRateLimit =>
      'Too many requests or quota exceeded. Please try again later.';
  @override
  String get aiErrorNetwork =>
      'Network connection failed. Check your connection and try again.';
  @override
  String get aiErrorServer =>
      'The AI service is temporarily unavailable. Please try again later.';
  @override
  String get aiErrorGeneric => 'Sending failed. Please try again.';
  @override
  String get stopGenerating => 'Stop generating';
  @override
  String get busyRetry => 'Busy right now. Please try again later.';
  @override
  String get messageNotFound => 'Message not found';
  @override
  String get messageNotAnnotatable => "This message can't be highlighted";
  @override
  String get noAnnotationsToAsk => 'No annotations with questions yet';
  @override
  String get cancelled => 'Cancelled';
  @override
  String batchFailed(String errorMessage) =>
      'Batch asking failed: $errorMessage (annotations and questions are kept; try again later)';
  @override
  String get batchParseFailed =>
      'Could not parse batch answers (annotations and questions are kept; try again later)';
  @override
  String batchInfo(int answered, int missing, int extra) {
    final buffer = StringBuffer('Filled $answered');
    if (missing > 0) buffer.write(', missing $missing (kept unfilled)');
    if (extra > 0) buffer.write(', ignored $extra extra');
    return buffer.toString();
  }

  @override
  String importTruncatedNotice(int kept, int original) =>
      'Content is long; kept the first $kept chars (original $original chars)';
  @override
  String get importNoExtension =>
      'Unsupported file format (missing extension). Only txt / md are supported.';
  @override
  String get importPdfUnsupported =>
      'PDF import is not supported yet: the base has no PDF parser (logged as a base improvement). Only txt / md are supported.';
  @override
  String importUnsupportedFormat(String ext) =>
      'Unsupported file format: .$ext (only txt / md are supported)';
  @override
  String get importTooLarge =>
      'File too large (limit 5 MB); not imported. Please split it and try again.';
  @override
  String get importNotUtf8 =>
      'Could not read file contents: not valid UTF-8 text';
  @override
  String get importEmpty => 'File is empty; not imported';

  // 设置页 AI 分组
  @override
  String get aiSectionTitle => 'AI';
  @override
  String get aiStatusTitle => 'AI status';
  @override
  String get aiStatusAvailable => 'Ready';
  @override
  String get aiStatusNotConfigured => 'Not configured';
  @override
  String get aiStatusNotConsented => 'Consent needed';
  @override
  String get aiStatusUnavailable => 'Unavailable';
  @override
  String get aiStatusAvailableDetail =>
      'AI is configured and consented; you can chat now';
  @override
  String get aiStatusNotConfiguredDetail => 'Add an API key and choose a model';
  @override
  String get aiStatusNotConsentedDetail =>
      'Configured, but consent has not been given yet';
  @override
  String get aiStatusUnavailableDetail =>
      'AI is currently unavailable; see the chat page for details';
  @override
  String get aiProviderTitle => 'Provider';
  @override
  String get aiModelTitle => 'Model';
  @override
  String get aiModelUnselected => 'Not selected';
  @override
  String get aiModelCustom => 'Custom…';
  @override
  String get aiModelHint => 'Enter a model ID, e.g. gpt-5';
  @override
  String get aiModelInputTitle => 'Enter model ID';
  @override
  String get aiApiKeyTitle => 'API key';
  @override
  String get aiApiKeyNotSet => 'Not set';
  @override
  String get aiApiKeyInputTitle => 'Enter API key';
  @override
  String get aiApiKeyHint => 'Paste your API key';
  @override
  String get aiKeyEmptyNotSaved => 'No API key entered; not saved';
  @override
  String get aiKeySaved => 'API key saved';
  @override
  String get aiKeySaveFailed => 'Could not save the API key. Please try again.';
  @override
  String get aiDesktopStorageNotice =>
      'Secure storage (Keychain / Keystore) is not wired up on desktop yet: the API key is kept in memory for this session only and never written to disk.';
  @override
  String get aiClearKey => 'Clear API key';
  @override
  String get aiClearKeyTitle => 'Clear API key?';
  @override
  String get aiClearKeyMessage =>
      'After clearing, AI returns to Not configured. You will need to enter an API key again to chat.';
  @override
  String get aiKeyCleared => 'API key cleared';
  @override
  String get aiConnectionTestTitle => 'Connection test';
  @override
  String get aiTesting => 'Testing…';
  @override
  String get aiTestSuccess => 'Connected';
  @override
  String get aiTestAuthFailed => 'Authentication failed';
  @override
  String get aiTestNetwork => 'Network error';
  @override
  String get aiTestTimeout => 'Timed out';
  @override
  String get aiTestServerError => 'Server error';
  @override
  String aiTestServerErrorCode(int code) => 'Server error ($code)';
  @override
  String get aiTestInvalidConfig => 'Incomplete configuration';
  @override
  String get aiConnectionSuccessMessage =>
      'Connection test succeeded; the AI service is reachable';
  @override
  String aiConnectionFailedMessage(String reason) =>
      'Connection test failed: $reason';
  @override
  String get aiNeedKeyFirst => 'Save an API key before testing the connection';
  @override
  String get aiNeedModelFirst => 'Choose a model before testing the connection';
  @override
  String get aiConsentRowTitle => 'AI data consent';
  @override
  String aiConsentGivenFor(String providerName) => '$providerName · Agreed';
  @override
  String aiConsentNotGivenFor(String providerName) =>
      '$providerName · Not agreed';
  @override
  String get aiConsentDialogTitle => 'AI data use notice';
  @override
  String get aiConsentRevoke => 'Withdraw consent';
  @override
  String get aiGoToSettings => 'Open Settings';
  @override
  String get aiSetupGuideTitle => 'Set up AI';
  @override
  String get aiSetupSteps =>
      'Three steps: 1) pick a provider, 2) paste that provider\'s API key, 3) tap Connection test to confirm it works.';
  @override
  String aiKeySourceGuide(String providerName, String consoleHost) =>
      'No $providerName API key yet? Create one at the official console $consoleHost, then paste it above. Your key stays in on-device secure storage and is never uploaded to our servers.';
  @override
  String get storageLoadFailed =>
      'Your history could not be read. The original files were left untouched and new chats still work. Keep the app data if you need help recovering it.';
  @override
  String get storageMemoryNotice =>
      'Local storage is unavailable, so this session will not be saved and will be lost on restart.';
  @override
  String get aiBaseUrlTitle => 'Endpoint URL';
  @override
  String get aiBaseUrlNotSet => 'Not set';
  @override
  String get newConversationTitle => 'New conversation';
  @override
  String get legacyConversationTitle => 'Previous conversation';
  @override
  String get conversationListTitle => 'Conversations';
  @override
  String get deleteAllData => 'Delete all local data';
  @override
  String get deleteAllDataMessage =>
      'This deletes all conversations, annotations and reference material. It cannot be undone. AI settings and API keys are not affected.';
  @override
  String get deleteAllDataDone => 'Local data deleted';
  @override
  String get privacyPolicy => 'Privacy policy';
  @override
  String get privacyPolicyPending => 'Privacy policy page coming soon';
}

class _JaDayGetStrings extends DayGetStrings {
  const _JaDayGetStrings();

  @override
  String get navHome => 'ホーム';
  @override
  String get navChat => 'チャット';
  @override
  String get navAnnotations => '注釈リスト';
  @override
  String get navImport => 'インポート';
  @override
  String get navSettings => '設定';
  @override
  String get navGroupLearn => '学習';
  @override
  String get navGroupApp => 'アプリ';
  @override
  String get sidebarTooltip => 'サイドバー';

  @override
  String get homeTagline => 'AI と一緒に学習';
  @override
  String get startChat => 'チャットを始める';

  @override
  String get consentTitle => 'AI を使う前に確認';
  @override
  String consentMessageFor(String providerName) =>
      '質問、選択した文、インポートしたテキストは回答生成のため $providerName へ送信されます。'
      '拒否しても AI チャット以外はそのまま使え、ローカル記録は保持されます。'
      'プロバイダーを切り替えると再度同意を求めます。';
  @override
  String get referenceMaterialLabel => '参考資料';
  @override
  String referenceMaterialDetail(String name, int charCount) =>
      '$name · $charCount 文字';
  @override
  String get removeReferenceMaterial => '参考資料を削除';
  @override
  String get consentAgree => '同意';
  @override
  String get consentDeny => '拒否';
  @override
  String explainQuotePrompt(String quote) =>
      'この文の意味・理由・役割を説明し、原文にない情報を補ってください。原文を繰り返さないこと：「$quote」';
  @override
  String askAboutQuote(String quote, String question) =>
      '「$quote」について：$question';
  @override
  String get pickerUnavailable => 'この環境ではファイル選択を利用できません';
  @override
  String get pickerOpenFailed => 'ファイル選択画面を開けませんでした。後でもう一度お試しください';
  @override
  String get micNotReady => '音声入力は未対応です';
  @override
  String get chatTitle => 'AI チャット';
  @override
  String get importFileTooltip => 'ファイルをインポート';
  @override
  String get importFileShort => 'インポート';
  @override
  String get annotationListTitle => '注釈リスト';
  @override
  String get composerPlaceholder => '質問するか、一文なぞってみて';
  @override
  String get micDescription => '音声入力';
  @override
  String get emptyChatBusy => 'AI が考えています…';
  @override
  String get emptyChatTitle => 'なぞって質問';
  @override
  String get emptyChatSubtitle => 'AI の回答の一文をなぞって、わからないところを質問しよう';
  @override
  String get exampleReselectNotice => '例文で引用する文をもう一度選択してください';
  @override
  String get exampleAnswerLabel => '例の回答';
  @override
  String get exampleTapHint => '上のハイライトされた文をなぞってみて';
  @override
  String get exampleAnswerMarkdown =>
      '賃貸契約では、満了 30 日前までに書面で更新しない旨を伝えないと 1 年自動更新されることが多いです。途中解約の違約金は通常 1 か月分の家賃まで。ただし雨漏りやホルムアルデヒド基準超過など居住安全に影響する問題があれば、借主はいつでも違約金なしで解約できます。';
  @override
  String get exampleHighlightSentence =>
      '途中解約の違約金は通常 1 か月分の家賃まで。ただし雨漏りやホルムアルデヒド基準超過など居住安全に影響する問題があれば、借主はいつでも違約金なしで解約できます。';
  @override
  String get exampleQuestion => 'どんな場合に違約金なしで退去できますか？';
  @override
  String get exampleAnswerShort =>
      '本文は「安全な居住に影響する問題」なら違約金不要とだけ書き、認定方法は書いていません。実務上は通常、家主への書面通知と合理的な修繕期間、検査報告書・写真・チャット記録などの証拠が必要です。軽微な傷みでは免除が認められにくいです。';
  @override
  List<String> get emptyChatPresets => const [
    '試用期間の上限は？',
    '社会保険の空白は影響ある？',
    '空はなぜ青い？',
  ];
  @override
  String get examplePresetsLabel => 'そのまま質問するなら';
  @override
  String get expandAction => '展開';
  @override
  String get collapseAction => '折りたたむ';
  @override
  String get answerDisclaimer => '参考情報です。専門家の意見ではありません';
  @override
  String get basisLabel => '根拠';
  @override
  String get continueAsk => 'この文について続けて質問';
  @override
  String get followUpHint => 'この文について追加で質問…';

  @override
  String get menuAskAnnotation => '注釈して質問';
  @override
  String get highlightLabel => 'ハイライト';
  @override
  String get reselectOnDocumentNotice => '本文で引用する文をもう一度選択してください';
  @override
  String get batchAsking => '一括質問中…';
  @override
  String batchAskButton(int count) => '$count 件を一括質問';
  @override
  String get deleteAction => '削除';
  @override
  String get questionLabel => '質問';
  @override
  String get answerLabel => '回答';
  @override
  String get noQuestionYetLabel => 'まだ質問なし';
  @override
  String get noAnswerYetPrompt => 'まだ回答はありません。「一括質問」でまとめて聞けます';
  @override
  String orphanSectionTitle(int count) => '原文が見つからない注釈（$count）';
  @override
  String questionLine(String question) => '質問：$question';
  @override
  String answerLine(String answer) => '回答：$answer';
  @override
  String get orphanCannotLocate => '本文が変更され、位置を特定できません';
  @override
  String get batchQuestionTag => '問';
  @override
  String get deleteAnnotationTitle => 'この注釈を削除しますか？';
  @override
  String get deleteAnnotationMessage => '質問と回答も一緒に削除されます。';
  @override
  String get locateOriginal => '本文で表示';
  @override
  String get retryAction => '再試行';
  @override
  String get answerGenerating => '生成中…';
  @override
  String conversationSource(int seq) => '会話 #$seq';
  @override
  String get todayLabel => '今日';
  @override
  String get yesterdayLabel => '昨日';

  @override
  String get composerTitle => '注釈して質問';
  @override
  String get composerReselect => '選び直す';
  @override
  String get composerHint => 'この文について何を知りたいですか？';
  @override
  String get composerContentDescription => '質問内容';
  @override
  String get composerCancel => 'キャンセル';
  @override
  String get composerHighlightOnly => 'ハイライトのみ';
  @override
  String get composerSubmit => '注釈';
  @override
  String get composerNeedQuestionHint => '質問を書いてから「注釈」をタップ';
  @override
  String get quoteExpandLabel => '引用全文を表示';
  @override
  List<String> get composerQuickQuestions => const ['説明して', '例を挙げて', 'なぜ？'];

  @override
  String get importDocumentLabel => 'インポートした文書';
  @override
  String charCount(int count) => '$count 文字';

  @override
  String get annotationListEmptyHint => '注釈はまだありません：AI の回答で文をなぞってみましょう';
  @override
  String get noAnswerYet => 'まだ回答はありません';
  @override
  String get unansweredLabel => '未回答';
  @override
  String get unreadLabel => '未読';
  @override
  String get readLabel => '既読';
  @override
  String get swipeDeleteHint => '左スワイプまたは長押しで注釈を削除';
  @override
  String get deleteHintDismiss => 'OK';
  @override
  String get reviewSummaryTitle => '復習まとめ';
  @override
  String reviewSummary(
    int total,
    int answered,
    int unanswered,
    int highlights,
  ) => '注釈 $total 件：回答済み $answered · 未回答 $unanswered · まだ質問なし $highlights';
  @override
  String get reviewOnlyUnanswered => '未回答のみ';
  @override
  String get reviewShowAll => 'すべて表示';
  @override
  String get reviewNoUnanswered => '未回答の注釈はありません';

  @override
  String get aiEmptyReply => 'AI が内容を返しませんでした。もう一度お試しください';
  @override
  String get aiErrorAuth => 'API Key が無効か権限がありません。設定を確認して再試行してください';
  @override
  String get aiErrorRateLimit => 'リクエストが多すぎるか上限に達しました。しばらくしてから再試行してください';
  @override
  String get aiErrorNetwork => 'ネットワーク接続に失敗しました。接続を確認して再試行してください';
  @override
  String get aiErrorServer => 'AI サービスが一時的に利用できません。しばらくしてから再試行してください';
  @override
  String get aiErrorGeneric => '送信に失敗しました。再試行してください';
  @override
  String get stopGenerating => '生成を停止';
  @override
  String get busyRetry => '現在処理中です。しばらくしてからお試しください';
  @override
  String get messageNotFound => 'このメッセージは見つかりません';
  @override
  String get messageNotAnnotatable => 'このメッセージはなぞれません';
  @override
  String get noAnnotationsToAsk => '質問付きの注釈はまだありません';
  @override
  String get cancelled => 'キャンセルしました';
  @override
  String batchFailed(String errorMessage) =>
      '一括質問に失敗しました：$errorMessage（注釈と質問は保持されています。後で再試行できます）';
  @override
  String get batchParseFailed => '一括質問の結果を解析できませんでした（注釈と質問は保持されています。後で再試行できます）';
  @override
  String batchInfo(int answered, int missing, int extra) {
    final buffer = StringBuffer('$answered 件を反映しました');
    if (missing > 0) buffer.write('、$missing 件不足（未反映のまま保持）');
    if (extra > 0) buffer.write('、余分な $extra 件を無視');
    return buffer.toString();
  }

  @override
  String importTruncatedNotice(int kept, int original) =>
      '内容が長いため先頭 $kept 文字を抜粋しました（原文は $original 文字）';
  @override
  String get importNoExtension => '未対応のファイル形式（拡張子なし）。現在 txt / md のみ対応';
  @override
  String get importPdfUnsupported =>
      'PDF のインポートは未対応です：ベースに PDF 解析機能がありません（ベース改善点として登録済み）。現在 txt / md のみ対応';
  @override
  String importUnsupportedFormat(String ext) =>
      '未対応のファイル形式：.$ext（現在 txt / md のみ対応）';
  @override
  String get importTooLarge => 'ファイルが大きすぎます（上限 5 MB）。インポートしませんでした。分割してお試しください';
  @override
  String get importNotUtf8 => 'ファイル内容を読み取れません：有効な UTF-8 テキストではありません';
  @override
  String get importEmpty => 'ファイル内容が空です。インポートしませんでした';

  // 设置页 AI 分组
  @override
  String get aiSectionTitle => 'AI';
  @override
  String get aiStatusTitle => 'AI の状態';
  @override
  String get aiStatusAvailable => '設定済み・利用可能';
  @override
  String get aiStatusNotConfigured => '未設定';
  @override
  String get aiStatusNotConsented => '未同意';
  @override
  String get aiStatusUnavailable => '利用不可';
  @override
  String get aiStatusAvailableDetail => 'AI は設定済みで同意済みです。会話で利用できます';
  @override
  String get aiStatusNotConfiguredDetail => 'API キーを入力し、モデルを選択してください';
  @override
  String get aiStatusNotConsentedDetail => '設定済みですが、まだ同意されていません';
  @override
  String get aiStatusUnavailableDetail => 'AI は現在利用できません。会話ページで詳細を確認してください';
  @override
  String get aiProviderTitle => 'プロバイダー';
  @override
  String get aiModelTitle => 'モデル';
  @override
  String get aiModelUnselected => '未選択';
  @override
  String get aiModelCustom => 'カスタム…';
  @override
  String get aiModelHint => 'モデル ID を入力（例：gpt-5）';
  @override
  String get aiModelInputTitle => 'モデル ID を入力';
  @override
  String get aiApiKeyTitle => 'API キー';
  @override
  String get aiApiKeyNotSet => '未設定';
  @override
  String get aiApiKeyInputTitle => 'API キーを入力';
  @override
  String get aiApiKeyHint => 'API キーを貼り付け';
  @override
  String get aiKeyEmptyNotSaved => 'API キーが入力されていないため保存しませんでした';
  @override
  String get aiKeySaved => 'API キーを保存しました';
  @override
  String get aiKeySaveFailed => 'API キーの保存に失敗しました。もう一度お試しください';
  @override
  String get aiDesktopStorageNotice =>
      'デスクトップ版ではセキュアストレージ（Keychain / Keystore）が未接続です：API キーは今回のセッションのメモリ内にのみ保持され、ディスクには書き込みません。';
  @override
  String get aiClearKey => 'API キーを削除';
  @override
  String get aiClearKeyTitle => 'API キーを削除しますか？';
  @override
  String get aiClearKeyMessage =>
      '削除すると AI は未設定に戻り、会話するには API キーを再入力する必要があります。';
  @override
  String get aiKeyCleared => 'API キーを削除しました';
  @override
  String get aiConnectionTestTitle => '接続テスト';
  @override
  String get aiTesting => 'テスト中…';
  @override
  String get aiTestSuccess => '接続成功';
  @override
  String get aiTestAuthFailed => '認証失敗';
  @override
  String get aiTestNetwork => 'ネットワークエラー';
  @override
  String get aiTestTimeout => 'タイムアウト';
  @override
  String get aiTestServerError => 'サーバーエラー';
  @override
  String aiTestServerErrorCode(int code) => 'サーバーエラー（$code）';
  @override
  String get aiTestInvalidConfig => '設定が不完全です';
  @override
  String get aiConnectionSuccessMessage => '接続テストに成功しました。AI サービスに接続できます';
  @override
  String aiConnectionFailedMessage(String reason) => '接続テストに失敗しました：$reason';
  @override
  String get aiNeedKeyFirst => '接続をテストする前に API キーを保存してください';
  @override
  String get aiNeedModelFirst => '接続をテストする前にモデルを選択してください';
  @override
  String get aiConsentRowTitle => 'AI データ利用の同意';
  @override
  String aiConsentGivenFor(String providerName) => '$providerName · 同意済み';
  @override
  String aiConsentNotGivenFor(String providerName) => '$providerName · 未同意';
  @override
  String get aiConsentDialogTitle => 'AI データ利用について';
  @override
  String get aiConsentRevoke => '同意を撤回';
  @override
  String get aiGoToSettings => '設定を開く';
  @override
  String get aiSetupGuideTitle => 'AI の初回設定';
  @override
  String get aiSetupSteps => '3 ステップ：① プロバイダーを選択 ② その API Key を貼り付け ③「接続テスト」で確認。';
  @override
  String aiKeySourceGuide(String providerName, String consoleHost) =>
      '$providerName の API Key がまだない場合は、公式コンソール $consoleHost で作成して上に貼り付けてください。Key は端末の安全なストレージにのみ保存され、私たちのサーバーには送信されません。';
  @override
  String get storageLoadFailed => '履歴を読み込めませんでした。元のファイルは上書きされておらず、新しい会話は利用できます。復旧が必要な場合はアプリデータを保持してください。';
  @override
  String get storageMemoryNotice => 'ローカルストレージにアクセスできないため、このセッションは保存されず、再起動で失われます。';
  @override
  String get aiBaseUrlTitle => 'エンドポイント URL';
  @override
  String get aiBaseUrlNotSet => '未入力';
  @override
  String get newConversationTitle => '新しい会話';
  @override
  String get legacyConversationTitle => '以前の会話';
  @override
  String get conversationListTitle => '会話一覧';
  @override
  String get deleteAllData => 'ローカルデータをすべて削除';
  @override
  String get deleteAllDataMessage => 'すべての会話・注釈・参考資料を削除します。元に戻せません。AI 設定と API Key には影響しません。';
  @override
  String get deleteAllDataDone => 'ローカルデータを削除しました';
  @override
  String get privacyPolicy => 'プライバシーポリシー';
  @override
  String get privacyPolicyPending => 'プライバシーポリシーは近日公開';
}
