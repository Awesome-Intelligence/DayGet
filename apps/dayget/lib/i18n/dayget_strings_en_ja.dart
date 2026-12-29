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
  String get consentMessage =>
      'What you type in the chat is sent to the AI service to generate replies. '
      'If you decline, only AI chat is unavailable; local records are kept as usual.';
  @override
  String get consentAgree => 'Agree';
  @override
  String get consentDeny => 'Decline';
  @override
  String explainQuotePrompt(String quote) => 'Explain this sentence: "$quote"';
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
  String get annotationListTitle => 'Annotations';
  @override
  String get composerPlaceholder => 'Type a message…';
  @override
  String get micDescription => 'Voice input';
  @override
  String get emptyChatBusy => 'AI is thinking…';
  @override
  String get emptyChatTitle => 'Start chatting with AI';
  @override
  String get emptyChatSubtitle =>
      'Highlight a sentence and ask — learn AI answers by doing';
  @override
  String get exampleReselectNotice =>
      'Select the sentence to quote again in the example';
  @override
  String get exampleAnswerLabel => 'Example answer';
  @override
  String get exampleTapHint => 'Try highlighting this sentence';
  @override
  String get exampleAnswerMarkdown =>
      'Photosynthesis is the process by which green plants use light energy to turn carbon dioxide and water into organic matter and release oxygen.\n\n'
      'The **chloroplast** is where this process takes place; its chlorophyll absorbs light energy.\n\n'
      'This process converts light energy into chemical energy stored in organic matter, and is the source of energy and oxygen for most living things.';
  @override
  String get exampleHighlightSentence =>
      'The chloroplast is where this process takes place; its chlorophyll absorbs light energy.';
  @override
  String get exampleQuestion =>
      'What role do chloroplasts play in photosynthesis?';
  @override
  String get exampleAnswerShort =>
      'Chloroplasts are the site of photosynthesis; chlorophyll inside them absorbs light energy.';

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
  String get pureHighlightNoQuestion =>
      'Highlight only (no question, not part of batch asking)';
  @override
  String get noAnswerYetPrompt =>
      'No answer yet. Tap "Ask" to ask them together';
  @override
  String orphanSectionTitle(int count) => 'Unanchored annotations ($count)';
  @override
  String questionLine(String question) => 'Question: $question';
  @override
  String answerLine(String answer) => 'Answer: $answer';
  @override
  String get orphanCannotLocate => 'Text changed; cannot locate';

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
  String get importDocumentLabel => 'Imported document';
  @override
  String charCount(int count) => '$count chars';

  @override
  String get annotationListEmptyHint =>
      'No annotations yet — highlight a sentence in an AI answer to start';
  @override
  String get pureHighlightListLabel => 'Highlight only (no question)';
  @override
  String get noAnswerYet => 'No answer yet';
  @override
  String get jumpBackHint => 'Tap to jump back to the original text';

  @override
  String get aiEmptyReply => 'AI returned no content. Please try again.';
  @override
  String get busyRetry => 'Busy right now. Please try again later.';
  @override
  String get messageNotFound => 'Message not found';
  @override
  String get messageNotAnnotatable => 'This message cannot be annotated';
  @override
  String get noAnnotationsToAsk => 'No annotations to ask about';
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
  String get aiStatusNotConfiguredDetail =>
      'Add an API key and choose a model';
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
  String get aiKeySaveFailed =>
      'Could not save the API key. Please try again.';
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
  String get aiConsentGiven => 'Agreed';
  @override
  String get aiConsentNotGiven => 'Not agreed';
  @override
  String get aiConsentDialogTitle => 'AI data use notice';
  @override
  String get aiConsentRevoke => 'Withdraw consent';
  @override
  String get aiGoToSettings => 'Open Settings';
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
  String get consentMessage =>
      'チャットに入力した内容は回答生成のため AI サービスへ送信されます。拒否しても AI チャット以外はそのまま使え、ローカル記録は保持されます。';
  @override
  String get consentAgree => '同意';
  @override
  String get consentDeny => '拒否';
  @override
  String explainQuotePrompt(String quote) => 'この文を説明してください：「$quote」';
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
  String get annotationListTitle => '注釈リスト';
  @override
  String get composerPlaceholder => 'メッセージを入力…';
  @override
  String get micDescription => '音声入力';
  @override
  String get emptyChatBusy => 'AI が考えています…';
  @override
  String get emptyChatTitle => 'AI とチャットを始めましょう';
  @override
  String get emptyChatSubtitle => '文をなぞって質問、AI の回答を理解しよう';
  @override
  String get exampleReselectNotice => '例文で引用する文をもう一度選択してください';
  @override
  String get exampleAnswerLabel => '例の回答';
  @override
  String get exampleTapHint => 'この文をなぞってみて';
  @override
  String get exampleAnswerMarkdown =>
      '光合成とは、緑色植物が光エネルギーを使って二酸化炭素と水から有機物を合成し、酸素を放出する過程です。\n\n'
      '**葉緑体**はこの過程を行う場所で、含まれる葉緑素が光エネルギーを吸収します。\n\n'
      'この過程は光エネルギーを有機物に化学エネルギーとして蓄え、ほとんどの生物のエネルギーと酸素の源です。';
  @override
  String get exampleHighlightSentence => '葉緑体はこの過程を行う場所で、含まれる葉緑素が光エネルギーを吸収します。';
  @override
  String get exampleQuestion => '光合成で葉緑体はどんな役割を果たしますか？';
  @override
  String get exampleAnswerShort => '葉緑体は光合成の場で、中の葉緑素が光エネルギーを吸収します。';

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
  String get pureHighlightNoQuestion => 'ハイライトのみ（質問なし、一括質問対象外）';
  @override
  String get noAnswerYetPrompt => 'まだ回答はありません。「一括質問」でまとめて聞けます';
  @override
  String orphanSectionTitle(int count) => '位置不明の注釈（$count）';
  @override
  String questionLine(String question) => '質問：$question';
  @override
  String answerLine(String answer) => '回答：$answer';
  @override
  String get orphanCannotLocate => '本文が変更され、位置を特定できません';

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
  String get importDocumentLabel => 'インポートした文書';
  @override
  String charCount(int count) => '$count 文字';

  @override
  String get annotationListEmptyHint => '注釈はまだありません：AI の回答で文をなぞってみましょう';
  @override
  String get pureHighlightListLabel => 'ハイライトのみ（質問なし）';
  @override
  String get noAnswerYet => 'まだ回答はありません';
  @override
  String get jumpBackHint => 'タップして原文の位置へ移動';

  @override
  String get aiEmptyReply => 'AI が内容を返しませんでした。もう一度お試しください';
  @override
  String get busyRetry => '現在処理中です。しばらくしてからお試しください';
  @override
  String get messageNotFound => 'このメッセージは見つかりません';
  @override
  String get messageNotAnnotatable => 'このメッセージは注釈できません';
  @override
  String get noAnnotationsToAsk => '一括質問できる注釈がありません';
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
  String get aiStatusAvailableDetail =>
      'AI は設定済みで同意済みです。会話で利用できます';
  @override
  String get aiStatusNotConfiguredDetail =>
      'API キーを入力し、モデルを選択してください';
  @override
  String get aiStatusNotConsentedDetail =>
      '設定済みですが、まだ同意されていません';
  @override
  String get aiStatusUnavailableDetail =>
      'AI は現在利用できません。会話ページで詳細を確認してください';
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
  String get aiKeyEmptyNotSaved =>
      'API キーが入力されていないため保存しませんでした';
  @override
  String get aiKeySaved => 'API キーを保存しました';
  @override
  String get aiKeySaveFailed =>
      'API キーの保存に失敗しました。もう一度お試しください';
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
  String get aiConnectionSuccessMessage =>
      '接続テストに成功しました。AI サービスに接続できます';
  @override
  String aiConnectionFailedMessage(String reason) =>
      '接続テストに失敗しました：$reason';
  @override
  String get aiNeedKeyFirst =>
      '接続をテストする前に API キーを保存してください';
  @override
  String get aiNeedModelFirst =>
      '接続をテストする前にモデルを選択してください';
  @override
  String get aiConsentRowTitle => 'AI データ利用の同意';
  @override
  String get aiConsentGiven => '同意済み';
  @override
  String get aiConsentNotGiven => '未同意';
  @override
  String get aiConsentDialogTitle => 'AI データ利用について';
  @override
  String get aiConsentRevoke => '同意を撤回';
  @override
  String get aiGoToSettings => '設定を開く';
}
