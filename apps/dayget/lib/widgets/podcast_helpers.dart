import 'package:kit/kit.dart' show PodcastDepth, PodcastEpisode;
import 'package:kit/kit_ui.dart' show DeleteConfirmDialog;
import 'package:material_ui/material_ui.dart';

import '../i18n/dayget_strings.dart';

/// 播客列表 / 详情共用的展示辅助。
String podcastDepthLabel(DayGetStrings s, PodcastDepth depth) =>
    switch (depth) {
      PodcastDepth.intro => s.podcastDepthIntro,
      PodcastDepth.advanced => s.podcastDepthAdvanced,
    };

/// 节目主标题：优先模型给的标题，没有就用主题。
String podcastEpisodeHeadline(PodcastEpisode episode) {
  final title = episode.title?.trim() ?? '';
  return title.isEmpty ? episode.topic : title;
}

/// 删除一期节目前的二次确认（底座 DeleteConfirmDialog，与全仓删除确认一致）。
Future<bool> confirmDeletePodcast(BuildContext context, String title) {
  final s = DayGetStrings.of(context);
  return DeleteConfirmDialog.show(
    context,
    title: s.podcastDeleteConfirmTitle,
    message: s.podcastDeleteConfirmMessage(title),
  );
}
