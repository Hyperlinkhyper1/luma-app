/// The writing in an entry: light Markdown plus `[[links]]` to other entries.
library;

final storyLinkPattern = RegExp(r'\[\[([^\[\]|\n]+)(?:\|([^\[\]\n]+))?\]\]');

enum StoryBlockKind { paragraph, heading, bullet, quote }

class StoryBlock {
  const StoryBlock(this.kind, this.spans);
  final StoryBlockKind kind;
  final List<StorySpan> spans;
}

class StorySpan {
  const StorySpan(
    this.text, {
    this.bold = false,
    this.italic = false,
    this.link,
  });

  final String text;
  final bool bold;
  final bool italic;

  /// The name of the entry it points at.
  final String? link;
}

abstract final class StoryText {
  static List<StoryBlock> parse(String source) {
    final blocks = <StoryBlock>[];
    final paragraph = <String>[];
    void flush() {
      if (paragraph.isEmpty) return;
      blocks.add(
        StoryBlock(StoryBlockKind.paragraph, spansOf(paragraph.join('\n'))),
      );
      paragraph.clear();
    }

    for (final raw in source.split('\n')) {
      final line = raw.trimRight();
      final marked = _marker.firstMatch(line);
      if (line.trim().isEmpty) {
        flush();
      } else if (marked != null) {
        flush();
        final kind = switch (marked[1]![0]) {
          '#' => StoryBlockKind.heading,
          '>' => StoryBlockKind.quote,
          _ => StoryBlockKind.bullet,
        };
        blocks.add(StoryBlock(kind, spansOf(marked[2]!)));
      } else {
        paragraph.add(line);
      }
    }
    flush();
    return blocks;
  }

  static final _marker = RegExp(r'^\s*(#{1,6}|>|[-*])\s+(.+)$');
  static final _inline = RegExp(
    '${storyLinkPattern.pattern}|\\*\\*(.+?)\\*\\*(?!\\*)|\\*([^*\\s][^*]*?)\\*',
    dotAll: true,
  );

  static List<StorySpan> spansOf(
    String text, {
    bool bold = false,
    bool italic = false,
  }) {
    final spans = <StorySpan>[];
    var at = 0;
    for (final match in _inline.allMatches(text)) {
      if (match.start > at) {
        spans.add(
          StorySpan(
            text.substring(at, match.start),
            bold: bold,
            italic: italic,
          ),
        );
      }
      if (match[1] case final target?) {
        spans.add(
          StorySpan(
            (match[2] ?? target).trim(),
            bold: bold,
            italic: italic,
            link: target.trim(),
          ),
        );
      } else if (match[3] case final strong?) {
        spans.addAll(spansOf(strong, bold: true, italic: italic));
      } else {
        spans.addAll(spansOf(match[4]!, bold: bold, italic: true));
      }
      at = match.end;
    }
    if (at < text.length) {
      spans.add(StorySpan(text.substring(at), bold: bold, italic: italic));
    }
    return spans;
  }

  /// The names [text] links to, in lower case.
  static Set<String> linksIn(String text) => {
    for (final match in storyLinkPattern.allMatches(text))
      match[1]!.trim().toLowerCase(),
  };

  /// [text] with every link to [from] pointing at [to].
  static String renameLinks(String text, String from, String to) =>
      text.replaceAllMapped(storyLinkPattern, (match) {
        if (match[1]!.trim().toLowerCase() != from.toLowerCase()) {
          return match[0]!;
        }
        final label = match[2];
        return label == null ? '[[$to]]' : '[[$to|$label]]';
      });

  /// A name without the characters that would break a link to it.
  static String cleanName(String name) =>
      name.replaceAll(RegExp(r'[\[\]|\n\r]'), ' ').trim();

  /// Chinese has no spaces between words, so each character counts as one.
  static int wordCount(String text) => _word.allMatches(text).length;

  static final _word = RegExp(
    r"[\u3400-\u9fff]|[^\s\u3400-\u9fff.,;:!?()\[\]|#>*\-–—\u3000-\u303f\uff00-\uffef]+",
  );
}
