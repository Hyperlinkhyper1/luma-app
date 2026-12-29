import '../../../../../l10n/app_localizations.dart';
import '../homescreen_models.dart';
import '../logic/templates.dart';

String widgetName(L t, HomeWidgetType type) => switch (type) {
  HomeWidgetType.sky => t.homescreenWidgetSky,
  HomeWidgetType.moon => t.homescreenWidgetMoon,
  HomeWidgetType.calendar => t.homescreenWidgetCalendar,
  HomeWidgetType.weather => t.homescreenWidgetWeather,
  HomeWidgetType.media => t.homescreenWidgetMedia,
  HomeWidgetType.clock => t.homescreenWidgetClock,
  HomeWidgetType.analogClock => t.homescreenWidgetAnalogClock,
  HomeWidgetType.system => t.homescreenWidgetSystem,
  HomeWidgetType.note => t.homescreenWidgetNote,
  HomeWidgetType.photo => t.homescreenWidgetPhoto,
};

String designName(L t, TaskbarDesign design) => switch (design) {
  TaskbarDesign.dock => t.homescreenBarDock,
  TaskbarDesign.classic => t.homescreenBarClassic,
  TaskbarDesign.islands => t.homescreenBarIslands,
  TaskbarDesign.player => t.homescreenBarPlayer,
  TaskbarDesign.minimal => t.homescreenBarMinimal,
  TaskbarDesign.retro => t.homescreenBarRetro,
};

String templateName(L t, HomeTemplate template) => switch (template) {
  HomeTemplate.evening => t.homescreenTemplateEvening,
  HomeTemplate.minimal => t.homescreenTemplateMinimal,
  HomeTemplate.retro => t.homescreenTemplateRetro,
};

/// What the shortcuts of a template are called, by their symbol.
String templateShortcutName(L t, String symbol) => switch (symbol) {
  'music' => t.homescreenAppMusic,
  'image' => t.homescreenAppPictures,
  'document' => t.homescreenAppDocuments,
  'download' => t.homescreenAppDownloads,
  'calculate' => t.homescreenAppCalculator,
  'settings' => t.homescreenAppSettings,
  'code' => 'PowerShell',
  _ => 'Paint',
};

/// The size, colours and other settings a design looks best with.
TaskbarConfig designDefaults(TaskbarConfig bar, TaskbarDesign design) {
  final retro = design == TaskbarDesign.retro;
  final wasRetro = bar.design == TaskbarDesign.retro;
  return bar.copyWith(
    enabled: true,
    design: design,
    size: switch (design) {
      TaskbarDesign.dock => 60,
      TaskbarDesign.classic => 48,
      TaskbarDesign.islands => 52,
      TaskbarDesign.player => 94,
      TaskbarDesign.minimal => 34,
      TaskbarDesign.retro => 40,
    },
    radius: design == TaskbarDesign.player ? 10 : 16,
    background: retro
        ? 0xFFC9C5BA
        : wasRetro
        ? 0xFF1C1C20
        : null,
    foreground: retro
        ? 0xFF1E1E22
        : wasRetro
        ? 0xFFFFFFFF
        : null,
    opacity: switch (design) {
      TaskbarDesign.minimal => 0.45,
      TaskbarDesign.retro || TaskbarDesign.player => 1,
      _ => 0.92,
    },
  );
}
