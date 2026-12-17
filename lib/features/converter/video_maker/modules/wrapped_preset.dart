import 'package:flutter/material.dart';

import '../../../../l10n/app_localizations.dart';
import '../model/video_project.dart';
import 'video_module.dart';
import 'wrapped_scenes.dart';

ModuleField _text(
  String id,
  String Function(L t) label, [
  String Function(L t)? initial,
]) =>
    ModuleField(id, ModuleFieldType.text, label, initial: initial);

ModuleField _number(String id, String Function(L t) label, String initial) =>
    ModuleField(id, ModuleFieldType.number, label, initial: (_) => initial);

ModuleField _picture(String id, String Function(L t) label) =>
    ModuleField(id, ModuleFieldType.picture, label);

String _kicker(L t) => t.videoMakerFieldKicker;
String _title(L t) => t.videoMakerFieldTitle;
String _note(L t) => t.videoMakerFieldNote;
String _numberLabel(L t) => t.videoMakerFieldNumber;
String _unit(L t) => t.videoMakerFieldUnit;
String _name(L t) => t.videoMakerFieldName;
String _subtitle(L t) => t.videoMakerFieldSubtitle;
String _pictureLabel(L t) => t.videoMakerFieldPicture;

const _songs = [
  ('Midnight Signal', 'Nova Vale'),
  ('Paper Moons', 'The Lanterns'),
  ('Slow Orbit', 'Nova Vale'),
  ('Neon Garden', 'Kite Season'),
  ('Run the River', 'Marlowe'),
];

const _artists = ['Nova Vale', 'The Lanterns', 'Kite Season', 'Marlowe', 'Juno'];

const _genres = ['Indie pop', 'Hip-hop', 'House', 'R&B', 'Folk'];

const _hours = ['128', '96', '74', '51', '33'];

const _months = [
  '2410', '2890', '3120', '2760', '3480', '4210', //
  '5630', '4870', '3910', '3340', '3650', '4480',
];

/// A music-year recap in the style everyone posts in December. Every module
/// stands on its own, so a video can be any mix of them.
final VideoPreset wrappedPreset = VideoPreset(
  id: 'wrapped',
  icon: Icons.auto_awesome_rounded,
  name: (t) => t.videoMakerWrappedName,
  description: (t) => t.videoMakerWrappedDescription,
  starter: const [
    'wrapped.intro',
    'wrapped.number',
    'wrapped.song',
    'wrapped.topfive',
    'wrapped.artist',
    'wrapped.genres',
    'wrapped.age',
    'wrapped.club',
    'wrapped.summary',
  ],
  transitions: const [
    ClipTransition.circle,
    ClipTransition.rise,
    ClipTransition.stripes,
    ClipTransition.push,
    ClipTransition.zoom,
  ],
  modules: [
    VideoModule(
      id: 'wrapped.intro',
      name: (t) => t.videoMakerModIntro,
      palette: 'night',
      seconds: 3.6,
      paint: paintIntro,
      fields: [
        _text('kicker', _kicker, (t) => t.videoMakerIntroKicker),
        _text('year', (t) => t.videoMakerFieldYear, (_) => '2026'),
        _text('title', _title, (_) => 'Wrapped'),
        _text('name', _name, (t) => t.videoMakerIntroName),
      ],
    ),
    VideoModule(
      id: 'wrapped.number',
      name: (t) => t.videoMakerModNumber,
      palette: 'acid',
      seconds: 4.4,
      poster: 3,
      paint: paintBigNumber,
      fields: [
        _text('kicker', _kicker, (t) => t.videoMakerNumberKicker),
        _number('number', _numberLabel, '48213'),
        _text('unit', _unit, (t) => t.videoMakerNumberUnit),
        _text('note', _note, (t) => t.videoMakerNumberNote),
      ],
    ),
    VideoModule(
      id: 'wrapped.song',
      name: (t) => t.videoMakerModSong,
      palette: 'cream',
      seconds: 4.4,
      paint: paintTopSong,
      fields: [
        _text('kicker', _kicker, (t) => t.videoMakerSongKicker),
        _picture('picture', _pictureLabel),
        _text('title', (t) => t.videoMakerFieldSong, (_) => _songs[0].$1),
        _text('artist', (t) => t.videoMakerFieldArtist, (_) => _songs[0].$2),
        _number('number', _numberLabel, '214'),
        _text('unit', _unit, (t) => t.videoMakerSongUnit),
      ],
    ),
    VideoModule(
      id: 'wrapped.artist',
      name: (t) => t.videoMakerModArtist,
      palette: 'flame',
      seconds: 4.4,
      paint: paintTopArtist,
      fields: [
        _text('kicker', _kicker, (t) => t.videoMakerArtistKicker),
        _picture('picture', _pictureLabel),
        _text('name', (t) => t.videoMakerFieldArtist, (_) => _artists[0]),
        _number('number', _numberLabel, '3204'),
        _text('unit', _unit, (t) => t.videoMakerArtistUnit),
      ],
    ),
    VideoModule(
      id: 'wrapped.album',
      name: (t) => t.videoMakerModAlbum,
      palette: 'zine',
      seconds: 4.4,
      paint: paintTopAlbum,
      fields: [
        _text('kicker', _kicker, (t) => t.videoMakerAlbumKicker),
        _picture('picture', _pictureLabel),
        _text('title', (t) => t.videoMakerFieldAlbum, (_) => 'After Hours Signal'),
        _text('artist', (t) => t.videoMakerFieldArtist, (_) => _artists[0]),
        _number('number', _numberLabel, '1840'),
        _text('unit', _unit, (t) => t.videoMakerAlbumUnit),
      ],
    ),
    VideoModule(
      id: 'wrapped.topfive',
      name: (t) => t.videoMakerModTopFive,
      palette: 'night',
      seconds: 5,
      poster: 3.4,
      paint: paintTopFive,
      fields: [
        _text('title', _title, (t) => t.videoMakerTopFiveTitle),
        for (var i = 1; i <= 5; i++) ...[
          ModuleField('title$i', ModuleFieldType.text, _title,
              initial: (_) => _songs[i - 1].$1, group: '#$i'),
          ModuleField('sub$i', ModuleFieldType.text, _subtitle,
              initial: (_) => _songs[i - 1].$2, group: '#$i'),
          ModuleField('picture$i', ModuleFieldType.picture, _pictureLabel,
              group: '#$i'),
        ],
      ],
    ),
    VideoModule(
      id: 'wrapped.race',
      name: (t) => t.videoMakerModRace,
      palette: 'ocean',
      seconds: 4.6,
      poster: 3.4,
      paint: paintRace,
      fields: [
        _text('title', _title, (t) => t.videoMakerRaceTitle),
        _text('unit', _unit, (t) => t.videoMakerRaceUnit),
        for (var i = 1; i <= 5; i++) ...[
          ModuleField('name$i', ModuleFieldType.text, _name,
              initial: (_) => _artists[i - 1], group: '#$i'),
          ModuleField('number$i', ModuleFieldType.number, _numberLabel,
              initial: (_) => _hours[i - 1], group: '#$i'),
        ],
      ],
    ),
    VideoModule(
      id: 'wrapped.genres',
      name: (t) => t.videoMakerModGenres,
      palette: 'noir',
      seconds: 4.4,
      poster: 3,
      paint: paintGenres,
      fields: [
        _text('title', _title, (t) => t.videoMakerGenresTitle),
        for (var i = 1; i <= 5; i++)
          ModuleField('name$i', ModuleFieldType.text, (_) => '#$i',
              initial: (_) => _genres[i - 1]),
      ],
    ),
    VideoModule(
      id: 'wrapped.evolution',
      name: (t) => t.videoMakerModEvolution,
      palette: 'cream',
      seconds: 4.8,
      poster: 3.4,
      paint: paintEvolution,
      fields: [
        _text('title', _title, (t) => t.videoMakerEvolutionTitle),
        ModuleField('s1', ModuleFieldType.text, (t) => t.videoMakerFieldSeason,
            initial: (t) => t.videoMakerEvolutionS1, group: '#1'),
        ModuleField('m1', ModuleFieldType.text, (t) => t.videoMakerFieldMood,
            initial: (t) => t.videoMakerEvolutionM1, group: '#1'),
        ModuleField('s2', ModuleFieldType.text, (t) => t.videoMakerFieldSeason,
            initial: (t) => t.videoMakerEvolutionS2, group: '#2'),
        ModuleField('m2', ModuleFieldType.text, (t) => t.videoMakerFieldMood,
            initial: (t) => t.videoMakerEvolutionM2, group: '#2'),
        ModuleField('s3', ModuleFieldType.text, (t) => t.videoMakerFieldSeason,
            initial: (t) => t.videoMakerEvolutionS3, group: '#3'),
        ModuleField('m3', ModuleFieldType.text, (t) => t.videoMakerFieldMood,
            initial: (t) => t.videoMakerEvolutionM3, group: '#3'),
      ],
    ),
    VideoModule(
      id: 'wrapped.streak',
      name: (t) => t.videoMakerModStreak,
      palette: 'forest',
      seconds: 4.4,
      poster: 3,
      paint: paintStreak,
      fields: [
        _text('kicker', _kicker, (t) => t.videoMakerStreakKicker),
        _number('number', _numberLabel, '42'),
        _text('unit', _unit, (t) => t.videoMakerStreakUnit),
        _text('note', _note, (t) => t.videoMakerStreakNote),
      ],
    ),
    VideoModule(
      id: 'wrapped.peak',
      name: (t) => t.videoMakerModPeak,
      palette: 'acid',
      seconds: 4.6,
      poster: 3.2,
      paint: paintPeakDay,
      fields: [
        _text('kicker', _kicker, (t) => t.videoMakerPeakKicker),
        _text('date', (t) => t.videoMakerFieldDate, (t) => t.videoMakerPeakDate),
        _number('number', _numberLabel, '612'),
        _text('unit', _unit, (t) => t.videoMakerPeakUnit),
        _text('note', _note, (t) => t.videoMakerPeakNote),
      ],
    ),
    VideoModule(
      id: 'wrapped.age',
      name: (t) => t.videoMakerModAge,
      palette: 'cream',
      seconds: 4.2,
      poster: 3,
      paint: paintAge,
      fields: [
        _text('kicker', _kicker, (t) => t.videoMakerAgeKicker),
        _number('number', _numberLabel, '47'),
        _text('note', _note, (t) => t.videoMakerAgeNote),
      ],
    ),
    VideoModule(
      id: 'wrapped.club',
      name: (t) => t.videoMakerModClub,
      palette: 'violet',
      seconds: 4.8,
      poster: 3.2,
      paint: paintClub,
      fields: [
        _text('kicker', _kicker, (t) => t.videoMakerClubKicker),
        _text('title', _title, (t) => t.videoMakerClubTitle),
        _text('role', (t) => t.videoMakerFieldRole, (t) => t.videoMakerClubRole),
        ModuleField('note', ModuleFieldType.paragraph,
            (t) => t.videoMakerFieldDescription,
            initial: (t) => t.videoMakerClubNote),
        _picture('picture', _pictureLabel),
      ],
    ),
    VideoModule(
      id: 'wrapped.aura',
      name: (t) => t.videoMakerModAura,
      palette: 'bubble',
      seconds: 4.4,
      poster: 3,
      paint: paintAura,
      fields: [
        _text('kicker', _kicker, (t) => t.videoMakerAuraKicker),
        _text('mood1', (t) => t.videoMakerFieldMood, (t) => t.videoMakerAuraMood1),
        _text('mood2', (t) => t.videoMakerFieldMood, (t) => t.videoMakerAuraMood2),
        _text('note', _note, (t) => t.videoMakerAuraNote),
      ],
    ),
    VideoModule(
      id: 'wrapped.fan',
      name: (t) => t.videoMakerModFan,
      palette: 'night',
      seconds: 4.6,
      poster: 3.2,
      paint: paintFan,
      fields: [
        _text('kicker', _kicker, (t) => t.videoMakerFanKicker),
        _number('number', _numberLabel, '0.5'),
        _text('unit', _unit, (_) => '%'),
        _text('note', _note, (t) => t.videoMakerFanNote(_artists[0])),
      ],
    ),
    VideoModule(
      id: 'wrapped.town',
      name: (t) => t.videoMakerModTown,
      palette: 'zine',
      seconds: 4.4,
      poster: 3,
      paint: paintSoundTown,
      fields: [
        _text('kicker', _kicker, (t) => t.videoMakerTownKicker),
        _text('city', (t) => t.videoMakerFieldCity, (t) => t.videoMakerTownCity),
        _text('note', _note, (t) => t.videoMakerTownNote),
        _picture('picture', _pictureLabel),
      ],
    ),
    VideoModule(
      id: 'wrapped.podcast',
      name: (t) => t.videoMakerModPodcast,
      palette: 'forest',
      seconds: 4.4,
      poster: 3,
      paint: paintPodcast,
      fields: [
        _text('kicker', _kicker, (t) => t.videoMakerPodcastKicker),
        _picture('picture', _pictureLabel),
        _text('title', (t) => t.videoMakerFieldShow, (_) => 'Late Night Frequencies'),
        _text('host', (t) => t.videoMakerFieldHost, (_) => 'Sam & Theo'),
        _number('number', _numberLabel, '1420'),
        _text('unit', _unit, (t) => t.videoMakerPodcastUnit),
      ],
    ),
    VideoModule(
      id: 'wrapped.months',
      name: (t) => t.videoMakerModMonths,
      palette: 'cream',
      seconds: 4.6,
      poster: 3.2,
      paint: paintMonths,
      fields: [
        _text('title', _title, (t) => t.videoMakerMonthsTitle),
        _text('note', _note, (t) => t.videoMakerMonthsNote),
        for (var i = 1; i <= 12; i++)
          ModuleField('m$i', ModuleFieldType.number, (_) => '$i',
              initial: (_) => _months[i - 1], group: 'months'),
      ],
    ),
    VideoModule(
      id: 'wrapped.photos',
      name: (t) => t.videoMakerModPhotos,
      palette: 'flame',
      seconds: 4.6,
      poster: 3,
      paint: paintPhotos,
      fields: [
        _text('title', _title, (t) => t.videoMakerPhotosTitle),
        for (var i = 1; i <= 3; i++) ...[
          ModuleField('picture$i', ModuleFieldType.picture, _pictureLabel,
              group: '#$i'),
          ModuleField('sub$i', ModuleFieldType.text,
              (t) => t.videoMakerFieldCaption,
              group: '#$i'),
        ],
      ],
    ),
    VideoModule(
      id: 'wrapped.type',
      name: (t) => t.videoMakerModType,
      palette: 'ocean',
      seconds: 4.8,
      poster: 3.4,
      paint: paintPersonality,
      fields: [
        _text('kicker', _kicker, (t) => t.videoMakerTypeKicker),
        _text('title', _title, (t) => t.videoMakerTypeTitle),
        ModuleField('note', ModuleFieldType.paragraph,
            (t) => t.videoMakerFieldDescription,
            initial: (t) => t.videoMakerTypeNote),
        _picture('picture', _pictureLabel),
      ],
    ),
    VideoModule(
      id: 'wrapped.summary',
      name: (t) => t.videoMakerModSummary,
      palette: 'night',
      seconds: 5.4,
      poster: 3,
      paint: paintSummary,
      fields: [
        _picture('picture', _pictureLabel),
        _text('titleA', _title, (t) => t.videoMakerSummaryArtists),
        for (var i = 1; i <= 5; i++)
          ModuleField('a$i', ModuleFieldType.text, (_) => '$i',
              initial: (_) => _artists[i - 1], group: 'a'),
        _text('titleB', _title, (t) => t.videoMakerSummarySongs),
        for (var i = 1; i <= 5; i++)
          ModuleField('b$i', ModuleFieldType.text, (_) => '$i',
              initial: (_) => _songs[i - 1].$1, group: 'b'),
        _text('unit', _unit, (t) => t.videoMakerSummaryMinutes),
        _number('number', _numberLabel, '48213'),
        _text('titleC', _title, (t) => t.videoMakerSummaryGenre),
        _text('genre', _name, (_) => _genres[0]),
      ],
    ),
    VideoModule(
      id: 'wrapped.outro',
      name: (t) => t.videoMakerModOutro,
      palette: 'night',
      seconds: 3.6,
      paint: paintOutro,
      fields: [
        _text('title', _title, (t) => t.videoMakerOutroTitle),
        _text('note', _note, (t) => t.videoMakerOutroNote),
      ],
    ),
  ],
);
