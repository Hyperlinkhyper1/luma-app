import 'package:intl/intl.dart';

import '../../../../../l10n/app_localizations.dart';
import '../data/storymaker_database.dart';
import '../model/book_model.dart';
import '../model/map_mark.dart';
import '../model/story_kind.dart';

/// One of them: "Character".
String storyKindLabel(L t, StoryKind kind) => switch (kind) {
  StoryKind.character => t.storyKindCharacter,
  StoryKind.country => t.storyKindCountry,
  StoryKind.city => t.storyKindCity,
  StoryKind.place => t.storyKindPlace,
  StoryKind.faction => t.storyKindFaction,
  StoryKind.species => t.storyKindSpecies,
  StoryKind.item => t.storyKindItem,
  StoryKind.tech => t.storyKindTech,
  StoryKind.event => t.storyKindEvent,
  StoryKind.scene => t.storyKindScene,
  StoryKind.note => t.storyKindNote,
};

/// All of them: "Characters".
String storyKindPlural(L t, StoryKind kind) => switch (kind) {
  StoryKind.character => t.storyKindCharacters,
  StoryKind.country => t.storyKindCountries,
  StoryKind.city => t.storyKindCities,
  StoryKind.place => t.storyKindPlaces,
  StoryKind.faction => t.storyKindFactions,
  StoryKind.species => t.storyKindSpeciesPlural,
  StoryKind.item => t.storyKindItems,
  StoryKind.tech => t.storyKindTechPlural,
  StoryKind.event => t.storyKindEvents,
  StoryKind.scene => t.storyKindScenes,
  StoryKind.note => t.storyKindNotes,
};

/// The name of a detail or a stat.
String storyTermLabel(L t, String name) => switch (StoryTerm.parse(name)) {
  null => name,
  StoryTerm.age => t.storyTermAge,
  StoryTerm.occupation => t.storyTermOccupation,
  StoryTerm.status => t.commonStatus,
  StoryTerm.goal => t.storyTermGoal,
  StoryTerm.capital => t.storyTermCapital,
  StoryTerm.government => t.storyTermGovernment,
  StoryTerm.population => t.storyTermPopulation,
  StoryTerm.language => t.storyTermLanguage,
  StoryTerm.currency => t.storyTermCurrency,
  StoryTerm.leader => t.storyTermLeader,
  StoryTerm.trade => t.storyTermTrade,
  StoryTerm.climate => t.storyTermClimate,
  StoryTerm.dangers => t.storyTermDangers,
  StoryTerm.founded => t.storyTermFounded,
  StoryTerm.lifespan => t.storyTermLifespan,
  StoryTerm.habitat => t.storyTermHabitat,
  StoryTerm.traits => t.storyTermTraits,
  StoryTerm.owner => t.storyTermOwner,
  StoryTerm.origin => t.storyTermOrigin,
  StoryTerm.powers => t.storyTermPowers,
  StoryTerm.inventor => t.storyTermInventor,
  StoryTerm.effect => t.storyTermEffect,
  StoryTerm.cost => t.storyTermCost,
  StoryTerm.outcome => t.storyTermOutcome,
  StoryTerm.pointOfView => t.storyTermPointOfView,
  StoryTerm.strength => t.storyTermStrength,
  StoryTerm.agility => t.storyTermAgility,
  StoryTerm.endurance => t.storyTermEndurance,
  StoryTerm.intellect => t.storyTermIntellect,
  StoryTerm.charisma => t.storyTermCharisma,
  StoryTerm.magic => t.storyTermMagic,
  StoryTerm.military => t.storyTermMilitary,
  StoryTerm.economy => t.storyTermEconomy,
  StoryTerm.stability => t.storyTermStability,
  StoryTerm.culture => t.storyTermCulture,
  StoryTerm.science => t.storyTermScience,
  StoryTerm.power => t.storyTermPower,
  StoryTerm.rarity => t.storyTermRarity,
  StoryTerm.reliability => t.storyTermReliability,
};

/// Read as "A is … B": "friend of", "requires".
String storyRelationLabel(L t, String relation) =>
    switch (StoryRelation.parse(relation)) {
      null => relation,
      StoryRelation.friend => t.storyRelationFriend,
      StoryRelation.ally => t.storyRelationAlly,
      StoryRelation.enemy => t.storyRelationEnemy,
      StoryRelation.rival => t.storyRelationRival,
      StoryRelation.spouse => t.storyRelationSpouse,
      StoryRelation.sibling => t.storyRelationSibling,
      StoryRelation.colleague => t.storyRelationColleague,
      StoryRelation.parent => t.storyRelationParent,
      StoryRelation.child => t.storyRelationChild,
      StoryRelation.mentor => t.storyRelationMentor,
      StoryRelation.student => t.storyRelationStudent,
      StoryRelation.ruler => t.storyRelationRuler,
      StoryRelation.subject => t.storyRelationSubject,
      StoryRelation.member => t.storyRelationMember,
      StoryRelation.group => t.storyRelationGroup,
      StoryRelation.owner => t.storyRelationOwner,
      StoryRelation.property => t.storyRelationProperty,
      StoryRelation.takesPart => t.storyRelationTakesPart,
      StoryRelation.participant => t.storyRelationParticipant,
      StoryRelation.requires => t.storyRelationRequires,
      StoryRelation.unlocks => t.storyRelationUnlocks,
    };

String storyProgressLabel(L t, int progress) => switch (progress) {
  0 => t.storyProgressIdea,
  1 => t.storyProgressDraft,
  _ => t.commonDone,
};

String chapterStatusLabel(L t, ChapterStatus status) => switch (status) {
  ChapterStatus.outline => t.storyChapterStatusOutline,
  ChapterStatus.draft => t.storyChapterStatusDraft,
  ChapterStatus.revised => t.storyChapterStatusRevised,
  ChapterStatus.done => t.storyChapterStatusDone,
};

String bookFontLabel(L t, BookFont font) => switch (font) {
  BookFont.serif => t.storyFontSerif,
  BookFont.sans => t.storyFontSans,
  BookFont.mono => t.storyFontMono,
};

String bookFormatLabel(L t, BookExportFormat format) => switch (format) {
  BookExportFormat.docx => t.storyFormatDocx,
  BookExportFormat.pdf => t.storyFormatPdf,
  BookExportFormat.markdown => t.storyFormatMarkdown,
  BookExportFormat.txt => t.storyFormatTxt,
};

String storyMonthName(L t, StoryCalendar calendar, int month) {
  if (calendar.months.isEmpty) {
    return DateFormat.MMMM(
      t.localeName,
    ).format(DateTime(2000, month.clamp(1, 12)));
  }
  return month <= calendar.months.length
      ? calendar.months[month - 1]
      : '$month';
}

String storyYear(L t, StoryCalendar calendar, int year) {
  final before = calendar.before.isEmpty ? t.storyBeforeEra : calendar.before;
  return year < 0
      ? '${-year} $before'
      : calendar.after.isEmpty
      ? '$year'
      : '$year ${calendar.after}';
}

/// "3 March 1024", "1024 – 1030", or null without a year.
String? storyDate(L t, StoryCalendar calendar, StoryEntry event) {
  final year = event.year;
  if (year == null) return null;
  final month = event.month;
  final start = [
    if (month != null && event.day != null) '${event.day}',
    if (month != null) storyMonthName(t, calendar, month),
    storyYear(t, calendar, year),
  ].join(' ');
  final end = event.endYear;
  return end == null || end == year
      ? start
      : '$start – ${storyYear(t, calendar, end)}';
}

extension MapStyleLabel on MapStyle {
  String label(L t) => switch (this) {
    MapStyle.atlas => t.storyStyleAtlas,
    MapStyle.modern => t.storyStyleModern,
    MapStyle.pirate => t.storyStylePirate,
    MapStyle.ink => t.storyStyleInk,
  };
}

extension MapLineLabel on MapLine {
  String label(L t) => switch (this) {
    MapLine.river => t.storyLineRiver,
    MapLine.road => t.storyLineRoad,
    MapLine.route => t.storyLineRoute,
    MapLine.border => t.storyLineBorder,
  };
}

extension MapGroundLabel on MapGround {
  String label(L t) => switch (this) {
    MapGround.grass => t.storyGroundGrass,
    MapGround.sand => t.storyGroundSand,
    MapGround.rock => t.storyGroundRock,
    MapGround.snow => t.storyGroundSnow,
    MapGround.swamp => t.storyGroundSwamp,
    MapGround.forest => t.storyGroundForest,
    MapGround.jungle => t.storyGroundJungle,
    MapGround.desert => t.storyGroundDesert,
    MapGround.tundra => t.storyGroundTundra,
    MapGround.lake => t.storyGroundLake,
    MapGround.shallow => t.storyGroundShallow,
    MapGround.deep => t.storyGroundDeep,
  };
}

extension MapPenLabel on MapPen {
  String label(L t) => switch (this) {
    MapPen.ink => t.storyPenInk,
    MapPen.brown => t.storyPenBrown,
    MapPen.red => t.storyPenRed,
    MapPen.yellow => t.storyPenYellow,
    MapPen.green => t.storyPenGreen,
    MapPen.blue => t.storyPenBlue,
    MapPen.white => t.storyPenWhite,
  };
}

extension MapScatterLabel on MapScatter {
  String label(L t) => switch (this) {
    MapScatter.mountains => t.storyScatterMountains,
    MapScatter.hills => t.storyScatterHills,
    MapScatter.forest => t.storyScatterForest,
    MapScatter.pines => t.storyScatterPines,
    MapScatter.palms => t.storyScatterPalms,
    MapScatter.marsh => t.storyScatterMarsh,
    MapScatter.dunes => t.storyScatterDunes,
    MapScatter.waves => t.storyScatterWaves,
    MapScatter.clear => t.storyScatterClear,
  };
}

extension MapSymbolLabel on MapSymbol {
  String label(L t) => switch (this) {
    MapSymbol.city => t.storySymbolCity,
    MapSymbol.castle => t.storySymbolCastle,
    MapSymbol.village => t.storySymbolVillage,
    MapSymbol.tower => t.storySymbolTower,
    MapSymbol.ruins => t.storySymbolRuins,
    MapSymbol.temple => t.storySymbolTemple,
    MapSymbol.harbor => t.storySymbolHarbor,
    MapSymbol.lighthouse => t.storySymbolLighthouse,
    MapSymbol.mine => t.storySymbolMine,
    MapSymbol.camp => t.storySymbolCamp,
    MapSymbol.battle => t.storySymbolBattle,
    MapSymbol.volcano => t.storySymbolVolcano,
    MapSymbol.ship => t.storySymbolShip,
    MapSymbol.serpent => t.storySymbolSerpent,
    MapSymbol.whirlpool => t.storySymbolWhirlpool,
    MapSymbol.compass => t.storySymbolCompass,
    MapSymbol.skull => t.storySymbolSkull,
    MapSymbol.cross => t.storySymbolCross,
  };
}
