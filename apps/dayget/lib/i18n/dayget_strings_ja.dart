part of 'dayget_strings.dart';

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
  String get demoStripLabel => '例・なぞって質問';
  @override
  String get demoStripText => '植物は光エネルギーを化学エネルギーに変える。';
  @override
  String get demoStripHighlight => '光エネルギーを化学エネルギーに変える';
  @override
  String get demoStripQuestion => 'ここでいう化学エネルギーって？';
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
  String get batchAsking => 'まとめて回答中…';
  @override
  String batchAskTogether(int count) => 'まとめて$count件質問';
  @override
  String get deleteAction => '削除';
  @override
  String get questionLabel => '質問';
  @override
  String get answerLabel => '回答';
  @override
  String get noQuestionYetLabel => 'まだ質問なし';
  @override
  String get noAnswerYetPrompt => 'まだ回答がありません。下の「まとめて質問」からまとめて聞けます';
  @override
  String orphanSectionTitle(int count) => '原文が見つからない注釈（$count）';
  @override
  String questionLine(String question) => '質問：$question';
  @override
  String answerLine(String answer) => '回答：$answer';
  @override
  String get orphanCannotLocate => '本文が変更され、位置を特定できません';
  @override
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
  String get documentDefaultQuestion => 'この資料の要点をまとめてください。';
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
  String get swipeDeleteHint => '左スワイプで注釈を削除';
  @override
  String get deleteHintDismiss => 'OK';
  @override
  String get reviewSummaryTitle => '復習まとめ';
  @override
  String get reviewTotalLabel => '合計';
  @override
  String get reviewAnsweredLabel => '回答済み';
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
      'まとめて回答に失敗しました：$errorMessage（注釈と質問は保持されています。後で再試行できます）';
  @override
  String get batchParseFailed => 'まとめて回答の結果を解析できませんでした（注釈と質問は保持されています。後で再試行できます）';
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

  @override
  String get homeContinueTitle => '学習を続ける';
  @override
  String get newChatAction => '新しいチャット';
  @override
  String get homeEmptyGuide =>
      'まだ会話がありません。下の質問を選ぶか、新しいチャットを始めましょう。';
  @override
  String homeAnnotationCounts(int pending, int answered) =>
      '未回答 $pending · 回答済み $answered';
  @override
  String get sidebarNoConversations => 'まだ会話がありません';
  @override
  String get pinConversation => 'ピン留め';
  @override
  String get pinnedSectionTitle => 'ピン留め';
  @override
  String get recentSectionTitle => '最近';
  @override
  String get unpinConversation => 'ピン留めを解除';
  @override
  String get renameConversation => '名前を変更';
  @override
  String get deleteConversationConfirmTitle => 'この会話を削除しますか？';
  @override
  String get deleteConversationConfirmMessage =>
      'この会話のメッセージ・注釈・参考資料がすべて削除され、元に戻せません。';

  @override
  String get copyAnswerAction => '回答をコピー';
  @override
  String get copiedFeedback => 'コピーしました';
  @override
  String get regenerateAction => '再生成';
  @override
  String get readAloudAction => '読み上げ';
  @override
  String get stopAloudAction => '読み上げを停止';
  @override
  String get speakingIndicator => '読み上げ中…';
  @override
  String get ttsNothingToRead => 'この回答には読み上げられるテキストがありません';
  @override
  String get ttsUnavailable => 'この端末ではシステム読み上げを利用できません';
  @override
  String get editQuestionAction => '質問を編集';
  @override
  String get editQuestionHint => '質問を編集';
  @override
  String get editCancelAction => 'キャンセル';
  @override
  String get editSaveAction => '直して再回答';
  @override
  String get regenerateConfirmTitle => 'この回答を再生成しますか？';
  @override
  String regenerateConfirmMessage(int count) =>
      'この回答より後の $count 件のメッセージを削除し、新しい回答が元の回答とそれ以降の内容を置き換えます。この操作は元に戻せません。';
  @override
  String get editConfirmTitle => '直して再回答しますか？';
  @override
  String editConfirmMessage(int count) =>
      'この質問より後の $count 件のメッセージ（元の回答を含む）を削除します。新しい回答が元の回答とそれ以降の内容を置き換えます。この操作は元に戻せません。';
  @override
  String get confirmEditAction => '削除して再回答';
  @override
  String get detachedSourceMissing => '元の回答は削除されました';
  // 播客（批 2：生成 + 播客ライブラリ）
  @override
  String get homePodcastSubtitle => 'テーマを入力して、聞ける音声原稿を生成';
  @override
  String get podcastLibraryTitle => 'ポッドキャスト';
  @override
  String get podcastCreateAction => 'ポッドキャストを作成';
  @override
  String get podcastGenerateTitle => 'ポッドキャストを作成';
  @override
  String get podcastEmptyTitle => 'ポッドキャストはまだありません';
  @override
  String get podcastEmptySubtitle => 'テーマを入力すると、AI が読み上げ用の原稿を書きます。';
  @override
  String podcastStorageUsage(int count, String size) => '全 $count 件 · $size 使用';
  @override
  String get podcastTopicLabel => 'テーマ';
  @override
  String get podcastTopicHint => '例：空はなぜ青いのか';
  @override
  String get podcastTopicRequired => 'テーマを入力してください';
  @override
  String get podcastDurationTitle => '長さ';
  @override
  String get podcastDepthTitle => '深さ';
  @override
  String podcastDurationMinutes(int minutes) => '$minutes 分';
  @override
  String podcastDurationTag(int minutes, String expected) =>
      '$minutes 分 · 目安 $expected';
  @override
  String get podcastDepthIntro => '入門';
  @override
  String get podcastDepthAdvanced => '上級';
  @override
  String podcastItemMeta(String? topic, String dateLabel, int sentences) {
    final parts = <String>[
      if (topic != null && topic.trim().isNotEmpty) topic,
      dateLabel,
      '$sentences 文',
    ];
    return parts.join(' · ');
  }
  @override
  String podcastDetailStats(String dateLabel, int sentences, int chars) =>
      '$dateLabel · $sentences 文 · $chars 字';
  @override
  String podcastTopicLine(String topic) => 'テーマ：$topic';
  @override
  String get podcastGenerateAction => '原稿を生成';
  @override
  String get podcastGeneratingTitle => '原稿を生成中…';
  @override
  String get podcastGeneratingHint =>
      '選択した長さと深さで読み上げ原稿を書いています。通常は数十秒かかります。このページを離れても、完了するとライブラリに追加されます。';
  @override
  String get podcastErrorNotConfigured =>
      'AI の設定または同意がまだ完了していません。設定を確認してから再試行してください';
  @override
  String get podcastErrorNetwork => 'ネットワーク接続に失敗しました。ネットワークを確認して再試行してください';
  @override
  String get podcastErrorModel => 'モデルの生成に失敗しました。しばらくしてから再試行してください';
  @override
  String get podcastErrorModelAuth => 'API Key が無効か権限がありません。設定を確認してから再試行してください';
  @override
  String get podcastGeneratedNotice => '生成してライブラリに保存しました';
  @override
  String get podcastDeletedNotice => 'ポッドキャストを削除しました';
  @override
  String get podcastEpisodeMissing => 'このポッドキャストは削除されたか存在しません';
  @override
  String get podcastDeleteConfirmTitle => 'このポッドキャストを削除しますか？';
  @override
  String podcastDeleteConfirmMessage(String title) =>
      '「$title」をライブラリから削除します。元に戻せません。';

  // ポッドキャスト（バッチ 3：再生ページ）
  @override
  String get podcastPlayAction => '再生';
  @override
  String get podcastPauseAction => '一時停止';
  @override
  String get podcastResumeAction => '再開';
  @override
  String get podcastPreviousSentence => '前の文';
  @override
  String get podcastNextSentence => '次の文';
  @override
  String get podcastRateLabel => '再生速度';
  @override
  String podcastSentenceCounter(int current, int total) => '$current / $total 文目';
  @override
  String podcastPlaybackTime(String elapsed, String total) =>
      '再生済み（目安）$elapsed / 全体 $total';
  @override
  String podcastResumeFromSentence(int sentence) => '$sentence 文目から続きを再生';
  @override
  String podcastResumeHashMismatch(int sentence) =>
      '原稿が変わったため、$sentence 文目（段落の先頭）から続きを再生します';
  @override
  String podcastResumeClamped(int sentence) =>
      '前回の位置が範囲外だったため、$sentence 文目に移動しました';
  @override
  String get podcastFinishedNotice => '最後まで再生しました。保存した進捗は消去されました';
  @override
  String get podcastAnnotateHint => '長押しまたはドラッグで原稿を選択し、注釈や質問ができます';
  @override
  String get podcastAndroidPauseNote =>
      'このシステムの読み上げは文中での一時停止に対応していません。一時停止後に再生すると、現在の文の先頭から読み直します';
  @override
  String get podcastNotReady => 'このポッドキャストはまだ準備できていません。生成が完了すると再生できます';
  @override
  String get podcastProgressLabel => '再生の進捗';
  @override
  String get podcastNotificationDeniedNotice =>
      '通知の権限がオフです：再生はそのまま使えますが、メディアコントロールが通知バーやロック画面に表示されない場合があります';

}
