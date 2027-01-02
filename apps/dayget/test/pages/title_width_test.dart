import 'dart:convert';

import 'package:dayget/app.dart';
import 'package:dayget/chat/answer_document.dart';
import 'package:dayget/chat/conversation_message.dart';
import 'package:dayget/chat/conversation_repository.dart';
import 'package:dayget/chat/dayget_storage.dart';
import 'package:dayget/pages/chat_page.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart'
    show JsonCodec, MemoryEntityStore, MemoryStorageBackend;
import 'package:kit/kit_ui.dart' show Header, KitSidebar;
import 'package:material_ui/material_ui.dart';

/// 标题按宽度截断（Juno 侧栏轮第 5 条）：同一份完整长标题在窄宽下省略号
/// 截断、宽宽下显示更多；侧栏行 / 首页继续学习行 / 对话页头三处都按实际
/// 宽度单行省略（不再被源头 20/24 字定长砍死）。
const String longTitle = '光合作用发生在叶绿体的哪个部位以及需要哪些条件这是一条长标题呢';

Future<DayGetStorage> _buildStorage(String title) async {
  final store = MemoryEntityStore(const JsonCodec());
  final now = DateTime.now();
  final question = '光合作用发生在哪里？';
  final answer = '叶绿体是光合作用的场所。';
  final document = AnswerDocument.parse(answer, messageId: 'c1-a');
  final repo = ConversationRepository(store);
  await repo.save(
    ConversationMessage(
      id: 'c1-u',
      seq: 1,
      role: MessageRole.user,
      text: question,
      createdAt: now.subtract(const Duration(minutes: 1)),
      conversationId: 'c1',
    ),
  );
  await repo.save(
    ConversationMessage(
      id: 'c1-a',
      seq: 2,
      role: MessageRole.assistant,
      text: answer,
      document: document,
      complete: true,
      createdAt: now,
      conversationId: 'c1',
    ),
  );
  final conversations = MemoryStorageBackend();
  await conversations.write(
    jsonEncode([
      {'id': 'c1', 'title': title, 'updatedAt': '', 'pinned': false},
    ]),
  );
  final consent = MemoryStorageBackend();
  await consent.write('{"aiConsentGiven.anthropic":true}');
  return DayGetStorage(
    chatMessages: store,
    aiConsent: consent,
    conversations: conversations,
  );
}

void _setView(WidgetTester tester, double width) {
  tester.view.physicalSize = Size(width * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

Finder _inSidebar(Finder matching) =>
    find.descendant(of: find.byType(KitSidebar), matching: matching);

Future<void> _openSidebar(WidgetTester tester) async {
  await tester.tap(find.byTooltip('侧边栏'));
  await tester.pumpAndSettle();
}

void main() {
  test('测试标题长度：31 字（超过旧 20/24 字上限，窄屏必截断）', () {
    expect(longTitle.length, 31);
  });

  testWidgets('窄屏 360：侧栏行 / 首页继续学习行 / 对话页头三处按宽度单行省略，不溢出', (tester) async {
    _setView(tester, 360);
    await tester.pumpWidget(DayGetApp(storage: await _buildStorage(longTitle)));
    await tester.pumpAndSettle();

    // 首页「继续学习」行：底座 AppListItem（Expanded + maxLines 1 + ellipsis）。
    final homeTitle = find.descendant(
      of: find.byKey(const ValueKey('home-recent-c1')),
      matching: find.text(longTitle),
    );
    expect(homeTitle, findsOneWidget);
    final homeText = tester.widget<Text>(homeTitle);
    expect(homeText.maxLines, 1);
    expect(homeText.overflow, TextOverflow.ellipsis);
    final homeParagraph = tester.renderObject<RenderParagraph>(homeTitle);
    expect(homeParagraph.didExceedMaxLines, isTrue);
    expect(
      tester.getSize(find.byKey(const ValueKey('home-recent-c1'))).width,
      lessThanOrEqualTo(360),
    );
    expect(tester.takeException(), isNull);

    // 侧栏行：Expanded + maxLines 1 + ellipsis。
    await _openSidebar(tester);
    final sideTitle = _inSidebar(
      find.descendant(
        of: find.byKey(const ValueKey('sidebar-conversation-c1')),
        matching: find.text(longTitle),
      ),
    );
    expect(sideTitle, findsOneWidget);
    final sideText = tester.widget<Text>(sideTitle);
    expect(sideText.maxLines, 1);
    expect(sideText.overflow, TextOverflow.ellipsis);
    expect(
      tester.renderObject<RenderParagraph>(sideTitle).didExceedMaxLines,
      isTrue,
    );
    expect(tester.takeException(), isNull);

    // 点进对话页：页头标题同样单行省略、不挤两侧按钮、不溢出。
    await tester.tap(find.byKey(const ValueKey('sidebar-conversation-c1')));
    await tester.pumpAndSettle();
    expect(find.byType(ChatPage), findsOneWidget);
    final headerTitle = find.descendant(
      of: find.byType(Header),
      matching: find.text(longTitle),
    );
    expect(headerTitle, findsOneWidget);
    final headerText = tester.widget<Text>(headerTitle);
    expect(headerText.maxLines, 1);
    expect(headerText.overflow, TextOverflow.ellipsis);
    expect(
      tester.renderObject<RenderParagraph>(headerTitle).didExceedMaxLines,
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('同标题两宽对比：窄屏 360 省略号截断，宽屏 956 首页行完整显示（显示更多字）', (tester) async {
    // 窄屏 360。
    _setView(tester, 360);
    await tester.pumpWidget(DayGetApp(storage: await _buildStorage(longTitle)));
    await tester.pumpAndSettle();
    final narrowHome = find.descendant(
      of: find.byKey(const ValueKey('home-recent-c1')),
      matching: find.text(longTitle),
    );
    final narrowParagraph = tester.renderObject<RenderParagraph>(narrowHome);
    expect(narrowParagraph.didExceedMaxLines, isTrue);
    final narrowWidth = narrowParagraph.size.width;

    // 宽屏 956（≥840 宽屏常驻侧栏 + 668 内容区）。
    tester.view.physicalSize = const Size(956 * 3, 844 * 3);
    await tester.pumpWidget(DayGetApp(storage: await _buildStorage(longTitle)));
    await tester.pumpAndSettle();
    final wideHome = find.descendant(
      of: find.byKey(const ValueKey('home-recent-c1')),
      matching: find.text(longTitle),
    );
    final wideParagraph = tester.renderObject<RenderParagraph>(wideHome);
    expect(
      wideParagraph.size.width,
      greaterThan(narrowWidth),
      reason: '宽屏首页行可用宽更大，同标题能显示更多字',
    );
    expect(
      wideParagraph.didExceedMaxLines,
      isFalse,
      reason: '31 字标题在宽屏首页行完整显示（窄屏截断）',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('侧栏行窄宽对比：屏宽 430 的侧栏行比 360 宽，显示更多字', (tester) async {
    double sideWidth = 0;
    for (final width in [360.0, 430.0]) {
      _setView(tester, width);
      await tester.pumpWidget(
        DayGetApp(
          key: ValueKey('app-$width'),
          storage: await _buildStorage(longTitle),
        ),
      );
      await tester.pumpAndSettle();
      await _openSidebar(tester);
      final sideTitle = _inSidebar(
        find.descendant(
          of: find.byKey(const ValueKey('sidebar-conversation-c1')),
          matching: find.text(longTitle),
        ),
      );
      final paragraph = tester.renderObject<RenderParagraph>(sideTitle);
      expect(paragraph.didExceedMaxLines, isTrue);
      if (width == 360.0) sideWidth = paragraph.size.width;
      if (width == 430.0) {
        expect(paragraph.size.width, greaterThan(sideWidth));
      }
      expect(tester.takeException(), isNull);
    }
  });
}
