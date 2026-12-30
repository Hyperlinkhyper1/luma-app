import 'package:flutter/material.dart';

import '../model/story_data.dart';
import '../storymaker_repository.dart';

enum StorySection {
  overview,
  storyline,
  timelines,
  map,
  connections,
  tech,
  stats,
  book,
  entry,
}

/// A page of the story: a section, and which entry, map or timeline in it.
@immutable
class StoryPlaceRef {
  const StoryPlaceRef(this.section, [this.id]);

  final StorySection section;
  final int? id;

  @override
  bool operator ==(Object other) =>
      other is StoryPlaceRef && other.section == section && other.id == id;

  @override
  int get hashCode => Object.hash(section, id);
}

/// Hands the open story to everything on the page.
class StoryDesk extends InheritedWidget {
  const StoryDesk({
    super.key,
    required this.data,
    required this.repository,
    required this.go,
    required super.child,
  });

  final StoryData data;
  final StorymakerRepository repository;
  final ValueChanged<StoryPlaceRef> go;

  void openEntry(int id) => go(StoryPlaceRef(StorySection.entry, id));

  void openBook(int id) => go(StoryPlaceRef(StorySection.book, id));

  static StoryDesk of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<StoryDesk>()!;

  /// For callbacks, which only need it at that moment.
  static StoryDesk read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<StoryDesk>()!;

  @override
  bool updateShouldNotify(StoryDesk oldWidget) =>
      data != oldWidget.data || repository != oldWidget.repository;
}
