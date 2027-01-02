import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart'
    show FlutterQuillLocalizations;
import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:path/path.dart' as p;
import 'package:webview_windows/webview_windows.dart' show WebviewController;
import 'profiles/luma_profiles.dart';
import 'app/restart.dart';
import 'sync/server_access.dart';

import 'account/password_reset_page.dart';
import 'account/plan.dart';
import 'app/app_shell.dart';
import 'app/background_memory.dart';
import 'app/splash_screen.dart';
import 'app/third_party_licenses.dart';
import 'app/update/app_version.dart';
import 'app/update/update_gate.dart';
import 'app/update/update_service.dart';
import 'app/window_controls.dart';
import 'l10n/current_l.dart';
import 'lumina/lumina_repository.dart';
import 'lumina/lumina_scope.dart';
import 'features/chat/agent/island/island_protocol.dart';
import 'features/chat/agent/island/island_window.dart';
import 'features/chat/agent/start_with_windows.dart';
import 'features/chat/data/chat_database.dart';
import 'features/chat/sync/chat_sync.dart';
import 'features/chat/data/chat_repository.dart';
import 'features/chat/chat_scope.dart';
import 'features/chat/memory/assistant_memory_repository.dart';
import 'features/chat/memory/assistant_memory_scope.dart';
import 'features/plugins/installed/alerts_112/alerts_112_repository.dart';
import 'features/plugins/installed/alerts_112/alerts_112_scope.dart';
import 'features/plugins/installed/lightning_maps/lightning_maps_repository.dart';
import 'features/plugins/installed/lightning_maps/lightning_maps_scope.dart';
import 'features/plugins/installed/chess_analysis/chess_analysis_repository.dart';
import 'features/plugins/installed/chess_analysis/chess_analysis_scope.dart';
import 'features/plugins/installed/audio_tools/audio_tools_repository.dart';
import 'features/plugins/installed/audio_tools/audio_tools_scope.dart';
import 'features/plugins/installed/auto_clicker/auto_clicker_repository.dart';
import 'features/plugins/installed/auto_clicker/auto_clicker_scope.dart';
import 'features/plugins/installed/mood_journal/data/mood_journal_database.dart';
import 'features/plugins/installed/mood_journal/mood_journal_repository.dart';
import 'features/plugins/installed/mood_journal/mood_journal_scope.dart';
import 'features/plugins/installed/ai_usage/data/ai_usage_database.dart';
import 'features/plugins/installed/ai_usage/ai_usage_cloud_sync.dart';
import 'features/plugins/installed/ai_usage/ai_workbench_repository.dart';
import 'features/plugins/installed/ai_usage/ai_workbench_scope.dart';
import 'features/plugins/installed/ai_usage/ai_usage_repository.dart';
import 'features/plugins/installed/ai_usage/openrouter_price_loader.dart';
import 'features/plugins/installed/ai_usage/ai_usage_scope.dart';
import 'features/plugins/installed/ai_usage/leaderboard/ai_catalog_repository.dart';
import 'features/plugins/installed/ai_usage/leaderboard/ai_catalog_scope.dart';
import 'features/plugins/installed/ai_usage/tests/ai_benchmark_repository.dart';
import 'features/plugins/installed/ai_usage/tests/ai_benchmark_scope.dart';
import 'features/plugins/installed/steam_tools/data/steam_database.dart';
import 'features/plugins/installed/steam_tools/steam_repository.dart';
import 'features/plugins/installed/steam_tools/steam_scope.dart';
import 'features/plugins/installed/steam_tools/cs2_bulk_price_api.dart';
import 'features/plugins/installed/steam_tools/cs2_market_repository.dart';
import 'features/plugins/installed/steam_tools/cs2_price_history_api.dart';
import 'features/plugins/installed/steam_tools/cs2_purchase_history_api.dart';
import 'features/plugins/installed/steam_tools/cs2_market_scope.dart';
import 'features/plugins/installed/device_health/device_health_repository.dart';
import 'features/plugins/installed/device_health/device_health_scope.dart';
import 'features/plugins/installed/command_dashboard/command_dashboard_repository.dart';
import 'features/plugins/installed/command_dashboard/command_dashboard_scope.dart';
import 'features/plugins/installed/account_overview/account_connections_sync.dart';
import 'features/plugins/installed/account_overview/account_overview_repository.dart';
import 'features/plugins/installed/account_overview/account_overview_scope.dart';
import 'features/plugins/installed/mail/data/mail_database.dart';
import 'features/plugins/installed/mail/mail_repository.dart';
import 'features/plugins/installed/mail/mail_scope.dart';
import 'features/plugins/installed/model_viewer/model_viewer_repository.dart';
import 'features/plugins/installed/model_viewer/model_viewer_scope.dart';
import 'features/plugins/installed/account_overview/mc_content_repository.dart';
import 'features/plugins/installed/account_overview/mc_content_scope.dart';
import 'features/plugins/installed/account_overview/youtube_repository.dart';
import 'features/plugins/installed/account_overview/youtube_scope.dart';
import 'features/plugins/installed/account_overview/spotify_repository.dart';
import 'features/plugins/installed/account_overview/spotify_scope.dart';
import 'features/plugins/installed/free_sketch/free_sketch_repository.dart';
import 'features/plugins/installed/free_sketch/free_sketch_scope.dart';
import 'features/plugins/installed/smart_home/smart_home_repository.dart';
import 'features/plugins/installed/smart_home/smart_home_scope.dart';
import 'features/plugins/installed/data_management/data/data_management_database.dart';
import 'features/plugins/installed/data_management/data_management_repository.dart';
import 'features/plugins/installed/airline_tycoon/airline_tycoon_repository.dart';
import 'features/plugins/installed/airline_tycoon/airline_tycoon_scope.dart';
import 'features/plugins/installed/server_tycoon/server_tycoon_repository.dart';
import 'features/plugins/installed/server_tycoon/server_tycoon_scope.dart';
import 'features/plugins/installed/data_management/data_management_scope.dart';
import 'features/passwords/data/password_database.dart';
import 'features/passwords/password_crypto.dart';
import 'features/passwords/password_repository.dart';
import 'features/passwords/password_scope.dart';
import 'features/plugins/data/plugin_database.dart';
import 'l10n/app_localizations.dart';
import 'features/plugins/installed/calendar/calendar_repository.dart';
import 'features/plugins/installed/calendar/calendar_scope.dart';
import 'features/plugins/installed/calendar/data/calendar_database.dart';
import 'features/plugins/installed/bulletin_board/bulletin_board_repository.dart';
import 'features/plugins/installed/bulletin_board/bulletin_board_scope.dart';
import 'features/plugins/installed/bulletin_board/data/bulletin_board_database.dart';
import 'features/plugins/installed/price_tracker/price_tracker_repository.dart';
import 'features/plugins/installed/price_tracker/price_tracker_scope.dart';
import 'features/plugins/installed/qr_code_generator/data/qr_code_database.dart';
import 'features/plugins/installed/qr_code_generator/qr_code_repository.dart';
import 'features/plugins/installed/qr_code_generator/qr_code_scope.dart';
import 'features/plugins/installed/card_wallet/data/card_wallet_database.dart';
import 'features/plugins/installed/card_wallet/card_wallet_repository.dart';
import 'features/plugins/installed/card_wallet/card_wallet_scope.dart';
import 'features/plugins/installed/errands/data/errands_database.dart';
import 'features/plugins/installed/errands/errands_repository.dart';
import 'features/plugins/installed/errands/errands_scope.dart';
import 'features/plugins/installed/school/data/school_database.dart';
import 'features/plugins/installed/school/school_repository.dart';
import 'features/plugins/installed/school/school_scope.dart';
// Shown explicitly: the mind map database declares a `MindMaps` table of its
// own, and School's legacy one is still in the schema until its rows have
// been carried across.
import 'features/plugins/installed/mind_map/data/mind_map_database.dart'
    show MindMapDatabase;
import 'features/plugins/installed/mind_map/migration/school_mind_map_import.dart';
import 'features/plugins/installed/mind_map/mind_map_repository.dart';
import 'features/plugins/installed/mind_map/mind_map_scope.dart';
import 'features/plugins/installed/storymaker/data/storymaker_database.dart'
    show StorymakerDatabase;
import 'features/plugins/installed/storymaker/storymaker_repository.dart';
import 'features/plugins/installed/storymaker/storymaker_scope.dart';
import 'features/plugins/installed/whiteboard/data/whiteboard_database.dart'
    show WhiteboardDatabase;
import 'features/plugins/installed/whiteboard/whiteboard_repository.dart';
import 'features/plugins/installed/whiteboard/whiteboard_scope.dart';
import 'features/plugins/installed/text_library/data/text_library_database.dart';
import 'features/plugins/installed/text_library/text_library_repository.dart';
import 'features/plugins/installed/text_library/text_library_scope.dart';
import 'features/plugins/installed/usage/data/usage_database.dart';
import 'features/plugins/installed/usage/usage_repository.dart';
import 'features/plugins/installed/usage/usage_scope.dart';
import 'features/plugins/installed/wifi_speed_test/wifi_speed_test_repository.dart';
import 'features/plugins/installed/wifi_speed_test/wifi_speed_test_scope.dart';
import 'features/plugins/installed/groceries/data/groceries_database.dart';
import 'features/plugins/installed/groceries/groceries_api.dart';
import 'features/plugins/installed/groceries/groceries_repository.dart';
import 'features/plugins/installed/groceries/groceries_scope.dart';
import 'features/plugins/installed/recipe_book/data/recipe_book_database.dart';
import 'features/plugins/installed/recipe_book/recipe_book_controller.dart';
import 'features/plugins/installed/recipe_book/recipe_book_scope.dart';
import 'features/plugins/installed/team_clipboard/team_clipboard_controller.dart';
import 'features/plugins/installed/team_clipboard/team_clipboard_scope.dart';
import 'features/plugins/installed/minecraft_launcher/data/minecraft_launcher_database.dart';
import 'features/plugins/installed/minecraft_launcher/logic/launcher_prefs.dart';
import 'features/plugins/installed/minecraft_launcher/logic/wardrobe/cosmetics_pass.dart';
import 'features/plugins/installed/minecraft_launcher/logic/wardrobe/game_shop.dart';
import 'features/plugins/installed/minecraft_launcher/logic/wardrobe/wardrobe_store.dart';
import 'features/plugins/installed/minecraft_launcher/minecraft_launcher_repository.dart';
import 'features/plugins/installed/minecraft_launcher/minecraft_launcher_scope.dart';
import 'features/plugins/installed/calculator/calculator_store.dart';
import 'features/plugins/installed/emergency_info_card/emergency_info_card_repository.dart';
import 'features/plugins/installed/emergency_info_card/emergency_info_card_scope.dart';
import 'features/plugins/installed/media_downloader/download_history_store.dart';
import 'features/plugins/installed/nfc_tag_editor/nfc_tag_store.dart';
import 'features/plugins/installed/sftp/sftp_site_store.dart';
import 'features/plugins/installed/transport_tracker/transport_prefs.dart';
import 'features/plugins/installed/worth_counter/worth_counter_store.dart';
import 'features/plugins/installed/gallery/gallery_repository.dart';
import 'features/plugins/installed/gallery/gallery_scope.dart';
import 'features/plugins/installed/plant_care/data/plant_care_database.dart';
import 'features/plugins/installed/plant_care/data/plant_care_repository.dart';
import 'features/plugins/installed/plant_care/plant_care_scope.dart';
import 'features/plugins/installed/music_player/music_player_repository.dart';
import 'features/plugins/installed/music_player/music_player_scope.dart';
import 'features/plugins/installed/sftp/share/device_share_repository.dart';
import 'features/plugins/installed/sftp/share/device_share_scope.dart';
import 'features/plugins/installed/sftp/share/shared_folder.dart';
import 'features/plugins/installed/heirloom_island/heirloom_island_scope.dart';
import 'features/plugins/installed/heirloom_island/logic/heirloom_game.dart';
import 'features/plugins/installed/homescreen_editor/desktop/homescreen_controller.dart';
import 'features/plugins/installed/homescreen_editor/desktop/homescreen_feed.dart';
import 'features/plugins/installed/homescreen_editor/desktop/homescreen_window.dart';
import 'features/plugins/installed/homescreen_editor/homescreen_repository.dart';
import 'features/plugins/installed/homescreen_editor/homescreen_scope.dart';
import 'features/plugins/installed/lan_games/lan_games_repository.dart';
import 'features/plugins/installed/lan_games/lan_games_scope.dart';
import 'features/plugins/plugin_catalog_service.dart';
import 'features/plugins/plugin_repository.dart';
import 'features/plugins/plugin_scope.dart';
import 'features/notes/notebook/notebooks_repository.dart';
import 'features/notes/notes_repository.dart';
import 'features/home/home_repository.dart';
import 'features/home/home_scope.dart';
import 'features/plugins/installed/cloud_files/cloud_files_controller.dart';
import 'features/plugins/installed/cloud_files/cloud_files_scope.dart';
import 'features/plugins/installed/secure_chat/chat_repository.dart'
    as secure_chat;
import 'features/plugins/installed/secure_chat/secure_chat_scope.dart';
import 'family/family_repository.dart';
import 'family/family_scope.dart';
import 'finance/data/database.dart';
import 'finance/finance_repository.dart';
import 'finance/finance_scope.dart';
import 'finance/fx_service.dart';
import 'p2p/peer_sync_controller.dart';
import 'pet/pet_repository.dart';
import 'pet/pet_scope.dart';
import 'pet/pet_window_app.dart';
import 'pet/pet_window_protocol.dart';
import 'p2p/peer_sync_scope.dart';
import 'settings/settings_controller.dart';
import 'settings/settings_scope.dart';
import 'settings/sync_section.dart';
import 'storage/storage_guard.dart';
import 'storage/storage_guard_scope.dart';
import 'sync/sync_collections.dart';
import 'sync/sync_scope.dart';
import 'sync/sync_service.dart';
import 'theme/luma_theme.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    final window = await WindowController.fromCurrentEngine();
    final arguments = decodePetWindowArguments(window.arguments);
    if (arguments['kind'] case petWindowKind ||
        islandWindowKind ||
        homescreenWindowKind) {
      await LumaProfiles.open();
    }
    if (arguments['kind'] == petWindowKind) {
      await runPetWindow(window, arguments);
      return;
    }
    if (arguments['kind'] == islandWindowKind) {
      await runIslandWindow(window, arguments);
      return;
    }
    if (arguments['kind'] == homescreenWindowKind) {
      await runHomescreenWindow(window, arguments);
      return;
    }
  }
  // Before anything reads or writes a file: this decides whose data is open.
  final profiles = await LumaProfiles.open(finishSwitch: true);
  if (Platform.isWindows && !profiles.isFirst) {
    await _keepWebSignInsApart(profiles);
  }
  registerThirdPartyLicenses();
  await initWindowChrome(hidden: args.contains(kStartHiddenArgument));
  final settings = await SettingsController.load();
  final passwordCrypto = await PasswordCrypto.load();
  runApp(LumaApp(settings: settings, passwordCrypto: passwordCrypto));
}

/// Web pages keep who is signed in to them in a folder of their own, which is
/// otherwise the same for every account.
Future<void> _keepWebSignInsApart(LumaProfiles profiles) async {
  try {
    await WebviewController.initializeEnvironment(
      userDataPath: p.join(profiles.directory.path, 'webview'),
    );
  } catch (e) {
    debugPrint('Could not give the web views a folder of their own: $e');
  }
}

class LumaApp extends StatefulWidget {
  const LumaApp({
    super.key,
    required this.settings,
    required this.passwordCrypto,
  });

  final SettingsController settings;
  final PasswordCrypto passwordCrypto;

  @override
  State<LumaApp> createState() => _LumaAppState();
}

class _LumaAppState extends State<LumaApp> {
  Timer? _backendUsageTimer;
  String? _backendUsageAccount;
  late final HomeRepository _homeRepository = HomeRepository();
  late final AppDatabase _db = AppDatabase();
  late final FinanceRepository _repository = FinanceRepository(_db);
  late final PasswordDatabase _passwordDb = PasswordDatabase();
  late final PasswordRepository _passwordRepository = PasswordRepository(
    _passwordDb,
    widget.passwordCrypto,
  );
  late final PluginDatabase _pluginDb = PluginDatabase();
  static const _emergencyInfoCardRepository = EmergencyInfoCardRepository();
  late final PluginRepository _pluginRepository = PluginRepository(
    _pluginDb,
    PluginCatalogService(),
    authToken: () => _sync.authToken,
    serverUrl: () => _sync.serverUrl,
    beforeUninstall: {
      'emergency-info-card': _emergencyInfoCardRepository.disableLockScreen,
      'homescreen-editor': () => _homescreenController.turnOff(),
      'heirloom-island': () => _heirloomGame.remove(),
    },
  );
  late final HeirloomGame _heirloomGame = HeirloomGame();
  late final HomescreenRepository _homescreenRepository =
      HomescreenRepository();
  late final HomescreenFeed _homescreenFeed = HomescreenFeed(
    _homescreenRepository,
  );
  late final HomescreenController _homescreenController = HomescreenController(
    _homescreenRepository,
    _homescreenFeed,
  );
  late final QrCodeDatabase _qrCodeDb = QrCodeDatabase();
  late final QrCodeRepository _qrCodeRepository = QrCodeRepository(_qrCodeDb);
  late final CardWalletDatabase _cardWalletDb = CardWalletDatabase();
  late final CardWalletRepository _cardWalletRepository = CardWalletRepository(
    _cardWalletDb,
  );
  late final ErrandsDatabase _errandsDb = ErrandsDatabase();
  late final ErrandsRepository _errandsRepository = ErrandsRepository(
    _errandsDb,
  );
  late final ChatDatabase _chatDb = ChatDatabase();
  late final ChatRepository _chatRepository = ChatRepository(_chatDb);
  late final BulletinBoardDatabase _bulletinBoardDb = BulletinBoardDatabase();
  late final BulletinBoardRepository _bulletinBoardRepository =
      BulletinBoardRepository(_bulletinBoardDb);
  late final PriceTrackerRepository _priceTrackerRepository =
      PriceTrackerRepository();
  late final CalendarDatabase _calendarDb = CalendarDatabase();
  late final CalendarRepository _calendarRepository = CalendarRepository(
    _calendarDb,
  );
  late final DataManagementDatabase _dataManagementDb =
      DataManagementDatabase();
  late final DataManagementRepository _dataManagementRepository =
      DataManagementRepository(_dataManagementDb);
  late final ServerTycoonRepository _serverTycoonRepository =
      ServerTycoonRepository();
  late final AirlineTycoonRepository _airlineTycoonRepository =
      AirlineTycoonRepository(
        airportMode: Platform.isWindows || Platform.isAndroid,
      );
  late final MoodJournalDatabase _moodJournalDb = MoodJournalDatabase();
  late final MoodJournalRepository _moodJournalRepository =
      MoodJournalRepository(_moodJournalDb);
  late final AiUsageDatabase _aiUsageDb = AiUsageDatabase();
  late final AiUsageRepository _aiUsageRepository = AiUsageRepository(
    _aiUsageDb,
    fetchBackendCalls: () => _sync.backendAiUsageCalls(),
    fetchNewBackendCalls: () => _sync.backendAiUsageCalls(onlyIfChanged: true),
    backendAccount: () =>
        _sync.serverReady ? '${_sync.serverUrl}:${_sync.email}' : null,
    cloudSync: () => _aiUsageCloudSync.syncOnOpen(),
    priceLoader: OpenRouterPriceLoader(),
  );
  late final AiWorkbenchRepository _aiWorkbenchRepository =
      AiWorkbenchRepository();
  late final AssistantMemoryRepository _assistantMemoryRepository =
      AssistantMemoryRepository();
  // Per-device usage totals, shared through the server only on open and on
  // close rather than the collection loop — see AiUsageCloudSync.
  late final AiUsageCloudSync _aiUsageCloudSync = AiUsageCloudSync(
    db: _aiUsageDb,
    store: SyncServiceAiUsageStore(_sync),
  );
  late final SteamDatabase _steamDb = SteamDatabase();
  late final SteamRepository _steamRepository = SteamRepository(
    _steamDb,
    sync: _sync,
    settings: widget.settings,
  );
  late final Cs2MarketRepository _cs2MarketRepository = Cs2MarketRepository(
    _steamDb,
    fetchOfflineSnapshot: () => _sync.getCs2OfflineSnapshot(),
    pushOfflineSnapshot: (snapshot) => _sync.putCs2OfflineSnapshot(snapshot),
    bulkPrices: Cs2BulkPriceApi(),
    historyApi: Cs2PriceHistoryApi(
      usdPerUnit: (currency) async {
        final eur = await FxService.eurPerUnit(currency);
        final usd = await FxService.eurPerUnit('USD');
        return eur == null || usd == null ? null : eur / usd;
      },
    ),
    purchaseHistoryApi: Cs2PurchaseHistoryApi(
      usdPerUnit: (currency) async {
        final eur = await FxService.eurPerUnit(currency);
        final usd = await FxService.eurPerUnit('USD');
        return eur == null || usd == null ? null : eur / usd;
      },
    ),
  );
  late final AiCatalogRepository _aiCatalogRepository = AiCatalogRepository(
    _sync,
  );
  late final AiBenchmarkRepository _aiBenchmarkRepository =
      AiBenchmarkRepository(_sync);
  late final SchoolDatabase _schoolDb = SchoolDatabase();
  late final SchoolRepository _schoolRepository = SchoolRepository(_schoolDb);
  late final MindMapDatabase _mindMapDb = MindMapDatabase();
  late final MindMapRepository _mindMapRepository = MindMapRepository(
    _mindMapDb,
  );
  late final StorymakerDatabase _storymakerDb = StorymakerDatabase();
  late final StorymakerRepository _storymakerRepository = StorymakerRepository(
    _storymakerDb,
  );
  late final WhiteboardDatabase _whiteboardDb = WhiteboardDatabase();
  late final WhiteboardRepository _whiteboardRepository = WhiteboardRepository(
    _whiteboardDb,
  );
  late final TextLibraryDatabase _textLibraryDb = TextLibraryDatabase();
  late final TextLibraryRepository _textLibraryRepository =
      TextLibraryRepository(_textLibraryDb);
  late final AutoClickerRepository _autoClickerRepository =
      AutoClickerRepository();
  late final AudioToolsRepository _audioToolsRepository =
      AudioToolsRepository();
  late final UsageDatabase _usageDb = UsageDatabase();
  late final UsageRepository _usageRepository = UsageRepository(_usageDb);
  late final WifiSpeedTestRepository _wifiSpeedTestRepository =
      WifiSpeedTestRepository();
  late final GroceriesDatabase _groceriesDb = GroceriesDatabase();
  late final GroceriesRepository _groceriesRepository = GroceriesRepository(
    _groceriesDb,
  );
  late final GroceriesApi _groceriesApi = GroceriesApi();
  late final RecipeBookDatabase _recipeBookDb = RecipeBookDatabase();
  // The Recipe Book plugin: local-first private recipes, a shared server-backed
  // public catalogue with photos/ratings/reviews, and favourites. The drift DB
  // above is retained only so the controller can migrate any pre-existing
  // recipes into its new local store on first run.
  late final RecipeBookController _recipeBookController = RecipeBookController(
    _sync,
    _recipeBookDb,
  );
  // The Team Clipboard plugin: a shared board on the luma server that only
  // accounts the admin added can open. Nothing is stored here but which
  // threads this device has read.
  late final TeamClipboardController _teamClipboardController =
      TeamClipboardController(_sync);
  late final MinecraftLauncherDatabase _minecraftDb =
      MinecraftLauncherDatabase();
  late final MinecraftLauncherRepository _minecraftRepository =
      MinecraftLauncherRepository(
        _minecraftDb,
        loadDefaults: LauncherPrefsStore.instance.load,
      );
  // The Gallery plugin reads the device's own photos; it has no database of
  // its own, only a rebuildable cache next to the thumbnails. The scan starts
  // when the page is first opened, not here.
  late final GalleryRepository _galleryRepository = GalleryRepository();
  late final Alerts112Repository _alerts112Repository = Alerts112Repository();
  late final LightningMapsRepository _lightningMapsRepository =
      LightningMapsRepository();
  late final ChessAnalysisRepository _chessAnalysisRepository =
      ChessAnalysisRepository();
  late final PlantCareDatabase _plantCareDb = PlantCareDatabase();
  late final PlantCareRepository _plantCareRepository = PlantCareRepository(
    _plantCareDb,
    onStorageChanged: _storageGuard.scheduleRefresh,
  );

  // The Music Player's playback is app-level (like AutoClicker): the
  // repository and its audio backend outlive the plugin page, so music
  // keeps playing — with the shell's mini-player — after navigating away.
  // init() restores the last queue paused; the library scan still waits
  // until the plugin page first opens.
  late final MusicPlayerRepository _musicPlayerRepository =
      MusicPlayerRepository();

  // Device Health reads live hardware/process/update state on demand — every
  // reading is stale the moment it's taken, so there's nothing to persist and
  // nothing to sync, unlike AI Usage's rebuildable-but-still-stored cache.
  late final DeviceHealthRepository _deviceHealthRepository =
      DeviceHealthRepository();

  // Command Dashboard's buttons are paths and tools on this machine, so they
  // live in one local JSON file and are deliberately not a sync collection.
  late final CommandDashboardRepository _commandDashboardRepository =
      CommandDashboardRepository();

  // Account Overview keeps no local database either: it is a cached snapshot
  // of a remote account, written to one JSON file by the repository itself.
  late final AccountOverviewRepository _accountOverviewRepository =
      AccountOverviewRepository();
  late final ModelViewerRepository _modelViewerRepository =
      ModelViewerRepository();
  late final MailDatabase _mailDb = MailDatabase();
  late final MailRepository _mailRepository = MailRepository(_mailDb);

  // MC Content is its own repository: CurseForge, Modrinth and Planet
  // Minecraft refresh and fail independently of the GitHub side.
  late final McContentRepository _mcContentRepository = McContentRepository();

  // YouTube is its own repository too: an OAuth credential and token refresh
  // that have nothing to do with GitHub's pasted PAT or Minecraft's
  // per-platform keys, so a revoked Google grant can't take either down.
  late final YoutubeRepository _youtubeRepository = YoutubeRepository();
  late final SpotifyRepository _spotifyRepository = SpotifyRepository();
  late final AccountConnectionsSync _accountConnections =
      AccountConnectionsSync(
        endpoints: {
          'github': AccountConnectionEndpoint(
            changes: _accountOverviewRepository,
            read: _accountOverviewRepository.exportConnection,
            write: _accountOverviewRepository.importConnection,
          ),
          'youtube': AccountConnectionEndpoint(
            changes: _youtubeRepository,
            read: _youtubeRepository.exportConnection,
            write: _youtubeRepository.importConnection,
          ),
          for (final platform in ['curseforge', 'modrinth', 'planet_minecraft'])
            platform: AccountConnectionEndpoint(
              changes: _mcContentRepository,
              read: () =>
                  _mcContentRepository.exportPlatformConnection(platform),
              write: (data) =>
                  _mcContentRepository.importPlatformConnection(platform, data),
            ),
          'spotify': AccountConnectionEndpoint(
            changes: _spotifyRepository,
            read: _spotifyRepository.exportConnection,
            write: _spotifyRepository.importConnection,
          ),
        },
      );
  late final FreeSketchRepository _freeSketchRepository =
      FreeSketchRepository();
  late final SmartHomeRepository _smartHomeRepository = SmartHomeRepository();

  // Informational local-storage usage reporter (no cap) — see
  // StorageGuardService.
  late final StorageGuardService _storageGuard = StorageGuardService();

  // Optional server sync: every feature registers an adapter; nothing is
  // uploaded unless the user signs in AND enables the feature in Settings.
  late final LuminaRepository _luminaRepository = LuminaRepository(_sync);
  late final SyncService _sync = SyncService(
    profiles: LumaProfiles.instance,
    syncCollectionLimit: () =>
        planById(widget.settings.selectedPlanId).maxSyncCollections,
    currentPlanId: () => widget.settings.selectedPlanId,
    onServerPlan: (id) => widget.settings.setAdminPlan(id),
    onSyncCompleted: () => _cs2MarketRepository.refreshOfflineSnapshot(),
    collections: [
      JsonStoreSyncCollection(
        id: _homeRepository.collectionId,
        labelBuilder: () =>
            currentL.syncCollectionHomeLayout(_homeRepository.family),
        icon: Icons.dashboard_customize_rounded,
        listenable: _homeRepository,
        exporter: _homeRepository.exportData,
        importer: _homeRepository.importData,
      ),
      // Always synced (see SyncStateStore.collection / SyncService — the
      // 'settings' id defaults to enabled and can't be toggled off), so a
      // paired device always picks up the same theme/preferences.
      JsonStoreSyncCollection(
        id: 'settings',
        labelBuilder: () => currentL.syncCollectionSettings,
        icon: Icons.tune_rounded,
        listenable: widget.settings,
        exporter: () async => widget.settings.exportData(),
        importer: (data) => widget.settings.importData(data),
      ),
      // Automatic too: the assistant's memory, profile and chat preferences
      // follow the account on every plan, Core included. Its blob still
      // counts toward the plan's server storage quota.
      JsonStoreSyncCollection(
        id: kAssistantMemoryCollectionId,
        labelBuilder: () => currentL.syncCollectionAssistantMemory,
        icon: Icons.psychology_rounded,
        listenable: _assistantMemoryRepository,
        exporter: _assistantMemoryRepository.exportData,
        importer: _assistantMemoryRepository.importData,
        lossChecker: _assistantMemoryRepository.copyLost,
      ),
      // The Assistant's conversations and its Artifacts library. Both merge
      // record by record, and both count toward the account's server quota.
      // Artifact files are screened on the way out and on the way in (see
      // artifact_screening.dart).
      AssistantChatsSyncCollection(
        ChatHistorySync(_chatDb),
        labelBuilder: () => currentL.syncCollectionAssistantChats,
      ),
      AssistantArtifactsSyncCollection(
        ArtifactFileSync(
          _chatDb,
          budgetBytes: () {
            final account = _sync.account;
            return artifactSyncBudget(
              quotaBytes: account?.quotaBytes,
              usedBytes: account?.usedBytes,
              currentArtifactBlobBytes:
                  account?.collections[kAssistantArtifactsCollectionId]?.size ??
                  0,
            );
          },
        ),
        labelBuilder: () => currentL.syncCollectionAssistantArtifacts,
      ),
      JsonStoreSyncCollection(
        id: 'notes',
        labelBuilder: () => currentL.syncCollectionNotes,
        icon: Icons.sticky_note_2_rounded,
        listenable: NotesRepository(),
        exporter: () => NotesRepository().exportData(),
        importer: (data) => NotesRepository().importData(data),
      ),
      // Merged notebook by notebook, so edits to two of them on two devices
      // both survive.
      JsonStoreSyncCollection(
        id: 'notebooks',
        mergeOnImport: true,
        labelBuilder: () => currentL.syncCollectionNotebooks,
        icon: Icons.auto_stories_rounded,
        listenable: NotebooksRepository.instance,
        exporter: NotebooksRepository.instance.exportData,
        importer: NotebooksRepository.instance.importData,
      ),
      DriftSyncCollection(
        id: 'finance',
        labelBuilder: () => currentL.syncCollectionFinance,
        icon: Icons.account_balance_wallet_rounded,
        db: _db,
      ),
      PasswordVaultSyncCollection(
        db: _passwordDb,
        crypto: widget.passwordCrypto,
      ),
      DriftSyncCollection(
        id: 'calendar',
        labelBuilder: () => currentL.syncCollectionCalendar,
        icon: Icons.calendar_month_rounded,
        db: _calendarDb,
      ),
      DriftSyncCollection(
        id: 'bulletin_board',
        labelBuilder: () => currentL.syncCollectionBulletinBoard,
        icon: Icons.push_pin_rounded,
        db: _bulletinBoardDb,
      ),
      DriftSyncCollection(
        id: 'qr_codes',
        labelBuilder: () => currentL.syncCollectionQrCodes,
        icon: Icons.qr_code_rounded,
        db: _qrCodeDb,
      ),
      DriftSyncCollection(
        id: 'card_wallet',
        labelBuilder: () => currentL.syncCollectionCardWallet,
        icon: Icons.wallet_rounded,
        db: _cardWalletDb,
      ),
      DriftSyncCollection(
        id: 'errands',
        labelBuilder: () => currentL.syncCollectionErrands,
        icon: Icons.checklist_rounded,
        db: _errandsDb,
      ),
      DriftSyncCollection(
        id: 'data_management',
        labelBuilder: () => currentL.syncCollectionDataManagement,
        icon: Icons.table_chart_rounded,
        db: _dataManagementDb,
      ),
      DriftSyncCollection(
        id: 'mood_journal',
        labelBuilder: () => currentL.syncCollectionMoodJournal,
        icon: Icons.mood_rounded,
        db: _moodJournalDb,
      ),
      // AI Usage: the agents and Markdown library sync here like any other
      // collection. The usage numbers themselves are per-device uploads that
      // this toggle switches on, pushed only on open/close by
      // _aiUsageCloudSync so a growing log history never rides the
      // 10-second loop.
      JsonStoreSyncCollection(
        id: kAiUsageSyncCollectionId,
        labelBuilder: () => currentL.syncCollectionAiUsage,
        icon: Icons.query_stats_rounded,
        listenable: _aiWorkbenchRepository,
        exporter: _aiWorkbenchRepository.exportData,
        importer: _aiWorkbenchRepository.importData,
      ),
      DriftSyncCollection(
        id: 'school',
        labelBuilder: () => currentL.syncCollectionSchool,
        icon: Icons.school_rounded,
        db: _schoolDb,
      ),
      DriftSyncCollection(
        id: 'mind_map',
        labelBuilder: () => currentL.syncCollectionMindMaps,
        icon: Icons.hub_rounded,
        db: _mindMapDb,
      ),
      DriftSyncCollection(
        id: 'whiteboard',
        labelBuilder: () => currentL.syncCollectionWhiteboards,
        icon: Icons.draw_rounded,
        db: _whiteboardDb,
      ),
      DriftSyncCollection(
        id: 'storymaker',
        labelBuilder: () => currentL.syncCollectionStorymaker,
        icon: Icons.history_edu_rounded,
        db: _storymakerDb,
      ),
      DriftSyncCollection(
        id: 'text_library',
        labelBuilder: () => currentL.syncCollectionTextLibrary,
        icon: Icons.menu_book_rounded,
        db: _textLibraryDb,
      ),
      JsonStoreSyncCollection(
        id: 'price_tracker',
        labelBuilder: () => currentL.syncCollectionPriceTracker,
        icon: Icons.trending_down_rounded,
        listenable: _priceTrackerRepository,
        exporter: () => _priceTrackerRepository.exportData(),
        importer: (data) => _priceTrackerRepository.importData(data),
      ),
      JsonStoreSyncCollection(
        id: 'wifi_speed_test',
        labelBuilder: () => currentL.syncCollectionWifiSpeedTest,
        icon: Icons.speed_rounded,
        listenable: _wifiSpeedTestRepository,
        exporter: () => _wifiSpeedTestRepository.exportData(),
        importer: (data) => _wifiSpeedTestRepository.importData(data),
      ),
      DriftSyncCollection(
        id: 'groceries',
        labelBuilder: () => currentL.syncCollectionGroceries,
        icon: Icons.local_grocery_store_rounded,
        db: _groceriesDb,
      ),
      // The game itself is free and fully playable offline on every plan;
      // only carrying the airline between devices is a paid feature.
      JsonStoreSyncCollection(
        id: _airlineTycoonRepository.airportMode
            ? 'airline_tycoon_airport_v2'
            : 'airline_tycoon',
        labelBuilder: () => currentL.syncCollectionAirlineTycoon,
        icon: Icons.flight_takeoff_rounded,
        minPlanId: 'orbit',
        listenable: _airlineTycoonRepository,
        exporter: () => _airlineTycoonRepository.exportData(),
        importer: (data) => _airlineTycoonRepository.importData(data),
      ),
      DriftSyncCollection(
        id: 'steam_tools',
        labelBuilder: () => currentL.syncCollectionSteamTools,
        icon: Icons.sports_esports_rounded,
        db: _steamDb,
      ),
      JsonStoreSyncCollection(
        id: 'server_tycoon',
        labelBuilder: () => currentL.syncCollectionServerTycoon,
        icon: Icons.dns_rounded,
        listenable: _serverTycoonRepository.syncRevision,
        exporter: _serverTycoonRepository.exportData,
        importer: _serverTycoonRepository.importData,
      ),
      JsonStoreSyncCollection(
        id: 'recipe_book',
        labelBuilder: () => currentL.syncCollectionRecipeBook,
        icon: Icons.restaurant_menu_rounded,
        listenable: RecipeBookController.revision,
        exporter: () => _recipeBookController.exportData(),
        importer: (data) => _recipeBookController.importData(data),
      ),
      // Microsoft logins stay per device: their refresh tokens rotate, so
      // two devices sharing one would keep signing each other out.
      DriftSyncCollection(
        id: 'minecraft_launcher',
        labelBuilder: () => currentL.syncCollectionMinecraftLauncher,
        icon: Icons.videogame_asset_rounded,
        db: _minecraftDb,
        excludedTables: const {'mc_accounts'},
      ),
      // Merged rather than replaced, so each device's screen time adds up.
      JsonStoreSyncCollection(
        id: 'usage',
        labelBuilder: () => currentL.syncCollectionUsage,
        icon: Icons.timelapse_rounded,
        listenable: _usageRepository.syncRevision,
        exporter: _usageRepository.exportData,
        importer: _usageRepository.importData,
      ),
      JsonStoreSyncCollection(
        id: AccountConnectionsSync.collectionId,
        mergeOnImport: true,
        labelBuilder: () => currentL.pluginNameAccountOverview,
        icon: Icons.link_rounded,
        listenable: _accountConnections,
        exporter: _accountConnections.exportData,
        importer: _accountConnections.importData,
      ),
      JsonStoreSyncCollection(
        id: 'free_sketch',
        labelBuilder: () => currentL.syncCollectionFreeSketch,
        icon: Icons.brush_rounded,
        listenable: _freeSketchRepository,
        exporter: _freeSketchRepository.exportData,
        importer: _freeSketchRepository.importData,
      ),
      JsonStoreSyncCollection(
        id: 'smart_home',
        labelBuilder: () => currentL.syncCollectionSmartHomePresets,
        icon: Icons.lightbulb_rounded,
        listenable: _smartHomeRepository.syncRevision,
        exporter: _smartHomeRepository.exportData,
        importer: _smartHomeRepository.importData,
      ),
      JsonStoreSyncCollection(
        id: 'audio_tools',
        labelBuilder: () => currentL.syncCollectionAudioToolsEq,
        icon: Icons.graphic_eq_rounded,
        listenable: _audioToolsRepository.syncRevision,
        exporter: _audioToolsRepository.exportData,
        importer: _audioToolsRepository.importData,
      ),
      JsonStoreSyncCollection(
        id: 'auto_clicker',
        labelBuilder: () => currentL.syncCollectionAutoClicker,
        icon: Icons.ads_click_rounded,
        listenable: _autoClickerRepository.syncRevision,
        exporter: _autoClickerRepository.exportData,
        importer: _autoClickerRepository.importData,
      ),
      JsonStoreSyncCollection(
        id: 'calculator',
        labelBuilder: () => currentL.syncCollectionCalculator,
        icon: Icons.calculate_rounded,
        listenable: CalculatorStore(),
        exporter: () => CalculatorStore().exportData(),
        importer: (data) => CalculatorStore().importData(data),
      ),
      JsonStoreSyncCollection(
        id: 'worth_counter',
        labelBuilder: () => currentL.syncCollectionWorthCounter,
        icon: Icons.exposure_plus_1_rounded,
        listenable: WorthCounterStore(),
        exporter: () => WorthCounterStore().exportData(),
        importer: (data) => WorthCounterStore().importData(data),
      ),
      JsonStoreSyncCollection(
        id: 'nfc_tag_editor',
        labelBuilder: () => currentL.syncCollectionNfcTagEditor,
        icon: Icons.nfc_rounded,
        listenable: NfcTagStore(),
        exporter: () => NfcTagStore().exportData(),
        importer: (data) => NfcTagStore().importData(data),
      ),
      JsonStoreSyncCollection(
        id: 'sftp_sites',
        labelBuilder: () => currentL.syncCollectionSftpSites,
        icon: Icons.lan_rounded,
        listenable: SftpSiteStore(),
        exporter: () => SftpSiteStore().exportData(),
        importer: (data) => SftpSiteStore().importData(data),
      ),
      JsonStoreSyncCollection(
        id: 'media_downloader',
        labelBuilder: () => currentL.syncCollectionMediaDownloaderHistory,
        icon: Icons.download_rounded,
        listenable: DownloadHistoryStore.revision,
        exporter: () => DownloadHistoryStore().exportData(),
        importer: (data) => DownloadHistoryStore().importData(data),
      ),
      JsonStoreSyncCollection(
        id: 'transport_tracker',
        labelBuilder: () => currentL.syncCollectionTransportTracker,
        icon: Icons.directions_transit_rounded,
        listenable: TransportPrefs.revision,
        exporter: TransportPrefs.exportData,
        importer: TransportPrefs.importData,
      ),
    ],
  );

  // The Cloud Files plugin stores encrypted files on the same sync server.
  late final CloudFilesController _cloudFiles = CloudFilesController(_sync);

  // Families: invites, roster, and shared calendar entries. Talks to its own
  // (deliberately non-encrypted) server endpoints rather than the zero-
  // knowledge sync collections above — see lib/family/family_repository.dart.
  late final FamilyRepository _familyRepository = FamilyRepository(_sync);

  // Chat: end-to-end encrypted person-to-person messaging. Its own X25519
  // identity is generated on-device and only the public key ever reaches
  // the server — see lib/features/plugins/installed/secure_chat/.
  late final secure_chat.ChatRepository _secureChatRepository =
      secure_chat.ChatRepository(_sync);

  // Optional peer-to-peer (Wi-Fi/LAN) sync between same-account devices.
  late final PeerSyncController _peerSync = PeerSyncController(sync: _sync);

  // LAN Games rides the same peer links: sessions live only in memory here,
  // and the repository refuses to send anything while this device is not
  // signed in (the peer handshake itself already proves same-account).
  late final LanGamesRepository _lanGames = LanGamesRepository(
    isSignedIn: () => _sync.signedIn,
  );

  // The luma pet: the Ctrl+Shift+Space quick launcher. Owned here rather than by the
  // shell because its global hotkey has to keep working while the window is
  // minimised, which is exactly when no page is around to hold it.
  late final PetRepository _petRepository = PetRepository();

  // The SFTP plugin's shared folder, mirrored device-to-device over the same
  // LAN links. Lives here rather than in the plugin page so files keep
  // arriving while the user is elsewhere in the app. Orbit and up, and null
  // until it has been built.
  DeviceShareRepository? _deviceShare;
  bool _startingDeviceShare = false;

  Future<void> _syncDeviceShareWithPlan() async {
    final included = planAtLeast(widget.settings.selectedPlanId, 'orbit');
    if (!included) {
      final existing = _deviceShare;
      if (existing == null) return;
      _peerSync.detachShareDelegate(existing);
      setState(() => _deviceShare = null);
      existing.dispose();
      return;
    }
    if (_deviceShare != null || _startingDeviceShare) return;
    _startingDeviceShare = true;
    try {
      final folder = await SharedFolder.open();
      final repository = DeviceShareRepository(folder);
      await repository.start();
      if (!mounted) {
        repository.dispose();
        return;
      }
      _peerSync.attachShareDelegate(repository);
      setState(() => _deviceShare = repository);
    } catch (_) {
      // No shared folder on this device (sandboxed storage, read-only
      // support dir). The plugin shows its "not available" state.
    } finally {
      _startingDeviceShare = false;
    }
  }

  // The real startup work the splash covers: catch up any recurring entries /
  // allocations that came due while closed. Errors are swallowed so a storage
  // hiccup never blocks (or hangs) startup.
  late final Future<void> _bootstrap = _repository
      .applyDue(DateTime.now())
      .catchError((_) => 0)
      .then((_) => _repository.recordDailyNetWorthSnapshot())
      .catchError((_) {});

  final BackgroundMemory _backgroundMemory = BackgroundMemory();
  AppLifecycleListener? _lifecycleListener;
  StreamSubscription<void>? _windowCloseSubscription;
  bool _aiUsageSyncAvailable = false;
  DateTime? _aiUsageOpenedAt;

  @override
  void initState() {
    super.initState();
    GatedServerClient.trackBackendAiUsage = () =>
        widget.settings.trackBackendAiUsage;
    _backendUsageTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      // Nobody sees these numbers while the window sits in the tray; the
      // first tick after it comes back catches up.
      final state = WidgetsBinding.instance.lifecycleState;
      if (state == AppLifecycleState.hidden ||
          state == AppLifecycleState.paused) {
        return;
      }
      unawaited(_aiUsageRepository.refreshBackendUsage());
    });
    StorageGuardService.instance = _storageGuard;
    widget.settings.addListener(_onSettingsChanged);
    _storageGuard.refresh();
    CosmeticsPass.instance.attach(_sync);
    WardrobeStore.instance.ownership = () =>
        _luminaRepository.confirmed ? _luminaRepository.owns : null;
    WardrobeStore.instance.owned = () => _luminaRepository.wallet?.owned;
    _luminaRepository.addListener(WardrobeStore.instance.ownedChanged);
    unawaited(GameShop.instance.attach(_luminaRepository));
    LumaProfiles.instance?.restart = _restart;
    final syncInit = _sync.init();
    unawaited(_syncAiUsageOnOpen(syncInit));
    _peerSync.init();
    _peerSync.attachGameDelegate(_lanGames);
    unawaited(_syncDeviceShareWithPlan());
    _familyRepository.init();
    unawaited(_pluginRepository.migrateMergedPlugins());
    unawaited(_passwordRepository.migrateLegacyCiphertexts());
    _secureChatRepository.init();
    _recipeBookController.init();
    _teamClipboardController.init();
    _sync.addListener(_syncGrantedPlugins);
    _syncGrantedPlugins();
    _autoClickerRepository.init();
    unawaited(_musicPlayerRepository.init());
    unawaited(_audioToolsRepository.init());
    unawaited(_petRepository.init());
    _usageRepository.init();
    unawaited(_homescreenController.start());
    unawaited(_importSchoolMindMaps());
    _backgroundMemory.start();
    _lifecycleListener = AppLifecycleListener(
      onDetach: _onAppDetach,
      onPause: _pushAiUsage,
      onResume: _onAppResumed,
    );
    _windowCloseSubscription = windowCloseEvents.listen((_) => _pushAiUsage());
  }

  /// "Opening" for AI Usage sync: once the account state is loaded, scan the
  /// local logs so the upload is current, then pull the other devices'
  /// totals and push this one's. Kept off the startup path — a few seconds
  /// late is fine for numbers that only change when an AI tool runs.
  Future<void> _syncAiUsageOnOpen(Future<void> syncInit) async {
    try {
      await syncInit;
      _aiUsageSyncAvailable =
          _sync.serverReady && _sync.isEnabled(kAiUsageSyncCollectionId);
      _sync.addListener(_onSyncStateChanged);
      await Future<void>.delayed(const Duration(seconds: 5));
      if (!mounted) return;
      await _runAiUsageOpenSync(rescan: true);
    } catch (error) {
      debugPrint('AI usage sync on open failed: $error');
    }
  }

  /// Coming back to the app is "opening" it again — on Android, and on the
  /// desktop where closing only hides the window. Throttled so flicking
  /// between windows doesn't turn into a sync per focus change.
  void _onAppResumed() {
    final last = _aiUsageOpenedAt;
    if (last == null ||
        DateTime.now().difference(last) < const Duration(minutes: 5)) {
      return;
    }
    unawaited(
      _runAiUsageOpenSync(rescan: true).catchError((Object error) {
        debugPrint('AI usage sync on resume failed: $error');
      }),
    );
  }

  Future<void> _runAiUsageOpenSync({required bool rescan}) async {
    _aiUsageOpenedAt = DateTime.now();
    if (rescan && _sync.isEnabled(kAiUsageSyncCollectionId)) {
      await _aiUsageRepository.rescan();
    }
    await _aiUsageCloudSync.syncOnOpen();
    await _aiUsageRepository.refreshBackendUsage();
    await _aiUsageRepository.loadRemoteDevices();
  }

  /// Turning AI Usage sync on (or signing in with it on) counts as opening:
  /// without this the first exchange would wait for the next restart.
  /// Turning it off drops the other devices' numbers straight away.
  /// Puts the plugins the admin granted this account in the nav rail, and
  /// takes them out again when the grant goes or the account signs out.
  void _syncGrantedPlugins() {
    final next = _sync.grantedPlugins;
    if (!setEquals(next, _pluginRepository.granted.value)) {
      _pluginRepository.granted.value = next;
    }
  }

  void _onSyncStateChanged() {
    final backendAccount = _sync.serverReady
        ? '${_sync.serverUrl}:${_sync.email}'
        : null;
    if (backendAccount != _backendUsageAccount) {
      _backendUsageAccount = backendAccount;
      unawaited(_aiUsageRepository.refreshBackendUsage());
    }
    final available =
        _sync.serverReady && _sync.isEnabled(kAiUsageSyncCollectionId);
    final wasAvailable = _aiUsageSyncAvailable;
    _aiUsageSyncAvailable = available;
    if (available == wasAvailable) return;
    unawaited(
      _runAiUsageOpenSync(rescan: available).catchError((Object error) {
        debugPrint('AI usage sync failed: $error');
      }),
    );
  }

  /// "Closing" for AI Usage sync: the desktop window closing (the process
  /// stays up for the pet) or the app going to the background on Android.
  /// A no-op without network traffic when nothing new was scanned.
  Future<void> _pushAiUsage() async {
    try {
      if (_sync.isEnabled(kAiUsageSyncCollectionId)) {
        await _aiUsageRepository.rescan();
      }
      await _aiUsageCloudSync.pushOnClose();
    } catch (error) {
      debugPrint('AI usage sync on close failed: $error');
    }
  }

  /// Carries maps made in School's retired mind map tab over to the Mind Map
  /// plugin. Runs at most once — the flag it sets lives in the plugin's own
  /// database, so it syncs along with the maps and a second device will not
  /// import them again. Failure here must never block startup: the original
  /// rows are only copied, never removed, so a bad run can be retried.
  Future<void> _importSchoolMindMaps() async {
    try {
      await SchoolMindMapImport.run(
        school: _schoolDb,
        target: _mindMapRepository,
      );
    } catch (error, stack) {
      debugPrint('Mind map import from School failed: $error\n$stack');
    }
  }

  @override
  void dispose() {
    _backendUsageTimer?.cancel();
    GatedServerClient.trackBackendAiUsage = null;
    _backgroundMemory.dispose();
    _homeRepository.dispose();
    _lifecycleListener?.dispose();
    _windowCloseSubscription?.cancel();
    _sync.removeListener(_onSyncStateChanged);
    _sync.removeListener(_syncGrantedPlugins);
    widget.settings.removeListener(_onSettingsChanged);
    _deviceShare?.dispose();
    _peerSync.detachGameDelegate(_lanGames);
    _lanGames.dispose();
    _peerSync.dispose();
    _cloudFiles.dispose();
    _familyRepository.dispose();
    _secureChatRepository.dispose();
    _recipeBookController.dispose();
    _teamClipboardController.dispose();
    GameShop.instance.detach();
    _luminaRepository.dispose();
    CosmeticsPass.instance.detach();
    _sync.dispose();
    _db.close();
    _passwordDb.close();
    _pluginDb.close();
    _qrCodeDb.close();
    _cardWalletDb.close();
    _alerts112Repository.dispose();
    _lightningMapsRepository.dispose();
    _chessAnalysisRepository.dispose();
    _plantCareDb.close();
    _errandsDb.close();
    _chatDb.close();
    _bulletinBoardDb.close();
    _calendarDb.close();
    _dataManagementDb.close();
    _moodJournalDb.close();
    _aiUsageRepository.dispose();
    _aiUsageDb.close();
    _steamRepository.dispose();
    _steamDb.close();
    _schoolDb.close();
    _mindMapDb.close();
    _storymakerDb.close();
    _whiteboardDb.close();
    _textLibraryDb.close();
    _minecraftDb.close();
    _serverTycoonRepository.dispose();
    _airlineTycoonRepository.dispose();
    _autoClickerRepository.dispose();
    _audioToolsRepository.dispose();
    _petRepository.dispose();
    _usageRepository.dispose();
    _usageDb.close();
    _groceriesDb.close();
    _groceriesApi.dispose();
    _recipeBookDb.close();
    _galleryRepository.dispose();
    _musicPlayerRepository.dispose();
    _deviceHealthRepository.dispose();
    _homescreenController.dispose();
    _homescreenFeed.dispose();
    _homescreenRepository.dispose();
    _heirloomGame.dispose();
    _commandDashboardRepository.dispose();
    _accountConnections.dispose();
    _accountOverviewRepository.dispose();
    _modelViewerRepository.dispose();
    _mailRepository.dispose();
    _mailDb.close();
    _mcContentRepository.dispose();
    _youtubeRepository.dispose();
    _spotifyRepository.dispose();
    _freeSketchRepository.dispose();
    _smartHomeRepository.dispose();
    _assistantMemoryRepository.dispose();
    super.dispose();
  }

  /// Runs once when the engine detaches (app closing): purges abandoned empty
  /// chats and notes, then persists sync state. Fire-and-forget like the
  /// previous [SyncService.saveState] hook — the work is kicked off in
  /// parallel so the cheap local deletes have the best chance to finish.
  Future<void> _onAppDetach() async {
    await Future.wait([
      _chatRepository.purgeEmptyConversations(),
      NotesRepository().purgeEmpty(),
      NotebooksRepository.instance.purgeEmpty(),
      _sync.saveState(),
      _homescreenRepository.save(),
      _pushAiUsage(),
    ]);
  }

  /// Starts luma again in another account's data. Everything that is open is
  /// saved and closed first, by taking the whole app off the screen.
  Future<void> _restart() async {
    try {
      await Future.wait([
        _sync.saveState(),
        _homescreenRepository.save(),
      ]).timeout(const Duration(seconds: 5));
    } catch (e) {
      debugPrint('Could not save everything before restarting: $e');
    }
    runApp(const ColoredBox(color: Color(0xFF101014)));
    await Future<void>.delayed(const Duration(seconds: 2));
    await restartProcess();
  }

  /// Reacts to settings changes — the plan no longer drives a local storage
  /// cap, but a plan change still needs to start or stop the device-share
  /// mirror.
  void _onSettingsChanged() {
    _homescreenController.refresh();
    unawaited(_aiUsageRepository.refreshBackendUsage());
    // The shared folder is Orbit and up, so an upgrade has to start the mirror
    // and a downgrade has to stop it.
    unawaited(_syncDeviceShareWithPlan());
  }

  @override
  Widget build(BuildContext context) {
    final app = PlantCareScope(
      repository: _plantCareRepository,
      child: Alerts112Scope(
        repository: _alerts112Repository,
        child: LightningMapsScope(
          repository: _lightningMapsRepository,
          child: ChessAnalysisScope(
            repository: _chessAnalysisRepository,
            child: StorymakerScope(
              repository: _storymakerRepository,
              child: HomescreenScope(
                repository: _homescreenRepository,
                feed: _homescreenFeed,
                child: HeirloomIslandScope(
                  game: _heirloomGame,
                  child: _buildApp(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return MusicPlayerScope(
      repository: _musicPlayerRepository,
      child: EmergencyInfoCardScope(
        repository: _emergencyInfoCardRepository,
        child: MailScope(
          repository: _mailRepository,
          child: LuminaScope(
            repository: _luminaRepository,
            child: ModelViewerScope(
              repository: _modelViewerRepository,
              child: app,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildApp() {
    return TeamClipboardScope(
      controller: _teamClipboardController,
      child: AssistantMemoryScope(
        repository: _assistantMemoryRepository,
        child: PetScope(
          repository: _petRepository,
          child: StorageGuardScope(
            service: _storageGuard,
            child: SyncScope(
              service: _sync,
              child: PeerSyncScope(
                controller: _peerSync,
                child: LanGamesScope(
                  repository: _lanGames,
                  child: DeviceShareScope(
                    repository: _deviceShare,
                    child: CloudFilesScope(
                      controller: _cloudFiles,
                      child: FamilyScope(
                        repository: _familyRepository,
                        child: SecureChatScope(
                          repository: _secureChatRepository,
                          child: SettingsScope(
                            controller: widget.settings,
                            child: HomeScope(
                              repository: _homeRepository,
                              child: FinanceScope(
                                repository: _repository,
                                cs2Market: _cs2MarketRepository,
                                child: PasswordScope(
                                  repository: _passwordRepository,
                                  child: PluginScope(
                                    repository: _pluginRepository,
                                    child: QrCodeScope(
                                      repository: _qrCodeRepository,
                                      child: CardWalletScope(
                                        repository: _cardWalletRepository,
                                        child: ErrandsScope(
                                          repository: _errandsRepository,
                                          child: ChatScope(
                                            repository: _chatRepository,
                                            child: BulletinBoardScope(
                                              repository:
                                                  _bulletinBoardRepository,
                                              child: PriceTrackerScope(
                                                repository:
                                                    _priceTrackerRepository,
                                                child: CalendarScope(
                                                  repository:
                                                      _calendarRepository,
                                                  child: DataManagementScope(
                                                    repository:
                                                        _dataManagementRepository,
                                                    child: ServerTycoonScope(
                                                      repository:
                                                          _serverTycoonRepository,
                                                      child: AirlineTycoonScope(
                                                        repository:
                                                            _airlineTycoonRepository,
                                                        child: MoodJournalScope(
                                                          repository:
                                                              _moodJournalRepository,
                                                          child: AiCatalogScope(
                                                            repository:
                                                                _aiCatalogRepository,
                                                            child: AiBenchmarkScope(
                                                              repository:
                                                                  _aiBenchmarkRepository,
                                                              child: SteamScope(
                                                                repository:
                                                                    _steamRepository,
                                                                child: Cs2MarketScope(
                                                                  repository:
                                                                      _cs2MarketRepository,
                                                                  child: AiUsageScope(
                                                                    repository:
                                                                        _aiUsageRepository,
                                                                    child: AiWorkbenchScope(
                                                                      repository:
                                                                          _aiWorkbenchRepository,
                                                                      child: SchoolScope(
                                                                        repository:
                                                                            _schoolRepository,
                                                                        child: MindMapScope(
                                                                          repository:
                                                                              _mindMapRepository,
                                                                          child: AutoClickerScope(
                                                                            repository:
                                                                                _autoClickerRepository,
                                                                            child: UsageScope(
                                                                              repository: _usageRepository,
                                                                              child: WifiSpeedTestScope(
                                                                                repository: _wifiSpeedTestRepository,
                                                                                child: GroceriesScope(
                                                                                  repository: _groceriesRepository,
                                                                                  child: GroceriesApiScope(
                                                                                    api: _groceriesApi,
                                                                                    child: RecipeBookScope(
                                                                                      controller: _recipeBookController,
                                                                                      child: MinecraftLauncherScope(
                                                                                        repository: _minecraftRepository,
                                                                                        child: GalleryScope(
                                                                                          repository: _galleryRepository,
                                                                                          child: DeviceHealthScope(
                                                                                            repository: _deviceHealthRepository,
                                                                                            child: AccountOverviewScope(
                                                                                              repository: _accountOverviewRepository,
                                                                                              child: McContentScope(
                                                                                                repository: _mcContentRepository,
                                                                                                child: YoutubeScope(
                                                                                                  repository: _youtubeRepository,
                                                                                                  child: SpotifyScope(
                                                                                                    repository: _spotifyRepository,
                                                                                                    child: FreeSketchScope(
                                                                                                      repository: _freeSketchRepository,
                                                                                                      child: SmartHomeScope(
                                                                                                        repository: _smartHomeRepository,
                                                                                                        child: WhiteboardScope(
                                                                                                          repository: _whiteboardRepository,
                                                                                                          child: CommandDashboardScope(
                                                                                                            repository: _commandDashboardRepository,
                                                                                                            child: AudioToolsScope(
                                                                                                              repository: _audioToolsRepository,
                                                                                                              child: ListenableBuilder(
                                                                                                                listenable: widget.settings,
                                                                                                                builder:
                                                                                                                    (
                                                                                                                      context,
                                                                                                                      _,
                                                                                                                    ) {
                                                                                                                      final s = widget.settings;
                                                                                                                      setCurrentLocale(
                                                                                                                        localeForLanguage(
                                                                                                                          s.appLanguage,
                                                                                                                        ),
                                                                                                                      );
                                                                                                                      return MaterialApp(
                                                                                                                        title: 'luma',
                                                                                                                        debugShowCheckedModeBanner: false,
                                                                                                                        theme: LumaTheme.from(
                                                                                                                          Brightness.light,
                                                                                                                          s.accentSeed,
                                                                                                                          s.themeStyle,
                                                                                                                        ),
                                                                                                                        darkTheme: LumaTheme.from(
                                                                                                                          Brightness.dark,
                                                                                                                          s.accentSeed,
                                                                                                                          s.themeStyle,
                                                                                                                        ),
                                                                                                                        themeMode: s.themeMode,
                                                                                                                        locale: localeForLanguage(
                                                                                                                          s.appLanguage,
                                                                                                                        ),
                                                                                                                        supportedLocales: L.supportedLocales,
                                                                                                                        localizationsDelegates: [
                                                                                                                          L.delegate,
                                                                                                                          GlobalMaterialLocalizations.delegate,
                                                                                                                          GlobalWidgetsLocalizations.delegate,
                                                                                                                          GlobalCupertinoLocalizations.delegate,
                                                                                                                          FlutterQuillLocalizations.delegate,
                                                                                                                        ],
                                                                                                                        home: TextLibraryScope(
                                                                                                                          repository: _textLibraryRepository,
                                                                                                                          child: _BootGate(
                                                                                                                            bootstrap: _bootstrap,
                                                                                                                            accent: LumaTheme.accentFor(
                                                                                                                              Brightness.dark,
                                                                                                                              s.accentSeed,
                                                                                                                              s.themeStyle,
                                                                                                                            ),
                                                                                                                          ),
                                                                                                                        ),
                                                                                                                      );
                                                                                                                    },
                                                                                                              ),
                                                                                                            ),
                                                                                                          ),
                                                                                                        ),
                                                                                                      ),
                                                                                                    ),
                                                                                                  ),
                                                                                                ),
                                                                                              ),
                                                                                            ),
                                                                                          ),
                                                                                        ),
                                                                                      ),
                                                                                    ),
                                                                                  ),
                                                                                ),
                                                                              ),
                                                                            ),
                                                                          ),
                                                                        ),
                                                                      ),
                                                                    ),
                                                                  ),
                                                                ),
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Prepares the shell offstage while the splash covers startup work.
class _BootGate extends StatefulWidget {
  const _BootGate({required this.bootstrap, required this.accent});

  final Future<void> bootstrap;

  /// Already resolved for the active style — the splash paints its moon and
  /// progress fill with it (see [LumaTheme.accentFor]).
  final Color accent;

  @override
  State<_BootGate> createState() => _BootGateState();
}

class _BootGateState extends State<_BootGate> {
  bool _showSplash = true;

  @override
  Widget build(BuildContext context) {
    final sync = SyncScope.of(context);
    final plan = planById(SettingsScope.of(context).selectedPlanId);
    final edition = plan.id == 'core' ? 'Free edition' : '${plan.name} edition';
    return Stack(
      fit: StackFit.expand,
      children: [
        TickerMode(
          enabled: !_showSplash,
          child: Offstage(
            offstage: _showSplash,
            child: const RepaintBoundary(child: AppShell()),
          ),
        ),
        // An admin-forced password reset layers over the (already built) app
        // rather than replacing it: the shell keeps its state, and the moment
        // the new password is set this comes down again. See
        // PasswordResetPage for why this device stays signed in meanwhile.
        ListenableBuilder(
          listenable: sync,
          builder: (context, _) => sync.passwordResetRequired
              ? PasswordResetPage(sync: sync)
              : const SizedBox.shrink(),
        ),
        if (_showSplash)
          SplashScreen(
            bootstrap: widget.bootstrap,
            accent: widget.accent,
            version: AppVersion.isReleaseBuild
                ? 'v${AppVersion.current}'
                : 'Dev build',
            edition: edition,
            onDone: () {
              setState(() => _showSplash = false);
              unawaited(UpdateService.cleanUpOldDownloads());
              // Check for updates once the app is visible; the prompt (if any)
              // then layers over the warm app.
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) checkAndPromptForUpdate(context);
              });
              // New installs, and devices whose local-only identity was just
              // migrated away (see SyncService.init), have no account at
              // all — prompt them to create one.
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) maybePromptAccountSetup(context);
              });
            },
          ),
      ],
    );
  }
}

/// Shows the account setup dialog the first time the app is opened on a
/// device with no account at all (new installs, and devices whose
/// local-only identity was just migrated away — see [SyncService.init]).
///
/// If the user closes it without completing sign-in/registration/local
/// setup, this is not called again automatically on later launches — see
/// [SyncService.accountSetupPromptDismissed]. It can still always be opened
/// by hand from Settings → Sync & account.
Future<void> maybePromptAccountSetup(BuildContext context) async {
  final sync = SyncScope.of(context);
  if (sync.p2pReady || sync.accountSetupPromptDismissed) return;
  final completed = await showAccountSetupDialog(context, sync, initialMode: 1);
  if (!completed) await sync.dismissAccountSetupPrompt();
}
