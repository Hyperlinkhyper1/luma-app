import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/luma_theme.dart';

/// The colours a note card can wear, by the key stored in `Note.color`.
/// Each is a mid-tone hue that is mixed into the theme's own surface, so a
/// card stays readable on every palette and style.
const kNoteColors = <String, Color>{
  'red': Color(0xFFEF7B7B),
  'orange': Color(0xFFF2A65A),
  'yellow': Color(0xFFE9C85A),
  'green': Color(0xFF6FCB8B),
  'teal': Color(0xFF5CC8C0),
  'blue': Color(0xFF6FA8F2),
  'purple': Color(0xFFB08CF2),
  'pink': Color(0xFFF08CC0),
};

/// The hue for a stored colour key, or null for no colour.
Color? noteHue(String? key) => kNoteColors[key];

/// A card's fill: the surface with a little of [hue] mixed in.
Color noteTint(LumaPalette luma, Color hue, {bool hover = false}) {
  final dark = luma.background.computeLuminance() < 0.2;
  final amount = (dark ? 0.13 : 0.2) + (hover ? 0.05 : 0);
  return Color.lerp(luma.surface, hue, amount)!;
}

/// [hue] for icons, ticks and bars drawn on a tinted card: darkened on
/// light themes so pale hues like yellow keep their contrast.
Color noteInk(LumaPalette luma, Color hue) {
  final dark = luma.background.computeLuminance() < 0.2;
  return dark ? hue : Color.lerp(hue, Colors.black, 0.32)!;
}

String noteColorName(L t, String key) => switch (key) {
  'red' => t.notesColorRed,
  'orange' => t.notesColorOrange,
  'yellow' => t.notesColorYellow,
  'green' => t.notesColorGreen,
  'teal' => t.notesColorTeal,
  'blue' => t.notesColorBlue,
  'purple' => t.notesColorPurple,
  'pink' => t.notesColorPink,
  _ => t.notesColorNone,
};
