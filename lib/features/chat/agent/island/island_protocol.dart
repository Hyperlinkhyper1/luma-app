import 'package:desktop_multi_window/desktop_multi_window.dart';

import '../../live/live_moon.dart';

/// The island lives in a window of its own, with its own engine. It only
/// draws an [IslandState] and reports what was tapped; the agent in the main
/// window does the work.
const islandMainChannel = WindowMethodChannel(
  'luma/island/main',
  mode: ChannelMode.unidirectional,
);

const islandWindowKind = 'luma-island';

/// Main window to island.
const islandUpdate = 'island_update';
const islandLevel = 'island_level';

/// Island to main window.
const islandReady = 'ready';
const islandAsk = 'ask';
const islandTalk = 'talk';
const islandWatch = 'watch';
const islandSnooze = 'snooze';
const islandOpenLuma = 'openLuma';
const islandOpenChat = 'openChat';
const islandStartOver = 'startOver';
const islandDismiss = 'dismiss';
const islandMoved = 'moved';

/// How the agent's screen watching stands, as the island shows it.
enum IslandEye { off, watching, paused }

class IslandNotice {
  const IslandNotice({required this.id, required this.text, this.title});

  final String id;
  final String text;
  final String? title;
}

/// Everything the island shows.
class IslandState {
  const IslandState({
    this.visible = true,
    this.locale = 'en',
    this.accent = 0xFFB9A5FF,
    this.x = 0.5,
    this.mood = LiveMood.idle,
    this.eye = IslandEye.off,
    this.canLook = false,
    this.canTalk = false,
    this.status = '',
    this.question,
    this.reply,
    this.replyFailed = false,
    this.draft = '',
    this.notice,
    this.suggestions = const [],
  });

  factory IslandState.fromJson(Map<String, dynamic> json) {
    final notice = json['notice'];
    return IslandState(
      visible: json['visible'] != false,
      locale: json['locale'] as String? ?? 'en',
      accent: (json['accent'] as num?)?.toInt() ?? 0xFFB9A5FF,
      x: (json['x'] as num?)?.toDouble() ?? 0.5,
      mood: LiveMood.values.asNameMap()[json['mood']] ?? LiveMood.idle,
      eye: IslandEye.values.asNameMap()[json['eye']] ?? IslandEye.off,
      canLook: json['canLook'] == true,
      canTalk: json['canTalk'] == true,
      status: json['status'] as String? ?? '',
      question: json['question'] as String?,
      reply: json['reply'] as String?,
      replyFailed: json['replyFailed'] == true,
      draft: json['draft'] as String? ?? '',
      notice: notice is Map
          ? IslandNotice(
              id: notice['id'] as String,
              text: notice['text'] as String,
              title: notice['title'] as String?,
            )
          : null,
      suggestions: [
        for (final item in json['suggestions'] as List? ?? const [])
          if (item is String) item,
      ],
    );
  }

  /// False while something covers the whole screen, such as a game or film.
  final bool visible;
  final String locale;
  final int accent;

  /// Where along the top edge the island sits, 0 to 1.
  final double x;
  final LiveMood mood;
  final IslandEye eye;

  /// Whether a question can take the screen along at all.
  final bool canLook;
  final bool canTalk;

  /// One line on what the agent is up to.
  final String status;
  final String? question;
  final String? reply;
  final bool replyFailed;
  final String draft;
  final IslandNotice? notice;
  final List<String> suggestions;

  Map<String, dynamic> toJson() => {
    'visible': visible,
    'locale': locale,
    'accent': accent,
    'x': x,
    'mood': mood.name,
    'eye': eye.name,
    'canLook': canLook,
    'canTalk': canTalk,
    'status': status,
    'question': question,
    'reply': reply,
    'replyFailed': replyFailed,
    'draft': draft,
    if (notice case final notice?)
      'notice': {'id': notice.id, 'text': notice.text, 'title': notice.title},
    'suggestions': suggestions,
  };
}

/// What tapping things on the island does.
abstract class IslandActions {
  void ask(String text, {required bool look});
  void talk();
  void watch();
  void snooze();
  void openLuma();
  void openChat();
  void startOver();
  void dismissNotice();
}
