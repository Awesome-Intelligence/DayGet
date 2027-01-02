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
  String get demoStripLabel => 'Example · highlight to ask';
  @override
  String get demoStripText => 'Plants turn light into chemical energy.';
  @override
  String get demoStripHighlight => 'turn light into chemical energy';
  @override
  String get demoStripQuestion => 'What does chemical energy mean here?';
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
  String get batchAsking => 'Answering all…';
  @override
  String batchAskTogether(int count) => 'Ask all $count';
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
      'No answer yet. Use "Ask all" below to ask them together';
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
  String get documentDefaultQuestion =>
      'Please summarize the main points of this document.';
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
      'Swipe left on an annotation to delete';
  @override
  String get deleteHintDismiss => 'Got it';
  @override
  String get reviewSummaryTitle => 'Review summary';
  @override
  String get reviewTotalLabel => 'Total';
  @override
  String get reviewAnsweredLabel => 'Answered';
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
      'Answering all failed: $errorMessage (annotations and questions are kept; try again later)';
  @override
  String get batchParseFailed =>
      'Could not parse the answers (annotations and questions are kept; try again later)';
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

  @override
  String get homeContinueTitle => 'Continue learning';
  @override
  String get newChatAction => 'New chat';
  @override
  String get homeEmptyGuide =>
      'No conversations yet. Pick a question below or start a new chat.';
  @override
  String homeAnnotationCounts(int pending, int answered) =>
      'No answer $pending · Answered $answered';
  @override
  String get sidebarNoConversations => 'No conversations yet';
  @override
  String get pinConversation => 'Pin';
  @override
  String get pinnedSectionTitle => 'Pinned';
  @override
  String get recentSectionTitle => 'Recent';
  @override
  String get unpinConversation => 'Unpin';
  @override
  String get renameConversation => 'Rename';
  @override
  String get deleteConversationConfirmTitle => 'Delete this conversation?';
  @override
  String get deleteConversationConfirmMessage =>
      'All messages, annotations and reference material in this conversation will be permanently deleted. This cannot be undone.';

  @override
  String get copyAnswerAction => 'Copy answer';
  @override
  String get copiedFeedback => 'Copied';
  @override
  String get regenerateAction => 'Regenerate';
  @override
  String get readAloudAction => 'Read aloud';
  @override
  String get stopAloudAction => 'Stop reading';
  @override
  String get speakingIndicator => 'Reading aloud…';
  @override
  String get ttsNothingToRead => 'Nothing in this answer can be read aloud';
  @override
  String get ttsUnavailable => 'System read-aloud is not available on this device';
  @override
  String get editQuestionAction => 'Edit question';
  @override
  String get editQuestionHint => 'Edit your question';
  @override
  String get editCancelAction => 'Cancel';
  @override
  String get editSaveAction => 'Update & answer again';
  @override
  String get regenerateConfirmTitle => 'Regenerate this answer?';
  @override
  String regenerateConfirmMessage(int count) =>
      'The new answer replaces this answer and the $count message(s) after it; the original answer and what follows will be deleted. This cannot be undone.';
  @override
  String get editConfirmTitle => 'Update and answer again?';
  @override
  String editConfirmMessage(int count) =>
      'The $count message(s) after this question, including the original answer, will be deleted. The new answer replaces the original answer and everything after it. This cannot be undone.';
  @override
  String get confirmEditAction => 'Delete & answer';
  @override
  String get detachedSourceMissing => 'Source answer deleted';
  // 播客（批 2：生成 + 播客库）
  @override
  String get homePodcastSubtitle =>
      'Type a topic and generate a spoken-word podcast script';
  @override
  String get podcastLibraryTitle => 'Podcasts';
  @override
  String get podcastCreateAction => 'New podcast';
  @override
  String get podcastGenerateTitle => 'New podcast';
  @override
  String get podcastEmptyTitle => 'No podcasts yet';
  @override
  String get podcastEmptySubtitle =>
      'Enter a topic and let AI write a script you can listen to.';
  @override
  String podcastStorageUsage(int count, String size) =>
      '${count == 1 ? '1 episode' : '$count episodes'} · $size used';
  @override
  String get podcastTopicLabel => 'Topic';
  @override
  String get podcastTopicHint => 'e.g. Why is the sky blue?';
  @override
  String get podcastTopicRequired => 'Enter a topic first';
  @override
  String get podcastDurationTitle => 'Length';
  @override
  String get podcastDepthTitle => 'Depth';
  @override
  String podcastDurationMinutes(int minutes) => '$minutes min';
  @override
  String podcastDurationTag(int minutes, String expected) =>
      '$minutes min · about $expected';
  @override
  String get podcastDepthIntro => 'Beginner';
  @override
  String get podcastDepthAdvanced => 'Advanced';
  @override
  String podcastItemMeta(String? topic, String dateLabel, int sentences) {
    final parts = <String>[
      if (topic != null && topic.trim().isNotEmpty) topic,
      dateLabel,
      sentences == 1 ? '1 sentence' : '$sentences sentences',
    ];
    return parts.join(' · ');
  }
  @override
  String podcastDetailStats(String dateLabel, int sentences, int chars) =>
      '$dateLabel · ${sentences == 1 ? '1 sentence' : '$sentences sentences'} · $chars chars';
  @override
  String podcastTopicLine(String topic) => 'Topic: $topic';
  @override
  String get podcastGenerateAction => 'Generate script';
  @override
  String get podcastGeneratingTitle => 'Writing the script…';
  @override
  String get podcastGeneratingHint =>
      'Writing a spoken script for the selected length and depth. It usually takes under a minute. You can leave this page; it will appear in your library when done.';
  @override
  String get podcastErrorNotConfigured =>
      'AI is not set up or consented yet. Check Settings and try again.';
  @override
  String get podcastErrorNetwork =>
      'Network connection failed. Check your network and try again.';
  @override
  String get podcastErrorModel =>
      'The model failed to generate the script. Please try again.';
  @override
  String get podcastErrorModelAuth =>
      'The API key is invalid or has no permission. Check Settings and try again.';
  @override
  String get podcastGeneratedNotice => 'Generated and saved to your library';
  @override
  String get podcastDeletedNotice => 'Podcast deleted';
  @override
  String get podcastEpisodeMissing =>
      'This podcast was deleted or no longer exists';
  @override
  String get podcastDeleteConfirmTitle => 'Delete this podcast?';
  @override
  String podcastDeleteConfirmMessage(String title) =>
      '"$title" will be removed from your library. This cannot be undone.';

  // Podcast playback (batch 3)
  @override
  String get podcastPlayAction => 'Play';
  @override
  String get podcastPauseAction => 'Pause';
  @override
  String get podcastResumeAction => 'Resume';
  @override
  String get podcastPreviousSentence => 'Previous sentence';
  @override
  String get podcastNextSentence => 'Next sentence';
  @override
  String get podcastRateLabel => 'Speed';
  @override
  String podcastSentenceCounter(int current, int total) =>
      'Sentence $current of $total';
  @override
  String podcastPlaybackTime(String elapsed, String total) =>
      'About $elapsed played of $total';
  @override
  String podcastResumeFromSentence(int sentence) =>
      'Continuing from sentence $sentence';
  @override
  String podcastResumeHashMismatch(int sentence) =>
      'The script changed; continuing from sentence $sentence (start of its paragraph)';
  @override
  String podcastResumeClamped(int sentence) =>
      'The saved position was out of range; moved to sentence $sentence';
  @override
  String get podcastFinishedNotice => 'Finished. Saved progress was cleared';
  @override
  String get podcastAnnotateHint =>
      'Long-press or drag to highlight and ask about the script';
  @override
  String get podcastAndroidPauseNote =>
      'System speech cannot pause mid-sentence here: after pausing, playback restarts from the beginning of the current sentence';
  @override
  String get podcastNotReady =>
      'This podcast is not ready yet. It can be played once generation finishes';
  @override
  String get podcastProgressLabel => 'Playback progress';
  @override
  String get podcastNotificationDeniedNotice =>
      'Notification permission is off: playback still works, but media controls may not appear in the notification bar or lock screen';

}
