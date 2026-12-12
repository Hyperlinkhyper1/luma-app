// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class LZh extends L {
  LZh([String locale = 'zh']) : super(locale);

  @override
  String get spotifyRangeYear => '最近 12 个月';

  @override
  String get spotifyRangeAll => '全部时间';

  @override
  String get spotifySortTime => '按时长';

  @override
  String get spotifySortPlays => '按播放次数';

  @override
  String spotifyMinutesValue(String value) {
    return '$value 分钟';
  }

  @override
  String spotifyPlaysValue(int count, String value) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$value 次播放',
    );
    return '$_temp0';
  }

  @override
  String spotifyDaysValue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 天',
    );
    return '$_temp0';
  }

  @override
  String spotifyTotalTime(String hours, String days) {
    return '$hours 小时，相当于连续播放 $days 天';
  }

  @override
  String spotifyChange(String change) {
    return '与上一时段相比 $change';
  }

  @override
  String get spotifyStatArtists => '艺人';

  @override
  String get spotifyStatTracks => '歌曲';

  @override
  String get spotifyStatAlbums => '专辑';

  @override
  String spotifyNewArtists(String count) {
    return '$count 位首次收听';
  }

  @override
  String get spotifyStatDailyAverage => '日均时长';

  @override
  String get spotifyStatActiveDays => '听歌天数';

  @override
  String spotifyOutOfDays(String count) {
    return '共 $count 天';
  }

  @override
  String get spotifyStatSkipRate => '跳过率';

  @override
  String spotifyShuffleShare(String percent) {
    return '$percent 随机播放';
  }

  @override
  String get spotifyTopAlbums => '热门专辑';

  @override
  String get spotifyTimelineTitle => '收听趋势';

  @override
  String get spotifyHoursTitle => '一天中的时段';

  @override
  String get spotifyWeekdaysTitle => '星期分布';

  @override
  String get spotifyHighlights => '亮点';

  @override
  String get spotifyBiggestDay => '收听最多的一天';

  @override
  String get spotifyLongestStreak => '最长连续天数';

  @override
  String get spotifyLongestSession => '最长一次收听';

  @override
  String get spotifyOnRepeat => '单曲循环最多';

  @override
  String spotifyOnDate(String value, String date) {
    return '$date：$value';
  }

  @override
  String get spotifyPeakHour => '最爱时段';

  @override
  String get spotifyOnThisDay => '往年今日';

  @override
  String get spotifyOnThisDaySubtitle => '往年同一天你听得最多的歌曲';

  @override
  String get spotifyShowAll => '查看全部';

  @override
  String get spotifyNewEntry => '新';

  @override
  String get spotifyNewEntryHint => '上一时段未播放';

  @override
  String spotifyRankBefore(int rank) {
    return '上一时段第 $rank 名';
  }

  @override
  String get spotifyFirstPlayed => '首次播放';

  @override
  String get spotifyLastPlayed => '最近播放';

  @override
  String get spotifyOpen => '在 Spotify 中打开';

  @override
  String get spotifyReimportNotice =>
      '此导入来自旧版 luma。请重新导入 Spotify 数据，以添加封面、专辑、图表和每首歌的收听分钟数。';

  @override
  String get spotifyImportPrompt => '导入 Spotify 历史记录，查看多年来每首歌的收听分钟数、专辑和图表。';

  @override
  String spotifyLiveEstimate(String date) {
    return '$date 之后的播放来自已连接的账户，按完整歌曲计算。';
  }

  @override
  String get spotifyHistoryImport => '导入 Spotify 历史记录';

  @override
  String get spotifyHistoryReplace => '替换导入';

  @override
  String get spotifyHistoryRemove => '删除导入';

  @override
  String get spotifyHistoryLocal => '已导入的历史记录';

  @override
  String get spotifyHistoryPrivacy => '你的收听历史保留在此设备上。封面从 Spotify 查询。';

  @override
  String get spotifyHistoryMinutes => '音乐收听时长';

  @override
  String get spotifyHistoryPlays => '音乐播放次数';

  @override
  String spotifyHistoryDates(String first, String last) {
    return '$first至$last';
  }

  @override
  String get spotifyHistoryInvalid =>
      '请选择包含音乐播放记录且符合 128 MB 导入限制的 Spotify ZIP 或 JSON 文件。';

  @override
  String get spotifyHistoryImportFailed => '无法导入 Spotify 历史记录。';

  @override
  String get spotifyHistoryRemoveFailed => '无法删除已导入的 Spotify 历史记录。';

  @override
  String get spotifyHistoryReadFailed => '无法读取已保存的 Spotify 历史记录。';

  @override
  String get settingsUsage => '用量';

  @override
  String settingsUsageResetsAt(String time) {
    return '$time 重置';
  }

  @override
  String get settingsUsageExtras => '每周附加额度';

  @override
  String get settingsUsageAiChecks => 'AI 检测器审查';

  @override
  String get settingsUsageCredits => '用量额度';

  @override
  String get settingsUsageCreditsSub => '可用于任何任务。';

  @override
  String settingsUsageCreditsTokens(String amount) {
    return '$amount 个令牌';
  }

  @override
  String get settingsUsageCreditsNote => '达到套餐限额后会自动使用额度。';

  @override
  String get settingsUsageCreditsGet => '获取额度';

  @override
  String get settingsUsageSignedOut => '登录已获批准的 luma 账户即可查看用量。';

  @override
  String get mapMakerCityPlanner => '城市规划器';

  @override
  String get mapMakerNewCity => '新建城市规划';

  @override
  String mapMakerCityDefaultTitle(int number) {
    return '城市规划 $number';
  }

  @override
  String mapMakerCityRoadType(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'street': '街道',
      'avenue': '大道',
      'highway': '高速公路',
      'pedestrian': '步行道',
      'other': '道路',
    });
    return '$_temp0';
  }

  @override
  String mapMakerCityBuildingType(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'house': '住宅',
      'apartment': '公寓',
      'shop': '商店',
      'office': '办公楼',
      'school': '学校',
      'hospital': '医院',
      'park': '公园',
      'tree': '树木',
      'other': '建筑',
    });
    return '$_temp0';
  }

  @override
  String get mapMakerCitySelect => '选择';

  @override
  String get mapMakerCityPan => '平移';

  @override
  String get mapMakerCityRoads => '道路';

  @override
  String get mapMakerCityBuildings => '建筑';

  @override
  String get mapMakerCityUndo => '撤销';

  @override
  String get mapMakerCityRedo => '重做';

  @override
  String get mapMakerCityRotate => '旋转';

  @override
  String get mapMakerCityDelete => '删除';

  @override
  String get mapMakerCityGrid => '网格';

  @override
  String get mapMakerCityZoomIn => '放大';

  @override
  String get mapMakerCityZoomOut => '缩小';

  @override
  String get mapMakerCityResetView => '重置视图';

  @override
  String get mapMakerCitySave => '保存';

  @override
  String get mapMakerCitySaved => '城市规划已保存';

  @override
  String get mapMakerCityFinishRoad => '完成道路';

  @override
  String get mapMakerCityCancelRoad => '取消道路';

  @override
  String get mapMakerCityRoadHint => '点击添加顶点。完成道路后，使用“选择”拖动顶点。';

  @override
  String get mapMakerCityPlaceHint => '点击放置。启用道路连接后，地块会沿路对齐并添加出入口。';

  @override
  String get mapMakerCitySelectHint => '选择要素。拖动道路顶点或移动建筑。';

  @override
  String get mapMakerCityPanHint => '拖动可平移视图，滚动或双指缩放可调整大小。';

  @override
  String mapMakerCityStats(int roads, int buildings) {
    return '$roads 条道路 · $buildings 座建筑';
  }

  @override
  String get mapMakerCityMenu => '地图';

  @override
  String get mapMakerCityRoadDraftHint => '请至少添加两个不同的节点。';

  @override
  String get mapMakerCityName => '名称';

  @override
  String get mapMakerCityDescription => '规划街道、大道、高速公路、住宅、公园和公共建筑。';

  @override
  String get mapMakerNewMap => '新建地图';

  @override
  String get mapMakerTransitMap => '交通线路图';

  @override
  String get mapMakerCityEmptyHint => '创建城市规划或交通线路图，然后返回此处继续设计。';

  @override
  String get mapMakerSavedMaps => '已保存的地图';

  @override
  String get mapMakerCityRename => '重命名地图';

  @override
  String get mapMakerCityDeleteTitle => '删除地图？';

  @override
  String mapMakerCityDeleteMessage(String title) {
    return '删除“$title”？此操作无法撤销。';
  }

  @override
  String get mapMakerCityCancel => '取消';

  @override
  String get mapMakerCityOpen => '打开';

  @override
  String get homeTileSteamGamePrice => 'Steam 游戏价格';

  @override
  String get homeTileCs2SkinPrice => 'CS2 皮肤价格';

  @override
  String get homeTileCs2TrackedGraph => '已跟踪 CS2 皮肤图表';

  @override
  String get homeChooseSteamGame => '选择 Steam 游戏';

  @override
  String get homeChooseCs2Skin => '选择 CS2 皮肤';

  @override
  String get homeSteamAllGames => '所有已跟踪游戏';

  @override
  String get homeSteamAllSkins => '所有已跟踪 CS2 皮肤';

  @override
  String get homeSteamGamesEmpty => '在 Steam Tools 中跟踪游戏，即可在此添加其价格。';

  @override
  String get homeSteamSkinsEmpty => '在 Steam Tools 中跟踪 CS2 皮肤，即可在此添加其价格或图表。';

  @override
  String get homeSteamGameUnavailable => '此游戏已不再跟踪。请在磁贴设置中选择其他游戏。';

  @override
  String get homeSteamSkinUnavailable => '此 CS2 皮肤已不再跟踪。请在磁贴设置中选择其他皮肤。';

  @override
  String get homeSteamDataError => '无法加载 Steam Tools 数据。';

  @override
  String get homeOpenSteamTools => '打开 Steam Tools';

  @override
  String get homeSteamSavedPrices => '最近保存的价格';

  @override
  String get homeSteamMixedCurrency => '这些价格使用不同货币，无法合并到同一张图表中。';

  @override
  String homeSteamPriceChecked(String date) {
    return '检查时间：$date';
  }

  @override
  String get teamClipboardSettings => '设置';

  @override
  String get teamSettingsTitle => '团队设置';

  @override
  String get teamSettingsSubtitle =>
      '只有负责人能看到此标签页。可以单独给成员额外权限，也可以给他们一个标签，并设置拥有该标签的人能做什么。';

  @override
  String get teamSettingsMembers => '成员';

  @override
  String get teamSettingsTags => '标签';

  @override
  String get teamSettingsNewTag => '新建标签';

  @override
  String get teamSettingsNoTags => '还没有标签。创建一个（例如建模师或测试员），即可一次性给一组人相同的权限。';

  @override
  String get teamSettingsLeadEverything => '负责人 · 拥有全部权限';

  @override
  String teamSettingsPermissionCount(int count, int total) {
    return '$total 项权限中的 $count 项';
  }

  @override
  String teamSettingsTagMembers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 名成员',
      zero: '没有人',
    );
    return '$_temp0';
  }

  @override
  String teamSettingsTagPermissionCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 项权限',
      zero: '无权限',
    );
    return '$_temp0';
  }

  @override
  String teamSettingsEditMember(String name) {
    return '$name 的权限';
  }

  @override
  String get teamSettingsMemberTagsHint => '拥有标签的人会获得该标签允许的权限。';

  @override
  String get teamSettingsOwnPermissions => '个人权限';

  @override
  String teamSettingsFromTag(String tag) {
    return '来自 $tag';
  }

  @override
  String get teamSettingsEditTag => '编辑标签';

  @override
  String get teamSettingsTagName => '名称';

  @override
  String get teamSettingsTagNameHint => '建模师、测试员…';

  @override
  String get teamSettingsTagColor => '颜色';

  @override
  String get teamSettingsTagPermissions => '拥有此标签的人可以';

  @override
  String get teamSettingsTagWearers => '谁拥有此标签';

  @override
  String get teamSettingsDeleteTag => '删除标签';

  @override
  String teamSettingsDeleteTagConfirm(String name) {
    return '删除标签 $name？拥有它的人将失去它所给的权限。';
  }

  @override
  String get teamSettingsEntryTags => '条目标签';

  @override
  String get teamSettingsEntryTagsHint => '任何人都可以给条目加上这些标签并按标签筛选看板。只有负责人能创建。';

  @override
  String teamSettingsEntryTagCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '用于 $count 个条目',
      zero: '尚未使用',
    );
    return '$_temp0';
  }

  @override
  String get teamSettingsEntryTagNameHint => '方块、生物、1.21 移植…';

  @override
  String teamSettingsDeleteEntryTagConfirm(String name) {
    return '删除标签 $name？所有带此标签的条目都会被移除该标签。';
  }

  @override
  String get teamSettingsNoMembers => '团队里还没有其他人。管理员可在后台添加成员。';

  @override
  String get teamSettingsGroupBoard => '看板';

  @override
  String get teamSettingsGroupLibrary => '资源库';

  @override
  String get teamSettingsGroupBot => 'Discord 机器人';

  @override
  String get teamPermMarkAdded => '标记为已添加或已修复';

  @override
  String get teamPermMarkAddedBody => '将条目移到“已添加”（缺陷为“已修复”），或移回。';

  @override
  String get teamPermEditAny => '编辑任何条目';

  @override
  String get teamPermEditAnyBody => '修改他人条目的标题、简介和类型。';

  @override
  String get teamPermCloseAny => '关闭任何讨论串';

  @override
  String get teamPermCloseAnyBody => '关闭或重新打开他人发起的讨论串。';

  @override
  String get teamPermRemoveAny => '删除任何内容';

  @override
  String get teamPermRemoveAnyBody => '删除任何条目或文件，即使他人也有贡献。';

  @override
  String get teamPermLibrary => '管理资源库';

  @override
  String get teamPermLibraryBody => '添加、修改和移除全队共享的模组。';

  @override
  String get teamPermBotSettings => '修改机器人设置';

  @override
  String get teamPermBotSettingsBody => '开关机器人及其插件，并编辑它们的规则。';

  @override
  String get teamPermBotToken => '编辑机器人凭据';

  @override
  String get teamPermBotTokenBody => '关联、替换或取消关联机器人的令牌。';

  @override
  String get teamClipboardLibrary => '素材库';

  @override
  String get teamLibraryMods => '模组';

  @override
  String get teamLibraryAddMod => '添加模组';

  @override
  String get teamLibraryCheckUpdates => '检查更新';

  @override
  String get teamLibraryCheckStarted => '正在向 Modrinth 查询新版本…';

  @override
  String get teamLibraryEmptyTitle => '素材库中还没有模组';

  @override
  String get teamLibraryEmptyLead =>
      '从 Modrinth 添加一个模组，服务器会在这里为整个团队解包它的纹理、模型和数据文件。每当有新版本发布，素材库都会自动重新加载。';

  @override
  String get teamLibraryEmptyMember =>
      '团队负责人选择全队共享的模组。你也可以添加自己的模组：它们只在这台设备上解包，只有你能看到。';

  @override
  String get teamLibraryTeamSection => '团队';

  @override
  String get teamLibraryLocalSection => '这台设备';

  @override
  String get teamLibraryNoTeamMods => '团队负责人还没有为团队添加模组。';

  @override
  String get teamLibraryNoTeamModsLead => '还没有团队模组。点“添加模组”即可为所有人添加。';

  @override
  String get teamLibraryLocalHint =>
      '在这里添加的模组会从 Modrinth 下载并在这台设备上解包。只有你能看到，团队素材库不受影响。';

  @override
  String get teamLibraryAddLocal => '添加到这台设备';

  @override
  String get teamLibraryAddLocalTitle => '添加到这台设备';

  @override
  String get teamLibraryAddLocalHint =>
      '选择一个模组或资源包。它只会在这台设备上下载并解包，与团队模组分开，并在此标签页打开时检查更新。';

  @override
  String get teamLibraryLocalPill => '这台设备';

  @override
  String get teamLibraryRemoveLocal => '从这台设备移除';

  @override
  String teamLibraryRemoveLocalConfirm(String title) {
    return '要从这台设备移除 $title 吗？它解包的文件会在这里删除，团队素材库不受影响。';
  }

  @override
  String get teamLibraryUnpackingLocalBody =>
      '正在从 Modrinth 下载 jar 并在这台设备上解包其素材。此页面会自动更新。';

  @override
  String get teamLibraryPickMod => '选择一个模组来浏览它的素材。';

  @override
  String get teamLibraryQueued => '排队中';

  @override
  String get teamLibraryLoading => '正在解包…';

  @override
  String get teamLibraryFailed => '失败';

  @override
  String teamLibraryUnpackingTitle(String title) {
    return '正在解包 $title';
  }

  @override
  String get teamLibraryUnpackingBody =>
      '服务器正在从 Modrinth 下载 jar 并解包其中的素材。此页面会自动更新。';

  @override
  String get teamLibraryFailedTitle => '无法解包此模组';

  @override
  String teamLibraryFileCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个文件',
    );
    return '$_temp0';
  }

  @override
  String teamLibraryUnpackedAgo(String time) {
    return '$time解包';
  }

  @override
  String teamLibraryCheckedAgo(String time) {
    return '$time检查';
  }

  @override
  String teamLibraryReloaded(String title, String version) {
    return '$title 已更新到 $version，素材库已重新加载。';
  }

  @override
  String teamLibrarySkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '有 $count 个文件无法读取，已跳过。',
    );
    return '$_temp0';
  }

  @override
  String get teamLibraryAnyLoader => '任意加载器';

  @override
  String get teamLibraryAnyVersion => '任意游戏版本';

  @override
  String get teamLibraryLoader => '加载器';

  @override
  String get teamLibraryGameVersion => '游戏版本';

  @override
  String get teamLibraryChangeVersions => '更改版本';

  @override
  String get teamLibraryChangeVersionsBody =>
      '素材库会保存 Modrinth 上该加载器和游戏版本的最新版本，并在有更新时重新加载。';

  @override
  String get teamLibraryRemove => '从素材库移除';

  @override
  String teamLibraryRemoveConfirm(String title) {
    return '要从素材库移除 $title 吗？它解包的文件将对整个团队删除。';
  }

  @override
  String get teamLibrarySearchModrinth => '搜索 Modrinth';

  @override
  String get teamLibrarySearchFiles => '搜索文件';

  @override
  String get teamLibraryOpenModrinth => '在 Modrinth 上打开';

  @override
  String get teamLibraryTextures => '纹理';

  @override
  String get teamLibraryModels => '模型';

  @override
  String get teamLibraryBlockstates => '方块状态';

  @override
  String get teamLibraryLang => '语言';

  @override
  String get teamLibraryData => '数据';

  @override
  String teamLibraryAddedBy(String name) {
    return '由 $name 添加';
  }

  @override
  String get teamLibraryEarlierVersions => '早期版本';

  @override
  String get teamLibraryResourcePack => '资源包';

  @override
  String teamLibraryDownloads(String count) {
    return '$count 次下载';
  }

  @override
  String get teamLibraryAllNamespaces => '所有命名空间';

  @override
  String get teamLibraryAddTitle => '添加到素材库';

  @override
  String get teamLibraryAddHint => '选择一个模组或资源包。它的最新版本会立即解包，并在每次更新时重新解包。';

  @override
  String get teamClipboardTasks => '任务';

  @override
  String get teamClipboardDiscordBot => 'Discord 机器人';

  @override
  String get teamDiscordForumsTitle => '论坛跟踪';

  @override
  String get teamDiscordForumsHint => '将 #bug-reports 等论坛中的新帖子连同文件一起添加到剪贴板。';

  @override
  String get teamDiscordNoForumRules => '还没有跟踪任何论坛。';

  @override
  String get teamDiscordNewForum => '跟踪论坛';

  @override
  String get teamDiscordEditForum => '编辑跟踪的论坛';

  @override
  String get teamDiscordForumLabel => '论坛频道';

  @override
  String get teamDiscordForumRequired => '请选择一个论坛。';

  @override
  String get teamDiscordNoForumsSeen => '机器人看不到任何论坛频道。它需要在线，并且所在服务器中有论坛。';

  @override
  String get teamDiscordTagsLabel => '仅限带有这些标签的帖子';

  @override
  String get teamDiscordTagsHint => '不选则接收所有帖子。';

  @override
  String get teamDiscordAllPosts => '所有帖子';

  @override
  String get teamDiscordKindLabel => '在剪贴板中添加为';

  @override
  String get teamDiscordRequireLabel => '帖子必须包含';

  @override
  String get teamDiscordRequireNone => '无特别要求';

  @override
  String get teamDiscordRequireImage => '一张截图';

  @override
  String get teamDiscordRequireLog => '一个日志文件';

  @override
  String get teamDiscordRequireEither => '截图或日志文件';

  @override
  String get teamDiscordRequireBoth => '截图和日志文件';

  @override
  String get teamDiscordMissingLabel => '缺少内容时的回复';

  @override
  String get teamDiscordMissingHint => '会在帖子中发布并提及作者。留空则不回复。帖子仍会添加到剪贴板。';

  @override
  String get teamDiscordMissingDefault => '感谢反馈！请附上截图和你的 latest.log，方便我们排查。';

  @override
  String get teamDiscordDoneLabel => '修复或关闭时的回复';

  @override
  String teamDiscordDoneHint(String token) {
    return '$token 会替换为 “fixed”、“added” 或 “closed”。随后机器人会关闭该帖子。留空则直接关闭。';
  }

  @override
  String teamDiscordDoneDefault(String token) {
    return '我们这边已 $token。感谢反馈！';
  }

  @override
  String teamDiscordLogForum(String user, String title) {
    return '$user 发布了“$title”';
  }

  @override
  String teamDiscordLogForumDone(String title) {
    return '已关闭帖子“$title”';
  }

  @override
  String teamClipboardFromDiscord(String name) {
    return '来自 Discord · $name 发布';
  }

  @override
  String get teamClipboardOpenInDiscord => '在 Discord 中打开';

  @override
  String get teamClipboardViaDiscord => '来自 Discord';

  @override
  String get teamClipboardMissingImage => '仍缺少截图';

  @override
  String get teamClipboardMissingLog => '仍缺少日志文件';

  @override
  String get teamClipboardMissingBoth => '仍缺少截图和日志文件';

  @override
  String get teamClipboardMissingEither => '仍缺少截图或日志文件';

  @override
  String get teamClipboardDiscordOnly => '仅在 Discord 上';

  @override
  String get teamClipboardLogTail => '仅显示日志末尾。复制或下载即可查看完整文件。';

  @override
  String get teamDiscordPlugins => '插件';

  @override
  String get teamDiscordPluginsHint => '开启你希望机器人在 Discord 服务器中执行的功能。';

  @override
  String get teamDiscordUtilities => '实用工具';

  @override
  String get teamDiscordSpamTitle => '垃圾信息过滤';

  @override
  String get teamDiscordSpamHint => '删除邀请链接、不需要的链接、大量提及、全大写刷屏和消息洪流。';

  @override
  String get teamDiscordBoardUpdatesTitle => '看板动态';

  @override
  String get teamDiscordBoardUpdatesHint => '当剪贴板上的条目被提交、修复或关闭时，在频道中发帖。';

  @override
  String get teamDiscordSchedulesTitle => '定时消息';

  @override
  String get teamDiscordSchedulesHint => '每周在你选择的日期和时间，在频道中发送一条消息。';

  @override
  String get teamDiscordNoSpam => '还没有垃圾信息规则。添加一条即可开始过滤。';

  @override
  String get teamDiscordNoAnnouncers => '还没有频道接收看板动态。';

  @override
  String get teamDiscordNoSchedules => '还没有定时消息。';

  @override
  String get teamDiscordSpamInvites => '邀请链接';

  @override
  String get teamDiscordSpamLinks => '链接';

  @override
  String get teamDiscordSpamMentions => '大量提及';

  @override
  String get teamDiscordSpamCaps => '大写字母过多';

  @override
  String get teamDiscordSpamFlood => '消息洪流';

  @override
  String get teamDiscordSpamRepeat => '重复消息';

  @override
  String get teamDiscordSpamInvitesHint => '删除指向其他 Discord 服务器的邀请。';

  @override
  String get teamDiscordSpamLinksHint => '删除指向不在允许列表中网站的链接。';

  @override
  String teamDiscordSpamMentionsHint(int limit) {
    return '删除提及超过 $limit 个人或身份组的消息。';
  }

  @override
  String teamDiscordSpamCapsHint(int limit) {
    return '删除大写字母超过 $limit% 的消息。';
  }

  @override
  String teamDiscordSpamFloodHint(int limit) {
    return '删除同一成员 10 秒内超过 $limit 条的消息。';
  }

  @override
  String teamDiscordSpamRepeatHint(int limit) {
    return '删除连续发送超过 $limit 次的相同消息。';
  }

  @override
  String teamDiscordAllowCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已允许 $count 个网站',
      zero: '未允许任何网站',
    );
    return '$_temp0';
  }

  @override
  String get teamDiscordNewSpam => '新建垃圾信息规则';

  @override
  String get teamDiscordEditSpam => '编辑垃圾信息规则';

  @override
  String get teamDiscordSpamCheckLabel => '检测';

  @override
  String get teamDiscordSpamLimitLabel => '上限';

  @override
  String get teamDiscordAllowLabel => '允许的网站';

  @override
  String get teamDiscordAllowHint => '每行一个，例如 modrinth.com。子域名也算在内。';

  @override
  String get teamDiscordNewAnnouncer => '新建看板动态';

  @override
  String get teamDiscordEditAnnouncer => '编辑看板动态';

  @override
  String get teamDiscordChannelLabel => '频道';

  @override
  String get teamDiscordChannelRequired => '请选择一个频道。';

  @override
  String get teamDiscordNoChannelsSeen => '机器人看不到任何文字频道。请确认它在线并已被邀请到你的服务器。';

  @override
  String get teamDiscordEventsLabel => '在条目以下情况时发帖';

  @override
  String get teamDiscordEventsRequired => '请至少选择一项。';

  @override
  String get teamDiscordEventNew => '被提交';

  @override
  String get teamDiscordEventClaimed => '被认领';

  @override
  String get teamDiscordEventDone => '被标记为完成';

  @override
  String get teamDiscordEventAdded => '被修复或添加';

  @override
  String get teamDiscordEventClosed => '被关闭';

  @override
  String get teamDiscordKindsLabel => '类型';

  @override
  String get teamDiscordKindsHint => '全部不选即可发布所有类型的动态。';

  @override
  String get teamDiscordAllKinds => '所有类型';

  @override
  String get teamDiscordNewSchedule => '新建定时消息';

  @override
  String get teamDiscordEditSchedule => '编辑定时消息';

  @override
  String get teamDiscordDaysLabel => '日期';

  @override
  String get teamDiscordDaysRequired => '请至少选择一天。';

  @override
  String get teamDiscordTimeLabel => '时间';

  @override
  String get teamDiscordTimeHint => '按你的时钟计算。机器人会在一分钟内发送。';

  @override
  String get teamDiscordEveryDay => '每天';

  @override
  String get teamDiscordMessageLabel => '消息';

  @override
  String get teamDiscordMessageRequired => '请输入消息。';

  @override
  String teamDiscordLogSpam(String user, String reason) {
    return '已删除 $user 的垃圾信息（$reason）';
  }

  @override
  String teamDiscordLogBoard(String title) {
    return '已为“$title”发布看板动态';
  }

  @override
  String teamDiscordLogSchedule(String message) {
    return '已发送“$message”';
  }

  @override
  String get teamDiscordEssentials => '基础功能';

  @override
  String get teamDiscordBotSettings => '机器人设置';

  @override
  String get teamDiscordEnable => '启用';

  @override
  String get teamDiscordManage => '管理';

  @override
  String get teamDiscordView => '查看';

  @override
  String get teamDiscordEnabled => '已启用';

  @override
  String get teamDiscordPluginOff => '已关闭';

  @override
  String get teamDiscordRules => '规则';

  @override
  String get teamDiscordNotLinkedBanner => '还没有关联机器人，这些插件会等到关联后才生效。请在机器人设置中关联。';

  @override
  String get teamDiscordNoBot => '未关联机器人';

  @override
  String teamDiscordRuleCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 条规则',
      zero: '还没有规则',
    );
    return '$_temp0';
  }

  @override
  String get teamDiscordStatusOnline => '在线';

  @override
  String get teamDiscordStatusConnecting => '正在连接…';

  @override
  String get teamDiscordStatusOff => '已关闭';

  @override
  String get teamDiscordStatusError => '未连接';

  @override
  String get teamDiscordErrorBadToken => 'Discord 不再接受此令牌。请在开发者门户中重置令牌后重新关联。';

  @override
  String get teamDiscordErrorIntents =>
      '请在开发者门户的机器人页面中开启 Message Content Intent，然后在这里关闭再打开机器人。';

  @override
  String get teamDiscordErrorNetwork => '服务器暂时无法连接 Discord，会继续重试。';

  @override
  String get teamDiscordErrorOther => 'Discord 关闭了连接。关闭再打开机器人即可重试。';

  @override
  String get teamDiscordSetupTitle => '关联你的 Discord 机器人';

  @override
  String get teamDiscordSetupBody => '机器人运行在 luma 服务器上，所以即使所有人的应用都已关闭，它也会继续工作。';

  @override
  String get teamDiscordStep1 => '在 Discord 开发者门户中创建一个应用，并打开它的 Bot 页面。';

  @override
  String get teamDiscordStep2 => '在那里开启 Message Content Intent，然后重置并复制令牌。';

  @override
  String get teamDiscordStep3 => '在下方粘贴令牌。服务器会向 Discord 验证并保存它，之后不会再显示。';

  @override
  String get teamDiscordOpenPortal => '打开开发者门户';

  @override
  String get teamDiscordTokenLabel => '机器人令牌';

  @override
  String get teamDiscordLink => '关联机器人';

  @override
  String get teamDiscordNotLinkedMember => '还没有关联机器人。团队负责人可以在这里关联。';

  @override
  String get teamDiscordNoServers => '还没有加入任何服务器。负责人可以通过“添加到服务器”添加。';

  @override
  String teamDiscordInServers(String servers) {
    return '已加入 $servers';
  }

  @override
  String get teamDiscordAddToServer => '添加到服务器';

  @override
  String get teamDiscordReplaceToken => '更换令牌';

  @override
  String get teamDiscordUnlink => '取消关联';

  @override
  String teamDiscordUnlinkConfirm(String name) {
    return '取消关联 $name？在负责人重新关联机器人之前它会离线。规则会保留。';
  }

  @override
  String get teamDiscordLeadOnly => '只有团队负责人可以修改机器人。';

  @override
  String get teamDiscordAutomodTitle => '自动审核';

  @override
  String get teamDiscordAutomodHint => '删除包含以下任一词语的消息。';

  @override
  String get teamDiscordRepliesTitle => '自动回复';

  @override
  String get teamDiscordRepliesHint => '回复提到触发词的消息。';

  @override
  String get teamDiscordAddRule => '添加规则';

  @override
  String get teamDiscordNoAutomod => '还没有屏蔽词。';

  @override
  String get teamDiscordNoReplies => '还没有自动回复。';

  @override
  String get teamDiscordWordsLabel => '词语';

  @override
  String get teamDiscordWordsHint => '每行一个，或用逗号分隔';

  @override
  String get teamDiscordWordsRequired => '请至少添加一个词。';

  @override
  String get teamDiscordWholeWord => '仅匹配完整单词';

  @override
  String get teamDiscordWholeWordHint => '这样 \"ass\" 不会误伤 \"class\"。';

  @override
  String get teamDiscordWarnLabel => '警告（可选）';

  @override
  String get teamDiscordWarnHint => '在频道中发布并提及发送者';

  @override
  String get teamDiscordWarns => '发送警告';

  @override
  String get teamDiscordTimeoutLabel => '禁言';

  @override
  String get teamDiscordTimeoutNone => '不禁言';

  @override
  String teamDiscordTimeoutShort(String duration) {
    return '禁言 $duration';
  }

  @override
  String teamDiscordMinutes(int count) {
    return '$count 分钟';
  }

  @override
  String teamDiscordHours(int count) {
    return '$count 小时';
  }

  @override
  String teamDiscordDays(int count) {
    return '$count 天';
  }

  @override
  String get teamDiscordTriggersLabel => '触发词';

  @override
  String get teamDiscordReplyLabel => '回复内容';

  @override
  String get teamDiscordReplyRequired => '请填写回复内容。';

  @override
  String get teamDiscordMatchLabel => '匹配方式';

  @override
  String get teamDiscordMatchWord => '作为单词';

  @override
  String get teamDiscordMatchContains => '任意位置';

  @override
  String get teamDiscordMatchExact => '整条消息';

  @override
  String get teamDiscordNewAutomod => '新建自动审核规则';

  @override
  String get teamDiscordEditAutomod => '编辑自动审核规则';

  @override
  String get teamDiscordNewReply => '新建自动回复';

  @override
  String get teamDiscordEditReply => '编辑自动回复';

  @override
  String get teamDiscordDeleteRule => '删除规则';

  @override
  String get teamDiscordActivity => '最近活动';

  @override
  String get teamDiscordNoActivity => '暂无内容。这里显示服务器上次启动以来机器人执行的操作。';

  @override
  String get teamDiscordUsage => '资源占用';

  @override
  String get teamDiscordUsageHint =>
      '只统计机器人自身的占用。它运行在 luma 服务器内，服务器的其他工作（同步、控制台、其他插件）不计入。';

  @override
  String get teamDiscordUsageCpu => 'CPU';

  @override
  String teamDiscordUsageCpuDetail(int cores, String time) {
    return '占服务器全部 $cores 个核心 · 累计 CPU 时间 $time';
  }

  @override
  String get teamDiscordUsageMemory => '内存';

  @override
  String get teamDiscordUsageMemoryDetail => '按机器人保存的内容估算：缓存、日志、规则和正在进行的下载';

  @override
  String get teamDiscordUsageDisk => '磁盘';

  @override
  String teamDiscordUsageDiskDetail(
    String settings,
    String attachments,
    String written,
  ) {
    return '设置 $settings · 附件 $attachments · 已写入 $written';
  }

  @override
  String get teamDiscordUsageNetwork => '网络';

  @override
  String teamDiscordUsageNetworkDetail(String down, String up) {
    return '累计下载 $down · 上传 $up';
  }

  @override
  String teamDiscordUsageSince(String when) {
    return '统计自服务器启动（$when）以来。';
  }

  @override
  String teamDiscordUsageWindow(int minutes) {
    return '最近 $minutes 分钟';
  }

  @override
  String get teamDiscordUsageWaiting => '服务器启动几秒后会出现第一次读数。';

  @override
  String get teamDiscordUsageUnavailable =>
      '该服务器尚未统计机器人的资源占用。更新 luma 服务器后即可查看。';

  @override
  String teamDiscordLogAutomod(String user, String word) {
    return '因“$word”删除了 $user 的消息';
  }

  @override
  String teamDiscordLogReply(String user, String word) {
    return '就“$word”回复了 $user';
  }

  @override
  String get teamClipboardTaskTitle => '任务标题';

  @override
  String get teamClipboardAssignee => '负责人';

  @override
  String get teamClipboardUnassigned => '未分配';

  @override
  String get teamClipboardStatus => '状态';

  @override
  String get teamClipboardUpdated => '更新时间';

  @override
  String get teamClipboardActivity => '文件 / 聊天';

  @override
  String get settingsTrackBackendAiUsage => '记录后端 AI 用量';

  @override
  String get settingsTrackBackendAiUsageSub =>
      '将应用功能通过 Luma 服务器发起的新 AI 调用计入 AI 用量。默认关闭。';

  @override
  String get trayOpen => '打开 luma';

  @override
  String get trayQuit => '退出 luma';

  @override
  String get navHome => '首页';

  @override
  String get navFileConverter => '文件转换器';

  @override
  String get navFinance => '财务';

  @override
  String get navPasswordManager => '密码管理';

  @override
  String get navNotes => '笔记';

  @override
  String get navAssistant => '助手';

  @override
  String get navPlugins => '插件';

  @override
  String get tabClose => '关闭标签页';

  @override
  String get tabNew => '新标签页';

  @override
  String get tabOpenPlugin => '打开其他插件';

  @override
  String get navSettings => '设置';

  @override
  String get navAccount => '账户';

  @override
  String get navConvert => '转换';

  @override
  String get navVault => '保险库';

  @override
  String get navMore => '更多';

  @override
  String get shellPluginUnavailable => '插件不可用';

  @override
  String get shellStorageLimitMsg => '您已达到存储上限。在释放空间之前，新数据不会被保存或同步。';

  @override
  String get shellStorageManage => '管理';

  @override
  String get shellStorageDismiss => '关闭';

  @override
  String get settingsAppearance => '外观';

  @override
  String get settingsAppearanceSub => '让 luma 属于你。';

  @override
  String get settingsPageSubtitle => '调整 luma 的外观、行为和助手。';

  @override
  String get settingsTheme => '主题';

  @override
  String get settingsAccentColor => '强调色';

  @override
  String get settingsThemeStyle => '主题风格';

  @override
  String get settingsThemeStyleDefault => '默认';

  @override
  String get settingsThemeStyleDefaultSub => 'luma 的原本样子——干净的表面和你选择的强调色。';

  @override
  String get settingsThemeStyleCoffee => '咖啡';

  @override
  String get settingsThemeStyleCoffeeSub => '浓缩与奶油、更柔和的形状，还有在背后缓缓飘过的咖啡豆。';

  @override
  String get settingsThemeStyleLocked => 'Orbit 或 Nova';

  @override
  String get settingsThemeStyleUpgrade => '咖啡主题属于 Orbit 和 Nova。升级即可享用。';

  @override
  String get settingsAccentCoffeeNote => '咖啡主题自带配色，启用时强调色选择器会暂停。';

  @override
  String get settingsThemeStyleAutumn => '秋日';

  @override
  String get settingsThemeStyleAutumnSub => '铁锈红与丰收金、像素切角、街机按钮，还有缓缓飘落的落叶。';

  @override
  String get settingsThemeStyleUpgradeAutumn => '秋日主题属于 Orbit 和 Nova。升级即可启用。';

  @override
  String get settingsAccentAutumnNote => '秋日主题自带配色，启用时强调色选择器会暂停。';

  @override
  String get settingsGeneral => '通用';

  @override
  String get settingsGeneralSub => '应用的运行方式。';

  @override
  String get settingsLanguage => '语言';

  @override
  String get settingsOpenOnLaunch => '启动时打开';

  @override
  String get settingsHideAmounts => '在首页隐藏金额';

  @override
  String get settingsHideAmountsSub => '在仪表盘上遮掩余额，防止旁人窥视。';

  @override
  String get settingsLockPasswords => '锁定密码';

  @override
  String get settingsLockPasswordsSub => '需要 8 位 PIN 码才能查看或编辑已保存的凭据。';

  @override
  String get settingsAmericanGpa => '美式 GPA 制度';

  @override
  String get settingsAmericanGpaSub => '在“学校”插件中使用美国 4.0 GPA 制度，而不是荷兰 1-10 分制。';

  @override
  String get settingsNoAi => '不使用 AI';

  @override
  String get settingsNoAiSub => '隐藏所有使用 AI 的功能：助手、AI 插件以及其他页面中的 AI 按钮。';

  @override
  String get settingsAiAssistant => 'AI 助手';

  @override
  String get settingsAiAssistantSub => '选择服务商、管理密钥，让助手更合你心意。';

  @override
  String get settingsAbout => '关于';

  @override
  String get settingsResetDefaults => '恢复默认设置';

  @override
  String get settingsResetTitle => '重置设置？';

  @override
  String get settingsResetContent => '这将把主题、强调色和其他偏好恢复为默认值。';

  @override
  String get settingsResetCancel => '取消';

  @override
  String get settingsResetConfirm => '重置';

  @override
  String get settingsCheckUpdates => '检查更新';

  @override
  String get settingsOpenSourceLicenses => '开源许可';

  @override
  String get settingsSystem => '跟随系统';

  @override
  String get settingsLight => '浅色';

  @override
  String get settingsDark => '深色';

  @override
  String get langEnglish => 'English';

  @override
  String get langDutch => 'Nederlands';

  @override
  String get langChinese => '中文';

  @override
  String get langSpanish => 'Español';

  @override
  String get langFrench => 'Français';

  @override
  String get langSystemDefault => '跟随系统';

  @override
  String get homeGreetingMorning => '早上好';

  @override
  String get homeGreetingAfternoon => '下午好';

  @override
  String get homeGreetingEvening => '晚上好';

  @override
  String get homeNetWorth => '净资产';

  @override
  String get homeAtAGlance => '概览';

  @override
  String get homeJumpBackIn => '继续使用';

  @override
  String get homeRecentActivity => '近期活动';

  @override
  String get homeIncomeMonth => '本月收入';

  @override
  String get homeSpentMonth => '本月支出';

  @override
  String get homeInPots => '储蓄罐中';

  @override
  String get homeInvestments => '投资';

  @override
  String get homeAskAssistant => '询问助手';

  @override
  String get homeAskAssistantSub => '与 AI 助手对话';

  @override
  String get homeFinance => '财务';

  @override
  String get homeFinanceSub => '预算、储蓄罐与股票';

  @override
  String get homeFileConverter => '文件转换器';

  @override
  String get homeFileConverterSub => '转换图片和文件';

  @override
  String get homeSettings => '设置';

  @override
  String get homeSettingsSub => '主题、颜色等';

  @override
  String get homeNoTransactions => '暂无内容 — 在财务标签页添加一笔交易，它会显示在这里。';

  @override
  String get homeIncome => '收入';

  @override
  String get homeExpense => '支出';

  @override
  String get homeAllocation => '分配';

  @override
  String homeSaveFailed(String error) {
    return '无法保存你的主页：$error';
  }

  @override
  String get homeAddSheetTitle => '为重要的事腾出空间';

  @override
  String get homeEditLayout => '编辑布局';

  @override
  String get homeEditingTitle => '打造属于你的主页';

  @override
  String get homePhoneLayout => '手机布局';

  @override
  String get homeDesktopLayout => '电脑和笔记本布局';

  @override
  String get homeResetDashboard => '恢复原始仪表盘';

  @override
  String get homeAddTile => '添加卡片';

  @override
  String get homeSaveLayout => '保存布局';

  @override
  String get homeEdit => '编辑主页';

  @override
  String get homeDragHint => '拖动卡片标题可移动卡片，拖动其右下角可调整大小。所有卡片会自动对齐，重叠的卡片会向下移动。';

  @override
  String get homeUnavailable => '不可用';

  @override
  String get homeInspiration => '一点灵感';

  @override
  String get homeEditSummary => '编辑摘要';

  @override
  String get homeCashBalance => '现金余额';

  @override
  String get homeCustomText => '自定义文本';

  @override
  String get homeSummaryTitle => '问候摘要';

  @override
  String get homeSummaryDescription => '问候语始终显示在顶部。请选择其下方显示的内容。';

  @override
  String get homeShowInGreeting => '在问候语中显示';

  @override
  String get homeSummaryLabel => '标签';

  @override
  String get homeSummaryLabelHint => '今日重点';

  @override
  String get homeSummaryText => '文本';

  @override
  String get homeSummaryTextHint => '把时间留给重要的事。';

  @override
  String get homeApply => '应用';

  @override
  String get commonCancel => '取消';

  @override
  String get homeTileShortcut => '应用快捷方式';

  @override
  String get homeTileRecentActivity => '最近活动';

  @override
  String get homeTileFinanceOverview => '财务概览';

  @override
  String get homeTilePinnedNote => '置顶备注';

  @override
  String get homeTilePluginShortcut => '插件快捷方式';

  @override
  String get homeTileMinecraftInstance => 'Minecraft 实例';

  @override
  String get homeTileErrands => '琐事';

  @override
  String get homeTileStockChart => '股票图表';

  @override
  String get homeTileGithubActivity => 'GitHub 动态';

  @override
  String get homeTileGithubIssues => 'GitHub 议题';

  @override
  String get homeTileAiUsage => 'AI 用量';

  @override
  String get homeTileCalculator => '计算器';

  @override
  String get homeTileClockDate => '时钟和日期';

  @override
  String get homeTileFocusTimer => '专注计时器';

  @override
  String get homeTileQuickActions => '快捷操作';

  @override
  String get pinEnterNew => '输入新的 8 位 PIN 码';

  @override
  String get pinVerify => '确认新 PIN 码';

  @override
  String get pinEnterDisable => '输入 PIN 码以禁用';

  @override
  String get pinNotMatch => 'PIN 码不匹配。';

  @override
  String get pinIncorrect => 'PIN 码不正确。';

  @override
  String aboutVersionRelease(String version) {
    return '版本 $version · 简洁的本地工具';
  }

  @override
  String get aboutVersionDev => '开发版 · 简洁的本地工具';

  @override
  String get petSearchHint => '搜索插件和页面';

  @override
  String get petMoodIdle => '要打开什么呢？';

  @override
  String get petMoodCurious => '唔，我找找…';

  @override
  String get petMoodHappy => '好痒呀。';

  @override
  String get petMoodDelighted => '今天最开心！';

  @override
  String get petMoodSleepy => '还没睡？我也是。';

  @override
  String get petNoResults => '没有这个名字';

  @override
  String get petNoResultsHint => '试试更短的词，或者其中一部分。';

  @override
  String get petSectionJumpTo => '快速前往';

  @override
  String get petSectionResults => '搜索结果';

  @override
  String get petKindPlugin => '插件';

  @override
  String get petKindPage => '页面';

  @override
  String get petHintMove => '选择';

  @override
  String get petHintOpen => '打开';

  @override
  String get petHintClose => '关闭';

  @override
  String get petClose => '关闭';

  @override
  String get petPatsTooltip => '摸过的次数';

  @override
  String petPatLabel(String name) {
    return '摸摸 $name';
  }

  @override
  String get petSettingsTitle => 'luma 宠物';

  @override
  String get petSettingsSubtitle => '在任何地方按下快捷键唤出宠物，输入即可跳到任意页面或插件。';

  @override
  String get petSettingsHotkey => '随时唤出';

  @override
  String get petSettingsHotkeyTaken => '快捷键已被其他应用占用，只有 luma 在前台时才有效。请在下方换一个。';

  @override
  String get petSettingsRebind => '更改';

  @override
  String get petSettingsRebindTitle => '按下新的快捷键';

  @override
  String get petSettingsRebindSave => '使用';

  @override
  String get petSettingsName => '名字';

  @override
  String get petSettingsSummon => '立即打开宠物';

  @override
  String get petSettingsSummonHint => '不需要快捷键，立刻弹出面板。';

  @override
  String get monthJan => '1月';

  @override
  String get monthFeb => '2月';

  @override
  String get monthMar => '3月';

  @override
  String get monthApr => '4月';

  @override
  String get monthMay => '5月';

  @override
  String get monthJun => '6月';

  @override
  String get monthJul => '7月';

  @override
  String get monthAug => '8月';

  @override
  String get monthSep => '9月';

  @override
  String get monthOct => '10月';

  @override
  String get monthNov => '11月';

  @override
  String get monthDec => '12月';

  @override
  String get weekdayMon => '星期一';

  @override
  String get weekdayTue => '星期二';

  @override
  String get weekdayWed => '星期三';

  @override
  String get weekdayThu => '星期四';

  @override
  String get weekdayFri => '星期五';

  @override
  String get weekdaySat => '星期六';

  @override
  String get weekdaySun => '星期日';

  @override
  String planSuffix(String name) {
    return '$name 套餐';
  }

  @override
  String get assistantSwitchChat => '聊天';

  @override
  String get assistantSwitchAssistant => '助手';

  @override
  String get assistantWorkInProgressTitle => '开发中';

  @override
  String get assistantWorkInProgressBody => '助手仍在开发中。你的对话在“聊天”中。';

  @override
  String get assistantNewChat => '新对话';

  @override
  String get assistantSearchChats => '搜索对话';

  @override
  String get assistantStarred => '已加星标';

  @override
  String get assistantRecents => '最近';

  @override
  String get assistantNoChats => '还没有对话';

  @override
  String get assistantNoMatches => '没有匹配的对话';

  @override
  String get assistantGreetingMorning => '早上好';

  @override
  String get assistantGreetingAfternoon => '下午好';

  @override
  String get assistantGreetingEvening => '晚上好';

  @override
  String assistantGreetingMorningName(String name) {
    return '早上好，$name';
  }

  @override
  String assistantGreetingAfternoonName(String name) {
    return '下午好，$name';
  }

  @override
  String assistantGreetingEveningName(String name) {
    return '晚上好，$name';
  }

  @override
  String get assistantGreetingNight1 => '还在挑灯夜战？';

  @override
  String assistantGreetingNight1Name(String name) {
    return '还在挑灯夜战吗，$name？';
  }

  @override
  String get assistantGreetingNight2 => '你好呀，夜猫子';

  @override
  String assistantGreetingNight2Name(String name) {
    return '你好呀，夜猫子$name';
  }

  @override
  String get assistantGreetingNight3 => '还没睡？我也是';

  @override
  String assistantGreetingNight3Name(String name) {
    return '还没睡吗，$name？我也是';
  }

  @override
  String get assistantGreetingMorning1 => '起床啦，新的一天';

  @override
  String assistantGreetingMorning1Name(String name) {
    return '起床啦，$name';
  }

  @override
  String get assistantGreetingMorning2 => '早！先来杯咖啡？';

  @override
  String assistantGreetingMorning2Name(String name) {
    return '早，$name！先来杯咖啡？';
  }

  @override
  String get assistantGreetingMorning3 => '新的一天，新的灵感';

  @override
  String assistantGreetingMorning3Name(String name) {
    return '新的一天，新的灵感，$name';
  }

  @override
  String get assistantGreetingAfternoon1 => '下午好！在忙什么呢？';

  @override
  String assistantGreetingAfternoon1Name(String name) {
    return '下午好，$name！在忙什么呢？';
  }

  @override
  String get assistantGreetingAfternoon2 => '下午犯困了吗？';

  @override
  String assistantGreetingAfternoon2Name(String name) {
    return '下午犯困了吗，$name？';
  }

  @override
  String get assistantGreetingAfternoon3 => '嘿，随时为你效劳';

  @override
  String assistantGreetingAfternoon3Name(String name) {
    return '嘿，$name，随时为你效劳';
  }

  @override
  String get assistantGreetingEvening1 => '晚上好！放松一下？';

  @override
  String assistantGreetingEvening1Name(String name) {
    return '晚上好，$name！放松一下？';
  }

  @override
  String get assistantGreetingEvening2 => '月亮出来啦';

  @override
  String assistantGreetingEvening2Name(String name) {
    return '月亮出来啦，$name';
  }

  @override
  String get assistantGreetingEvening3 => '睡前再来一个点子？';

  @override
  String assistantGreetingEvening3Name(String name) {
    return '睡前再来一个点子吗，$name？';
  }

  @override
  String get assistantHowCanIHelp => '今天有什么可以帮你？';

  @override
  String get assistantReplyHint => '回复 luma…';

  @override
  String get assistantVoiceStart => '语音输入消息';

  @override
  String get assistantVoiceStop => '停止并输入我说的话';

  @override
  String get assistantVoiceCancel => '丢弃录音';

  @override
  String assistantVoiceListening(String elapsed) {
    return '正在聆听… $elapsed · 说完后点击停止';
  }

  @override
  String get assistantVoiceTranscribing => '正在记下你说的话…';

  @override
  String get assistantVoiceNoPermission => '语音输入需要麦克风权限。';

  @override
  String get assistantVoiceRecordFailed => '无法录音：未找到可用的麦克风。';

  @override
  String get assistantVoiceNothingHeard => '没有听到声音。请靠近麦克风再试一次。';

  @override
  String get assistantVoiceSignIn => '请登录已获批准的 luma 账户以使用语音输入。';

  @override
  String get assistantVoiceOffline => '无法连接 luma 服务器。请检查网络后重试。';

  @override
  String assistantVoiceFailed(int code) {
    return '无法转写这段录音（错误 $code）。';
  }

  @override
  String get assistantOutOfMessages => '你的消息次数暂时用完了';

  @override
  String get assistantCopy => '复制';

  @override
  String get assistantCopied => '已复制';

  @override
  String get assistantStar => '加星标';

  @override
  String get assistantUnstar => '取消星标';

  @override
  String get assistantRename => '重命名';

  @override
  String get assistantDelete => '删除';

  @override
  String get assistantSuggestPlugin => '查找插件';

  @override
  String get assistantIntroductionTitle => '认识一下';

  @override
  String get assistantIntroductionMemoryTitle => '初次了解';

  @override
  String get assistantIntroductionMemoryNotice =>
      'Luma 会将每个回答保存在助手记忆中，供日后的对话使用。';

  @override
  String get assistantIntroductionMemoryOff => '请在设置中开启助手记忆以继续。';

  @override
  String get assistantIntroductionLoading => '正在准备问题…';

  @override
  String get assistantIntroductionLoadFailed => '助手未能准备好问题，请重试。';

  @override
  String get assistantIntroductionAnswer => '你的回答';

  @override
  String get assistantIntroductionSave => '保存回答';

  @override
  String get assistantIntroductionSkip => '跳过';

  @override
  String get assistantIntroductionSaveFailed => 'Luma 未能保存你的回答，请重试。';

  @override
  String get assistantIntroductionComplete => '已完成。';

  @override
  String get assistantSuggestQr => '生成二维码';

  @override
  String get assistantSuggestWeek => '规划我的一周';

  @override
  String get assistantSuggestNote => '写一条笔记';

  @override
  String get assistantSuggestPluginPrompt => '哪个 luma 插件能帮我';

  @override
  String get assistantSuggestQrPrompt => '为以下内容生成二维码：';

  @override
  String get assistantSuggestWeekPrompt => '我这周的日程有哪些？';

  @override
  String get assistantSuggestNotePrompt => '保存一条笔记，内容是：';

  @override
  String get assistantHomeProject => '项目';

  @override
  String get assistantHomeNoProject => '不使用项目';

  @override
  String get assistantToggleSidebar => '切换侧边栏';

  @override
  String get assistantDetailsTitle => '对话详情';

  @override
  String get assistantDetailsShow => '显示对话详情';

  @override
  String get assistantDetailsHide => '隐藏对话详情';

  @override
  String get assistantDetailsEnvironment => '环境';

  @override
  String get assistantDetailsChatMode => '对话';

  @override
  String get assistantDetailsContext => '上下文';

  @override
  String assistantDetailsContextUsed(int percent) {
    return '已用 $percent%';
  }

  @override
  String get assistantDetailsContextPending => '第一次回复后显示。';

  @override
  String get assistantDetailsInputTokens => '上次输入';

  @override
  String get assistantDetailsOutputTokens => '上次输出';

  @override
  String get assistantDetailsYourMessages => '你的消息';

  @override
  String get assistantDetailsReplies => '回复';

  @override
  String get assistantDetailsFiles => '文件';

  @override
  String get assistantDetailsNoFiles => '助手在此对话中创建的文件会显示在这里。';

  @override
  String get assistantDetailsFileMissing => '已丢失';

  @override
  String get assistantChats => '对话';

  @override
  String get assistantUsage => '用量';

  @override
  String get assistantContextWindow => '上下文窗口';

  @override
  String get assistantUsageLimits => '用量限制';

  @override
  String get assistantFiveHourLimit => '5 小时限额';

  @override
  String get assistantWeeklyLimit => '每周';

  @override
  String get assistantDailyMessages => '今天';

  @override
  String assistantMessagesOf(int used, int limit) {
    return '已用 $used / $limit 条消息';
  }

  @override
  String get assistantLastReply => '上一条回复';

  @override
  String assistantTokensInOut(String input, String output) {
    return '输入 $input · 输出 $output';
  }

  @override
  String get assistantNoLimits => '在本设备上运行 — 无用量限制';

  @override
  String get assistantUsageUnavailable => '无法获取用量 — 请检查网络连接';

  @override
  String get assistantDetailedBreakdown => '查看详细明细';

  @override
  String get assistantNoRepliesYet => '此对话还没有回复';

  @override
  String get assistantMenuUsage => '用量';

  @override
  String get assistantMenuSettings => '设置';

  @override
  String get assistantRoutinesTitle => '例行任务';

  @override
  String get assistantRoutinesSubtitle => '为助手安排定时任务，并在此查看结果。即使应用已关闭，例行任务也会运行。';

  @override
  String get assistantRoutinesNew => '新建例行任务';

  @override
  String get assistantRoutinesEdit => '编辑例行任务';

  @override
  String get assistantRoutinesEmpty => '暂无例行任务';

  @override
  String get assistantRoutinesNews => '本地早间新闻';

  @override
  String get assistantRoutinesNewsHint => '每天早晨查看过去 24 小时的本地要闻。';

  @override
  String get assistantRoutinesLocation => '城市或地区';

  @override
  String assistantRoutinesNewsPrompt(String location) {
    return '总结过去 24 小时内在$location发布的重要新闻。请附上来源链接和发布时间。如果没有可核实的近期新闻，请说明。';
  }

  @override
  String assistantRoutinesNewsQuery(String location) {
    return '$location 过去 24 小时本地新闻';
  }

  @override
  String get assistantRoutinesPrompt => '提示词';

  @override
  String get assistantRoutinesWebSearch => '网页搜索词（可选）';

  @override
  String get assistantRoutinesTimeZone => '时区';

  @override
  String get assistantRoutinesRepeat => '重复';

  @override
  String get assistantRoutinesDaily => '每天';

  @override
  String get assistantRoutinesWeekly => '每周';

  @override
  String get assistantRoutinesDay => '星期几';

  @override
  String get assistantRoutinesSignIn => '请登录已获批准的 luma 账号以使用例行任务。';

  @override
  String get assistantRoutinesPaused => '已暂停';

  @override
  String assistantRoutinesNextRun(String date) {
    return '下次运行 $date';
  }

  @override
  String assistantRoutinesLastRun(String date) {
    return '上次运行 $date';
  }

  @override
  String get assistantRoutinesResult => '最新结果';

  @override
  String get assistantRoutinesRunFailed => '最近一次运行失败。';

  @override
  String get assistantRoutinesLoadFailed => '无法加载例行任务。';

  @override
  String get assistantRoutinesSaveFailed => '无法保存例行任务。';

  @override
  String get assistantRoutinesDeleteFailed => '无法删除例行任务。';

  @override
  String get assistantRoutinesDeleteTitle => '删除例行任务？';

  @override
  String assistantRoutinesDeleteConfirm(String name) {
    return '“$name”及其运行记录将被删除。';
  }

  @override
  String get assistantRoutinesHistory => '运行记录';

  @override
  String get assistantRoutinesNoRuns => '此例行任务尚未运行。';

  @override
  String get assistantRoutinesSearchUnavailable => '此服务器不支持网页搜索。';

  @override
  String get assistantRoutinesSearchAllowance => '例行任务发起的搜索会计入你的套餐网页搜索额度。';

  @override
  String get assistantRoutinesSearchPastDay => '仅搜索过去 24 小时的网页结果';

  @override
  String get assistantRoutinesFindZone => '搜索时区';

  @override
  String assistantRoutinesScheduledFor(String date) {
    return '计划运行时间 $date';
  }

  @override
  String get assistantRoutinesLimit => '最多可保存 10 个例行任务。';

  @override
  String get assistantRoutinesUsageLimit => '此次运行已达到你的助手使用限额。';

  @override
  String get assistantRoutinesAssistantUnavailable => '此次运行时，服务器上的助手不可用。';

  @override
  String get assistantRoutinesInterrupted => '此次运行在完成前中断。';

  @override
  String get assistantRoutinesEmptyResponse => '助手返回了空白回复。';

  @override
  String get assistantMenuAgents => '智能体';

  @override
  String get assistantYourUsage => '你的用量';

  @override
  String get assistantUsageHeadlinePlenty => '还有充足额度，尽情聊吧。';

  @override
  String get assistantUsageHeadlineOnTrack => '进度正常，还有余量。';

  @override
  String get assistantUsageHeadlineClose => '注意：你快要达到上限了。';

  @override
  String get assistantUsageHeadlineOut => '你已达到上限，时间窗口滚动后会重新释放。';

  @override
  String get assistantUsageBreakdown => '用量明细';

  @override
  String assistantUsagePercentRemaining(int percent) {
    return '剩余 $percent%';
  }

  @override
  String assistantUsageAmountRemaining(String amount) {
    return '剩余 $amount';
  }

  @override
  String assistantUsageUnitsOf(String used, String limit) {
    return '已使用 $used / $limit 个用量单位';
  }

  @override
  String assistantUsageClearsAt(String time) {
    return '$time 完全恢复';
  }

  @override
  String get assistantUsageSharedAllowance =>
      'Luma AI 各模式共用此额度。每次请求超出滚动时间窗口后，其占用的额度就会恢复。';

  @override
  String get assistantUsageModeRates => '各模式的用量倍率';

  @override
  String assistantUsageModeRate(String multiplier) {
    return '用量 ×$multiplier';
  }

  @override
  String assistantUsageReviewExchange(int percent) {
    return '用完包含的检测次数后，每次额外检测会消耗每周 Luma AI 额度的 $percent%。';
  }

  @override
  String get assistantUsageLumaAi => 'Luma AI';

  @override
  String get assistantUsageLumaAiSubtitle =>
      '通过你的 luma 账户使用 Aurora、Nebula 和 Pulsar';

  @override
  String get assistantUsageCurrentSession => '当前会话';

  @override
  String get assistantUsageRollingFiveHours => '滚动 5 小时窗口';

  @override
  String get assistantUsageThisWeek => '本周';

  @override
  String get assistantUsageRollingWeek => '滚动 7 天窗口';

  @override
  String get assistantUsageLumaAssistant => 'Luma Assistant';

  @override
  String get assistantUsageLumaAssistantSubtitle => '设备端 Qwen 模型';

  @override
  String get assistantUsageWebSearch => '网页搜索';

  @override
  String assistantUsageCountOf(int used, int limit) {
    return '已用 $used / $limit';
  }

  @override
  String assistantUsagePercentUsed(int percent) {
    return '已用 $percent%';
  }

  @override
  String get assistantUsageLumaSupport => 'Luma Support';

  @override
  String get assistantUsageResetsDaily => '午夜重置';

  @override
  String get assistantUsageApiKeys => '你的 API 密钥';

  @override
  String get assistantUsageApiKeysSubtitle => '使用自己的 API 密钥；服务商的额度和限制仍然适用';

  @override
  String get assistantUsageUnlimited => 'Luma 内不限量';

  @override
  String get assistantUsageByModel => '按模型统计的消息';

  @override
  String get assistantUsageByModelSubtitle => '此设备上各模型成功发送的消息数。';

  @override
  String assistantUsageMessageCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 条消息',
    );
    return '$_temp0';
  }

  @override
  String get assistantUsageNoMessages => '还没有消息';

  @override
  String get assistantUsageStorage => '存储';

  @override
  String get assistantUsageMemoryStorage => '助手记忆';

  @override
  String get assistantUsageMemoryStorageCaption => '在所有套餐中随账户同步，并计入服务器存储';

  @override
  String get assistantUsageServerStorage => '服务器存储';

  @override
  String assistantUsageStorageOf(String used, String quota) {
    return '$used / $quota';
  }

  @override
  String get assistantSettingsChat => '聊天';

  @override
  String get assistantSettingsMemory => '记忆';

  @override
  String get assistantSettingsUser => '用户';

  @override
  String get assistantSettingsSearch => '搜索设置';

  @override
  String get assistantSettingsNoResults => '未找到匹配的设置';

  @override
  String get assistantSettingsDataControls => '数据管理';

  @override
  String get assistantArchiveChat => '归档聊天';

  @override
  String get assistantRestoreChat => '恢复聊天';

  @override
  String get assistantArchivedChats => '已归档的聊天';

  @override
  String get assistantArchivedChatsEmpty => '没有已归档的聊天';

  @override
  String get assistantArchiveAllChats => '归档所有聊天';

  @override
  String get assistantArchiveAllChatsDescription =>
      '将所有进行中的聊天移至归档。你可以随时恢复这些聊天。';

  @override
  String get assistantArchiveAllChatsConfirm => '归档所有进行中的聊天？';

  @override
  String get assistantChatArchived => '聊天已归档';

  @override
  String get assistantChatRestored => '聊天已恢复';

  @override
  String get assistantChatsArchived => '进行中的聊天已归档';

  @override
  String get assistantHistoryImport => '导入聊天';

  @override
  String get assistantHistoryImportDescription =>
      '从 Luma、ChatGPT 或 Claude 的 JSON 导出文件添加文本对话。导入的聊天遵循你的聊天同步设置。';

  @override
  String get assistantHistoryExport => '导出聊天';

  @override
  String get assistantHistoryExportDescription =>
      '将进行中和已归档的聊天文本保存为 JSON 文件。导出文件不包含附件和项目数据。';

  @override
  String assistantHistoryImported(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已导入 $count 个聊天',
      zero: '没有可导入的新聊天',
    );
    return '$_temp0';
  }

  @override
  String get assistantHistoryExported => '聊天记录已导出';

  @override
  String get assistantBranchChat => '在新聊天中创建分支';

  @override
  String get assistantEditInNewChat => '在新聊天中编辑';

  @override
  String assistantBranchTitle(String title) {
    return '$title的分支';
  }

  @override
  String get assistantBranchFailed => '无法从此消息打开新聊天。';

  @override
  String get assistantCopyChatMarkdown => '将聊天复制为 Markdown';

  @override
  String get assistantSaveChatMarkdown => '将聊天保存为 Markdown';

  @override
  String get assistantChatMarkdownCopied => '已将聊天复制为 Markdown';

  @override
  String get assistantChatMarkdownSaved => '已将聊天保存为 Markdown';

  @override
  String get assistantChatMarkdownEmpty => '此聊天没有可导出的文本。';

  @override
  String get assistantChatMarkdownFailed => '无法导出聊天。请重试。';

  @override
  String get assistantHistoryInvalidFile =>
      '请从 Luma、ChatGPT 或 Claude 导出文件中选择聊天记录 JSON 文件。';

  @override
  String get assistantHistoryActionFailed => '无法更新聊天记录。请重试。';

  @override
  String get assistantSettingsApi => 'API';

  @override
  String get assistantApiIntro =>
      '使用你自己的 Claude、OpenAI、OpenRouter 或 Google 密钥聊天。密钥在此设备上加密保存，只会发送给对应的提供商。';

  @override
  String get assistantApiModel => '模型';

  @override
  String assistantApiModelHint(String model) {
    return '默认：$model';
  }

  @override
  String get assistantApiNoKey => '未保存密钥';

  @override
  String get assistantApiUseInChat => '在聊天中使用';

  @override
  String get assistantApiInUse => '使用中';

  @override
  String get assistantApiGetKey => '获取密钥';

  @override
  String get assistantApiManage => '管理 API 密钥';

  @override
  String get assistantApiAddKey => '添加 API 密钥';

  @override
  String get assistantApiAddModel => '添加模型';

  @override
  String get assistantApiProvider => '提供商';

  @override
  String get assistantApiModelId => '模型 ID';

  @override
  String get assistantApiSaveKeyFailed => '无法保存 API 密钥。';

  @override
  String get aiSettingsApiKeysMoved =>
      'Claude、OpenAI、OpenRouter 和 Google 的 API 密钥在助手的“设置 → API”中管理。';

  @override
  String get assistantSettingsLanguage => '回复语言';

  @override
  String get assistantSettingsLanguageHint => '助手回复你时使用的语言。';

  @override
  String get assistantSettingsLanguageAuto => '跟随我的语言';

  @override
  String get assistantSettingsFont => '字体';

  @override
  String get assistantSettingsFontHint => '助手回复所用的字体。';

  @override
  String get assistantFontSerif => '衬线';

  @override
  String get assistantFontSans => '无衬线';

  @override
  String get assistantFontMono => '等宽';

  @override
  String get assistantSettingsTextSize => '文字大小';

  @override
  String get assistantSettingsTextSizeHint => '对话文字的大小。';

  @override
  String get assistantTextSmall => '小';

  @override
  String get assistantTextMedium => '中';

  @override
  String get assistantTextLarge => '大';

  @override
  String get assistantSettingsPreview => '预览';

  @override
  String get assistantSettingsPreviewText =>
      '回复会像这样显示。**粗体**、*斜体* 和 `代码` 都会跟随你的选择。';

  @override
  String get assistantMemoryUse => '使用记忆';

  @override
  String get assistantMemorySaveUnconfirmed => '我无法确认这条信息是否已存入记忆。';

  @override
  String get assistantMemoryUseHint => '让助手在不同对话之间记住关于你的信息，并在有帮助时使用。';

  @override
  String assistantMemorySyncNote(String size) {
    return '在所有套餐中同步到你的账户 · 占用 $size 服务器存储';
  }

  @override
  String get assistantMemoryAdd => '添加记忆';

  @override
  String get assistantMemoryEdit => '编辑记忆';

  @override
  String get assistantMemoryEmpty => '还没有任何记忆';

  @override
  String get assistantMemoryEmptyHint => '在对话中向助手介绍你自己，或在这里添加记忆。';

  @override
  String get assistantMemoryYou => '你';

  @override
  String get assistantMemoryTopics => '主题';

  @override
  String get assistantMemoryAreas => '领域';

  @override
  String assistantMemoryUpdated(String date) {
    return '更新于 $date';
  }

  @override
  String get assistantMemoryAdvanced => '高级视图';

  @override
  String get assistantMemoryMapTitle => '记忆导图';

  @override
  String get assistantMemoryMapRoot => '记忆';

  @override
  String assistantMemoryMapMemories(int count) {
    return '$count 条记忆';
  }

  @override
  String assistantMemoryMapFacts(int count) {
    return '$count 个事实';
  }

  @override
  String get assistantMemoryMapLabels => '显示所有标签';

  @override
  String get assistantMemoryMapZoomIn => '放大';

  @override
  String get assistantMemoryMapZoomOut => '缩小';

  @override
  String get assistantMemoryMapFit => '适应屏幕';

  @override
  String get assistantMemoryClear => '删除所有记忆';

  @override
  String get assistantMemoryClearTitle => '删除所有记忆？';

  @override
  String get assistantMemoryClearBody => '助手会在所有设备上忘记它记住的一切。“用户”标签中的个人资料会保留。';

  @override
  String get assistantMemoryTitle => '标题';

  @override
  String get assistantMemoryTitleHint => '例如：硬件';

  @override
  String get assistantMemoryDescription => '摘要';

  @override
  String get assistantMemoryDescriptionHint => '一行，显示在列表中';

  @override
  String get assistantMemoryBody => '要记住的内容';

  @override
  String get assistantMemoryBodyHint => '每行一条';

  @override
  String get assistantProfileCallMe => '助手应该怎么称呼你？';

  @override
  String get assistantProfileCallMeHint => '你的名字或昵称';

  @override
  String get assistantProfileOccupation => '你是做什么的？';

  @override
  String get assistantProfileOccupationHint => '例如：学生、独立游戏开发者';

  @override
  String get assistantProfileSummary => '关于你';

  @override
  String get assistantProfileSummaryHint => '助手应始终了解的几句话';

  @override
  String get assistantProfileInstructions => '助手应该如何回复？';

  @override
  String get assistantProfileInstructionsHint => '例如：简短一些，逐步解释代码';

  @override
  String get assistantProfileSave => '保存';

  @override
  String get assistantProfileSaved => '已保存';

  @override
  String get assistantAgentsComingSoon => '即将推出';

  @override
  String get assistantAgentsSubtitle =>
      '你在 AI Tools and Data 插件中创建的智能体。即将支持从助手中运行它们。';

  @override
  String get assistantAgentsEmpty => '还没有智能体';

  @override
  String get assistantAgentsEmptyHint =>
      '在 AI Tools and Data 插件的“智能体”标签中创建一个，它就会显示在这里。';

  @override
  String get assistantAgentsOpenBuilder => '打开 AI Tools and Data';

  @override
  String get assistantAgentsNoDescription => '无描述';

  @override
  String get textLibraryBack => '返回';

  @override
  String get textLibraryBodyHint => '写下你的文字…';

  @override
  String get textLibraryBold => '粗体';

  @override
  String get textLibraryCancel => '取消';

  @override
  String get textLibraryClearFormatting => '清除格式';

  @override
  String get textLibraryColor => '颜色';

  @override
  String get textLibraryCover => '封面';

  @override
  String get textLibraryCreate => '创建';

  @override
  String get textLibraryDefaultInk => '默认墨色';

  @override
  String get textLibraryDelete => '删除';

  @override
  String textLibraryDeleteSubjectTitle(String name) {
    return '删除主题“$name”？';
  }

  @override
  String textLibraryDeleteSubjectBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '的 $count 篇文本',
      one: '的 1 篇文本',
      zero: '下的文本（无）',
    );
    return '删除此主题及其$_temp0？';
  }

  @override
  String get textLibraryDeleteTextBody => '此文本将被永久删除。';

  @override
  String textLibraryDeleteTextTitle(String title) {
    return '删除“$title”？';
  }

  @override
  String textLibraryEdited(String date) {
    return '编辑于 $date';
  }

  @override
  String get textLibraryInk => '墨水';

  @override
  String get textLibraryItalic => '斜体';

  @override
  String textLibraryMcBooks(String count) {
    return '$count 本书';
  }

  @override
  String get textLibraryMcBuild => '建造';

  @override
  String get textLibraryMcBuiltIn => '内置';

  @override
  String get textLibraryMcBurn => '焚毁';

  @override
  String get textLibraryMcBurnConfirm => '焚毁这本书？此操作无法撤销。';

  @override
  String get textLibraryMcChooseSlot => '选择一个书架位置';

  @override
  String get textLibraryMcDone => '完成';

  @override
  String get textLibraryMcDownload => '下载 Minecraft 资源';

  @override
  String get textLibraryMcDownloadFailed => '无法下载 Minecraft 资源。';

  @override
  String get textLibraryMcDownloadNote => 'Minecraft 资源从 Mojang 下载，并缓存在此设备上。';

  @override
  String get textLibraryMcEmptyHall => '你的大厅是空的。创建一个主题即可开始。';

  @override
  String get textLibraryMcEmptySlot => '空位';

  @override
  String get textLibraryMcFailedAndroid => '无法在 Android 上打开 Minecraft 图书馆。';

  @override
  String get textLibraryMcFailedWindows => '无法在 Windows 上打开 Minecraft 图书馆。';

  @override
  String get textLibraryMcLoading => '正在加载 Minecraft 图书馆…';

  @override
  String get textLibraryMcLost => '与 Minecraft 图书馆的连接已断开。';

  @override
  String get textLibraryMcMoveHint => '将这本书移到另一个书架。';

  @override
  String get textLibraryMcNewCase => '新建书柜';

  @override
  String get textLibraryMcNewCaseTitle => '创建书柜';

  @override
  String textLibraryMcPage(String page, String total) {
    return '第 $page 页，共 $total 页';
  }

  @override
  String get textLibraryMcQuality => '渲染质量';

  @override
  String get textLibraryMcQualityHigh => '高';

  @override
  String get textLibraryMcQualityLow => '低';

  @override
  String get textLibraryMcRedo => '重做';

  @override
  String get textLibraryMcRetry => '重试';

  @override
  String get textLibraryMcSaveFailed => '无法保存这本书。';

  @override
  String get textLibraryMcSettings => '大厅设置';

  @override
  String textLibraryMcShelfPage(String page, String total) {
    return '书架第 $page 页，共 $total 页';
  }

  @override
  String get textLibraryMcSign => '签名书籍';

  @override
  String get textLibraryMcSignAndShelve => '签名并上架';

  @override
  String get textLibraryMcSignTitle => '为这本书签名？';

  @override
  String get textLibraryMcTime => '时间';

  @override
  String get textLibraryMcTimeClock => '我的时钟';

  @override
  String get textLibraryMcTimeCycle => '昼夜交替';

  @override
  String get textLibraryMcTimeDay => '始终白天';

  @override
  String get textLibraryMcTimeNight => '始终黑夜';

  @override
  String get textLibraryMcUndo => '撤销';

  @override
  String get textLibraryMcUntitled => '未命名';

  @override
  String textLibraryMcVanilla(String version) {
    return 'Minecraft $version';
  }

  @override
  String get textLibraryMcWalkHint =>
      'WASD 行走 · 点击环顾四周 · 点击书柜、椅子或门即可使用 · Esc 释放鼠标';

  @override
  String get textLibraryMcLookHint => '点击环顾四周';

  @override
  String get textLibraryMcStandHint => '按 Shift 或空格键起身';

  @override
  String get textLibraryMcStandUp => '起身';

  @override
  String get textLibraryMcSit => '坐下';

  @override
  String get textLibraryMcOpenDoor => '开门';

  @override
  String get textLibraryMcCloseDoor => '关门';

  @override
  String get textLibraryMcOpenDrawer => '打开抽屉';

  @override
  String get textLibraryMcCloseDrawer => '关闭抽屉';

  @override
  String get textLibraryMcShapes => '形状';

  @override
  String get textLibraryMcShapeCircle => '圆形';

  @override
  String get textLibraryMcShapeSquare => '方形';

  @override
  String get textLibraryMcShapeTriangle => '三角形';

  @override
  String get textLibraryMcShapeStar => '星形';

  @override
  String get textLibraryMcShapeHeart => '心形';

  @override
  String get textLibraryMcShapeLine => '直线';

  @override
  String get textLibraryMcShapeFill => '填充或描边';

  @override
  String get textLibraryMcDrawHint => '在页面上拖动即可绘制 · 右键点击图形可将其删除';

  @override
  String textLibraryMcSkinCurrent(String name) {
    return '皮肤：$name';
  }

  @override
  String get textLibraryMcSkinDefault => '默认皮肤';

  @override
  String get textLibraryMcSkinYours => '自定义';

  @override
  String get textLibraryMcSkinImport => '导入皮肤…';

  @override
  String get textLibraryMcSkinName => 'Minecraft 名称…';

  @override
  String get textLibraryMcSkinNameTitle => '你的 Minecraft 用户名';

  @override
  String get textLibraryMcSkinNameHint => '用户名';

  @override
  String get textLibraryMcSkinUse => '使用皮肤';

  @override
  String get textLibraryMcSkinFailed => '无法加载该皮肤。';

  @override
  String get textLibraryMcWriteHint => '在这里写下你的书…';

  @override
  String get textLibraryModeClassic => '经典';

  @override
  String get textLibraryModeMinecraft => 'Minecraft 大厅';

  @override
  String get textLibraryMoveTo => '移动到';

  @override
  String get textLibraryMoveToTitle => '将文本移到某个主题';

  @override
  String get textLibraryNewSubject => '新建主题';

  @override
  String get textLibraryNewText => '新建文本';

  @override
  String textLibraryNoMatches(String query) {
    return '没有与“$query”匹配的文本';
  }

  @override
  String get textLibraryNoSubjects => '还没有主题';

  @override
  String get textLibraryNoSubjectsSub => '创建一个主题来整理你的文本。';

  @override
  String get textLibraryNoTexts => '还没有文本';

  @override
  String get textLibraryNoTextsSub => '为此主题添加一段文本即可开始。';

  @override
  String get textLibraryRename => '重命名';

  @override
  String get textLibraryRenameSubject => '重命名主题';

  @override
  String get textLibrarySave => '保存';

  @override
  String get textLibrarySaved => '已保存';

  @override
  String get textLibrarySaving => '正在保存…';

  @override
  String get textLibrarySearchHint => '搜索文本';

  @override
  String get textLibrarySpineHint => '显示在书脊上的简短标签';

  @override
  String get textLibrarySpineLabel => '书脊标签';

  @override
  String get textLibraryStrike => '删除线';

  @override
  String get textLibrarySubjectNameHint => '主题名称';

  @override
  String get textLibrarySubjectNameRequired => '请输入主题名称。';

  @override
  String get textLibrarySubjects => '主题';

  @override
  String textLibraryTextCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 段文本',
    );
    return '$_temp0';
  }

  @override
  String get textLibraryTitleHint => '标题';

  @override
  String get textLibraryUnderline => '下划线';

  @override
  String get audioToolsTitle => '音频工具';

  @override
  String get audioToolsSubtitle => '用均衡器调整你的声音，并将其发送到 Discord、OBS 或任何使用麦克风的应用。';

  @override
  String get audioToolsWindowsOnly => '仅限 Windows';

  @override
  String get audioToolsWindowsOnlyBody =>
      '音频工具会实时转发你的麦克风声音，这只能在 luma 的 Windows 桌面版中实现。';

  @override
  String get audioToolsStart => '开始';

  @override
  String get audioToolsStop => '停止';

  @override
  String get audioToolsLive => '运行中';

  @override
  String get audioToolsOff => '关闭';

  @override
  String get audioToolsRouting => '路由';

  @override
  String get audioToolsMicrophone => '麦克风';

  @override
  String get audioToolsSendTo => '发送到';

  @override
  String audioToolsWindowsDefault(String name) {
    return 'Windows 默认（$name）';
  }

  @override
  String get audioToolsWindowsDefaultPlain => 'Windows 默认';

  @override
  String get audioToolsRefreshDevices => '刷新设备';

  @override
  String get audioToolsVirtualCableTag => '虚拟线缆';

  @override
  String get audioToolsNotACable => '此输出是扬声器，而不是虚拟线缆，因此其他应用不会将它识别为麦克风。';

  @override
  String get audioToolsHearMyself => '监听自己';

  @override
  String get audioToolsHearMyselfBody => '同时通过默认的扬声器或耳机播放处理后的声音。';

  @override
  String get audioToolsBypass => '绕过均衡器';

  @override
  String get audioToolsBypassBody => '不做处理直接发送你的声音，用于对比。';

  @override
  String get audioToolsAutoStart => '随 luma 启动';

  @override
  String get audioToolsAutoStartBody => '打开 luma 时自动开启变声器。';

  @override
  String get audioToolsDiscordTitle => '在 Discord 中使用';

  @override
  String get audioToolsCableFound => '已检测到虚拟线缆';

  @override
  String get audioToolsCableMissingTitle => '一次性设置：虚拟线缆';

  @override
  String get audioToolsCableMissingBody =>
      'Windows 没有驱动就无法添加新麦克风，因此 luma 会通过一条免费的虚拟线缆发送处理后的声音。请安装一次 VB-CABLE，然后回到这里。Discord、OBS 和游戏都会将它识别为麦克风。';

  @override
  String get audioToolsGetCable => '获取 VB-CABLE';

  @override
  String get audioToolsInstalledCheck => '我已安装';

  @override
  String audioToolsStepSendTo(String device) {
    return '将“发送到”设置为 $device。';
  }

  @override
  String get audioToolsUseCable => '使用';

  @override
  String audioToolsStepDiscord(String device) {
    return '在 Discord 中打开“设置 → 语音和视频”，并将输入设备设为 $device。';
  }

  @override
  String get audioToolsStepStart => '点击“开始”。如果效果听起来发闷，请关闭 Discord 的噪声抑制。';

  @override
  String get audioToolsErrDeviceMissing => '该音频设备已断开连接，请选择其他设备。';

  @override
  String get audioToolsErrDeviceInUse => '其他应用正以独占模式使用该设备。';

  @override
  String get audioToolsErrDeviceLost => '音频设备已断开，变声器已停止。';

  @override
  String get audioToolsErrMicBlocked =>
      'Windows 正在阻止麦克风。请在隐私设置中开启“允许桌面应用访问你的麦克风”。';

  @override
  String get audioToolsErrFailed => '无法启动音频，请尝试其他设备。';

  @override
  String get audioToolsOpenSettings => '打开设置';

  @override
  String get audioToolsDismiss => '关闭';

  @override
  String get audioToolsEqualizer => '均衡器';

  @override
  String get audioToolsReset => '重置';

  @override
  String get audioToolsEqHint => '拖动节点来调整你的声音。在图表上滚动可使所选频段变宽或变窄。';

  @override
  String get audioToolsPreamp => '前置增益';

  @override
  String get audioToolsFrequency => '频率';

  @override
  String get audioToolsGain => '增益';

  @override
  String get audioToolsWidth => '宽度 (Q)';

  @override
  String get audioToolsBandOn => '开';

  @override
  String get audioToolsTypeHighPass => '低切';

  @override
  String get audioToolsTypeLowShelf => '低架';

  @override
  String get audioToolsTypePeak => '钟形';

  @override
  String get audioToolsTypeHighShelf => '高架';

  @override
  String get audioToolsTypeLowPass => '高切';

  @override
  String get audioToolsPresetFlat => '平直';

  @override
  String get audioToolsPresetClear => '清晰';

  @override
  String get audioToolsPresetDeep => '低沉';

  @override
  String get audioToolsPresetRadio => '电台';

  @override
  String get audioToolsPresetTelephone => '电话';

  @override
  String get audioToolsPresetMegaphone => '扩音器';

  @override
  String get audioToolsPresetMuffled => '隔墙';

  @override
  String get audioToolsPresetTiny => '微小';

  @override
  String get audioToolsPresetCustom => '自定义';

  @override
  String get audioToolsSystemTitle => '在 Discord 中使用';

  @override
  String audioToolsSystemBody(String mic) {
    return 'luma 可以直接在 $mic 上应用均衡器，因此 Discord、OBS 和游戏无需额外软件即可听到效果。Windows 只会请求一次管理员权限。luma 切换并检测麦克风是否正常工作时，声音会中断几秒；如果不正常，luma 会立即恢复原状。';
  }

  @override
  String get audioToolsSystemEnable => '为此麦克风开启';

  @override
  String audioToolsSystemActive(String mic) {
    return '已为 $mic 开启';
  }

  @override
  String get audioToolsSystemPaused => '已暂停';

  @override
  String get audioToolsSystemEveryApp => '所有应用中生效';

  @override
  String get audioToolsSystemEveryAppBody => '暂停不需要管理员权限，并会保留所有设置。';

  @override
  String audioToolsSystemDiscordHint(String mic) {
    return '在 Discord 中，请保持 $mic 为输入设备。如果均衡器效果发闷，请关闭 Discord 的噪声抑制和自动增益控制。';
  }

  @override
  String get audioToolsSystemOutdated => 'luma 已更新其均衡器引擎。请应用更新，以保持此麦克风同步。';

  @override
  String get audioToolsSystemUpdate => '更新';

  @override
  String get audioToolsSystemRemove => '关闭并恢复';

  @override
  String get audioToolsSystemCancelled => 'Windows 未授予权限，因此没有任何更改。';

  @override
  String get audioToolsSystemFailed => '操作失败，麦克风保持原样。';

  @override
  String get audioToolsSystemRestart => '即将完成：请重启电脑，让 Windows 应用此更改。';

  @override
  String get audioToolsSystemNoDevice => '该麦克风当前未连接。';

  @override
  String get audioToolsSystemIncompatible =>
      'Windows 无法在此麦克风上运行 luma 的均衡器，因此 luma 已将其恢复原状，仍可正常使用。你仍可以在 luma 内使用均衡器。';

  @override
  String get audioToolsSystemMicSilent =>
      'luma 无法通过此麦克风录音进行测试，因此没有任何更改。请关闭可能占用它的应用，并检查 Windows 是否允许应用使用麦克风。';

  @override
  String get audioToolsSystemMissing => 'luma 缺少部分组件。请重新安装 luma 后再试。';

  @override
  String get audioToolsSystemNoMic => '未检测到麦克风。请连接一个麦克风并刷新设备列表。';

  @override
  String get assistantAddMenu => '添加';

  @override
  String get assistantModePlan => '计划模式';

  @override
  String get assistantModePlanHint => '先出计划，再动手';

  @override
  String get assistantModeResearch => '深度研究';

  @override
  String get assistantModeResearchHint => '多个智能体深入调查后汇报';

  @override
  String get assistantModeResearchUnavailable =>
      '请切换到 Nebula、Pulsar 或 Luma Assistant';

  @override
  String get assistantModePicture => '图片';

  @override
  String assistantModePictureHint(int percent) {
    return '生成图片 · 占用每周额度的 $percent%';
  }

  @override
  String get assistantModePictureUnavailable => '需要登录 luma 账户';

  @override
  String get assistantModeOff => '关闭';

  @override
  String get assistantPlanComposerHint => '要我计划什么？';

  @override
  String get assistantResearchComposerHint => '要让智能体研究什么？';

  @override
  String get assistantPictureComposerHint => '描述这张图片';

  @override
  String get assistantResearchPlanning => '正在规划研究…';

  @override
  String assistantResearchProgress(int done, int total) {
    return '已完成 $done/$total 个智能体';
  }

  @override
  String get assistantResearchParallel => '智能体并行工作';

  @override
  String get assistantResearchSequential => '智能体在本设备上轮流工作';

  @override
  String get assistantResearchWriting => '正在撰写答案…';

  @override
  String get assistantActivityThinking => '正在思考…';

  @override
  String get assistantActivitySearchWeb => '搜索网页';

  @override
  String get assistantActivitySearchNotes => '搜索笔记';

  @override
  String get assistantActivityWriteNote => '写笔记';

  @override
  String get assistantActivityCreateFile => '创建文件';

  @override
  String get assistantActivityConvertFile => '转换文件';

  @override
  String get assistantActivityEditFile => '编辑文件';

  @override
  String get assistantActivityReadFile => '读取文件';

  @override
  String get assistantActivityInstallPlugin => '安装插件';

  @override
  String get assistantActivityNeedsInfo => '需要更多信息';

  @override
  String get assistantActivityUnavailable => '不可用';

  @override
  String get assistantActivityTool => '工具';

  @override
  String get assistantToolSearchedWeb => '搜索了网络';

  @override
  String get assistantToolSearchedNotes => '搜索了笔记';

  @override
  String assistantToolReadFiles(int count) {
    return '读取了 $count 个文件';
  }

  @override
  String assistantToolWroteNotes(int count) {
    return '写了 $count 条笔记';
  }

  @override
  String assistantToolCreatedFiles(int count) {
    return '创建了 $count 个文件';
  }

  @override
  String assistantToolEditedFiles(int count) {
    return '编辑了 $count 个文件';
  }

  @override
  String assistantToolConvertedFiles(int count) {
    return '转换了 $count 个文件';
  }

  @override
  String assistantToolSavedMemories(int count) {
    return '保存了 $count 条记忆';
  }

  @override
  String assistantToolInstalledPlugins(int count) {
    return '安装了 $count 个插件';
  }

  @override
  String assistantToolMadeQrCodes(int count) {
    return '生成了 $count 个二维码';
  }

  @override
  String assistantToolUsedTools(int count) {
    return '使用了 $count 个工具';
  }

  @override
  String get assistantToolListSeparator => '，';

  @override
  String assistantToolElapsedSeconds(int seconds) {
    return '$seconds 秒';
  }

  @override
  String assistantToolElapsedMinutes(int minutes, int seconds) {
    return '$minutes 分 $seconds 秒';
  }

  @override
  String get assistantToolShowSteps => '显示步骤';

  @override
  String get assistantToolHideSteps => '隐藏步骤';

  @override
  String get assistantPictureDrawing => '正在绘制图片…';

  @override
  String get assistantPictureMissing => '此图片不在本设备上';

  @override
  String get assistantPictureDownload => '下载';

  @override
  String get assistantPictureSaved => '图片已保存';

  @override
  String assistantPictureSaveFailed(String error) {
    return '无法保存图片：$error';
  }

  @override
  String get assistantPasteUnsupported => '无法在此处附加这些粘贴的文件';

  @override
  String get assistantDropFilesTitle => '拖放文件以附加';

  @override
  String get assistantDropFilesHint => '最多三个文件。音频、视频和原理图保留在你的设备上，可以在这里转换。';

  @override
  String get assistantDropUnsupported => '无法在此处附加这些文件';

  @override
  String get textLibraryMcMailbox => '信箱';

  @override
  String textLibraryMcMailWaiting(String count) {
    return '待取信件：$count';
  }

  @override
  String textLibraryMcMailNext(String minutes) {
    return '下一封信 $minutes 分钟后到';
  }

  @override
  String get textLibraryMcTakeLetter => '取出信件';

  @override
  String get textLibraryMcNewMail => '你有新邮件！';

  @override
  String get textLibraryMcNewMailBody => '信箱里有一封信';

  @override
  String get textLibraryMcLetterOpen => '点击信封打开';

  @override
  String get textLibraryMcLetterTitle => '亲爱的读者：';

  @override
  String get textLibraryMcLetterBody => '感谢你照看这座图书馆。这是给你金库的一点心意。';

  @override
  String get textLibraryMcLetterSign => '—— 图书馆邮局';

  @override
  String get textLibraryMcLetterTake => '收下金币';

  @override
  String textLibraryMcCoins(String count) {
    return '$count 枚金币';
  }

  @override
  String get textLibraryMcHandHint => '把金币放进壁炉旁书架里的金库';

  @override
  String get textLibraryMcVault => '金库';

  @override
  String get textLibraryMcVaultOpen => '打开金库';

  @override
  String textLibraryMcVaultPut(String count) {
    return '把 $count 枚金币放进金库';
  }

  @override
  String textLibraryMcVaultDeposited(String count) {
    return '已存入 $count 枚金币';
  }

  @override
  String get textLibraryMcVaultEmpty => '这里还是空的。邮局每半小时送来金币。';

  @override
  String get textLibraryMcTraderName => '流浪商人';

  @override
  String get textLibraryMcTraderArrived => '一位流浪商人来了';

  @override
  String get textLibraryMcTraderArrivedBody => '他的摊位在房子前面开张了';

  @override
  String get textLibraryMcTraderLeaving => '商人正在收摊';

  @override
  String textLibraryMcTraderLeavingBody(String minutes) {
    return '他将在 $minutes 分钟后离开';
  }

  @override
  String get textLibraryMcTraderGone => '流浪商人已经离开了';

  @override
  String get textLibraryMcTraderTrade => '与流浪商人交易';

  @override
  String get textLibraryMcTraderStall => '集市摊位';

  @override
  String textLibraryMcTraderAway(String minutes) {
    return '商人将在 $minutes 分钟后回来';
  }

  @override
  String get textLibraryMcTraderBusy => '商人正在摆摊';

  @override
  String get textLibraryMcPetDog => '摸摸狗';

  @override
  String get textLibraryMcPetCat => '摸摸猫';

  @override
  String get textLibraryMcPetFish => '喂鱼';

  @override
  String textLibraryMcShopLeaves(String minutes) {
    return '$minutes 分钟后离开';
  }

  @override
  String textLibraryMcShopBuy(String count) {
    return '花 $count 枚金币购买';
  }

  @override
  String get textLibraryMcShopTooPoor => '金币不足';

  @override
  String textLibraryMcShopOwned(String count) {
    return '箱子里：$count';
  }

  @override
  String textLibraryMcShopPlaced(String count) {
    return '已摆放：$count';
  }

  @override
  String textLibraryMcShopWallet(String total, String hand, String vault) {
    return '$total 枚金币 · 手上 $hand · 金库 $vault';
  }

  @override
  String textLibraryMcShopBought(String item) {
    return '已购买：$item';
  }

  @override
  String get textLibraryMcShopBoughtBody => '按 B 键摆放';

  @override
  String get textLibraryMcShopBoughtTouch => '在快捷栏中点按它来摆放';

  @override
  String get textLibraryMcWhereInside => '适合室内';

  @override
  String get textLibraryMcWhereOutside => '适合室外';

  @override
  String get textLibraryMcWhereBoth => '室内室外皆宜';

  @override
  String get textLibraryMcItemBed => '舒适的床';

  @override
  String get textLibraryMcItemAquarium => '水族箱';

  @override
  String get textLibraryMcItemGramophone => '留声机';

  @override
  String get textLibraryMcItemCandelabra => '烛台';

  @override
  String get textLibraryMcItemSwing => '花园秋千';

  @override
  String get textLibraryMcItemBirdbath => '鸟浴盆';

  @override
  String get textLibraryMcItemBeehive => '蜂巢柱';

  @override
  String get textLibraryMcItemTelescope => '望远镜';

  @override
  String get textLibraryMcDescBed => '一张云杉木床，铺着拼布被子。你可以躺在上面。';

  @override
  String get textLibraryMcDescAquarium => '一个亮着灯的鱼缸，里面有沙子、海带和三条热带鱼。';

  @override
  String get textLibraryMcDescGramophone => '点击时会播放一段八音盒小曲。';

  @override
  String get textLibraryMcDescCandelabra => '锻铁打造，插着三支摇曳的蜡烛。';

  @override
  String get textLibraryMcDescSwing => '一张挂在铁链上的板条长椅，随风轻轻摇晃。可以坐上去。';

  @override
  String get textLibraryMcDescBirdbath => '一个石头底座，上面有一盆浅浅的水。';

  @override
  String get textLibraryMcDescBeehive => '柱子上的一个蜂巢，蜜蜂在周围嗡嗡飞舞。';

  @override
  String get textLibraryMcDescTelescope => '透过它眺望天空和云海。';

  @override
  String get textLibraryMcBuildHint => '点击摆放 · 按 R 旋转 · 右键点击物品将其收起 · 完成后按 B';

  @override
  String get textLibraryMcBuildHintTouch => '点按地面来摆放 · 用方向键行走';

  @override
  String get textLibraryMcPickHint => '点击物品将其放回箱子 · 完成后按 B';

  @override
  String get textLibraryMcCrateHint => '按 B 键摆放你的新家具';

  @override
  String get textLibraryMcBuildRotate => '旋转 (R)';

  @override
  String get textLibraryMcBuildPick => '收起 (X)';

  @override
  String get textLibraryMcBuildDone => '完成 (B)';

  @override
  String get textLibraryMcCantPlace => '那里放不下';

  @override
  String get textLibraryMcPutBack => '已放回箱子';

  @override
  String textLibraryMcPutBackBody(String item) {
    return '$item 已经放不下了';
  }

  @override
  String get textLibraryMcLieDown => '躺下';

  @override
  String get textLibraryMcPlayMusic => '播放一首曲子';

  @override
  String get textLibraryMcStopMusic => '停止音乐';

  @override
  String get textLibraryMcLookThrough => '用望远镜看';

  @override
  String get textLibraryMcStepBack => '退后';

  @override
  String get textLibraryMcScopeHint => '移动鼠标环顾四周 · 按 Shift 或空格键退后';

  @override
  String get textLibraryMcPcTitle => '图书评审台';

  @override
  String get textLibraryMcPcUse => '使用电脑';

  @override
  String get textLibraryMcPcIntro => '把你写的书寄给评审员。好书能赚 1 到 50 枚金币；否则信里会附上改进建议。';

  @override
  String get textLibraryMcPcPick => '选一本书寄出：';

  @override
  String get textLibraryMcPcNoBooks => '还没有可以寄出的书。先写一本吧。';

  @override
  String get textLibraryMcPcSend => '寄出评审';

  @override
  String get textLibraryMcPcSending => '正在寄出…';

  @override
  String get textLibraryMcPcSent => '你的书已经寄出！';

  @override
  String textLibraryMcPcSentBody(String minutes) {
    return '它将接受评审。明天你的信箱里会收到一封信，大约 $minutes 分钟后。';
  }

  @override
  String textLibraryMcPcWaiting(String title) {
    return '正在等待《$title》的评审';
  }

  @override
  String textLibraryMcPcWaitingBody(String minutes) {
    return '信大约 $minutes 分钟后送到。评审员一次只读一本书。';
  }

  @override
  String get textLibraryMcPcSame => '这个版本已经评审过了。修改这本书后才能再次寄出。';

  @override
  String get textLibraryMcPcFailed => '没能寄出';

  @override
  String get textLibraryMcPcTimeout => '评审员花的时间太长了。请稍后再试。';

  @override
  String get textLibraryMcPcLogOff => '注销';

  @override
  String get textLibraryMcReviewArrived => '你的书评到了';

  @override
  String get textLibraryMcReviewArrivedBody => '信在信箱里';

  @override
  String textLibraryMcReviewTitle(String title) {
    return '《$title》的书评';
  }

  @override
  String get textLibraryMcReviewTips => '改进建议：';

  @override
  String get textLibraryMcReviewNoBetter => '读起来不错，但没有比上次更好，所以这次没有新的金币。';

  @override
  String get textLibraryMcReviewSign => '— 图书评审台';

  @override
  String get textLibraryMcReviewThanks => '谢谢';

  @override
  String get textLibraryMcReviewEmpty => '那本书是空的。';

  @override
  String get textLibraryMcReviewSignIn => '登录已获批准的 luma 账户后才能寄书评审。';

  @override
  String get textLibraryMcReviewUnreachable => '无法连接 luma 服务器。请检查网络后重试。';

  @override
  String get textLibraryMcClassroom => '教室';

  @override
  String get textLibraryMcClassLocked => '已上锁';

  @override
  String get textLibraryMcClassLockedNova => '教室是 Nova 的一部分';

  @override
  String get textLibraryMcClassLockedSignin => '登录 luma 账户即可打开';

  @override
  String get textLibraryMcClassLockedOffline => '暂时无法连接 luma 服务器';

  @override
  String get textLibraryMcClassDown => '爬下地窖';

  @override
  String get textLibraryMcClassUp => '爬上梯子';

  @override
  String get textLibraryMcClassSit => '坐下上课';

  @override
  String get textLibraryMcClassBoard => '黑板';

  @override
  String get textLibraryMcClassCountryTitle => '你在哪个国家上学？';

  @override
  String get textLibraryMcClassCountryNote => '此项只能设置一次。';

  @override
  String get textLibraryMcClassCountryOther => '其他地方';

  @override
  String get textLibraryMcClassCountryName => '国家';

  @override
  String get textLibraryMcClassCountrySet => '设置国家';

  @override
  String textLibraryMcClassCountryConfirm(String name) {
    return '将 $name 设为你的国家？之后无法更改。';
  }

  @override
  String textLibraryMcClassCountryIs(String name) {
    return '国家：$name';
  }

  @override
  String get textLibraryMcClassSchool => '学校';

  @override
  String get textLibraryMcClassYear => '年级';

  @override
  String get textLibraryMcClassLevel => '层次';

  @override
  String get textLibraryMcClassSubject => '科目';

  @override
  String get textLibraryMcClassPublisher => '教材（出版社）';

  @override
  String get textLibraryMcClassChapter => '章';

  @override
  String get textLibraryMcClassParagraph => '节';

  @override
  String get textLibraryMcClassTopic => '这一节讲什么？';

  @override
  String get textLibraryMcClassTopicHint => '例如：勾股定理';

  @override
  String get textLibraryMcClassStart => '开始上课';

  @override
  String get textLibraryMcClassNeedAll => '请填写所有字段后再开始。';

  @override
  String get textLibraryMcClassAsking => '老师正在写题目…';

  @override
  String textLibraryMcClassQuestion(String number) {
    return '第 $number 题';
  }

  @override
  String get textLibraryMcClassAnswerHint => '你的答案';

  @override
  String get textLibraryMcClassNext => '下一题';

  @override
  String get textLibraryMcClassPrev => '上一题';

  @override
  String get textLibraryMcClassSkip => '跳过';

  @override
  String get textLibraryMcClassHandIn => '交卷';

  @override
  String get textLibraryMcClassLeave => '离开';

  @override
  String get textLibraryMcClassSkipped => '已跳过';

  @override
  String get textLibraryMcClassChecking => '老师正在批改…';

  @override
  String get textLibraryMcClassNothing => '请先至少回答一道题。';

  @override
  String textLibraryMcClassHandInConfirm(String count) {
    return '交 $count 个答案？跳过的题目不会批改。';
  }

  @override
  String get textLibraryMcClassLast => '这是本节课的最后一题。';

  @override
  String get textLibraryMcClassCorrect => '正确';

  @override
  String get textLibraryMcClassPartly => '部分正确';

  @override
  String get textLibraryMcClassWrong => '不正确';

  @override
  String get textLibraryMcClassUnchecked => '未批改';

  @override
  String textLibraryMcClassScore(String right, String partly, String wrong) {
    return '$right 题正确，$partly 题部分正确，$wrong 题错误';
  }

  @override
  String get textLibraryMcClassYourAnswer => '你';

  @override
  String get textLibraryMcClassModel => '答案';

  @override
  String get textLibraryMcClassAgain => '再练这一节';

  @override
  String get textLibraryMcClassNew => '新课';

  @override
  String get textLibraryMcClassFailed => '操作失败';

  @override
  String get textLibraryMcClassRetry => '重试';

  @override
  String get textLibraryMcClassTimeout => '老师用时太长，请重试。';

  @override
  String get textLibraryMcClassCancel => '取消';

  @override
  String get textLibraryMcClassOk => '确定';

  @override
  String get pluginAddToHomeScreen => '添加到主屏幕';

  @override
  String get pluginAddToHomeScreenUnsupported =>
      '你的启动器不支持从应用添加小部件。请长按主屏幕，打开“小部件”并选择 luma。';

  @override
  String get commonSave => '保存';

  @override
  String get commonDelete => '删除';

  @override
  String get commonRemove => '移除';

  @override
  String get commonClose => '关闭';

  @override
  String get commonOk => '确定';

  @override
  String get commonDone => '完成';

  @override
  String get commonAdd => '添加';

  @override
  String get commonEdit => '编辑';

  @override
  String get commonRename => '重命名';

  @override
  String get commonRetry => '重试';

  @override
  String get commonTryAgain => '再试一次';

  @override
  String get commonBack => '返回';

  @override
  String get commonNext => '下一步';

  @override
  String get commonPrevious => '上一步';

  @override
  String get commonContinue => '继续';

  @override
  String get commonConfirm => '确认';

  @override
  String get commonYes => '是';

  @override
  String get commonNo => '否';

  @override
  String get commonCopy => '复制';

  @override
  String get commonCopied => '已复制';

  @override
  String get commonCopiedToClipboard => '已复制到剪贴板';

  @override
  String get commonPaste => '粘贴';

  @override
  String get commonSearch => '搜索';

  @override
  String get commonSearchHint => '搜索…';

  @override
  String get commonRefresh => '刷新';

  @override
  String get commonLoading => '加载中…';

  @override
  String get commonOpen => '打开';

  @override
  String get commonCreate => '创建';

  @override
  String get commonImport => '导入';

  @override
  String get commonExport => '导出';

  @override
  String get commonShare => '分享';

  @override
  String get commonDownload => '下载';

  @override
  String get commonUpload => '上传';

  @override
  String get commonSettings => '设置';

  @override
  String get commonName => '名称';

  @override
  String get commonTitle => '标题';

  @override
  String get commonDescription => '描述';

  @override
  String get commonNotes => '备注';

  @override
  String get commonDate => '日期';

  @override
  String get commonTime => '时间';

  @override
  String get commonAmount => '金额';

  @override
  String get commonTotal => '总计';

  @override
  String get commonAll => '全部';

  @override
  String get commonNone => '无';

  @override
  String get commonOther => '其他';

  @override
  String get commonUnknown => '未知';

  @override
  String get commonUntitled => '未命名';

  @override
  String get commonOn => '开';

  @override
  String get commonOff => '关';

  @override
  String get commonEnable => '启用';

  @override
  String get commonDisable => '禁用';

  @override
  String get commonStart => '开始';

  @override
  String get commonStop => '停止';

  @override
  String get commonPause => '暂停';

  @override
  String get commonResume => '继续';

  @override
  String get commonReset => '重置';

  @override
  String get commonClear => '清除';

  @override
  String get commonApply => '应用';

  @override
  String get commonSend => '发送';

  @override
  String get commonUndo => '撤销';

  @override
  String get commonRedo => '重做';

  @override
  String get commonMore => '更多';

  @override
  String get commonShowMore => '显示更多';

  @override
  String get commonShowLess => '收起';

  @override
  String get commonError => '错误';

  @override
  String commonErrorDetail(String error) {
    return '出错了：$error';
  }

  @override
  String get commonSomethingWentWrong => '出错了';

  @override
  String get commonSaved => '已保存';

  @override
  String get commonDeleted => '已删除';

  @override
  String get commonNothingHereYet => '这里还没有内容';

  @override
  String get commonNoResults => '没有结果';

  @override
  String get commonToday => '今天';

  @override
  String get commonYesterday => '昨天';

  @override
  String get commonTomorrow => '明天';

  @override
  String get commonNever => '从不';

  @override
  String get commonJustNow => '刚刚';

  @override
  String commonMinutesAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 分钟前',
    );
    return '$_temp0';
  }

  @override
  String commonHoursAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 小时前',
    );
    return '$_temp0';
  }

  @override
  String commonDaysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 天前',
    );
    return '$_temp0';
  }

  @override
  String get commonRequired => '必填';

  @override
  String get commonOptional => '可选';

  @override
  String get commonDetails => '详情';

  @override
  String get commonHistory => '历史记录';

  @override
  String get commonOverview => '概览';

  @override
  String get commonPreview => '预览';

  @override
  String get commonHelp => '帮助';

  @override
  String get commonSelectAll => '全选';

  @override
  String get commonBrowse => '浏览';

  @override
  String get commonChooseFile => '选择文件';

  @override
  String get commonChooseFolder => '选择文件夹';

  @override
  String get commonInstall => '安装';

  @override
  String get commonUninstall => '卸载';

  @override
  String get commonUpdate => '更新';

  @override
  String get commonSignIn => '登录';

  @override
  String get commonSignOut => '退出登录';

  @override
  String get commonEmail => '电子邮件';

  @override
  String get commonPassword => '密码';

  @override
  String get commonUsername => '用户名';

  @override
  String get commonCategory => '类别';

  @override
  String get commonType => '类型';

  @override
  String get commonSize => '大小';

  @override
  String get commonStatus => '状态';

  @override
  String get commonPrice => '价格';

  @override
  String get commonQuantity => '数量';

  @override
  String get commonColor => '颜色';

  @override
  String get commonIcon => '图标';

  @override
  String get commonFilter => '筛选';

  @override
  String get commonSort => '排序';

  @override
  String get commonAccountRequired => '需要账户';

  @override
  String get marketplaceLoadFailed => '无法加载插件列表';

  @override
  String get marketplaceEmpty => '暂无可用插件';

  @override
  String marketplaceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个插件',
    );
    return '$_temp0';
  }

  @override
  String get marketplaceNoMatches => '没有符合这些筛选条件的结果';

  @override
  String get marketplaceSearchHint => '查找插件...';

  @override
  String get marketplaceSortRelevance => '相关性';

  @override
  String get marketplaceSortNameAsc => '名称（A-Z）';

  @override
  String get marketplaceSortNameDesc => '名称（Z-A）';

  @override
  String marketplaceSortBy(String option) {
    return '排序方式：$option';
  }

  @override
  String get marketplaceRemovePlugin => '移除插件';

  @override
  String get marketplacePreinstalled => '预装';

  @override
  String marketplaceBuiltInRemoved(String name) {
    return '已移除$name。其数据仍保留在此设备上，重新下载即可恢复一切。';
  }

  @override
  String get builtInConverterDescription => '在本设备上直接转换图片、文档、音频、视频等格式。';

  @override
  String get builtInFinanceDescription => '预算、储蓄罐、定期付款、债务、报表和股票，集中在一处。';

  @override
  String get builtInPasswordsDescription => '加密保管你的登录信息，附带泄露检查和一次性验证码。';

  @override
  String get builtInNotesDescription => '功能完整的笔记编辑器，支持格式、图片、表格和校对。';

  @override
  String get builtInAssistantDescription => '与 luma 的 AI 助手聊天：提问、写作、规划并处理文件。';

  @override
  String get marketplaceUpdateAvailable => '有可用更新';

  @override
  String get marketplaceUpdating => '正在更新…';

  @override
  String get marketplaceDownloading => '正在下载…';

  @override
  String get marketplaceUpdated => '已更新';

  @override
  String get marketplaceInstalled => '已安装';

  @override
  String get marketplaceAbout => '简介';

  @override
  String get marketplaceScreenshots => '截图';

  @override
  String marketplaceRepoUnreachable(String error) {
    return '无法连接插件仓库，请检查网络连接。\n（$error）';
  }

  @override
  String marketplaceRepoError(int status) {
    return '插件仓库返回错误（$status）。';
  }

  @override
  String get pluginNameAccountOverview => '账号概览';

  @override
  String get pluginNameAiDetector => 'AI 检测器';

  @override
  String get pluginNameAiUsage => 'AI 工具与数据';

  @override
  String get pluginNameAirlineTycoon => '航空大亨';

  @override
  String get pluginNameAudioTools => '音频工具';

  @override
  String get pluginNameAutoClicker => '自动点击器';

  @override
  String get pluginNameBulletinBoard => '公告板';

  @override
  String get pluginNameCalculator => '计算器';

  @override
  String get pluginNameCalendar => '日历';

  @override
  String get pluginNameCardWallet => '卡包';

  @override
  String get pluginNameCityPlanner => '城市规划师';

  @override
  String get pluginNameCloudFiles => '云文件';

  @override
  String get pluginNameDataManagement => '数据管理';

  @override
  String get pluginNameDeviceHealth => '设备健康';

  @override
  String get pluginNameErrandManager => '琐事管理';

  @override
  String get pluginNameFileTree => '文件树';

  @override
  String get pluginNameFileViewer => '文件查看器';

  @override
  String get pluginNameFreeSketch => '自由速写';

  @override
  String get pluginNameGallery => '相册';

  @override
  String get pluginNameGameTools => '游戏工具';

  @override
  String get pluginNameGroceriesList => '购物清单';

  @override
  String get pluginNameMachineLearning => '机器学习';

  @override
  String get pluginNameMindMap => '思维导图';

  @override
  String get pluginNameMinecraftLauncher => 'Minecraft 启动器';

  @override
  String get pluginNameMoodJournal => '心情日记';

  @override
  String get pluginNameNfcTagEditor => 'NFC 标签编辑器';

  @override
  String get pluginNamePriceTracker => '价格追踪';

  @override
  String get pluginNameQrCodeGenerator => '二维码生成器';

  @override
  String get pluginNameRecipeBook => '食谱本';

  @override
  String get pluginNameSchool => '学校';

  @override
  String get pluginNameSecureChat => '聊天';

  @override
  String get pluginNameServerTycoon => '服务器托管大亨';

  @override
  String get pluginNameSftp => 'SFTP';

  @override
  String get pluginNameMail => '邮件';

  @override
  String get pluginNameSmallGames => '小游戏';

  @override
  String get pluginNameSmartHome => '智能家居';

  @override
  String get pluginNameSpaceColony => '太空殖民地';

  @override
  String get pluginNameSubwayBuilder => '地铁建造者';

  @override
  String get pluginNameTextLibrary => '文本图书馆';

  @override
  String get pluginNameTransportTracker => '交通追踪器';

  @override
  String get pluginNameUsage => '使用时长';

  @override
  String get pluginNameWhiteboard => '白板';

  @override
  String get pluginNameWifiSpeedTest => 'Wi-Fi 速度测试';

  @override
  String get pluginNameWorthCounter => '价值计数器';

  @override
  String get pluginNameYoutubeDownloader => '媒体下载器';

  @override
  String get pluginTagUtility => '实用工具';

  @override
  String get pluginTagShopping => '购物';

  @override
  String get pluginTagSystem => '系统';

  @override
  String get pluginTagDocuments => '文档';

  @override
  String get pluginTagProductivity => '效率';

  @override
  String get pluginTagSync => '同步';

  @override
  String get pluginTagData => '数据';

  @override
  String get pluginTagGames => '游戏';

  @override
  String get pluginTagSimulation => '模拟';

  @override
  String get pluginTagWellness => '健康';

  @override
  String get pluginTagAnalytics => '分析';

  @override
  String get pluginTagAi => 'AI';

  @override
  String get pluginTagWriting => '写作';

  @override
  String get pluginTagMedia => '媒体';

  @override
  String get pluginTagAudio => '音频';

  @override
  String get pluginTagAutomation => '自动化';

  @override
  String get pluginTagEducation => '教育';

  @override
  String get pluginTagNetwork => '网络';

  @override
  String get pluginTagSocial => '社交';

  @override
  String get pluginTagNova => 'Nova';

  @override
  String get pluginTagFood => '美食';

  @override
  String get pluginTagPhotos => '照片';

  @override
  String get pluginTagTravel => '旅行';

  @override
  String get pluginTagFinance => '财务';

  @override
  String get pluginTagDeveloper => '开发者';

  @override
  String get pluginTagMinecraft => 'Minecraft';

  @override
  String get pluginTagPaid => '付费';

  @override
  String get pluginTagFree => '免费';

  @override
  String get accountTabProfile => '个人资料';

  @override
  String get accountTabStats => '统计';

  @override
  String get accountProfileSubtitle => '你在此设备上的外观。';

  @override
  String get accountSyncTitle => '同步与账户';

  @override
  String get accountSyncSubtitle => '你的内容会同步到所有设备，还包括与此设备关联的其他设备。';

  @override
  String get accountStorageTitle => '存储';

  @override
  String get accountStorageSubtitle => 'luma 在此处占用的空间。';

  @override
  String get accountPlanTitle => '套餐';

  @override
  String get accountPlanSubtitle => '你选择的套餐及其包含的内容。';

  @override
  String get accountFamilySubtitle => '与家人分享你的日历。';

  @override
  String get accountProfilePicture => '头像';

  @override
  String get accountProfilePictureNote =>
      'PNG 或 JPG，最大 350 KB。会同步到你的所有设备，其他人看不到。';

  @override
  String get accountChangePhoto => '更换照片';

  @override
  String get accountChoosePhoto => '选择照片';

  @override
  String get accountLocalStorage => '本地存储';

  @override
  String accountUsedLocally(String size) {
    return '本地已用 $size';
  }

  @override
  String get accountWhatUsingSpace => '什么占用了空间？';

  @override
  String get accountNothingCounted => '尚未统计。';

  @override
  String get accountChangePlan => '更改套餐';

  @override
  String get accountNoFamilyYet => '还没有家庭';

  @override
  String get accountStartFamilyHint => '创建一个家庭来分享你的日历。';

  @override
  String get accountCreateFamily => '创建家庭';

  @override
  String get accountManageFamily => '管理家庭';

  @override
  String get accountPageSubtitle => '管理你的个人资料、同步、套餐和家庭。';

  @override
  String get accountNavSync => '同步与设备';

  @override
  String get accountDetailsTitle => '账户详情';

  @override
  String get accountManage => '管理';

  @override
  String get accountNotSignedIn => '未登录';

  @override
  String get accountLocalProfile => '本地资料';

  @override
  String get accountStatusActive => '已激活';

  @override
  String get accountStatusPending => '等待审核';

  @override
  String get accountStatusLocal => '仅本地';

  @override
  String get accountFieldLastSynced => '上次同步';

  @override
  String get accountFieldSyncStorage => '同步存储';

  @override
  String accountStorageOf(String used, String total) {
    return '$used / $total';
  }

  @override
  String get accountPlanIncluded => '套餐包含';

  @override
  String get accountStatsSubtitle => '累计数据和你去过的地方。';

  @override
  String get familyTitle => '家庭';

  @override
  String get familyBackToAccount => '返回账户';

  @override
  String get familyStartTitle => '创建家庭';

  @override
  String get familyStartSubtitle => '邀请家人，一起规划事情。';

  @override
  String get familyNameLabel => '家庭名称';

  @override
  String get familyEnterName => '请输入家庭名称。';

  @override
  String get familyCreate => '创建家庭';

  @override
  String familySlotsUsed(String used, String limit) {
    return '已使用 $used / $limit 个名额';
  }

  @override
  String get familyMembers => '成员';

  @override
  String get familyPendingInvites => '待处理的邀请';

  @override
  String get familyInviteTitle => '通过邮箱邀请';

  @override
  String get familyNoInvites => '没有待处理的邀请。';

  @override
  String get familyDeleteFamily => '删除家庭';

  @override
  String get familyLeaveFamily => '退出家庭';

  @override
  String get familyRemoveMemberTitle => '移除成员？';

  @override
  String get familyRemoveMemberBody => '他们将立即失去对共享事件的访问权限。';

  @override
  String get familyLeaveTitle => '退出家庭？';

  @override
  String get familyLeaveBody => '你将失去对共享事件的访问权限。';

  @override
  String get familyLeaveConfirm => '退出';

  @override
  String get familyDeleteTitle => '删除家庭？';

  @override
  String get familyDeleteBody => '这将删除所有成员和共享事件。此操作无法撤销。';

  @override
  String get familyRoleOwner => '所有者';

  @override
  String get familyRoleYou => '你';

  @override
  String get familyRoleMember => '成员';

  @override
  String get familyPending => '待处理';

  @override
  String get familyInviteInvalidEmail => '请输入有效的邮箱地址。';

  @override
  String get familyInviteInfo => '他们下次打开 Luma 时，会在收件箱（右上角图标）中看到此邀请。';

  @override
  String get familyInviteSend => '发送邀请';

  @override
  String get loginBarrierLabel => '登录';

  @override
  String get loginEnterValidEmail => '请输入有效的电子邮件地址。';

  @override
  String get loginPasswordTooShort => '至少使用 10 个字符——此密码用于保护你的加密数据。';

  @override
  String get loginEnterPassword => '请输入你的密码。';

  @override
  String get loginPasswordsMismatch => '两次输入的密码不一致。';

  @override
  String get loginEmailNotVerified => '你的邮箱尚未验证。我们已发送新的验证码。';

  @override
  String get loginEnterSixDigitCode => '请输入邮件中的 6 位验证码。';

  @override
  String get loginCouldNotOpenBrowser => '无法打开浏览器。请复制下面的链接并自行打开。';

  @override
  String get loginSignInIncomplete => '登录未完成。';

  @override
  String get loginChoosePassphrase => '请选择一个密码短语。';

  @override
  String get loginEnterPassphrase => '请输入你的 luma 密码短语以解锁数据。';

  @override
  String get loginPassphraseTooShort => '至少使用 10 个字符——此密码短语用于加密你的数据。';

  @override
  String get loginPassphrasesMismatch => '两次输入的密码短语不一致。';

  @override
  String get loginPasswordResetDone => '密码已重置。请使用新密码登录。';

  @override
  String get loginLinkCopied => '链接已复制到剪贴板。';

  @override
  String get loginShow => '显示';

  @override
  String get loginHide => '隐藏';

  @override
  String get loginWelcomeBack => '欢迎回来';

  @override
  String get loginMakeAccount => '创建你的账户';

  @override
  String get loginSetUpLocalSync => '设置仅本地同步';

  @override
  String get loginSignInSubtitle => '登录，从你的其他设备获取你的内容。';

  @override
  String get loginCreateSubtitle => '一个账户，所有设备——数据在离开本设备前即已加密。';

  @override
  String get loginLocalSubtitle => '无需服务器，无需账户。设备通过你自己的网络直接配对。';

  @override
  String get loginCreateAccount => '创建账户';

  @override
  String get loginConfirmPassword => '确认密码';

  @override
  String get loginForgotPassword => '忘记密码？';

  @override
  String get loginServerAddress => '服务器地址';

  @override
  String get loginSetUp => '设置';

  @override
  String get loginUseLocalOnly => '改用仅本地同步';

  @override
  String get loginUseLumaAccount => '改用 luma 账户';

  @override
  String get loginSelfHostedServer => '自托管服务器';

  @override
  String get loginContinueInBrowser => '在浏览器中继续';

  @override
  String loginOpenedInBrowser(String provider) {
    return '我们已在浏览器中打开 $provider。请在那里完成操作后返回，此页面会自动更新。';
  }

  @override
  String get loginYourProvider => '你的服务提供方';

  @override
  String get loginReopenPage => '重新打开页面';

  @override
  String get loginCopyLink => '复制链接';

  @override
  String get loginCancelAndGoBack => '取消并返回';

  @override
  String get loginOneLastThing => '最后一步';

  @override
  String get loginUnlockYourData => '解锁你的数据';

  @override
  String loginNewAccountExplain(String provider) {
    return '$provider 已确认你的身份，但它无法解锁你的数据——只有你自己知道的密码短语才可以。现在请设置一个；每台设备都需要用到它。';
  }

  @override
  String loginExistingAccountExplain(String provider) {
    return '此账户已存在，因此 $provider 已直接让你登录。请输入你设置过的 luma 密码短语——即你用密码登录时输入的那个。';
  }

  @override
  String get loginChoosePassphraseLabel => '选择密码短语';

  @override
  String get loginYourPassphrase => '你的 luma 密码短语';

  @override
  String get loginConfirmPassphrase => '确认密码短语';

  @override
  String get loginUnlockAndSignIn => '解锁并登录';

  @override
  String get loginUseDifferentAccount => '使用其他账户';

  @override
  String get loginAccountCreated => '账户已创建';

  @override
  String get loginAwaitingApproval =>
      '你的邮箱已验证，账户已创建。服务器管理员还需要批准它；在此之前，本设备不会联系服务器。获批后再登录即可。';

  @override
  String get loginVerifyEmail => '验证邮箱';

  @override
  String get loginEmailVerifiedSignIn => '你的邮箱已验证。请登录以继续。';

  @override
  String get loginAlmostThere => '快完成了';

  @override
  String get loginNeedsApproval => '你的账户需要先获得批准才能登录。';

  @override
  String get loginBackToSignIn => '返回登录';

  @override
  String get loginCheckYourEmail => '查看你的邮箱';

  @override
  String loginCodeSentTo(String email) {
    return '我们已向 $email 发送了 6 位验证码。请在下方输入以验证你的账户。';
  }

  @override
  String get loginSixDigitCode => '6 位验证码';

  @override
  String get loginVerifyAndSignIn => '验证并登录';

  @override
  String get loginSending => '发送中…';

  @override
  String get loginResendCode => '重新发送验证码';

  @override
  String get loginUseDifferentEmail => '使用其他邮箱';

  @override
  String get loginForgotTitle => '忘记密码？';

  @override
  String get loginForgotSubtitle =>
      '输入你账户的邮箱，我们会发送一个 6 位验证码，供你设置新密码。验证码 15 分钟内有效。';

  @override
  String get loginSendCode => '发送验证码';

  @override
  String get loginChooseNewPassword => '设置新密码';

  @override
  String loginResetSubtitle(String email) {
    return '如果 $email 有对应账户，一个 6 位验证码已在发送途中。请在 15 分钟内连同新密码一起输入。';
  }

  @override
  String get loginRecoveryKey => '恢复密钥（保留你的同步数据）';

  @override
  String get loginNewPassword => '新密码';

  @override
  String get loginConfirmNewPassword => '确认新密码';

  @override
  String get loginResetAndSignIn => '重置密码并登录';

  @override
  String get loginSendNewCode => '发送新验证码';

  @override
  String get loginStrengthTooShort => '太短';

  @override
  String get loginStrengthWeak => '弱';

  @override
  String get loginStrengthGood => '良好';

  @override
  String get loginStrengthStrong => '强';

  @override
  String get loginBrandTagline => '你在这里保存的一切，\n在你使用的每台设备上。';

  @override
  String get loginBrandPointEncrypted => '在离开本设备前，已在本设备上加密。';

  @override
  String get loginBrandPointPerFeature => '在你为每项功能开启之前，不会进行任何同步。';

  @override
  String get loginBrandPointSkipServer => '或者完全不用服务器，通过你自己的网络配对。';

  @override
  String get loginBrandNotEvenUs => '就连我们也无法读取你的数据。';

  @override
  String loginContinueWith(String provider) {
    return '使用 $provider 继续';
  }

  @override
  String get loginOrWithEmail => '或使用邮箱';

  @override
  String get loginKeyWarning =>
      '所有内容在离开设备前都会用它加密。如果忘记它，你可以通过邮件重置，但服务器上的同步副本会被删除——只有仍保存在你设备上的内容会恢复。';

  @override
  String get loginResetWithRecoveryKey =>
      '你的恢复密钥可解锁同步数据，因此数据会保留在服务器上，并使用你的新密码重新加密。所有设备都会退出登录，并使用新密码重新获取数据。';

  @override
  String get loginResetWithoutRecoveryKey =>
      '你的同步数据使用旧密码锁定。如果没有恢复密钥，重置会删除服务器上的副本并让所有设备退出登录。仍保存在设备上的内容，会在你们使用新密码登录后重新上传。';

  @override
  String loginAgreeLegal(String terms, String privacy) {
    return '继续即表示你同意我们的$terms和$privacy。';
  }

  @override
  String get loginTermsOfService => '服务条款';

  @override
  String get loginPrivacyPolicy => '隐私政策';

  @override
  String get planPriceFree => '免费';

  @override
  String planPricePerMonth(String amount) {
    return '每月 $amount 美元';
  }

  @override
  String get loyaltyTitle => '忠诚等级';

  @override
  String get loyaltyRankStardust => '星尘';

  @override
  String get loyaltyRankComet => '彗星';

  @override
  String get loyaltyRankStar => '恒星';

  @override
  String get loyaltyRankConstellation => '星座';

  @override
  String get loyaltyRankGalaxy => '星系';

  @override
  String loyaltyDaysSubscribed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已订阅 $count 天',
    );
    return '$_temp0';
  }

  @override
  String loyaltyDaysToRank(int count, String rank) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '距 $rank 还有 $count 天',
    );
    return '$_temp0';
  }

  @override
  String loyaltyDaysToDiscount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '再过 $count 天，你的套餐每月便宜 1 美元',
    );
    return '$_temp0';
  }

  @override
  String get loyaltyDiscountUnlocked => '已解锁忠诚折扣：每月便宜 1 美元';

  @override
  String get loyaltyDiscountBadge => '减 1 美元';

  @override
  String get loyaltyTopRank => '已达到最高等级';

  @override
  String loyaltySubscribedSince(String date) {
    return '订阅始于 $date';
  }

  @override
  String loyaltyMilestoneMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个月',
      zero: '开始',
    );
    return '$_temp0';
  }

  @override
  String loyaltyProgressSemantics(int percent, String rank) {
    return '已完成一年订阅的 $percent%，当前等级 $rank';
  }

  @override
  String get loyaltyResetNote => '如果套餐回落到 Core，等级会重新开始。';

  @override
  String get loyaltyInactiveTitle => '赢取忠诚等级';

  @override
  String get loyaltyInactiveBody =>
      '订阅 Orbit 或 Nova 即可开始升级。连续订阅一年，套餐每月便宜 1 美元。';

  @override
  String get loyaltyViewPlans => '查看套餐';

  @override
  String loyaltyDiscountedFrom(String price) {
    return '原价 $price';
  }

  @override
  String get planCoreBlurb => '所有基础功能，直接在你的设备上。';

  @override
  String get planOrbitBlurb => '更多同步功能、SFTP、购物清单以及 Coffee 和秋日主题。';

  @override
  String get planNovaBlurb => '所有内容在每台设备上同步，外加高级工具。';

  @override
  String planFeatureSyncUpTo(int count) {
    return '最多 $count 项功能在你的设备间同步，端到端加密';
  }

  @override
  String get planFeatureEveryPlugin => '每个插件都可在你的设备上免费使用';

  @override
  String planFeatureFamilyRoom(int count) {
    return '家庭可容纳 $count 人';
  }

  @override
  String get planFeatureAiCoreExchange => 'AI Detector 检测：每次消耗每周 AI 额度的 10%';

  @override
  String planFeatureStorage(int mb) {
    return '$mb MB 同步存储空间';
  }

  @override
  String get planFeatureAiOrbit => '每周 10 次 AI Detector 检测，之后每次消耗每周 AI 额度的 4%';

  @override
  String get planFeatureAiNova => '每周 30 次 AI Detector 检测，之后每次消耗每周 AI 额度的 2%';

  @override
  String get planFeatureOrbitAirline => '在设备之间携带你的 Airline Tycoon 航空公司';

  @override
  String get planFeatureOrbitCs2 => 'Steam 工具中的 CS2 市场价格';

  @override
  String get planFeatureOrbitSftp => 'SFTP 客户端和设备间共享文件夹';

  @override
  String get planFeatureOrbitGroceries =>
      '购物清单，附 Jumbo、Albert Heijn、Hoogvliet 和 Lidl 的价格';

  @override
  String get planFeatureOrbitCoffee => 'Coffee 主题';

  @override
  String get planFeatureOrbitAutumn => '秋日主题';

  @override
  String get planFeatureNovaEverythingSync => '所有内容在你的全部设备间同步，端到端加密';

  @override
  String get planFeatureNovaAssistant => '助手计划模式、深度研究和图片创作';

  @override
  String get planFeatureNovaGallery => '图库人物和分类';

  @override
  String get planFeatureNovaClassroom => '文本库大厅中的课堂导师';

  @override
  String get planFeatureNovaEverythingOrbit => '包含 Orbit 的全部功能，以及 Coffee 和秋日主题';

  @override
  String get planCodeEnterCode => '请输入访问码。';

  @override
  String planCodeUnlockTitle(String plan) {
    return '解锁 $plan';
  }

  @override
  String planCodeBody(String plan) {
    return '输入你的访问码。它可解锁 $plan 30 天，之后会自动切回 Core。';
  }

  @override
  String get planCodeHint => '访问码';

  @override
  String get planCodeUnlockButton => '解锁';

  @override
  String get passwordResetChooseNew => '请选择新密码。';

  @override
  String passwordResetMinLengthError(int min) {
    return '至少使用 $min 个字符。';
  }

  @override
  String get passwordResetMismatch => '两次输入的密码不一致。';

  @override
  String get passwordResetTitle => '选择新密码';

  @override
  String get passwordResetBodyNoEmail => '服务器管理员已重置此账户的密码，旧密码已失效。';

  @override
  String passwordResetBodyWithEmail(String email) {
    return '服务器管理员已重置 $email 的密码，旧密码已失效。';
  }

  @override
  String get passwordResetSyncNote =>
      '在这里设置新密码，luma 会用它重新加密你的同步数据，因此不会丢失任何内容。你的其他设备在下次同步时会要求输入新密码。';

  @override
  String get passwordResetNewPassword => '新密码';

  @override
  String passwordResetMinHelper(int min) {
    return '至少 $min 个字符。';
  }

  @override
  String get passwordResetRepeatPassword => '再次输入新密码';

  @override
  String get passwordResetSubmit => '设置新密码';

  @override
  String get passwordResetLockedNote =>
      '在完成此步骤前，luma 的其他内容将保持锁定。此设备上的本地数据不会受到影响。';

  @override
  String get passwordResetShowPassword => '显示密码';

  @override
  String get passwordResetHidePassword => '隐藏密码';

  @override
  String get planSelectionBackTooltip => '返回账户';

  @override
  String get planSelectionTitle => '选择你的套餐';

  @override
  String get planSelectionSubtitle => '选择最适合你的套餐。';

  @override
  String get planSelectionInvalidCode => '该访问码无效。';

  @override
  String planCreditsNotOpen(String tokens, String price) {
    return '购买积分尚未开放——$price 可获得 $tokens 个 token，待支付功能设置完成后即可购买。';
  }

  @override
  String get planCreditsHeader => '一次性 AI 积分';

  @override
  String get planCreditsBody => '当套餐的 AI 额度用完时使用的额外 token，永不过期。';

  @override
  String planCreditsBodyWithBalance(String balance) {
    return '当套餐的 AI 额度用完时使用的额外 token。你还剩 $balance，永不过期。';
  }

  @override
  String planCreditsPackTokens(String tokens) {
    return '$tokens 个 token';
  }

  @override
  String planCreditsBuy(String price) {
    return '$price · 购买';
  }

  @override
  String planTokenAmountMillions(String amount) {
    return '${amount}M 个 token';
  }

  @override
  String planTokenAmountThousands(String amount) {
    return '${amount}K 个 token';
  }

  @override
  String get planCurrentBadge => '当前';

  @override
  String planRevertsToCore(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 天后恢复为 Core',
    );
    return '$_temp0';
  }

  @override
  String get planWhatYouGet => '包含内容';

  @override
  String get planYourCurrentPlan => '你当前的套餐';

  @override
  String planSelectPlan(String plan) {
    return '选择 $plan';
  }

  @override
  String get statsNetWorthTitle => '净资产';

  @override
  String get statsNetWorthSubtitle => '自你开始记录以来赚到的全部收入。';

  @override
  String get statsTravelTitle => '旅行';

  @override
  String get statsTravelSubtitle => '你去过的国家，一目了然。';

  @override
  String get statsTotalIncomeAllTime => '历史总收入';

  @override
  String get statsSpent => '已支出';

  @override
  String get statsKept => '已留存';

  @override
  String get statsPerMonth => '每月';

  @override
  String get statsTotalIncome => '总收入';

  @override
  String get statsTotalSpent => '总支出';

  @override
  String statsKeptOfIncome(String amount, String percent) {
    return '$amount · 占收入的 $percent%';
  }

  @override
  String get statsAverageIncomePerMonth => '每月平均收入';

  @override
  String get statsEntriesLogged => '已记录条目';

  @override
  String get statsTrackingSince => '开始记录于';

  @override
  String get statsNoEntriesYet => '还没有记录';

  @override
  String get statsCountriesVisited => '到访国家';

  @override
  String statsVisitedSoFar(int count) {
    return '目前 $count 个';
  }

  @override
  String statsVisitedOfTotal(int visited, int total, String percent) {
    return '$visited / $total · 占全球的 $percent%';
  }

  @override
  String get statsMapButton => '地图';

  @override
  String get travelMapTitle => '旅行地图';

  @override
  String get travelResetZoom => '重置缩放';

  @override
  String get travelFullscreen => '全屏';

  @override
  String get travelMapLoadFailed => '无法加载地图';

  @override
  String get travelClearTitle => '清空地图？';

  @override
  String get travelClearBody => '你标记为到访的所有国家都将被取消标记。';

  @override
  String travelSummaryOfTotal(int total, String percent) {
    return '共 $total 个国家 · 占全球的 $percent%';
  }

  @override
  String get travelRegionAfrica => '非洲';

  @override
  String get travelRegionAsia => '亚洲';

  @override
  String get travelRegionEurope => '欧洲';

  @override
  String get travelRegionNorthAmerica => '北美洲';

  @override
  String get travelRegionOceania => '大洋洲';

  @override
  String get travelRegionSouthAmerica => '南美洲';

  @override
  String get travelRegionOther => '其他';

  @override
  String travelRegionPill(String region, int visited, int total) {
    return '$region $visited/$total';
  }

  @override
  String get travelMapHint => '点击国家即可标记为到访，再次点击可取消。捏合可缩放，或全屏查看地图。';

  @override
  String get travelOpenFullscreen => '全屏打开';

  @override
  String get travelCountriesTitle => '国家';

  @override
  String travelCountriesCount(int count) {
    return '国家 · $count';
  }

  @override
  String get travelClearAll => '全部清除';

  @override
  String get travelSearchCountry => '搜索国家';

  @override
  String travelNoCountryMatch(String query) {
    return '没有与 \"$query\" 匹配的国家。';
  }

  @override
  String travelFullscreenCount(int visited, int total) {
    return '已到访 $visited / $total';
  }

  @override
  String get pinMustBe8Digits => 'PIN 必须正好是 8 位数字。';

  @override
  String get serverGateSetUpAccount => '设置账户';

  @override
  String get serverGateEnterCode => '输入验证码';

  @override
  String serverGatePendingEmail(String email) {
    return '你的账户（$email）仍需要确认。请输入我们发到你邮箱的 6 位验证码以完成登录，在此之前我们完全不会打扰服务器。';
  }

  @override
  String serverGateAwaitingApproval(String email) {
    return '你的账户（$email）已创建，邮箱也已验证。现在只需服务器管理员批准，批准后再登录即可；在此之前我们完全不会打扰服务器。';
  }

  @override
  String serverGatePendingApproval(String email) {
    return '你的账户（$email）正在等待服务器管理员确认。在此期间你无需操作，等对方确认后再登录即可；在此之前我们完全不会打扰服务器。';
  }

  @override
  String get serverGateExpired => '此账户的确认已失效。重新获得确认后，登录即可再次启用此功能。';

  @override
  String serverGateSetupHint(String description) {
    return '$description 请在“设置 → 同步与账户”中创建账户，点击你收到的邮件中的链接，然后登录。';
  }

  @override
  String get serverGateCloudFilesTitle => '云文件需要已批准的账户';

  @override
  String get serverGateCloudFilesDescription =>
      '云文件会把你的文件保存在 luma 服务器上，并先在本设备上加锁。';

  @override
  String get serverGateChatTitle => '聊天需要已批准的账户';

  @override
  String get serverGateChatDescription => '聊天会通过 luma 服务器在账户之间传递加锁的消息。';

  @override
  String get titleBarMinimize => '最小化';

  @override
  String get titleBarMaximize => '最大化';

  @override
  String get titleBarRestore => '还原';

  @override
  String get licensePoweredByFlutter => '由 Flutter 驱动';

  @override
  String get splashTagline => '实用工具应用';

  @override
  String get splashStarting => '正在启动 luma';

  @override
  String get updateNoTestBuilds => '测试版没有更新，这个版本是手工构建的。';

  @override
  String updateUpToDate(String version) {
    return '已是最新版本（$version），很好。';
  }

  @override
  String updateDownloadNotReady(String version) {
    return 'luma $version 已发布，但下载文件还在准备中。请稍等几分钟后再试。';
  }

  @override
  String updateNewVersionTitle(String version) {
    return 'luma 有新版本 — $version';
  }

  @override
  String updateReadyBody(String current) {
    return '新版本的 luma 已准备好安装。\n\n你当前的版本是 $current。';
  }

  @override
  String updateWhatsNew(String current, String version) {
    return '你当前是 $current。$version 的新内容如下：';
  }

  @override
  String get updateLater => '稍后';

  @override
  String get updateInstallIt => '立即安装';

  @override
  String get updateFailedGeneric => '更新失败，请稍后再试。';

  @override
  String get updateAndroidBlocked =>
      'Android 阻止了安装。请在系统设置中允许 luma“安装未知应用”，然后重试。';

  @override
  String get updateDownloadFailed => '下载失败。请检查网络和更新源。';

  @override
  String updateServerHttpError(String code) {
    return '服务器返回了安装程序的 HTTP $code 响应。';
  }

  @override
  String updateOpenInstallerFailed(String message) {
    return '无法打开安装程序：$message';
  }

  @override
  String updateStartInstallerFailed(String error) {
    return '无法启动安装程序：$error';
  }

  @override
  String get updateTitle => '正在更新 luma';

  @override
  String get updateDontClose => '请不要关闭 luma，它会自动重新启动。';

  @override
  String get updateStageDownloading => '正在下载更新';

  @override
  String get updateStageVerifying => '正在校验文件';

  @override
  String get updateStagePreparing => '正在准备安装程序';

  @override
  String get updateRestarting => '正在重启 luma';

  @override
  String get emailVerifyTitle => '确认你的邮箱';

  @override
  String get emailVerifyBody =>
      '邀请是按邮箱地址发送的，所以 luma 需要确认这个地址属于你。我们已向你账户的邮箱发送了一个 6 位验证码。';

  @override
  String get emailVerifyCodeHint => '6 位验证码';

  @override
  String get emailVerifyConfirm => '确认';

  @override
  String get emailVerifyResend => '重新发送验证码';

  @override
  String get familyInboxTitle => '收件箱';

  @override
  String familyInboxPendingInvites(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个待处理邀请',
    );
    return '$_temp0';
  }

  @override
  String get familyInboxEmptySubtitle => '来自 luma 的消息和家庭邀请会显示在这里。';

  @override
  String get familyInboxNew => '新';

  @override
  String familyInboxFromLuma(String date) {
    return '来自 luma · $date';
  }

  @override
  String familyInboxInvitedBy(String email) {
    return '邀请人：$email';
  }

  @override
  String familyInboxSentOn(String date) {
    return '发送于 $date';
  }

  @override
  String familyInboxExpiresOn(String date) {
    return '$date 过期';
  }

  @override
  String get familyInboxAccept => '接受';

  @override
  String get familyInboxDecline => '拒绝';

  @override
  String familyLimitExceeded(int limit) {
    String _temp0 = intl.Intl.pluralLogic(
      limit,
      locale: localeName,
      other: '此家庭套餐最多允许 $limit 名成员。请升级所有者的套餐以添加更多成员。',
    );
    return '$_temp0';
  }

  @override
  String get familyNotInFamily => '你不在任何家庭中。';

  @override
  String get familyNotSignedIn => '未登录。';

  @override
  String familyApiServerError(String status) {
    return '服务器错误（$status）。';
  }

  @override
  String get aiSettingsLocalNotAvailableIos => 'iOS 上不提供本机模型。请在上方选择其他模型。';

  @override
  String get aiSettingsRetentionNotice =>
      '托管模型的零数据保留（Zero Data Retention）必须在 API 密钥所属的服务商账户上启用，包括共享服务器密钥。Luma 无法切换或验证该账户设置。OpenAI 请求会禁用响应存储，但这不能替代服务商的批准。Mistral 使用其无状态聊天接口。本机 Qwen 不会向任何模型服务商发送提示词；不过 Luma 仍会在本设备上保存聊天记录。';

  @override
  String aiSettingsLocalModelTitle(String model) {
    return 'Luma 助手 · $model（本机）';
  }

  @override
  String aiSettingsLocalModelBlurb(String size) {
    return '下载一次 $size 的模型即可离线使用助手。提示词在本设备上运行；插件下载和市场价格等在线功能仍需联网。Qwen 以 Apache-2.0 许可提供。';
  }

  @override
  String get aiSettingsDownloadingModel => '正在下载模型…';

  @override
  String aiSettingsDownloadingModelPercent(String percent) {
    return '正在下载模型… $percent%';
  }

  @override
  String aiSettingsDownloadFailed(String error) {
    return '下载失败：$error';
  }

  @override
  String get aiSettingsModelReady => '模型已下载，可以使用';

  @override
  String get aiSettingsDownloadModel => '下载模型';

  @override
  String get aiSettingsModelUsage => '模型用量';

  @override
  String get aiSettingsModelUsageSubtitle => '本设备上每个模型成功发送的消息数。';

  @override
  String get aiSettingsNoMessagesYet => '还没有发送过消息。';

  @override
  String get aiSettingsKeySaved => 'API 密钥已保存。';

  @override
  String get aiSettingsEnterKeyFirst => '请先输入 API 密钥。';

  @override
  String get aiSettingsConnectionWorks => '连接正常。';

  @override
  String aiSettingsCouldNotVerifyKey(String error) {
    return '无法验证密钥：$error';
  }

  @override
  String get aiSettingsKeyRemoved => 'API 密钥已删除。';

  @override
  String get aiSettingsRemoveKeyTitle => '删除 API 密钥？';

  @override
  String aiSettingsRemoveKeyBody(String provider) {
    return '在添加其他密钥之前，你将无法与 $provider 聊天。';
  }

  @override
  String get aiSettingsRemoveKey => '删除密钥';

  @override
  String get aiSettingsTestConnection => '测试连接';

  @override
  String get aiSettingsSharedKeyAvailable => '同步服务器提供共享密钥';

  @override
  String get aiSettingsHintReplaceKey => '输入新密钥以替换';

  @override
  String get aiSettingsHintOverrideSharedKey => '输入你自己的密钥以替代共享密钥';

  @override
  String aiSettingsSharedKeyExplanation(String provider) {
    return '你的同步服务器管理员已配置共享的 $provider 密钥，因此你无需自行配置。聊天会通过同步服务器转发，密钥仅保存在服务器上，从不发送到本设备。如需绕过服务器直接连接 $provider，请在上方输入你自己的密钥。';
  }

  @override
  String aiSettingsLocalKeyExplanation(String provider) {
    return '仅保存在本设备上，静态加密。聊天时直接发送至 $provider，从不发送到任何 luma 服务器。';
  }

  @override
  String get assistantNeedsAccountTitle => '创建账户以继续';

  @override
  String get assistantNeedsAccountBody =>
      '在与助手聊天之前，请设置一个 luma 账户——只需邮箱和密码，无需服务器。';

  @override
  String get assistantSetUpAccount => '设置账户';

  @override
  String get assistantRenameTitle => '重命名对话';

  @override
  String assistantDeleteTitle(String title) {
    return '删除“$title”？';
  }

  @override
  String get assistantDeleteBody => '这将删除该对话及其所有消息。';

  @override
  String get assistantModelUnused => '未使用';

  @override
  String assistantModelMessageCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 条消息',
    );
    return '$_temp0';
  }

  @override
  String get assistantModelUsageStandard => '标准用量（1×）';

  @override
  String assistantModelUsageWeighted(String weight, String base) {
    return '用量是 $base 的 $weight 倍';
  }

  @override
  String get assistantModelUsageAuto => '用量取决于它所选的模型';

  @override
  String get assistantModelUsageLocal => '免费：在本设备上运行，不消耗 Luma 用量';

  @override
  String get assistantModelUsageApi => '由你自己的 API 密钥计费，不消耗 Luma 用量';

  @override
  String get assistantModelBestAuto => '为每条消息选择模型：简单问题用最便宜的，写作、代码和分析用更强的。';

  @override
  String get assistantModelBestNormal => '适合快速提问、闲聊和简短回答。';

  @override
  String get assistantModelBestSmarter => '适合讲解、改写、总结和日常写作。';

  @override
  String get assistantModelBestSmartest => '适合代码、数学、分析和难题。回答前会思考更久。';

  @override
  String assistantPromoTokensLeft(String tokens) {
    return '剩余 $tokens';
  }

  @override
  String assistantPromoUsage(String tokens) {
    return '限时：剩余 $tokens 个 token';
  }

  @override
  String assistantPromoBest(String date) {
    return '可用至 $date。使用独立的 token，不占用你的 Luma 用量限额。';
  }

  @override
  String get assistantPromoUsedUp => '已用完';

  @override
  String get assistantPromoArrivedTitle => '一颗流星降临了';

  @override
  String assistantPromoArrivedBody(String name) {
    return '$name 限时开放';
  }

  @override
  String get assistantModelBestLocal => '适合私密聊天和离线使用。比云端模型小，可能会弄错事实。';

  @override
  String get assistantModelsHeader => '模型';

  @override
  String get assistantApiKeyHeader => 'API 密钥';

  @override
  String get assistantWouldntWakeUp => '助手无法启动';

  @override
  String get assistantDownloadTitle => '下载 Luma 助手';

  @override
  String get assistantDownloadUnsupported => '此平台不支持设备端模型。';

  @override
  String assistantDownloadingModel(String model, String size) {
    return '正在下载 $model（$size）…';
  }

  @override
  String assistantDownloadPrompt(String model, String size) {
    return '下载 $model（$size）即可开始聊天。它在本设备上运行。';
  }

  @override
  String get assistantChooseAnotherModel => '请从下方的选择器中选择其他模型。';

  @override
  String get assistantDownloadingModelShort => '正在下载模型…';

  @override
  String get assistantDownloadModel => '下载模型';

  @override
  String assistantDownloadFailed(String error) {
    return '下载失败：$error';
  }

  @override
  String get assistantModelUnavailableTitle => '此模型暂不可用';

  @override
  String get assistantModelUnavailableBody =>
      '请在设置中添加你自己的 API 密钥以使用此模型（仅保存在本设备上），或在下方切换到其他模型。';

  @override
  String get assistantOpenSettings => '打开设置';

  @override
  String get assistantIAddedKey => '我已添加密钥';

  @override
  String assistantNoApiKeyYet(String provider) {
    return '尚未保存 $provider API 密钥——请在设置中添加。';
  }

  @override
  String get assistantPictureNeedsAccount => '图片模式需要本设备登录已批准的 luma 账户。';

  @override
  String get assistantLocalModelNoOfficeFiles =>
      '设备上的模型太小，无法很好地创建或编辑 Word、PowerPoint 和 Excel 文件。请改用 Luma AI 或 API 模型。';

  @override
  String get assistantFileNotFinished => '模型在文件完成前停止了。请重试或选择更强的模型。';

  @override
  String get assistantResearchAgentsEmpty => '研究代理没有返回任何结果。';

  @override
  String get assistantNewConversation => '新对话';

  @override
  String get aiClientNoReply => '我想不出这个问题的回答。';

  @override
  String get aiClientTooManySteps => '我无法完成这项操作——工具步骤太多。';

  @override
  String aiClientUnreachable(String provider, String error) {
    return '无法连接到 $provider，请检查网络。\n($error)';
  }

  @override
  String aiClientNoConnection(String provider) {
    return '无法连接到 $provider，请检查网络。';
  }

  @override
  String aiClientKeyRejected(String provider) {
    return '$provider 拒绝了该 API 密钥，请在设置中检查。';
  }

  @override
  String get aiClientRateLimited => '请求过于频繁，请稍后再试。';

  @override
  String aiClientApiError(String provider, int status) {
    return '$provider 返回了错误（$status）。';
  }

  @override
  String get aiClientLumaSignIn => '请重新登录以使用 Luma AI。';

  @override
  String aiClientLumaImageFailed(int status) {
    return 'Luma AI 无法绘制该图片（$status）。';
  }

  @override
  String get aiClientLumaBrokenImage => 'Luma AI 返回了损坏的图片。';

  @override
  String aiLocalModelMissing(String model) {
    return '使用设备端模型前，请先在助手设置中下载 $model。';
  }

  @override
  String aiLocalModelFailed(String error) {
    return '设备端模型无法作答：$error';
  }

  @override
  String get chatProviderLocalName => 'Luma 助手（设备端 Qwen）';

  @override
  String get chatBubbleOpenInQrGenerator => '在二维码生成器中打开';

  @override
  String get chatCodeLanguagePlainText => '文本';

  @override
  String get assistantModelDamaged => '模型文件不完整或已损坏，请重新下载。';

  @override
  String get assistantModelDownloadInvalid => '模型下载未生成有效文件。';

  @override
  String get converterHubPickTool => '选择一个工具开始使用。';

  @override
  String get converterHubAudioTitle => '音频转换器';

  @override
  String get converterHubPictureTitle => '图片转换器';

  @override
  String get converterHubVideoTitle => '视频转换器';

  @override
  String get converterHubDownscalerTitle => '图片缩小器';

  @override
  String get converterHubDownscalerSubtitle => '按你的方式把图片变小';

  @override
  String get converterHubVideoDownscalerTitle => '视频缩小器';

  @override
  String get converterHubVideoDownscalerSubtitle => '把视频变小';

  @override
  String get converterHubImageEditorTitle => '图片编辑器';

  @override
  String get converterHubImageEditorSubtitle => '抠掉白色背景';

  @override
  String get converterHubAudioEditorTitle => '音频编辑器';

  @override
  String get converterHubAudioEditorSubtitle => '剪辑并润色你的声音';

  @override
  String get converterHubCollageTitle => '拼图制作器';

  @override
  String get converterHubCollageSubtitle => '把照片拼在一起';

  @override
  String get converterHubOtherSubtitle => 'Minecraft 世界与建筑、文件破坏与修复工具';

  @override
  String get converterBadgeAudio => '音频';

  @override
  String get converterBadgeImage => '图片';

  @override
  String get converterBadgeVideo => '视频';

  @override
  String get converterBadgeOptimize => '优化';

  @override
  String get converterBadgeEdit => '编辑';

  @override
  String get converterBadgeCreate => '创作';

  @override
  String get converterBadgeOther => '其他';

  @override
  String get converterHubBatchTitle => '批量转换';

  @override
  String get converterHubBatchSubtitle => '整个文件夹的图片、音频和视频';

  @override
  String get converterBadgeBatch => '批量';

  @override
  String get batchConvSubtitle => '一次转换多个文件';

  @override
  String get batchConvAddFiles => '添加文件';

  @override
  String get batchConvAddFolder => '添加文件夹';

  @override
  String get batchConvIncludeSubfolders => '包含子文件夹';

  @override
  String get batchConvEmptyTitle => '添加文件或整个文件夹';

  @override
  String get batchConvEmptySubtitle => '图片、音频和视频，其他文件会被跳过。';

  @override
  String get batchConvNothingAdded => '这里没有 luma 能转换的文件。';

  @override
  String batchConvFileCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个文件',
    );
    return '$_temp0';
  }

  @override
  String get batchConvClearFinished => '清除已完成';

  @override
  String get batchConvKindImage => '图片';

  @override
  String get batchConvKindAudio => '音频';

  @override
  String get batchConvKindVideo => '视频';

  @override
  String get batchConvSaveTo => '保存到';

  @override
  String get batchConvSaveToFolder => '一个文件夹';

  @override
  String get batchConvSaveBeside => '原文件旁边';

  @override
  String get batchConvPickFolder => '选择文件夹';

  @override
  String get batchConvNoFolder => '尚未选择文件夹';

  @override
  String get batchConvKeepStructure => '保留文件夹结构';

  @override
  String get batchConvFileNames => '文件名';

  @override
  String get batchConvTokenName => '原名称';

  @override
  String get batchConvTokenNumber => '编号';

  @override
  String get batchConvTokenExt => '原扩展名';

  @override
  String get batchConvTokenDate => '日期';

  @override
  String batchConvExample(String example) {
    return '示例：$example';
  }

  @override
  String get batchConvSkipSame => '跳过已是目标格式的文件';

  @override
  String batchConvStart(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '转换 $count 个文件',
    );
    return '$_temp0';
  }

  @override
  String get batchConvStop => '完成此文件后停止';

  @override
  String get batchConvStopping => '将在此文件后停止…';

  @override
  String batchConvProgress(int done, int total) {
    return '已完成 $done/$total';
  }

  @override
  String get batchConvWaiting => '等待中';

  @override
  String get batchConvWorking => '转换中…';

  @override
  String get batchConvSkippedSame => '已是该格式';

  @override
  String get batchConvSkippedUnreadable => 'luma 无法读取此图片';

  @override
  String batchConvSummary(int converted, int skipped, int failed) {
    return '已转换 $converted · 已跳过 $skipped · 失败 $failed';
  }

  @override
  String batchConvSizeChange(String before, String after) {
    return '$before → $after';
  }

  @override
  String get batchConvOpenFolder => '打开文件夹';

  @override
  String get converterChange => '更换';

  @override
  String get converterSigPngImage => 'PNG 图片';

  @override
  String get converterSigJpegImage => 'JPEG 图片';

  @override
  String get converterSigGifImage => 'GIF 图片';

  @override
  String get converterSigBmpImage => 'BMP 图片';

  @override
  String get converterSigTiffImage => 'TIFF 图片';

  @override
  String get converterSigWebpImage => 'WebP 图片';

  @override
  String get converterSigWindowsIcon => 'Windows 图标';

  @override
  String get converterSigPhotoshopDocument => 'Photoshop 文档';

  @override
  String get converterSigAvifHeicImage => 'AVIF/HEIC 图片';

  @override
  String get converterSigPdfDocument => 'PDF 文档';

  @override
  String get converterSigRichTextDocument => '富文本文档';

  @override
  String get converterSigLegacyOfficeDocument => '旧版 Office 文档';

  @override
  String get converterSigZipArchive => 'ZIP 压缩包';

  @override
  String get converterSigEmptyZipArchive => '空 ZIP 压缩包';

  @override
  String get converterSigRarArchive => 'RAR 压缩包';

  @override
  String get converterSig7ZipArchive => '7-Zip 压缩包';

  @override
  String get converterSigGzipArchive => 'GZip 压缩包';

  @override
  String get converterSigBzip2Archive => 'BZip2 压缩包';

  @override
  String get converterSigXzArchive => 'XZ 压缩包';

  @override
  String get converterSigZstdArchive => 'Zstandard 压缩包';

  @override
  String get converterSigTarArchive => 'TAR 压缩包';

  @override
  String get converterSigWavAudio => 'WAV 音频';

  @override
  String get converterSigAviVideo => 'AVI 视频';

  @override
  String get converterSigMp3Audio => 'MP3 音频';

  @override
  String get converterSigMp4Video => 'MP4 视频';

  @override
  String get converterSigFlacAudio => 'FLAC 音频';

  @override
  String get converterSigOggMedia => 'Ogg 媒体';

  @override
  String get converterSigMatroskaVideo => 'Matroska 视频';

  @override
  String get converterSigMidiFile => 'MIDI 文件';

  @override
  String get converterSigWindowsExecutable => 'Windows 可执行文件';

  @override
  String get converterSigElfBinary => 'ELF 二进制文件';

  @override
  String get converterSigSqliteDatabase => 'SQLite 数据库';

  @override
  String get converterSigWebAssemblyModule => 'WebAssembly 模块';

  @override
  String get converterSigJavaClass => 'Java 类文件';

  @override
  String get converterSigTrueTypeFont => 'TrueType 字体';

  @override
  String get converterSigOpenTypeFont => 'OpenType 字体';

  @override
  String get converterSigWoffFont => 'WOFF 字体';

  @override
  String get converterSigWoff2Font => 'WOFF2 字体';

  @override
  String get converterSigMinecraftNbt => 'Minecraft NBT (gzip)';

  @override
  String get converterSigLumaRecipe => 'luma 恢复配方';

  @override
  String get converterDamageBitRotLabel => '位腐化';

  @override
  String get converterDamageScrambleLabel => '打乱';

  @override
  String get converterDamageShuffleLabel => '块打乱';

  @override
  String get converterDamageHeaderSmashLabel => '文件头破坏';

  @override
  String get converterDamageTruncateLabel => '截断';

  @override
  String get converterDamageJunkLabel => '注入垃圾数据';

  @override
  String get converterDamageBitRotDesc => '随机翻转零散的字节，就像故障存储设备所做的那样。';

  @override
  String get converterDamageScrambleDesc => '整个区域被异或成噪声，任何程序都无法读取。';

  @override
  String get converterDamageShuffleDesc => '文件的片段被互换位置。结构还在，但含义已丢失。';

  @override
  String get converterDamageHeaderSmashDesc => '开头的字节被抹掉，连文件类型都无法识别。';

  @override
  String get converterDamageTruncateDesc => '文件末尾被截掉，仿佛复制从未完成。';

  @override
  String get converterDamageJunkDesc => '插入随机字节，使其后的所有内容发生位移。';

  @override
  String get converterPresetLight => '轻度';

  @override
  String get converterPresetMedium => '中度';

  @override
  String get converterPresetHeavy => '重度';

  @override
  String get converterPresetTotal => '完全';

  @override
  String get converterPresetLightHint => '通常仍能打开，但部分内容显示异常。';

  @override
  String get converterPresetMediumHint => '大多数程序都会拒绝打开它。';

  @override
  String get converterPresetHeavyHint => '彻底损坏。';

  @override
  String get converterPresetTotalHint => '已没有任何可辨认的内容。';

  @override
  String converterCorruptTooSmall(int size) {
    return '该文件只有 $size 字节，太小了，无法有效地损坏。';
  }

  @override
  String get converterCorruptPickStyle => '请至少选择一种损坏方式。';

  @override
  String converterCorruptStyleSkipped(String style) {
    return '已跳过“$style”——文件太小，无法使用该方式。';
  }

  @override
  String get converterCorruptNothingApplied => '这么小的文件无法应用任何损坏方式。';

  @override
  String get converterCorruptNoRecipeRearranged =>
      '这些损坏方式只是重排和遮蔽字节，并未删除它们。没有配方就无法读取文件，但数据在技术上仍然存在。如果想真正丢失字节，请加入“文件头破坏”或“截断”。';

  @override
  String get converterCorruptNoRecipeDestroyed =>
      '未生成配方，且字节已被销毁。任何方式都无法撤销，包括 luma 本身。';

  @override
  String converterOpFlipped(int count, String range) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '翻转了 $count 个字节，范围 $range',
    );
    return '$_temp0';
  }

  @override
  String converterOpScrambled(String range) {
    return '用密钥流打乱了 $range';
  }

  @override
  String converterOpShuffled(int count, String size, String offset) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '从 $offset 开始打乱了 $count 个块，每块 $size',
    );
    return '$_temp0';
  }

  @override
  String converterOpWiped(String range) {
    return '已擦除 $range';
  }

  @override
  String converterOpCutOff(String offset) {
    return '在 $offset 处截断文件';
  }

  @override
  String converterOpInjected(String size, String offset) {
    return '在 $offset 处注入了 $size 的垃圾数据';
  }

  @override
  String converterRecipeUnknownStep(String type) {
    return '未知的损坏步骤“$type”。';
  }

  @override
  String converterRecipeMissingField(String key) {
    return '配方步骤缺少“$key”。';
  }

  @override
  String get converterRecipeNotReadable => '这不是可读取的 .lumafix 配方。';

  @override
  String get converterRecipeNotLuma => '该文件不是 luma 恢复配方。';

  @override
  String converterRecipeNewerVersion(int version) {
    return '此配方由更新版本的 luma 写入（格式 $version）。请更新应用后再使用。';
  }

  @override
  String get converterRecipeNoSteps => '配方中没有可撤销的步骤。';

  @override
  String get converterRecipeWipedUnrecorded => '此步骤清除了从未记录的字节。';

  @override
  String get converterRecipeCutUnrecorded => '此步骤截掉了从未记录的字节。';

  @override
  String get converterRecipeShorter => '文件比配方预期的要短。';

  @override
  String get converterRepairRecipeMismatch =>
      '此配方是为另一个文件编写的，而不是你打开的这个。无论如何撤销几乎肯定会得到乱码。';

  @override
  String converterRepairRecipeWrongSize(String recipeSize, String openedSize) {
    return '该配方对应的文件大小为 $recipeSize，但你打开的文件是 $openedSize。请选择匹配的文件对。';
  }

  @override
  String converterRepairLostSteps(int count) {
    return '此配方中有 $count 个步骤销毁了字节且未记录，因此无法据此还原原始文件。';
  }

  @override
  String converterRepairUndid(String step) {
    return '已撤销：$step';
  }

  @override
  String get converterRepairChecksumExact => '结果与原始校验和完全一致——这就是被损坏前的文件，逐字节相同。';

  @override
  String get converterRepairChecksumChanged => '重建的文件与损坏时记录的校验和不一致，说明之后还有其他改动。';

  @override
  String get converterRepairFormatRecipe => '已从配方还原';

  @override
  String get converterRepairEmpty => '该文件为空，没有可修复的内容。';

  @override
  String converterRepairFoundHeader(String label, String size) {
    return '在文件中 $size 处找到了 $label 的文件头，并删除了之前的所有内容。';
  }

  @override
  String converterRepairFoundStart(String label, String size) {
    return '在文件中 $size 处找到了一个 $label，并删除了之前的所有内容。';
  }

  @override
  String converterRepairHeaderGone(String ext, String label) {
    return '文件头已丢失，字节中没有任何内容表明文件类型。根据文件名 .$ext 将其视为 $label。';
  }

  @override
  String get converterRepairNoSignature =>
      '文件开头没有 luma 能识别的任何文件签名，文件名也没有提供线索。仅执行了通用检查。';

  @override
  String converterRepairExtMismatch(String ext, String label, String newExt) {
    return '文件名为 .$ext，但其字节内容是 $label。将其保存为 .$newExt 后即可重新打开。';
  }

  @override
  String converterRepairGenericOnly(String label) {
    return 'luma 识别出这是 $label，但没有针对该格式的结构修复器，因此仅执行了通用检查。';
  }

  @override
  String get converterRepairFormatUnknown => '未知格式';

  @override
  String converterRepairTrimmed(String size) {
    return '已从末尾删除 $size 的零填充，这是中断的复制留下的内容。';
  }

  @override
  String get converterRepairPaddingOnly => '去掉零填充后，只剩下填充数据。';

  @override
  String get converterRepairNothingChanged => '无需修改，结构本身已经正确。';

  @override
  String get repairBmpTooShort => 'BMP 至少需要 14 字节的文件头和 DIB 头。';

  @override
  String get repairBmpMagicRewritten => '已重写 \"BM\" 魔术字节。';

  @override
  String repairBmpSizeCorrected(int declared, int actual) {
    return '已将文件大小字段从 $declared 更正为 $actual。';
  }

  @override
  String repairBmpDibUnknown(int size) {
    return 'DIB 头大小为 $size，不是已知的 BMP 头格式。宽度、高度和位深无法恢复。';
  }

  @override
  String repairBmpDimensionsImpossible(int width, int height, int bpp) {
    return 'DIB 头记录的是 $width×$height、$bpp bpp，这不可能正确。这些数值没有其他地方可以保存。';
  }

  @override
  String repairBmpImageInfo(int width, int height, int bpp) {
    return '图像：$width×$height，$bpp bpp。';
  }

  @override
  String repairBmpOffsetRecalculated(int expected, int declared) {
    return '已将像素数据偏移量重新计算为 $expected（原为 $declared）。';
  }

  @override
  String repairBmpPadded(String size) {
    return '已用黑色补齐缺失的 $size 像素行，使图片可以打开；图片底部已丢失。';
  }

  @override
  String repairBmpTrimmed(String size) {
    return '已裁掉像素数据末尾之后的 $size 字节。';
  }

  @override
  String get repairGifTooShort => 'GIF 至少需要 13 字节的文件头，此文件不足。';

  @override
  String get repairGifSignatureRewritten => '已重写 \"GIF\" 文件签名。';

  @override
  String get repairGifVersionRestored => '已将版本标记恢复为 \"89a\"。';

  @override
  String repairGifScreenSizeBad(int width, int height) {
    return '逻辑屏幕尺寸为 $width×$height，任何解码器都不会接受。真实尺寸没有记录在其他任何地方。';
  }

  @override
  String repairGifScreenSizeInfo(int width, int height) {
    return '逻辑屏幕：$width×$height。';
  }

  @override
  String repairGifTableTruncated(String size) {
    return '全局颜色表声明为 $size，但文件在此之前就结束了。';
  }

  @override
  String repairGifJunkTrimmed(String size) {
    return '已裁掉 GIF 结束标记之后的 $size 无效数据。';
  }

  @override
  String get repairGifTrailerAppended => '已补上缺失的 0x3B 结束字节。';

  @override
  String repairJpegJunkDropped(String size) {
    return '已删除图像前面的 $size 无效数据。';
  }

  @override
  String get repairJpegTooShort => '文件太短，不可能是 JPEG。';

  @override
  String get repairJpegSoiRewritten => '已重写缺失的 FFD8 图像起始标记。';

  @override
  String repairJpegMarkerExpected(String offset, String byte) {
    return '在 $offset 处应为标记，但找到的是 $byte。';
  }

  @override
  String repairJpegSegmentPastEnd(String offset) {
    return '$offset 处的数据段超出了文件末尾。';
  }

  @override
  String get repairJpegNoSegments => '没有保留下任何可读的 JPEG 数据段——量化表和霍夫曼表已丢失，无法推测。';

  @override
  String get repairJpegNoScan => '文件从未到达图像扫描段（SOS），因此只有文件头，没有可解码的图片。';

  @override
  String get repairJpegEoiAppended => '已补上缺失的 FFD9 图像结束标记。';

  @override
  String repairJpegTrailingTrimmed(String size) {
    return '已裁掉结束标记之后的 $size 无效数据。';
  }

  @override
  String repairMp3TagTooBig(String size) {
    return 'ID3 标签声称占用 $size，但文件更小——已删除标签并保留音频。';
  }

  @override
  String repairMp3TagKept(String size) {
    return '已保留开头的 $size ID3 标签。';
  }

  @override
  String get repairMp3NoFrames => '在文件中找不到任何连续有效的 MPEG 音频帧，没有可以挽救的音频。';

  @override
  String repairMp3JunkSkipped(String size) {
    return '已跳过第一个真实音频帧之前的 $size 无效数据。';
  }

  @override
  String repairMp3DamagedStretch(String offset) {
    return '已跳过 $offset 处损坏的片段；播放时该处会出现杂音或卡顿。';
  }

  @override
  String get repairMp3FramesStop => '紧接文件头之后的音频帧就已无法读取。';

  @override
  String repairMp3FramesSurvived(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '保留了 $count 个音频帧。',
    );
    return '$_temp0';
  }

  @override
  String repairMp3CutTail(String size) {
    return '已从末尾裁掉 $size 无法播放的字节。';
  }

  @override
  String get repairMp4TooShort => '文件太短，连一个数据框都放不下。';

  @override
  String repairMp4JunkDropped(String size) {
    return '已删除 ftyp 数据框之前的 $size 无效数据。';
  }

  @override
  String get repairMp4NoFtyp => '没有 ftyp 数据框，因此无法确定具体的 MP4 类型。但仍检查了数据框结构。';

  @override
  String repairMp4UnreadableBox(String offset) {
    return '$offset 处的数据框名称无法读取——在此停止解析。';
  }

  @override
  String repairMp4BoxClamped(
    String type,
    String offset,
    String claimed,
    String available,
  ) {
    return '$offset 处的 \"$type\" 数据框声称大小为 $claimed，但之后只有 $available——已调整为实际大小。';
  }

  @override
  String repairMp4BoxesParsed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已解析 $count 个顶层数据框。',
    );
    return '$_temp0';
  }

  @override
  String repairMp4MoovMisplaced(String offset) {
    return '$offset 处存在 moov 数据框，但数据框链从未指向它。部分播放器仍能通过扫描找到它。';
  }

  @override
  String get repairMp4NoMoov =>
      '没有 moov 数据框。该数据框是文件中所有视频和音频采样的索引，没有它就无法播放媒体数据。要恢复它需要同一设备录制的完好文件。';

  @override
  String get repairMp4NoMdat => '未找到 mdat 数据框，可能已没有任何媒体数据。';

  @override
  String get repairMp4ClampExplain => '限制数据框大小可以防止读取器越过文件末尾，但无法找回已丢失的内容。';

  @override
  String repairMp4TailTrimmed(String size) {
    return '已裁掉 $size 无法读取的末尾数据。';
  }

  @override
  String repairMp4TrailingTrimmed(String size) {
    return '已裁掉末尾的 $size 无效数据。';
  }

  @override
  String get repairPdfHeaderAdded => '已重写缺失的 \"%PDF-1.7\" 文件头。';

  @override
  String repairPdfJunkDropped(String size) {
    return '已删除 PDF 文件头之前的 $size 无效数据。';
  }

  @override
  String get repairPdfNoObjects => '完全找不到 PDF 对象，没有可供建立索引的文档结构。';

  @override
  String repairPdfObjectsIntact(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '找到 $count 个仍然完好的对象。',
    );
    return '$_temp0';
  }

  @override
  String get repairPdfEncrypted => '文档已加密。索引可以重建，但阅读器仍会要求输入当初设置的密码。';

  @override
  String get repairPdfNoCatalog =>
      '没有保留下文档目录（/Type /Catalog），因此没有任何东西指向页面树。阅读器能打开文件，但找不到任何页面。';

  @override
  String repairPdfCatalogFound(int root) {
    return '文档目录为对象 $root。';
  }

  @override
  String repairPdfFreeSlots(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '有 $count 个对象位置为空，已标记为空闲。其中原有的内容已丢失。',
    );
    return '$_temp0';
  }

  @override
  String get repairPdfXrefRebuilt => '已重建交叉引用表，并追加了新的尾部信息。';

  @override
  String get repairPdfXrefFromScratch => '从零构建了交叉引用表和尾部信息——文件中两者都没有。';

  @override
  String get repairPngTooShort => '文件太短，根本不可能是 PNG。';

  @override
  String get repairPngSignatureRewritten => '已重写 8 字节的 PNG 文件签名。';

  @override
  String repairPngUnreadableChunk(String offset) {
    return '$offset 处的数据块名称无法读取——在此停止解析。';
  }

  @override
  String repairPngChunkPastEnd(String type, String offset, int length) {
    return '$offset 处的 \"$type\" 数据块声称有 $length 字节，但文件先结束了。';
  }

  @override
  String get repairPngNoIhdr => '没有保留下 IHDR 文件头数据块，因此图像尺寸和颜色类型已丢失，无法重建。';

  @override
  String repairPngCrcRecomputed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已重新计算 $count 个错误的数据块校验和——其中的像素数据可能仍有误，但阅读器不会再直接拒绝该文件。',
    );
    return '$_temp0';
  }

  @override
  String repairPngCutAtLastChunk(String size) {
    return '已在最后一个可解析的数据块处截断文件，并丢弃了 $size 不可用的末尾数据。';
  }

  @override
  String repairPngJunkAfterIend(String size) {
    return '已裁掉 IEND 之后的 $size 无效数据。';
  }

  @override
  String get repairPngNoChunks => '文件中已没有任何数据块。';

  @override
  String get repairPngIendAppended => '已补上缺失的 IEND 结束数据块。';

  @override
  String get repairRiffTooShort => 'RIFF 文件至少需要 12 字节的文件头，此文件不足。';

  @override
  String get repairRiffMagicRewritten => '已重写 \"RIFF\" 魔术字节。';

  @override
  String get repairRiffUnreadableForm =>
      'RIFF 格式类型无法读取，且没有保留任何已知的数据块名称，无法判断此文件原本的类型。';

  @override
  String repairRiffFormRestored(String form) {
    return '已将格式类型恢复为 \"$form\"。';
  }

  @override
  String repairRiffLengthCorrected(int declared, int actual) {
    return '已将 RIFF 长度字段从 $declared 更正为 $actual。';
  }

  @override
  String repairRiffUnreadableChunk(String offset) {
    return '$offset 处的数据块名称无法读取——在此停止。';
  }

  @override
  String repairRiffChunkClamped(String id, String claimed, String available) {
    return '\"$id\" 数据块声称大小为 $claimed，但实际只有 $available——已缩短以匹配。';
  }

  @override
  String get repairRiffNoFmt => '\"fmt \" 数据块已丢失，因此采样率、声道数和位深未知，无法仅凭采样数据推断。';

  @override
  String repairRiffTrailingTrimmed(String size) {
    return '已裁掉最后一个有效数据块之后的 $size 字节。';
  }

  @override
  String repairZipSkipped(String size, String offset) {
    return '已跳过 $offset 处条目之前的 $size 无法读取的字节。';
  }

  @override
  String get repairZipNoEntries => '未找到任何可恢复的条目——所有本地文件头都已丢失，无法据此重建压缩包。';

  @override
  String repairZipDamagedEntries(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '有 $count 个条目损坏严重，无法使用，已从重建的压缩包中去除。',
    );
    return '$_temp0';
  }

  @override
  String repairZipCentralRebuilt(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已根据 $count 个本地文件头重建缺失的中央目录。',
    );
    return '$_temp0';
  }

  @override
  String repairZipCentralRewritten(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已围绕 $count 个恢复的条目重写中央目录和压缩包结束记录。',
    );
    return '$_temp0';
  }

  @override
  String repairZipUndecompressable(String name) {
    return '\"$name\" 完全无法解压，已丢弃。';
  }

  @override
  String repairZipUnsupportedMethod(String name, int method) {
    return '\"$name\" 使用的压缩方法 $method 是 luma 无法解压的。该条目已原样保留。';
  }

  @override
  String repairZipChecksumMismatch(String name) {
    return '\"$name\" 与其校验和不匹配——内容已损坏，但仍保留该条目，方便你查看剩余内容。';
  }

  @override
  String repairZipOfficeComplete(String ext) {
    return '.$ext 所需的所有组成部分都已存在，应该可以打开。';
  }

  @override
  String repairZipOfficeMissing(String ext, String missing) {
    return '.$ext 仍缺少 $missing。这些部分承载着文档本身，无法重新生成。';
  }

  @override
  String get converterSaveDialogTitle => '保存转换后的图片';

  @override
  String converterSaved(String path) {
    return '已保存到 $path';
  }

  @override
  String converterReplacedOriginal(String path) {
    return '已替换原文件：$path';
  }

  @override
  String converterDownloaded(String name) {
    return '已下载 $name';
  }

  @override
  String get converterSaveUnsupported => '此平台不支持保存文件。';

  @override
  String get converterReplaceUnsupported => '此平台不支持替换文件。';

  @override
  String get converterReplaceUnsupportedWeb => '网页版不支持替换文件。';

  @override
  String get downscalerCouldNotRead => '无法读取此图片。';

  @override
  String get converterImageCouldNotRead => '无法读取此图片——它可能已损坏或不受支持。';

  @override
  String get ffmpegInstallDesktopOnly =>
      '自动安装仅适用于 Windows。请手动将 ffmpeg 添加到 PATH。';

  @override
  String ffmpegDownloadFailed(int status) {
    return '下载失败（HTTP $status）。请检查网络连接后重试。';
  }

  @override
  String get ffmpegArchiveMissingExe => '下载的压缩包中没有 ffmpeg.exe。';

  @override
  String ffmpegInstallFailed(String error) {
    return '安装失败：$error';
  }

  @override
  String get ffmpegInstalledNotStarted => '已安装，但 ffmpeg 仍无法启动。';

  @override
  String get ffmpegStillNotFound => '仍未找到。';

  @override
  String get ffmpegNotFound =>
      '未找到 ffmpeg。请将 ffmpeg(.exe) 放在应用旁边或系统 PATH 中，然后重试。';

  @override
  String get ffmpegNotFoundShort => '未找到 ffmpeg。';

  @override
  String ffmpegFailedExitCode(int code) {
    return 'ffmpeg 失败（退出代码 $code）。';
  }

  @override
  String ffmpegFailedWithDetail(String detail) {
    return 'ffmpeg 失败：$detail';
  }

  @override
  String get ffmpegStubDesktopOnly => '只有桌面版应用可以安装 ffmpeg。';

  @override
  String get ffmpegAudioVideoDesktopOnly => '只有桌面版应用支持音频和视频转换。';

  @override
  String get ffmpegVideoDesktopOnly => '只有桌面版应用支持视频转换。';

  @override
  String get ffmpegSetupTitle => '需要 ffmpeg';

  @override
  String get ffmpegSetupBodyInstall => '音频和视频工具需要 ffmpeg。安装一次后，luma 会持续使用它。';

  @override
  String get ffmpegSetupBodyManual =>
      '音频和视频工具需要 PATH 中有 ffmpeg。自动安装仅适用于 Windows。';

  @override
  String get ffmpegSetupPreparing => '正在准备…';

  @override
  String ffmpegSetupDownloading(String percent) {
    return '正在下载 ffmpeg… $percent%';
  }

  @override
  String get ffmpegSetupInstall => '安装 ffmpeg';

  @override
  String get ffmpegSetupChecking => '正在检查…';

  @override
  String get ffmpegSetupRecheck => '重新检查';

  @override
  String get converterSaveCancelled => '已取消保存。';

  @override
  String get schematicLitematicNoRegions => '此 .litematic 文件不包含任何区域。';

  @override
  String get schematicLitematicNoReadableRegions =>
      '无法读取此 .litematic 文件中的任何区域。';

  @override
  String schematicLitematicMergedRegions(int count, String size) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个区域',
    );
    return '源文件包含 $_temp0，已合并为一个 $size 的区域框。';
  }

  @override
  String get schematicLitematicConvertedName => '由 luma 转换';

  @override
  String get schematicLitematicMainRegion => '主区域';

  @override
  String get schematicMceditMissingSize =>
      '此 .schematic 文件缺少 Width/Height/Length 标签。';

  @override
  String get schematicMceditNoBlocks => '此 .schematic 文件没有 Blocks 数组。';

  @override
  String schematicMceditUnmappedIds(int count, String list) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个旧方块 ID 没有现代对应项，已变为空气（ID $list）。',
    );
    return '$_temp0';
  }

  @override
  String get schematicAxiomEntities => '此蓝图中的实体不会被保留。';

  @override
  String get schematicMceditTileEntities => '方块实体内容（箱子物品、告示牌文字）不会被保留。';

  @override
  String schematicMceditUnmappedTypes(int count, String list) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 种方块在 Minecraft 1.13 之前并不存在，已变为石头（$list）。',
    );
    return '$_temp0';
  }

  @override
  String schematicMceditInexactStates(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个方块状态保留了正确的方块，但丢失了朝向或变体。',
    );
    return '$_temp0';
  }

  @override
  String get schematicMcstructureNoSize => '此 .mcstructure 文件没有 size 标签。';

  @override
  String get schematicMcstructureNoIndices => '此 .mcstructure 文件没有方块索引。';

  @override
  String get schematicMcstructureNoPalette => '此 .mcstructure 文件没有方块调色板。';

  @override
  String get schematicBedrockApproximate => '基岩版和 Java 版的方块定义并不相同，因此此转换为近似转换。';

  @override
  String schematicBedrockReadApproximate(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个调色板条目包含 Java 版没有对应的属性。',
    );
    return '$_temp0';
  }

  @override
  String schematicBedrockWriteApproximate(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个调色板条目丢失了基岩版没有对应的属性。',
    );
    return '$_temp0';
  }

  @override
  String schematicMcstructureTooLarge(String size) {
    return '此建筑的大小为 $size。基岩版结构会把每个位置保存在两个索引列表中，因此这么大的结构会无法使用，而且基岩版每边只加载 64 个方块。请改为转换为 .litematic 或 .schem。';
  }

  @override
  String get schematicMcstructureSplitNeeded =>
      '基岩版结构方块每次最多加载 64×64×64，因此此建筑需要在游戏中拆分。';

  @override
  String get schematicFormatSpongeDescription => 'Sponge 结构文件（WorldEdit）';

  @override
  String get schematicFormatMceditDescription => 'MCEdit 旧版';

  @override
  String get schematicFormatStructureDescription => '原版结构方块';

  @override
  String get schematicFormatMcstructureDescription => '基岩版结构';

  @override
  String get schematicEmptyArea => '此文件声明的区域为空，因此没有可转换的内容。';

  @override
  String schematicVolumeTooLarge(
    int width,
    int height,
    int length,
    int millions,
  ) {
    return '此建筑为 $width×$height×$length，超过了转换器内存可容纳的 $millions 百万个方块。';
  }

  @override
  String get schematicPaletteTooLarge => '此建筑使用了超过 65535 种不同的方块状态，超出了转换器的处理上限。';

  @override
  String get schematicNotRecognised =>
      'luma 无法识别此文件，它不是 Minecraft 的结构文件、结构方块文件或 litematic 文件。';

  @override
  String get schematicLegacyPaletteLoss => '旧格式没有调色板，因此方块变体较多的建筑在这里会丢失最多的细节。';

  @override
  String get schematicSpongeMissingSize =>
      '此 .schem 文件缺少 Width/Height/Length 标签。';

  @override
  String get schematicSpongeV3NoBlocks => '此 3 版 .schem 文件没有 Blocks 标签。';

  @override
  String get schematicSpongeNoPalette => '此 .schem 文件没有方块调色板或方块数据。';

  @override
  String get schematicSpongeTruncatedValue => '方块数据在一个数值的中间结束。';

  @override
  String get schematicSpongeCorrupt => '方块数据已损坏。';

  @override
  String schematicSpongeShortBlocks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个方块',
    );
    return '方块数据比声明的尺寸少 $_temp0，其余部分已用空气填充。';
  }

  @override
  String get schematicStructureNoSize => '此 .nbt 文件没有 size 标签，因此不是结构文件。';

  @override
  String get schematicStructureNoPalette => '此结构文件没有调色板。';

  @override
  String schematicStructureOutOfBounds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个方块',
    );
    return '$_temp0位于声明的尺寸之外，已被跳过。';
  }

  @override
  String schematicStructureTooLarge(
    int width,
    int height,
    int length,
    int limit,
  ) {
    return '此建筑为 $width×$height×$length。原版结构文件会逐个保存每个位置，因此这么大的文件将无法使用，而且结构方块每边只能加载 $limit 个方块。请改为转换为 .litematic 或 .schem。';
  }

  @override
  String schematicStructureTooLong(
    int width,
    int height,
    int length,
    int limit,
  ) {
    return '此建筑为 $width×$height×$length，超过了结构方块可加载的 $limit 个方块上限，需要在游戏中拆分。';
  }

  @override
  String get schematicNbtNotCompoundRoot => 'NBT 根节点不是复合标签。';

  @override
  String get schematicNbtNotNbt => '这看起来不是 NBT 文件：根节点不是复合标签。';

  @override
  String schematicNbtUnknownTag(int type, int position) {
    return '第 $position 字节处的 NBT 标签类型 $type 未知。';
  }

  @override
  String schematicNbtTruncated(int length, int position) {
    return '文件已截断或不是有效的 NBT（第 $position 字节处长度 $length 不正确）。';
  }

  @override
  String get textureNoInstallation => '在此设备上未找到 Minecraft 安装。';

  @override
  String get textureFileNoBlockTextures => '该文件中没有方块材质。';

  @override
  String textureCouldNotRead(String error) {
    return '无法读取方块材质：$error';
  }

  @override
  String textureCouldNotDownload(String error) {
    return '无法下载方块材质：$error';
  }

  @override
  String get textureNeedsFilesystem => '方块材质需要从文件系统中读取。';

  @override
  String get textureDownloadUnsupported => '方块材质只能在桌面端和 Android 上下载。';

  @override
  String get textureMojangBadVersionId => 'Mojang 返回了无效的版本号。';

  @override
  String get textureCouldNotReachMojang => '无法连接 Mojang。请检查网络连接后重试。';

  @override
  String textureManifestStatus(int code) {
    return 'Mojang 为版本清单返回了 $code。';
  }

  @override
  String textureClientStatus(int code) {
    return 'Mojang 为客户端下载返回了 $code。';
  }

  @override
  String get textureManifestNoRelease => 'Mojang 的版本清单中没有指定当前正式版。';

  @override
  String get textureManifestMalformed => 'Mojang 的版本清单格式不正确。';

  @override
  String textureManifestNoEntry(String version) {
    return 'Mojang 的清单中没有 $version 的条目。';
  }

  @override
  String textureVersionNoClient(String version) {
    return '版本 $version 没有客户端下载文件。';
  }

  @override
  String get textureDownloadFailed => '无法下载材质。请检查网络连接后重试。';

  @override
  String textureDownloadEndedEarly(int received, int expected) {
    return '下载提前结束：已接收 $received / $expected 字节。';
  }

  @override
  String get textureChecksumMismatch => '下载的文件与 Mojang 的校验值不符。';

  @override
  String get textureStageAskingVersion => '正在向 Mojang 查询当前版本…';

  @override
  String get textureStageUsingCopy => '正在使用已下载的副本。';

  @override
  String textureStageDownloading(String version) {
    return '正在下载 Minecraft $version…';
  }

  @override
  String get textureStageVerifying => '正在校验下载文件…';

  @override
  String get textureStageReading => '正在读取方块材质…';

  @override
  String get audioEditorTitle => '音频编辑器';

  @override
  String get audioEditorSubtitle => '导出前剪辑、均衡和预览音频';

  @override
  String get audioEditorPickPrompt => '点击选择音频';

  @override
  String get audioEditorEditAnother => '再编辑一个';

  @override
  String get audioEditorReadingWaveform => '正在读取音频并生成波形…';

  @override
  String get audioEditorNoFilePath => '无法读取文件路径，编辑需要桌面版应用。';

  @override
  String get audioEditorCannotRead => '无法读取此音频文件。';

  @override
  String audioEditorLoadFailed(String error) {
    return '无法加载此文件：$error';
  }

  @override
  String get audioEditorEverythingCut => '全部内容已被剪掉，请先移除一个剪切段。';

  @override
  String get audioEditorPreviewDesktopOnly => '预览播放仅在桌面版应用中可用。';

  @override
  String audioEditorPreviewFailed(String error) {
    return '无法播放预览：$error';
  }

  @override
  String audioEditorSaveFailed(String error) {
    return '无法保存：$error';
  }

  @override
  String get audioEditorCutTitle => '剪切与修剪';

  @override
  String get audioEditorCutSubtitle => '在波形上拖动以选择范围，然后剪掉它或只保留所选部分。';

  @override
  String audioEditorSelectionRange(String start, String end) {
    return '选区  $start – $end';
  }

  @override
  String audioEditorOutputOfTotal(String output, String total) {
    return '输出 $output / 共 $total';
  }

  @override
  String get audioEditorCutSelection => '剪掉所选部分';

  @override
  String get audioEditorKeepSelection => '只保留所选部分';

  @override
  String get audioEditorClearCuts => '清除所有剪切';

  @override
  String get audioEditorEqualizerTitle => '均衡器';

  @override
  String get audioEditorEqualizerSubtitle => '每个频段可提升或降低最多 12 dB。';

  @override
  String get audioEditorReset => '重置';

  @override
  String get audioEditorPresetFlat => '平直';

  @override
  String get audioEditorPresetBassBoost => '增强低音';

  @override
  String get audioEditorPresetVocal => '人声';

  @override
  String get audioEditorPresetTreble => '高音';

  @override
  String get audioEditorEffectsTitle => '效果';

  @override
  String get audioEditorVolume => '音量';

  @override
  String get audioEditorSpeed => '速度';

  @override
  String get audioEditorFadeIn => '淡入';

  @override
  String get audioEditorFadeOut => '淡出';

  @override
  String get audioEditorPreviewRenderHint => '渲染你的编辑，然后播放结果。';

  @override
  String get audioEditorPreviewExactHint => '听到的就是将导出的内容。';

  @override
  String get audioEditorMakeEditToExport => '先在上方做一处编辑，才能导出。';

  @override
  String get audioEditorGenerateSave => '生成并保存';

  @override
  String get collageMakerTitle => '拼图制作';

  @override
  String get collageMakerSubtitle => '使用模板制作照片拼图';

  @override
  String get collageMakerImportPrompt => '导入照片即可开始';

  @override
  String get collageMakerImportedPhotos => '已导入的照片';

  @override
  String collageMakerPhotoCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 张照片',
    );
    return '$_temp0';
  }

  @override
  String get collageMakerChooseLayout => '选择布局';

  @override
  String get collageMakerNewShape => '新建形状';

  @override
  String get collageMakerCanvas => '画布';

  @override
  String collageMakerSlotsFilled(int slots, int filled) {
    return '$slots 个位置 · 已填 $filled 个';
  }

  @override
  String get collageMakerDropHere => '放到这里';

  @override
  String get collageMakerDragPhoto => '拖入照片';

  @override
  String get collageMakerSettings => '设置';

  @override
  String get collageMakerAspectRatio => '宽高比';

  @override
  String get collageMakerBackground => '背景';

  @override
  String get collageMakerGap => '间距';

  @override
  String get collageMakerRadius => '圆角';

  @override
  String get collageMakerBgWhite => '白色';

  @override
  String get collageMakerBgBlack => '黑色';

  @override
  String get collageMakerBgTransparent => '透明';

  @override
  String get collageMakerBgDark => '深色';

  @override
  String get collageMakerTplTwoHorizontal => '左右二分';

  @override
  String get collageMakerTplTwoVertical => '上下二分';

  @override
  String get collageMakerTplThreeColumn => '三列';

  @override
  String get collageMakerTplTwoByTwo => '2×2 网格';

  @override
  String get collageMakerTplLShape => 'L 形';

  @override
  String get collageMakerTplHeroStrip => '主图 + 条带';

  @override
  String get collageMakerTplThreeByThree => '3×3 网格';

  @override
  String get collageMakerTplMosaic => '马赛克';

  @override
  String get collageMakerTplPanorama => '全景';

  @override
  String get collageMakerTplCross => '十字';

  @override
  String get collageMakerTplThreeRow => '三行';

  @override
  String get collageMakerTplFourColumn => '四列';

  @override
  String get collageMakerTplRightLShape => '右 L 形';

  @override
  String get collageMakerTplStripHero => '条带 + 主图';

  @override
  String get collageMakerTplSidebar => '侧栏';

  @override
  String get collageMakerTplFilmstrip => '胶片条';

  @override
  String get collageMakerTplFrame => '相框';

  @override
  String get collageMakerTplWindowpane => '窗格';

  @override
  String get collageMakerTplCascade => '层叠';

  @override
  String get collageMakerDownloadPng => '下载 PNG';

  @override
  String get collageMakerExportPng => '导出 PNG';

  @override
  String get collageMakerReset => '重置';

  @override
  String get collageMakerNewCollage => '新拼图';

  @override
  String collageMakerExportFailed(String error) {
    return '导出失败：$error';
  }

  @override
  String get collageShapeTitle => '设计你的布局';

  @override
  String get collageShapeSubtitle => '添加、拖动和调整框架，打造你自己的形状';

  @override
  String get collageShapeLayout => '布局';

  @override
  String collageShapeFrameCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个框架',
    );
    return '$_temp0';
  }

  @override
  String get collageShapeName => '名称';

  @override
  String get collageShapeNameHint => '例如：我的布局';

  @override
  String get collageShapeSave => '保存形状';

  @override
  String get collageShapeAddFrame => '添加框架';

  @override
  String get collageShapeSplitHorizontal => '水平拆分 ↔';

  @override
  String get collageShapeSplitVertical => '垂直拆分 ↕';

  @override
  String get collageShapeDelete => '删除';

  @override
  String get collageShapeClearAll => '全部清除';

  @override
  String get collageShapeSnap => '对齐网格';

  @override
  String get collageShapeEmptyHint => '点击“添加框架”开始制作你的形状';

  @override
  String get downscalerTitle => '图片缩小工具';

  @override
  String get downscalerSubtitle => '通过可叠加的优化减小图片文件大小';

  @override
  String get downscalerPickPrompt => '点击选择图片';

  @override
  String get downscalerPickFormats => 'PNG 或 JPEG';

  @override
  String get downscalerOptimizeAnother => '再优化一张';

  @override
  String get downscalerReadFailed => '无法读取所选文件。';

  @override
  String get downscalerDecodeFailed => '无法读取此图片，它可能已损坏或不受支持。';

  @override
  String downscalerEstimateFailed(String error) {
    return '无法估算大小：$error';
  }

  @override
  String get downscalerOptimizations => '优化项';

  @override
  String get downscalerOptimizationsHint => '可任意组合。悬停查看详情；标签显示每项单独节省的大小。';

  @override
  String get downscalerScale => '缩放';

  @override
  String get downscalerColors => '颜色';

  @override
  String get downscalerDithering => '抖动';

  @override
  String get downscalerDepth => '位深';

  @override
  String get downscalerBits32 => '32 位';

  @override
  String get downscalerBits16 => '16 位';

  @override
  String get downscalerBits8 => '8 位';

  @override
  String get downscalerOriginal => '原始';

  @override
  String downscalerEstimated(String format) {
    return '预估（$format）';
  }

  @override
  String downscalerSavesPercent(String percent, String size) {
    return '节省 $percent%（$size）';
  }

  @override
  String downscalerLargerPercent(String percent) {
    return '比原始文件大 $percent%';
  }

  @override
  String get downscalerOptimizeDownload => '优化并下载';

  @override
  String get downscalerOptimizeSave => '优化并保存';

  @override
  String get downscalerOptimizeReplace => '优化并替换原文件';

  @override
  String get downscalerSelectOne => '请至少选择一项优化';

  @override
  String get downscalerResizeTitle => '调整分辨率';

  @override
  String get downscalerResizeDesc => '缩小像素尺寸。像素越少，通常节省的空间越多。';

  @override
  String get downscalerColorDepthTitle => '降低色深';

  @override
  String get downscalerColorDepthDesc => '将图片映射到小型调色板（例如 64 或 16 色）。适合扁平图形和截图。';

  @override
  String get downscalerBitDepthTitle => '降低位深度';

  @override
  String get downscalerBitDepthDesc =>
      '每个颜色通道保留更少位数（32 → 16 → 8 位）。可能略有色带，但压缩效果好得多。';

  @override
  String get downscalerStripMetadataTitle => '去除元数据';

  @override
  String get downscalerStripMetadataDesc => '移除内嵌的 ICC 配置文件、EXIF 和文本块。视觉上没有变化。';

  @override
  String get downscalerRemoveAlphaTitle => '移除 Alpha 通道';

  @override
  String get downscalerRemoveAlphaDesc => '去掉透明通道。仅当图片完全不透明时可用，因此无损。';

  @override
  String get downscalerRemoveAlphaDisabled => '不可用：此图片没有 Alpha 通道，或使用了真正的透明效果。';

  @override
  String get downscalerTrimTitle => '裁剪透明边框';

  @override
  String get downscalerTrimDesc => '裁掉图片周围完全透明的边缘。';

  @override
  String get downscalerTrimDisabled => '不可用：没有可裁剪的透明边框。';

  @override
  String get downscalerPngRecompressTitle => 'PNG 无损重新压缩';

  @override
  String get downscalerPngRecompressDesc => '以最高压缩率重新编码 PNG。安全，视觉上没有变化。';

  @override
  String get downscalerToWebpTitle => '转换为 WebP';

  @override
  String get downscalerToWebpDesc => '将结果编码为 WebP，通常比 PNG 小得多。';

  @override
  String get downscalerToWebpDisabled => '不可用：WebP 需要 ffmpeg（仅桌面版应用）。';

  @override
  String get convFileReadFailed => '无法读取所选文件。';

  @override
  String get convTapToPickFile => '点击选择文件';

  @override
  String get convOtherSubtitle => '无法归类的杂项工具';

  @override
  String get convOtherMinecraftWorld => 'Minecraft 世界转换器';

  @override
  String get convOtherMinecraftWorldSub => 'Java ↔ Bedrock · 版本、实体、玩家与统计';

  @override
  String get convOtherMinecraftSchematics => 'Minecraft 结构文件';

  @override
  String get convOtherBadgeDamage => '损坏';

  @override
  String get convOtherBadgeRepair => '修复';

  @override
  String get convOtherCorruptor => '文件损坏器';

  @override
  String get convOtherCorruptorSub => '故意损坏文件——之后可修复，也可不修';

  @override
  String get convOtherFixer => '文件修复器';

  @override
  String get convOtherFixerSub => '恢复文件，或修补损坏的文件';

  @override
  String get convOtherFooter =>
      '原理图工具可将五种方块格式中的任意一种转换为其他任一格式，并在保存前以 3D 形式展示建筑。损坏器与修复器是一对：使用配方损坏文件后，修复器可逐字节还原原文件；也可以把修复器指向任意损坏的文件，它会尽量重建其结构。';

  @override
  String get convCorruptorSubtitle => '故意损坏文件，并保留可撤销它的密钥';

  @override
  String get convCorruptPickSubtitle => '任意文件——原文件永远不会被修改';

  @override
  String get convCorruptDamageLabel => '损坏方式';

  @override
  String get convCorruptPickMany => '可多选';

  @override
  String get convCorruptHowHard => '损坏程度';

  @override
  String convCorruptSeed(String seed) {
    return '种子 $seed';
  }

  @override
  String get convCorruptNewSeed => '新种子';

  @override
  String get convCorruptButton => '损坏文件';

  @override
  String get convCorruptNoRecipeWarning => '不会写入恢复配方。任何人（包括 luma）都无法撤销此操作。';

  @override
  String get convCorruptSaveCorrupted => '保存损坏的文件';

  @override
  String get convCorruptDownloadCorrupted => '下载损坏的文件';

  @override
  String get convCorruptKeepRecipe => '请妥善保管配方，它是唯一能撤销此操作的东西。';

  @override
  String get convCorruptSaveRecipe => '保存 .lumafix 配方';

  @override
  String get convCorruptDownloadRecipe => '下载 .lumafix 配方';

  @override
  String get convCorruptAnother => '再损坏一个文件';

  @override
  String get convCorruptRecoverable => '可恢复';

  @override
  String get convCorruptPermanent => '不可恢复';

  @override
  String get convCorruptRecipeTitle => '写入恢复配方';

  @override
  String get convCorruptRecipeOn => '.lumafix 文件会记录每一处修改，修复器因此可以精确还原原文件。';

  @override
  String get convCorruptRecipeOff => '不记录任何内容，损坏将不可逆。';

  @override
  String convCorruptUnexpectedError(String error) {
    return '损坏该文件时出错：$error';
  }

  @override
  String get convFixPickTitle => '点击选择损坏的文件';

  @override
  String get convFixPickSubtitle => '图片 · 压缩包 · 文档 · 音频 · 视频';

  @override
  String get convFixerSubtitle => '撤销损坏器的操作，或修补损坏的文件';

  @override
  String get convFixRecipeReadFailed => '无法读取配方。';

  @override
  String convFixUnexpectedError(String error) {
    return '修复该文件时出错：$error';
  }

  @override
  String get convFixBestEffort => '尽力修复';

  @override
  String get convFixExactRestore => '根据配方精确还原';

  @override
  String get convFixNoRecipeBody =>
      '未加载配方，因此 luma 会判断文件类型并尽量重建其结构。文件头、校验和与索引可以恢复；被覆盖的字节则无法恢复。';

  @override
  String convFixRecipeInfo(String age, String name, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 步',
    );
    return '记录于$age，针对“$name”，共 $_temp0。原文件可逐字节还原。';
  }

  @override
  String get convFixAgeJustNow => '刚刚';

  @override
  String convFixAgeMinutes(int count) {
    return '$count 分钟前';
  }

  @override
  String convFixAgeHours(int count) {
    return '$count 小时前';
  }

  @override
  String convFixAgeDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 天前',
    );
    return '$_temp0';
  }

  @override
  String get convFixLoadRecipe => '加载 .lumafix 配方';

  @override
  String get convFixAnalyseRepair => '分析并修复';

  @override
  String get convFixRestoreOriginal => '还原原文件';

  @override
  String get convFixDownloadRepaired => '下载修复后的文件';

  @override
  String get convFixSaveRepaired => '保存修复后的文件';

  @override
  String get convFixAnother => '再修复一个';

  @override
  String get convFixRestoredExactly => '已完全还原';

  @override
  String convFixRepairsApplied(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已应用 $count 处修复',
    );
    return '$_temp0';
  }

  @override
  String get convFixNothingToRepair => '无需修复';

  @override
  String convFixSizeInOut(String from, String to) {
    return '输入 $from · 输出 $to';
  }

  @override
  String get convFixStructuralWarning =>
      '结构修复只能把容器重新拼接起来，无法凭空还原被覆盖的内容，请先检查结果再使用。';

  @override
  String get convMediaAudioTitle => '音频转换器';

  @override
  String get convMediaAudioSubtitle => '在 MP3、OGG、FLAC、M4A、WAV 和 AAC 之间转换';

  @override
  String get convMediaVideoTitle => '视频转换器';

  @override
  String get convMediaVideoSubtitle =>
      '在 MP4、MOV、WEBM、OGV、MPG、M4V 之间转换（或转为 M4A）';

  @override
  String get convMediaNoFilePath => '无法读取文件路径，转换需要桌面版应用。';

  @override
  String convMediaConvertFailed(String error) {
    return '转换时出错：$error';
  }

  @override
  String get convMediaConvertTo => '转换为';

  @override
  String get convMediaQuality => '质量';

  @override
  String get convMediaQualitySmaller => '更小';

  @override
  String get convMediaQualityBalanced => '均衡';

  @override
  String get convMediaQualityHigh => '高';

  @override
  String get convMediaConvertSave => '转换并保存';

  @override
  String get convMediaConvertAnother => '再转换一个';

  @override
  String convImgEditUnexpectedError(String error) {
    return '出错了：$error';
  }

  @override
  String get convImgEditCantRead => '无法读取此图片。';

  @override
  String convImgEditSaveFailed(String error) {
    return '无法保存：$error';
  }

  @override
  String get convImgEditTitle => '图片编辑器';

  @override
  String get convImgEditSubtitle => '旋转、调整、滤镜与去除背景';

  @override
  String get convImgEditPickTitle => '点击选择图片';

  @override
  String get convImgEditSaveReplace => '保存并替换原文件';

  @override
  String get convImgEditDownloadPng => '下载 PNG';

  @override
  String get convImgEditSavePng => '保存 PNG';

  @override
  String get convImgEditResetEdits => '重置编辑';

  @override
  String get convImgEditAnother => '再编辑一个';

  @override
  String get convImgEditMetadata => '元数据';

  @override
  String get convImgEditTransform => '变换';

  @override
  String get convImgEditAdjustments => '调整';

  @override
  String get convImgEditFilters => '滤镜';

  @override
  String get convImgEditBgRemoval => '去除背景';

  @override
  String get convImgEditBgRemovalBody => '将白色像素设为透明。提高容差可同时去除近白色像素。';

  @override
  String get convImgEditRotateLeft => '向左旋转';

  @override
  String get convImgEditRotateRight => '向右旋转';

  @override
  String get convImgEditFlipHorizontal => '水平翻转';

  @override
  String get convImgEditFlipVertical => '垂直翻转';

  @override
  String get convImgEditBrightness => '亮度';

  @override
  String get convImgEditContrast => '对比度';

  @override
  String get convImgEditSaturation => '饱和度';

  @override
  String get convImgEditFilterGrayscale => '灰度';

  @override
  String get convImgEditFilterSepia => '复古棕';

  @override
  String get convImgEditFilterInvert => '反色';

  @override
  String get convImgEditTolerance => '容差';

  @override
  String get convImgEditRemoveAllMeta => '全部移除';

  @override
  String get convImgEditMetaExisting => '此图片已包含嵌入的元数据。可在下方编辑，或全部移除。';

  @override
  String get convImgEditMetaNew => '为保存的文件添加标题、作者或版权声明。';

  @override
  String get convImgEditAuthor => '作者';

  @override
  String get convImgEditCopyright => '版权';

  @override
  String get convImgEditNotSet => '未设置';

  @override
  String get pictureConvUnsupported =>
      '该文件不是受支持的图片（PNG、JPG、BMP、TIFF、ICO、SVG 或 OIP）。';

  @override
  String get pictureConvSubtitle => '在 PNG、JPG、BMP、TIFF、ICO、SVG 和 OIP 之间转换';

  @override
  String get pictureConvSvgVector => 'SVG 是矢量图，转换前会以清晰的尺寸栅格化。';

  @override
  String get pictureConvConvertDownload => '转换并下载';

  @override
  String get schemConvTitle => 'Minecraft 建筑文件';

  @override
  String get schemConvSubtitle =>
      '在 bp、schem、litematic、schematic、nbt 和 mcstructure 之间转换';

  @override
  String get schemConvPickPrompt => '点击选择建筑';

  @override
  String get schemConvReading => '正在读取建筑…';

  @override
  String schemConvReadFailed(String error) {
    return '读取该文件时出错：$error';
  }

  @override
  String get schemConvBedrockNote => '基岩版与 Java 版的方块 ID 和状态不同，因此此方向为尽力而为的转换。';

  @override
  String get schemConvConvertDownload => '转换并下载';

  @override
  String get schemConvWorthKnowing => '需要注意';

  @override
  String schemConvBlockCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个方块',
    );
    return '$_temp0';
  }

  @override
  String get schemConvPreview3d => '3D 预览';

  @override
  String get schemConvPreviewHint => '拖动旋转 · 滚动缩放';

  @override
  String get schemConvMaterials => '材料';

  @override
  String get schemConvStatBlocks => '方块';

  @override
  String get schemConvStatVolume => '体积';

  @override
  String get schemConvStatBlockTypes => '方块种类';

  @override
  String get schemConvNoBlocks => '这个建筑里没有任何方块。';

  @override
  String get schemConvShowFewer => '收起';

  @override
  String schemConvShowAll(int count) {
    return '显示全部 $count 种方块';
  }

  @override
  String get schemViewerEmpty => '没有可显示的内容，这个建筑全是空气。';

  @override
  String schemViewerSemantics(int width, int height, int length) {
    return '建筑的 3D 预览，共 $width × $height × $length 个方块。拖动即可旋转，也可以使用下方的旋转和缩放按钮。';
  }

  @override
  String schemViewerSimplified(int stride) {
    return '这个建筑太大，无法逐方块绘制，因此预览已简化为 $stride 倍精度，转换后的文件仍保留每一个方块。';
  }

  @override
  String schemViewerDownloadProgress(
    String stage,
    String received,
    String total,
  ) {
    return '$stage $received/$total';
  }

  @override
  String schemViewerTexturesFrom(String source, int count) {
    return '纹理来自 $source（$count 个方块）';
  }

  @override
  String schemViewerFlatColours(String size) {
    return '纯色显示：未找到 Minecraft。可从 Mojang 下载纹理（约 $size），或使用你自己的副本。';
  }

  @override
  String schemViewerFailureFallback(String failure) {
    return '$failure 正在显示纯色方块。';
  }

  @override
  String get schemViewerDownloadTextures => '下载纹理';

  @override
  String get schemViewerUseInstall => '使用我的安装';

  @override
  String get schemViewerLayers => '层';

  @override
  String get schemViewerAll => '全部';

  @override
  String get schemViewerOrbitHint => '拖动环绕 · 滚动缩放';

  @override
  String get schemViewerAutoRotate => '自动旋转';

  @override
  String schemViewerLayerRange(int startY, int endY) {
    return 'Y $startY–$endY';
  }

  @override
  String get schemViewerZoomOut => '缩小';

  @override
  String get schemViewerZoomIn => '放大';

  @override
  String get schemViewerResetView => '重置视角';

  @override
  String get vidDownNoPath => '无法读取文件路径，视频缩小功能需要桌面版应用。';

  @override
  String get vidDownProbeFailed => '无法读取此视频，可能不受支持或缺少 ffmpeg。';

  @override
  String vidDownEstimateFailed(String error) {
    return '无法估算大小：$error';
  }

  @override
  String get vidDownSubtitle => '通过可叠加的优化压缩并缩小视频';

  @override
  String get vidDownPickPrompt => '点击选择视频';

  @override
  String get vidDownShrinkAnother => '再缩小一个';

  @override
  String get vidDownShrinkDownload => '缩小并下载';

  @override
  String get vidDownShrinkSave => '缩小并保存';

  @override
  String get vidDownOptimizationsHint => '可以任意叠加以下选项，将鼠标悬停在选项上可查看详情。';

  @override
  String get vidDownMaxHeight => '最大高度';

  @override
  String get vidDownFrameRate => '帧率';

  @override
  String get vidDownAudio => '音频';

  @override
  String get vidDownCrfHigh => '高画质';

  @override
  String get vidDownCrfSmallest => '最小体积';

  @override
  String vidDownCrfLabel(String word, int crf) {
    return '$word · CRF $crf';
  }

  @override
  String get vidDownResizeTitle => '调整分辨率';

  @override
  String get vidDownResizeBody =>
      '限制画面高度（例如 1080p → 720p）并保持宽高比。对高分辨率视频来说，这是最能节省空间的方式。';

  @override
  String get vidDownQualityTitle => '质量 (CRF)';

  @override
  String get vidDownQualityBody => '主要的压缩调节项。数值越低保留的细节越多，数值越高文件越小。';

  @override
  String get vidDownFpsTitle => '帧率上限';

  @override
  String get vidDownFpsBody => '限制每秒帧数（例如 60 → 30）。对大多数素材几乎看不出差别，但能明显减小体积。';

  @override
  String get vidDownH265Title => '重新编码为 H.265';

  @override
  String get vidDownH265Body =>
      '使用较新的 HEVC 编码：在相同画质下比 H.264 小约 40–50%，但编码更慢，且旧播放器兼容性较差。';

  @override
  String get vidDownAudioBitrateTitle => '降低音频码率';

  @override
  String get vidDownAudioBitrateBody => '以更低的码率重新编码音轨（例如 96 kbps）。';

  @override
  String get vidDownNoAudio => '不可用，此视频没有音轨。';

  @override
  String get vidDownRemoveAudioTitle => '删除音轨';

  @override
  String get vidDownRemoveAudioBody => '完全去除声音，适合屏幕录制和无声片段。';

  @override
  String get vidDownStripTitle => '去除元数据';

  @override
  String get vidDownStripBody => '移除内嵌的元数据和章节标记，画面不会有任何变化。';

  @override
  String get vidDownWebmTitle => '转换为 WebM (VP9)';

  @override
  String get vidDownWebmBody =>
      '重新编码为 VP9/WebM 格式：通常比 H.264 更小，非常适合网页。编码较慢，输出 .webm 文件。';

  @override
  String vidDownSmaller(String percent, String saved) {
    return '约减小 $percent%（节省 $saved）';
  }

  @override
  String vidDownLarger(String percent) {
    return '比原文件大约 $percent%';
  }

  @override
  String vidDownSampleNote(String seconds) {
    return '根据 $seconds 秒的样本估算，最终大小可能会有所不同。';
  }

  @override
  String get worldConvPickFolderTitle => '选择包含 level.dat 的世界文件夹';

  @override
  String get worldConvPickArchiveTitle => '选择一个导出的 Minecraft 世界';

  @override
  String get worldConvReading => '正在读取世界…';

  @override
  String get worldConvPickOutputTitle => '选择转换后的世界保存位置';

  @override
  String get worldConvSubtitle => 'Java ↔ 基岩版 · 地形、实体与玩家数据';

  @override
  String get worldConvPlatformUnsupported => '世界转换仅支持 Windows 和 Linux。';

  @override
  String get worldConvIntro =>
      '转换前请先在 Minecraft 中关闭此世界。选择其文件夹或导出的 .mcworld / .zip 文件，也可以在下方粘贴路径。原始文件保持不变。';

  @override
  String get worldConvChooseFolder => '选择世界文件夹';

  @override
  String get worldConvChooseArchive => '选择 .mcworld 文件';

  @override
  String get worldConvPathLabel => '世界文件夹或 .mcworld / .zip 路径';

  @override
  String get worldConvPathHint => '在此粘贴路径';

  @override
  String get worldConvLoad => '加载世界';

  @override
  String worldConvCensusLine(
    String edition,
    int entities,
    int localPlayers,
    int remotePlayers,
  ) {
    String _temp0 = intl.Intl.pluralLogic(
      entities,
      locale: localeName,
      other: '$entities 个实体',
    );
    String _temp1 = intl.Intl.pluralLogic(
      localPlayers,
      locale: localeName,
      other: '$localPlayers 名本地玩家',
    );
    String _temp2 = intl.Intl.pluralLogic(
      remotePlayers,
      locale: localeName,
      other: '$remotePlayers 名额外玩家',
    );
    return '$edition · $_temp0 · $_temp1 · $_temp2';
  }

  @override
  String get worldConvTargetVersion => '目标 Minecraft 版本';

  @override
  String get worldConvVersionNote =>
      '支持 Java 1.8.8–26.3 与基岩版 1.12–1.26.60 的正式版格式。目标版本早于 Java 1.13 或基岩版 1.18.30 时，需要排除实体和玩家。选中的不兼容记录会导致错误。自定义维度不被支持。';

  @override
  String get worldConvEntitiesTitle => '转换实体';

  @override
  String get worldConvEntitiesBody =>
      '生物、宠物、村民、载具和乘客。每个源实体都必须能匹配到已保存的输出记录，否则转换失败。仍在空中飞行的投射物只会列出，不会被带过去。';

  @override
  String get worldConvPlayersTitle => '转换玩家';

  @override
  String worldConvPlayersMultiple(int count) {
    return '此世界有 $count 条额外玩家记录。关闭“转换玩家”即可仅转换地形和实体。迁移这些玩家需要账号映射。';
  }

  @override
  String get worldConvPlayersSingle => '单人存档的物品栏、装备和位置。额外玩家需要账号映射，选中时会导致错误。';

  @override
  String get worldConvStatsTitle => '保留统计数据';

  @override
  String get worldConvStatsBody =>
      'Java 版统计数据会被存档，以便转换回 Java 版。基岩版没有与之兼容的单个世界统计格式。';

  @override
  String get worldConvChooseOutput => '选择输出位置';

  @override
  String worldConvAlreadyEdition(String edition) {
    return '此世界已经是 $edition 版。请选择另一版本进行转换。';
  }

  @override
  String get worldConvConvertVerify => '转换并校验世界';

  @override
  String worldConvSaved(String path) {
    return '已保存到 $path';
  }

  @override
  String worldConvEntitiesVerified(int count) {
    return '已校验 $count 条实体记录。';
  }

  @override
  String get worldConvEntitiesExcluded => '已排除实体。';

  @override
  String get pictureConvRasterizeFailed => '无法栅格化该 SVG。';

  @override
  String get worldEditionJava => 'Java 版';

  @override
  String get worldEditionBedrock => '基岩版';

  @override
  String worldConvEntityUnrepresentable(
    String target,
    String entity,
    String minimum,
  ) {
    return '$target 无法表示 $entity。请选择 $minimum 或更新的版本，或排除实体。';
  }

  @override
  String get worldConvInvalidEntityPosition => '世界审计中的实体位置无效。';

  @override
  String get worldConvWrongTargetVersion => '保存的世界版本与目标版本不符。';

  @override
  String get worldConvAdditionalPlayers =>
      '额外玩家需要 Java UUID / Bedrock XUID 映射。玩家转换目前仅支持单人世界。';

  @override
  String get worldConvLocalPlayerMissing => '本地玩家未能转移。';

  @override
  String get worldConvPlayersRemain => '输出中仍保留了已排除的玩家记录。';

  @override
  String get worldConvEntitiesRemain => '输出中仍保留了已排除的实体。';

  @override
  String worldConvEntityVerificationFailed(String detail) {
    return '实体转移未通过验证：$detail。转换后的世界未保存，源世界未更改。';
  }

  @override
  String get worldConvUnsupportedPlatform => '世界转换需要 Windows 或 Linux。';

  @override
  String get worldConvEngineMissing => '此版本缺少世界转换引擎。请安装包含世界转换器的桌面版本。';

  @override
  String worldConvEngineStopped(String code) {
    return '世界转换引擎意外停止（退出代码 $code）。原世界未更改。';
  }

  @override
  String get worldConvMissingAudit => '缺少已保存世界的审计信息。';

  @override
  String get worldConvVersionEngineMissing =>
      '此版本缺少 Minecraft 版本转换引擎。请安装同时包含两个世界转换引擎的桌面版本。';

  @override
  String worldConvVersionConversionFailed(String detail) {
    return '版本转换失败：$detail';
  }

  @override
  String worldConvExitCodeDetail(String code) {
    return '退出代码 $code';
  }

  @override
  String get worldConvLinkedFiles => '不支持链接的世界文件。';

  @override
  String get worldConvProgressCopy => '正在打开源世界的临时副本…';

  @override
  String get worldConvProgressChecking => '正在检查实体和玩家…';

  @override
  String get worldConvChooseOtherEdition => '请选择另一个 Minecraft 版本。';

  @override
  String get worldConvProgressConverting => '正在转换地形、容器和所选记录…';

  @override
  String worldConvProgressTerrain(String target) {
    return '正在将地形转换为 $target…';
  }

  @override
  String get worldConvProgressVerifying => '正在验证已保存世界中的实体…';

  @override
  String worldConvProgressAdapting(String target) {
    return '正在将所选记录调整为 $target…';
  }

  @override
  String get worldConvOutputInsideSource => '请选择源世界之外的输出文件夹。';

  @override
  String get worldConvOutputExists => '输出路径已存在。请选择新名称。';

  @override
  String get worldConvJavaTooOldForRecords =>
      '1.13 之前的 Java 版本无法安全保存实体/玩家记录。请选择 Java 1.13 或更新版本，或关闭“转换实体”和“转换玩家”。原世界未更改。';

  @override
  String get worldConvBedrockTooOldForRecords =>
      '1.18.30 之前的基岩版目标需要这个转换器无法安全写入的旧版实体/玩家存储。请选择更新的目标，或排除这些记录。原世界未更改。';

  @override
  String get worldConvOlderJavaCannotRead =>
      '这个较旧的 Java 目标无法安全读取所选的较新实体/玩家结构。请选择更新的 Java 版本，或排除这些记录。原世界未更改。';

  @override
  String get worldConvUnsupportedTarget => '不支持的目标版本。';

  @override
  String get worldConvChooseWorldSource => '请选择世界文件夹或导出的 .mcworld / .zip 文件。';

  @override
  String get worldConvMissingLevelDat => '所选世界缺少 level.dat。';

  @override
  String get worldConvNoJavaStats => '没有 Java 世界统计数据。基岩版账户统计数据不保存在世界中。';

  @override
  String get worldConvJavaStatsRestored => '已从存档恢复 Java 统计数据。';

  @override
  String get worldConvJavaStatsArchived =>
      'Java 统计数据已存档，以便之后转换回 Java。基岩版无法显示这些数据。';

  @override
  String get worldConvArchiveUnsafePath => '世界存档包含不安全的文件路径。';

  @override
  String get worldConvArchiveDuplicatePath => '世界存档包含重复的文件路径。';

  @override
  String get worldConvArchiveLinkedFiles => '不支持世界存档中的链接文件。';

  @override
  String get worldConvArchiveNeedsOneLevel => '存档必须且只能包含一个带有 level.dat 的世界。';

  @override
  String worldConvArchiveTruncated(String path) {
    return '世界存档包含被截断的文件：$path';
  }

  @override
  String worldConvArchiveDamaged(String path) {
    return '世界存档包含损坏的文件：$path';
  }

  @override
  String get homeGithubUnavailable => 'GitHub 不可用。';

  @override
  String get homeGithubConnectHint => '连接 GitHub 以查看你的活动和私有仓库。你的令牌只保存在此设备上。';

  @override
  String get homeGithubConnect => '连接 GitHub';

  @override
  String get homeGithubRefresh => '刷新 GitHub';

  @override
  String get homeGithubRecentIssues => '最近的议题';

  @override
  String homeGithubContributions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 次贡献',
    );
    return '$_temp0';
  }

  @override
  String get homeGithubNoIssues => '已连接账户的快照中没有最近的议题。';

  @override
  String get homeGithubOpenFailed => '无法打开 GitHub。';

  @override
  String get homeGithubNoHistory => '贡献历史尚不可用。';

  @override
  String homeGithubCommitsAndPrs(int commits, int prs) {
    String _temp0 = intl.Intl.pluralLogic(
      commits,
      locale: localeName,
      other: '$commits 次提交',
    );
    String _temp1 = intl.Intl.pluralLogic(
      prs,
      locale: localeName,
      other: '$prs 个拉取请求',
    );
    return '$_temp0 · $_temp1';
  }

  @override
  String get homeGithubPastYear => '过去一年 · 包括你的令牌允许的私有活动';

  @override
  String get homeStocksFinanceUnavailable => '财务不可用。';

  @override
  String get homeStocksLoadFailed => '无法加载你的持仓。';

  @override
  String get homeStocksAddHoldings => '请在“财务”中添加持仓，或在此卡片的设置中选择股票代码。';

  @override
  String get homeStocksRefreshPrices => '刷新价格';

  @override
  String get homeStocksHistoryUnavailable => '价格历史不可用。请尝试刷新。';

  @override
  String get homeAiUsageUnavailable => 'AI 用量不可用。';

  @override
  String get homeAiUsageNewTokens => '新令牌 · 最近 7 天';

  @override
  String homeAiUsageTurns(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '本地 AI 工具中共 $count 轮',
    );
    return '$_temp0';
  }

  @override
  String get homeAiUsageReadFailed => '无法读取用量记录。';

  @override
  String get homeAiUsageScanHint => '扫描此设备以导入受支持的 AI 会话日志。';

  @override
  String get homeAiUsageScanFailed => '扫描失败，请重试。';

  @override
  String get homeAiUsageScanning => '正在扫描…';

  @override
  String get homeAiUsageScan => '扫描用量';

  @override
  String get homeAiUsageLocalNote => '本地会话记录；不包括缓存的输入重放。';

  @override
  String get homeLayoutDifferentFormat => '此主页布局属于另一种设备格式。';

  @override
  String get homeTileInvalid => '无效的主页磁贴。';

  @override
  String get homeTileDuplicate => '主页磁贴重复。';

  @override
  String get homeLayoutInvalid => '无效的主页布局。';

  @override
  String homeLayoutLoadFailed(String error) {
    return '无法加载已保存的布局。$error';
  }

  @override
  String get homeConnectFinancesSummary => '连接你的财务数据即可查看此摘要。';

  @override
  String get homeCouldNotLoadInvestments => '无法加载投资。';

  @override
  String get homeCouldNotLoadFinances => '无法加载财务数据。';

  @override
  String get homeShortcutPasswords => '密码';

  @override
  String get homeShortcutAssistantSubtitle => '聊聊天，问任何问题';

  @override
  String get homeShortcutFinanceSubtitle => '你的钱、储蓄罐和股票';

  @override
  String get homeShortcutConverterSubtitle => '转换图片和文件';

  @override
  String get homeShortcutSettingsSubtitle => '颜色、主题等设置';

  @override
  String get homeShortcutNotesSubtitle => '你的想法，触手可及';

  @override
  String get homeShortcutPasswordsSubtitle => '妥善保管你的秘密';

  @override
  String get homeShortcutPluginsSubtitle => '发现你的下一个得力助手';

  @override
  String get homeNothingRecentYet => '这里还没有内容。你的下一章从第一笔交易开始。';

  @override
  String get homeRecentTransactionsEmpty => '你最近的交易会显示在这里。';

  @override
  String get homeCouldNotLoadRecentActivity => '无法加载最近活动。';

  @override
  String get homeActivityIncome => '收入';

  @override
  String get homeActivityExpense => '支出';

  @override
  String get homeResizeTileSemantics => '调整磁贴大小。如需精确调整，请使用磁贴菜单。';

  @override
  String get homeEmptyGridTitle => '属于你日常生活的空间';

  @override
  String get homeEmptyGridBody => '添加笔记、快捷方式、图表和小工具。';

  @override
  String get homeAddFirstTile => '添加第一个磁贴';

  @override
  String get homeSectionRecent => '你最近的动态';

  @override
  String homeEditTileTooltip(String title) {
    return '编辑$title';
  }

  @override
  String get homeTileConfigure => '配置';

  @override
  String get homeTilePositionSize => '位置和大小';

  @override
  String get homeTileRemove => '移除磁贴';

  @override
  String get homePositionColumn => '列';

  @override
  String get homePositionRow => '行';

  @override
  String get homePositionWidth => '宽度（列数）';

  @override
  String get homePositionHeight => '高度（行数）';

  @override
  String get homePositionHint => '位置从 1 开始。磁贴会对齐网格，并自动让出空间。';

  @override
  String get homeChooseShortcut => '选择快捷方式';

  @override
  String get homeChooseNote => '选择笔记';

  @override
  String get homeUntitledNote => '未命名笔记';

  @override
  String get homeCreateNoteFirst => '请先在“笔记”中创建笔记。';

  @override
  String get homeChoosePlugin => '选择插件';

  @override
  String get homeInstallPluginFirst => '请先从插件市场安装插件。';

  @override
  String get homeChooseInstance => '选择实例';

  @override
  String get homeCreateInstanceFirst => '请先在 Minecraft 启动器中创建实例。';

  @override
  String get homeStockSymbolInput => '股票代码（留空则显示所有持仓）';

  @override
  String get homeTimerMinutesInput => '计时器分钟数（1–1440）';

  @override
  String get homeRepositoryInput => '仓库：所有者/名称（留空则显示全部）';

  @override
  String get homeQuickConvertFiles => '转换文件';

  @override
  String get homeQuickFinances => '财务';

  @override
  String get homeTileUnavailable => '此版本不支持该磁贴。';

  @override
  String get homeCouldNotLoadPlugins => '无法加载已安装的插件。';

  @override
  String homeInstallPluginToUse(String name) {
    return '安装$name即可使用此磁贴。';
  }

  @override
  String get homeNoteTileEmpty => '请在此磁贴的设置中选择笔记。笔记需单独同步，才会显示在其他设备上。';

  @override
  String get homeChoosePluginInSettings => '请在磁贴设置中选择一个已安装的插件。';

  @override
  String get homeCouldNotLoadErrands => '无法加载待办事项。';

  @override
  String get homeErrandsEmpty => '请在“待办事项”插件中添加你的重复任务。';

  @override
  String get homeErrandDueToday => '今天到期';

  @override
  String homeErrandUpdateFailed(String error) {
    return '无法更新待办事项：$error';
  }

  @override
  String get homeMinecraftAddAccount => '请先在 Minecraft 启动器中添加账户。';

  @override
  String homeLaunchFailed(String error) {
    return '启动失败：$error';
  }

  @override
  String get homeMinecraftPreparing => '准备中…';

  @override
  String get homeMinecraftRunning => '运行中';

  @override
  String get homeMinecraftPlayNow => '立即游玩';

  @override
  String get homeChooseInstanceInSettings => '请在磁贴设置中选择一个本设备上可用的实例。';

  @override
  String get homeCalcHint => '例如 (42 + 8) / 2';

  @override
  String get homeTimeIsUp => '时间到了。深呼吸一下。';

  @override
  String get homeTimerHint => '留点时间，专注当下。';

  @override
  String get homeAvailableBalance => '可用余额';

  @override
  String homeInPotsAmount(String amount) {
    return '储蓄罐中  $amount';
  }

  @override
  String homeTotalCashAmount(String amount) {
    return '现金总额  $amount';
  }

  @override
  String get notesNewNoteTooltip => '新建笔记';

  @override
  String get notesNewNoteButton => '+ 新建笔记';

  @override
  String get notesNoNotesYet => '还没有笔记';

  @override
  String get notesBackTooltip => '返回笔记';

  @override
  String get notesAddChecklistTooltip => '添加清单项';

  @override
  String get notesJotHint => '随手记点什么…';

  @override
  String get notesTapEditToAdd => '点击“编辑”以添加内容。';

  @override
  String get notesNoneSelected => '未选择笔记';

  @override
  String get notesCreateToStart => '创建一条新笔记即可开始。';

  @override
  String get notesTakeANote => '记个笔记…';

  @override
  String get notesNewListTooltip => '新建清单';

  @override
  String get notesEmptyHint => '你添加的笔记会显示在这里';

  @override
  String get notesViewGrid => '网格视图';

  @override
  String get notesViewList => '列表视图';

  @override
  String get notesViewCompact => '紧凑视图';

  @override
  String notesSummaryCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 条笔记',
    );
    return '$_temp0';
  }

  @override
  String notesSummaryTasks(int done, int total) {
    return '已完成 $done/$total 项任务';
  }

  @override
  String get notesColorNone => '无颜色';

  @override
  String get notesColorRed => '红色';

  @override
  String get notesColorOrange => '橙色';

  @override
  String get notesColorYellow => '黄色';

  @override
  String get notesColorGreen => '绿色';

  @override
  String get notesColorTeal => '青色';

  @override
  String get notesColorBlue => '蓝色';

  @override
  String get notesColorPurple => '紫色';

  @override
  String get notesColorPink => '粉色';

  @override
  String get notesListItem => '列表项';

  @override
  String get notesEditorTextStyle => '文本样式';

  @override
  String get notesEditorNormalText => '正文';

  @override
  String notesEditorHeading(int level) {
    return '标题 $level';
  }

  @override
  String get notesEditorFontSize => '字号';

  @override
  String get notesEditorBold => '加粗 (Ctrl+B)';

  @override
  String get notesEditorItalic => '斜体 (Ctrl+I)';

  @override
  String get notesEditorUnderline => '下划线 (Ctrl+U)';

  @override
  String get notesEditorStrikethrough => '删除线';

  @override
  String get notesEditorTextColor => '文字颜色';

  @override
  String get notesEditorHighlight => '突出显示';

  @override
  String get notesEditorAutomaticColor => '自动';

  @override
  String get notesEditorNoHighlight => '无突出显示';

  @override
  String get notesEditorBulletList => '项目符号列表';

  @override
  String get notesEditorNumberedList => '编号列表';

  @override
  String get notesEditorChecklist => '清单';

  @override
  String get notesEditorAlignLeft => '左对齐';

  @override
  String get notesEditorAlignCenter => '居中';

  @override
  String get notesEditorAlignRight => '右对齐';

  @override
  String get notesEditorJustify => '两端对齐';

  @override
  String get notesEditorIndentLess => '减少缩进';

  @override
  String get notesEditorIndentMore => '增加缩进';

  @override
  String get notesEditorQuote => '引用';

  @override
  String get notesEditorCodeBlock => '代码块';

  @override
  String get notesEditorClearFormatting => '清除格式';

  @override
  String get notesEditorSaving => '正在保存…';

  @override
  String notesEditorWordCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个字',
    );
    return '$_temp0';
  }

  @override
  String notesEditorCharacterCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个字符',
    );
    return '$_temp0';
  }

  @override
  String get notesEditorDocumentStatistics => '字数统计';

  @override
  String notesEditorSelectedWords(int selected, int total) {
    return '$selected / $total 个字';
  }

  @override
  String get notesEditorCountDocument => '文档';

  @override
  String get notesEditorCountSelection => '选中内容';

  @override
  String get notesEditorTabHome => '开始';

  @override
  String get notesEditorTabInsert => '插入';

  @override
  String get notesEditorTabView => '视图';

  @override
  String get notesEditorFont => '字体';

  @override
  String get notesEditorDefaultFont => '默认';

  @override
  String get notesEditorFontSans => '无衬线';

  @override
  String get notesEditorFontSerif => '衬线';

  @override
  String get notesEditorFontMono => '等宽';

  @override
  String get notesEditorSubscript => '下标';

  @override
  String get notesEditorSuperscript => '上标';

  @override
  String get notesEditorLineSpacing => '行距';

  @override
  String get notesEditorDefaultSpacing => '默认';

  @override
  String get notesEditorFindReplace => '查找和替换 (Ctrl+F)';

  @override
  String get notesEditorFind => '查找';

  @override
  String get notesEditorReplaceWith => '替换为';

  @override
  String get notesEditorReplace => '替换';

  @override
  String get notesEditorReplaceAll => '全部替换';

  @override
  String get notesEditorMatchCase => '区分大小写';

  @override
  String get notesEditorWholeWords => '全字匹配';

  @override
  String notesEditorMatchCount(int current, int total) {
    return '$current / $total';
  }

  @override
  String get notesEditorNoMatches => '无结果';

  @override
  String notesEditorReplacedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已替换 $count 处',
    );
    return '$_temp0';
  }

  @override
  String get notesEditorPreviousMatch => '上一个结果';

  @override
  String get notesEditorNextMatch => '下一个结果';

  @override
  String get notesEditorToggleReplace => '显示替换';

  @override
  String get notesEditorLink => '链接';

  @override
  String get notesEditorLinkTooltip => '插入链接 (Ctrl+K)';

  @override
  String get notesEditorLinkText => '要显示的文字';

  @override
  String get notesEditorLinkAddress => '地址';

  @override
  String get notesEditorLinkInvalid => '请输入网址、电子邮件或电话号码';

  @override
  String get notesEditorRemoveLink => '移除链接';

  @override
  String get notesEditorDateTime => '日期和时间';

  @override
  String get notesEditorPageBreak => '分页符';

  @override
  String get notesEditorPageNumbers => '页码';

  @override
  String get notesEditorGoToPage => '转到页面';

  @override
  String get notesEditorPageNumber => '页码';

  @override
  String notesEditorGoToPageRange(int count) {
    return '请输入 1 到 $count 之间的页码。';
  }

  @override
  String get notesEditorSymbol => '符号';

  @override
  String get notesEditorPicture => '图片';

  @override
  String get notesEditorPictureTooltip => '插入 PNG 或 JPEG 图片';

  @override
  String get notesEditorPictureUnreadable => '无法打开该图片。';

  @override
  String get notesEditorPictureSmall => '小';

  @override
  String get notesEditorPictureMedium => '中';

  @override
  String get notesEditorPictureLarge => '大';

  @override
  String get notesEditorPictureFullWidth => '全宽';

  @override
  String get notesEditorRemovePicture => '删除图片';

  @override
  String get notesEditorTable => '表格';

  @override
  String get notesEditorInsertTable => '插入表格';

  @override
  String notesEditorTableSize(int rows, int columns) {
    return '$rows × $columns 表格';
  }

  @override
  String get notesEditorTableOptions => '表格选项';

  @override
  String get notesEditorTableRowAbove => '在上方插入行';

  @override
  String get notesEditorTableRowBelow => '在下方插入行';

  @override
  String get notesEditorTableColumnLeft => '在左侧插入列';

  @override
  String get notesEditorTableColumnRight => '在右侧插入列';

  @override
  String get notesEditorTableDeleteRow => '删除行';

  @override
  String get notesEditorTableDeleteColumn => '删除列';

  @override
  String get notesEditorTableHeaderRow => '标题行';

  @override
  String get notesEditorTableDelete => '删除表格';

  @override
  String get notesEditorInlineCode => '行内代码';

  @override
  String get notesEditorPageColor => '页面颜色';

  @override
  String get notesEditorPageTheme => '主题';

  @override
  String get notesEditorPageWhite => '白色';

  @override
  String get notesEditorPageSepia => '棕褐色';

  @override
  String get notesEditorPrintLayout => '页面视图';

  @override
  String get notesEditorWebLayout => 'Web 版式';

  @override
  String get notesEditorZoom => '缩放';

  @override
  String get notesEditorZoomIn => '放大';

  @override
  String get notesEditorZoomOut => '缩小';

  @override
  String get notesEditorZoomReset => '重置缩放为 100%';

  @override
  String get notesEditorShowWordCount => '字数统计';

  @override
  String get passwordsUnreadableCredential => '无法读取的凭据';

  @override
  String get passwordsErrorEnterService => '请输入服务名称。';

  @override
  String get passwordsErrorEnterEmail => '请输入电子邮件。';

  @override
  String get passwordsErrorEnterPassword => '请输入密码。';

  @override
  String get passwordsErrorInvalidTotp =>
      '这不像是有效的 2FA 密钥（应为 base32，例如 JBSWY3DPEHPK3PXP）。';

  @override
  String passwordsErrorPickImage(String error) {
    return '选择图片失败：$error';
  }

  @override
  String get passwordsWeakTitle => '弱密码';

  @override
  String get passwordsWeakBody =>
      '此密码在极其常见或曾泄露的密码列表中，拥有该列表的人可能会猜到它。请使用“生成”按钮获取强密码，或仍然保存。';

  @override
  String get passwordsSaveAnyway => '仍然保存';

  @override
  String get passwordsUploadPng => '上传 PNG';

  @override
  String get passwordsGenerateTooltip => '生成随机密码';

  @override
  String get passwordsShow => '显示';

  @override
  String get passwordsHide => '隐藏';

  @override
  String get passwordsReveal => '显示';

  @override
  String get passwordsNewCredential => '新建凭据';

  @override
  String get passwordsEditCredential => '编辑凭据';

  @override
  String get passwordsFieldService => '服务 *';

  @override
  String get passwordsFieldIconOptional => '图标（可选）';

  @override
  String get passwordsFieldEmail => '电子邮件 *';

  @override
  String get passwordsFieldPassword => '密码 *';

  @override
  String get passwordsFieldUsername => '用户名（可选）';

  @override
  String get passwordsFieldPhone => '电话号码（可选）';

  @override
  String get passwordsFieldInfo => '备注（可选）';

  @override
  String get passwordsFieldTotp => '2FA 密钥（可选）';

  @override
  String get passwordsHintService => '例如 Netflix';

  @override
  String get passwordsHintIcon => '例如 🍿';

  @override
  String get passwordsHintUsername => '例如 ayden31';

  @override
  String get passwordsHintPhone => '例如 +31 6 1234 5678';

  @override
  String get passwordsHintInfo => '安全问题、恢复代码、备注…';

  @override
  String get passwordsHintTotp => '来自“手动设置”（二维码无法使用时）的 Base32 密钥';

  @override
  String get passwordsSaveChanges => '保存更改';

  @override
  String get passwordsAddCredential => '添加凭据';

  @override
  String get passwordsSearchHint => '按服务、电子邮件或用户名搜索';

  @override
  String get passwordsEmptyTitle => '尚未保存任何密码';

  @override
  String get passwordsEmptySubtitle => '密码和 2FA 密钥会在此设备上加密。';

  @override
  String get passwordsNoMatches => '没有匹配项';

  @override
  String passwordsNoMatchesSubtitle(String query) {
    return '没有与“$query”相似的登录项。';
  }

  @override
  String get passwordsTotpCode => '2FA 验证码';

  @override
  String passwordsCopiedToast(String label) {
    return '已复制$label';
  }

  @override
  String get passwordsEnterPinToUnlock => '输入 PIN 以解锁';

  @override
  String get passwordsIncorrectPin => 'PIN 码错误';

  @override
  String get passwordsDeleteTitle => '删除凭据？';

  @override
  String passwordsDeleteBody(String service) {
    return '这将永久删除“$service”已保存的凭据。';
  }

  @override
  String get passwordsCopyPassword => '复制密码';

  @override
  String get passwordsCopyEmail => '复制电子邮件';

  @override
  String get passwordsCopyUsername => '复制用户名';

  @override
  String get passwordsCopyTotp => '复制 2FA 验证码';

  @override
  String get passwordsDecryptFailed => '⚠ 无法解密——数据已损坏或密钥文件已更改';

  @override
  String get passwordsInvalidSecret => '密钥无效';

  @override
  String get passwordsPhone => '电话';

  @override
  String get passwordsInfo => '备注';

  @override
  String get passwordsBreachedWarning => '此密码曾出现在已知的泄露事件中，请在使用它的所有地方更改。';

  @override
  String get nativeWebviewNoHost => '此版本没有原生 WebView 宿主。';

  @override
  String get accountOverviewPasteTokenFirst => '请先粘贴个人访问令牌。';

  @override
  String get accountOverviewStageIdle => '空闲';

  @override
  String get accountOverviewStageProfile => '正在读取你的个人资料';

  @override
  String get accountOverviewStageRepos => '正在列出仓库';

  @override
  String get accountOverviewStageContributions => '正在统计贡献';

  @override
  String get accountOverviewStageDownloads => '正在统计发布版本的下载量';

  @override
  String get accountOverviewStageIssues => '正在收集问题和拉取请求';

  @override
  String get accountOverviewStageActions => '正在获取工作流运行记录';

  @override
  String get accountOverviewStageBilling => '正在读取用量和配额';

  @override
  String accountOverviewWarnContributions(String error) {
    return '贡献图不可用：$error';
  }

  @override
  String accountOverviewWarnDownloads(String error) {
    return '发布版本下载量不可用：$error';
  }

  @override
  String accountOverviewWarnIssues(String error) {
    return '问题和拉取请求不可用：$error';
  }

  @override
  String accountOverviewWarnWorkflowRuns(String error) {
    return '工作流运行记录不可用：$error';
  }

  @override
  String accountOverviewWarnBilling(String error) {
    return '用量和配额不可用：$error';
  }

  @override
  String get accountOverviewSectionRepositories => '仓库';

  @override
  String get accountOverviewSectionIssues => '问题和 PR';

  @override
  String get accountOverviewSectionActions => 'Actions';

  @override
  String get accountOverviewSectionUsage => '用量';

  @override
  String get accountOverviewSectionMcContent => 'MC 内容';

  @override
  String get accountOverviewSectionVideos => '视频';

  @override
  String get accountOverviewSectionAnalytics => '分析';

  @override
  String get accountOverviewSectionStats => '统计';

  @override
  String get accountOverviewBlurbOverview => '提交、星标、活动';

  @override
  String get accountOverviewBlurbRepositories => '你拥有的每个仓库';

  @override
  String get accountOverviewBlurbIssues => '与你相关的未关闭事项';

  @override
  String get accountOverviewBlurbActions => '工作流运行和状态';

  @override
  String get accountOverviewBlurbUsage => 'Copilot、存储、计算';

  @override
  String get accountOverviewBlurbYoutubeOverview => '订阅者、观看次数、视频';

  @override
  String get accountOverviewBlurbYoutubeVideos => '每个最近上传的视频';

  @override
  String get accountOverviewBlurbYoutubeAnalytics => '观看时长、流量、订阅者';

  @override
  String get accountOverviewBlurbSpotifyStats => '热门音乐、最近播放、音乐库';

  @override
  String get accountOverviewConnected => '已连接';

  @override
  String get accountOverviewNotSetUp => '未设置';

  @override
  String accountOverviewServiceTooltip(String service, String status) {
    return '$service — $status';
  }

  @override
  String accountOverviewSectionListLabel(String service) {
    return '$service 分区列表';
  }

  @override
  String accountOverviewSectionTooltip(String label, String blurb) {
    return '$label — $blurb';
  }

  @override
  String get accountOverviewMoreServicesComing => '更多服务即将推出';

  @override
  String get accountOverviewExpandSidebar => '展开侧边栏';

  @override
  String get accountOverviewCollapseSidebar => '收起侧边栏';

  @override
  String get accountOverviewCollapse => '收起';

  @override
  String get accountOverviewRefreshing => '正在刷新…';

  @override
  String accountOverviewStageInProgress(String stage) {
    return '$stage…';
  }

  @override
  String accountOverviewStepOf(int step, int total) {
    return '第 $step 步，共 $total 步';
  }

  @override
  String get accountOverviewAccountSettings => '账户设置';

  @override
  String get accountOverviewConnectGithubTitle => '连接你的 GitHub 账户';

  @override
  String get accountOverviewConnectGithubSubtitle =>
      '在一处查看你的提交、星标、下载、仓库、问题和工作流运行记录，以及你的 Copilot、存储和计算配额。';

  @override
  String get accountOverviewConnectGithubButton => '连接 GitHub';

  @override
  String get accountOverviewGithubPrivacy =>
      'luma 会将你的个人访问令牌加密保存在此设备上，并直接与 api.github.com 通信。你的 GitHub 账户信息不会发送到 luma 服务器，使用此插件也无需任何账户。';

  @override
  String get accountOverviewConnectYoutubeTitle => '连接你的 YouTube 频道';

  @override
  String get accountOverviewConnectYoutubeSubtitle =>
      '在一处查看你的订阅者、观看次数、最近上传的视频，以及深入的分析数据——观看时长、流量来源和订阅者趋势。';

  @override
  String get accountOverviewConnectYoutubeButton => '连接 YouTube';

  @override
  String get accountOverviewYoutubePrivacy =>
      'luma 会将你的 Google OAuth 凭据加密保存在此设备上，并直接与 Google 通信。你的账户信息不会发送到 luma 服务器，使用此插件也无需 luma 账户。';

  @override
  String get accountOverviewGithubRateLimited => '已达到 GitHub 速率限制，请稍后再试。';

  @override
  String accountOverviewGithubRateLimitResets(String time) {
    return '已达到 GitHub 速率限制，将于 $time 重置。';
  }

  @override
  String get accountOverviewGithubTokenRejected => 'GitHub 拒绝了该令牌，它可能已过期或被撤销。';

  @override
  String accountOverviewGithubRefused(String path) {
    return 'GitHub 拒绝了 $path，令牌可能缺少权限范围。';
  }

  @override
  String accountOverviewGithubHttpError(String code, String path) {
    return 'GitHub 对 $path 返回了 HTTP $code。';
  }

  @override
  String get accountOverviewGithubUnexpectedProfile => 'GitHub 返回了意外的个人资料数据。';

  @override
  String get accountOverviewGithubUnexpectedGraphql =>
      'GitHub 返回了意外的 GraphQL 数据。';

  @override
  String get accountOverviewGithubContributionsFailed => 'GitHub 无法读取你的贡献图。';

  @override
  String get accountOverviewBillingItemActionsMinutes => 'Actions 分钟数';

  @override
  String get accountOverviewBillingItemSharedStorage => '共享存储';

  @override
  String get accountOverviewBillingItemCopilot => 'Copilot 用量';

  @override
  String get accountOverviewGithubBillingNoAccess =>
      '此令牌无法读取账单信息。经典令牌需要 \"user\" 权限范围；细粒度令牌需要 \"Plan\" 权限（只读）。';

  @override
  String accountOverviewGithubBillingMissing(String items) {
    return 'GitHub 未返回此账户的$items。';
  }

  @override
  String get accountOverviewGithubWorkflowDefault => '工作流';

  @override
  String get accountOverviewCopilotUnitDefault => '次请求';

  @override
  String get accountOverviewModrinthNoUser => 'Modrinth 上没有这个名字的用户。';

  @override
  String get accountOverviewModrinthTokenRejected =>
      'Modrinth 拒绝了该令牌，请检查它是否具有 analytics 权限。';

  @override
  String get accountOverviewModrinthRateLimited => '已达到 Modrinth 速率限制，请稍后再试。';

  @override
  String accountOverviewModrinthHttpError(String code) {
    return 'Modrinth 返回了 HTTP $code。';
  }

  @override
  String get accountOverviewModrinthUnexpectedPayload => 'Modrinth 返回了意外的用户数据。';

  @override
  String get accountOverviewCurseforgeKeyRejected =>
      'CurseForge 拒绝了该 API 密钥，请在 CurseForge for Studios 控制台中生成一个。';

  @override
  String accountOverviewCurseforgeHttpError(String code) {
    return 'CurseForge 返回了 HTTP $code。';
  }

  @override
  String get accountOverviewCurseforgeNeedKey => '请先添加你的 CurseForge API 密钥。';

  @override
  String get accountOverviewCurseforgeBadSlug => '这看起来不像 CurseForge 项目链接或标识名。';

  @override
  String accountOverviewCurseforgeNoProject(String slug) {
    return 'CurseForge 上没有名为 \"$slug\" 的项目。';
  }

  @override
  String get accountOverviewCurseforgeNeedAuthor =>
      '请添加你的 CurseForge 作者 ID，或单独跟踪项目。';

  @override
  String get accountOverviewCurseforgeNeedKeyToInclude =>
      '添加 CurseForge API 密钥即可将其包含在内。';

  @override
  String get accountOverviewModrinthNeedUsername =>
      '添加你的 Modrinth 用户名即可将其包含在内。';

  @override
  String get accountOverviewPmcNeedUsername =>
      '添加你的 Planet Minecraft 用户名即可将其包含在内。';

  @override
  String get accountOverviewPmcNeedsBrowser =>
      'Planet Minecraft 需要内置浏览器，而此平台不支持。';

  @override
  String get accountOverviewCurseforgeTrackedProjects => '已跟踪的项目';

  @override
  String get accountOverviewSpotifyUnknownArtist => '未知艺术家';

  @override
  String get accountOverviewSpotifyUnknownTrack => '未知曲目';

  @override
  String accountOverviewSpotifyHttpError(String code) {
    return 'Spotify 返回了 HTTP $code。';
  }

  @override
  String get accountOverviewSpotifyOAuthTimedOut => '等待 Spotify 超时，请重新尝试连接。';

  @override
  String get accountOverviewSpotifyConnectedPage => 'Spotify 已连接。请返回 luma。';

  @override
  String get accountOverviewSpotifyFailedPage => 'Spotify 连接失败。请返回 luma。';

  @override
  String accountOverviewSpotifyDeclined(String error) {
    return 'Spotify 拒绝了请求：$error';
  }

  @override
  String get accountOverviewSpotifyInvalidResponse => 'Spotify 登录响应无效。';

  @override
  String get accountOverviewSpotifyNoAccessToken => 'Spotify 未返回访问令牌。';

  @override
  String get accountOverviewSpotifyCouldNotOpenPage => '无法打开 Spotify 登录页面。';

  @override
  String accountOverviewSpotifyReadSavedFailed(String error) {
    return '无法读取已保存的 Spotify 连接：$error';
  }

  @override
  String get accountOverviewSpotifyEnterClientId => '请输入你的 Spotify 客户端 ID。';

  @override
  String get accountOverviewSpotifyNoRefreshToken => 'Spotify 未返回刷新令牌。';

  @override
  String get accountOverviewSpotifyAccountDefault => 'Spotify 账户';

  @override
  String get accountOverviewSpotifyNotConnected => '尚未连接 Spotify。';

  @override
  String get accountOverviewSpotifyConnectionChanged => '刷新期间 Spotify 连接已更改。';

  @override
  String get accountOverviewSpotifyPaginationStalled => 'Spotify 最近播放的分页没有前进。';

  @override
  String get accountOverviewSpotifyHistoryGap =>
      'Spotify 历史记录未追溯到上次统计的播放，部分播放可能缺失。';

  @override
  String accountOverviewSpotifyWarningListeningTotal(String error) {
    return '收听总数：$error';
  }

  @override
  String accountOverviewSpotifyWarningRecentPlays(String error) {
    return '最近播放：$error';
  }

  @override
  String accountOverviewSpotifyWarningLabeled(String label, String error) {
    return '$label：$error';
  }

  @override
  String get accountOverviewSpotifyTopArtists => '热门艺术家';

  @override
  String get accountOverviewSpotifyTopTracks => '热门曲目';

  @override
  String get accountOverviewSpotifySavedTracks => '已保存曲目';

  @override
  String get accountOverviewSpotifyPlaylists => '播放列表';

  @override
  String accountOverviewSpotifyRefreshFailed(String error) {
    return '无法刷新 Spotify：$error';
  }

  @override
  String get accountOverviewKindSubmission => '投稿';

  @override
  String get accountOverviewKindMod => '模组';

  @override
  String get accountOverviewKindModpack => '整合包';

  @override
  String get accountOverviewKindSkin => '皮肤';

  @override
  String get accountOverviewKindProject => '项目';

  @override
  String get accountOverviewKindResourcePack => '资源包';

  @override
  String get accountOverviewKindDataPack => '数据包';

  @override
  String get accountOverviewKindBlog => '博客';

  @override
  String get accountOverviewKindServer => '服务器';

  @override
  String get accountOverviewKindCollection => '合集';

  @override
  String get accountOverviewKindCustomization => '自定义';

  @override
  String get accountOverviewKindAddon => '附加组件';

  @override
  String get accountOverviewKindShader => '光影';

  @override
  String get accountOverviewKindWorld => '地图';

  @override
  String get accountOverviewJustNow => '刚刚';

  @override
  String accountOverviewMonthsAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个月前',
    );
    return '$_temp0';
  }

  @override
  String accountOverviewYearsAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 年前',
    );
    return '$_temp0';
  }

  @override
  String get accountOverviewTimeUnknown => '未知';

  @override
  String accountOverviewMinutesValue(String value) {
    return '$value 分钟';
  }

  @override
  String accountOverviewHoursValue(String value) {
    return '$value 小时';
  }

  @override
  String accountOverviewDurationSeconds(String seconds) {
    return '$seconds 秒';
  }

  @override
  String accountOverviewDurationMinutesSeconds(String minutes, String seconds) {
    return '$minutes 分 $seconds 秒';
  }

  @override
  String accountOverviewDurationHoursMinutes(String hours, String minutes) {
    return '$hours 小时 $minutes 分';
  }

  @override
  String get accountOverviewWeekdayMonShort => '一';

  @override
  String get accountOverviewWeekdayWedShort => '三';

  @override
  String get accountOverviewWeekdayFriShort => '五';

  @override
  String get accountOverviewAllowanceUsedUp => '额度已用完';

  @override
  String get accountOverviewNearAllowance => '即将用完额度';

  @override
  String get accountOverviewNoIncludedAllowance => 'GitHub 未报告包含的额度。';

  @override
  String get accountOverviewSetAllowance => '设置';

  @override
  String accountOverviewAllowanceIncluded(String unit, String total) {
    return '$unit（包含 $total $unit）';
  }

  @override
  String accountOverviewMeterSemantics(
    String label,
    String used,
    String total,
    String unit,
    String percent,
  ) {
    return '$label：已用 $used / $total $unit，$percent';
  }

  @override
  String accountOverviewStatSemantics(String label, String value) {
    return '$label：$value';
  }

  @override
  String accountOverviewStatSemanticsCaption(
    String label,
    String value,
    String caption,
  ) {
    return '$label：$value。$caption';
  }

  @override
  String get accountOverviewNoContributionData => '暂无贡献数据。';

  @override
  String accountOverviewNoContributionsOn(String date) {
    return '$date 没有贡献';
  }

  @override
  String accountOverviewContributionsOn(int count, String date) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$date 有 $count 次贡献',
    );
    return '$_temp0';
  }

  @override
  String get accountOverviewLess => '少';

  @override
  String get accountOverviewRunFilterAll => '全部运行';

  @override
  String get accountOverviewFailed => '失败';

  @override
  String get accountOverviewRunFilterInProgress => '进行中';

  @override
  String get accountOverviewRunFilterSucceeded => '成功';

  @override
  String get accountOverviewNoWorkflowRuns => '没有工作流运行记录';

  @override
  String get accountOverviewNoWorkflowRunsSub =>
      'luma 会检查你最近推送的十二个代码仓库。其中任一仓库有 CI 记录后，运行结果就会显示在这里。';

  @override
  String get accountOverviewNoRunsMatch => '没有匹配的运行记录';

  @override
  String accountOverviewNoRunsMatchSub(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '清除筛选条件即可查看全部 $count 次运行。',
    );
    return '$_temp0';
  }

  @override
  String get accountOverviewSuccessRate => '成功率';

  @override
  String get accountOverviewNoCompletedRuns => '没有已完成的运行';

  @override
  String get accountOverviewOfRecentCompletedRuns => '在最近已完成的运行中';

  @override
  String get accountOverviewRunsSeen => '已查看的运行';

  @override
  String get accountOverviewMostRecentFirst => '最新的在前';

  @override
  String accountOverviewRunsInProgress(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个进行中',
    );
    return '$_temp0';
  }

  @override
  String get accountOverviewInThisWindow => '在此时间段内';

  @override
  String get accountOverviewAverageDuration => '平均时长';

  @override
  String get accountOverviewPerCompletedRun => '每次已完成运行';

  @override
  String get accountOverviewFilterByRepository => '按代码仓库筛选';

  @override
  String get accountOverviewAllRepositories => '所有代码仓库';

  @override
  String get githubConnectTitle => '连接 GitHub';

  @override
  String get githubReconnectTitle => '重新连接 GitHub';

  @override
  String githubConnectConnectedNotice(String login, String tokenEnd) {
    return '已以 $login 身份连接，令牌末尾为 $tokenEnd。粘贴新令牌即可替换。';
  }

  @override
  String get githubConnectTokenLabel => '个人访问令牌';

  @override
  String get githubConnectShowToken => '显示令牌';

  @override
  String get githubConnectHideToken => '隐藏令牌';

  @override
  String get githubConnectTokenPrivacy =>
      '令牌在此设备上加密保存，仅发送到 api.github.com，从不会发送到 luma 服务器。';

  @override
  String get githubConnectAction => '连接';

  @override
  String get githubConnectDisconnect => '断开连接';

  @override
  String get githubConnectScopesTitle => '需要勾选的权限范围';

  @override
  String get githubConnectScopeRepo => '私有仓库、其议题及其工作流运行记录';

  @override
  String get githubConnectScopeReadUser => '个人资料、关注者、贡献';

  @override
  String get githubConnectScopeUser => '用量、存储和 Copilot 配额';

  @override
  String get githubConnectFineGrainedNote => '细粒度令牌需要对应的只读权限，外加 \"Plan\"。';

  @override
  String get githubConnectOpenTokenSettings => '打开 GitHub 令牌设置';

  @override
  String get githubDisconnectTitle => '断开 GitHub 连接？';

  @override
  String get githubDisconnectBody => '已保存的令牌和所有缓存数据将从此设备删除。你的 GitHub 账户本身不受影响。';

  @override
  String get githubDisconnectKeep => '保留';

  @override
  String get githubAllowanceTitle => '你的每月配额';

  @override
  String get githubAllowanceIntro =>
      'GitHub 会显示你已使用的量，但不一定显示套餐包含的额度。从账单页面填入数字后，仪表会显示进度条；留空则改为显示原始用量。';

  @override
  String get githubAllowanceOpenBilling => '打开 GitHub 账单';

  @override
  String get githubAllowanceCopilotLabel => 'Copilot 配额';

  @override
  String get githubAllowanceCopilotHelper => '每月包含的 AI 积分或高级请求数';

  @override
  String get githubAllowanceStorageLabel => '存储配额';

  @override
  String get githubAllowanceStorageHelper => '包含的 Packages 和 Actions 存储空间（GB）';

  @override
  String get githubAllowanceMinutesLabel => 'Actions 计算配额';

  @override
  String get githubAllowanceMinutesHelper => '每月包含的工作流分钟数';

  @override
  String get githubAllowanceHint => '不清楚可留空';

  @override
  String get githubOpenIssues => '未关闭议题';

  @override
  String get githubOpenPrs => '未合并 PR';

  @override
  String get githubMergedPrs => '已合并 PR';

  @override
  String get githubClosedIssues => '已关闭议题';

  @override
  String get githubIssuesFilterAll => '全部';

  @override
  String get githubIssuesFilterMerged => '已合并';

  @override
  String get githubIssuesFilterClosed => '已关闭';

  @override
  String get githubCaptionYouOpened => '由你创建';

  @override
  String get githubCaptionAwaitingReview => '等待审查';

  @override
  String get githubCaptionAllTime => '累计';

  @override
  String get githubIssuesEmptyTitle => '暂无内容';

  @override
  String get githubIssuesEmptySubtitle => '刷新后，你参与的议题和拉取请求会显示在这里。';

  @override
  String githubIssuesNothingInFilter(String filter) {
    return '$filter 中没有内容';
  }

  @override
  String get githubIssuesPickAnotherFilter => '选择其他筛选条件查看其余内容。';

  @override
  String get githubStatusMergedPr => '已合并的拉取请求';

  @override
  String get githubStatusClosedPr => '已关闭的拉取请求';

  @override
  String get githubStatusDraftPr => '草稿拉取请求';

  @override
  String get githubStatusOpenPr => '未合并的拉取请求';

  @override
  String get githubStatusOpenIssue => '未关闭的议题';

  @override
  String get githubStatusClosedIssue => '已关闭的议题';

  @override
  String githubIssueRowMeta(String repo, String number, String when) {
    return '$repo #$number  ·  更新于 $when';
  }

  @override
  String githubIssueCommentsSemantic(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 条评论',
    );
    return '$_temp0';
  }

  @override
  String get githubContributions => '贡献';

  @override
  String githubContributionsInLastYear(String count) {
    return '过去一年 $count 次';
  }

  @override
  String get githubContributionsYearActivity => '过去一年的活动';

  @override
  String get githubTopRepositories => '热门仓库';

  @override
  String get githubByStars => '按星标';

  @override
  String get githubViewAll => '查看全部';

  @override
  String get githubLanguages => '语言';

  @override
  String get githubByRepoCount => '按仓库数量';

  @override
  String get githubLatestRuns => '最近的工作流运行';

  @override
  String get githubNoRepositoriesYet => '还没有仓库。';

  @override
  String get githubNoLanguagesYet => '尚未检测到编程语言。';

  @override
  String get githubNoRunsFound => '在你最近推送的仓库中未找到工作流运行记录。';

  @override
  String get githubNotRefreshedYet => '尚未刷新';

  @override
  String githubUpdated(String when) {
    return '更新于 $when';
  }

  @override
  String get githubProfile => '个人资料';

  @override
  String githubFollowers(String count) {
    return '$count 位关注者';
  }

  @override
  String githubFollowing(String count) {
    return '正在关注 $count 人';
  }

  @override
  String githubCompanySemantic(String name) {
    return '公司 $name';
  }

  @override
  String githubLocationSemantic(String name) {
    return '位置 $name';
  }

  @override
  String githubJoined(String date) {
    return '加入于 $date';
  }

  @override
  String githubAvatarSemantic(String login) {
    return '$login 的头像';
  }

  @override
  String githubCurrentStreakSemantic(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '当前连续 $days 天',
    );
    return '$_temp0';
  }

  @override
  String githubLongestStreakSemantic(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '最长连续 $days 天',
    );
    return '$_temp0';
  }

  @override
  String githubStreakCurrent(String days) {
    return '连续 $days 天';
  }

  @override
  String githubStreakBest(String days) {
    return '最长 $days 天';
  }

  @override
  String get githubCommits => '提交';

  @override
  String githubPrivateCountPlus(String count) {
    return '另有 $count 个私有';
  }

  @override
  String get githubInLastYear => '过去一年';

  @override
  String get githubStarsEarned => '获得的星标';

  @override
  String githubAcrossRepos(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '分布于 $count 个仓库',
    );
    return '$_temp0';
  }

  @override
  String get githubRepositories => '仓库';

  @override
  String githubPrivateCount(String count) {
    return '$count 个私有';
  }

  @override
  String get githubDownloads => '下载';

  @override
  String get githubReleaseAssets => '发布文件';

  @override
  String githubClosedCount(String count) {
    return '$count 个已关闭';
  }

  @override
  String githubOpenCount(String count) {
    return '$count 个未合并';
  }

  @override
  String get githubForks => '复刻';

  @override
  String get githubOfYourRepos => '来自你的仓库';

  @override
  String get githubRecent => '最近';

  @override
  String get githubWorkflowRuns => '工作流运行';

  @override
  String get githubRunStatusInProgress => '进行中';

  @override
  String get githubRunStatusSucceeded => '成功';

  @override
  String get githubRunStatusFailed => '失败';

  @override
  String get githubRunStatusCancelled => '已取消';

  @override
  String get githubRunStatusSkipped => '已跳过';

  @override
  String get githubRunStatusUnknown => '未知';

  @override
  String get githubRepoSortRecentlyPushed => '最近推送';

  @override
  String get githubRepoSortStars => '星标';

  @override
  String get githubRepoFilterSources => '原创';

  @override
  String get githubPrivate => '私有';

  @override
  String get githubPublic => '公开';

  @override
  String get githubFork => '复刻';

  @override
  String get githubArchived => '已归档';

  @override
  String get githubRepoSearchHint => '查找仓库';

  @override
  String get githubRepoSortTooltip => '排序仓库';

  @override
  String get githubReposEmptyTitle => '没有仓库';

  @override
  String get githubReposEmptySubtitle => '当你的账户有仓库后请刷新，或扩大令牌权限范围以包含私有仓库。';

  @override
  String get githubReposNothingMatches => '没有符合此筛选条件的内容';

  @override
  String githubReposNoMatch(String query) {
    return '没有与 \"$query\" 匹配的仓库';
  }

  @override
  String get githubReposTryDifferent => '请尝试其他筛选条件或更短的搜索词。';

  @override
  String githubReposCountOf(int shown, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: '已显示 $shown / $total 个仓库',
    );
    return '$_temp0';
  }

  @override
  String get githubReposStarsInView => '当前显示的星标';

  @override
  String get githubReposDownloadsInView => '当前显示的下载量';

  @override
  String get githubReposSizeInView => '当前显示的大小';

  @override
  String githubStarsCount(String count) {
    return '$count 个星标';
  }

  @override
  String githubForksCount(String count) {
    return '$count 次复刻';
  }

  @override
  String githubOpenIssuesAndPrsCount(String count) {
    return '$count 个未关闭的议题和拉取请求';
  }

  @override
  String githubReleaseDownloadsCount(String count) {
    return '$count 次发布版下载';
  }

  @override
  String githubSizeSemantic(String size) {
    return '大小 $size';
  }

  @override
  String get ghUsageBillingUnavailable => '此令牌无法获取账单数据。';

  @override
  String get ghUsageReconnect => '重新连接';

  @override
  String get ghUsageThisPeriod => '本计费周期';

  @override
  String get ghUsageCopilotUsage => 'Copilot 用量';

  @override
  String ghUsageCopilotSpend(String amount) {
    return '超出包含额度的计费：$amount';
  }

  @override
  String get ghUsageNoCopilotSpend => '未产生超出包含额度的费用。';

  @override
  String get ghUsageStorage => '存储';

  @override
  String get ghUsageStorageSubtitle => 'Actions 构件，仅限私有仓库';

  @override
  String get ghUsageSharedStorage => '共享存储';

  @override
  String ghUsageStoragePartial(int counted, int total) {
    return '统计的是 $total 个私有仓库中最近活跃的 $counted 个。公开仓库从不计量，因此完全不计入。';
  }

  @override
  String get ghUsageStorageSummed =>
      '直接汇总每个私有仓库的 Actions 构件大小——GitHub 没有 Packages 存储的 API，因此不包含在内。';

  @override
  String get ghUsagePackagesBandwidth => 'Packages 带宽';

  @override
  String get ghUsageWorkflowCompute => '工作流计算';

  @override
  String get ghUsageActionsSubtitle => 'GitHub Actions 分钟数';

  @override
  String get ghUsageActionsMinutes => 'Actions 分钟数';

  @override
  String get ghUsageUnitMinutes => '分钟';

  @override
  String ghUsageMinutesBilled(String minutes) {
    return '超出额度计费 $minutes 分钟。';
  }

  @override
  String get ghUsageAdjustAllowances => '调整你的额度';

  @override
  String get ghUsageFootnote =>
      'GitHub 会报告用量，但并不总是提供对应的额度。没有进度条的仪表正在等待你在账单页面上查看的数据。';

  @override
  String get ghUsageDaysLeft => '本周期剩余天数';

  @override
  String get ghUsageUntilReset => '直到仪表重置';

  @override
  String get ghUsageBilledThisPeriod => '本期计费';

  @override
  String get ghUsageBeyondIncluded => '超出包含额度';

  @override
  String get ghUsageUsageLines => '用量明细';

  @override
  String get ghUsageProductsWithActivity => '有活动的产品';

  @override
  String get ghUsageByRunner => '按运行器';

  @override
  String get ghUsageNoBillable => '本期未报告任何可计费用量。';

  @override
  String get ghUsageConnectForBreakdown => '连接一个可读取账单的令牌即可查看明细。';

  @override
  String get ghUsageBreakdownTitle => '用量明细';

  @override
  String get ghUsageBreakdownSubtitle => '按产品汇总本计费周期的用量';

  @override
  String get ghUsageColProduct => '产品';

  @override
  String get ghUsageColQuantity => '数量';

  @override
  String get ghUsageColBilled => '计费';

  @override
  String get mcAll => '全部';

  @override
  String get mcMetricDownloads => '下载量';

  @override
  String get mcMetricFollowers => '关注者';

  @override
  String get mcMetricViews => '浏览量';

  @override
  String mcChartSemantics(
    String metric,
    String fromDate,
    String toDate,
    String low,
    String high,
  ) {
    return '$fromDate 至 $toDate 的$metric：从 $low 到 $high';
  }

  @override
  String mcChartValueWithMetric(String count, String metric) {
    return '$count $metric';
  }

  @override
  String mcGainSemantics(int days, String peak) {
    return '$days 天的每日增长，峰值为 $peak';
  }

  @override
  String mcGainTooltip(String count) {
    return '+$count 次下载';
  }

  @override
  String get mcChartNoHistory => '暂无历史记录';

  @override
  String get mcChartOneDay => '目前只记录了一天';

  @override
  String get mcChartCollecting =>
      '这些平台只公布累计总数而不提供历史数据，因此 luma 每天记录一个数据点。有两个数据点后才会显示折线。';

  @override
  String get mcViewProjects => '项目';

  @override
  String get mcViewTrends => '趋势';

  @override
  String get mcPlatformSettings => '平台设置';

  @override
  String get mcViaEmbeddedBrowser => '通过内置浏览器';

  @override
  String mcReadingPlatform(String platform) {
    return '正在读取 $platform…';
  }

  @override
  String get mcCombinedLibrary => '合并库';

  @override
  String get mcCombinedLibrarySubtitle => 'CurseForge 与 Modrinth 的合计。';

  @override
  String get mcCurseforgeModrinthCombined => 'CurseForge 与 Modrinth 合计';

  @override
  String get mcTotalDownloads => '下载总数';

  @override
  String get mcAcrossBothPlatforms => '两个平台合计';

  @override
  String get mcLast30Days => '近 30 天';

  @override
  String get mcDownloadsGained => '新增下载';

  @override
  String get mcStillCollecting => '仍在收集';

  @override
  String get mcFollowersCaption => '关注者与点赞';

  @override
  String mcProjectsSplit(int cf, int mr) {
    return '$cf CF · $mr MR';
  }

  @override
  String get mcNothingToShowYet => '暂无内容可显示。';

  @override
  String mcSemDownloads(int count) {
    return '$count 次下载';
  }

  @override
  String mcSemFollowers(int count) {
    return '$count 位关注者';
  }

  @override
  String mcSemViews(int count) {
    return '$count 次浏览';
  }

  @override
  String mcProjectsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个项目',
    );
    return '$_temp0';
  }

  @override
  String mcUpdatedRelative(String when) {
    return '更新于 $when';
  }

  @override
  String get mcSetUp => '设置';

  @override
  String get mcSetUpPlatforms => '设置平台';

  @override
  String get mcStateNotSetUp => '未设置';

  @override
  String get mcStateConnected => '已连接';

  @override
  String get mcStateUnavailable => '不可用';

  @override
  String get mcPmcKeptSeparate => '单独显示——PMC 统计的是浏览量，其皮肤、博客和建筑不是模组。';

  @override
  String get mcPmcAddUsername => '添加你的 Planet Minecraft 用户名即可将其纳入统计。';

  @override
  String get mcPmcApproximate =>
      'Planet Minecraft 在列表页会将超过一千的浏览量和下载量取整（如“1.1k”），因此这些总数是近似值。钻石和收藏数是精确的。';

  @override
  String get mcPmcViewsDownloadsOverTime => '随时间变化的浏览量与下载量';

  @override
  String get mcRecordedOnePointPerDay => '由 luma 记录，每天一个数据点';

  @override
  String get mcApproximate => '近似值';

  @override
  String get mcAcrossSubmissions => '所有投稿合计';

  @override
  String get mcExact => '精确';

  @override
  String get mcDiamonds => '钻石';

  @override
  String get mcFavourites => '收藏';

  @override
  String mcFavouritesCount(int count) {
    return '$count 次收藏';
  }

  @override
  String mcSubmissionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 份投稿',
    );
    return '$_temp0';
  }

  @override
  String get mcFindProject => '查找项目';

  @override
  String get mcNoProjectsYet => '暂无项目';

  @override
  String get mcNothingMatchesFilter => '没有符合此筛选的内容';

  @override
  String get mcSetUpToPullProjects => '设置一个平台并刷新，即可导入你的项目。';

  @override
  String get mcTryDifferentFilter => '试试其他平台或更简短的搜索词。';

  @override
  String get mcBadgeRounded => '已取整';

  @override
  String get mcDownloadsOverTime => '随时间变化的下载量';

  @override
  String get mcHoverBarTopProjects => '将鼠标悬停在柱状图上可查看当天的热门项目';

  @override
  String get mcDownloadsGainedPerDay => '每日新增下载';

  @override
  String mcPlatformDownloads(String platform) {
    return '$platform 下载量';
  }

  @override
  String get mcPmcViews => 'PMC 浏览量';

  @override
  String get mcPmcApproximateSubtitle => '近似值——PMC 会将超过一千的数字取整';

  @override
  String get mcPmcDownloads => 'PMC 下载量';

  @override
  String mcSinceDate(String date) {
    return '自 $date 起';
  }

  @override
  String get mcSetupTitle => '追踪你的 Minecraft 内容';

  @override
  String get mcSetupSubtitle =>
      '将 CurseForge、Modrinth 和 Planet Minecraft 汇集到一个面板中——下载量、关注者、浏览量及随时间变化的趋势。';

  @override
  String get mcReqModrinthTitle => 'Modrinth——仅需用户名';

  @override
  String get mcReqModrinthBody => '总数是公开的。令牌可选，仅用于解锁真实的下载历史。';

  @override
  String get mcReqCurseforgeTitle => 'CurseForge——需要 API 密钥';

  @override
  String get mcReqCurseforgeBody =>
      'CurseForge 不提供匿名访问。请添加一个密钥，并填写你的数字作者 ID 或单个项目链接。';

  @override
  String get mcReqPmcTitle => 'Planet Minecraft——仅需用户名';

  @override
  String get mcReqPmcBody =>
      'PMC 没有 API，因此 luma 通过内置浏览器读取你的公开资料。仅限 Windows 和 Android。';

  @override
  String get mcSetupPlatformsTitle => 'Minecraft 平台';

  @override
  String get mcSetupModrinthNote => '公开——只需要一个用户名。';

  @override
  String get mcSetupModrinthUsername => 'Modrinth 用户名';

  @override
  String get mcSetupModrinthUsernameHint => '例如 jellysquid3';

  @override
  String get mcSetupModrinthToken => '访问令牌（可选）';

  @override
  String get mcSetupModrinthTokenHelper =>
      '仅在需要真实下载历史时才需要。没有它，luma 会根据每日快照自行绘制图表。';

  @override
  String get mcSetupModrinthTokenLink => 'Modrinth 令牌设置';

  @override
  String get mcSetupCurseNote => '需要 API 密钥——没有密钥，CurseForge 不会返回任何内容。';

  @override
  String get mcSetupCurseKey => 'CurseForge API 密钥';

  @override
  String get mcSetupCurseKeyHint => '来自 Studios 控制台的 x-api-key';

  @override
  String get mcSetupCurseKeysLink => 'CurseForge API 密钥';

  @override
  String get mcSetupTestingKey => '测试中…';

  @override
  String get mcSetupTestKey => '测试密钥';

  @override
  String get mcSetupEnterKeyFirst => '请先输入密钥。';

  @override
  String get mcSetupKeyWorks => '密钥有效——CurseForge 返回了 HTTP 200。';

  @override
  String get mcSetupAuthorId => '作者 ID（可选）';

  @override
  String get mcSetupAuthorIdHint => '数字 ID，例如 123456';

  @override
  String get mcSetupAuthorIdHelper =>
      'CurseForge 按数字 ID 筛选，不提供按用户名查找。可留空，改为逐个跟踪项目。';

  @override
  String get mcSetupTrackTitle => '跟踪单个项目';

  @override
  String get mcSetupTrackHint => '粘贴 CurseForge 项目的 URL 或 slug';

  @override
  String get mcSetupTrack => '跟踪';

  @override
  String mcSetupNowTracking(String name) {
    return '现在正在跟踪 $name。';
  }

  @override
  String mcSetupStopTracking(String id) {
    return '停止跟踪 #$id';
  }

  @override
  String get mcSetupCurseConsole => 'CurseForge 控制台';

  @override
  String get mcSetupPmcNote => '没有 API——通过内嵌浏览器读取你的公开资料。';

  @override
  String get mcSetupPmcUsername => 'Planet Minecraft 用户名';

  @override
  String get mcSetupPmcUsernameHint => '例如 cyprezz';

  @override
  String get mcSetupPmcUnsupported =>
      '此平台没有内嵌浏览器引擎，因此无法在此读取 Planet Minecraft。Windows 和 Android 可以。';

  @override
  String get mcSetupPrivacy => '每个密钥都在本设备上加密，且仅发送到其所属的平台。没有任何内容会发送到 luma 服务器。';

  @override
  String get mcSetupDisconnectAll => '全部断开';

  @override
  String get mcSetupDisconnectTitle => '断开所有平台？';

  @override
  String get mcSetupDisconnectBody =>
      '已保存的密钥、缓存的数字以及 luma 记录的下载历史都将从本设备删除。历史数据无法重新获取——CurseForge 和 Planet Minecraft 不提供过往数据。';

  @override
  String get accountOverviewKeepIt => '保留';

  @override
  String get accountOverviewDisconnect => '断开连接';

  @override
  String get accountOverviewOneTimeSetup => '一次性设置';

  @override
  String get pmcBrowserNotReady => '内嵌浏览器尚未就绪。';

  @override
  String get pmcDidNotFinishLoading =>
      'Planet Minecraft 未能加载完成。Cloudflare 可能正在对此设备进行验证。';

  @override
  String get spotifyConnectTitle => '连接 Spotify';

  @override
  String get spotifyAccountSettingsTitle => 'Spotify 账户设置';

  @override
  String spotifyConnectedAs(String name) {
    return '已连接为 $name。';
  }

  @override
  String get spotifyDisconnectNote => '断开连接会从本设备删除已保存的收听总时长。';

  @override
  String get spotifyClientIdLabel => 'Spotify 客户端 ID';

  @override
  String get spotifyClientIdHint => '粘贴你的客户端 ID';

  @override
  String get spotifySetupSteps =>
      '1. 在 Spotify 开发者控制台（Web API）中创建一个应用。\n2. 将 http://127.0.0.1:8888/callback 和 http://127.0.0.1/callback 都添加为重定向 URI。保留带 8888 端口的 URI，以兼容现有设置；当 8888 端口被占用时，不含端口的 URI 可让 luma 自动使用空闲端口。\n3. 在此粘贴应用的客户端 ID，然后通过浏览器登录。开发模式的应用需要 Spotify Premium。';

  @override
  String get spotifyOpenDashboard => '打开 Spotify 开发者控制台';

  @override
  String get spotifyTokensNote => '令牌保存在本设备的安全存储中。luma 直接读取你的 Spotify 数据。';

  @override
  String get spotifyReconnect => '重新连接';

  @override
  String get spotifySignIn => '使用 Spotify 登录';

  @override
  String get spotifyEmptyTitle => '连接你的 Spotify 账户';

  @override
  String get spotifyEmptySubtitle => '查看你最常听的艺人和歌曲、最近播放、已保存的歌曲、播放列表以及个人资料统计。';

  @override
  String get spotifyStatFollowers => '关注者';

  @override
  String get spotifyStatSavedTracks => '已保存的歌曲';

  @override
  String get spotifyStatPlaylists => '播放列表';

  @override
  String get spotifyStatTrackedMinutes => '跟踪的分钟数';

  @override
  String spotifyMinutesShort(int count) {
    return '$count 分钟';
  }

  @override
  String get spotifyWaitingForPlays => '等待最近的播放记录';

  @override
  String spotifyFromDate(String date) {
    return '自 $date 起';
  }

  @override
  String get spotifyEstimateNote =>
      '根据 Spotify 可用的近期播放中完整的歌曲时长估算。请定期刷新以保持总数最新。';

  @override
  String get spotifyFavoritesTitle => '你的最爱';

  @override
  String get spotifyFavoritesSubtitle => '所选时段的 Spotify 排行';

  @override
  String get spotifyRangeShort => '最近 4 周';

  @override
  String get spotifyRangeMedium => '最近 6 个月';

  @override
  String get spotifyRangeLong => '长期';

  @override
  String spotifyUpdatedAgo(String time) {
    return '更新于 $time';
  }

  @override
  String get spotifyRefreshToLoad => '刷新以加载你的 Spotify 统计数据。';

  @override
  String get spotifyTopArtists => '热门艺人';

  @override
  String get spotifyTopTracks => '热门歌曲';

  @override
  String get spotifyRecentlyPlayed => '最近播放';

  @override
  String get spotifyNoTopArtists => '此时段没有可用的热门艺人。';

  @override
  String get spotifyNoTopTracks => '此时段没有可用的热门歌曲。';

  @override
  String get spotifyNoRecentTracks => '没有可用的最近歌曲。';

  @override
  String get youtubeAnalyticsLoading => '正在加载分析数据…';

  @override
  String get youtubeAnalyticsEmpty => '暂无分析数据。刷新以获取最近 90 天的数据。';

  @override
  String get youtubeMetricViews => '观看次数';

  @override
  String get youtubeMetricWatchTime => '观看时长';

  @override
  String get youtubeLast90Days => '最近 90 天';

  @override
  String get youtubeLast90DaysCaption => '最近 90 天';

  @override
  String get youtubeWatchTimeSubtitle => '观看分钟数，最近 90 天';

  @override
  String get youtubeUnitViews => '次观看';

  @override
  String get youtubeUnitMinutes => '分钟';

  @override
  String get youtubeAvgViewDuration => '平均观看时长';

  @override
  String get youtubeNetSubscribers => '净增订阅者';

  @override
  String get youtubeTrafficSources => '流量来源';

  @override
  String get youtubeTrafficSourcesSubtitle => '观看次数的来源，最近 90 天';

  @override
  String get youtubeNoTrafficData => '暂无流量数据。';

  @override
  String get youtubeChartNotEnoughData => '数据还不够。';

  @override
  String youtubeChartSemantics(
    String unit,
    String start,
    String end,
    String low,
    String high,
  ) {
    return '$start 至 $end 的$unit：$low 至 $high';
  }

  @override
  String youtubeChartTooltip(String value, String unit, String date) {
    return '$value $unit\n$date';
  }

  @override
  String get youtubeReconnectTitle => '重新连接 YouTube';

  @override
  String get youtubeYourChannel => '你的频道';

  @override
  String youtubeConnectedAs(String channel) {
    return '已连接为 $channel。重新登录会替换已保存的凭据。';
  }

  @override
  String get youtubeClientId => '客户端 ID';

  @override
  String get youtubeClientSecret => '客户端密钥';

  @override
  String get youtubeCredentialsNote =>
      '这些信息会加密保存在本设备上。连接时会在浏览器中打开 Google 登录页面；你的账户信息不会发送到 luma 服务器。';

  @override
  String get youtubeSignIn => '使用 Google 登录';

  @override
  String get youtubeDisconnectTitle => '断开 YouTube 连接？';

  @override
  String get youtubeDisconnectBody =>
      '已保存的凭据和所有缓存数字都将从本设备删除。你的 Google 账户本身不受影响。';

  @override
  String get youtubeSetupStep1 => '在 Google Cloud Console 中创建一个项目。';

  @override
  String get youtubeSetupStep2 =>
      '在“OAuth consent screen”下，将其设置为 Testing，并将你自己的 Google 账户添加为测试用户。';

  @override
  String get youtubeSetupStep3 =>
      '在“Library”下，启用“YouTube Data API v3”和“YouTube Analytics API”。';

  @override
  String get youtubeSetupStep4 =>
      '在“Credentials”下，创建类型为“Desktop app”的 OAuth 客户端 ID，然后将其 ID 和密钥粘贴到上方。';

  @override
  String get youtubeOpenConsole => '打开 Google Cloud Console';

  @override
  String get youtubeNotRefreshedYet => '尚未刷新';

  @override
  String youtubeUpdatedAgo(String when) {
    return '更新于 $when';
  }

  @override
  String get youtubeSubscribersHidden => '订阅者已隐藏';

  @override
  String youtubeSubscribersCount(String formatted) {
    return '$formatted 位订阅者';
  }

  @override
  String get youtubeSubscriberCountHiddenSemantic => '订阅者数量已隐藏';

  @override
  String youtubeSubscribersExact(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 位订阅者',
    );
    return '$_temp0';
  }

  @override
  String youtubeChannelSince(String date) {
    return '始于 $date';
  }

  @override
  String youtubeChannelCreated(String date) {
    return '频道创建于 $date';
  }

  @override
  String get youtubeChannelButton => '频道';

  @override
  String get youtubeStatTotalViews => '总观看次数';

  @override
  String get youtubeStatAllTime => '全部时间';

  @override
  String get youtubeStatSubscribers => '订阅者';

  @override
  String get youtubeStatHidden => '已隐藏';

  @override
  String get youtubeStatWatchTime => '观看时长';

  @override
  String get youtubeStatLast90Days => '过去 90 天';

  @override
  String get youtubeStatNetSubscribers => '净增订阅者';

  @override
  String get youtubeStatViews => '观看次数';

  @override
  String get youtubeRecentUploads => '最近上传';

  @override
  String get youtubeViewAll => '查看全部';

  @override
  String get youtubeNoVideosYet => '还没有视频。';

  @override
  String youtubeAvatarSemantic(String title) {
    return '$title 的头像';
  }

  @override
  String youtubeViewsExact(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 次观看',
    );
    return '$_temp0';
  }

  @override
  String youtubeLikesExact(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个赞',
    );
    return '$_temp0';
  }

  @override
  String youtubeVideosCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个视频',
    );
    return '$_temp0';
  }

  @override
  String get youtubeSortNewest => '最新';

  @override
  String get youtubeSortMostViewed => '观看最多';

  @override
  String get youtubeSortMostLiked => '点赞最多';

  @override
  String get youtubeUploadsTitle => '上传';

  @override
  String get youtubeTrafficAdvertising => '广告';

  @override
  String get youtubeTrafficAnnotations => '注释';

  @override
  String get youtubeTrafficCampaignCards => '活动卡片';

  @override
  String get youtubeTrafficEndScreens => '结束页';

  @override
  String get youtubeTrafficExternalSites => '外部网站';

  @override
  String get youtubeTrafficEmbeddedPlayer => '嵌入式播放器';

  @override
  String get youtubeTrafficDirectOrUnknown => '直接访问或未知';

  @override
  String get youtubeTrafficNotifications => '通知';

  @override
  String get youtubeTrafficPlaylists => '播放列表';

  @override
  String get youtubeTrafficPromoted => '推广内容';

  @override
  String get youtubeTrafficSuggestedVideos => '推荐视频';

  @override
  String get youtubeTrafficSubscriptionFeed => '订阅源';

  @override
  String get youtubeTrafficChannelPage => '频道页面';

  @override
  String get youtubeTrafficOtherPages => '其他 YouTube 页面';

  @override
  String get youtubeTrafficYoutubeSearch => 'YouTube 搜索';

  @override
  String get youtubeTrafficShortsFeed => 'Shorts 信息流';

  @override
  String get youtubeApiRejectedToken => 'Google 拒绝了访问令牌。';

  @override
  String get youtubeApiForbidden =>
      'Google 拒绝了该请求。该频道可能还没有可用的分析数据，或者需要在你的 Google Cloud 项目中启用此 API。';

  @override
  String youtubeApiHttpStatus(String status) {
    return 'Google 返回了 HTTP $status。';
  }

  @override
  String get youtubeApiNoChannel => '此 Google 账号没有 YouTube 频道。';

  @override
  String get youtubeOAuthTimeout => '等待 Google 重定向返回超时。请重新尝试连接。';

  @override
  String youtubeOAuthDeclined(String error) {
    return 'Google 拒绝了该请求：$error';
  }

  @override
  String get youtubeOAuthStateMismatch => 'Google 的响应与此请求不匹配。';

  @override
  String get youtubeOAuthNoCode => 'Google 没有返回授权码。';

  @override
  String get youtubeOAuthLandingConnected => '已连接';

  @override
  String get youtubeOAuthLandingClose => '你可以关闭此标签页，返回 luma。';

  @override
  String youtubeOAuthRejected(String description) {
    return 'Google 拒绝了该请求：$description';
  }

  @override
  String get youtubeOAuthNoAccessToken => 'Google 没有返回访问令牌。';

  @override
  String get youtubeOAuthNoRefreshToken =>
      'Google 没有返回刷新令牌。请在 myaccount.google.com/permissions 中移除 luma 的访问权限，然后重新尝试连接。';

  @override
  String get youtubeStageChannel => '正在读取你的频道';

  @override
  String get youtubeStageVideos => '正在列出最近的视频';

  @override
  String get youtubeStageAnalytics => '正在获取分析数据';

  @override
  String get youtubeEnterCredentialsFirst => '请先输入客户端 ID 和客户端密钥。';

  @override
  String get youtubeNotConnected => 'YouTube 未连接。';

  @override
  String youtubeWarnVideos(String error) {
    return '无法获取最近的视频：$error';
  }

  @override
  String youtubeWarnAnalytics(String error) {
    return '无法获取分析数据：$error';
  }

  @override
  String get aiDetectorClipboardEmpty => '剪贴板是空的。';

  @override
  String aiDetectorTabHighlights(int count) {
    return '高亮  $count';
  }

  @override
  String aiDetectorTabSignals(int count) {
    return '信号  $count';
  }

  @override
  String get aiDetectorDisclaimer =>
      '启发式风格分析——基于句子长度和用词的计算，并不能证明任何事情。正式的人工写作可能看起来像机器写的；经过编辑的机器输出可能看起来像人写的。带名字的结论依赖于文本本身携带的签名，而签名可能被去除或伪造。统计计算在本设备上完成。登录后，文本还会发送到 luma 服务器进行 AI 模型审查。';

  @override
  String get aiDetectorInputTitle => '审查一段文字';

  @override
  String get aiDetectorInputSubtitle => '风格统计，加上 Claude 水印扫描。';

  @override
  String get aiDetectorOnDevice => '本地运行';

  @override
  String aiDetectorReviewsLeft(int remaining, int limit) {
    return '本周剩余 $remaining/$limit 次 AI 审查';
  }

  @override
  String aiDetectorReviewsCost(int percent) {
    return '每次审查消耗每周限额的 $percent%';
  }

  @override
  String get aiDetectorHint => '粘贴要检查的文字——一篇文章、一封邮件、一条产品评价……';

  @override
  String aiDetectorWordsShort(int words, int minWords) {
    return '已有 $words/$minWords 个词——风格统计还需要多一点文字。';
  }

  @override
  String aiDetectorWordsReady(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个词已准备好审查。',
    );
    return '$_temp0';
  }

  @override
  String get aiDetectorReview => '审查';

  @override
  String get aiDetectorAiLikelihood => 'AI 可能性';

  @override
  String aiDetectorGaugeSemantic(int score, String verdict) {
    return 'AI 可能性 $score（满分 100）。$verdict。';
  }

  @override
  String get aiDetectorWatermarkMatch => '匹配签名';

  @override
  String get aiDetectorSummarySigned =>
      '文本自带签名——扫描发现了携带 Claude 水印的隐藏标记，因此这是来源认定，而不是对风格的猜测。';

  @override
  String aiDetectorSummaryBased(int words, int sentences) {
    return '基于 $words 个词、$sentences 个句子。';
  }

  @override
  String get aiDetectorSummaryShort => '样本较短——请把每个信号当作提示，而非精确测量。';

  @override
  String get aiDetectorStatWords => '词';

  @override
  String get aiDetectorStatSentences => '句子';

  @override
  String get aiDetectorStatAvgWords => '平均每句词数';

  @override
  String get aiDetectorStatFlagged => '标记片段';

  @override
  String get aiDetectorDeepCheckTitle => 'AI 模型审查';

  @override
  String get aiDetectorDeepCheckSignIn =>
      '登录已获批准的 luma 账号，即可让 AI 模型同时审查文本。下方是本地分析结果。';

  @override
  String get aiDetectorDeepCheckReading => 'AI 模型正在阅读文本……';

  @override
  String aiDetectorDeepCheckExhausted(int percent) {
    return '本周的免费审查次数已用完。消耗每周 Luma AI 限额的 $percent% 即可再进行一次。';
  }

  @override
  String get aiDetectorDeepCheckIntro => '根据 AI 模型判断，文本在哪些地方、以何种方式读起来像 AI 生成。';

  @override
  String aiDetectorChargeExchanged(int percent) {
    return '根据 AI 模型判断，文本在哪些地方、以何种方式读起来像 AI 生成。已消耗每周限额的 $percent%。';
  }

  @override
  String aiDetectorChargeUsed(int used, int included) {
    return '根据 AI 模型判断，文本在哪些地方、以何种方式读起来像 AI 生成。本周已使用 $used/$included 次免费审查。';
  }

  @override
  String get aiDetectorRunReview => '运行 AI 审查';

  @override
  String aiDetectorExchangeWeekly(int percent) {
    return '消耗每周限额的 $percent%';
  }

  @override
  String aiDetectorPassageSemantic(int percent, String passage) {
    return 'AI 生成可能性 $percent%：$passage';
  }

  @override
  String aiDetectorHighlightSemantic(String note, String passage) {
    return '$note：$passage';
  }

  @override
  String get aiDetectorNothingFlagged => '没有标记任何内容';

  @override
  String get aiDetectorNothingFlaggedBody =>
      '没有套话、没有隐藏字符，也没有公式化的开头。这段文字的每一部分读起来都像是人手写的。';

  @override
  String get aiDetectorHighlightsTitle => '检查命中的所有内容，原位标出';

  @override
  String get aiDetectorHighlightsLegend =>
      '每个标记的样式取决于其权重，而不仅是颜色：波浪线表示签名，实线表示强特征，点线表示弱特征。';

  @override
  String aiDetectorTruncated(int limit) {
    return '仅显示前 $limit 个字符。下方的评分和信号针对整个文本。';
  }

  @override
  String get aiDetectorSignalsNothing => '没有触发任何可疑项——句长多变，没有套话，也没有水印。读起来像人写的。';

  @override
  String get aiDetectorQuietChecks => '无结果的检查';

  @override
  String aiDetectorQuietOneWay(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 项检查未发现任何问题——短横线表示该检查只会对文本产生不利判断，因此未发现问题时它并不给出结论',
    );
    return '$_temp0';
  }

  @override
  String aiDetectorQuietNothing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 项检查未发现值得标记的内容',
    );
    return '$_temp0';
  }

  @override
  String get aiDetectorMatch => '匹配';

  @override
  String get aiReviewSignInRequired => '请登录已获批准的 luma 账户以使用深度检测。';

  @override
  String get aiReviewUnreachable => '无法连接 luma 服务器，请检查网络连接后重试。';

  @override
  String aiReviewFailedStatus(int status) {
    return '深度检测失败（HTTP $status）。';
  }

  @override
  String get aiReviewMalformed => '服务器返回的审查结果格式不正确。';

  @override
  String aiUsageSyncOsDevice(String os) {
    return '$os 设备';
  }

  @override
  String get aiUsageSyncAnotherDevice => '其他设备';

  @override
  String get aiAgentHeader => '智能体构建器';

  @override
  String aiAgentHeaderCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个智能体',
    );
    return '$_temp0 · 可复用于 Codex、Claude Code 和 opencode 的专家';
  }

  @override
  String get aiAgentNew => '新建智能体';

  @override
  String get aiAgentEmptyTitle => '还没有智能体';

  @override
  String get aiAgentEmptyBody => '为重复性的工作配一位专属专家。';

  @override
  String get aiAgentCreate => '创建智能体';

  @override
  String get aiAgentSpecialistSubtitle => '专家智能体';

  @override
  String get aiAgentDeleteTitle => '删除智能体？';

  @override
  String aiAgentDeleteBody(String name) {
    return '“$name”将从 Luma 中移除。';
  }

  @override
  String get aiAgentSaved => '智能体已保存';

  @override
  String aiAgentPromptCopied(String target) {
    return '提示词已复制，请粘贴到 $target';
  }

  @override
  String aiAgentExportDialogTitle(String target, String file) {
    return '导出 $target $file';
  }

  @override
  String aiAgentExported(String target, String file) {
    return '已导出 $target $file';
  }

  @override
  String aiAgentChooseProjectFolder(String target) {
    return '选择 $target 的项目文件夹';
  }

  @override
  String aiAgentReplaceTitle(String file) {
    return '替换现有的 $file？';
  }

  @override
  String aiAgentReplaceBody(String path) {
    return '此项目中已存在 $path。';
  }

  @override
  String get aiAgentReplace => '替换';

  @override
  String aiAgentInstalledAt(String path) {
    return '已安装到 $path';
  }

  @override
  String get aiAgentEdit => '编辑智能体';

  @override
  String get aiAgentDeleteTooltip => '删除智能体';

  @override
  String get aiAgentNameHint => 'Flutter 代码审查员';

  @override
  String get aiAgentFieldDescription => '简短描述';

  @override
  String get aiAgentDescriptionHint => '这个专家的用途';

  @override
  String get aiAgentFieldModel => '首选模型（可选）';

  @override
  String get aiAgentModelHint =>
      'Claude Code 用 sonnet，opencode 用 anthropic/claude-sonnet-5';

  @override
  String get aiAgentFieldInstructions => '指令';

  @override
  String get aiAgentInstructionsHint => '你是一名专家…\n\n描述任务、边界和推理方式。';

  @override
  String get aiAgentFieldOutput => '输出格式（可选）';

  @override
  String get aiAgentOutputHint => '按严重程度分组的发现，附文件和行号';

  @override
  String get aiAgentLibraryContext => '资料库上下文';

  @override
  String get aiAgentLibraryContextHelp => '复制或导出此智能体时，会一并包含所选笔记。';

  @override
  String get aiAgentLibraryEmpty => '请先在“资料库”标签页中创建 Markdown 笔记。';

  @override
  String get aiAgentUseWith => '用于';

  @override
  String get aiAgentCopyPrompt => '复制提示词';

  @override
  String aiAgentExportFile(String file) {
    return '导出 $file';
  }

  @override
  String aiAgentInstallFor(String target) {
    return '为 $target 安装';
  }

  @override
  String get aiAgentSave => '保存智能体';

  @override
  String get aiUsageSaving => '正在保存…';

  @override
  String get aiMarkdownNoteLabel => 'Markdown 笔记';

  @override
  String get aiLibrarySaved => 'Markdown 笔记已保存';

  @override
  String get aiLibraryImportTitle => '导入 Markdown 笔记';

  @override
  String aiLibraryImported(String name) {
    return '已导入 $name，保存后即可加入资料库';
  }

  @override
  String get aiLibraryExportTitle => '导出 Markdown 笔记';

  @override
  String aiLibraryExported(String name) {
    return '已导出 $name';
  }

  @override
  String get aiLibraryDeleteTitle => '删除 Markdown 笔记？';

  @override
  String aiLibraryDeleteBody(String title) {
    return '“$title”将从资料库中移除。';
  }

  @override
  String get aiLibraryHeader => 'Markdown 资料库';

  @override
  String aiLibraryHeaderCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 条笔记',
    );
    return '$_temp0 · 可复用于智能体的上下文';
  }

  @override
  String get aiLibraryNewNote => '新建笔记';

  @override
  String get aiLibraryEmptyTitle => '资料库是空的';

  @override
  String get aiLibraryEmptyBody => '在这里保存提示词、项目上下文和检查清单。';

  @override
  String get aiLibraryCreateNote => '创建笔记';

  @override
  String get aiLibraryNewEditorTitle => '新建 Markdown 笔记';

  @override
  String get aiLibraryEditNote => '编辑笔记';

  @override
  String get aiLibraryExportMdTooltip => '导出 .md';

  @override
  String get aiLibraryDeleteNoteTooltip => '删除笔记';

  @override
  String get aiLibraryTitleHint => '项目约定';

  @override
  String get aiLibraryFieldTags => '标签';

  @override
  String get aiLibraryTagsHint => 'flutter, 约定, 项目';

  @override
  String get aiLibraryContent => '内容';

  @override
  String get aiLibraryNothingWritten => '还没有内容。';

  @override
  String get aiLibraryBodyHint => '# 指令\n\n用 Markdown 编写可复用的上下文…';

  @override
  String get aiLibrarySaveNote => '保存笔记';

  @override
  String get aiUsageNoLogsTitle => '未找到本地 AI 用量日志';

  @override
  String get aiUsageNoLogsSubtitle =>
      'AI 用量会读取本设备上 Claude Code（~/.claude/projects）、Codex CLI（~/.codex/sessions）、Antigravity（~/.gemini/antigravity）、OpenCode（~/.local/share/opencode）和 Freebuff（~/.config/freebuff-desktop/projects）的会话日志，并记录 luma 自带助手的每次调用。除非你在设置中开启 AI 用量同步，否则数据不会离开本设备；开启后还会汇总你其他设备的用量。请先在这里使用其中一个工具，然后重新扫描。';

  @override
  String get aiUsageRescan => '重新扫描';

  @override
  String get aiUsageClaudeProjectsTitle => 'Claude Projects 用量';

  @override
  String get aiUsageClaudeProjectsHint =>
      'Claude Projects 线程在云端运行，只有当线程把用量导出到此文件夹后才会显示在这里。创建后，请在 Claude 桌面应用中添加该文件夹，以便线程写入。';

  @override
  String get aiUsageClaudeProjectsCreate => '创建文件夹';

  @override
  String get aiUsageClaudeProjectsOpen => '打开文件夹';

  @override
  String get aiUsageClaudeProjectsCopyPath => '复制路径';

  @override
  String get aiUsageClaudeProjectsCreated => '文件夹已创建';

  @override
  String get aiUsageClaudeProjectsFailed => '无法创建文件夹';

  @override
  String get aiUsageSettingsTitle => '用量设置';

  @override
  String get aiUsageCombineByCompany => '按公司合并模型';

  @override
  String get aiUsageCombineByCompanyHint => '将同一公司的所有模型合并为一行';

  @override
  String get aiUsageSorting => '排序';

  @override
  String get aiUsageSortingHint => '每个表格和图表的排序依据';

  @override
  String get aiUsageSortModels => '模型（饼图 + 表格）';

  @override
  String get aiUsageSortProjects => '热门项目';

  @override
  String get aiUsageSortProviders => '提供商（OpenCode）';

  @override
  String get aiUsageRescanTooltip => '重新扫描本地 AI 用量日志';

  @override
  String get aiUsageDisplaySettingsTooltip => '用量显示设置';

  @override
  String aiUsageStatusUpToDate(String time, String synced) {
    return '已是最新 · $time$synced';
  }

  @override
  String aiUsageStatusNewTurns(int count, String time, String synced) {
    return '$count 个新轮次 · $time$synced';
  }

  @override
  String aiUsageStatusSyncedDevices(int count) {
    return ' · 含其他 $count 台设备';
  }

  @override
  String get aiUsageDevicesTooltipHeader => '各设备用量合计：';

  @override
  String get aiUsageThisDevice => '本设备';

  @override
  String aiUsageDeviceLine(String name, int count, String synced) {
    return '$name · $count 轮 · 同步于 $synced';
  }

  @override
  String get aiUsageSourceAntigravityEst => 'Antigravity（估算）';

  @override
  String get aiUsageNoUsageTitle => '此时间范围内没有用量记录';

  @override
  String get aiUsageNoUsageSubtitle => '请尝试更长的时间范围，或使用受支持的工具后重新扫描。';

  @override
  String aiUsageNoUsageSourceSubtitle(String source) {
    return '请尝试更长的时间范围，或使用 $source 后重新扫描。';
  }

  @override
  String get aiUsageTotalTokens => '总 token 数';

  @override
  String get aiUsageTotalTokensTooltip =>
      '仅计入新 token：输入 + 输出 + 首次缓存写入。不包括缓存读取（见对应卡片）。长会话几乎每轮都会重复读取不断增长的上下文，如果计入，会把同一段对话反复统计。';

  @override
  String get aiUsageCacheReads => '缓存读取';

  @override
  String get aiUsageCacheReadsTooltip =>
      '时间范围内所有轮次重复读取的缓存上下文：真实存在且计费，但折扣很大，并且不计入“总 token 数”，因为它是对已有内容的复用，而非新内容。';

  @override
  String get aiUsageEstCost => '估算费用';

  @override
  String get aiUsageEstCostTooltip =>
      '按 API 费率估算的费用，包括以折扣价计算的缓存读写。因此它反映的用量比单独的“总 token 数”更多。订阅套餐（Max/Pro）的计费方式与这种按 token 的估算不同。';

  @override
  String get aiUsageTurns => '轮次';

  @override
  String get aiUsageSessions => '会话';

  @override
  String get aiUsageTopCompany => '主要公司';

  @override
  String get aiUsageTopModel => '主要模型';

  @override
  String get aiUsageUnbillableNote => '* 不包括超出其提供商已知定价的模型用量';

  @override
  String get aiUsageAntigravityNote =>
      'Antigravity 的数字根据消息长度估算，它不会在本地记录真实的 token 用量，因此不像 Claude Code/Codex CLI 那样精确。费用（标有 ~）仅对可识别的 Gemini/Claude 模型显示，且比另外两个来源更粗略。';

  @override
  String get aiUsagePickWiderRange => '选择更长的时间范围以查看每日明细';

  @override
  String get aiUsageCompanies => '公司';

  @override
  String get aiUsageProviders => '服务商';

  @override
  String aiUsageProviderViaOpenRouter(String provider) {
    return '$provider（通过 OpenRouter）';
  }

  @override
  String get aiUsageModels => '模型';

  @override
  String aiUsageSortedBy(String metric) {
    return '按$metric排序';
  }

  @override
  String get aiUsageSwitchToAllHeatmap => '切换到“全部”以查看年度贡献热图';

  @override
  String get aiUsageLongestSession => '最长会话';

  @override
  String get aiUsagePriciestSession => '最贵会话';

  @override
  String get aiUsageLongestStreak => '最长连续天数';

  @override
  String aiUsageStreakDays(int count) {
    return '$count 天';
  }

  @override
  String aiUsageDurationDaysHours(int days, int hours) {
    return '$days 天 $hours 小时';
  }

  @override
  String aiUsageDurationHoursMinutes(int hours, int minutes) {
    return '$hours 小时 $minutes 分钟';
  }

  @override
  String aiUsageDurationMinutes(int minutes) {
    return '$minutes 分钟';
  }

  @override
  String get aiUsageOther => '其他';

  @override
  String aiUsageTooltipDay(
    String day,
    String input,
    String output,
    String cacheRead,
    String cacheWrite,
    String cost,
  ) {
    return '$day\n输入：$input\n输出：$output\n缓存读取：$cacheRead\n缓存写入：$cacheWrite\n$cost';
  }

  @override
  String get aiUsageInput => '输入';

  @override
  String get aiUsageOutput => '输出';

  @override
  String get aiUsageCacheWrite => '缓存写入';

  @override
  String get aiUsageChartTitle => '使用趋势';

  @override
  String get aiUsageChartDay => '日';

  @override
  String get aiUsageChartWeek => '周';

  @override
  String get aiUsageChartMonth => '月';

  @override
  String aiUsageChartAverage(String value) {
    return '平均 $value';
  }

  @override
  String get aiUsageChartToggleSeries => '点击显示或隐藏';

  @override
  String get aiUsageChartNoData => '此期间无使用记录';

  @override
  String get aiUsageAvgHourly => '每小时平均分布';

  @override
  String get aiUsageAnthropicPeakTooltip =>
      'Anthropic 于 2026 年 3 月为 Claude Code 公布了这一时段；Pro/Max 的限速削减已于 2026 年 5 月 6 日取消，但这些时段仍被广泛提及。';

  @override
  String aiUsageAnthropicPeak(String start, String end) {
    return 'Anthropic 高峰：$start–$end';
  }

  @override
  String get aiUsageHourlyHint =>
      '时间范围内各天的每小时 token 平均数，按本地时间显示。高亮柱位于上述时段内（工作日太平洋时间 5–11 点）。';

  @override
  String aiUsageHourlyTooltip(String hour, String tokens, String turns) {
    return '$hour\n平均每天 $tokens 个 token\n平均每天 $turns 轮';
  }

  @override
  String get aiUsageNoProjectData => '此时间范围内没有项目数据';

  @override
  String aiUsageTopProjectsBy(String metric) {
    return '按$metric排列的热门项目';
  }

  @override
  String get aiUsageProjectSourceNote =>
      '仅适用于 Claude Code、Codex CLI 和 OpenCode。Antigravity 没有可靠的项目来源，因此归入“未知项目”。';

  @override
  String get aiUsageUnknownProject => '未知项目';

  @override
  String aiUsageProjectTooltip(
    String input,
    String output,
    int turns,
    int sessions,
  ) {
    return '输入：$input · 输出：$output\n$turns 轮 · $sessions 个会话';
  }

  @override
  String get aiUsageNoProviderData => '此时间范围内没有提供商数据';

  @override
  String aiUsageProvidersBy(String metric) {
    return '按$metric排列的提供商';
  }

  @override
  String get aiUsageProvidersHint =>
      '每一轮 OpenCode 请求被路由到的提供商。每个提供商都按普通付费 API 密钥的方式定价，包括 OpenCode 自身的“免费”模型，以及本应用未专门支持的任何提供商。两者都按估算费率显示，而不是照单全收或显示为不适用。真正运行在你自己硬件上的提供商（Ollama、llama.cpp 等）仍会显示真实的 \$0.00。';

  @override
  String aiUsageModelCount(int count) {
    return '$count 个模型';
  }

  @override
  String aiUsageProviderTooltip(
    String input,
    String output,
    String cacheRead,
    int turns,
    String models,
  ) {
    return '输入：$input · 输出：$output\n缓存读取：$cacheRead\n$turns 轮 · $models';
  }

  @override
  String get aiUsageNotApplicable => '不适用';

  @override
  String get aiUsageCompany => '公司';

  @override
  String get aiUsageModel => '模型';

  @override
  String get aiUsageCompanyHeaderTip => '所用模型由哪家公司开发';

  @override
  String get aiUsageModelHeaderTip => '使用了哪个模型，以及来自哪个本地工具';

  @override
  String get aiUsageTurnsHeaderTip => '使用该模型进行的独立 AI 回复（API 调用）次数';

  @override
  String get aiUsageTokens => 'Token';

  @override
  String get aiUsageTokensHeaderTip =>
      '仅计入新 token：输入 + 输出 + 首次缓存写入。不包括缓存读取（对先前上下文的重复复用）。该数值见上方的“缓存读取”卡片。';

  @override
  String get aiUsageCost => '费用';

  @override
  String get aiUsageCostHeaderTip =>
      '提供商为 luma 调用报告的美元费用（如有）；否则为按模型或厂商 API 费率的估算。“不适用”表示无法确定费用。';

  @override
  String get aiUsageHeatmapTitle => '贡献热图';

  @override
  String get aiUsageHeatmapHint => '过去一年每日 token 强度，悬停某天查看详情。';

  @override
  String get aiUsageNoUsageYet => '尚无用量记录';

  @override
  String aiUsageHeatmapCellTooltip(String date, String tokens, String cost) {
    return '$date\n$tokens 个 token · $cost';
  }

  @override
  String aiUsageHeatmapEmptyTooltip(String date) {
    return '$date\n无用量';
  }

  @override
  String get aiUsageLess => '较少';

  @override
  String get aiUsageSectionUsage => 'AI 用量';

  @override
  String get aiUsageSectionUsageBlurb => '你自己的令牌消耗';

  @override
  String get aiUsageSectionLeaderboard => '排行榜';

  @override
  String get aiUsageSectionLeaderboardBlurb => '所有模型排名';

  @override
  String get aiUsageSectionOpenSource => '开源';

  @override
  String get aiUsageSectionOpenSourceBlurb => '你的硬件能运行什么';

  @override
  String get aiUsageSectionLibrary => '资料库';

  @override
  String get aiUsageSectionLibraryBlurb => '可复用的 Markdown 上下文';

  @override
  String get aiUsageSectionAgents => '代理';

  @override
  String get aiUsageSectionAgentsBlurb => 'Codex、Claude Code 与 opencode';

  @override
  String get aiUsageSectionTests => '测试';

  @override
  String get aiUsageSectionTestsBlurb => '进行中的实验';

  @override
  String get aiUsageSectionAssets => '资源';

  @override
  String get aiUsageSectionAssetsBlurb => '可免费使用';

  @override
  String get aiUsageSectionDatasets => '数据集';

  @override
  String get aiUsageSectionDatasetsBlurb => '应用和游戏数据库';

  @override
  String get cs2DatasetSubtitle => 'T 方走向';

  @override
  String get cs2DatasetDescription =>
      '比较 A 点、B 点和其他回合。导入回放时，采用成功安放的位置，或最后一次尝试安放的位置。';

  @override
  String get cs2DatasetPublished => '已发布数据库';

  @override
  String get cs2DatasetPrivate => '我的私有数据库';

  @override
  String get cs2DatasetMap => '地图';

  @override
  String get cs2DatasetPrevious => 'T 方上一回合怎么打的？';

  @override
  String get cs2DatasetAny => '任意上一回合结果';

  @override
  String get cs2DatasetNext => '下一回合预测';

  @override
  String get cs2DatasetNoSites => '此地图没有可比较的炸弹点。';

  @override
  String get cs2DatasetNoRounds => '此地图暂无回合记录。';

  @override
  String cs2DatasetSample(int count) {
    return '基于 $count 个已记录回合';
  }

  @override
  String get cs2DatasetFallback => '暂无匹配的回合衔接数据，显示地图的总体概率。';

  @override
  String get cs2DatasetOffline => '正在使用已下载的数据库';

  @override
  String get cs2DatasetSignIn => '请登录已获批准的 Luma 账号以查看已发布的数据库。';

  @override
  String get cs2DatasetReplaySignIn => '请登录已获批准的 Luma 账号以导入回放。';

  @override
  String get cs2DatasetOpenFailed => '无法在此设备上打开数据库。';

  @override
  String get cs2DatasetLoadFailed => '无法加载已发布的数据库。';

  @override
  String get cs2DatasetRetry => '重试';

  @override
  String get cs2DatasetManual => '添加回合';

  @override
  String get cs2DatasetUpload => '上传回放';

  @override
  String get cs2DatasetReplayPrivacy => '服务器读取回放后会立即删除。提取的回合保存在此设备上。';

  @override
  String get cs2DatasetReplayFormats => '请选择不超过 1 GiB 的 .dem 或 .dem.bz2 回放。';

  @override
  String get cs2DatasetRoundsSaved => '回合已保存到你的私有数据库。';

  @override
  String get cs2DatasetReplayDuplicate => '此回放已在你的私有数据库中。';

  @override
  String get cs2DatasetDownload => '下载以供离线使用';

  @override
  String get cs2DatasetExport => '保存文件副本';

  @override
  String get cs2DatasetDownloaded => '数据库已下载，可离线使用。';

  @override
  String get cs2DatasetPaidDownload => '所有付费方案均可下载数据库。';

  @override
  String get cs2DatasetActionFailed => '操作未完成，请重试。';

  @override
  String get cs2DatasetSiteA => 'A 点';

  @override
  String get cs2DatasetSiteB => 'B 点';

  @override
  String get cs2DatasetOther => '其他／无点位';

  @override
  String get cs2DatasetManualHelp =>
      '按顺序输入同一段 T 方比赛的连续回合，用逗号或空格分隔 A、B 和 Other。';

  @override
  String get cs2DatasetMapId => 'CS2 地图 ID';

  @override
  String get cs2DatasetInvalidMap => '请使用爆破地图 ID，例如 de_mirage。';

  @override
  String get cs2DatasetRounds => '回合结果';

  @override
  String get cs2DatasetInvalidRounds => '请输入 1 至 500 个结果，使用 A、B 或 Other。';

  @override
  String get cs2DatasetSave => '保存回合';

  @override
  String get cs2DatasetHeatmap => '玩家热力图';

  @override
  String get cs2DatasetHeatmapHelp => '存活玩家所在的位置，在回合进行中每 5 秒采样一次。';

  @override
  String get cs2DatasetHeatBoth => '双方';

  @override
  String get cs2DatasetHeatT => 'T';

  @override
  String get cs2DatasetHeatCt => 'CT';

  @override
  String cs2DatasetHeatSamples(String samples, int replays) {
    String _temp0 = intl.Intl.pluralLogic(
      replays,
      locale: localeName,
      other: '$replays 个录像',
    );
    return '$samples 个位置样本，来自 $_temp0';
  }

  @override
  String get cs2DatasetHeatNone => '此地图还没有位置数据。导入录像后会添加。';

  @override
  String get cs2DatasetHeatNoSide => '此阵营还没有位置数据。';

  @override
  String get cs2DatasetHeatNoRadar => '在此设备上安装 CS2 即可在地图雷达上查看热力图。';

  @override
  String get cs2DatasetHeatFewer => '少';

  @override
  String get cs2DatasetHeatMore => '多';

  @override
  String get cs2DatasetStatRounds => '已记录回合';

  @override
  String get cs2DatasetStatLikely => '最可能的下一回合';

  @override
  String get cs2DatasetStatRepeat => '再次同一包点';

  @override
  String get cs2DatasetStatRepeatHint => 'A 或 B 回合后，T 再回到同一包点的频率';

  @override
  String get cs2DatasetStatReplays => '已分析的回放';

  @override
  String cs2DatasetStatPositions(String samples) {
    return '$samples 个位置';
  }

  @override
  String get cs2DatasetMatrix => '回合衔接';

  @override
  String get cs2DatasetMatrixHelp => '行是 T 上一回合的选择，列是下一回合的选择。点按一行即可使用。';

  @override
  String get cs2DatasetMatrixLast => '上一回合';

  @override
  String get cs2DatasetMatrixNext => '下一回合';

  @override
  String get cs2DatasetOtherShort => '其他';

  @override
  String get cs2DatasetCoverage => '各地图回合数';

  @override
  String get cs2DatasetCoverageHelp => '选择一张地图即可切换。';

  @override
  String get cs2DatasetCoverageNone => '尚未记录任何回合。';

  @override
  String get cs2DatasetLayerHeat => '热度';

  @override
  String get cs2DatasetLayerPaths => '移动路线';

  @override
  String get cs2DatasetPathsHelp => '路线显示玩家的移动轨迹，每秒采样一次。';

  @override
  String get cs2DatasetPathsNone => '从现在起导入的回放会显示移动路线。';

  @override
  String cs2DatasetPathsMoves(String moves) {
    return '$moves 个移动步';
  }

  @override
  String get cs2DatasetPathsShared => '双方';

  @override
  String get cs2DatasetSideSplit => '各阵营位置';

  @override
  String get cs2DatasetPresence => '在包点附近的时间';

  @override
  String get cs2DatasetPresenceElsewhere => '其他位置';

  @override
  String get aiUsageSidebarExpand => '展开侧边栏';

  @override
  String get aiUsageSidebarCollapse => '收起侧边栏';

  @override
  String get aiUsageSidebarCollapseShort => '收起';

  @override
  String aiUsageSectionTooltip(String label, String blurb) {
    return '$label — $blurb';
  }

  @override
  String get aiUsageRangeLast7Days => '7天';

  @override
  String get aiUsageRangeLast30Days => '30天';

  @override
  String get aiUsageRangeAll => '全部';

  @override
  String get aiUsageUnknownProvider => '未知';

  @override
  String get aiUsageSortTokens => '令牌';

  @override
  String get aiUsageSortTurns => '轮次';

  @override
  String get aiUsageSortCost => '费用';

  @override
  String get aiUsageCompanyLocal => '本地';

  @override
  String get aiUsageUntitledNote => '未命名笔记';

  @override
  String get aiUsageUntitledAgent => '未命名代理';

  @override
  String get aiAgentTargetFileSubagent => '子代理';

  @override
  String get aiAgentTargetFileAgent => '代理';

  @override
  String get aiUsageEffortUnspecified => '未指定';

  @override
  String get aiUsageEffortMinimal => '最低';

  @override
  String get aiUsageEffortLow => '低';

  @override
  String get aiUsageEffortMedium => '中';

  @override
  String get aiUsageEffortHigh => '高';

  @override
  String get aiUsageEffortExtraHigh => '超高';

  @override
  String get aiUsageEffortMax => '最大';

  @override
  String get aiUsageEffortBreakdownTitle => 'Claude 推理力度分布';

  @override
  String get aiUsageEffortBreakdownBlurb => '按轮次和消耗的令牌统计每个 Claude 模型被要求的思考强度。';

  @override
  String aiUsageEffortTurns(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 轮',
    );
    return '$_temp0';
  }

  @override
  String aiUsageAssetsIntro(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '机场游戏中的 $count 个程序化模型。打开其中一个即可在 3D 中查看，或下载为 HTML 文件。',
    );
    return '$_temp0';
  }

  @override
  String aiUsageAssetsGeneratedIntro(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个由 AI 制作的模型。',
    );
    return '另有$_temp0';
  }

  @override
  String get aiUsageAssetDownloadGlb => '下载 GLB';

  @override
  String get aiUsageAssetsSearchHint => '搜索模型';

  @override
  String get aiUsageAssetsClearSearch => '清除搜索';

  @override
  String get aiUsageAssetsCategoryAll => '全部';

  @override
  String get aiUsageAssetsCategoryRetail => '零售';

  @override
  String get aiUsageAssetsCategoryFood => '餐饮';

  @override
  String get aiUsageAssetsCategoryEntertainment => '娱乐';

  @override
  String get aiUsageAssetsCategorySecurity => '安检';

  @override
  String get aiUsageAssetsCategoryPassenger => '旅客';

  @override
  String get aiUsageAssetsNoMatch => '没有匹配的模型';

  @override
  String get aiUsageAssetsNoMatchHint => '请尝试其他名称或清除筛选。';

  @override
  String aiUsageAssetOpenLabel(String name) {
    return '打开 $name';
  }

  @override
  String get aiUsageAssetsLoadFailed => '无法加载资源';

  @override
  String get aiUsageAssetBackTooltip => '返回资源';

  @override
  String get aiUsageAssetDownloadHtmlTooltip => '一个 HTML 文件，可在任何浏览器中离线打开此模型';

  @override
  String get aiUsageAssetDownloadHtml => '下载 HTML';

  @override
  String aiUsageAssetSaved(String fileName) {
    return '已保存 $fileName';
  }

  @override
  String aiUsageAssetSaveFailed(String error) {
    return '无法保存：$error';
  }

  @override
  String aiUsageAssetSaveDialogTitle(String name) {
    return '保存 $name';
  }

  @override
  String get aiUsageAssetStudioUnsupported => '3D 工作室可在 Windows 和 Android 上运行';

  @override
  String get aiUsageAssetStudioUnsupportedHint =>
      '下载 HTML 即可在任何浏览器中打开此模型，离线也可使用。';

  @override
  String get aiUsageAssetStudioUnavailable => '工作室不可用';

  @override
  String aiUsageAssetStudioPrepareFailed(String error) {
    return '无法准备工作室：$error';
  }

  @override
  String aiCatalogServerError(String status) {
    return '服务器无法返回模型排行榜（HTTP $status）。';
  }

  @override
  String get aiCatalogMalformedResponse => '排行榜响应格式错误。';

  @override
  String get aiCompareTitle => '比较模型';

  @override
  String get aiComparePickTwo => '请至少选择两个模型进行比较。';

  @override
  String get aiCompareAddHint => '添加模型即可并排比较。';

  @override
  String get aiCompareAddTooltip => '添加模型';

  @override
  String get aiCompareAddModel => '添加模型';

  @override
  String get aiCompareNotEnoughRatings => '所选模型没有足够的共同评分来绘制雷达图。';

  @override
  String get aiLeaderboardMetricIntelligence => '智能指数';

  @override
  String get aiLeaderboardMetricReasoning => '推理指数';

  @override
  String get aiLeaderboardMetricCoding => '编程指数';

  @override
  String get aiLeaderboardMetricAgent => '智能体指数';

  @override
  String get aiLeaderboardMetricMath => '数学指数';

  @override
  String get aiLeaderboardMetricBlendedPrice => '混合价格 8:1';

  @override
  String get aiLeaderboardMetricAveragePrice => '平均价格';

  @override
  String get aiLeaderboardMetricInputPrice => '输入价格';

  @override
  String get aiLeaderboardMetricOutputPrice => '输出价格';

  @override
  String get aiLeaderboardMetricParameters => '参数量';

  @override
  String get aiLeaderboardMetricContext => '上下文长度';

  @override
  String get aiLeaderboardMetricSpeed => '速度';

  @override
  String get aiLeaderboardMetricLatency => '首个令牌时间';

  @override
  String get aiLeaderboardUnitTokens => '令牌';

  @override
  String get aiLeaderboardColumnRank => '排名';

  @override
  String get aiLeaderboardColumnRankHelp => '当前排序中的位置';

  @override
  String get aiLeaderboardColumnName => '模型';

  @override
  String get aiLeaderboardColumnNameHelp => '模型名称及提供该模型的服务商';

  @override
  String get aiLeaderboardColumnIntelligence => '智能';

  @override
  String get aiLeaderboardColumnIntelligenceHelp =>
      'Artificial Analysis 的智能指数：其运行的所有基准测试的综合得分，取模型最佳推理强度下的结果';

  @override
  String get aiLeaderboardColumnCoding => '编程';

  @override
  String get aiLeaderboardColumnCodingHelp => '代码生成与修复基准测试';

  @override
  String get aiLeaderboardColumnAgent => '智能体';

  @override
  String get aiLeaderboardColumnAgentHelp => '长周期工具使用与多步骤任务基准测试';

  @override
  String get aiLeaderboardColumnCodeArenaHelp => '基于人类偏好的编程任务两两对决 Elo 分';

  @override
  String get aiLeaderboardColumnParams => '参数';

  @override
  String get aiLeaderboardColumnParamsHelp => '参数总量（十亿为单位），仅开放权重模型可知';

  @override
  String get aiLeaderboardColumnContext => '上下文';

  @override
  String get aiLeaderboardColumnContextHelp => '模型可接受的最大提示长度（令牌数）';

  @override
  String get aiLeaderboardColumnPrice => '价格 \$/M';

  @override
  String get aiLeaderboardColumnPriceHelp => '输入与输出价格的平均值，单位为每百万令牌的美元价格';

  @override
  String get aiLeaderboardColumnLicense => '许可证';

  @override
  String get aiLeaderboardColumnLicenseHelp => '开放的挂锁表示模型权重可下载';

  @override
  String get aiLeaderboardGraphEmptyTitle => '暂无模型数据';

  @override
  String get aiLeaderboardGraphEmptySubtitle => '图表需要模型目录才能绘制。';

  @override
  String aiLeaderboardGraphNotEnough(String x, String y) {
    return '没有足够的模型同时具有$x和$y数据，无法绘图。';
  }

  @override
  String get aiLeaderboardGraphXAxis => 'X 轴';

  @override
  String get aiLeaderboardGraphYAxis => 'Y 轴';

  @override
  String get aiLeaderboardGraphVendors => '厂商';

  @override
  String get aiLeaderboardGraphHighlight => '高亮模型';

  @override
  String get aiLeaderboardGraphHighlightHint => '选择要在图上突出显示的模型。';

  @override
  String get aiLeaderboardGraphLogScale => '对数刻度';

  @override
  String get aiLeaderboardGraphFrontier => '成本与性能前沿';

  @override
  String get aiLeaderboardGraphFrontierHelp => '每一级阶梯表示该预算内可获得的最佳性能。';

  @override
  String aiLeaderboardGraphPlotted(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已绘制 $count 个模型',
    );
    return '$_temp0';
  }

  @override
  String get aiLeaderboardTabTable => '表格';

  @override
  String get aiLeaderboardTabGraph => '图表';

  @override
  String get aiLeaderboardTabInsights => '洞察';

  @override
  String get aiLeaderboardCompare => '对比';

  @override
  String get aiLeaderboardEffortMinimal => '最低';

  @override
  String get aiLeaderboardEffortLow => '低';

  @override
  String get aiLeaderboardEffortMedium => '中';

  @override
  String get aiLeaderboardEffortHigh => '高';

  @override
  String get aiLeaderboardEffortXhigh => '超高';

  @override
  String get aiLeaderboardEffortMax => '最大';

  @override
  String get aiLeaderboardInsightsEmptySubtitle => '洞察需要模型目录才能生成。';

  @override
  String get aiLeaderboardInsightsEyebrowEfficiency => '效率';

  @override
  String get aiLeaderboardInsightsPriceVsPerformance => '价格与性能';

  @override
  String aiLeaderboardInsightsFrontierBlurb(String metric) {
    return '混合成本（输入:输出 8:1）与$metric的对比。位于曲线上的模型具有帕累托效率：没有其他模型既更便宜又至少同样好。';
  }

  @override
  String get aiLeaderboardInsightsEyebrowBestByTask => '按任务划分的最佳';

  @override
  String get aiLeaderboardInsightsCategoryLeaders => '各类别领先者';

  @override
  String get aiLeaderboardInsightsEyebrowResearch => '研究';

  @override
  String get aiLeaderboardInsightsLatestNews => '最新动态';

  @override
  String get aiLeaderboardInsightsScoreAxis => '分数轴';

  @override
  String aiLeaderboardInsightsNotEnoughPriced(String metric) {
    return '暂时没有足够的带价格模型具备$metric评分。';
  }

  @override
  String get aiLeaderboardInsightsBlendedCostAxis =>
      '混合成本 \$/100万令牌（输入:输出 8:1）';

  @override
  String get aiLeaderboardInsightsTaskReasoning => '推理最佳';

  @override
  String get aiLeaderboardInsightsTaskCoding => '编程最佳';

  @override
  String get aiLeaderboardInsightsTaskAgents => '智能体最佳';

  @override
  String get aiLeaderboardInsightsTaskFastest => '最快';

  @override
  String get aiLeaderboardInsightsTaskCheapest => '最便宜的前沿';

  @override
  String get aiLeaderboardInsightsTaskLargest => '最大上下文';

  @override
  String get aiLeaderboardInsightsNewBadge => '新';

  @override
  String get aiLeaderboardDetailFallbackTitle => '模型';

  @override
  String get aiLeaderboardDetailCompareTooltip => '与其他模型对比';

  @override
  String get aiLeaderboardDetailNoLongerListed => '该模型已不在列表中。';

  @override
  String get aiLeaderboardDetailProprietary => '闭源 — 仅限 API 访问';

  @override
  String get aiLeaderboardDetailOpenWeights => '开放权重';

  @override
  String aiLeaderboardDetailOpenWeightsLicensed(String license) {
    return '开放权重 · $license';
  }

  @override
  String aiLeaderboardDetailReleased(String date) {
    return '发布于 $date';
  }

  @override
  String aiLeaderboardDetailKnowledgeCutoff(String date) {
    return '知识截止 $date';
  }

  @override
  String aiLeaderboardDetailParamsTag(String params) {
    return '$params 参数';
  }

  @override
  String get aiLeaderboardDetailRatingIntelligence => '智能';

  @override
  String get aiLeaderboardDetailRatingIntelligenceHelp =>
      'Artificial Analysis 智能指数，取最佳推理强度';

  @override
  String get aiLeaderboardDetailRatingReasoning => '推理';

  @override
  String get aiLeaderboardDetailRatingReasoningHelp => '研究生级别的推理与知识';

  @override
  String get aiLeaderboardDetailRatingCoding => '编程';

  @override
  String get aiLeaderboardDetailRatingCodingHelp => '代码生成与修复';

  @override
  String get aiLeaderboardDetailRatingAgent => '智能体';

  @override
  String get aiLeaderboardDetailRatingAgentHelp => '长周期工具使用';

  @override
  String get aiLeaderboardDetailRatingCodeArenaHelp => '编程偏好两两对决 Elo';

  @override
  String get aiLeaderboardDetailRatingMath => '数学';

  @override
  String get aiLeaderboardDetailRatingMathHelp => '竞赛级数学';

  @override
  String aiLeaderboardDetailTokensCount(String tokens) {
    return '$tokens 个令牌';
  }

  @override
  String aiLeaderboardDetailPricePerMTokens(String price) {
    return '$price/百万令牌';
  }

  @override
  String get aiLeaderboardDetailContextWindow => '上下文窗口';

  @override
  String get aiLeaderboardDetailMaxOutput => '最大输出';

  @override
  String get aiLeaderboardDetailInputPrice => '输入价格';

  @override
  String get aiLeaderboardDetailOutputPrice => '输出价格';

  @override
  String get aiLeaderboardDetailCacheRead => '缓存读取';

  @override
  String get aiLeaderboardDetailEffortLevels => '推理强度档位';

  @override
  String get aiLeaderboardDetailLicence => '许可证';

  @override
  String get aiLeaderboardDetailSpecifications => '规格';

  @override
  String get aiLeaderboardDetailEffortTitle => '推理强度与所用令牌';

  @override
  String get aiLeaderboardDetailEffortBlurb => '每个推理强度档位能提升多少智能，以及为此思考消耗了多少令牌。';

  @override
  String get aiLeaderboardDetailIntelligenceAxis => '智能指数';

  @override
  String aiLeaderboardDetailIndexOnly(String index) {
    return '指数 $index';
  }

  @override
  String aiLeaderboardDetailIndexTokens(String index, String tokens) {
    return '指数 $index · $tokens 令牌';
  }

  @override
  String aiLeaderboardDetailTokenLine(String label, String tokens) {
    return '$label：$tokens 令牌';
  }

  @override
  String get aiLeaderboardTableEmptyTitle => '暂无模型数据';

  @override
  String get aiLeaderboardTableLoadFailed => '无法加载排行榜。请重试，或请服务器管理员刷新模型目录。';

  @override
  String get aiLeaderboardTableSignInHint =>
      '排行榜从 luma 服务器下载。请登录已批准的账户以获取，之后会缓存以便离线查看。';

  @override
  String get aiLeaderboardTableRefreshing => '正在刷新…';

  @override
  String get aiLeaderboardTableNoMatch => '没有模型符合这些筛选条件。';

  @override
  String get aiLeaderboardTableSearchHint => '搜索模型';

  @override
  String get aiLeaderboardTableOpenWeights => '开放权重';

  @override
  String get aiLeaderboardTableOpenWeightsTooltip => '仅显示可下载权重的模型';

  @override
  String get aiLeaderboardTableDetailed => '详细';

  @override
  String get aiLeaderboardTableDetailedTooltip =>
      '每个模型与推理强度各占一行，因此每个强度档位按其自身分数排名';

  @override
  String aiLeaderboardTableModelsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个模型',
    );
    return '$_temp0';
  }

  @override
  String aiLeaderboardTableVariantsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个变体',
    );
    return '$_temp0';
  }

  @override
  String aiLeaderboardTableShownOfModels(int shown, int total) {
    return '$shown / $total 个模型';
  }

  @override
  String aiLeaderboardTableShownOfVariants(int shown, int total) {
    return '$shown / $total 个变体';
  }

  @override
  String get aiLeaderboardOriginNotLoaded => '尚未加载';

  @override
  String get aiLeaderboardOriginCached => '来自你上次的同步';

  @override
  String get aiLeaderboardOriginServer => '来自 luma 服务器';

  @override
  String aiLeaderboardFreshnessText(String time, String origin) {
    return '$time · $origin';
  }

  @override
  String aiLeaderboardFreshnessTooltip(String text) {
    return '模型数据 $text';
  }

  @override
  String get aiLeaderboardTableFilterProvider => '按服务商筛选';

  @override
  String get aiLeaderboardTableAllProviders => '所有服务商';

  @override
  String get aiLeaderboardTableSortBy => '排序';

  @override
  String aiLeaderboardTableSortedDescending(String column) {
    return '$column，降序排序';
  }

  @override
  String aiLeaderboardTableSortedAscending(String column) {
    return '$column，升序排序';
  }

  @override
  String aiLeaderboardTableNotSorted(String column) {
    return '$column，未排序';
  }

  @override
  String get aiLeaderboardTableArena => '竞技场';

  @override
  String aiLeaderboardCardPricePerM(String price) {
    return '$price /M';
  }

  @override
  String aiLeaderboardCardContext(String tokens) {
    return '$tokens 上下文';
  }

  @override
  String aiLeaderboardCardParams(String params) {
    return '$params 参数';
  }

  @override
  String get aiOsEmptyTitle => '暂无开放权重模型';

  @override
  String get aiOsEmptySubtitle =>
      '此计算器用于估算可下载权重的模型所需内存。当前目录中没有已知参数量的模型，请刷新排行榜后重试。';

  @override
  String get aiOsWhatCanRunIt => '哪些硬件可以运行';

  @override
  String get aiOsFootnote =>
      '模型权重占用的内存是精确计算的。上下文开销根据参数量估算——目录中没有每个模型的层数或注意力结构，因此设计特殊的模型会有偏差。请预留余量。';

  @override
  String get aiOsFieldModel => '模型';

  @override
  String get aiOsFieldQuantization => '量化';

  @override
  String get aiOsFieldContext => '上下文';

  @override
  String get aiOsKv8bit => '8 位 KV';

  @override
  String get aiOsKv8bitTooltip => '将上下文缓存存为 8 位而非 16 位，可将上下文占用大致减半。';

  @override
  String get aiOsGbOfMemory => 'GB 内存';

  @override
  String get aiOsPartWeights => '权重';

  @override
  String get aiOsPartContextCache => '上下文缓存';

  @override
  String get aiOsPartRuntime => '运行时';

  @override
  String get aiOsVerdictRunsWell => '运行流畅';

  @override
  String get aiOsVerdictTightFit => '勉强可用';

  @override
  String get aiOsVerdictSpills => '溢出到内存';

  @override
  String get aiOsVerdictWontRun => '无法运行';

  @override
  String get aiOsUnified => '统一内存';

  @override
  String get aiOsUnifiedTooltip => 'CPU 与 GPU 共享的内存——这是模型实际可用的部分，而非整机总量。';

  @override
  String aiOsBitsPerWeight(String bits) {
    return '$bits 位';
  }

  @override
  String get aiOsQuantFp16 => '全精度。权重的原始发布格式。';

  @override
  String get aiOsQuantQ8 => '近乎无损。在能放得下时是最稳妥的选择。';

  @override
  String get aiOsQuantQ6 => '非常接近 Q8，明显更小。';

  @override
  String get aiOsQuantQ5 => '质量损失较小，平衡性好。';

  @override
  String get aiOsQuantQ4 => '常用选择。质量有一定损失，但较为有限。';

  @override
  String get aiOsQuantQ3 => '质量损失明显。用于装下更大一档的模型。';

  @override
  String get aiOsQuantIq2 => '损失严重。仅在实在放不下时才作为最后选择。';

  @override
  String aiOsSmallestFit(String device) {
    return '最小可用：$device';
  }

  @override
  String aiOsNeedsCluster(int count) {
    return '列表中没有任何单台设备装得下。大约需要 $count 块 80 GB GPU。';
  }

  @override
  String aiOsCanHoldIt(int runs, int total) {
    return '$total 台中有 $runs 台装得下';
  }

  @override
  String aiOsHiddenWontRun(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 台设备无法运行',
    );
    return '$_temp0';
  }

  @override
  String get aiOsShow => '显示';

  @override
  String get aiOsHide => '隐藏';

  @override
  String get aiOsYourGpu => '你的 GPU';

  @override
  String get aiOsYourGpuHint => 'GB';

  @override
  String aiBenchmarkServerFailed(String what, int status) {
    return '服务器无法返回$what（HTTP $status）。';
  }

  @override
  String get aiBenchmarkWhatList => '基准测试列表';

  @override
  String get aiBenchmarkWhatScene => '基准测试场景';

  @override
  String get aiBenchmarkWhatPreview => '基准测试预览图';

  @override
  String get aiBenchmarkWhatArtwork => '基准测试插图';

  @override
  String get aiBenchmarkMalformed => '基准测试响应格式错误。';

  @override
  String aiBenchmarkUnknownId(String id) {
    return '未知的基准测试\"$id\"。';
  }

  @override
  String get aiBenchmarkSignInToDownload => '请登录已批准的 luma 账户以下载此基准测试。';

  @override
  String get aiBenchmarkIntegrityFailed => '下载的场景未通过完整性校验。';

  @override
  String get aiBenchmarkSelectModel => '选择模型';

  @override
  String get aiBenchmarkViewList => '列表';

  @override
  String get aiBenchmarkViewBanners => '横幅';

  @override
  String aiBenchmarkNoMatch(String query) {
    return '没有与\"$query\"匹配的模型';
  }

  @override
  String get aiBenchmarkTryShorterSearch => '请尝试更短的搜索词。';

  @override
  String get aiBenchmarkNoEntries => '暂无条目';

  @override
  String get aiBenchmarkSignInToFetch => '模型从 luma 服务器下载。请登录已批准的账户以获取。';

  @override
  String aiBenchmarkDownloading(String model) {
    return '正在下载 $model…';
  }

  @override
  String aiBenchmarkCouldNotLoad(String model) {
    return '无法加载 $model';
  }

  @override
  String get aiBenchmarkDownloadFailed => '下载失败。';

  @override
  String aiBenchmarkLoadFailedDetail(String error) {
    return '$error 模型在首次下载后会被缓存，通常重试一次即可。';
  }

  @override
  String get aiBenchmarkBackToModels => '返回模型列表';

  @override
  String get aiBenchmarkOpenInBrowser => '在浏览器中打开';

  @override
  String get aiBenchmarkCouldNotOpenBrowser => '无法打开浏览器。';

  @override
  String get aiCathedralTitle => '大教堂测试';

  @override
  String get aiCathedralHeading => '基准模型';

  @override
  String get aiCathedralIntro => '以 3D .glb 文件建模的大教堂，每个模型一个文件。可旋转、缩放和平移进行查看。';

  @override
  String get aiCathedralEmptyNone => '尚未添加任何大教堂模型。';

  @override
  String get aiCathedralUnsupportedTitle => '此平台不可用';

  @override
  String get aiCathedralUnsupportedBody =>
      '大教堂测试需要 Windows 桌面版。移动端和 Linux 支持即将推出。';

  @override
  String get aiCathedralViewOutside => '外部';

  @override
  String get aiCathedralViewInside => '内部';

  @override
  String get aiCruiseTitle => '游轮测试';

  @override
  String get aiCruiseIntro => '以真实比例探索一艘空无一人的游轮，从救生艇甲板步道到开放的上层甲板。';

  @override
  String get aiCruiseGptDescription =>
      'MSC Virtuosa 号在海上：漫步外甲板和 7 层救生艇步道，包含昼夜循环、天气以及接驳艇视角。';

  @override
  String get aiCruiseOpusDescription =>
      'MSC Virtuosa 号以真实比例呈现在 WebGPU 海面上：漫步外甲板与 7 层救生艇步道，乘坐接驳艇贴近海面航行，可用无人机飞行或在港口靠岸，包含昼夜循环、体积云、雨、雾和雷暴。';

  @override
  String get aiCruiseWindowsOnlyTitle => '需要 Windows 桌面版';

  @override
  String get aiCruiseWindowsOnlyBody => '游轮测试在 Windows 桌面应用中使用键盘和鼠标操作。';

  @override
  String get aiCruiseCouldNotLoad => '无法加载此游轮';

  @override
  String get aiCruiseCouldNotStart => '无法启动此游轮';

  @override
  String get aiCruiseTimeout => '游轮未能加载完成，请重试。';

  @override
  String get aiCruiseRendererFailed => '游轮渲染器无法启动。';

  @override
  String get aiTestsKeyboardTitle => '键盘测试';

  @override
  String get aiTestsEngineTitle => '引擎测试';

  @override
  String get aiTestsPagodaTitle => '宝塔测试';

  @override
  String get aiTestsBenchmarkModelHeading => '基准模型';

  @override
  String get aiTestsBenchmarkSceneHeading => '基准场景';

  @override
  String get aiTestsKeyboardIntro => '每个模型对应一个以交互场景呈现的键盘。';

  @override
  String get aiTestsEngineIntro =>
      'V8 剖面 —— 实时三维交叉平面发动机基准测试，包含曲轴驱动的活塞、半速凸轮轴、同步气门、燃烧效果以及 30 秒帧率基准。';

  @override
  String get aiTestsPagodaIntro =>
      '五层宝塔上的春节 —— 一个交互式体素花园基准测试，包含程序化地形、动态元素和动态光照。';

  @override
  String get aiTestsSelectModel => '选择模型';

  @override
  String get aiTestsListView => '列表';

  @override
  String get aiTestsBannersView => '横幅';

  @override
  String aiTestsNoModelsMatch(String query) {
    return '没有与“$query”匹配的模型';
  }

  @override
  String get aiTestsTryShorterSearch => '请尝试更短的搜索词。';

  @override
  String get aiTestsKeyboardNoEntries => '暂无条目';

  @override
  String get aiTestsKeyboardNoScenes => '尚未添加任何键盘场景。';

  @override
  String get aiTestsScenesSignInHint => '场景从 luma 服务器下载。请登录已获批准的账户以获取。';

  @override
  String get aiTestsNoBenchmarksYet => '暂无基准测试';

  @override
  String get aiTestsBenchmarkListFailed => '无法加载基准测试列表。请重试，或请服务器管理员添加场景。';

  @override
  String get aiTestsBenchmarksSignInHint => '基准测试从 luma 服务器下载。请登录已获批准的账户以获取。';

  @override
  String get aiTestsRefreshing => '正在刷新…';

  @override
  String get aiTestsEngineBundledHeading => '内置引擎条目';

  @override
  String get aiTestsEngineOnlineHeading => '在线基准条目';

  @override
  String aiTestsEngineNoBundledMatch(String query) {
    return '没有与“$query”匹配的内置条目。';
  }

  @override
  String aiTestsEngineDescProcedural(String model) {
    return '由 $model 生成的程序化交叉平面 V8。';
  }

  @override
  String aiTestsEngineDescStudy(String model) {
    return '由 $model 生成的交互式 V8 发动机研究。';
  }

  @override
  String get aiTestsNotAvailableOnPlatform => '此平台不可用';

  @override
  String aiTestsNeedsWindowsDesktop(String test) {
    return '$test 需要 Windows 桌面端。移动端和 Linux 支持即将推出。';
  }

  @override
  String aiTestsDownloadingModel(String model) {
    return '正在下载 $model…';
  }

  @override
  String aiTestsCouldNotLoadModel(String model) {
    return '无法加载 $model';
  }

  @override
  String get aiTestsDownloadFailed => '下载失败。';

  @override
  String aiTestsSceneLoadFailedBody(String error) {
    return '$error 场景在首次下载后会被缓存，因此通常重试一次即可。';
  }

  @override
  String get aiTestsHarnessApi => 'API';

  @override
  String get aiTestsHarnessAgent => '智能体';

  @override
  String get aiTestsHarnessApiHint => '通过一次模型调用生成';

  @override
  String get aiTestsHarnessAgentHint => '由可以测试并修改页面的编程智能体生成';

  @override
  String aiTestsByVendor(String vendor) {
    return '由 $vendor 提供';
  }

  @override
  String get aiTestsPagodaDescStep5 => 'StepFun Step 5 Preview 体素花园基准测试';

  @override
  String get aiTestsPagodaDescIndependent => '独立体素花园基准测试';

  @override
  String get aiTestsPagodaDescSpaceBunny => '独立体素花园基准测试 —— 飞行岛屿、天空瀑布与五层宝塔';

  @override
  String get aiTestsPagodaDescSonnetXhigh =>
      'Sonnet 5.5 超高推理强度 —— 一座带瀑布和五层宝塔的悬浮花园岛';

  @override
  String get aiTestsPagodaDescGptSolXhigh =>
      'GPT 6.1 Sol 超高推理强度 —— 带五层宝塔的春节体素花园';

  @override
  String get aiTestsPagodaDescGptSolLow => 'GPT 6.1 Sol 低推理强度 —— 带五层宝塔的春节体素花园';

  @override
  String get aiTestPagodaTitle => '宝塔测试';

  @override
  String get aiTestEngineTitle => '引擎测试';

  @override
  String get aiTestPcTitle => '电脑测试';

  @override
  String get aiTestCathedralTitle => '大教堂测试';

  @override
  String get aiTestKeyboardTitle => '键盘测试';

  @override
  String get aiTestServerRackTitle => '服务器机架测试';

  @override
  String get aiTestCruiseShipTitle => '游轮测试';

  @override
  String get aiTestWebsiteLandingTitle => '网站落地页';

  @override
  String get aiTestSportsCarTitle => '跑车测试';

  @override
  String get aiTestTrainWorldTitle => '火车世界测试';

  @override
  String get aiTestWorldTimelineTitle => '世界时间线测试';

  @override
  String get aiTestFluidSimTitle => '流体模拟测试';

  @override
  String get aiTestGalaxyTitle => '星系测试';

  @override
  String get aiTestCruisePortTitle => '邮轮港口测试';

  @override
  String get aiTestWeaponSkinTitle => '武器皮肤：AWP';

  @override
  String get aiTestWeaponSkinBlurb => '为统一的 AWP 模型设计的原创皮肤。';

  @override
  String get aiTestDeagleSkinTitle => '武器皮肤：沙漠之鹰';

  @override
  String get aiTestDeagleSkinBlurb => '为沙漠之鹰设计的原创皮肤，可选择修改模型。';

  @override
  String get aiTestM4a1sSkinTitle => '武器皮肤：M4A1-S';

  @override
  String get aiTestM4a1sSkinBlurb => '为 M4A1-S 设计的原创皮肤，可选择修改模型。';

  @override
  String get aiTestXm1014SkinTitle => '武器皮肤：XM1014';

  @override
  String get aiTestXm1014SkinBlurb => '为 XM1014 霰弹枪设计的原创皮肤，可选择修改模型。';

  @override
  String get aiTestMotherboardPcbTitle => '主板 PCB 测试';

  @override
  String get aiTestMotherboardPcbBlurb =>
      'Mini-ITX 主板设计：数据手册、计算、压降与热分布图，以及发热预测。';

  @override
  String get aiTestBugFixingTitle => '缺陷修复';

  @override
  String get aiTestBugFixingBlurb => '找出六个函数中的缺陷，并预测修正后代码的返回值。';

  @override
  String get aiTestDataAnalysisTitle => '数据分析';

  @override
  String get aiTestDataAnalysisBlurb => '清理一份混乱的双币种导出数据，并回答 18 个精确问题。';

  @override
  String get aiTestDocumentUnderstandingTitle => '文档理解';

  @override
  String get aiTestDocumentUnderstandingBlurb => '将环环相扣的借用规则应用于 11 个棘手案例。';

  @override
  String get aiTestPlanningOptimizationTitle => '规划与优化';

  @override
  String get aiTestPlanningOptimizationBlurb => '求出五个路线、排程与选择问题的最优解。';

  @override
  String get aiTestSecurityReviewTitle => '安全审查';

  @override
  String get aiTestSecurityReviewBlurb => '在 33 段代码中区分真正的漏洞与无害的相似写法。';

  @override
  String get aiTestExcelTitle => 'Excel 工作簿';

  @override
  String get aiTestExcelBlurb => '制作一份精美的商业工作簿，包含仪表板、图表和实时公式。';

  @override
  String get aiTestPowerPointTitle => 'PowerPoint 演示文稿';

  @override
  String get aiTestPowerPointBlurb => '设计一份完整的投资者演示文稿，包含图表和示意图。';

  @override
  String get aiTestWordTitle => 'Word 文档';

  @override
  String get aiTestWordBlurb => '排版一份年度报告，从封面到最后一页。';

  @override
  String aiTestOpenInApp(String app) {
    return '在 $app 中打开';
  }

  @override
  String get aiTestNoResultsYet => '此测试尚无基准结果。';

  @override
  String get aiTestScoreChartTitle => '各模型得分';

  @override
  String aiTestScoreChartSubtitle(int total) {
    return '每个模型答对的检查项占全部 $total 项的比例。选择一个条形即可打开其报告。';
  }

  @override
  String get aiTestScoreChartEmpty => '还没有模型在当前任务集上取得结果。';

  @override
  String aiTestScoreChecks(int passed, int total) {
    return '$total 项检查中答对 $passed 项';
  }

  @override
  String aiTestScoreOlderSet(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个旧结果针对的是更早、更简单的任务集，未计入图表。',
    );
    return '$_temp0';
  }

  @override
  String aiTestScorePercent(int value) {
    return '$value%';
  }

  @override
  String get aiTestLegoSceneTitle => '乐高场景测试';

  @override
  String get aiTestLegoSceneBlurb => '由模型自选主题的超大积木场景，带有可运转的机关和四处活动的人仔。';

  @override
  String get aiTestFighterJetTitle => '第六代战斗机';

  @override
  String get aiTestFighterJetBlurb =>
      '驾驶由模型原创设计的战斗机，体验动态驾驶舱、基于物理的飞行操控和虚构的空中训练演习。';

  @override
  String get aiTestWeatherSimTitle => '天气模拟';

  @override
  String get aiTestWeatherSimBlurb =>
      '在交互式 3D 景观中观察超级单体、龙卷风、热带气旋、冬季风暴和晴朗天气的演变。';

  @override
  String get aiTestMedievalBattleFilmTitle => '短片：中世纪战役';

  @override
  String get aiTestMedievalBattleFilmBlurb =>
      '一部30–45秒的实时渲染短片，呈现一场史诗般的中世纪战役，像预告片一样拍摄和剪辑。';

  @override
  String get aiTestSpaceBattleFilmTitle => '短片：太空战役';

  @override
  String get aiTestSpaceBattleFilmBlurb => '一部30–45秒的实时渲染短片，巨型主力舰与成群的战机在太空中激战。';

  @override
  String get aiTestButterflyKnifeTitle => '蝴蝶刀测试';

  @override
  String get aiTestOpenScreen => '打开测试页面';

  @override
  String get aiTestNewOpenScreen => '新 · 打开测试页面';

  @override
  String get aiTestsBlurb => '用于尚未成为独立板块的实验的草稿区。';

  @override
  String get aiTestsRankings => '总排行';

  @override
  String get aiTestsRankingsTitle => '基准测试总排行';

  @override
  String aiTestsRankingsAcrossTests(int count) {
    return '汇总自 $count 项基准测试';
  }

  @override
  String get aiTestsRankingsEmptyTitle => '暂无基准测试投票';

  @override
  String get aiTestsRankingsEmptyBody => '在任意测试竞技场中投票，即可生成所有基准测试的综合排名。';

  @override
  String get aiTestBenchmarkScene => '基准场景';

  @override
  String get aiTestBenchmarkModel => '基准模型';

  @override
  String get aiTestSelectModel => '选择模型';

  @override
  String get aiTestViewList => '列表';

  @override
  String get aiTestViewBanners => '横幅';

  @override
  String get aiTestNotAvailablePlatform => '此平台不可用';

  @override
  String aiTestNoMatch(String query) {
    return '没有与“$query”匹配的模型';
  }

  @override
  String get aiTestTrySearchShorter => '请尝试更短的搜索词。';

  @override
  String aiTestDownloadingModel(String model) {
    return '正在下载 $model…';
  }

  @override
  String aiTestCouldNotLoadModel(String model) {
    return '无法加载 $model';
  }

  @override
  String aiTestLoadFailedBody(String error) {
    return '$error 场景在首次下载后会被缓存，因此通常重试即可。';
  }

  @override
  String get aiTestDownloadFailed => '下载失败。';

  @override
  String get aiTestPcBlurb => '探索交互式 3D 游戏电脑配置，包含开机序列、RGB 灯效和硬件控制。';

  @override
  String get aiTestPcBundledDesc =>
      'HELIX 01 — 象牙白与铝材的展示机型，配有定制水冷回路、铰链玻璃侧板、爆炸图检视以及电源/RGB 控制。';

  @override
  String get aiTestPcPlatformBody => '电脑测试需要 Windows 桌面端。移动端和 Linux 支持即将推出。';

  @override
  String get aiTestPcEmptyCanRefresh => '无法加载基准列表。请重试，或请服务器管理员添加场景。';

  @override
  String get aiTestEmptyNoAccount => '基准测试从 luma 服务器下载。请登录已批准的账户以获取。';

  @override
  String get aiTestNoScenesYet => '此测试尚未添加任何场景。';

  @override
  String get aiTestScenesDownloadNoAccount => '场景从 luma 服务器下载。请登录已批准的账户以获取。';

  @override
  String aiTestScenePlatformBody(String title) {
    return '$title 需要 Windows 桌面端。移动端和 Linux 支持即将推出。';
  }

  @override
  String get aiTestSportsCarBlurb => '一款原创跑车：工作室配置器与试驾。';

  @override
  String get aiTestTrainWorldBlurb => '一条微型铁路，三列火车由信号灯保持间距。';

  @override
  String get aiTestWorldTimelineBlurb => '一段 SVG 动画，展示从地球形成至今的世界变迁。';

  @override
  String get aiTestFluidSimBlurb => '玻璃水箱中的实时 3D 水体，可搅动和倾斜。';

  @override
  String get aiTestGalaxyBlurb => '一艘飞船穿越程序生成的螺旋星系。';

  @override
  String get aiTestCruisePortBlurb => '一艘游轮停靠在里斯本，位于阿尔法玛区下方。';

  @override
  String get aiTestButterflyKnifeBlurb => '一把原创蝴蝶刀，带有真实的甩刀动作和合成音效。';

  @override
  String get aiTestWebsiteLandingBlurb => '一个响应式咖啡店落地页，带有可用的交互功能。';

  @override
  String get aiTestServerRackBlurb =>
      '完整的 42U 机架与单台服务器剖面视图：呈现机器如何装入机架的宏观架构，以及单个机箱内硬件的微观架构。';

  @override
  String get aiTestRackPlatformBody => '服务器机架测试需要 Windows 桌面端。';

  @override
  String get aiTestRackSonnetLowDesc =>
      '完整 42U 机架，以及 Sonnet 5.5 Low 对单台服务器的检视。';

  @override
  String get aiTestRackSonnetXhighDesc =>
      '一个 42U 机架，装有九台可检视的服务器；每台都会沿导轨滑出，进入单机剖面视图，支持爆炸图、剖切和气流模式。';

  @override
  String get aiTestRackSonnetHighDesc => '带标签的 42U 机架，点开即进入每台服务器的详情视图，并附带气流模拟。';

  @override
  String get aiTestRackOpusLowDesc =>
      '一个布好线的 42U 机架，内有九台服务器，分属五种原型；每台都会滑出为开放机箱剖面，并提供爆炸图、剖切和避开障碍物的气流视图。';

  @override
  String get aiTestRackOpusXhighDesc =>
      '一个布线完善、功耗受控的 42U 机架，内含九台服务器，每台布局各不相同；每台都会解锁、沿导轨滑出，并展开为可悬停查看的剖面，提供爆炸图、剖切及已求解的气流视图。';

  @override
  String get aiTestRackMuseDesc =>
      'RACKSCOPE·42U：一个布线完善的机架，附带机位浏览器和可检视的单台服务器视图。';

  @override
  String get airlineBuildingApronName => '停机坪';

  @override
  String get airlineBuildingApronBlurb => '铺装的停放与滑行场地。机库和燃油库在它旁边效果更好。';

  @override
  String get airlineBuildingGateName => '登机口';

  @override
  String get airlineBuildingGateBlurb => '为一条航线提供一个停机位。只有与航站楼相连时才能使用。';

  @override
  String get airlineBuildingTerminalName => '航站楼';

  @override
  String get airlineBuildingTerminalBlurb => '旅客大楼。登机口必须与其相连才能使用。';

  @override
  String get airlineBuildingRunwayShortName => '短跑道';

  @override
  String get airlineBuildingRunwayShortBlurb => '1800 米。仅限涡桨飞机和小型支线喷气机。';

  @override
  String get airlineBuildingRunwayMediumName => '中型跑道';

  @override
  String get airlineBuildingRunwayMediumBlurb => '2600 米。可供窄体机以及较小的宽体机使用。';

  @override
  String get airlineBuildingRunwayLongName => '长跑道';

  @override
  String get airlineBuildingRunwayLongBlurb => '3400 米。从小型机到 A380 都能使用。';

  @override
  String get airlineBuildingHangarName => '机库';

  @override
  String get airlineBuildingHangarBlurb => '降低维护成本。若开口朝向停机坪则更有价值。';

  @override
  String get airlineBuildingFuelDepotName => '燃油库';

  @override
  String get airlineBuildingFuelDepotBlurb => '批量采购燃油。若开口朝向停机坪则更有价值。';

  @override
  String get airlineBuildingCargoName => '货运站';

  @override
  String get airlineBuildingCargoBlurb => '每班航班都出售机舱下方的货舱空间。';

  @override
  String get airlineBuildingLoungeName => '贵宾室';

  @override
  String get airlineBuildingLoungeBlurb => '长途航线的高端票价。必须与航站楼相连。';

  @override
  String get airlineSlotAnyTime => '任何时间';

  @override
  String get airlineErrRestoreBalance => '购买飞机前请先将余额恢复为正数。';

  @override
  String get airlineErrNotEnoughCashAircraft => '现金不足，无法购买该飞机。';

  @override
  String get airlineErrLeaseWeek => '你的银行账户中需先至少有一周的租赁费用。';

  @override
  String get airlineErrCancelFlightsFirst => '请先取消已排定的航班，并等待该飞机返回后再退还。';

  @override
  String get airlineErrNoSuchAircraft => '没有这架飞机。';

  @override
  String get airlineErrRouteUnavailable => '该航线不可用。';

  @override
  String airlineErrOutOfRange(
    String model,
    String city,
    String km,
    String rangeKm,
  ) {
    return '$model无法抵达$city——航程需 $km 公里，而其航程仅 $rangeKm 公里。';
  }

  @override
  String airlineErrRunwayTooShort(String model, String needM, String longestM) {
    return '$model需要 $needM 米跑道；你最长的跑道为 $longestM 米。';
  }

  @override
  String get airlineErrUnknownDestination => '未知的目的地。';

  @override
  String get airlineErrOwnHub => '那是你自己的枢纽。';

  @override
  String airlineErrAlreadyFly(String city) {
    return '你已经在飞往$city的航线上。';
  }

  @override
  String airlineErrGatesTaken(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个',
    );
    return '所有可用登机口都已占用。你有 $_temp0 登机口未与航站楼相连——将它们移到航站楼旁即可投入使用。';
  }

  @override
  String get airlineErrNeedGate => '需要在航站楼旁再增加一个登机口，才能新增航线。';

  @override
  String get airlineErrNotEnoughCashLaunch => '现金不足，无法开通该航线。';

  @override
  String get airlineErrDoesNotFit => '这里放不下。';

  @override
  String get airlineErrAlreadyBuilt => '那里已经建有建筑。';

  @override
  String airlineErrCannotAffordBuilding(String name) {
    return '现金不足，无法建造$name。';
  }

  @override
  String get airlineErrNothingToDemolish => '那里没有可拆除的东西。';

  @override
  String get airlineErrFieldAtLimit => '场地已达到上限。';

  @override
  String get airlineErrNotEnoughCashLand => '现金不足，无法购买更多土地。';

  @override
  String get airlineErrSaveUnreadable => '无法读取机场存档。原始文件已保留。';

  @override
  String get airlineErrSaveStorageUnavailable => '机场存档存储不可用。';

  @override
  String get airlineErrSaveFailed => '无法保存此机场。进度仍保存在内存中，请检查可用存储空间。';

  @override
  String airlineEventAdvanced(String minutes) {
    return '机场运营已推进 $minutes 游戏分钟。';
  }

  @override
  String airlineEventHeavyCheck(String registration, int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days 天',
    );
    return '$registration 进入大修检查（$_temp0）。';
  }

  @override
  String get airlineErrStartAirportFirst => '请先开始建设一座机场。';

  @override
  String get airlineErrSelectBuildingFirst => '请先选择一座建筑。';

  @override
  String get airlineErrCatalogUnavailable => '机场目录不可用。';

  @override
  String get airlineErrChooseSpeed => '请选择 1×、4× 或 12×。';

  @override
  String get airlineErrUnknownCommand => '未知的机场指令。';

  @override
  String get airlineErrInvalidCommand => '无效的机场指令。';

  @override
  String get airlineErrNoPanel => '该面板不存在。';

  @override
  String get airlineTabFleet => '机队';

  @override
  String get airlineTabRoutes => '航线';

  @override
  String get airlineTabHub => '枢纽';

  @override
  String get airlineTabFinances => '财务';

  @override
  String get airlinePause => '暂停';

  @override
  String get airlineResume => '继续';

  @override
  String airlineDaySemantics(int day) {
    return '第 $day 天';
  }

  @override
  String airlineSpeedSemantics(int speed) {
    return '${speed}x 速度';
  }

  @override
  String get airlineTakeOff => '起飞';

  @override
  String get airlineChooseHubToContinue => '请选择一个枢纽以继续。';

  @override
  String get airlineStartAirlineTitle => '创办航空公司';

  @override
  String get airlinePickHubBlurb => '选择一个基地机场。你所有的航班都从这里出发，它也是你要逐步扩建的场地。';

  @override
  String get airlineNameLabel => '航空公司名称';

  @override
  String get airlineHomeHubLabel => '基地枢纽';

  @override
  String airlineHubOptionDetail(String name, String runway, String country) {
    return '$name · $runway 米跑道 · $country';
  }

  @override
  String get airlineBackToAirport => '返回机场';

  @override
  String get airlineRoutesEstimateNote => '航线估算假设飞机全天运营。机场收入来自你所排定的航班。';

  @override
  String get airlineSceneStartFailedWindows =>
      '机场未能启动。请检查是否已安装 Microsoft Edge WebView2 运行时，然后重试。';

  @override
  String get airlineSceneStartFailedAndroid =>
      '机场未能启动。请更新 Android 系统 WebView，然后重试。';

  @override
  String get airlineSceneConnectionLost => '与机场的连接中断。请重试以重新连接。';

  @override
  String get airlineSceneWebglFailed => '无法初始化 WebGL。';

  @override
  String airlineSceneLoadFailed(String error) {
    return '无法加载内置机场：$error';
  }

  @override
  String get airlineReloadAirport => '重新加载机场';

  @override
  String get airlineAwayTitle => '你不在时';

  @override
  String airlineAwayDuration(String duration, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 天',
    );
    return '离开 $duration · 已飞行 $_temp0';
  }

  @override
  String get airlineAwayEarned => '盈利';

  @override
  String get airlineAwayLost => '亏损';

  @override
  String get airlineAwayIncome => '收入';

  @override
  String get airlineAwayCosts => '成本';

  @override
  String get airlineAwayPassengers => '乘客';

  @override
  String get airlineAwayOfflineRate => '离线费率';

  @override
  String airlineAwayCapped(int elapsed, int maxDays) {
    String _temp0 = intl.Intl.pluralLogic(
      elapsed,
      locale: localeName,
      other: '$elapsed 天',
    );
    return '已过去 $_temp0，但离开期间最多只计算 $maxDays 天。其余时间未飞行。';
  }

  @override
  String get airlineBackToWork => '回去工作';

  @override
  String get airlineLabelDay => '天';

  @override
  String get airlineLabelSeats => '座位';

  @override
  String get airlineLabelRange => '航程';

  @override
  String get airlineLabelHours => '飞行小时';

  @override
  String get airlineLabelLease => '租赁';

  @override
  String get airlineLabelResale => '转售价值';

  @override
  String get airlineLabelCruise => '巡航速度';

  @override
  String get airlineLabelRunway => '跑道';

  @override
  String get airlineLabelAircraft => '飞机';

  @override
  String get airlineLabelRoutes => '航线';

  @override
  String get airlineLabelDistance => '距离';

  @override
  String get airlineLabelDailyDemand => '每日需求';

  @override
  String get airlineLabelFairFare => '合理票价';

  @override
  String get airlineLabelRunwayThere => '目的地跑道';

  @override
  String get airlineLabelType => '机型';

  @override
  String get airlineLabelMaintenance => '维护';

  @override
  String get airlineLabelFuel => '燃油';

  @override
  String get airlineLabelUpkeep => '维护费';

  @override
  String airlineFactPerDay(String amount) {
    return '$amount/天';
  }

  @override
  String airlineFactMetres(String value) {
    return '$value 米';
  }

  @override
  String airlineFactKmh(String speed) {
    return '$speed 公里/时';
  }

  @override
  String get airlineRunwayNone => '无';

  @override
  String get airlineFinCash => '现金';

  @override
  String get airlineFinChartEmpty => '经营几天后，余额图表会显示在这里。';

  @override
  String get airlineFinSoFar => '航空公司至今';

  @override
  String airlineFinDayHeading(String day) {
    return '第 $day 天';
  }

  @override
  String get airlineFinStatFlightsFlown => '已飞航班';

  @override
  String get airlineFinStatPassengers => '已运送乘客';

  @override
  String get airlineFinStatFuelPrice => '燃油价格';

  @override
  String get airlineFinLineTickets => '机票收入';

  @override
  String get airlineFinLineCargo => '货运';

  @override
  String get airlineFinLineCrew => '机组';

  @override
  String get airlineFinLineAirportFees => '机场费';

  @override
  String get airlineFinLineHubUpkeep => '枢纽维护费';

  @override
  String get airlineFinLineLeasePayments => '租赁付款';

  @override
  String airlineFinDaySummary(String flights, String passengers) {
    return '$flights 次航班 · $passengers 名乘客';
  }

  @override
  String get airlineFinFieldTitle => '场地';

  @override
  String airlineFinLandAtMax(String size) {
    return '你的土地为 $size × $size，这是机场管理局能卖给你的最大面积。';
  }

  @override
  String airlineFinLandGrow(String size) {
    return '你的土地为 $size × $size。多买一些就能再建一座航站楼及其配套登机口。';
  }

  @override
  String get airlineFinAtLimit => '已达上限';

  @override
  String airlineFinBuyLand(String price) {
    return '购买土地 · $price';
  }

  @override
  String airlineFleetCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 架飞机',
      zero: '暂无飞机',
    );
    return '$_temp0';
  }

  @override
  String get airlineFleetAcquire => '购入';

  @override
  String get airlineFleetEmptyTitle => '你的机库是空的';

  @override
  String get airlineFleetEmptySubtitle => '购买或租赁一架飞机，开始飞行吧。';

  @override
  String get airlineFleetBrowse => '浏览飞机';

  @override
  String airlineFleetInCheck(String days) {
    return '检修中 · $days天';
  }

  @override
  String airlineFleetDetail(String registration, String maker) {
    return '$registration · $maker';
  }

  @override
  String airlineFleetDetailLeased(String registration, String maker) {
    return '$registration · $maker · 租赁';
  }

  @override
  String get airlineFleetReturnTitle => '归还这架飞机？';

  @override
  String get airlineFleetSellTitle => '出售这架飞机？';

  @override
  String airlineFleetReturnBody(String registration) {
    return '$registration 将归还给出租方，每日租金随之停止。';
  }

  @override
  String airlineFleetSellBody(String registration, String value, String price) {
    return '$registration 将以 $value 售出，远低于当初的 $price 购价。';
  }

  @override
  String get airlineFleetKeepIt => '保留';

  @override
  String get airlineFleetReturn => '归还';

  @override
  String get airlineFleetSell => '出售';

  @override
  String get airlineFleetOpenRouteFirst => '请先开通航线';

  @override
  String get airlineFleetUnassigned => '未分配';

  @override
  String get airlineMarketTitle => '飞机市场';

  @override
  String airlineMarketJoinedFleet(String name) {
    return '$name 已加入机队。';
  }

  @override
  String airlineMarketNeedsRunway(String needed, String longest) {
    return '需要 $needed 跑道；你最长的跑道为 $longest。你仍可以购买，并逐步扩建至所需长度。';
  }

  @override
  String get airlineMarketLease => '租赁';

  @override
  String get airlineMarketBuy => '购买';

  @override
  String get airlineRoutesEmptyTitle => '还没有航线';

  @override
  String get airlineRoutesEmptySubtitle => '点击地图上的机场，开通你的第一条航线。';

  @override
  String airlineRoutesSummary(int routes, int gates) {
    String _temp0 = intl.Intl.pluralLogic(
      routes,
      locale: localeName,
      other: '$routes 条航线',
    );
    String _temp1 = intl.Intl.pluralLogic(
      gates,
      locale: localeName,
      other: '$gates 个登机口',
    );
    return '$_temp0 · $_temp1';
  }

  @override
  String get airlineRoutesNoUsableAircraft =>
      '目录中暂无飞机能从你的枢纽执飞此航线——你需要更长的跑道，或者这段航程超出了所有可购买机型的航程。';

  @override
  String airlineRoutesCanBeFlownBy(String names) {
    return '可执飞机型：$names。';
  }

  @override
  String airlineRoutesCanBeFlownByMore(String names, String more) {
    return '可执飞机型：$names 等，另有 $more 种。';
  }

  @override
  String airlineRoutesOpenRoute(String price) {
    return '开通航线 · $price';
  }

  @override
  String airlineRoutesPax(String count) {
    return '$count 名乘客';
  }

  @override
  String get airlineRoutesNoAircraft => '无飞机';

  @override
  String airlineRoutesAssigned(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已分配 $count 架',
    );
    return '$_temp0';
  }

  @override
  String get airlineRoutesFare => '票价';

  @override
  String get airlineRoutesCabinFilled => '客舱上座率';

  @override
  String get airlineRoutesNoAircraftAssigned => '未分配飞机';

  @override
  String get airlineRoutesProjectedToday => '今日预计';

  @override
  String get airlineRoutesAssignInFleet => '在机队中分配一架';

  @override
  String airlineRoutesProjection(String profit, String pax) {
    return '$profit · $pax 名乘客';
  }

  @override
  String get airlineRoutesCloseRoute => '关闭此航线';

  @override
  String get airlineHubFailed => '操作未成功。';

  @override
  String airlineHubTileTooltip(String name, String blurb) {
    return '$name — $blurb';
  }

  @override
  String airlineHubTileSemantics(String name, String price) {
    return '$name，$price';
  }

  @override
  String airlineHubTileSemanticsTooExpensive(String name, String price) {
    return '$name，$price，太贵';
  }

  @override
  String get airlineHubRotate => '旋转';

  @override
  String get airlineHubDemolish => '拆除';

  @override
  String get airlineHubGates => '登机口';

  @override
  String get airlineHubNotOnTerminal => '未连接航站楼';

  @override
  String get calcNothingToWorkOut => '还没有可计算的内容。';

  @override
  String get calcUndefined => '未定义';

  @override
  String calcNotANumber(String text) {
    return '\"$text\" 不是数字。';
  }

  @override
  String calcUnknownCharacter(String character) {
    return '看不懂 \"$character\"。';
  }

  @override
  String calcUnknownName(String name) {
    return '不认识 \"$name\"。';
  }

  @override
  String calcUnexpectedToken(String token) {
    return '\"$token\" 放错位置了。';
  }

  @override
  String get calcStopsTooEarly => '表达式提前结束了。';

  @override
  String get calcBracketLeftOpen => '有一个括号没有闭合。';

  @override
  String calcExpectedSymbol(String symbol) {
    return '应为 \"$symbol\"。';
  }

  @override
  String calcArgCountExact(String name, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个值',
    );
    return '$name 需要 $_temp0。';
  }

  @override
  String calcArgCountRange(String name, int minCount, int maxCount) {
    return '$name 需要 $minCount 到 $maxCount 个值。';
  }

  @override
  String get calcFactorialWholeNumbers => '阶乘只适用于从 0 开始的整数。';

  @override
  String get calcCombinatoricsWholeNumbers => 'nCr 和 nPr 需要从 0 开始的整数。';

  @override
  String get audioToolsInvalidSnapshot => '无效的音频工具快照。';

  @override
  String get autoClickerPressNewHotkey => '按下新的快捷键';

  @override
  String get autoClickerWindowsOnlyBody =>
      '自动点击器会模拟真实的鼠标点击，这只能在 luma 的 Windows 桌面版中使用。';

  @override
  String get autoClickerClicking => '正在点击…';

  @override
  String get autoClickerStopped => '已停止';

  @override
  String autoClickerClicksSoFar(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已点击 $count 次',
    );
    return '$_temp0';
  }

  @override
  String autoClickerStartHint(String hotkey) {
    return '点击开始，或在任何地方按 $hotkey';
  }

  @override
  String get autoClickerStopClicking => '停止点击';

  @override
  String get autoClickerStartClicking => '开始点击';

  @override
  String get autoClickerPickFixedFirst => '开始前请先在下方选择固定位置。';

  @override
  String get autoClickerRandomHelpExact => '为每次点击的间隔加入 ± 随机值。保持 0 则为精确定时。';

  @override
  String autoClickerRandomHelpRange(String low, String high) {
    return '每次点击的间隔在 $low 到 $high 毫秒之间（至少 1 毫秒）。';
  }

  @override
  String get autoClickerClickEvery => '点击间隔';

  @override
  String get autoClickerHours => '小时';

  @override
  String get autoClickerMinutes => '分钟';

  @override
  String get autoClickerSeconds => '秒';

  @override
  String get autoClickerMillis => '毫秒';

  @override
  String get autoClickerRandomOffset => '随机偏移';

  @override
  String get autoClickerMilliseconds => '毫秒';

  @override
  String get autoClickerMouseButton => '鼠标按键';

  @override
  String get autoClickerLeft => '左键';

  @override
  String get autoClickerMiddle => '中键';

  @override
  String get autoClickerRight => '右键';

  @override
  String get autoClickerClickType => '点击类型';

  @override
  String get autoClickerSingle => '单击';

  @override
  String get autoClickerDouble => '双击';

  @override
  String get autoClickerClickLocation => '点击位置';

  @override
  String get autoClickerCurrentCursor => '当前光标';

  @override
  String get autoClickerFixedPosition => '固定位置';

  @override
  String autoClickerHoldCursor(int countdown) {
    return '将光标悬停在目标上… $countdown';
  }

  @override
  String autoClickerTarget(String x, String y) {
    return '目标：$x, $y';
  }

  @override
  String get autoClickerNoPositionYet => '尚未设置位置';

  @override
  String get autoClickerPicking => '选取中…';

  @override
  String get autoClickerPickLocation => '选择位置';

  @override
  String get autoClickerRepeat => '重复';

  @override
  String get autoClickerUntilStopped => '直到停止';

  @override
  String get autoClickerSetAmount => '指定次数';

  @override
  String get autoClickerClicksTotal => '次点击';

  @override
  String get autoClickerHotkeyLabel => '开始/停止快捷键';

  @override
  String get autoClickerChange => '更改';

  @override
  String get autoClickerHotKeyRegisterFailed => '无法注册全局快捷键，可能已被其他应用占用。';

  @override
  String get autoClickerInvalidSnapshot => '无效的自动点击器快照。';

  @override
  String get bulletinBoardNewNote => '新便签';

  @override
  String get bulletinBoardNewChecklist => '新清单';

  @override
  String bulletinBoardChecklistItem(String number) {
    return '项目 $number';
  }

  @override
  String get bulletinBoardNote => '便签';

  @override
  String get bulletinBoardIdea => '灵感';

  @override
  String get bulletinBoardChecklist => '清单';

  @override
  String get bulletinBoardImage => '图片';

  @override
  String get bulletinBoardNoteContentHint => '便签内容...';

  @override
  String get bulletinBoardQuickIdeaHint => '快速记录灵感...';

  @override
  String get bulletinBoardAddItem => '+ 添加项目';

  @override
  String get bulletinBoardNoImage => '没有图片';

  @override
  String get bulletinBoardImageNotFound => '找不到图片';

  @override
  String get calcErrorHasX => '其中包含 x，请按“绘制”来绘制它。';

  @override
  String get calcPlotNeedsExpression => '请先输入类似 x^2 - 3 的内容。';

  @override
  String get calcStorageFullFunctionNotSaved => '本地存储已满，因此未保存此函数。';

  @override
  String get calcConvertUnitsTooltip => '单位换算';

  @override
  String get calcModeBasic => '基础';

  @override
  String get calcModeAdvanced => '高级';

  @override
  String get calcSwitchToRadians => '切换到弧度';

  @override
  String get calcSwitchToDegrees => '切换到度';

  @override
  String get calcKeypadTab => '键盘';

  @override
  String get calcGraphTab => '图表';

  @override
  String calcPlotAs(String expression) {
    return '按 y = $expression 绘制';
  }

  @override
  String get calcHistoryEmpty => '你计算过的算式会显示在这里。';

  @override
  String get calcFunctionsTitle => '函数';

  @override
  String get calcNothingPlotted =>
      '还没有绘制任何内容。输入含 x 的表达式，例如 x^2 - 3 或 sin(x)，然后按“绘制”。';

  @override
  String get calcFunctionHide => '隐藏';

  @override
  String get calcFunctionShow => '显示';

  @override
  String get calcClearTrace => '清除追踪';

  @override
  String get calcResetView => '重置视图';

  @override
  String get calcPlotFunctionTitle => '绘制函数';

  @override
  String get calcEditFunctionTitle => '编辑函数';

  @override
  String get calcFunctionEmpty => '请先输入一个关于 x 的函数。';

  @override
  String get calcStorageFullNotSaved => '本地存储已满，因此未保存。';

  @override
  String get calcFunctionColour => '颜色';

  @override
  String get calcPlot => '绘制';

  @override
  String get calcConvertFrom => '从';

  @override
  String get calcConvertTo => '到';

  @override
  String get calcConvertEveryUnit => '所有单位';

  @override
  String get calcConvertSwapUnits => '交换单位';

  @override
  String get calcConvertUseInCalculator => '在计算器中使用';

  @override
  String get calcInvalidSnapshot => '无效的计算器快照。';

  @override
  String get calcCategoryLength => '长度';

  @override
  String get calcCategoryWeight => '质量';

  @override
  String get calcCategoryTemperature => '温度';

  @override
  String get calcCategorySpeed => '速度';

  @override
  String get calcCategoryArea => '面积';

  @override
  String get calcCategoryVolume => '体积';

  @override
  String get calcCategoryTime => '时间';

  @override
  String get calcCategoryData => '数据';

  @override
  String get calcCategoryPressure => '压力';

  @override
  String get calcCategoryEnergy => '能量';

  @override
  String get calcCategoryAngle => '角度';

  @override
  String get calcUnitKilometre => '千米';

  @override
  String get calcUnitMetre => '米';

  @override
  String get calcUnitCentimetre => '厘米';

  @override
  String get calcUnitMillimetre => '毫米';

  @override
  String get calcUnitMile => '英里';

  @override
  String get calcUnitYard => '码';

  @override
  String get calcUnitFoot => '英尺';

  @override
  String get calcUnitInch => '英寸';

  @override
  String get calcUnitNauticalMile => '海里';

  @override
  String get calcUnitTonne => '吨';

  @override
  String get calcUnitKilogram => '千克';

  @override
  String get calcUnitGram => '克';

  @override
  String get calcUnitMilligram => '毫克';

  @override
  String get calcUnitPound => '磅';

  @override
  String get calcUnitOunce => '盎司';

  @override
  String get calcUnitStone => '英石';

  @override
  String get calcUnitCelsius => '摄氏度';

  @override
  String get calcUnitFahrenheit => '华氏度';

  @override
  String get calcUnitKelvin => '开尔文';

  @override
  String get calcUnitKilometresPerHour => '千米每小时';

  @override
  String get calcUnitMetresPerSecond => '米每秒';

  @override
  String get calcUnitMilesPerHour => '英里每小时';

  @override
  String get calcUnitKnot => '节';

  @override
  String get calcUnitFeetPerSecond => '英尺每秒';

  @override
  String get calcUnitSquareKilometre => '平方千米';

  @override
  String get calcUnitHectare => '公顷';

  @override
  String get calcUnitSquareMetre => '平方米';

  @override
  String get calcUnitSquareCentimetre => '平方厘米';

  @override
  String get calcUnitSquareMile => '平方英里';

  @override
  String get calcUnitAcre => '英亩';

  @override
  String get calcUnitSquareYard => '平方码';

  @override
  String get calcUnitSquareFoot => '平方英尺';

  @override
  String get calcUnitCubicMetre => '立方米';

  @override
  String get calcUnitLitre => '升';

  @override
  String get calcUnitMillilitre => '毫升';

  @override
  String get calcUnitGallonUs => '加仑（美制）';

  @override
  String get calcUnitGallonUk => '加仑（英制）';

  @override
  String get calcUnitQuartUs => '夸脱（美制）';

  @override
  String get calcUnitPintUs => '品脱（美制）';

  @override
  String get calcUnitCupUs => '杯（美制）';

  @override
  String get calcUnitFluidOunceUs => '液量盎司（美制）';

  @override
  String get calcUnitTablespoonUs => '汤匙（美制）';

  @override
  String get calcUnitTeaspoonUs => '茶匙（美制）';

  @override
  String get calcUnitMillisecond => '毫秒';

  @override
  String get calcUnitSecond => '秒';

  @override
  String get calcUnitMinute => '分钟';

  @override
  String get calcUnitHour => '小时';

  @override
  String get calcUnitDay => '天';

  @override
  String get calcUnitWeek => '周';

  @override
  String get calcUnitMonth30Days => '月（30天）';

  @override
  String get calcUnitYear365Days => '年（365天）';

  @override
  String get calcUnitBit => '比特';

  @override
  String get calcUnitByte => '字节';

  @override
  String get calcUnitKilobyte => '千字节';

  @override
  String get calcUnitMegabyte => '兆字节';

  @override
  String get calcUnitGigabyte => '吉字节';

  @override
  String get calcUnitTerabyte => '太字节';

  @override
  String get calcUnitKibibyte => '二进制千字节';

  @override
  String get calcUnitMebibyte => '二进制兆字节';

  @override
  String get calcUnitGibibyte => '二进制吉字节';

  @override
  String get calcUnitTebibyte => '二进制太字节';

  @override
  String get calcUnitPascal => '帕斯卡';

  @override
  String get calcUnitHectopascal => '百帕';

  @override
  String get calcUnitKilopascal => '千帕';

  @override
  String get calcUnitBar => '巴';

  @override
  String get calcUnitMillibar => '毫巴';

  @override
  String get calcUnitAtmosphere => '标准大气压';

  @override
  String get calcUnitPoundPerSquareInch => '磅每平方英寸';

  @override
  String get calcUnitMillimetreOfMercury => '毫米汞柱';

  @override
  String get calcUnitJoule => '焦耳';

  @override
  String get calcUnitKilojoule => '千焦';

  @override
  String get calcUnitCalorie => '卡路里';

  @override
  String get calcUnitKilocalorie => '千卡';

  @override
  String get calcUnitWattHour => '瓦时';

  @override
  String get calcUnitKilowattHour => '千瓦时';

  @override
  String get calcUnitBritishThermalUnit => '英热单位';

  @override
  String get calcUnitDegree => '度';

  @override
  String get calcUnitRadian => '弧度';

  @override
  String get calcUnitGradian => '百分度';

  @override
  String get calcUnitTurn => '圈';

  @override
  String get calcUnitArcminute => '角分';

  @override
  String get calcUnitArcsecond => '角秒';

  @override
  String get calendarRepeatNone => '不重复';

  @override
  String get calendarRepeatDaily => '每天';

  @override
  String get calendarRepeatWeekly => '每周';

  @override
  String get calendarRepeatMonthly => '每月';

  @override
  String get calendarRepeatYearly => '每年';

  @override
  String get calendarViewDay => '日';

  @override
  String get calendarViewWeek => '周';

  @override
  String get calendarViewMonth => '月';

  @override
  String get calendarViewAgenda => '议程';

  @override
  String get calendarNewEvent => '新建活动';

  @override
  String get calendarAddEvent => '添加活动';

  @override
  String get calendarSearchHint => '搜索活动';

  @override
  String calendarMoreCount(int count) {
    return '还有 $count 个';
  }

  @override
  String calendarEventCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个活动',
      zero: '没有活动',
    );
    return '$_temp0';
  }

  @override
  String get calendarEmptyDayTitle => '空白的一天';

  @override
  String get calendarEmptyDaySubtitle => '在这里添加点有趣的事吧。';

  @override
  String get calendarSetDinnerForDay => '设置这一天的晚餐';

  @override
  String get calendarDinnerLabel => '晚餐';

  @override
  String get calendarAllDay => '全天';

  @override
  String get calendarAllDayStrip => '全天';

  @override
  String calendarAllDayDays(int count) {
    return '全天 · $count 天';
  }

  @override
  String get calendarReminderAtStart => '开始时';

  @override
  String calendarReminderDaysBefore(int count) {
    return '提前 $count 天';
  }

  @override
  String calendarReminderHoursBefore(int count) {
    return '提前 $count 小时';
  }

  @override
  String calendarReminderMinutesShort(int count) {
    return '提前 $count 分钟';
  }

  @override
  String get calendarNothingComingUp => '近期没有安排';

  @override
  String get calendarAgendaEmptySubtitle => '你计划的内容都会显示在这里。';

  @override
  String calendarNoEventsMatch(String query) {
    return '没有与“$query”匹配的活动';
  }

  @override
  String get calendarSearchEmptySubtitle => '试试其他标题、地点或备注。';

  @override
  String calendarSearchResultCount(int count, String query) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '“$query”共 $count 个结果',
    );
    return '$_temp0';
  }

  @override
  String get calendarEditEvent => '编辑活动';

  @override
  String get calendarEventTitleHint => '活动标题';

  @override
  String get calendarStarts => '开始';

  @override
  String get calendarEnds => '结束';

  @override
  String get calendarRepeat => '重复';

  @override
  String get calendarLocation => '地点';

  @override
  String get calendarReminder => '提醒';

  @override
  String get calendarAddPlace => '添加地点';

  @override
  String get calendarAddDetails => '添加详情';

  @override
  String calendarSharedByView(String author) {
    return '由 $author 分享 — 仅可查看';
  }

  @override
  String get calendarFamilyMemberFallback => '一位家庭成员';

  @override
  String get calendarShareJustMe => '仅自己';

  @override
  String get calendarShareWholeFamily => '全家';

  @override
  String get calendarShareChoosePeople => '选择成员';

  @override
  String get calendarNoOtherMembers => '还没有其他家庭成员。';

  @override
  String get calendarGiveTitle => '请为活动填写标题。';

  @override
  String get calendarChooseShareOne => '请至少选择一位要分享的人。';

  @override
  String get calendarDeleteEvent => '删除活动';

  @override
  String get calendarRepeatsForever => '永久重复';

  @override
  String calendarRepeatsUntil(String date) {
    return '截至 $date';
  }

  @override
  String get calendarClearEndDate => '清除结束日期';

  @override
  String get calendarSetEnd => '设置结束';

  @override
  String get calendarChangeEnd => '更改';

  @override
  String get calendarReminderNone => '无提醒';

  @override
  String get calendarReminderAtStartTime => '开始时提醒';

  @override
  String calendarReminderMinutesBefore(int count) {
    return '提前 $count 分钟';
  }

  @override
  String get calendarReminderHourBefore => '提前 1 小时';

  @override
  String get calendarReminderDayBefore => '提前 1 天';

  @override
  String get calendarDinnerNameRequired => '请为晚餐取个名字。';

  @override
  String get calendarDishNameHint => '菜名';

  @override
  String get calendarServings => '份量';

  @override
  String get calendarMinutes => '分钟';

  @override
  String get calendarIngredients => '食材';

  @override
  String get calendarAddIngredient => '添加食材';

  @override
  String get calendarInstructions => '做法';

  @override
  String get calendarInstructionsHint => '做法说明';

  @override
  String get calendarEditDinner => '编辑晚餐';

  @override
  String get calendarSetDinner => '设置晚餐';

  @override
  String get calendarIngredientHint => '例如 2 块鸡胸肉';

  @override
  String get calendarRemoveDinner => '删除晚餐';

  @override
  String get calendarWhatYouNeed => '所需食材';

  @override
  String get calendarDinnerEmpty => '还没有添加食材或做法。';

  @override
  String calendarServingsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 份',
    );
    return '$_temp0';
  }

  @override
  String calendarMinutesShort(int count) {
    return '$count 分钟';
  }

  @override
  String get cardWalletAddCard => '添加卡片';

  @override
  String get cardWalletNoCardsTitle => '还没有卡片';

  @override
  String get cardWalletNoCardsSubtitle => '添加你的第一张积分或会员卡，它就会出现在这里，随时可以扫描。';

  @override
  String get cardWalletReadOnlyNotice =>
      '卡片在手机上添加，因为相机和 NFC 读取器都在手机上。开启卡包同步后，卡片会显示在这里供查看和出示。';

  @override
  String get cardWalletTapToScan => '轻触扫描';

  @override
  String get cardWalletNoCodeToShow => '没有可显示的代码';

  @override
  String cardWalletValueNotValidFor(String format) {
    return '此值不适用于 $format。';
  }

  @override
  String get cardWalletEmptyTag => '（空标签）';

  @override
  String get cardWalletEmulationNote =>
      '轻触扫描模拟功能在 luma 手机应用中运行。在此设备上，你可以复制标签数据，或扫描上方的二维码。';

  @override
  String get cardWalletCouldntScan => '无法扫描';

  @override
  String get cardWalletReadyToScan => '准备扫描';

  @override
  String get cardWalletScanATag => '扫描标签';

  @override
  String get cardWalletHoldFlat => '将卡片平放在手机背面并保持不动——较大的卡片需要一秒钟才能读取。';

  @override
  String cardWalletScanUnexpectedError(String error) {
    return '扫描时出错。($error)';
  }

  @override
  String get cardWalletScanBarcodeTitle => '扫描条形码';

  @override
  String get cardWalletScanBarcodeHint => '将相机对准卡片上的条形码或二维码。';

  @override
  String get cardWalletEditCard => '编辑卡片';

  @override
  String get cardWalletCategoryOptional => '分类（可选）';

  @override
  String get cardWalletCategoryHint => '积分、会员、交通…';

  @override
  String get cardWalletNfcTagData => 'NFC 标签数据';

  @override
  String get cardWalletCardNumberLabel => '卡号 / 条形码值';

  @override
  String get cardWalletScanTag => '扫描标签';

  @override
  String get cardWalletScan => '扫描';

  @override
  String get cardWalletFromImage => '从图片';

  @override
  String get cardWalletNfcHintScanOrPaste => '点按“扫描标签”，或粘贴（文本或十六进制）';

  @override
  String get cardWalletNfcHintPaste => '粘贴标签内容（文本或十六进制）';

  @override
  String get cardWalletCodeHintScan => '在上方扫描，或直接输入，例如 2601234567890';

  @override
  String get cardWalletCodeHint => '例如 2601234567890';

  @override
  String get cardWalletNotesOptional => '备注（可选）';

  @override
  String get cardWalletNotesHint => 'PIN、入会时间、任何有用的信息';

  @override
  String get cardWalletNameRequired => '请为卡片命名。';

  @override
  String get cardWalletEnterNfcData => '请输入 NFC 标签数据。';

  @override
  String get cardWalletEnterCardNumber => '请输入卡号或条形码值。';

  @override
  String cardWalletCantEncodeAs(String format) {
    return '此值无法编码为 $format。请选择其他格式，或重新开启自动检测。';
  }

  @override
  String cardWalletSaveFailed(String error) {
    return '无法保存卡片。($error)';
  }

  @override
  String cardWalletScannedTag(String source) {
    return '已扫描标签（$source）';
  }

  @override
  String get cardWalletSourceTagUid => '标签 UID';

  @override
  String get cardWalletSourceNdef => 'NDEF 记录';

  @override
  String get cardWalletNoCodeInImage => '该图片中未找到条形码或二维码。';

  @override
  String cardWalletImageReadFailed(String error) {
    return '无法读取该图片。($error)';
  }

  @override
  String cardWalletScannedFormat(String format) {
    return '已扫描 $format';
  }

  @override
  String cardWalletDetectionOff(String format) {
    return '$format · 自动检测已关闭';
  }

  @override
  String get cardWalletStatusWaiting => '扫描或输入代码，luma 会自动选择格式';

  @override
  String cardWalletRecognizedAs(String format) {
    return '识别为 $format';
  }

  @override
  String cardWalletNoStandardMatch(String format) {
    return '没有标准匹配，使用 $format';
  }

  @override
  String get cardWalletChange => '更改';

  @override
  String get cardWalletAdvanced => '高级';

  @override
  String get cardWalletAutoDetect => '自动检测格式';

  @override
  String get cardWalletAutoDetectHint => 'luma 读取该值并选择匹配的条码格式。';

  @override
  String get cardWalletFormat => '格式';

  @override
  String get cardWalletFormatNfc => 'NFC 标签';

  @override
  String get cardWalletNfcTagReady => 'NFC 标签已就绪';

  @override
  String get cardWalletPreviewHere => '预览将显示在这里';

  @override
  String cardWalletNotValidYet(String format) {
    return '尚不适用于 $format';
  }

  @override
  String get cardWalletDeleteTitle => '删除卡片？';

  @override
  String get cardWalletDeleteBody => '这将从此设备的卡包中移除该卡片。';

  @override
  String get cardWalletNfcUnavailable => '此设备不支持 NFC 扫描。';

  @override
  String get cardWalletNfcOff => '此处 NFC 已关闭或不受支持。请在设备设置中开启后重试。';

  @override
  String cardWalletNfcStartFailed(String error) {
    return '无法启动 NFC 读取器。($error)';
  }

  @override
  String get cardWalletNfcNoTag => '未检测到标签。请将卡片平放在手机背面后重试。';

  @override
  String get cardWalletNfcReadFailed => '无法读取该标签，它似乎是空的或不受支持。';

  @override
  String get cardWalletNfcPaymentCardRefused =>
      '这看起来是银行卡或信用卡——为了您的安全，luma 不会复制支付卡。请改为添加积分、酒店、交通或活动卡。';

  @override
  String get cardWalletNfcEmptyTag => '无法从该标签读取任何内容，它可能是空的或已锁定。';

  @override
  String get cityPlannerLinuxTitle => '在 Linux 上不可用';

  @override
  String get cityPlannerLinuxSubtitle => 'City Planner 需要内嵌的 WebView，此平台暂不支持。';

  @override
  String get cloudFilesSessionExpired => '会话已过期，请在“设置 → 同步”中重新登录。';

  @override
  String get cloudFilesSignInFirst => '请先在“设置 → 同步”中登录。';

  @override
  String get cloudFilesBusy => '已有另一个传输正在进行。';

  @override
  String cloudFilesNotEnoughSpace(String name, String needed, String free) {
    return '空间不足：“$name”需要 $needed，但仅剩 $free 可用。';
  }

  @override
  String get cloudFilesServerFull => '服务器上已没有你账户的可用空间。';

  @override
  String get cloudFilesPartMissing => '服务器上缺少此文件的一部分。';

  @override
  String get cloudFilesIndexConflict => '无法更新文件列表，请重试。';

  @override
  String cloudFilesSizeB(String value) {
    return '$value 字节';
  }

  @override
  String cloudFilesSizeKb(String value) {
    return '$value KB';
  }

  @override
  String cloudFilesSizeMb(String value) {
    return '$value MB';
  }

  @override
  String cloudFilesSizeGb(String value) {
    return '$value GB';
  }

  @override
  String get cloudFilesSignedOutTitle => '云文件需要同步';

  @override
  String get cloudFilesSignedOutBody =>
      '请在“设置 → 同步与账户”中登录你的同步服务器，然后回到这里上传文件。文件在上传前会在此设备上加密，服务器永远无法读取。';

  @override
  String get cloudFilesHeaderSubtitle => '加密文件存放在你的服务器上，可在所有设备访问。';

  @override
  String get cloudFilesEmptyTitle => '还没有文件';

  @override
  String get cloudFilesEmptySubtitle => '添加一个文件，随时随地安全保存。';

  @override
  String get cloudFilesStorageUsed => '已用存储';

  @override
  String cloudFilesStorageOf(String used, String quota) {
    return '$used / $quota';
  }

  @override
  String cloudFilesFreeSpace(String size) {
    return '剩余 $size';
  }

  @override
  String cloudFilesSaveDialogTitle(String name) {
    return '保存 $name';
  }

  @override
  String cloudFilesSaved(String name) {
    return '已保存 $name';
  }

  @override
  String get cloudFilesDeleteTitle => '删除文件？';

  @override
  String cloudFilesDeleteBody(String name, String size) {
    return '从服务器删除“$name”？这将释放 $size，且无法撤销。';
  }

  @override
  String cloudFilesUploadingProgress(String name, String pct) {
    return '正在上传 $name… $pct%';
  }

  @override
  String cloudFilesDownloadingProgress(String name, String pct) {
    return '正在下载 $name… $pct%';
  }

  @override
  String get dataChartAggSum => '求和';

  @override
  String get dataChartAverage => '平均值';

  @override
  String get dataChartAggCount => '计数';

  @override
  String get dataChartAggMin => '最小值';

  @override
  String get dataChartAggMax => '最大值';

  @override
  String get dataChartRangeAll => '全部时间';

  @override
  String get dataChartRangeLast7 => '最近 7 天';

  @override
  String get dataChartRangeLast30 => '最近 30 天';

  @override
  String get dataChartRangeLast90 => '最近 90 天';

  @override
  String get dataChartRangeThisMonth => '本月';

  @override
  String get dataChartRangeThisYear => '今年';

  @override
  String get dataChartRangeCustom => '自定义…';

  @override
  String get dataChartSortValueDesc => '数值 ↓';

  @override
  String get dataChartSortValueAsc => '数值 ↑';

  @override
  String get dataChartSortLabelAsc => '标签 A-Z';

  @override
  String get dataChartTypeBar => '柱状图';

  @override
  String get dataChartTypeLine => '折线图';

  @override
  String get dataChartTypeArea => '面积图';

  @override
  String get dataChartTypePie => '饼图';

  @override
  String get dataChartTypeDonut => '环形图';

  @override
  String get dataChartGroupBy => '分组方式';

  @override
  String get dataChartAggregation => '聚合';

  @override
  String get dataChartValue => '数值';

  @override
  String get dataChartShow => '显示';

  @override
  String dataChartTopN(int count) {
    return '前 $count 个';
  }

  @override
  String get dataChartDateColumn => '日期列';

  @override
  String get dataChartPeriod => '时间段';

  @override
  String get dataChartGroupTags => '标签';

  @override
  String get dataChartUntagged => '未标记';

  @override
  String get dataChartEmptyGroup => '(空)';

  @override
  String dataChartNeedsNumeric(String aggregation) {
    return '请添加一个数值列来绘制数值，\n或将聚合方式切换为“$aggregation”。';
  }

  @override
  String get dataChartNoMatch => '没有符合当前筛选条件的数据';

  @override
  String get dataChartSummaryGroups => '分组';

  @override
  String get dataChartSummaryTop => '最高';

  @override
  String dataChartTitle(String aggregation, String value, String group) {
    return '按$group统计$value的$aggregation';
  }

  @override
  String get dataChartRowsWord => '行';

  @override
  String get dataChartTagWord => '标签';

  @override
  String get dataMgmtTitle => '数据管理';

  @override
  String get dataMgmtSubtitle => '根据你自己的数据集创建表格、为条目添加标签并生成图表。';

  @override
  String get dataMgmtNewDatasetHint => '新数据集名称...';

  @override
  String get dataMgmtNoDatasetsTitle => '还没有数据集';

  @override
  String get dataMgmtNoDatasetsSubtitle => '在上方创建数据集，或从 CSV 导入。';

  @override
  String dataMgmtDeleteDatasetTitle(String name) {
    return '删除“$name”？';
  }

  @override
  String get dataMgmtDeleteDatasetBody => '这将永久删除该数据集及其所有行。';

  @override
  String dataMgmtDatasetMeta(int columns, int tags) {
    String _temp0 = intl.Intl.pluralLogic(
      columns,
      locale: localeName,
      other: '$columns 列',
    );
    String _temp1 = intl.Intl.pluralLogic(
      tags,
      locale: localeName,
      other: '$tags 个标签',
    );
    String _temp2 = intl.Intl.pluralLogic(
      tags,
      locale: localeName,
      other: '  ·  $_temp1',
      zero: '',
    );
    return '$_temp0$_temp2';
  }

  @override
  String get dataMgmtTabTable => '表格';

  @override
  String get dataMgmtTabCharts => '图表';

  @override
  String get dataMgmtTags => '标签';

  @override
  String get dataMgmtImportCsv => '导入 CSV';

  @override
  String get dataMgmtExportCsv => '导出 CSV';

  @override
  String get dataMgmtSaveCsvTitle => '保存 CSV';

  @override
  String get dataMgmtImportedName => '已导入';

  @override
  String get dataMgmtManageTagsTitle => '管理标签';

  @override
  String get dataMgmtTagsExplainer =>
      '标签可以添加到任意行，并用于对图表分组——例如按来源给收入行加标签，看看哪个来源收入最多。';

  @override
  String get dataMgmtNoTagsYet => '还没有标签。';

  @override
  String get dataMgmtNewTag => '新建标签';

  @override
  String get dataMgmtNewTagTitle => '新建标签';

  @override
  String get dataMgmtEditTagTitle => '编辑标签';

  @override
  String get dataMgmtTagNameHint => '标签名称（例如：工资、副业）';

  @override
  String get dataMgmtNoColumnsTitle => '还没有列';

  @override
  String get dataMgmtNoColumnsSubtitle => '添加一列，开始构建你的表格。';

  @override
  String get dataMgmtAddColumn => '添加列';

  @override
  String get dataMgmtEditColumnTitle => '编辑列';

  @override
  String get dataMgmtColumnNameHint => '列名';

  @override
  String get dataMgmtColumnTypeLabel => '类型：';

  @override
  String get dataMgmtTypeText => '文本';

  @override
  String get dataMgmtTypeNumber => '数字';

  @override
  String get dataMgmtAddRow => '添加行';

  @override
  String get dataMgmtSearchRowsHint => '搜索行...';

  @override
  String dataMgmtRowCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 行',
    );
    return '$_temp0';
  }

  @override
  String dataMgmtRowCountFiltered(int shown, int total) {
    return '$shown / $total 行';
  }

  @override
  String get dataMgmtClearFilter => '清除筛选';

  @override
  String dataMgmtStatsSub(String avg, String max) {
    return '平均 $avg  ·  最大 $max';
  }

  @override
  String get dataMgmtDuplicateRow => '复制行';

  @override
  String get dataMgmtEditTags => '编辑标签';

  @override
  String get dataMgmtCreateTags => '创建标签…';

  @override
  String get dataMgmtManageTags => '管理标签…';

  @override
  String get deviceHealthWindowsOnlyTitle => '设备健康仅支持 Windows';

  @override
  String get deviceHealthWindowsOnlySubtitle =>
      'CPU、驱动和 Defender 数据来自仅限 Windows 的 API，因此此插件目前只能在 Windows 上运行。';

  @override
  String get deviceHealthReadingStatus => '正在读取系统状态…';

  @override
  String deviceHealthChecksRun(int checked, int total) {
    return '已完成 $checked/$total 项检查';
  }

  @override
  String get deviceHealthChecking => '检查中…';

  @override
  String get deviceHealthCheckEverything => '全部检查';

  @override
  String get deviceHealthWhatNeedsAttention => '需要注意的事项';

  @override
  String get deviceHealthErrReadStatus => '无法读取系统状态。';

  @override
  String get deviceHealthErrCpuRamUnavailable => '无法读取 CPU/内存数据。';

  @override
  String get deviceHealthErrDefenderUnavailable =>
      '无法读取 Windows Defender 状态——可能有其他杀毒软件在运行，或 Defender 服务已被禁用。';

  @override
  String get deviceHealthErrListProcesses => '无法列出进程。';

  @override
  String get deviceHealthErrWingetMissing => '此系统无法使用 winget。';

  @override
  String get deviceHealthNeedsManualUpdate => '需要手动更新——winget 无法静默完成。';

  @override
  String deviceHealthIssueRamHigh(int percent) {
    return '内存使用率非常高（$percent%）。';
  }

  @override
  String deviceHealthIssueCpuHigh(int percent) {
    return 'CPU 使用率非常高（$percent%）。';
  }

  @override
  String deviceHealthIssueBatteryDegraded(int percent) {
    return '电池健康度严重下降（已损失 $percent% 容量）。';
  }

  @override
  String deviceHealthIssueBatteryFading(int percent) {
    return '电池健康度正在下降（已损失 $percent% 容量）。';
  }

  @override
  String get deviceHealthIssueDefenderOff => 'Windows Defender 防护已关闭。';

  @override
  String get deviceHealthIssueDefinitionsOld => '杀毒软件病毒定义已过期。';

  @override
  String get deviceHealthIssueNoScan => '最近 30 天内没有病毒扫描。';

  @override
  String deviceHealthIssueBloatware(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个后台应用通常被标记为不必要。',
    );
    return '$_temp0';
  }

  @override
  String deviceHealthIssueAppUpdates(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '有 $count 个应用可更新。',
    );
    return '$_temp0';
  }

  @override
  String get deviceHealthCardAppUpdatesTitle => '应用更新';

  @override
  String get deviceHealthCardRescan => '重新扫描';

  @override
  String get deviceHealthCardScanForUpdates => '扫描更新';

  @override
  String get deviceHealthCardAppUpdatesNotScanned =>
      '尚未扫描——正在检查 winget 和 luma 的可用更新。';

  @override
  String deviceHealthCardUpdateAll(int count) {
    return '全部更新（$count）';
  }

  @override
  String deviceHealthCardUpdateSourceMayPrompt(String source) {
    return '$source，可能会弹出提示';
  }

  @override
  String get deviceHealthCardUpdateFailedHint => '无法自动更新，请自行更新。';

  @override
  String get deviceHealthCardAppsUpToDate => 'luma 检查的所有项目都已是最新。';

  @override
  String get deviceHealthCardBatteryTitle => '电池';

  @override
  String get deviceHealthCardNotCheckedYet => '尚未检查。';

  @override
  String get deviceHealthCardNoBattery => '未检测到电池——这看起来是台式机。';

  @override
  String deviceHealthCardBatteryHealth(int percent) {
    return '电池健康度：仍保留设计容量的 $percent%。';
  }

  @override
  String get deviceHealthCardBatteryNoWearData => '该电池未报告设计容量或满充容量，因此无法估算损耗。';

  @override
  String get deviceHealthBatteryDischarging => '放电中';

  @override
  String get deviceHealthBatteryOnAc => '使用交流电源';

  @override
  String get deviceHealthBatteryFullyCharged => '已充满';

  @override
  String get deviceHealthBatteryLow => '电量低';

  @override
  String get deviceHealthBatteryCritical => '电量严重不足';

  @override
  String get deviceHealthBatteryCharging => '充电中';

  @override
  String get deviceHealthBatteryPartiallyCharged => '部分充电';

  @override
  String get deviceHealthGpuUnknownName => '未知显卡';

  @override
  String get deviceHealthCardCpuRamTitle => 'CPU 和内存';

  @override
  String get deviceHealthCardDefenderTitle => '病毒和威胁防护';

  @override
  String get deviceHealthCardRealTimeOn => '实时防护已开启。';

  @override
  String get deviceHealthCardRealTimeOff => '实时防护已关闭。';

  @override
  String deviceHealthCardDefenderSummary(String definitions, String lastScan) {
    return '病毒定义：$definitions · 上次扫描：$lastScan';
  }

  @override
  String get deviceHealthCardRelativeNever => '从未';

  @override
  String get deviceHealthCardRelativeToday => '今天';

  @override
  String get deviceHealthCardRelativeYesterday => '昨天';

  @override
  String deviceHealthCardRelativeDaysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 天前',
    );
    return '$_temp0';
  }

  @override
  String get deviceHealthCardRunQuickScan => '运行快速扫描';

  @override
  String get deviceHealthCardOpenWindowsSecurity => '打开 Windows 安全中心';

  @override
  String get deviceHealthCardGpuTitle => '显卡和驱动';

  @override
  String deviceHealthCardDriverVersion(String version) {
    return '驱动 $version';
  }

  @override
  String deviceHealthCardDriverVersionDate(String version, String date) {
    return '驱动 $version · $date';
  }

  @override
  String deviceHealthCardOpenVendorTool(String vendor) {
    return '打开 $vendor 更新工具';
  }

  @override
  String get deviceHealthCardOpenWindowsUpdate => '打开 Windows 更新';

  @override
  String get deviceHealthCardGpuDisclaimer =>
      'Windows 无法直接检查驱动是否为最新版本——这些按钮会打开真正能检查的工具。不会自动安装任何内容。';

  @override
  String get deviceHealthCardProcessesTitle => '后台进程';

  @override
  String get deviceHealthCardScanProcesses => '扫描进程';

  @override
  String get deviceHealthCardProcessesNotScanned =>
      '尚未扫描——此操作会读取所有正在运行的进程，因此不会自动执行。';

  @override
  String deviceHealthCardProcessesSummary(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个进程 · 按内存排序',
    );
    return '$_temp0';
  }

  @override
  String deviceHealthCardSuggested(String label) {
    return '建议：$label';
  }

  @override
  String get deviceHealthCardEndProcess => '结束进程';

  @override
  String deviceHealthCardEndProcessTitle(String name) {
    return '结束 $name？';
  }

  @override
  String get deviceHealthCardEndProcessClosesNow => '这会立即关闭该进程，其中未保存的内容将会丢失。';

  @override
  String deviceHealthCardEndProcessWithReason(String reason) {
    return '$reason 此进程中未保存的内容将会丢失。';
  }

  @override
  String get deviceHealthStatusGood => '良好';

  @override
  String get deviceHealthStatusWarning => '需要注意';

  @override
  String get deviceHealthStatusBad => '较差';

  @override
  String get deviceHealthStatusNotChecked => '未检查';

  @override
  String get deviceHealthCardCheck => '检查';

  @override
  String get errandsEmptyTitle => '还没有事项';

  @override
  String get errandsEmptySubtitle =>
      '添加一个重复事项——每天、每周、每月或每隔几天——它会在到期当天出现在你的清单上。';

  @override
  String get errandsAddErrand => '添加事项';

  @override
  String get errandsAllDoneToday => '今天的事项全部完成——做得好！';

  @override
  String get errandsNothingDueToday => '今天没有待办事项。接下来的事项列在“即将到来”下方。';

  @override
  String get errandsComingUp => '即将到来';

  @override
  String get errandsDoneToday => '今日已完成';

  @override
  String get errandsTodayTitle => '今日事项';

  @override
  String errandsDoneOfTotal(int done, int total) {
    return '已完成 $done / $total';
  }

  @override
  String get errandsCategories => '分类';

  @override
  String get errandsNewCategory => '新建分类';

  @override
  String get errandsEditCategoryTitle => '编辑分类';

  @override
  String errandsDaysLate(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '晚 $count 天',
    );
    return '$_temp0';
  }

  @override
  String get errandsDelay => '推迟';

  @override
  String get errandsDelayByDaysTitle => '推迟几天？';

  @override
  String errandsInDays(int count) {
    return '$count 天后';
  }

  @override
  String get errandsInAWeek => '一周后';

  @override
  String get errandsCustom => '自定义…';

  @override
  String get errandsCustomDaysHint => '例如 5';

  @override
  String get errandsRepeatDaily => '每天';

  @override
  String get errandsRepeatWeekly => '每周';

  @override
  String get errandsRepeatMonthly => '每月';

  @override
  String get errandsRepeatCustom => '自定义';

  @override
  String errandsRepeatEveryDays(int count) {
    return '每 $count 天';
  }

  @override
  String errandsRepeatEveryWeeks(int count) {
    return '每 $count 周';
  }

  @override
  String errandsRepeatEveryMonths(int count) {
    return '每 $count 个月';
  }

  @override
  String get errandsEditTitle => '编辑事项';

  @override
  String get errandsNameRequired => '请为事项填写名称。';

  @override
  String get errandsIntervalInvalid => '请输入 1 到 365 天之间的重复间隔。';

  @override
  String errandsSaveFailed(String error) {
    return '无法保存事项。($error)';
  }

  @override
  String get errandsNameHint => '给植物浇水';

  @override
  String get errandsRepeats => '重复';

  @override
  String get errandsEvery => '每';

  @override
  String get errandsDays => '天';

  @override
  String get errandsNextDue => '下次到期';

  @override
  String get errandsFirstDue => '首次到期';

  @override
  String get errandsNotesOptional => '备注（可选）';

  @override
  String get errandsNotesHint => '哪些植物、哪家商店、任何有用的信息';

  @override
  String get errandsNoCategory => '无分类';

  @override
  String get errandsNoCategoriesYet => '还没有分类。';

  @override
  String get errandsCategoriesHelp => '按你喜欢的方式给清单分组——家务、健康、行政……删除分类不会删除其中的事项。';

  @override
  String get errandsCategoryNameHint => '家务';

  @override
  String get errandsCategoryNameRequired => '请为分类填写名称。';

  @override
  String get errandsDeleteTitle => '删除事项？';

  @override
  String get errandsDeleteBody => '这将从此设备中删除该事项及其计划。';

  @override
  String get errandsDeleteCategoryTitle => '删除分类？';

  @override
  String get errandsDeleteCategoryBody => '该分类中的事项会保留，并变为无分类。';

  @override
  String get errandsDueTomorrow => '明天到期';

  @override
  String errandsDueInDays(int count) {
    return '$count 天后到期';
  }

  @override
  String errandsDueOn(String date) {
    return '$date 到期';
  }

  @override
  String get fileTreePickFolderTitle => '选择要扫描的文件夹或驱动器';

  @override
  String get fileTreeNothingScanned => '尚未扫描任何内容';

  @override
  String get fileTreeNothingScannedHint => '在上方选择一个驱动器或文件夹，luma 会梳理出占用空间的内容。';

  @override
  String get fileTreeFolderEmpty => '此文件夹为空';

  @override
  String get fileTreeFolderEmptyHint => '没有找到文件，或无法读取。';

  @override
  String get fileTreeDiskUsage => '磁盘占用';

  @override
  String get fileTreeDiskUsageHint => '看清楚是什么占满了你的磁盘。';

  @override
  String get fileTreeRescan => '重新扫描';

  @override
  String get fileTreeTotalSize => '总大小';

  @override
  String get fileTreeFiles => '文件';

  @override
  String get fileTreeFolders => '文件夹';

  @override
  String get fileTreeList => '列表';

  @override
  String get fileTreeDetailed => '详细';

  @override
  String get fileTreeDrives => '驱动器';

  @override
  String get fileTreeMapping => '正在梳理您的文件…';

  @override
  String get fileTreeProgressAtBottom => '进度显示在底部。';

  @override
  String get fileTreeIndexing => '正在索引文件…';

  @override
  String get fileTreeMeasuring => '正在测量大小…';

  @override
  String fileTreeItemsFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已找到 $count 项',
    );
    return '$_temp0';
  }

  @override
  String fileTreeItemsProgress(String done, String total) {
    return '$done / $total 项';
  }

  @override
  String fileTreeBytesScanned(String size) {
    return '已扫描 $size';
  }

  @override
  String get fileTreeCancelScan => '取消扫描';

  @override
  String get fileTreeNoFilesHere => '此文件夹中没有可梳理的文件。';

  @override
  String fileTreeOtherItems(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '（另外 $count 项）',
    );
    return '$_temp0';
  }

  @override
  String get fileViewerCouldNotReadFile => '无法读取所选文件。';

  @override
  String fileViewerCouldNotOpen(String error) {
    return '无法打开此文件：$error';
  }

  @override
  String fileViewerOpenExternallyFailed(String message) {
    return '无法在外部打开：$message';
  }

  @override
  String get fileViewerTapToPick => '点击选择文件';

  @override
  String get fileViewerFormatsHint => 'PDF · DOCX · XLSX · 图片 · SVG · 文本与代码';

  @override
  String get fileViewerOpenExternally => '外部打开';

  @override
  String get fileViewerNoPreview => '此文件类型不支持预览';

  @override
  String get fileViewerOpenExternallyHint => '请使用“外部打开”在默认应用中查看。';

  @override
  String get fileViewerCannotPreview => '此处无法预览该文件类型。';

  @override
  String get fileViewerUnknownExtension => '文件';

  @override
  String fileViewerPageOf(int page, int total) {
    return '第 $page 页，共 $total 页';
  }

  @override
  String get fileViewerNoPageText => '此页没有文字';

  @override
  String get fileViewerNoPageTextHint => '此页没有可提取的文字，可能是扫描件或图片。';

  @override
  String get fileViewerNoReadableText => '此文档没有可读文字';

  @override
  String get fileViewerEmptyWorksheet => '此工作表为空';

  @override
  String fileViewerShowingRows(int shown, int total) {
    return '仅显示前 $shown 行（共 $total 行）。';
  }

  @override
  String get fileViewerLargeFile => '文件较大，仅显示前 500 KB。';

  @override
  String get fileViewerNotWordDocument => '此文件看起来不是 Word 文档。';

  @override
  String get fileViewerNoDocumentBody => '找不到文档正文。';

  @override
  String get fileViewerNoWorksheets => '此工作簿没有工作表。';

  @override
  String freeSketchImageCouldNotOpen(String error) {
    return '无法打开该图片：$error';
  }

  @override
  String freeSketchArtworkCouldNotOpen(String error) {
    return '无法打开该作品：$error';
  }

  @override
  String get freeSketchRenameArtwork => '重命名作品';

  @override
  String freeSketchDeleteConfirm(String title) {
    return '删除“$title”？';
  }

  @override
  String freeSketchDeleteBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '所有 $count 个图层都将从此设备中永久删除。如需保留副本，请先导出。',
    );
    return '$_temp0';
  }

  @override
  String get freeSketchGallery => '画廊';

  @override
  String get freeSketchGallerySubtitle => '作品会在您绘制时自动保存在此设备上。';

  @override
  String get freeSketchImportImage => '导入图片';

  @override
  String get freeSketchNew => '新建';

  @override
  String get freeSketchNewArtwork => '新建作品';

  @override
  String get freeSketchCouldNotReadGallery => '无法读取画廊';

  @override
  String get freeSketchGalleryEmpty => '您的画廊是空的';

  @override
  String get freeSketchGalleryEmptyHint =>
      '开始一幅新作品吧——铅笔、墨水、水彩、马克笔、喷枪和混合笔，支持图层、混合模式、对称和压感。可导出为 PNG、JPEG、Photoshop 或 OpenRaster。';

  @override
  String freeSketchArtworkInfo(String size, int count, String updated) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个图层',
    );
    return '$size · $_temp0 · $updated';
  }

  @override
  String get freeSketchArtworkActions => '作品操作';

  @override
  String get freeSketchDuplicate => '复制';

  @override
  String get freeSketchUntitledArtwork => '未命名作品';

  @override
  String get freeSketchCanvas => '画布';

  @override
  String get freeSketchBackground => '背景';

  @override
  String get freeSketchTransparent => '透明';

  @override
  String get freeSketchSwapSize => '交换宽度和高度';

  @override
  String get freeSketchWidthPx => '宽度（px）';

  @override
  String get freeSketchHeightPx => '高度（px）';

  @override
  String freeSketchCanvasMemory(String megabytes, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个图层',
    );
    return '每个图层 $megabytes MB · 最多 $_temp0';
  }

  @override
  String get freeSketchFirstLayerName => '图层 1';

  @override
  String get freeSketchSymmetryOff => '关闭';

  @override
  String get freeSketchSymmetryVertical => '垂直';

  @override
  String get freeSketchSymmetryHorizontal => '水平';

  @override
  String get freeSketchSymmetryQuadrant => '四象限';

  @override
  String get freeSketchSymmetryRadial => '径向';

  @override
  String get freeSketchAdjHueSaturation => '色相/饱和度';

  @override
  String get freeSketchAdjBrightnessContrast => '亮度/对比度';

  @override
  String get freeSketchAdjColorBalance => '色彩平衡';

  @override
  String get freeSketchAdjBlur => '高斯模糊';

  @override
  String get freeSketchAdjInvert => '反相';

  @override
  String get freeSketchAdjDesaturate => '黑白';

  @override
  String get freeSketchAdjParamHue => '色相';

  @override
  String get freeSketchAdjParamSaturation => '饱和度';

  @override
  String get freeSketchAdjParamLightness => '明度';

  @override
  String get freeSketchAdjParamBrightness => '亮度';

  @override
  String get freeSketchAdjParamContrast => '对比度';

  @override
  String get freeSketchAdjParamCyanRed => '青 ↔ 红';

  @override
  String get freeSketchAdjParamMagentaGreen => '品红 ↔ 绿';

  @override
  String get freeSketchAdjParamYellowBlue => '黄 ↔ 蓝';

  @override
  String get freeSketchAdjParamRadius => '半径';

  @override
  String get freeSketchBrushPencilHb => 'HB 铅笔';

  @override
  String get freeSketchBrushPencil6b => '6B 铅笔';

  @override
  String get freeSketchBrushMechanical => '自动铅笔';

  @override
  String get freeSketchBrushCharcoal => '炭笔';

  @override
  String get freeSketchBrushPastel => '软粉笔';

  @override
  String get freeSketchBrushCrayon => '蜡笔';

  @override
  String get freeSketchBrushStudioPen => '工作室钢笔';

  @override
  String get freeSketchBrushFineliner => '细线笔';

  @override
  String get freeSketchBrushBrushPen => '毛笔';

  @override
  String get freeSketchBrushCalligraphy => '书法笔尖';

  @override
  String get freeSketchBrushTechnical => '针管笔';

  @override
  String get freeSketchBrushDryInk => '干墨';

  @override
  String get freeSketchBrushRoundHard => '硬圆头';

  @override
  String get freeSketchBrushRoundSoft => '软圆头';

  @override
  String get freeSketchBrushOil => '油画';

  @override
  String get freeSketchBrushGouache => '水粉';

  @override
  String get freeSketchBrushFlatAcrylic => '平头丙烯';

  @override
  String get freeSketchBrushPaletteKnife => '调色刀';

  @override
  String get freeSketchBrushWcWash => '水彩渲染';

  @override
  String get freeSketchBrushWcRound => '圆头水彩';

  @override
  String get freeSketchBrushWcBleed => '湿润晕染';

  @override
  String get freeSketchBrushWcSpatter => '水彩飞溅';

  @override
  String get freeSketchBrushMarker => '酒精马克笔';

  @override
  String get freeSketchBrushHighlighter => '荧光笔';

  @override
  String get freeSketchBrushFeltTip => '毡头笔';

  @override
  String get freeSketchBrushAirbrush => '喷笔';

  @override
  String get freeSketchBrushFineAirbrush => '细喷笔';

  @override
  String get freeSketchBrushSpray => '喷漆';

  @override
  String get freeSketchBrushSplatter => '飞溅';

  @override
  String get freeSketchBrushSparkle => '闪光';

  @override
  String get freeSketchBrushGlow => '光晕';

  @override
  String get freeSketchBrushFoliage => '树叶';

  @override
  String get freeSketchBrushStipple => '点画';

  @override
  String get freeSketchBrushBlendSoft => '柔和涂抹';

  @override
  String get freeSketchBrushSmudge => '涂抹';

  @override
  String get freeSketchBrushBlendBristle => '硬毛涂抹';

  @override
  String get freeSketchBrushBlur => '模糊';

  @override
  String get freeSketchCategorySketching => '素描';

  @override
  String get freeSketchCategoryInking => '线稿';

  @override
  String get freeSketchCategoryPainting => '绘画';

  @override
  String get freeSketchCategoryWatercolor => '水彩';

  @override
  String get freeSketchCategoryMarkers => '马克笔';

  @override
  String get freeSketchCategoryAirbrush => '喷枪';

  @override
  String get freeSketchCategoryTexture => '纹理与特效';

  @override
  String get freeSketchCategoryBlending => '混合';

  @override
  String get freeSketchParamOpacity => '不透明度';

  @override
  String get freeSketchParamFlow => '流量';

  @override
  String get freeSketchParamHardness => '硬度';

  @override
  String get freeSketchParamSpacing => '间距';

  @override
  String get freeSketchParamStreamline => 'StreamLine';

  @override
  String get freeSketchParamSizePressure => '压力 → 大小';

  @override
  String get freeSketchParamFlowPressure => '压力 → 不透明度';

  @override
  String get freeSketchParamTaperStart => '起笔渐细';

  @override
  String get freeSketchParamTaperEnd => '收笔渐细';

  @override
  String get freeSketchParamSizeJitter => '大小抖动';

  @override
  String get freeSketchParamAngleJitter => '旋转抖动';

  @override
  String get freeSketchParamScatter => '散布';

  @override
  String get freeSketchParamRoundness => '圆度';

  @override
  String get freeSketchParamAngle => '角度';

  @override
  String get freeSketchParamGrain => '颗粒';

  @override
  String get freeSketchParamWetEdges => '湿边';

  @override
  String get freeSketchParamColorJitter => '颜色抖动';

  @override
  String get freeSketchParamStrength => '强度';

  @override
  String get freeSketchGrainNone => '无';

  @override
  String get freeSketchGrainPaper => '纸张';

  @override
  String get freeSketchGrainCanvas => '画布';

  @override
  String get freeSketchGrainRough => '粗糙';

  @override
  String get freeSketchEnginePaints => '上色';

  @override
  String get freeSketchEngineSmudges => '涂抹下方的颜色';

  @override
  String get freeSketchEngineBlurs => '模糊下方的内容';

  @override
  String get freeSketchTraitGlazes => '像马克笔一样叠色，重叠处变深';

  @override
  String get freeSketchTraitAddsLight => '增加光感';

  @override
  String freeSketchTraitGrain(String grain) {
    return '带$grain颗粒';
  }

  @override
  String get freeSketchTraitBuildsUp => '停留时会不断堆积';

  @override
  String get freeSketchListSeparator => '、';

  @override
  String freeSketchBrushDescription(
    String engine,
    String traits,
    String pressure,
  ) {
    return '$engine$traits。$pressure';
  }

  @override
  String get freeSketchPressureSizeAndOpacity => '压力会同时改变大小和不透明度。';

  @override
  String get freeSketchPressureSize => '压力会改变大小。';

  @override
  String get freeSketchPressureOpacity => '压力会改变不透明度。';

  @override
  String get freeSketchPressureNothing => '压力不会改变任何内容。';

  @override
  String get freeSketchBlendNormal => '正常';

  @override
  String get freeSketchBlendMultiply => '正片叠底';

  @override
  String get freeSketchBlendColorBurn => '颜色加深';

  @override
  String get freeSketchBlendDarken => '变暗';

  @override
  String get freeSketchBlendScreen => '滤色';

  @override
  String get freeSketchBlendColorDodge => '颜色减淡';

  @override
  String get freeSketchBlendLighten => '变亮';

  @override
  String get freeSketchBlendAdd => '添加';

  @override
  String get freeSketchBlendOverlay => '叠加';

  @override
  String get freeSketchBlendSoftLight => '柔光';

  @override
  String get freeSketchBlendHardLight => '强光';

  @override
  String get freeSketchBlendDifference => '差值';

  @override
  String get freeSketchBlendExclusion => '排除';

  @override
  String get freeSketchBlendHue => '色相';

  @override
  String get freeSketchBlendSaturation => '饱和度';

  @override
  String get freeSketchBlendColor => '颜色';

  @override
  String get freeSketchBlendLuminosity => '明度';

  @override
  String get freeSketchToolBrush => '画笔';

  @override
  String get freeSketchToolEraser => '橡皮擦';

  @override
  String get freeSketchToolSmudge => '涂抹';

  @override
  String get freeSketchToolFill => '填充';

  @override
  String get freeSketchToolGradient => '渐变';

  @override
  String get freeSketchToolShapes => '形状';

  @override
  String get freeSketchToolSelection => '选区';

  @override
  String get freeSketchToolTransform => '变换';

  @override
  String get freeSketchToolEyedropper => '吸管';

  @override
  String get freeSketchShapeLine => '直线';

  @override
  String get freeSketchShapeRectangle => '矩形';

  @override
  String get freeSketchShapeEllipse => '椭圆';

  @override
  String get freeSketchShapePolygon => '多边形';

  @override
  String get freeSketchSelectionLasso => '套索';

  @override
  String get freeSketchSelectionCombineNew => '新建';

  @override
  String get freeSketchSelectionCombineAdd => '添加';

  @override
  String get freeSketchSelectionCombineSubtract => '减去';

  @override
  String get freeSketchPresetScreen => '屏幕';

  @override
  String get freeSketchPresetSquare => '正方形';

  @override
  String get freeSketchPresetPortrait => '竖版';

  @override
  String get freeSketchPresetA4Draft => 'A4 草稿';

  @override
  String get freeSketchPresetComicPage => '漫画页';

  @override
  String get freeSketchPresetPhoneWallpaper => '手机壁纸';

  @override
  String get freeSketchExportPngNote => '合并图层，保留透明度';

  @override
  String get freeSketchExportJpegNote => '合并图层，文件最小';

  @override
  String get freeSketchExportPsdNote => '所有图层、混合模式和蒙版';

  @override
  String get freeSketchExportOraNote => '适用于 Krita、GIMP 和 MyPaint 的图层';

  @override
  String freeSketchExportDialogTitle(String format) {
    return '导出 $format';
  }

  @override
  String get freeSketchEncodeFailed => '无法编码图像。';

  @override
  String get freeSketchPixelsReadFailed => '无法读取图像像素。';

  @override
  String freeSketchLayerNumber(int number) {
    return '图层 $number';
  }

  @override
  String freeSketchCopyTitle(String title) {
    return '$title 副本';
  }

  @override
  String get freeSketchNoCanvasSize => '文档没有画布尺寸。';

  @override
  String get freeSketchBrushesTitle => '画笔';

  @override
  String freeSketchBrushesForTool(String tool) {
    return '$tool画笔';
  }

  @override
  String get freeSketchBrushLibrary => '笔刷库';

  @override
  String get freeSketchBrushSettings => '设置';

  @override
  String get freeSketchBrushCustomised => '已自定义';

  @override
  String get freeSketchInvalidSnapshot => '无效的草图快照。';

  @override
  String get freeSketchFallbackLayerName => '图层';

  @override
  String get freeSketchColourTitle => '颜色';

  @override
  String get freeSketchColourTabWheel => '色轮';

  @override
  String get freeSketchColourTabSliders => '滑块';

  @override
  String get freeSketchColourTabPalettes => '调色板';

  @override
  String get freeSketchColourSwapTooltip => '与次要颜色交换 (X)';

  @override
  String get freeSketchColourSecondaryTooltip => '次要颜色';

  @override
  String get freeSketchColourRecent => '最近使用';

  @override
  String get freeSketchColourPairTooltip => '左：新颜色 · 右：点按可恢复到开始时的颜色';

  @override
  String get freeSketchChannelHue => '色';

  @override
  String get freeSketchChannelSaturation => '饱';

  @override
  String get freeSketchChannelBrightness => '亮';

  @override
  String get freeSketchChannelRed => '红';

  @override
  String get freeSketchChannelGreen => '绿';

  @override
  String get freeSketchChannelBlue => '蓝';

  @override
  String get freeSketchPaletteBasics => '基础';

  @override
  String get freeSketchPaletteSkinTones => '肤色';

  @override
  String get freeSketchPaletteNature => '自然';

  @override
  String get freeSketchPalettePastel => '粉彩';

  @override
  String get freeSketchPaletteGreys => '灰度';

  @override
  String get freeSketchColourRemoveHint => '长按或右键点击以删除';

  @override
  String get freeSketchColourMyPalette => '我的调色板';

  @override
  String get freeSketchColourAdd => '添加颜色';

  @override
  String get freeSketchColourPaletteEmpty => '在这里保存你常用的颜色。';

  @override
  String get freeSketchLayersShowPanel => '显示图层面板';

  @override
  String get freeSketchLayerNew => '新建图层';

  @override
  String get freeSketchLayerRename => '重命名图层';

  @override
  String get freeSketchLayerNewShortcut => '新建图层 (Ctrl+Shift+N)';

  @override
  String get freeSketchLayersTitle => '图层';

  @override
  String get freeSketchLayersCollapse => '收起';

  @override
  String get freeSketchLayerAlphaLockShort => 'α 锁定';

  @override
  String get freeSketchLayerHide => '隐藏图层';

  @override
  String get freeSketchLayerShow => '显示图层';

  @override
  String get freeSketchBackgroundColour => '背景颜色';

  @override
  String get freeSketchBackgroundUseCurrent => '使用当前颜色';

  @override
  String get freeSketchBackgroundWhite => '白色';

  @override
  String get freeSketchBackgroundPaper => '暖色纸张';

  @override
  String get freeSketchBackgroundCharcoal => '炭灰';

  @override
  String get freeSketchBackgroundTransparent => '背景（透明）';

  @override
  String get freeSketchBackgroundTransparentTip => '透明背景';

  @override
  String get freeSketchBackgroundShow => '显示背景';

  @override
  String get freeSketchBlend => '混合';

  @override
  String get freeSketchBlendMode => '混合模式';

  @override
  String get freeSketchLayerOpacity => '不透明度';

  @override
  String get freeSketchLayerLock => '锁定';

  @override
  String get freeSketchLayerLockLayer => '锁定图层';

  @override
  String get freeSketchLayerAlphaLock => '锁定透明度';

  @override
  String get freeSketchLayerClip => '剪切';

  @override
  String get freeSketchLayerClipMask => '剪贴蒙版';

  @override
  String get freeSketchLayerActions => '图层操作';

  @override
  String get freeSketchLayerRenameMenu => '重命名…';

  @override
  String get freeSketchLayerDuplicateShortcut => '复制 (Ctrl+J)';

  @override
  String get freeSketchLayerMergeDownShortcut => '向下合并 (Ctrl+E)';

  @override
  String get freeSketchLayerFlattenAll => '全部拼合';

  @override
  String get freeSketchCopyShortcut => '复制 (Ctrl+C)';

  @override
  String get freeSketchPasteAsNewLayerShortcut => '粘贴为新图层 (Ctrl+V)';

  @override
  String get freeSketchLayerFillColour => '用颜色填充';

  @override
  String get freeSketchLayerClearShortcut => '清除 (Delete)';

  @override
  String get freeSketchLayerDelete => '删除图层';

  @override
  String get freeSketchToolPaintInSelection => '在选区内绘制';

  @override
  String get freeSketchDeselect => '取消选择';

  @override
  String get freeSketchFillTolerance => '容差';

  @override
  String get freeSketchAllLayers => '所有图层';

  @override
  String get freeSketchThisLayer => '当前图层';

  @override
  String get freeSketchFillGrow => '扩展';

  @override
  String get freeSketchFillShrinkTip => '收缩填充边缘';

  @override
  String get freeSketchFillGrowTip => '将填充边缘扩展到线稿下方';

  @override
  String get freeSketchGradientLinear => '线性';

  @override
  String get freeSketchGradientRadial => '径向';

  @override
  String get freeSketchGradientToTransparent => '到透明';

  @override
  String get freeSketchGradientToSecondary => '到次要颜色';

  @override
  String get freeSketchGradientDragHint => '在画布上拖动';

  @override
  String get freeSketchPolygonFewerSides => '减少边数';

  @override
  String get freeSketchPolygonMoreSides => '增加边数';

  @override
  String freeSketchPolygonSides(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 边',
    );
    return '$_temp0';
  }

  @override
  String get freeSketchShapeStroke => '描边';

  @override
  String get freeSketchShapeFill => '填充';

  @override
  String get freeSketchShapeShiftHint => '按住 Shift 保持直线/正方形';

  @override
  String freeSketchSelectionCombineTip(String mode) {
    return '$mode选区';
  }

  @override
  String get freeSketchSelectAll => '全选';

  @override
  String get freeSketchSelectInvert => '反选';

  @override
  String get freeSketchCutShortcut => '剪切 (Ctrl+X)';

  @override
  String get freeSketchClearSelectionShortcut => '清除选区 (Delete)';

  @override
  String get freeSketchTransformSelectLayerHint => '请选择一个有内容的图层';

  @override
  String get freeSketchTransformFlipH => '水平翻转';

  @override
  String get freeSketchTransformFlipV => '垂直翻转';

  @override
  String get freeSketchTransformRotate90 => '旋转 90°';

  @override
  String get freeSketchTransformUniformScale => '等比缩放（按 Shift 自由缩放）';

  @override
  String get freeSketchTransformFreeScale => '自由缩放（按 Shift 等比缩放）';

  @override
  String get freeSketchEyedropperTip => '提示：按住 Alt 使用任意工具可拾取颜色';

  @override
  String freeSketchStudioDefaultLayerName(int n) {
    return '图层 $n';
  }

  @override
  String freeSketchLayerLocked(String name) {
    return '“$name”已锁定。';
  }

  @override
  String freeSketchLayerHidden(String name) {
    return '“$name”已隐藏，请先显示再绘制。';
  }

  @override
  String get freeSketchStrokeModeErase => '擦除';

  @override
  String get freeSketchStrokeModeSmudge => '涂抹';

  @override
  String get freeSketchStrokeModeBlur => '模糊';

  @override
  String get freeSketchUndoGradient => '渐变';

  @override
  String get freeSketchUndoSelect => '选择';

  @override
  String get freeSketchUndoSelectAll => '全选';

  @override
  String get freeSketchUndoInvertSelection => '反选';

  @override
  String get freeSketchNothingToCopy => '此图层上没有可复制的内容。';

  @override
  String get freeSketchLayerCopied => '已复制图层。';

  @override
  String get freeSketchSelectionCopied => '已复制选区。';

  @override
  String get freeSketchUndoCut => '剪切';

  @override
  String get freeSketchLayerPasted => '已粘贴';

  @override
  String get freeSketchLayerEmptyTransform => '此图层为空，没有可变换的内容。';

  @override
  String get freeSketchUndoTransform => '变换';

  @override
  String get freeSketchLayerEmptyAdjust => '此图层为空，没有可调整的内容。';

  @override
  String get freeSketchUndoFill => '填充';

  @override
  String freeSketchFillFailed(String error) {
    return '填充失败：$error';
  }

  @override
  String freeSketchLayerLimit(int limit) {
    return '此画布尺寸最多允许 $limit 个图层。';
  }

  @override
  String freeSketchLayerCopyName(String name) {
    return '$name 副本';
  }

  @override
  String get freeSketchUndoDuplicateLayer => '复制图层';

  @override
  String get freeSketchUndoMergeDown => '向下合并';

  @override
  String get freeSketchLayerFlattened => '已拼合';

  @override
  String get freeSketchUndoFlatten => '拼合';

  @override
  String get freeSketchUndoReorderLayers => '调整图层顺序';

  @override
  String get freeSketchUndoLayerOpacity => '图层不透明度';

  @override
  String get freeSketchUndoFillLayer => '填充图层';

  @override
  String get freeSketchCanvasFlipH => '水平翻转画布';

  @override
  String get freeSketchCanvasFlipV => '垂直翻转画布';

  @override
  String freeSketchImageOpenFailed(String error) {
    return '无法打开该图片：$error';
  }

  @override
  String freeSketchSaveFailed(String error) {
    return '无法保存：$error';
  }

  @override
  String freeSketchExportFailed(String error) {
    return '导出失败：$error';
  }

  @override
  String get freeSketchExporting => '正在导出…';

  @override
  String get freeSketchFilling => '正在填充…';

  @override
  String get freeSketchShowInterfaceTip => '显示界面 (Tab)';

  @override
  String get freeSketchSaving => '正在保存…';

  @override
  String get freeSketchEdited => '已编辑';

  @override
  String get freeSketchFitToScreenShortcut => '适应屏幕 (Ctrl+0)';

  @override
  String freeSketchResetRotationTip(String degrees) {
    return '重置旋转 ($degrees°)';
  }

  @override
  String get freeSketchViewMirroredTip => '视图已镜像 — 点按取消镜像 (H)';

  @override
  String get freeSketchUndoTip => '撤销 (Ctrl+Z)';

  @override
  String freeSketchUndoLabelTip(String label) {
    return '撤销$label (Ctrl+Z)';
  }

  @override
  String get freeSketchRedoTip => '重做 (Ctrl+Shift+Z)';

  @override
  String freeSketchRedoLabelTip(String label) {
    return '重做$label';
  }

  @override
  String get freeSketchPenSettings => '画笔与输入设置';

  @override
  String get freeSketchBackToGallery => '返回画廊';

  @override
  String get freeSketchSymmetryTip => '对称';

  @override
  String get freeSketchViewMenu => '视图';

  @override
  String get freeSketchAdjustmentsTip => '调整';

  @override
  String get freeSketchCanvasMenu => '画布';

  @override
  String freeSketchRadialSegments(int n) {
    return '径向 × $n';
  }

  @override
  String get freeSketchMirrorRadialCopies => '镜像径向副本';

  @override
  String get freeSketchFitToScreen => '适应屏幕';

  @override
  String get freeSketchMirrorView => '镜像视图';

  @override
  String get freeSketchResetRotation => '重置旋转';

  @override
  String freeSketchSymmetryMode(String mode) {
    return '对称：$mode';
  }

  @override
  String get freeSketchImportImageAsLayer => '将图片导入为图层…';

  @override
  String freeSketchExportFormatLabel(String label, String extension) {
    return '导出 $label (.$extension)';
  }

  @override
  String get freeSketchViewFitMenu => '适应屏幕   Ctrl+0';

  @override
  String get freeSketchViewActualMenu => '实际像素   Ctrl+1';

  @override
  String get freeSketchViewMirrorMenu => '镜像视图   H';

  @override
  String get freeSketchViewHideMenu => '隐藏界面   Tab';

  @override
  String freeSketchToolTapAgainBrushes(String tool) {
    return '$tool — 再次点按可选择画笔';
  }

  @override
  String get freeSketchBrushSize => '笔刷大小';

  @override
  String get freeSketchPenInput => '画笔与输入';

  @override
  String get freeSketchPressureCurve => '压力曲线';

  @override
  String get freeSketchPressureSoft => '柔和 — 轻触即可达到更远效果';

  @override
  String get freeSketchPressureFirm => '用力 — 用力按压可达到完整强度';

  @override
  String get freeSketchPressureLinear => '线性';

  @override
  String get freeSketchDrawPenOnly => '仅用笔绘制';

  @override
  String get freeSketchPalmRejectionHint => '使用触控笔后，手指将用于平移和缩放而非绘画 — 防误触。';

  @override
  String get freeSketchShortcutsHelp =>
      '快捷键：B 画笔 · E 橡皮 · S 涂抹 · G 填充 · D 渐变 · U 形状 · L 选择 · V 变换 · I 吸管 · [ ] 大小 · X 交换颜色 · H 镜像视图 · 空格拖动平移 · R 拖动旋转 · Alt 点击取色 · Shift 点击画直线 · 双指轻点撤销 · 三指轻点重做。';

  @override
  String get galleryCategoryPictures => '照片';

  @override
  String get galleryCategoryVideos => '视频';

  @override
  String get galleryCategoryScreenshots => '截图';

  @override
  String get galleryCategoryGifs => 'GIF 动图';

  @override
  String get galleryFolderDownloads => '下载';

  @override
  String get galleryFolderCamera => '相机';

  @override
  String get galleryMonthJanuary => '一月';

  @override
  String get galleryMonthFebruary => '二月';

  @override
  String get galleryMonthMarch => '三月';

  @override
  String get galleryMonthApril => '四月';

  @override
  String get galleryMonthMay => '五月';

  @override
  String get galleryMonthJune => '六月';

  @override
  String get galleryMonthJuly => '七月';

  @override
  String get galleryMonthAugust => '八月';

  @override
  String get galleryMonthSeptember => '九月';

  @override
  String get galleryMonthOctober => '十月';

  @override
  String get galleryMonthNovember => '十一月';

  @override
  String get galleryMonthDecember => '十二月';

  @override
  String get galleryMonthShortJan => '1月';

  @override
  String get galleryMonthShortFeb => '2月';

  @override
  String get galleryMonthShortMar => '3月';

  @override
  String get galleryMonthShortApr => '4月';

  @override
  String get galleryMonthShortMay => '5月';

  @override
  String get galleryMonthShortJun => '6月';

  @override
  String get galleryMonthShortJul => '7月';

  @override
  String get galleryMonthShortAug => '8月';

  @override
  String get galleryMonthShortSep => '9月';

  @override
  String get galleryMonthShortOct => '10月';

  @override
  String get galleryMonthShortNov => '11月';

  @override
  String get galleryMonthShortDec => '12月';

  @override
  String galleryDateMonthDay(String month, int day) {
    return '$month$day日';
  }

  @override
  String galleryDateMonthDayYear(String month, int day, int year) {
    return '$year年$month$day日';
  }

  @override
  String galleryDayMonth(String month, int day) {
    return '$month$day日';
  }

  @override
  String galleryDayMonthYear(String month, int day, int year) {
    return '$year年$month$day日';
  }

  @override
  String galleryMemoryRange(String start, String end) {
    return '$start – $end';
  }

  @override
  String galleryDetailsDateTime(int day, String month, int year, String time) {
    return '$year年$month$day日 $time';
  }

  @override
  String get galleryBucketFood => '食物';

  @override
  String get galleryBucketPets => '宠物';

  @override
  String get galleryBucketAnimals => '动物';

  @override
  String get galleryBucketNature => '自然';

  @override
  String get galleryBucketOcean => '海洋';

  @override
  String get galleryBucketSky => '天空';

  @override
  String get galleryBucketNight => '夜景';

  @override
  String get galleryBucketArchitecture => '建筑';

  @override
  String get galleryBucketTransport => '交通';

  @override
  String get galleryBucketDocuments => '文档';

  @override
  String get galleryBucketCelebrations => '庆祝';

  @override
  String get galleryBucketArt => '艺术';

  @override
  String get galleryDetailsDiscardTitle => '放弃更改？';

  @override
  String get galleryDetailsDiscardBody => '您输入的名称和日期将会丢失。';

  @override
  String get galleryDetailsKeepEditing => '继续编辑';

  @override
  String get galleryDetailsDiscard => '放弃';

  @override
  String get galleryDetailsEditTitle => '编辑详细信息';

  @override
  String get galleryDetailsEditTooltip => '编辑名称和日期';

  @override
  String get galleryDetailsEditDisabled => '仅桌面版应用支持编辑';

  @override
  String get galleryDetailsCloseTooltip => '关闭详细信息';

  @override
  String get galleryDetailsSectionFile => '文件';

  @override
  String get galleryDetailsSectionPicture => '照片';

  @override
  String get galleryDetailsSectionRecognised => '识别结果';

  @override
  String get galleryDetailsFormat => '格式';

  @override
  String get galleryDetailsStored => '存储位置';

  @override
  String get galleryDetailsOnlineOnly => '仅在线 — 不在此电脑上';

  @override
  String get galleryDetailsFolder => '文件夹';

  @override
  String get galleryDetailsTaken => '拍摄时间';

  @override
  String get galleryDetailsDimensions => '尺寸';

  @override
  String get galleryDetailsLength => '时长';

  @override
  String get galleryDetailsLocation => '位置';

  @override
  String galleryDetailsFaces(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 张人脸',
    );
    return '$_temp0';
  }

  @override
  String get galleryDetailsFileName => '文件名';

  @override
  String get galleryDetailsDateTaken => '拍摄日期';

  @override
  String galleryDetailsKeepExtension(String extension) {
    return '请保留 .$extension 扩展名。';
  }

  @override
  String get galleryDetailsDateNote => '会写入为磁盘上文件的日期。照片本身不会重新保存，因此不会重新压缩。';

  @override
  String get galleryDetailsSaving => '正在保存…';

  @override
  String get galleryDetailsCopyPath => '复制文件夹路径';

  @override
  String get galleryDetailsPathCopied => '路径已复制';

  @override
  String get galleryEditNameEmpty => '文件需要一个名称。';

  @override
  String get galleryEditNameTooLong => '名称太长，请保持在 250 个字符以内。';

  @override
  String galleryEditNameIllegal(String characters) {
    return '文件名不能包含 $characters';
  }

  @override
  String get galleryEditNameDot => '以点开头的名称会隐藏该文件。';

  @override
  String get galleryEditNameTrailing => '名称不能以点或空格结尾。';

  @override
  String galleryEditNameReserved(String name) {
    return '“$name” 是 Windows 保留的名称，请换一个。';
  }

  @override
  String galleryEditKeepExtension(String extension) {
    return '请保留 .$extension 扩展名，更改后文件将无法打开。';
  }

  @override
  String get galleryEditFileGone => '该文件已不存在。';

  @override
  String get galleryEditNameTaken => '此文件夹中已有同名文件。';

  @override
  String galleryEditRenameFailed(String reason) {
    return 'Windows 无法重命名该文件：$reason';
  }

  @override
  String get galleryEditDateFuture => '该日期在未来。';

  @override
  String get galleryEditDateTooOld => '那时还没有摄影。';

  @override
  String galleryEditDateFailed(String reason) {
    return '无法写入日期：$reason';
  }

  @override
  String get galleryMapTitle => '照片地图';

  @override
  String galleryMapPlacedSoFar(int placed) {
    return '目前已标记 $placed 张 — 仍在读取位置';
  }

  @override
  String galleryMapLocatedOfTotal(int located, int total) {
    return '$total 张中有 $located 张包含位置信息';
  }

  @override
  String get galleryMapReading => '正在读取照片的拍摄地点…';

  @override
  String get galleryMapEmptyTitle => '没有带位置信息的照片';

  @override
  String get galleryMapEmptyBody => '只有拍摄时相机开启了位置标记，照片才会包含坐标。';

  @override
  String galleryMapClusterCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '这里有 $count 张照片',
    );
    return '$_temp0';
  }

  @override
  String get galleryPageAddFolderDialogTitle => '向图库添加文件夹';

  @override
  String get galleryPageScanOneFolderDialogTitle => '仅扫描此文件夹';

  @override
  String get galleryPageNoFoldersYet => '尚未找到文件夹，请等待首次扫描完成。';

  @override
  String get galleryPageScanOneFolder => '扫描一个文件夹';

  @override
  String get galleryPageScanOneFolderBody =>
      '所选文件夹内的全部内容（包括子文件夹）都会被包含，不会查看其他任何内容。';

  @override
  String get galleryPageWholeLibrary => '整个图库';

  @override
  String galleryPageRenamePersonTitle(String name) {
    return '为 $name 命名';
  }

  @override
  String get galleryPageRenameHint => '例如：妈妈、小明…';

  @override
  String galleryPageSortingProgress(int count, int total) {
    return '正在将照片整理到“人物”和“分类” — $count/$total';
  }

  @override
  String get galleryPageSortingStarting => '正在将照片整理到“人物”和“分类”…';

  @override
  String get galleryPageWaitingPermission => '等待授权…';

  @override
  String get galleryPageFindingPhotos => '正在查找你的照片和视频…';

  @override
  String get galleryPageLibraryUnreadable => '无法读取图库';

  @override
  String get galleryPageNoMediaYet => '还没有照片或视频';

  @override
  String galleryPageNothingInRoot(String root) {
    return '$root 中没有内容。图库只扫描该文件夹。';
  }

  @override
  String get galleryPageAnythingShowsHere => '你拍摄或下载的所有内容都会显示在这里。';

  @override
  String get galleryPageRescan => '重新扫描';

  @override
  String get galleryPageSectionAlbums => '相册';

  @override
  String get galleryPageSectionMoreAlbums => '更多相册';

  @override
  String get galleryPageSectionSmartAlbums => '智能相册';

  @override
  String get galleryPageMemories => '回忆';

  @override
  String get galleryPageNoneYet => '暂无';

  @override
  String galleryPageTripCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 次出行',
    );
    return '$_temp0';
  }

  @override
  String get galleryPagePeople => '人物';

  @override
  String get galleryPageNoneFoundYet => '尚未找到';

  @override
  String galleryPagePersonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 位人物',
    );
    return '$_temp0';
  }

  @override
  String get galleryPageCategories => '分类';

  @override
  String galleryPageCategoryCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个分类',
    );
    return '$_temp0';
  }

  @override
  String get galleryPagePeopleAndCategories => '人物和分类';

  @override
  String get galleryPageIncludedWithNova => '包含在 Nova 中';

  @override
  String galleryItemCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 项',
    );
    return '$_temp0';
  }

  @override
  String get galleryPageCategoryFallback => '分类';

  @override
  String get galleryPageNoOneRecognised => '尚未识别出任何人';

  @override
  String get galleryPagePeopleStillSorting =>
      '仍在整理图库——当某张脸出现在几张照片中后，人物就会显示在这里。';

  @override
  String get galleryPagePeopleSortHint => '在相册页面整理图库后，经常一同出现在多张照片中的人物会显示在这里。';

  @override
  String get galleryPageNoTripsYet => '还没有出行记录';

  @override
  String get galleryPageNoTripsBody =>
      '几天内拍摄的一系列照片（如周末出游、假期）会自动显示在这里。无需设置，也不需要 Nova。';

  @override
  String get galleryPageNothingSortedYet => '尚未整理任何内容';

  @override
  String get galleryPageStillLooking => '仍在浏览图库。';

  @override
  String get galleryPageSortToFill => '在相册页面整理图库后即可填充这些内容。';

  @override
  String galleryPageScanCountOf(int scanned, int total) {
    return '$scanned/$total';
  }

  @override
  String galleryPageItemsFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已找到 $count 项',
    );
    return '$_temp0';
  }

  @override
  String get galleryPageReadingLibrary => '正在读取你的图库…';

  @override
  String galleryPageItemCountReadingLocations(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 项 · 正在读取位置',
    );
    return '$_temp0';
  }

  @override
  String get galleryPageSelectToSend => '选择要发送的照片';

  @override
  String get galleryPageAddFolder => '添加文件夹';

  @override
  String get galleryPageScanOneFolderOnly => '仅扫描一个文件夹';

  @override
  String get galleryPagePhotoMap => '照片地图';

  @override
  String get galleryPageTapToPick => '点击照片进行选择';

  @override
  String galleryPageSelectedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已选择 $count 项',
    );
    return '$_temp0';
  }

  @override
  String get galleryPageNothingInAlbum => '此相册中没有内容';

  @override
  String get galleryPageLandHere => '一旦有照片就会显示在这里。';

  @override
  String get galleryPageFolderGone => '该文件夹已不存在';

  @override
  String get galleryPageNoPictureFolders => '未找到图片文件夹';

  @override
  String get galleryPageNeedsAccess => '图库需要访问你的照片';

  @override
  String galleryPageScanRootUnreadable(String root) {
    return '图库目前只扫描 $root，而该文件夹已无法读取。';
  }

  @override
  String get galleryPageNothingFoundPoint =>
      '在“图片”、“视频”或“下载”中未找到内容。请为图库指定一个文件夹，它会改为扫描该文件夹。';

  @override
  String get galleryPageStaysOnDevice => '照片和视频仍保存在本设备上，图库只是读取它们以便在此显示。';

  @override
  String get galleryPageScanEverything => '扫描全部';

  @override
  String get galleryPagePickAnotherFolder => '选择其他文件夹';

  @override
  String get galleryPageAllowAccess => '允许访问';

  @override
  String get galleryPageOpenSettings => '打开设置';

  @override
  String galleryPageOnlyScanningRoot(String root) {
    return '仅扫描 $root 及其中的所有内容。';
  }

  @override
  String get galleryPageChange => '更改';

  @override
  String get galleryPageLimitedAccess => '只有你选择的照片会与 luma 共享。';

  @override
  String get galleryPageSelectMore => '选择更多';

  @override
  String galleryPageSortingPhotosProgress(int count, int total) {
    return '正在整理照片 — $count/$total';
  }

  @override
  String galleryPageReadingDetails(int count) {
    return '正在读取照片详情 — 还剩 $count 张';
  }

  @override
  String get galleryPageUpToDate => '“人物”和“分类”已是最新';

  @override
  String galleryPageLookedAt(int examined) {
    String _temp0 = intl.Intl.pluralLogic(
      examined,
      locale: localeName,
      other: '已查看 $examined 张照片。',
    );
    return '$_temp0';
  }

  @override
  String galleryPageLookedAtSkipped(int examined, int skipped) {
    String _temp0 = intl.Intl.pluralLogic(
      examined,
      locale: localeName,
      other: '已查看 $examined 张照片',
    );
    String _temp1 = intl.Intl.pluralLogic(
      skipped,
      locale: localeName,
      other: '有 $skipped 张因仅存于云端或格式无法在此读取而被跳过',
    );
    return '$_temp0。$_temp1，请将其设为离线可用后重新查看。';
  }

  @override
  String get galleryPageLookAgain => '重新查看';

  @override
  String galleryPageSmartDownloadDesktop(int pending, int megabytes) {
    String _temp0 = intl.Intl.pluralLogic(
      pending,
      locale: localeName,
      other: '有 $pending 张照片待查看',
    );
    return '$_temp0。首次将下载约 $megabytes MB 模型（用于识别和人脸匹配）；之后所有处理都在这台电脑上离线完成，不会上传任何照片。';
  }

  @override
  String galleryPageSmartDownloadPhone(int pending, int megabytes) {
    String _temp0 = intl.Intl.pluralLogic(
      pending,
      locale: localeName,
      other: '有 $pending 张照片待查看',
    );
    return '$_temp0。首次将下载一个小型（约 $megabytes MB）人脸匹配模型，用于把同一个人的照片归为一组——完全离线，不上传任何内容。';
  }

  @override
  String galleryPageSmartRemaining(int pending) {
    String _temp0 = intl.Intl.pluralLogic(
      pending,
      locale: localeName,
      other: '还有 $pending 张照片待查看',
    );
    return '$_temp0。在本设备上离线运行，并从上次中断处继续。';
  }

  @override
  String get galleryPageTryAgain => '重试';

  @override
  String get galleryPageGetModels => '获取模型';

  @override
  String get galleryPageSortThem => '开始整理';

  @override
  String get galleryPageSmartUpsellTitle => '“人物”和“分类”是 Nova 的额外功能';

  @override
  String get galleryPageSmartUpsellBodyModels =>
      'Nova 会根据照片中的人物以及画面内容（食物、宠物、海洋等）对照片分组，使用在本设备上离线运行的模型。不会上传任何内容。';

  @override
  String get galleryPageSmartUpsellBodyPhone =>
      'Nova 会根据照片内容进行分组。完整的分类需要手机版的模型；本设备仍可免费使用“全景”和“地点”。';

  @override
  String galleryPageUpgradeTo(String plan) {
    return '升级到 $plan';
  }

  @override
  String get gallerySmartSelfies => '自拍';

  @override
  String get gallerySmartGroupShots => '合影';

  @override
  String get gallerySmartPanoramas => '全景';

  @override
  String get gallerySmartPlaces => '地点';

  @override
  String galleryPersonDefaultName(int id) {
    return '人物 $id';
  }

  @override
  String galleryMediaItemDefaultName(String id) {
    return '项目 $id';
  }

  @override
  String get galleryRepoModelsNotStarted => '无法启动智能相册模型。';

  @override
  String get galleryRepoRenameDesktopOnly => '只能在桌面版中重命名文件。';

  @override
  String galleryViewerCouldNotOpenVideo(String message) {
    return '无法打开视频：$message';
  }

  @override
  String get galleryViewerDefaultFolder => '照片';

  @override
  String galleryViewerPosition(int current, int total) {
    return '第 $current 个，共 $total 个';
  }

  @override
  String get galleryViewerFileNotOpened => '无法打开此文件。';

  @override
  String get galleryViewerImageNotDecoded => '无法解码此图片。';

  @override
  String get galleryViewerCloudOnlyTitle => '此文件仅存在于云端';

  @override
  String galleryViewerCloudOnlyBody(String name) {
    return '$name 存储在线上，不在这台电脑上。显示它会将其下载并保存在此，直到你的云应用再次释放空间。';
  }

  @override
  String galleryViewerCloudOnlyBodySized(String name, String size) {
    return '$name 存储在线上，不在这台电脑上。显示它会下载它（$size）并保存在此，直到你的云应用再次释放空间。';
  }

  @override
  String get galleryViewerDownloadAndShow => '下载并显示';

  @override
  String galleryViewerPlay(String duration) {
    return '播放 $duration';
  }

  @override
  String get galleryViewerSendToDevices => '发送到我的设备';

  @override
  String get galleryViewerHideDetails => '隐藏详情';

  @override
  String get galleryViewerShowDetails => '显示详情';

  @override
  String get galleryModelPurposeLabelling => '图像标注模型';

  @override
  String get galleryModelPurposeFaceDetection => '人脸检测模型';

  @override
  String get galleryModelPurposeFaceRecognition => '人脸识别模型';

  @override
  String galleryModelDownloading(String model) {
    return '正在下载$model';
  }

  @override
  String galleryModelHttpError(String model, int status) {
    return '无法下载$model（HTTP $status）。';
  }

  @override
  String galleryModelEmptyFile(String model) {
    return '$model下载成了空文件。';
  }

  @override
  String galleryModelDownloadFailed(String model, String error) {
    return '无法下载$model：$error';
  }

  @override
  String get galleryModelReady => '就绪';

  @override
  String get galleryModelStarting => '正在启动模型';

  @override
  String get gameToolsPriceTrackerBlurb => '你的库，附带价格';

  @override
  String get gameToolsCs2MarketLabel => 'CS2 市场';

  @override
  String get gameToolsCs2MarketBlurb => '皮肤，价格与图表';

  @override
  String get gameToolsMafiaBlurb => '角色计数';

  @override
  String get cs2TrTitle => '聊天翻译';

  @override
  String get cs2TrSubtitle =>
      '在覆盖层中按颜色显示聊天，并翻译外语消息。只读取 CS2 写入的 console.log 文件。';

  @override
  String get cs2TrSetupLaunchOptions => '在 Steam 中，将以下内容添加到 CS2 的启动选项：';

  @override
  String get cs2TrSetupWindowed => '将 CS2 的显示模式设为全屏窗口化，这样覆盖层才能显示在游戏上方。';

  @override
  String get cs2TrCopy => '复制';

  @override
  String get cs2TrCopied => '已复制';

  @override
  String cs2TrLogFound(String path) {
    return '已找到 console.log：$path';
  }

  @override
  String get cs2TrLogMissing => '未找到 CS2。请在“选项”中填写 console.log 的路径。';

  @override
  String get cs2TrOptionsTitle => '选项';

  @override
  String get cs2TrTargetLang => '翻译为（语言代码）';

  @override
  String get cs2TrHideAfter => '每行隐藏时间（秒）';

  @override
  String get cs2TrMaxLines => '同时显示的行数';

  @override
  String get cs2TrOverlayX => '覆盖层 X（像素）';

  @override
  String get cs2TrOverlayY => '覆盖层 Y（留空 = 自动）';

  @override
  String get cs2TrLogPath => 'console.log 路径（留空 = 自动查找）';

  @override
  String get cs2TrShowOverlay => '显示覆盖层';

  @override
  String get cs2TrShowOverlayHint => '关闭后，翻译只显示在下方的输出中。';

  @override
  String get cs2TrStart => '启动翻译';

  @override
  String get cs2TrStop => '停止翻译';

  @override
  String get cs2TrTest => '用示例行测试';

  @override
  String get cs2TrRunning => '运行中。拖动覆盖层中的白点可移动它；右键单击白点可关闭。';

  @override
  String get cs2TrRunningNoOverlay => '正在无覆盖层运行。翻译显示在下方的输出中。';

  @override
  String cs2TrStartFailed(String error) {
    return '无法启动翻译：$error';
  }

  @override
  String get cs2TrHowItWorks =>
      '每条外语消息都会带上“(translated from …)”标签。优先使用 Google 翻译，失败时改用 MyMemory。像“gg”这样的短拉丁字母词会被跳过，因为语言检测常会误判。';

  @override
  String get cs2TrOutputTitle => '输出';

  @override
  String get cs2TrOutputEmpty => '暂无内容。翻译运行后，聊天和翻译会显示在这里。';

  @override
  String gameToolsComingSoonTitle(String game) {
    return '$game 工具即将推出';
  }

  @override
  String gameToolsComingSoonSubtitle(String game) {
    return '$game 的辅助工具将放在这里。目前无需设置，未来的更新中会在此显示。';
  }

  @override
  String gameToolsToolCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个工具',
    );
    return '$_temp0';
  }

  @override
  String gameToolsSectionTooltip(String label, String blurb) {
    return '$label — $blurb';
  }

  @override
  String get groceriesApiEnterFullAddress =>
      '请输入完整的服务器地址，例如 https://groceries.example.com';

  @override
  String get groceriesApiOnlyHttp => '仅支持 http(s) 地址。';

  @override
  String get groceriesApiPlainHttp =>
      '普通 http 仅允许用于本地或家庭网络服务器。互联网上的服务器请使用 https://。';

  @override
  String groceriesApiServerError(String code) {
    return '杂货服务器返回了错误（$code）。';
  }

  @override
  String groceriesApiNeedsAccount(String section) {
    return '产品搜索需要一个已批准的 luma 账户。请在“设置 → $section”中创建。购物清单本身仍可离线使用。';
  }

  @override
  String get groceriesApiTimeout => '杂货服务器响应超时。';

  @override
  String groceriesApiUnreachable(String url) {
    return '无法连接到位于 $url 的杂货服务器。请在设置中检查地址。';
  }

  @override
  String get groceriesApiBadResponse => '杂货服务器返回了意外的响应。';

  @override
  String get groceriesApiCouldNotReach => '无法连接到杂货服务器。';

  @override
  String get groceriesTitle => '杂货';

  @override
  String get groceriesGateTitle => '购物清单包含在 Orbit 和 Nova 中';

  @override
  String get groceriesGateSubtitle =>
      '并排比较 Jumbo、Albert Heijn、Hoogvliet 和 Lidl 的价格，并建立按商店和货架自动分组、带实时合计的购物清单——Orbit 和 Nova 免费包含。';

  @override
  String groceriesUpgradeTo(String plan) {
    return '升级到 $plan';
  }

  @override
  String get groceriesOverviewSubtitle =>
      '在 Jumbo、Albert Heijn、Hoogvliet 和 Lidl 中搜索商品，并按商店分组创建购物清单。';

  @override
  String get groceriesNewList => '新建清单';

  @override
  String get groceriesNoListsTitle => '还没有清单';

  @override
  String get groceriesNoListsSubtitle => '先创建一个清单，然后搜索商品并添加到其中。';

  @override
  String get groceriesCreateFirstList => '创建第一个清单';

  @override
  String groceriesItemCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 件商品',
    );
    return '$_temp0';
  }

  @override
  String groceriesListCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个清单',
    );
    return '$_temp0';
  }

  @override
  String groceriesStoreCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 家商店',
    );
    return '$_temp0';
  }

  @override
  String groceriesUnitPrice(String price) {
    return '每件 $price';
  }

  @override
  String get groceriesEmptyListHint => '还没有商品';

  @override
  String get groceriesOpenList => '打开清单';

  @override
  String groceriesDeleteListTitle(String name) {
    return '删除“$name”？';
  }

  @override
  String get groceriesDeleteListBody => '这将删除该清单及其中的所有内容，且无法撤销。';

  @override
  String get groceriesListNameHint => '清单名称';

  @override
  String get groceriesRenameList => '重命名清单';

  @override
  String get groceriesBackToLists => '返回清单';

  @override
  String get groceriesListFallbackTitle => '清单';

  @override
  String get groceriesAddProducts => '添加商品';

  @override
  String get groceriesShareOnWhatsApp => '通过 WhatsApp 分享';

  @override
  String groceriesShareMarketOnWhatsApp(String market) {
    return '通过 WhatsApp 分享$market的清单';
  }

  @override
  String get groceriesWhatsAppOpenFailed => '无法打开 WhatsApp。你可以复制清单并将其粘贴到聊天中。';

  @override
  String get groceriesNoItemsTitle => '还没有商品';

  @override
  String get groceriesNoItemsSubtitle => '搜索商品并添加到此清单。';

  @override
  String get groceriesAllStores => '所有商店';

  @override
  String get groceriesSortPriceAsc => '价格 ↑';

  @override
  String get groceriesSortPriceDesc => '价格 ↓';

  @override
  String groceriesAddedToList(String name) {
    return '已将“$name”添加到你的清单';
  }

  @override
  String get groceriesBackToList => '返回清单';

  @override
  String get groceriesServerAddress => '杂货服务器地址';

  @override
  String get groceriesSearchProductsHint => '搜索商品…';

  @override
  String get groceriesCouldNotLoad => '无法加载商品';

  @override
  String get groceriesNoProductsTitle => '未找到商品';

  @override
  String get groceriesNoProductsSubtitle => '请尝试其他搜索词、商店或分类筛选。';

  @override
  String get groceriesAllProducts => '所有商品';

  @override
  String get groceriesCategories => '分类';

  @override
  String get groceriesOnlyDeals => '仅看特价';

  @override
  String get groceriesSale => '促销';

  @override
  String get groceriesBudget => '预算';

  @override
  String get groceriesLinkPot => '关联存钱罐';

  @override
  String get groceriesLinkPotHint => '关联一个财务存钱罐，为此清单设置每周或每月预算。';

  @override
  String get groceriesBudgetDialogTitle => '存钱罐与预算';

  @override
  String get groceriesBudgetPot => '存钱罐';

  @override
  String get groceriesBudgetAmount => '预算金额';

  @override
  String get groceriesBudgetPerWeek => '每周';

  @override
  String get groceriesBudgetPerMonth => '每月';

  @override
  String get groceriesBudgetNoPots => '你还没有存钱罐。请先在 财务 → 存钱罐 中创建一个。';

  @override
  String get groceriesBudgetUnlink => '取消关联';

  @override
  String groceriesBudgetAmountWeek(String amount) {
    return '每周 $amount';
  }

  @override
  String groceriesBudgetAmountMonth(String amount) {
    return '每月 $amount';
  }

  @override
  String groceriesBudgetShortWeek(String amount) {
    return '$amount/周';
  }

  @override
  String groceriesBudgetShortMonth(String amount) {
    return '$amount/月';
  }

  @override
  String get groceriesBudgetSpentWeek => '本周已花费';

  @override
  String get groceriesBudgetSpentMonth => '本月已花费';

  @override
  String get groceriesBudgetThisList => '此清单';

  @override
  String get groceriesBudgetLeftAfter => '购买此清单后剩余';

  @override
  String get groceriesBudgetOverLabel => '超出预算';

  @override
  String groceriesBudgetInPot(String pot, String amount) {
    return '$pot 中：$amount';
  }

  @override
  String get groceriesBudgetPotMissing => '关联的存钱罐已不存在，请另选一个。';

  @override
  String get groceriesBudgetBook => '从存钱罐支付';

  @override
  String groceriesBudgetBookTitle(String amount, String pot) {
    return '从 $pot 支付 $amount？';
  }

  @override
  String get groceriesBudgetBookBody => '这会将清单总额记为财务中的一笔支出（从存钱罐支付），并计入本期预算。';

  @override
  String groceriesBudgetBooked(String amount, String pot) {
    return '已从 $pot 支付 $amount';
  }

  @override
  String get groceriesBudgetInvalidAmount => '请输入大于零的金额。';

  @override
  String get groceriesBudgetModePot => '按存钱罐收入';

  @override
  String get groceriesBudgetModeFixed => '固定金额';

  @override
  String get groceriesBudgetFromPotHint => '每月存入存钱罐的钱会平均分到 4 周；每周存入的钱直接作为当周预算。';

  @override
  String groceriesBudgetIncomeMonthly(String amount) {
    return '每月存入 $amount，分到 4 周';
  }

  @override
  String groceriesBudgetIncomeWeekly(String amount) {
    return '每周存入 $amount';
  }

  @override
  String get groceriesBudgetNoIncome =>
      '这个存钱罐还没有定期存入的钱。请在财务中添加固定分配或定期收入，或改用固定金额。';

  @override
  String get groceriesBudgetPercentIgnored => '按百分比的分配不计入，因为其金额无法提前确定。';

  @override
  String get groceriesBudgetShortPot => '存钱罐';

  @override
  String get mlTabCreatureLab => '生物实验室';

  @override
  String get mlTabHowItWorks => '工作原理';

  @override
  String get mlSubtitle => '画一个身体，让进化找到运动方式。';

  @override
  String get mlHowStep1Title => '你的涂鸦变成身体';

  @override
  String get mlHowStep1Body =>
      '每一笔都会按粗细盖印出来，并在相交处合并。随后细化到中心线，形成一张精确贴合你所画线条的骨骼图——圆环仍是圆环，火柴人仍是火柴人。抖动造成的短刺会被修剪，弯曲处保留关节，直线段则不保留，结果最多十八根骨骼，以便搜索能够在合理时间内完成。';

  @override
  String get mlHowStep2Title => '骨骼装上马达';

  @override
  String get mlHowStep2Body =>
      '骨骼是刚性的，通过距离约束连接在一起。两根骨骼相交处即为关节，每个关节都是一个弹簧阻尼器，追踪按正弦波摆动的目标角度：静止 + 中心 + 幅度 x sin(2π f t + 相位)。关节有强度上限，地面有普通的库仑摩擦，生物自身的动作无法改变其质心。前进必须被“推”出来。';

  @override
  String get mlHowStep3Title => '步态就是基因组';

  @override
  String get mlHowStep3Body =>
      '一个基因设定整个身体迈步的频率，然后每个关节再获得三个参数：摆动幅度、在周期中的摆动时机，以及绕哪个角度摆动。这一小把数字就是全部的“神经系统”。没有大脑在对世界做出反应，只有一个节奏，这就是为什么好的步态看起来很“固执”。';

  @override
  String get mlHowStep4Title => '每一代都有六十个同时运行';

  @override
  String get mlHowStep4Body =>
      '每个生物都有二十五秒的试跑，按行进的米数计分；头部着地的时间会被扣分；一旦越过 50 米，每节省一秒还有奖励。最好的四个原样保留，每轮加入五个全新的随机基因组以防种群停滞，其余个体则通过锦标赛选择、均匀交叉和高斯变异繁衍。';

  @override
  String get mlHowStep5Title => '然后它开始攀升';

  @override
  String get mlHowStep5Body =>
      '最佳曲线先快速上升然后趋于平缓，因为搜索已经找到一个局部技巧并在打磨它。平均曲线则参差不齐且远低于最佳线，这是变异仍在丢弃大部分尝试。重新开始会重新掷骰子，同一个身体往往会学会完全不同的步态。';

  @override
  String get mlHowFooter =>
      '一切都在本设备上运行。种群在后台隔离线程中评估，因此在为下一代评分时，你正在观看的行走动画依然流畅。';

  @override
  String get mlStepDrawCreature => '画出你的生物';

  @override
  String get mlTooSmall => '太小';

  @override
  String get mlSkeletonFound => '已找到骨架';

  @override
  String get mlStartFromExample => '从示例开始';

  @override
  String get mlPresetBlob => '团块';

  @override
  String get mlPresetPerson => '人';

  @override
  String get mlPresetLetterA => '字母 A';

  @override
  String get mlPresetSpider => '蜘蛛';

  @override
  String get mlPresetDog => '狗';

  @override
  String get mlPresetWorm => '蠕虫';

  @override
  String get mlBodies => '身体';

  @override
  String get mlJoints => '关节';

  @override
  String get mlGenes => '基因';

  @override
  String get mlDrawHelp =>
      '笔画会被赋予粗细并在相交处连接，然后细化为中心线：淡紫色胶囊是骨骼，绿色圆点是关节，琥珀色是头部。重新绘制会让搜索从头开始。';

  @override
  String get mlShowDrawing => '显示绘图';

  @override
  String get mlFollowLatest => '跟随最新';

  @override
  String get mlStopNever => '永不';

  @override
  String get mlPauseEvolution => '暂停进化';

  @override
  String get mlResumeEvolution => '继续进化';

  @override
  String get mlRestart => '重新开始';

  @override
  String get mlReplaySpeed => '回放速度';

  @override
  String get mlWorkers => '工作线程';

  @override
  String get mlStopAfter => '之后停止';

  @override
  String get mlWatchGeneration => '查看代';

  @override
  String mlGenerationNumber(String number) {
    return '第 $number 代';
  }

  @override
  String mlGenerationOf(String current, String total) {
    return '第 $current 代，共 $total 代';
  }

  @override
  String mlStoppedAtLimit(String limit) {
    return '已在第 $limit 代停止，将“之后停止”调高即可继续';
  }

  @override
  String mlBestDistance(String distance, String generation) {
    return '最佳 $distance 米（第 $generation 代）';
  }

  @override
  String mlGenPerSecond(String rate) {
    return '$rate 代/秒';
  }

  @override
  String mlWorkerCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个工作线程',
    );
    return '$_temp0';
  }

  @override
  String mlReachedGoal(String seconds) {
    return '在 $seconds 秒内到达 50 米';
  }

  @override
  String get mlChartHintDraw => '画一个生物来开始搜索。';

  @override
  String get mlChartHintTap => '点击图表可重新观看任意一代的行走。';

  @override
  String get mlFitnessTitle => '各代适应度';

  @override
  String get mlLegendBest => '最佳';

  @override
  String get mlEmptyWalkTitle => '还没有可以行走的生物';

  @override
  String get mlEmptyWalkBody => '在左侧画一个身体，搜索就会自动开始。';

  @override
  String get mlHudDistance => '距离';

  @override
  String get mlHudTime => '时间';

  @override
  String get mlHudHeadDown => '头部朝下';

  @override
  String mlMetres(String value) {
    return '$value 米';
  }

  @override
  String mlHudTimeValue(String elapsed, String total) {
    return '$elapsed / $total 秒';
  }

  @override
  String mlSeconds(String value) {
    return '$value 秒';
  }

  @override
  String get mlBoardSemantics => '绘图区。用一笔或多笔画出一个生物。';

  @override
  String get mlBoardEmptyTitle => '在这里画一个身体';

  @override
  String get mlBoardEmptySubtitle => '或从下方的示例开始';

  @override
  String get mlChartEmpty => '每一代都会在这里留下痕迹。';

  @override
  String mlChartSemantics(int count, String metres) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 代',
    );
    return '$_temp0的适应度。最佳：$metres 米。';
  }

  @override
  String get mlMetresAxis => '米';

  @override
  String mlChartGen(String number) {
    return '第$number代';
  }

  @override
  String get mlWalkTitle => '走向 50 米';

  @override
  String get mediaDlHistoryInvalidSnapshot => '下载历史快照无效。';

  @override
  String get mediaDlStatusDownloadingYtDlp => '正在下载 yt-dlp…';

  @override
  String get mediaDlStatusDownloadingFfmpeg => '正在下载 ffmpeg…';

  @override
  String get mediaDlStatusExtractingFfmpeg => '正在解压 ffmpeg…';

  @override
  String get mediaDlStatusReady => '就绪';

  @override
  String get mediaDlStatusUpdatingYtDlp => '正在更新 yt-dlp…';

  @override
  String get mediaDlFfmpegNotInDownload => '在下载内容中找不到 ffmpeg.exe。';

  @override
  String get mediaDlFfmpegNotOnPath =>
      '在 PATH 中找不到 ffmpeg。请通过包管理器安装（例如 sudo apt install ffmpeg）后重试。';

  @override
  String mediaDlHttpFailed(String status, String url) {
    return '下载失败（$status）：$url。';
  }

  @override
  String mediaDlCouldNotReach(String url) {
    return '无法连接到 $url，请检查网络连接。';
  }

  @override
  String get mediaDlToolsNotReady => '工具尚未设置。';

  @override
  String get mediaDlCouldNotReadInfo => '无法读取视频信息。';

  @override
  String get mediaDlCouldNotParseInfo => '无法解析视频信息。';

  @override
  String get mediaDlYtDlpUnknownError => 'yt-dlp 因未知原因失败。';

  @override
  String get mediaDlSetupTitle => '正在设置媒体下载器';

  @override
  String get mediaDlSetupBody => '正在获取 yt-dlp 和 ffmpeg，此过程只需进行一次。';

  @override
  String get mediaDlSetupFailed => '无法设置 yt-dlp / ffmpeg。';

  @override
  String get mediaDlPasteLinkFirst => '请先粘贴 YouTube 链接。';

  @override
  String get mediaDlCouldNotReadLink => '无法读取该链接。';

  @override
  String get mediaDlStreamProtected => '此视频受版权保护（DRM），无法下载。';

  @override
  String get mediaDlStreamUnavailable => '此视频目前无法下载。';

  @override
  String get mediaDlCouldNotUpdate => '无法更新 yt-dlp。';

  @override
  String get mediaDlChooseFolderTitle => '选择下载文件夹';

  @override
  String get mediaDlChooseFolderFirst => '请先选择下载文件夹。';

  @override
  String get mediaDlStarting => '正在开始…';

  @override
  String get mediaDlDownloadFailed => '下载失败。';

  @override
  String get mediaDlIntroTitle => '下载视频或歌曲';

  @override
  String get mediaDlUpdateYtDlp => '更新 yt-dlp';

  @override
  String get mediaDlUpdating => '正在更新…';

  @override
  String mediaDlIntroBody(String updateLabel) {
    return '粘贴一个 YouTube 视频链接即可开始。如果下载开始出现 403 错误，通常是 YouTube 更改了某些内容，请尝试上方的“$updateLabel”。';
  }

  @override
  String get mediaDlLinkHint => 'YouTube 视频链接…';

  @override
  String get mediaDlFetch => '获取';

  @override
  String get mediaDlResolution => '分辨率';

  @override
  String get mediaDlAudioBitrate => '音频码率';

  @override
  String get mediaDlFormat => '格式';

  @override
  String get mediaDlBitrate => '码率';

  @override
  String get mediaDlModeVideo => '视频';

  @override
  String get mediaDlModeAudio => '音频';

  @override
  String get mediaDlModeAudioOnly => '仅音频';

  @override
  String get mediaDlSaveTo => '保存到';

  @override
  String get mediaDlChooseFolder => '选择文件夹…';

  @override
  String get mediaDlWorking => '处理中…';

  @override
  String mediaDlEta(String eta) {
    return '预计剩余 $eta';
  }

  @override
  String mediaDlKbps(int kbps) {
    return '$kbps kbps';
  }

  @override
  String get mediaDlHistory => '历史记录';

  @override
  String get mediaDlHistoryEmpty => '还没有下载任何内容';

  @override
  String get mediaDlHistoryEmptyHint => '已完成的下载会显示在这里。';

  @override
  String get mediaDlOpenFolder => '打开文件夹';

  @override
  String get mediaDlRemoveFromHistory => '从历史记录中移除';

  @override
  String get mindMapExportCanvasNotReady => '画布尚未准备好，无法截取。';

  @override
  String get mindMapExportEncodeFailed => '无法编码图片。';

  @override
  String get mindMapExportSaveImageTitle => '保存思维导图图片';

  @override
  String get mindMapExportSaveOutlineTitle => '保存思维导图大纲';

  @override
  String mindMapExportFailed(String error) {
    return '导出失败：$error';
  }

  @override
  String get mindMapDirectionRight => '向右';

  @override
  String get mindMapDirectionBoth => '两侧';

  @override
  String get mindMapDirectionDown => '向下';

  @override
  String mindMapDeleteMapTitle(String title) {
    return '删除“$title”？';
  }

  @override
  String get mindMapDeleteMapEmpty => '这张导图是空的，将被永久删除。';

  @override
  String mindMapDeleteMapNodes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '这张导图上的全部 $count 个节点都将被永久删除。',
    );
    return '$_temp0';
  }

  @override
  String get mindMapNewMapHint => '为新思维导图命名';

  @override
  String get mindMapLibraryEmptyTitle => '还没有思维导图';

  @override
  String get mindMapLibraryEmptySubtitle =>
      '在上方为它起个名字。你会从中心想法开始，按 Tab 键即可延伸分支，无需拖动。';

  @override
  String get mindMapDeleteMapTooltip => '删除导图';

  @override
  String mindMapNodeCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个节点',
    );
    return '$_temp0';
  }

  @override
  String mindMapDeletedNamed(String label, int below) {
    String _temp0 = intl.Intl.pluralLogic(
      below,
      locale: localeName,
      other: '已删除“$label”及其下方 $below 个节点',
      zero: '已删除“$label”',
    );
    return '$_temp0';
  }

  @override
  String mindMapDeletedUnnamed(int below) {
    String _temp0 = intl.Intl.pluralLogic(
      below,
      locale: localeName,
      other: '已删除一个节点及其下方 $below 个节点',
      zero: '已删除一个节点',
    );
    return '$_temp0';
  }

  @override
  String get mindMapNewIdea => '新想法';

  @override
  String mindMapExpandHidden(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '展开 $count 个隐藏节点',
    );
    return '$_temp0';
  }

  @override
  String mindMapCollapseNodes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '折叠 $count 个节点',
    );
    return '$_temp0';
  }

  @override
  String mindMapShowHidden(int count) {
    return '显示 $count 个隐藏节点';
  }

  @override
  String mindMapHideCount(int count) {
    return '隐藏 $count 个';
  }

  @override
  String get mindMapPasteOutline => '粘贴大纲';

  @override
  String get mindMapAddsAtRoot => '在此导图的根节点下添加新分支。';

  @override
  String mindMapAddsUnder(String target) {
    return '添加到“$target”之下。';
  }

  @override
  String get mindMapImportHint => '上线计划\n  调研\n    竞品\n  设计\n  发布';

  @override
  String get mindMapImportHelp =>
      '缩进表示子节点。制表符、空格、项目符号、编号和 Markdown 标题均可使用。以“> ”开头的行会成为备注。';

  @override
  String mindMapNodesWillBeAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '将添加 $count 个节点',
    );
    return '$_temp0';
  }

  @override
  String get mindMapAddToMap => '添加到导图';

  @override
  String get mindMapInspectorTitle => '节点详情';

  @override
  String get mindMapFieldLabel => '标签';

  @override
  String get mindMapFieldNote => '备注';

  @override
  String get mindMapFieldLink => '链接';

  @override
  String get mindMapFieldColour => '颜色';

  @override
  String get mindMapNoteHint => '不适合放在画布上的内容';

  @override
  String get mindMapInheritColour => '沿用分支颜色';

  @override
  String get mindMapColourSwatch => '颜色选项';

  @override
  String get mindMapInheritFromBranch => '沿用分支';

  @override
  String get mindMapAiAllowanceUsed => '今天的 AI 额度已用完，明天再来。';

  @override
  String mindMapAiNoKey(String provider, String settings, String assistant) {
    return '尚未保存 $provider 的 API 密钥。请在“$settings → $assistant”中添加后再使用。';
  }

  @override
  String get mindMapAiNoSuggestions => '模型没有给出可用的建议，请重试。';

  @override
  String mindMapAiSheetTitle(String label) {
    return '扩展“$label”';
  }

  @override
  String mindMapAiSelected(int chosen, int total) {
    return '已选 $chosen / $total';
  }

  @override
  String get mindMapSuggestMore => '再推荐一些';

  @override
  String mindMapAddCount(int count) {
    return '添加 $count 个';
  }

  @override
  String get mindMapCannotMoveIntoSelf => '节点不能移动到它自己的内部。';

  @override
  String get mindMapMenuAddChild => '添加子节点';

  @override
  String get mindMapMenuAddSibling => '添加同级节点';

  @override
  String get mindMapMenuDetails => '备注、链接和颜色';

  @override
  String get mindMapMenuExpandAi => '用 AI 扩展';

  @override
  String get mindMapMenuExpandBranch => '展开分支';

  @override
  String get mindMapMenuCollapseBranch => '折叠分支';

  @override
  String get mindMapMenuDeleteBranch => '删除分支';

  @override
  String get mindMapTouchChild => '子节点';

  @override
  String get mindMapTouchSibling => '同级';

  @override
  String get mindMapAllMaps => '所有导图';

  @override
  String get mindMapRenameMap => '重命名导图';

  @override
  String mindMapLayoutTooltip(String direction) {
    return '布局：$direction';
  }

  @override
  String get mindMapFitToScreenShortcut => '适应屏幕（Ctrl+0）';

  @override
  String get mindMapFitToScreen => '适应屏幕';

  @override
  String get mindMapExportMenuPng => '图片（PNG）';

  @override
  String get mindMapExportMenuMarkdown => '大纲（Markdown）';

  @override
  String get mindMapExportMenuOpml => '大纲（OPML）';

  @override
  String get mindMapHintChild => '子节点';

  @override
  String get mindMapHintSibling => '同级节点';

  @override
  String get mindMapHintRename => '重命名';

  @override
  String get mindMapHintFold => '折叠';

  @override
  String get mindMapHintMoveAround => '移动';

  @override
  String get mindMapHintArrows => '方向键';

  @override
  String get mindMapHintAltArrows => 'Alt+方向键';

  @override
  String get mindMapHintReorder => '重新排序';

  @override
  String get mindMapHintDelete => '删除';

  @override
  String get mindMapHintDrag => '拖动';

  @override
  String get mindMapHintReparent => '更换父节点';

  @override
  String get mindMapFirstBranchHintNarrow => '点按中心节点，然后点“子节点”';

  @override
  String get mindMapFirstBranchHint => '选中中心节点并按 Tab 键，添加第一个分支';

  @override
  String get mindMapEmptyNodeLabel => '空节点';

  @override
  String get mcCrashAiUsageLimit => '今天的 AI 使用次数已用完，请明天再试。';

  @override
  String mcCrashAiNoKey(String provider) {
    return '未为 $provider 设置 API 密钥。请在“设置 → AI 助手”中添加。';
  }

  @override
  String get mcAssetIndexDownloadFailed => '无法下载资源索引。';

  @override
  String mcAssetIndexRequestFailed(String status) {
    return '资源索引请求失败（$status）。';
  }

  @override
  String get mcCurseForgeNeedsKey =>
      'CurseForge 需要 API 密钥。添加密钥后即可浏览 CurseForge。';

  @override
  String get mcTeamRoleOwner => '所有者';

  @override
  String get mcTeamRoleMember => '成员';

  @override
  String mcCurseForgeUnknownFile(String id) {
    return '未知的 CurseForge 文件“$id”。';
  }

  @override
  String get mcCurseForgeFileGone => 'CurseForge 上已不存在该文件。';

  @override
  String get mcCurseForgeUnreachable => '无法连接 CurseForge，请检查网络连接。';

  @override
  String get mcCurseForgeKeyRejected => 'CurseForge 拒绝了该 API 密钥，请在启动器设置中检查。';

  @override
  String mcCurseForgeRequestFailed(String status) {
    return 'CurseForge 请求失败（$status）。';
  }

  @override
  String get mcModrinthUnreachable => '无法连接 Modrinth，请检查网络连接。';

  @override
  String mcModrinthRequestFailed(String status) {
    return 'Modrinth 请求失败（$status）。';
  }

  @override
  String get mcSortRelevance => '相关性';

  @override
  String get mcSortDownloads => '下载量';

  @override
  String get mcSortFollows => '关注数';

  @override
  String get mcSortNewest => '最新';

  @override
  String get mcSortRecentlyUpdated => '最近更新';

  @override
  String mcDownloadBatchFailed(int count, String details) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '下载 $count 个文件失败：',
    );
    return '$_temp0\n$details';
  }

  @override
  String mcDownloadCouldNotReach(String url) {
    return '无法连接 $url。';
  }

  @override
  String mcDownloadHttpError(String status, String url) {
    return '$url 返回 HTTP $status。';
  }

  @override
  String mcDownloadChecksumMismatch(String path) {
    return '$path 的校验和不匹配。';
  }

  @override
  String mcDownloadFailed(String url) {
    return '下载 $url 失败。';
  }

  @override
  String mcFabricNoBuilds(String mcVersion) {
    return '未找到适用于 Minecraft $mcVersion 的 Fabric 加载器版本。';
  }

  @override
  String mcFabricProfileFailed(String loaderVersion) {
    return '无法获取 Fabric $loaderVersion 配置文件。';
  }

  @override
  String mcQuiltNoBuilds(String mcVersion) {
    return '未找到适用于 Minecraft $mcVersion 的 Quilt 加载器版本。';
  }

  @override
  String mcQuiltProfileFailed(String loaderVersion) {
    return '无法获取 Quilt $loaderVersion 配置文件。';
  }

  @override
  String get mcForgeVersionListUnreachable => '无法获取 Forge 版本列表。';

  @override
  String get mcForgeDownloadingInstaller => '正在下载 Forge 安装程序…';

  @override
  String get mcForgeRunningInstaller => '正在运行 Forge 安装程序…';

  @override
  String mcForgeInstallerFailed(String output) {
    return 'Forge 安装程序失败：\n$output';
  }

  @override
  String get mcForgeInstallerNoNewProfile => 'Forge 安装程序已运行，但未找到新的版本配置文件。';

  @override
  String mcForgeInstallerNoProfile(String versionId) {
    return 'Forge 安装程序未生成 $versionId.json。';
  }

  @override
  String mcForgeInstallerDownloadFailed(String version) {
    return '无法下载 Forge $version 安装程序。';
  }

  @override
  String get mcNeoForgeVersionListUnreachable => '无法获取 NeoForge 版本列表。';

  @override
  String get mcNeoForgeDownloadingInstaller => '正在下载 NeoForge 安装程序…';

  @override
  String get mcNeoForgeRunningInstaller => '正在运行 NeoForge 安装程序…';

  @override
  String mcNeoForgeInstallerFailed(String output) {
    return 'NeoForge 安装程序失败：\n$output';
  }

  @override
  String get mcNeoForgeInstallerNoNewProfile =>
      'NeoForge 安装程序已运行，但未找到新的版本配置文件。';

  @override
  String mcNeoForgeInstallerNoProfile(String versionId) {
    return 'NeoForge 安装程序未生成 $versionId.json。';
  }

  @override
  String mcNeoForgeInstallerDownloadFailed(String version) {
    return '无法下载 NeoForge $version 安装程序。';
  }

  @override
  String get mcLaunchCheckingUpdates => '正在检查更新…';

  @override
  String mcLaunchVersionNotListed(String version) {
    return 'Mojang 已不再列出 Minecraft $version。';
  }

  @override
  String get mcLaunchResolvingFiles => '正在解析游戏基础文件…';

  @override
  String get mcLaunchAssetLabel => '资源';

  @override
  String get mcLaunchDownloadingGame => '正在下载游戏文件…';

  @override
  String mcLaunchDownloadingGameProgress(String done, String total) {
    return '正在下载游戏文件（$done/$total）…';
  }

  @override
  String mcLaunchNoLoaderVersion(String loader) {
    return '此实例未选择 $loader 版本。';
  }

  @override
  String mcLaunchSettingUpLoader(String loader) {
    return '正在设置 $loader…';
  }

  @override
  String mcLaunchDownloadingLoaderLibraries(String loader) {
    return '正在下载 $loader 库文件…';
  }

  @override
  String mcLaunchDownloadingLoaderLibrariesProgress(
    String loader,
    String done,
    String total,
  ) {
    return '正在下载 $loader 库文件（$done/$total）…';
  }

  @override
  String get mcLaunchExtractingNatives => '正在解压本机库…';

  @override
  String get mcLaunchLaunching => '正在启动…';

  @override
  String mcLaunchUnknownLoader(String loader) {
    return '未知的模组加载器“$loader”。';
  }

  @override
  String mcLaunchUnsafeLibraryPath(String path) {
    return '拒绝下载路径不安全的库文件“$path”。';
  }

  @override
  String mcJavaLookingUp(String version) {
    return '正在查找 Java $version…';
  }

  @override
  String mcJavaDownloading(String version) {
    return '正在下载 Java $version…';
  }

  @override
  String mcJavaDownloadFailed(String status) {
    return 'Java 下载失败（$status）。';
  }

  @override
  String mcJavaCouldNotDownload(String version) {
    return '无法下载 Java $version 运行时。';
  }

  @override
  String mcJavaExtracting(String version) {
    return '正在解压 Java $version…';
  }

  @override
  String mcJavaMissingJavaw(String version) {
    return '下载的 Java $version 运行时缺少 javaw.exe。';
  }

  @override
  String get mcJavaReady => '就绪';

  @override
  String get mcJavaProviderUnreachable => '无法连接 Java 运行时提供方。';

  @override
  String mcJavaNoBuildFound(String version, String status) {
    return '未找到 Java $version 构建版本（$status）。';
  }

  @override
  String mcJavaNoBuildForWindows(String version) {
    return '没有适用于 Windows x64 的 Java $version 构建版本。';
  }

  @override
  String mcGameCouldNotStartJava(String error) {
    return '无法启动 Java：$error';
  }

  @override
  String get mcCloudBackupNeedsAccount =>
      '云端备份需要已批准的 luma 账户，请在“设置 → 同步与账户”中创建。';

  @override
  String get mcCloudStorageFull => '云端存储空间不足。';

  @override
  String get mcCloudBackupMissingPart => '服务器上缺少此备份的一部分。';

  @override
  String get mcCloudBackupIndexFailed => '无法更新备份列表，请重试。';

  @override
  String get mcMsAuthNotConfigured => '此版本未配置 Microsoft 登录。';

  @override
  String get mcMsAuthDeclined => '登录已被拒绝。';

  @override
  String get mcMsAuthCodeExpired => '登录代码已过期，请重试。';

  @override
  String get mcMsAuthTimedOut => '等待登录超时。';

  @override
  String get mcMsAuthNoXboxProfile =>
      '此 Microsoft 账户没有 Xbox 个人资料，请前往 xbox.com 创建后重试。';

  @override
  String get mcMsAuthUnder18 => '此账户未满 18 岁，需要加入家庭组才能登录 Xbox 服务。';

  @override
  String get mcMsAuthXboxRejected => 'Xbox 登录被拒绝。';

  @override
  String get mcMsAuthNoMinecraft => '此 Microsoft 账户未购买 Minecraft。';

  @override
  String mcMsAuthUnexpectedResponse(String status) {
    return '意外的响应（$status）。';
  }

  @override
  String mcMsAuthRequestFailed(String status) {
    return '请求失败（$status）。';
  }

  @override
  String mcModInstalledInto(String title, String instance) {
    return '已将 $title 安装到 $instance。';
  }

  @override
  String mcModInstalledWithDeps(String title, int count, String instance) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个依赖',
    );
    return '已将 $title 及 $_temp0 安装到 $instance。';
  }

  @override
  String mcModNoBuildVanilla(String version) {
    return '没有适用于 $version 的此版本。';
  }

  @override
  String mcModNoBuildForLoader(String version, String loader) {
    return '没有适用于 $version（$loader）的此版本。';
  }

  @override
  String get mcModDepsPromptTitle => '安装所需的依赖项？';

  @override
  String mcModNeedsDeps(String title) {
    return '$title 需要以下依赖才能正常工作：';
  }

  @override
  String get mcModInstallAll => '全部安装';

  @override
  String get mcContentTypeMods => '模组';

  @override
  String get mcContentTypeResourcePacks => '资源包';

  @override
  String get mcContentTypeShaderPacks => '光影包';

  @override
  String mcModCurseForgeOnly(String title) {
    return '$title 只能从其 CurseForge 页面下载，作者已在其他启动器中关闭下载。';
  }

  @override
  String mcModUnsafeFileName(String filename) {
    return '拒绝安装“$filename”：文件名不安全。';
  }

  @override
  String mcModIncompatible(String a, String b) {
    return '$a 被标记为与 $b 不兼容。';
  }

  @override
  String get mcModpackReading => '正在读取整合包…';

  @override
  String get mcModpackNotValid => '不是有效的 .mrpack 文件（缺少 modrinth.index.json）。';

  @override
  String get mcModpackNoMinecraftVersion => '此整合包未声明 Minecraft 版本。';

  @override
  String get mcModpackDefaultName => '已导入的整合包';

  @override
  String get mcModpackDownloadingFiles => '正在下载整合包文件…';

  @override
  String mcModpackDownloadingFilesProgress(String done, String total) {
    return '正在下载整合包文件（$done/$total）…';
  }

  @override
  String get mcModpackExtractingOverrides => '正在解压覆盖文件…';

  @override
  String get mcModpackRecording => '正在记录已安装的内容…';

  @override
  String get mcModpackDone => '完成';

  @override
  String mcPistonUnreachable(String url) {
    return '无法连接 $url，请检查网络连接。';
  }

  @override
  String mcPistonRequestFailed(String status, String url) {
    return '$url 的请求失败（$status）。';
  }

  @override
  String get minecraftLauncherTabLibrary => '库';

  @override
  String get minecraftLauncherTabAccounts => '账户';

  @override
  String get minecraftLauncherTabServers => '服务器';

  @override
  String get minecraftLauncherTabSettings => '设置';

  @override
  String get minecraftLauncherNotWindowsTitle => '此平台不可用';

  @override
  String get minecraftLauncherNotWindowsSubtitle =>
      'Minecraft 启动器目前仅支持 Windows。';

  @override
  String get minecraftLauncherOfflineNeedsMicrosoft =>
      '请先登录拥有 Minecraft 的微软账户——离线档案仅用于之后在无网络时游玩，不能替代这一步。';

  @override
  String get minecraftLauncherCloudBackups => '云备份';

  @override
  String minecraftLauncherBackedUpCount(int count) {
    return '已备份 $count 项';
  }

  @override
  String get minecraftLauncherRestore => '恢复';

  @override
  String get minecraftLauncherCurseForgeKeyTitle => 'CurseForge API 密钥';

  @override
  String minecraftLauncherCurseForgeKeyBody(String accountOverview) {
    return 'CurseForge 只响应发送了 API 密钥的应用。请在 CurseForge for Studios 控制台免费创建一个并粘贴到这里。它会加密保存在此设备上，与$accountOverview共享，且仅发送给 CurseForge。';
  }

  @override
  String get minecraftLauncherCurseForgeOpenConsole => '打开 CurseForge 控制台';

  @override
  String get minecraftLauncherCurseForgePasteKeyHint => '粘贴你的 API 密钥';

  @override
  String get minecraftLauncherStarting => '正在启动…';

  @override
  String minecraftLauncherStartingInstance(String name) {
    return '正在启动 $name';
  }

  @override
  String get minecraftLauncherSearchHint => '搜索实例和模组…';

  @override
  String get minecraftLauncherInstances => '实例';

  @override
  String get minecraftLauncherMods => '模组';

  @override
  String get minecraftLauncherNoModsFound => '未找到模组。';

  @override
  String get minecraftLauncherNewInstance => '新建实例';

  @override
  String get minecraftLauncherCouldNotLoadVersions => '无法加载 Minecraft 版本';

  @override
  String get minecraftLauncherInstanceNameHint => '实例名称';

  @override
  String get minecraftLauncherModLoader => '模组加载器';

  @override
  String get minecraftLauncherLoaderVanilla => '原版';

  @override
  String minecraftLauncherLoaderVersion(String loader) {
    return '$loader 版本';
  }

  @override
  String minecraftLauncherNoLoaderBuilds(String loader, String version) {
    return '未找到适用于 $version 的 $loader 构建。';
  }

  @override
  String get minecraftLauncherShowSnapshots => '显示快照';

  @override
  String get minecraftLauncherVersion => '版本';

  @override
  String get minecraftLauncherSearchVersionsHint => '搜索版本…';

  @override
  String get minecraftLauncherVersionTypeRelease => '正式版';

  @override
  String get minecraftLauncherVersionTypeSnapshot => '快照';

  @override
  String get minecraftLauncherVersionTypeOldBeta => '旧版 Beta';

  @override
  String get minecraftLauncherVersionTypeOldAlpha => '旧版 Alpha';

  @override
  String minecraftLauncherBrowseFor(String name) {
    return '为 $name 浏览内容';
  }

  @override
  String minecraftLauncherSearchKindHint(String kind) {
    return '搜索$kind…';
  }

  @override
  String minecraftLauncherCompatibleWith(String version) {
    return '兼容 $version';
  }

  @override
  String minecraftLauncherCompatibleWithLoader(String version, String loader) {
    return '兼容 $version · $loader';
  }

  @override
  String minecraftLauncherResultCount(int count, String shown) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$shown 个结果',
    );
    return '$_temp0';
  }

  @override
  String minecraftLauncherInstallInto(String name) {
    return '安装到 $name';
  }

  @override
  String get minecraftLauncherCurseForgeNeedsKey => 'CurseForge 需要 API 密钥';

  @override
  String get minecraftLauncherCurseForgeNeedsKeySubtitle =>
      '只需添加一次你自己的免费密钥，CurseForge 的模组、资源包和光影就会显示在这里。';

  @override
  String get minecraftLauncherAddApiKey => '添加 API 密钥';

  @override
  String get minecraftLauncherChangeApiKey => '更改 API 密钥';

  @override
  String get minecraftLauncherSearchFailed => '搜索失败';

  @override
  String get minecraftLauncherNoResults => '没有结果';

  @override
  String get minecraftLauncherNoResultsSubtitle => '请尝试其他搜索词、排序方式或内容类型。';

  @override
  String get minecraftLauncherEndOfResults => '已全部加载完毕。';

  @override
  String get minecraftLauncherLoadMore => '加载更多';

  @override
  String get minecraftLauncherAddOfflineAccount => '添加离线账户';

  @override
  String get minecraftLauncherSignInMicrosoft => '使用微软账户登录';

  @override
  String get minecraftLauncherSignInAgain => '请重新登录';

  @override
  String get minecraftLauncherNoAccounts => '还没有账户';

  @override
  String get minecraftLauncherNoAccountsSubtitle =>
      '请使用拥有 Minecraft 的微软账户登录以开始使用。之后你可以添加一个离线档案，以便在无网络时游玩。';

  @override
  String get minecraftLauncherMicrosoftUnavailable => '微软登录不可用';

  @override
  String get minecraftLauncherMicrosoftUnavailableBody =>
      '此版本缺少 Luma 的微软应用注册信息。请勿接受显示 Prism Launcher 的授权界面。';

  @override
  String get minecraftLauncherDeviceCodeInstructions =>
      '验证码显示在下方。请在刚刚打开的微软页面中输入：';

  @override
  String get minecraftLauncherCopyCode => '复制验证码';

  @override
  String get minecraftLauncherCodeCopied => '验证码已复制。';

  @override
  String get minecraftLauncherWaitingForBrowser => '等待你在浏览器中完成操作…';

  @override
  String get minecraftLauncherOpenMicrosoftSignIn => '打开微软登录页面';

  @override
  String get minecraftLauncherMicrosoftAccount => '微软账户';

  @override
  String get minecraftLauncherOfflineAccount => '离线账户';

  @override
  String get minecraftLauncherActive => '当前使用';

  @override
  String get minecraftLauncherUseAccount => '使用此账户';

  @override
  String get mcLauncherInstanceNotFound => '未找到实例';

  @override
  String get mcLauncherExportModpack => '导出为整合包';

  @override
  String get mcLauncherDeleteInstance => '删除实例';

  @override
  String get mcLauncherTabContent => '内容';

  @override
  String get mcLauncherTabWorlds => '世界';

  @override
  String get mcLauncherTabScreenshots => '截图';

  @override
  String get mcLauncherTabLogs => '日志';

  @override
  String get mcLauncherExportModpackTitle => '导出整合包';

  @override
  String mcLauncherExportedTo(String path) {
    return '已导出到 $path';
  }

  @override
  String mcLauncherDeleteInstanceTitle(String name) {
    return '删除“$name”？';
  }

  @override
  String get mcLauncherDeleteInstanceBody =>
      '这会将该实例从你的库中移除。世界存档和其他文件会保留在磁盘上，除非你手动从实例文件夹中删除它们。';

  @override
  String get mcLauncherAddAccountFirst => '请先在“账户”标签页中添加账户。';

  @override
  String get mcLauncherNeverPlayed => '从未游玩';

  @override
  String mcLauncherLastPlayed(String date) {
    return '上次游玩：$date';
  }

  @override
  String mcLauncherTotalPlaytime(int hours, int minutes) {
    return '总游玩时长：$hours 小时 $minutes 分钟';
  }

  @override
  String get mcLauncherOpenFolder => '打开文件夹';

  @override
  String get mcLauncherPlay => '开始游戏';

  @override
  String get mcLauncherCheckUpdates => '检查更新';

  @override
  String get mcLauncherNothingInstalled => '还没有安装任何内容';

  @override
  String get mcLauncherNothingInstalledSubtitle =>
      '在 Modrinth 或 CurseForge 中浏览模组、资源包和光影包。';

  @override
  String get mcLauncherKindMods => '模组';

  @override
  String get mcLauncherKindResourcePacks => '资源包';

  @override
  String get mcLauncherKindShaderPacks => '光影包';

  @override
  String get mcLauncherKindDatapacks => '数据包';

  @override
  String get mcLauncherAnalyzeWithAi => '用 AI 分析';

  @override
  String get mcLauncherAnalyzing => '分析中…';

  @override
  String get mcLauncherAiAnalysis => 'AI 分析';

  @override
  String get mcLauncherWaitingForOutput => '等待输出…';

  @override
  String get mcLauncherNotRunning => '未运行';

  @override
  String get mcLauncherNotRunningSubtitle => '启动实例后即可在此查看实时输出。';

  @override
  String get mcLauncherInstanceIcon => '实例图标';

  @override
  String get mcLauncherMemory => '内存';

  @override
  String mcLauncherMemoryRange(int minMb, int maxMb) {
    return '最小 $minMb MB · 最大 $maxMb MB';
  }

  @override
  String get mcLauncherJavaOverride => '自定义 Java 可执行文件';

  @override
  String get mcLauncherJavaOverrideHint => '留空则自动管理';

  @override
  String get mcLauncherJvmArgs => '额外的 JVM 参数';

  @override
  String get mcLauncherInstancesTitle => '实例';

  @override
  String get mcLauncherImportModpack => '导入整合包';

  @override
  String get mcLauncherNewInstance => '新建实例';

  @override
  String get mcLauncherImportStarting => '正在开始…';

  @override
  String get mcLauncherNoInstances => '还没有实例';

  @override
  String get mcLauncherNoInstancesSubtitle => '新建一个实例，安装 Minecraft 并开始游戏。';

  @override
  String get mcLauncherImportingModpack => '正在导入整合包';

  @override
  String get mcImportTabCreate => '新建';

  @override
  String get mcImportTabImport => '从启动器导入';

  @override
  String get mcImportHint => '把其他启动器中某个实例的模组、世界和设置复制到一个新的 luma 实例中。原实例保持不变。';

  @override
  String get mcImportScanning => '正在查找其他启动器的实例…';

  @override
  String get mcImportNoneFound => '未找到实例';

  @override
  String get mcImportNoneFoundSubtitle =>
      'luma 会在 ATLauncher、Modrinth App、Prism Launcher、MultiMC 和 CurseForge 中查找。如果你的实例在别处，请选择其文件夹。';

  @override
  String get mcImportBrowseFolder => '选择文件夹…';

  @override
  String get mcImportNothingInFolder => '该文件夹中没有找到启动器实例。';

  @override
  String get mcImportRescan => '重新扫描';

  @override
  String mcImportButton(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '导入 $count 个实例',
    );
    return '$_temp0';
  }

  @override
  String mcImportCopying(String done, String total) {
    return '正在复制文件（$done/$total）…';
  }

  @override
  String get mcImportIdentifying => '正在识别模组…';

  @override
  String mcImportInstanceProgress(String name, String index, String total) {
    return '正在导入 $name（$index/$total）';
  }

  @override
  String mcImportDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已导入 $count 个实例',
    );
    return '$_temp0';
  }

  @override
  String mcImportFailed(String name, String error) {
    return '无法导入 $name：$error';
  }

  @override
  String get mcLauncherNoDescription => '此项目没有描述。';

  @override
  String get mcLauncherUpdatesTitle => '更新与冲突';

  @override
  String get mcLauncherConflicts => '冲突';

  @override
  String get mcLauncherUpdates => '更新';

  @override
  String get mcLauncherUpToDate => '所有内容都是最新的。';

  @override
  String get mcLauncherUpdating => '正在更新…';

  @override
  String get mcLauncherUpdate => '更新';

  @override
  String mcLauncherYearsAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 年前',
    );
    return '$_temp0';
  }

  @override
  String mcLauncherMonthsAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个月前',
    );
    return '$_temp0';
  }

  @override
  String mcLauncherDaysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 天前',
    );
    return '$_temp0';
  }

  @override
  String mcLauncherHoursAgo(int count) {
    return '$count 小时前';
  }

  @override
  String mcLauncherMinutesAgo(int count) {
    return '$count 分钟前';
  }

  @override
  String mcLauncherByAuthor(String author) {
    return '作者：$author';
  }

  @override
  String mcLauncherUpdatedAgo(String time) {
    return '更新于 $time';
  }

  @override
  String get mcLauncherInstalled => '已安装';

  @override
  String get mcLauncherAlreadyInstalled => '已安装';

  @override
  String get mcLauncherPickInstanceTitle => '安装到哪个实例？';

  @override
  String get mcLauncherCreateInstanceFirst => '请先创建一个实例。';

  @override
  String mcLauncherNoBuildFor(String version) {
    return '没有适用于 $version 的版本。';
  }

  @override
  String mcLauncherNoBuildForLoader(String version, String loader) {
    return '没有适用于 $version（$loader）的版本。';
  }

  @override
  String mcLauncherOpenOn(String source) {
    return '在 $source 上打开';
  }

  @override
  String get mcLauncherCouldNotLoadProject => '无法加载此项目';

  @override
  String get mcLauncherGallery => '图库';

  @override
  String mcLauncherImageCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 张图片',
    );
    return '$_temp0';
  }

  @override
  String get mcLauncherStatDownloads => '下载';

  @override
  String get mcLauncherStatFollowers => '关注者';

  @override
  String get mcLauncherStatUpdated => '更新';

  @override
  String get mcLauncherLinkSource => '源代码';

  @override
  String get mcLauncherLinkIssues => '问题反馈';

  @override
  String get mcLauncherLinkWiki => 'Wiki';

  @override
  String get mcLauncherInstallInto => '安装到…';

  @override
  String get mcLauncherPickInstanceTooltip => '选择要安装到的实例';

  @override
  String mcLauncherInstallNewestInto(String name) {
    return '将最新的兼容版本安装到 $name';
  }

  @override
  String get mcLauncherChooseInstance => '选择实例';

  @override
  String get mcLauncherTabVersions => '版本';

  @override
  String mcLauncherVersionsCount(int count) {
    return '版本（$count）';
  }

  @override
  String get mcLauncherPickInstanceToSee => '选择一个实例，查看适配它的版本。';

  @override
  String mcLauncherNoBuildWorksWith(String version) {
    return '没有适用于 $version 的版本。';
  }

  @override
  String mcLauncherNoBuildWorksWithLoader(String version, String loader) {
    return '没有适用于 $version（$loader）的版本。';
  }

  @override
  String mcLauncherImageIndex(int index, int total) {
    return '第 $index 张，共 $total 张';
  }

  @override
  String get mcLauncherRevealInFolder => '在文件夹中显示';

  @override
  String get mcLauncherCopyPath => '复制路径';

  @override
  String get mcLauncherBackupToCloud => '备份到云端';

  @override
  String mcLauncherBackedUpToCloud(String label) {
    return '已将“$label”备份到云端。';
  }

  @override
  String get mcLauncherNoScreenshots => '还没有截图';

  @override
  String get mcLauncherNoScreenshotsSubtitle => '在游戏中按 F2 截取的屏幕截图会显示在这里。';

  @override
  String get mcLauncherCouldNotOpenBrowser => '无法打开浏览器。';

  @override
  String get mcLauncherServersTitle => '服务器';

  @override
  String get mcLauncherServersIntro => '租用一台 Minecraft 服务器，与朋友一起游玩你的实例。';

  @override
  String get mcLauncherKineticBody =>
      '支持整合包和插件，提供 24/7 支持和一键安装。通过此链接注册不会增加你的任何费用，同时支持 luma。';

  @override
  String get mcLauncherBrowsePlans => '查看套餐';

  @override
  String get mcLauncherServerHostingEyebrow => 'MINECRAFT 服务器托管';

  @override
  String get mcLauncherServerHostingHeadline => '优质托管\n超值低价！';

  @override
  String get mcLauncherPillSupport => '24/7 支持';

  @override
  String get mcLauncherPillModSupport => '模组支持';

  @override
  String get mcLauncherStartToday => '今天就开始！';

  @override
  String get mcLauncherJavaRuntimes => 'Java 运行时';

  @override
  String get mcLauncherRuntimesHint => '实例首次需要时会自动下载。';

  @override
  String get mcLauncherNoRuntimes => '尚未下载任何运行时。';

  @override
  String get mcLauncherCurseForgeKeySaved =>
      'API 密钥已保存。浏览页面可以从 CurseForge 搜索和安装内容。';

  @override
  String get mcLauncherCurseForgeKeyAdd =>
      '添加你自己的 API 密钥，以浏览和安装 CurseForge 内容。';

  @override
  String get mcLauncherChangeApiKey => '更改 API 密钥';

  @override
  String get mcLauncherAddApiKey => '添加 API 密钥';

  @override
  String get mcLauncherRemoveKey => '移除密钥';

  @override
  String get mcLauncherCouldNotReadWorlds => '无法读取世界';

  @override
  String get mcLauncherImportWorld => '导入世界';

  @override
  String get mcLauncherNoWorlds => '还没有世界';

  @override
  String get mcLauncherNoWorldsSubtitle => '你在游戏中创建的世界会显示在这里。';

  @override
  String mcLauncherWorldSeed(String seed) {
    return '种子 $seed';
  }

  @override
  String get mcLauncherBackupToZip => '备份为 zip';

  @override
  String get mcLauncherDuplicate => '复制';

  @override
  String mcLauncherBackedUpTo(String path) {
    return '已备份到 $path';
  }

  @override
  String mcLauncherDeleteWorldTitle(String name) {
    return '删除“$name”？';
  }

  @override
  String get mcLauncherDeleteWorldBody => '这将永久删除该世界的文件夹。';

  @override
  String get moodJournalTabJournal => '日记';

  @override
  String get moodJournalTabCalendar => '日历';

  @override
  String get moodJournalAddEntry => '添加记录';

  @override
  String get moodJournalEmptyTitle => '还没有记录';

  @override
  String get moodJournalEmptySubtitle => '记录你的心情，开始追踪你的规律。';

  @override
  String get moodJournalMoodTerrible => '很糟';

  @override
  String get moodJournalMoodBad => '不好';

  @override
  String get moodJournalMoodOkay => '一般';

  @override
  String get moodJournalMoodGood => '不错';

  @override
  String get moodJournalMoodGreat => '很棒';

  @override
  String get moodJournalTagWork => '工作';

  @override
  String get moodJournalTagSleep => '睡眠';

  @override
  String get moodJournalTagExercise => '运动';

  @override
  String get moodJournalTagSocial => '社交';

  @override
  String get moodJournalTagHealth => '健康';

  @override
  String get moodJournalDaySun => '日';

  @override
  String get moodJournalDayMon => '一';

  @override
  String get moodJournalDayTue => '二';

  @override
  String get moodJournalDayWed => '三';

  @override
  String get moodJournalDayThu => '四';

  @override
  String get moodJournalDayFri => '五';

  @override
  String get moodJournalDaySat => '六';

  @override
  String get moodJournalNoEntriesForDay => '这一天没有记录';

  @override
  String get moodJournalAddNewEntry => '添加新记录';

  @override
  String get moodJournalEditEntry => '编辑记录';

  @override
  String get moodJournalNewEntry => '新建记录';

  @override
  String get moodJournalSaveChanges => '保存更改';

  @override
  String get moodJournalSaveEntry => '保存记录';

  @override
  String get moodJournalFeelingQuestion => '你现在感觉怎么样？';

  @override
  String get moodJournalEntryLabel => '日记内容';

  @override
  String get moodJournalPhotos => '照片';

  @override
  String get moodJournalTags => '标签';

  @override
  String get moodJournalNoteHint => '你在想什么？';

  @override
  String get moodJournalCustomTagHint => '添加自定义标签...';

  @override
  String get nfcRecordEditorTypeText => '文本';

  @override
  String get nfcRecordEditorTypeLink => '链接';

  @override
  String get nfcRecordEditorTypePhone => '电话';

  @override
  String get nfcRecordEditorTypeWifi => '无线网络';

  @override
  String get nfcRecordEditorTypeContact => '联系人';

  @override
  String get nfcRecordEditorTypeApp => '应用';

  @override
  String get nfcRecordEditorTypeCustom => '自定义';

  @override
  String get nfcRecordEditorAddTitle => '添加记录';

  @override
  String get nfcRecordEditorEditTitle => '编辑记录';

  @override
  String get nfcRecordEditorErrorText => '请输入文本。';

  @override
  String get nfcRecordEditorErrorLink => '请输入有效的链接。';

  @override
  String get nfcRecordEditorErrorPhone => '请输入电话号码。';

  @override
  String get nfcRecordEditorErrorEmail => '请输入电子邮件地址。';

  @override
  String get nfcRecordEditorErrorNetwork => '请输入网络名称。';

  @override
  String get nfcRecordEditorErrorName => '请输入姓名。';

  @override
  String get nfcRecordEditorErrorPackage => '请输入包名，例如 com.example.app。';

  @override
  String get nfcRecordEditorErrorMime => '请输入 MIME 类型，例如 text/plain。';

  @override
  String get nfcRecordEditorTextHint => '这个标签要显示的内容';

  @override
  String get nfcRecordEditorLanguageCode => '语言代码';

  @override
  String get nfcRecordEditorPhoneNumber => '电话号码';

  @override
  String get nfcRecordEditorAddress => '地址';

  @override
  String get nfcRecordEditorSubjectOptional => '主题（可选）';

  @override
  String get nfcRecordEditorBodyOptional => '正文（可选）';

  @override
  String get nfcRecordEditorNetworkName => '网络名称 (SSID)';

  @override
  String get nfcRecordEditorSecurity => '安全性';

  @override
  String get nfcRecordEditorSecurityOpen => '开放';

  @override
  String get nfcRecordEditorWifiNote =>
      '以文本记录的形式写入，大多数手机在碰触标签时都能读取。它不会像路由器自带的 Wi-Fi 二维码那样，让每台设备自动加入网络。';

  @override
  String get nfcRecordEditorPhoneOptional => '电话（可选）';

  @override
  String get nfcRecordEditorEmailOptional => '电子邮件（可选）';

  @override
  String get nfcRecordEditorOrganizationOptional => '组织（可选）';

  @override
  String get nfcRecordEditorPackageName => '包名';

  @override
  String get nfcRecordEditorAppHint =>
      '在已安装该应用的手机上，进入“设置 → 应用 →（该应用）→ 高级 → 应用详情”即可找到。Android 读取标签时会提示打开或安装此应用。';

  @override
  String get nfcRecordEditorMimeType => 'MIME 类型';

  @override
  String get nfcRecordEditorContent => '内容';

  @override
  String get nfcKindPhone => '电话号码';

  @override
  String get nfcKindWifi => 'Wi-Fi 信息';

  @override
  String get nfcKindContact => '联系人卡片';

  @override
  String get nfcKindAppLaunch => '应用快捷方式';

  @override
  String get nfcKindMime => '自定义数据';

  @override
  String get nfcKindRaw => '无法识别的记录';

  @override
  String get nfcSummaryEmpty => '空';

  @override
  String get nfcSummaryNoLink => '未设置链接';

  @override
  String get nfcSummaryNoNumber => '未设置号码';

  @override
  String get nfcSummaryNoAddress => '未设置地址';

  @override
  String get nfcSummaryNoNetwork => '未设置网络';

  @override
  String get nfcSummaryNoName => '未设置名称';

  @override
  String get nfcSummaryNoPackage => '未设置应用包名';

  @override
  String nfcSummaryRawBytes(int bytes) {
    return '原样保留（$bytes 字节）— 不可编辑';
  }

  @override
  String get nfcDuplicate => '复制';

  @override
  String get nfcAndroidOnlyTitle => '仅限 Android';

  @override
  String get nfcUnsupportedNotice =>
      'NFC 标签编辑器需要 Android 的 NFC 硬件和读写接口，因此只能在 Android 手机或平板上使用，此处无法扫描或写入。';

  @override
  String get nfcErrNotNdef =>
      '此标签不支持 NDEF，因此 luma 无法编辑。大多数空白 NFC 贴纸和卡片都支持，请换一个标签试试。';

  @override
  String get nfcErrNotAvailable => '此设备不支持 NFC 编辑。';

  @override
  String get nfcErrNfcOff => 'NFC 已关闭或此处不受支持。请在设备设置中开启后重试。';

  @override
  String nfcErrStartFailed(String error) {
    return '无法启动 NFC 读取器。（$error）';
  }

  @override
  String nfcErrCouldNotReach(String error) {
    return '无法连接该标签。（$error）';
  }

  @override
  String get nfcErrLocked => '此标签已锁定为只读，无法再写入。';

  @override
  String nfcErrTooBig(int bytes, int capacity) {
    return '共 $bytes 字节，但此标签只能容纳 $capacity 字节。请删除一条记录后重试。';
  }

  @override
  String get nfcErrNotWritable => '无法写入此标签，它不支持 NDEF。';

  @override
  String get nfcErrNothingToLock => '此标签未采用 NDEF 格式，因此无需锁定。';

  @override
  String get nfcErrNoTag => '未检测到标签。请将标签平放在手机背面后重试。';

  @override
  String get nfcTabEditor => '编辑器';

  @override
  String get nfcTabTemplates => '模板';

  @override
  String get nfcTabHistory => '历史记录';

  @override
  String get nfcHeroTitle => '扫描标签以查看其内容';

  @override
  String get nfcHeroBody => '将任意 NFC 标签或贴纸贴近手机，即可读取并编辑其中的记录；也可以从头开始，写入全新的标签。';

  @override
  String get nfcScanTag => '扫描标签';

  @override
  String get nfcStartFromScratch => '从头开始';

  @override
  String get nfcRecordsHeading => '记录';

  @override
  String get nfcNoRecordsTitle => '暂无记录';

  @override
  String get nfcNoRecordsBody => '在上方添加记录，例如文本、链接、Wi-Fi 信息、联系人卡片等。';

  @override
  String get nfcWriteToTag => '写入标签';

  @override
  String get nfcWriteHint => '可写入已扫描的标签，也可写入其他标签，准备好后贴近想要写入的标签即可。';

  @override
  String get nfcStartOver => '重新开始';

  @override
  String get nfcStartOverTitle => '要重新开始吗？';

  @override
  String get nfcStartOverBody => '这将清空编辑器中的所有记录，已写入标签的内容不受影响。';

  @override
  String get nfcWrittenLocked => '已写入并锁定为只读。';

  @override
  String get nfcWritten => '已写入标签。';

  @override
  String get nfcWriteAnother => '再写一个';

  @override
  String get nfcWriteFailed => '无法写入该标签。';

  @override
  String get nfcReadFailed => '读取该标签时出错。';

  @override
  String get nfcSaveAsTemplate => '保存为模板';

  @override
  String get nfcTemplateNameHint => '例如：访客 Wi-Fi';

  @override
  String nfcTemplateSaved(String name) {
    return '已保存“$name”。';
  }

  @override
  String get nfcWriteLockTitle => '写入并锁定此标签？';

  @override
  String get nfcWriteLockBody =>
      '这将先写入下方的记录，然后将标签永久设为只读。此后任何内容都无法再写入它，包括 luma 和其他应用。';

  @override
  String get nfcWriteLockAction => '写入并锁定';

  @override
  String get nfcWriteLockMenu => '写入并锁定（只读）';

  @override
  String get nfcNoRecords => '无记录';

  @override
  String get nfcDeleteTemplateTitle => '删除模板？';

  @override
  String nfcDeleteTemplateBody(String name) {
    return '将删除“$name”，已用它写入的标签内容保持不变。';
  }

  @override
  String get nfcNoTemplatesTitle => '暂无模板';

  @override
  String get nfcNoTemplatesBody =>
      '在“编辑器”标签中组合一组记录，再保存到这里，即可反复写入相同的标签内容，很适合批量制作贴纸。';

  @override
  String nfcTemplateRecordsSummary(int count, String kinds) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 条记录',
    );
    return '$_temp0 · $kinds';
  }

  @override
  String get nfcUseTemplate => '使用';

  @override
  String get nfcClearHistory => '清空历史记录';

  @override
  String get nfcClearHistoryTitle => '清空历史记录？';

  @override
  String get nfcClearHistoryBody => '列表中的所有扫描和写入记录都将被删除，已保存的模板不受影响。';

  @override
  String get nfcNoHistoryTitle => '暂无历史记录';

  @override
  String get nfcNoHistoryBody => '你扫描或写入的每个标签都会显示在这里，方便你回看其中的内容。';

  @override
  String get nfcWrittenTagTitle => '已写入的标签';

  @override
  String get nfcScannedTagTitle => '已扫描的标签';

  @override
  String get nfcLoadIntoEditor => '载入编辑器';

  @override
  String nfcHistoryWrittenLine(String tech) {
    return '已写入 · $tech';
  }

  @override
  String nfcHistoryScannedLine(String tech) {
    return '已扫描 · $tech';
  }

  @override
  String get nfcGenericTagName => 'NFC 标签';

  @override
  String nfcHistoryTimeAndRecords(String time, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 条记录',
    );
    return '$time · $_temp0';
  }

  @override
  String get nfcTimeJustNow => '刚刚';

  @override
  String nfcTimeMinutesAgo(int count) {
    return '$count 分钟前';
  }

  @override
  String nfcTimeHoursAgo(int count) {
    return '$count 小时前';
  }

  @override
  String nfcTimeDaysAgo(int count) {
    return '$count 天前';
  }

  @override
  String get nfcBusyScanLabel => '将标签贴近手机';

  @override
  String get nfcBusyWriteLabel => '将要写入的标签贴近手机';

  @override
  String get nfcBusyHint => '平贴在手机背面，直到发出提示音或震动。';

  @override
  String get nfcTagReadOnly => '只读';

  @override
  String get nfcTagBlankWillFormat => '空白，将格式化';

  @override
  String nfcTagUid(String uid) {
    return 'UID $uid';
  }

  @override
  String nfcTagBytesUsed(int used, int capacity) {
    return '$used / $capacity 字节';
  }

  @override
  String get nfcTemplateDefaultName => '模板';

  @override
  String get nfcSnapshotInvalid => 'NFC 标签编辑器快照无效。';

  @override
  String get priceScraperInvalidUrl => '网址无效。';

  @override
  String get priceScraperUnreachable => '无法访问该网址，请检查网络连接。';

  @override
  String priceScraperHttpError(int status) {
    return '页面返回错误（$status）。';
  }

  @override
  String get priceScraperNoPrice => '在此页面上找不到价格。该网站可能需要 JavaScript，或禁止抓取数据。';

  @override
  String get priceTrackerEnterUrl => '请输入商品网址。';

  @override
  String get priceTrackerCheckFailed => '无法检查价格。';

  @override
  String get priceTrackerTrackTitle => '追踪商品';

  @override
  String get priceTrackerTrackSubtitle => '粘贴商品网址，luma 会为你检查价格。';

  @override
  String get priceTrackerNameHint => '名称（可选）';

  @override
  String get priceTrackerTrack => '追踪';

  @override
  String get priceTrackerTrackedItems => '已追踪的商品';

  @override
  String get priceTrackerEmptyTitle => '还没有追踪任何商品';

  @override
  String get priceTrackerEmptySubtitle => '你追踪的商品会保存在这里，并附带价格历史曲线图。';

  @override
  String get priceTrackerCheckNow => '立即检查价格';

  @override
  String get priceTrackerInvalidSnapshot => '价格追踪快照无效。';

  @override
  String get qrEnterUrl => '请输入网址。';

  @override
  String get qrGenerateTitle => '生成二维码';

  @override
  String get qrGenerateSubtitle => '粘贴网址，将其转换为可扫描的二维码。';

  @override
  String get qrGenerate => '生成';

  @override
  String get qrEmptyTitle => '还没有二维码';

  @override
  String get qrEmptySubtitle => '你生成的二维码会保存在这里，随时可以重新打开。';

  @override
  String get qrCopyUrl => '复制网址';

  @override
  String get recipeBookCouldNotLoadPhoto => '无法加载照片。';

  @override
  String recipeBookServerError(int status) {
    return '服务器错误（$status）。';
  }

  @override
  String get recipeBookSignInToManage => '请登录以管理已发布的食谱。';

  @override
  String get recipeBookNotFound => '未找到食谱。';

  @override
  String get recipeBookSavedPrivately => '已私密保存。请在 设置 → 同步 中登录后再发布。';

  @override
  String recipeBookCouldNotPublish(String error) {
    return '无法发布：$error';
  }

  @override
  String recipeBookCouldNotUpdatePublished(String error) {
    return '无法更新已发布的版本：$error';
  }

  @override
  String get recipeBookCouldNotReachServer => '无法连接服务器。';

  @override
  String recipeBookCouldNotPostReview(String error) {
    return '无法发布你的评价：$error';
  }

  @override
  String get recipeBookSignInToReview => '请登录后再评价食谱。';

  @override
  String get recipeBookSignInToManageReviews => '请登录以管理评价。';

  @override
  String get recipeBookInvalidSnapshot => '食谱快照无效。';

  @override
  String get recipeBookSearchHint => '搜索食谱…';

  @override
  String get recipeBookTabFavourites => '收藏';

  @override
  String recipeBookTabFavouritesCount(int count) {
    return '收藏（$count）';
  }

  @override
  String get recipeBookTabPublic => '公开';

  @override
  String get recipeBookTabPrivate => '私人';

  @override
  String get recipeBookCategoryBreakfast => '早餐';

  @override
  String get recipeBookCategoryLunch => '午餐';

  @override
  String get recipeBookCategoryDinner => '晚餐';

  @override
  String get recipeBookCategoryDessert => '甜点';

  @override
  String get recipeBookCategorySnack => '小吃';

  @override
  String get recipeBookCategoryDrink => '饮品';

  @override
  String get recipeBookCategoryBaking => '烘焙';

  @override
  String get recipeBookNoRecipesYet => '还没有食谱';

  @override
  String get recipeBookNoRecipesFound => '未找到食谱';

  @override
  String get recipeBookAddFirstHint => '点击 + 按钮添加你的第一个食谱。';

  @override
  String get recipeBookTryOtherSearch => '请尝试其他搜索词或分类。';

  @override
  String get recipeBookSignInToBrowseTitle => '登录以浏览公开食谱';

  @override
  String get recipeBookSignInToBrowseSubtitle =>
      '公开食谱通过你的同步账户分享。请在 设置 → 同步与账户 中登录，即可浏览、发布、评分和评价。';

  @override
  String get recipeBookCouldNotLoadPublic => '无法加载公开食谱';

  @override
  String get recipeBookNoPublicYet => '还没有公开食谱';

  @override
  String get recipeBookPublishFirstHint => '发布一个你的食谱，开启公开目录。';

  @override
  String get recipeBookNoFavouritesYet => '还没有收藏';

  @override
  String get recipeBookFavouritesHint => '点击任意食谱（私人或公开）上的心形图标，即可保存到这里。';

  @override
  String get recipeBookNew => '新';

  @override
  String get recipeBookYou => '你';

  @override
  String get recipeBookPlanner => '计划表';

  @override
  String get recipeCategoryBreakfast => '早餐';

  @override
  String get recipeCategoryLunch => '午餐';

  @override
  String get recipeCategoryDinner => '晚餐';

  @override
  String get recipeCategoryDessert => '甜点';

  @override
  String get recipeCategorySnack => '零食';

  @override
  String get recipeCategoryDrink => '饮品';

  @override
  String get recipeCategoryBaking => '烘焙';

  @override
  String get recipeCategoryOther => '其他';

  @override
  String get recipeUnitNone => '单位';

  @override
  String get recipeUnitG => '克';

  @override
  String get recipeUnitKg => '千克';

  @override
  String get recipeUnitMl => '毫升';

  @override
  String get recipeUnitL => '升';

  @override
  String get recipeUnitTsp => '茶匙';

  @override
  String get recipeUnitTbsp => '汤匙';

  @override
  String get recipeUnitCup => '杯';

  @override
  String get recipeUnitOz => '盎司';

  @override
  String get recipeUnitLb => '磅';

  @override
  String get recipeUnitPiece => '个';

  @override
  String get recipeUnitSlice => '片';

  @override
  String get recipeUnitPinch => '撮';

  @override
  String get recipeUnitToTaste => '适量';

  @override
  String recipeTimeMinutes(int count) {
    return '$count分钟';
  }

  @override
  String recipeTimeHours(int count) {
    return '$count小时';
  }

  @override
  String recipeTimeHoursMinutes(int hours, int minutes) {
    return '$hours小时$minutes分钟';
  }

  @override
  String get recipeSomeone => '某人';

  @override
  String get recipeSharedToPublic => '已分享到公开';

  @override
  String get recipePrivateRecipe => '私人食谱';

  @override
  String get recipeRemoveFromPublic => '从公开中移除';

  @override
  String recipeConfirmTitle(String action) {
    return '$action食谱？';
  }

  @override
  String recipeConfirmRemoveBody(String title) {
    return '“$title”将从公开目录中移除。';
  }

  @override
  String recipeConfirmDeleteBody(String title) {
    return '“$title”将被永久删除。';
  }

  @override
  String recipeByAuthor(String name) {
    return '作者：$name';
  }

  @override
  String recipeByAuthorYou(String name) {
    return '作者：$name · 你';
  }

  @override
  String get recipeNoRatingsYet => '暂无评分';

  @override
  String recipeRatingSummary(String average, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 条评分',
    );
    return '$average · $_temp0';
  }

  @override
  String recipeReviewsCount(int count) {
    return '评价（$count）';
  }

  @override
  String get recipeBeFirstToReview => '来做第一个评价的人吧。';

  @override
  String get recipePickRatingFirst => '请先选择星级评分。';

  @override
  String get recipeThanksForReview => '感谢你的评价！';

  @override
  String get recipeYourReview => '你的评价';

  @override
  String get recipeWriteReview => '写评价';

  @override
  String get recipeReviewHint => '分享一下做得怎么样…（可选）';

  @override
  String get recipeAddPhoto => '添加照片';

  @override
  String get recipeChangePhoto => '更换照片';

  @override
  String get recipePostReview => '发布评价';

  @override
  String get recipeReviewYou => '你';

  @override
  String recipeServingsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 份',
    );
    return '$_temp0';
  }

  @override
  String recipePrepTime(String time) {
    return '准备：$time';
  }

  @override
  String recipeCookTime(String time) {
    return '烹饪：$time';
  }

  @override
  String get recipeIngredients => '食材';

  @override
  String get recipeInstructions => '做法';

  @override
  String get recipeAddIngredient => '添加食材';

  @override
  String get recipeAddStep => '添加步骤';

  @override
  String get recipeIngredientHint => '食材';

  @override
  String get recipeAmountHint => '数量';

  @override
  String get recipeStepHint => '描述这一步…';

  @override
  String get recipeTitleRequired => '请为食谱填写标题。';

  @override
  String get recipeEditTitle => '编辑食谱';

  @override
  String get recipeNewTitle => '新建食谱';

  @override
  String get recipeStepsTab => '步骤';

  @override
  String get recipeSaveChanges => '保存更改';

  @override
  String get recipeAddRecipe => '添加食谱';

  @override
  String get recipeAddARecipe => '添加食谱';

  @override
  String get recipeTitleHint => '例如：卡邦尼意面';

  @override
  String get recipeDescriptionLabel => '描述（可选）';

  @override
  String get recipeDescriptionHint => '关于这道食谱的简短说明…';

  @override
  String get recipeCategoryField => '分类';

  @override
  String get recipeServingsLabel => '份量';

  @override
  String get recipePrepTimeLabel => '准备时间（分钟）';

  @override
  String get recipeCookTimeLabel => '烹饪时间（分钟）';

  @override
  String get recipeShareToPublic => '分享到公开';

  @override
  String get recipeShareToPublicHint => '发布后，其他 luma 用户就能找到、评分并评价它。';

  @override
  String get recipeSignInToPublish => '请在“设置 → 同步”中登录后再发布食谱。';

  @override
  String get recipePhotoOptional => '照片（可选）';

  @override
  String get recipeReplacePhoto => '替换';

  @override
  String get recipeChoosePhoto => '选择照片';

  @override
  String get recipePlannerTitle => '膳食计划';

  @override
  String get recipeThisWeek => '本周';

  @override
  String get recipeJumpToThisWeek => '回到本周';

  @override
  String get recipeWeekStartsOn => '每周起始日';

  @override
  String get recipeNothingPlanned => '还没有安排。';

  @override
  String recipeCategoryPublic(String category) {
    return '$category · 公开';
  }

  @override
  String get recipeTabMyRecipes => '我的食谱';

  @override
  String get recipeTabPublic => '公开';

  @override
  String get recipeNoRecipesYet => '你还没有食谱。';

  @override
  String get recipeNoMatches => '没有匹配项。';

  @override
  String get recipeSignInToBrowse => '登录后即可浏览公开食谱。';

  @override
  String get recipeNoPublicRecipesYet => '还没有公开的食谱。';

  @override
  String get recipeSearchHint => '搜索食谱…';

  @override
  String get mafiaRoleCountingTitle => '角色统计';

  @override
  String get mafiaRoleCountingIntro => '选择大厅中的玩家人数，然后在角色被认领时打勾。';

  @override
  String get mafiaRoleCountingPlayersInLobby => '大厅中的玩家';

  @override
  String get mafiaRoleCountingLowCountWarning =>
      '维基指出7名以下玩家的数据可能不准确，请将此人数仅作参考。';

  @override
  String mafiaRoleCountingClaimedOfTotal(int claimed, int total) {
    return '已认领 $claimed / $total';
  }

  @override
  String get mafiaRoleCountingNoRoles => '此大厅人数没有角色';

  @override
  String get mafiaRoleCountingNoRolesHint => '请尝试其他玩家人数。';

  @override
  String get mafiaRoleCountingClaimed => '已认领';

  @override
  String get mafiaRoleCountingClaimedBy => '认领者…（伪装名）';

  @override
  String get mafiaFactionTown => '村民';

  @override
  String get mafiaFactionNeutral => '中立';

  @override
  String get mafiaFactionMafia => '黑手党';

  @override
  String get mafiaFactionVeil => '面纱';

  @override
  String get mafiaFactionTownWin => '消灭黑手党即可获胜';

  @override
  String get mafiaFactionNeutralWin => '拥有独立的获胜条件';

  @override
  String get mafiaFactionMafiaWin => '人数与村民持平时获胜';

  @override
  String get mafiaFactionVeilWin => '腐化度达到100%即可获胜';

  @override
  String get schoolCitationSourceBook => '书籍';

  @override
  String get schoolCitationSourceWebsite => '网站';

  @override
  String get schoolCitationSourceJournalArticle => '期刊文章';

  @override
  String get schoolCitationSourceNewspaper => '报纸文章';

  @override
  String get schoolCitationSourceVideo => '视频';

  @override
  String get schoolQuizLevel => '八年级 · IEP 考试练习';

  @override
  String get schoolQuizBlurbRekenen => '数、比例、测量与几何、关系';

  @override
  String get schoolQuizBlurbTaalverzorging => '拼写、动词拼写与标点';

  @override
  String get schoolQuizBlurbLezen => '理解文本、概括、词义与查找';

  @override
  String get schoolQuizBlurbEngels => '额外练习 · 中学高年级与初一英语';

  @override
  String get schoolQuizBlurbAardrijkskunde => '额外练习 · 荷兰、欧洲、世界与天气';

  @override
  String get schoolQuizBlurbGeschiedenis => '额外练习 · 十个历史时期，从狩猎者到现在';

  @override
  String get schoolQuizBlurbBiologie => '额外练习 · 人体、自然、能源与技术';

  @override
  String get schoolQuizDefaultTitle => '八年级练习测验';

  @override
  String get schoolQuizPickSubject => '请至少选择一门科目。';

  @override
  String schoolQuizChooseBetween(int min, int max) {
    return '请选择 $min 到 $max 道题。';
  }

  @override
  String get schoolQuizNotEnoughQuestions => '这些科目可用的题目不足。';

  @override
  String schoolQuizMaxQuestionsPerPdf(int max) {
    return '每个 PDF 最多选择 $max 道题。';
  }

  @override
  String schoolQuizInvalidCount(String subject) {
    return '$subject 的题目数量无效。';
  }

  @override
  String schoolQuizPdfRunningHeader(String section) {
    return 'LUMA SCHOOL  |  $section';
  }

  @override
  String get schoolQuizPdfSectionQuestions => '题目';

  @override
  String get schoolQuizPdfSectionAnswerSheet => '答题卡';

  @override
  String schoolQuizPdfCountLine(int count, String mode) {
    return '$count 道题 | $mode';
  }

  @override
  String get schoolQuizPdfMixed => '科目混合';

  @override
  String get schoolQuizPdfPerSubject => '按科目';

  @override
  String schoolQuizPdfQuestionTitle(String number, String subject) {
    return '第 $number 题 - $subject';
  }

  @override
  String schoolQuizPdfQuestionTitlePassage(
    String number,
    String subject,
    String passage,
  ) {
    return '第 $number 题 - $subject - 文本 $passage';
  }

  @override
  String schoolQuizPdfPassageHeading(String number) {
    return '文本 $number';
  }

  @override
  String schoolQuizPdfPageOf(String page, String total) {
    return '第 $page 页，共 $total 页';
  }

  @override
  String get schoolQuizPdfNameDateLine =>
      '姓名：........................................  日期：........................';

  @override
  String get schoolQuizPdfInstructions =>
      '请仔细阅读每道题。勾选答案或填写所需答案。若有多个答案，题目会说明需要选择几个。';

  @override
  String get schoolQuizPdfDisclaimer => '自编练习材料，并非官方 IEP 考试或学校建议。';

  @override
  String get schoolQuizPdfAnswerBlank =>
      '答案：.....................................';

  @override
  String get schoolQuizPdfAnswersHeading => '答案';

  @override
  String get schoolQuizPdfAnswersNote => '供批改使用。请将此答题卡与题目分开保管。';

  @override
  String get schoolTabDashboard => '仪表板';

  @override
  String get schoolTabTimetable => '课表';

  @override
  String get schoolTabAssignments => '作业';

  @override
  String get schoolTabFlashcards => '记忆卡片';

  @override
  String get schoolTabPracticeTests => '练习测验';

  @override
  String get schoolTabFormulas => '公式';

  @override
  String get schoolTabStudyTimer => '学习计时器';

  @override
  String get schoolTabGpa => 'GPA';

  @override
  String get schoolTabCitations => '引用';

  @override
  String get schoolTabPta => 'PTA 训练';

  @override
  String get schoolPtaTitle => '实验：定性分析';

  @override
  String get schoolPtaIntro =>
      '练习 HAVO 5 定性分析实验考试。可选择备考手册中的一组物质，或参加包含四瓶未知物质的模拟考试。实验内容为荷兰语。';

  @override
  String get schoolPtaLevel => '级别';

  @override
  String get schoolPtaHavo => 'HAVO';

  @override
  String get schoolPtaVwo => 'VWO';

  @override
  String get schoolPtaMode => '模式';

  @override
  String get schoolPtaModePractice => '练习';

  @override
  String get schoolPtaModePracticeHint => '每次试验后显示解释和反应方程式';

  @override
  String get schoolPtaModeExam => '考试';

  @override
  String get schoolPtaModeExamHint => '四瓶，限时 120 分钟，交卷后查看反馈';

  @override
  String get schoolPtaSet => '物质组';

  @override
  String get schoolPtaRandomSet => '随机组';

  @override
  String get schoolPtaRandomSetHint => '四种可以区分的随机物质';

  @override
  String get schoolPtaStart => '开始实验';

  @override
  String get schoolPtaAdvancedSettings => '高级设置';

  @override
  String get schoolPtaJar => '样品瓶';

  @override
  String get schoolPtaCandidates => '它是以下之一';

  @override
  String get schoolPtaInspect => '观察';

  @override
  String get schoolPtaFlame => '焰色反应';

  @override
  String schoolPtaTube(int n) {
    return '试管 $n';
  }

  @override
  String get schoolPtaSample => '加入样品';

  @override
  String get schoolPtaWater => '水';

  @override
  String get schoolPtaHeat => '加热';

  @override
  String get schoolPtaPaper => 'pH 试纸';

  @override
  String get schoolPtaRinse => '冲洗';

  @override
  String get schoolPtaGasTests => '气体检验';

  @override
  String get schoolPtaLimewater => '石灰水';

  @override
  String get schoolPtaLitmus => '湿润红色石蕊试纸';

  @override
  String get schoolPtaGlowingSplint => '带火星的木条';

  @override
  String get schoolPtaBurningSplint => '燃着的木条';

  @override
  String get schoolPtaReagents => '试剂';

  @override
  String get schoolPtaMetals => '金属';

  @override
  String get schoolPtaDrops => '几滴';

  @override
  String get schoolPtaExcess => '过量';

  @override
  String get schoolPtaLog => '实验记录';

  @override
  String get schoolPtaLogEmpty => '你的观察结果会显示在这里。';

  @override
  String get schoolPtaBinas => 'Binas';

  @override
  String get schoolPtaBinasNote => '用于练习的数据摘要。考试时请使用你自己的 Binas。';

  @override
  String get schoolPtaHandIn => '提交答案';

  @override
  String schoolPtaMinutes(int used, int total) {
    return '$used / $total 分钟';
  }

  @override
  String get schoolPtaTimeUp => '时间到。请交卷。';

  @override
  String get schoolPtaChooseTitle => '瓶子里是哪种物质？';

  @override
  String get schoolPtaConfirm => '提交';

  @override
  String get schoolPtaCorrect => '正确！';

  @override
  String get schoolPtaWrong => '不太对';

  @override
  String schoolPtaItWas(String name) {
    return '正确的物质是 $name。';
  }

  @override
  String schoolPtaYouChose(String name) {
    return '你选择了 $name。';
  }

  @override
  String schoolPtaStats(int actions, int minutes) {
    return '$actions 个操作 · $minutes 分钟';
  }

  @override
  String get schoolPtaExpected => '每种物质会出现的现象';

  @override
  String get schoolPtaExpectedHint => '标出的实验会让不同候选物质出现不同的现象。';

  @override
  String get schoolPtaTest => '试验';

  @override
  String get schoolPtaReactions => '你的实验中的反应';

  @override
  String get schoolPtaNoReactions => '你的试验中没有发生反应。';

  @override
  String get schoolPtaNewPractical => '新实验';

  @override
  String get schoolPtaSameSet => '再来一次同一组';

  @override
  String get schoolPtaQuit => '停止';

  @override
  String get schoolPtaQuitConfirm => '结束本次实验？作答记录和观察结果将丢失。';

  @override
  String get schoolPtaWorksheet => '实验记录表';

  @override
  String get schoolPtaFormulaHint =>
      '写出每种候选物质的化学式和物态符号。配平反应方程式，遇到氧化还原反应时先写出半反应式。';

  @override
  String get schoolPtaAddStep => '添加实验';

  @override
  String get schoolPtaRemoveStep => '删除实验';

  @override
  String get schoolPtaAction => '实验操作';

  @override
  String get schoolPtaPrediction => '预测每种候选物质的现象';

  @override
  String get schoolPtaObservation => '观察结果';

  @override
  String get schoolPtaDeduction => '你排除或确认了什么？';

  @override
  String get schoolPtaEquation => '化学反应方程式';

  @override
  String get schoolPtaConclusion => '用观察结果说明你的结论。';

  @override
  String get schoolPtaConfirmTest => '验证实验（如适用）';

  @override
  String get schoolPtaNoAnswer => '未作答';

  @override
  String get schoolPtaCorrectJars => '正确鉴别的样品瓶';

  @override
  String get schoolPtaAnswered => '已给出最终答案的样品瓶';

  @override
  String get schoolPtaHandInPrompt => '交卷并查看结果？';

  @override
  String get schoolPtaRedoxOnly => '本题只用氧化还原反应来支持结论。';

  @override
  String get schoolPtaIodinePaper => '蘸有碘溶液的滤纸';

  @override
  String get schoolPtaTimeLeft => '剩余时间';

  @override
  String get schoolPracticeTestSaveTitle => '将练习测验保存为 PDF';

  @override
  String get schoolPdfSaveUnsupported => '此设备不支持保存 PDF。';

  @override
  String get schoolPriorityLow => '低';

  @override
  String get schoolPriorityMedium => '中';

  @override
  String get schoolPriorityHigh => '高';

  @override
  String get schoolPriority => '优先级';

  @override
  String get schoolAssignmentsShowCompleted => '显示已完成';

  @override
  String get schoolAssignmentsAdd => '添加作业';

  @override
  String get schoolAssignmentsEdit => '编辑作业';

  @override
  String get schoolAssignmentsEmpty => '没有作业';

  @override
  String get schoolAssignmentsEmptySub => '添加家庭作业或要跟踪的作业，即可在此查看。';

  @override
  String schoolAssignmentDue(String date) {
    return '截止 $date';
  }

  @override
  String get schoolSubject => '科目';

  @override
  String get schoolSubjectOptional => '科目（可选）';

  @override
  String get schoolCitationsNew => '新建引用';

  @override
  String get schoolCitationStyle => '格式';

  @override
  String get schoolCitationSourceType => '来源类型';

  @override
  String get schoolCitationAuthor => '作者（姓, 名）';

  @override
  String get schoolCitationYear => '年份';

  @override
  String get schoolCitationPublisher => '出版社';

  @override
  String get schoolCitationContainer => '网站 / 期刊名称';

  @override
  String get schoolCitationVolume => '卷';

  @override
  String get schoolCitationIssue => '期';

  @override
  String get schoolCitationPages => '页码';

  @override
  String get schoolCitationCity => '城市';

  @override
  String get schoolCitationAccessDate => '访问日期';

  @override
  String get schoolCitationPreviewEmpty => '预览将显示在此处。';

  @override
  String get schoolCitationSave => '保存引用';

  @override
  String get schoolCitationsEmpty => '还没有保存的引用';

  @override
  String get schoolSubjects => '科目';

  @override
  String get schoolStatDueThisWeek => '本周截止';

  @override
  String get schoolStatOverdue => '逾期';

  @override
  String get schoolAddSubject => '添加科目';

  @override
  String get schoolDashboardNoSubjects => '还没有科目。添加一个即可开始。';

  @override
  String get schoolDashboardNoClasses => '今天没有安排课程。';

  @override
  String get schoolDashboardDueSoon => '即将截止';

  @override
  String get schoolDashboardNothingDueSoon => '未来 7 天没有需要提交的内容。';

  @override
  String get schoolClassFallback => '课程';

  @override
  String get schoolFormulasSearchHint => '搜索公式';

  @override
  String get schoolFormulasAdd => '添加公式';

  @override
  String get schoolFormulasEdit => '编辑公式';

  @override
  String get schoolFormulasEmpty => '还没有公式';

  @override
  String get schoolFormulasEmptySub => '添加你自己的公式，建立个人参考资料库。';

  @override
  String get schoolFormulaExpression => '表达式';

  @override
  String get schoolFormulaDescriptionOptional => '描述（可选）';

  @override
  String get schoolDeckNameHint => '新卡组名称';

  @override
  String get schoolFlashcardsCreateDeck => '创建卡组';

  @override
  String get schoolFlashcardsNoDecks => '还没有卡组';

  @override
  String get schoolFlashcardsNoDecksSub => '创建卡组后添加卡片即可开始学习。';

  @override
  String schoolFlashcardsCardCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 张卡片',
    );
    return '$_temp0';
  }

  @override
  String schoolFlashcardsDueNow(int count) {
    return '$count 张待复习';
  }

  @override
  String schoolFlashcardsDeckSummary(int total, int due) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: '$total 张卡片',
    );
    return '$_temp0 · $due 张待复习';
  }

  @override
  String get schoolFlashcardsAddCard => '添加卡片';

  @override
  String get schoolFlashcardsEditCard => '编辑卡片';

  @override
  String get schoolFlashcardsStudyNow => '立即学习';

  @override
  String get schoolFlashcardsNoCards => '此卡组中没有卡片';

  @override
  String get schoolFlashcardsNoCardsSub => '添加一张正反面卡片即可开始复习。';

  @override
  String schoolFlashcardsReviewStats(
    int reviews,
    int accuracy,
    String seconds,
  ) {
    String _temp0 = intl.Intl.pluralLogic(
      reviews,
      locale: localeName,
      other: '复习 $reviews 次',
    );
    return '$_temp0 · 正确率 $accuracy% · 平均 $seconds 秒';
  }

  @override
  String get schoolCardFront => '正面';

  @override
  String get schoolCardBack => '背面';

  @override
  String schoolFlashcardsCardOf(int current, int total) {
    return '第 $current / $total 张卡片';
  }

  @override
  String get schoolFlashcardsTypeAnswer => '输入你的答案';

  @override
  String get schoolFlashcardsCorrect => '正确';

  @override
  String get schoolFlashcardsNotQuite => '不完全正确';

  @override
  String schoolFlashcardsAnswer(String back) {
    return '答案：$back';
  }

  @override
  String get schoolFlashcardsCheckAnswer => '检查答案';

  @override
  String get schoolGpaGradeCalculator => '成绩计算器';

  @override
  String get schoolGpaOverallGpa => '总体 GPA';

  @override
  String get schoolGpaOverallGrade => '总体成绩';

  @override
  String get schoolGpaAddRecord => '添加记录';

  @override
  String get schoolGpaAddRecordTitle => '添加 GPA 记录';

  @override
  String get schoolGpaTrend => '趋势';

  @override
  String get schoolGpaNoRecords => '还没有 GPA 记录';

  @override
  String get schoolGpaNoRecordsSub => '记录一个已结束学期的成绩，即可开始追踪 GPA。';

  @override
  String schoolGpaRecordAmerican(String term, String credits, String points) {
    return '$term · $credits 学分 · $points 分';
  }

  @override
  String schoolGpaRecordDutch(String term, String credits, String points) {
    return '$term · $credits 学分 · $points';
  }

  @override
  String get schoolGpaCreditHours => '学分';

  @override
  String get schoolGpaTermLabel => '学期（例如 2026 年秋季）';

  @override
  String get schoolGpaFinalPercentage => '最终百分比成绩';

  @override
  String get schoolGpaFinalGrade => '最终成绩（1-10）';

  @override
  String schoolGpaPointsHelper(String points) {
    return '= $points GPA 分';
  }

  @override
  String get schoolGradeNoSubjects => '还没有科目';

  @override
  String get schoolGradeNoSubjectsSub => '添加一个科目，即可开始设置其成绩组成的权重。';

  @override
  String get schoolGradeAddComponent => '添加成绩项目';

  @override
  String get schoolGradeEditComponent => '编辑成绩项目';

  @override
  String get schoolGradeCurrent => '当前成绩';

  @override
  String get schoolGradeTarget => '目标成绩 %';

  @override
  String schoolGradeWeightGraded(String percent) {
    return '已评分占比 $percent%';
  }

  @override
  String get schoolGradeAddUngraded => '添加未评分项目以进行预测';

  @override
  String schoolGradeNeeded(String percent) {
    return '其余部分需要 $percent%';
  }

  @override
  String get schoolGradeNoComponents => '还没有成绩项目';

  @override
  String get schoolGradeNoComponentsSub => '添加带权重的项目，例如“期中”或“期末”。';

  @override
  String schoolGradeComponentScored(
    String weight,
    String earned,
    String total,
  ) {
    return '权重 $weight% · $earned/$total';
  }

  @override
  String schoolGradeComponentUngraded(String weight) {
    return '权重 $weight% · 尚未评分';
  }

  @override
  String get schoolGradeNameLabel => '名称（例如期中）';

  @override
  String get schoolGradeWeightLabel => '权重（%）';

  @override
  String get schoolGradeScoreEarned => '得分（可选）';

  @override
  String get schoolGradeOutOf => '满分';

  @override
  String get schoolSubjectAddTitle => '添加科目';

  @override
  String get schoolSubjectEditTitle => '编辑科目';

  @override
  String get schoolSubjectCreditHours => '学分';

  @override
  String get schoolSubjectGroupOther => '其他科目 · 额外练习';

  @override
  String get schoolTimetableWeeklySchedule => '每周课表';

  @override
  String get schoolTimetableAddClass => '添加课程';

  @override
  String get schoolTimetableNoClasses => '没有安排课程';

  @override
  String get schoolTimetableAddSubjectFirst => '请先添加科目，然后再添加它的上课时间。';

  @override
  String get schoolTimetableTapAddClass => '点击“添加课程”来创建你的每周课表。';

  @override
  String get schoolTimetableClass => '课程';

  @override
  String get schoolTimetableSubject => '科目';

  @override
  String get schoolTimetableDay => '星期';

  @override
  String schoolTimetableStart(String time) {
    return '开始：$time';
  }

  @override
  String schoolTimetableEnd(String time) {
    return '结束：$time';
  }

  @override
  String get schoolTimetableLocation => '地点（可选）';

  @override
  String get schoolTimetableInstructor => '教师（可选）';

  @override
  String get schoolStudyTimeBySubject => '各科目学习时间';

  @override
  String get schoolStudyNoSessionsLogged => '还没有记录任何学习时段。';

  @override
  String get schoolStudyRecentSessions => '最近的学习';

  @override
  String get schoolStudyNoCompletedSessions => '没有已完成的学习时段';

  @override
  String get schoolStudyNoSubject => '无科目';

  @override
  String schoolStudySessionMeta(String date, int minutes) {
    return '$date · $minutes 分钟';
  }

  @override
  String get schoolStudyStartStudying => '开始学习';

  @override
  String get schoolStudySubjectOptional => '科目（可选）';

  @override
  String get schoolStudyStartTimer => '开始计时';

  @override
  String get schoolStudyStudying => '学习中';

  @override
  String get schoolPdfDefaultTitle => '八年级练习测试';

  @override
  String get schoolPdfPickOneSubject => '请至少选择一个科目。';

  @override
  String schoolPdfCountRange(String name, int max) {
    return '为 $name 选择 1 到 $max 题。';
  }

  @override
  String schoolPdfMaxQuestions(int max) {
    return '每个 PDF 最多选择 $max 题。';
  }

  @override
  String get schoolPdfSaveCancelled => '已取消保存。';

  @override
  String schoolPdfSaved(String path) {
    return 'PDF 已保存：$path';
  }

  @override
  String get schoolPdfSaveFailed => '无法保存 PDF，请重试。';

  @override
  String get schoolPdfAsPdf => 'PDF 格式的练习测试';

  @override
  String get schoolPdfTitle => '组建你的练习测试';

  @override
  String get schoolPdfIntro => '选择一个或多个科目。PDF 将包含不重复的新题目选择，采用 A4 格式。';

  @override
  String get schoolPdfSectionLayout => '标题与排版';

  @override
  String get schoolPdfTitleField => 'PDF 上的标题';

  @override
  String get schoolPdfSpreadTotal => '按总数分配';

  @override
  String get schoolPdfCountPerSubject => '每科题数';

  @override
  String get schoolPdfTotalQuestions => '题目总数';

  @override
  String schoolPdfTotalHint(int max) {
    return '最多 $max 题；尽量平均分配。';
  }

  @override
  String get schoolPdfGroupDoorstroom => 'Doorstroomtoets（升学测验）';

  @override
  String get schoolPdfOrder => '顺序';

  @override
  String get schoolPdfOrderPerSubject => '按科目';

  @override
  String get schoolPdfOrderMixed => '混合';

  @override
  String get schoolPdfOrderHelp =>
      '共用同一段阅读材料的题目会保持在一起。选择“按科目”时，每个后续科目都从新的一页开始。';

  @override
  String get schoolPdfExtraWritingSpace => '额外书写空间';

  @override
  String get schoolPdfAddAnswerSheet => '添加答题卡';

  @override
  String get schoolPdfAnswerSheetHelp => '从题目之后的新一页开始。';

  @override
  String get schoolPdfExplanations => '答案解析';

  @override
  String schoolPdfSummary(int total, int subjects, String order) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: '$total 题',
    );
    String _temp1 = intl.Intl.pluralLogic(
      subjects,
      locale: localeName,
      other: '$subjects 个科目',
    );
    return '$_temp0 · $_temp1 · $order';
  }

  @override
  String get schoolPdfMaking => '正在生成 PDF…';

  @override
  String get schoolPdfMakeAndSave => '生成并保存 PDF';

  @override
  String schoolPdfAvailable(int count) {
    return '可用 $count 题';
  }

  @override
  String schoolPdfAvailableInPdf(int count, int inPdf) {
    return '可用 $count 题 · PDF 中 $inPdf 题';
  }

  @override
  String schoolPdfCountLabel(String name) {
    return '$name 的题数';
  }

  @override
  String get schoolTestsTitle => '练习测试';

  @override
  String schoolTestsIntro(String level, int total) {
    return '$level。这些是我们自己编写的练习题，题型与 IEP 相同，但并非官方 IEP 考试。doorstroomtoets（升学测验）练习数学、阅读和语言；其他科目为额外练习。练习分数不构成考试建议，也不代表水平判定。题库中共有 $total 道题。';
  }

  @override
  String get schoolTestsChooseSubject => '选择科目';

  @override
  String get schoolTestsGroupPractice => 'IEP 练习';

  @override
  String get schoolTestsHowMany => '题目数量？';

  @override
  String schoolQuestionCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 道题',
    );
    return '$_temp0';
  }

  @override
  String get schoolTestsWhatYouGet => '你将获得';

  @override
  String get schoolTestsWhatYouGetBody =>
      '题目会平均分配到各个主题，让你练习不同的能力。请仔细阅读每道题的要求：有时选择答案，有时填写内容。只有批改之后才能看到解析。';

  @override
  String get schoolTestsChooseFirst => '请先选择科目';

  @override
  String schoolTestsStartTest(String subject) {
    return '开始测试：$subject';
  }

  @override
  String get schoolTestsPdfBannerSub => '用你选择的科目和题数制作可打印的测试。';

  @override
  String schoolTestsSubjectMeta(int questions, int topics) {
    String _temp0 = intl.Intl.pluralLogic(
      questions,
      locale: localeName,
      other: '$questions 道题',
    );
    String _temp1 = intl.Intl.pluralLogic(
      topics,
      locale: localeName,
      other: '$topics 个主题',
    );
    return '$_temp0 · $_temp1';
  }

  @override
  String schoolTestsProgress(int number, int total, int answered) {
    return '第 $number / $total 题 · 已作答 $answered 题';
  }

  @override
  String get schoolTestsYourAnswer => '你的答案';

  @override
  String get schoolTestsHelperNumber => '只需输入数字，小数请用逗号。';

  @override
  String get schoolTestsHelperWord => '只需输入所要求的单词或缺失的字母。';

  @override
  String get schoolTestsCheck => '批改';

  @override
  String get schoolTestsCheckNow => '立即批改';

  @override
  String schoolTestsCorrectOf(int correct, int total) {
    return '答对 $correct / $total 题';
  }

  @override
  String schoolTestsResultMeta(
    String subject,
    String duration,
    String perQuestion,
    int skipped,
  ) {
    String _temp0 = intl.Intl.pluralLogic(
      skipped,
      locale: localeName,
      other: ' · 跳过 $skipped 题',
      zero: '',
    );
    return '$subject · $duration · 每题 $perQuestion$_temp0';
  }

  @override
  String get schoolTestsPerTopic => '按主题';

  @override
  String get schoolTestsNewTest => '新测试';

  @override
  String get schoolTestsOtherSubject => '其他科目';

  @override
  String get schoolTestsAnswers => '答案';

  @override
  String get schoolTestsOnlyMistakes => '只看错题';

  @override
  String get schoolTestsAllQuestions => '全部题目';

  @override
  String get schoolTestsAllCorrect => '全部答对';

  @override
  String get schoolTestsNoMistakes => '没有需要回顾的错题。';

  @override
  String get schoolTestsSkippedThis => '你跳过了这道题。';

  @override
  String get schoolTestsAnsweredCorrectly => '回答正确。';

  @override
  String schoolTestsYourAnswerValue(String answer) {
    return '你的答案：$answer';
  }

  @override
  String schoolTestsCorrectAnswerValue(String answer) {
    return '正确答案：$answer';
  }

  @override
  String schoolTestsQuestionNumber(int number) {
    return '第 $number 题';
  }

  @override
  String schoolTestsDurationSec(int seconds) {
    return '$seconds 秒';
  }

  @override
  String schoolTestsDurationMinSec(int minutes, int seconds) {
    return '$minutes 分 $seconds 秒';
  }

  @override
  String get secureChatNotReady => '聊天加密尚未就绪。';

  @override
  String get secureChatPeerNoKey => '对方尚未设置聊天加密，请稍后再试。';

  @override
  String get secureChatNotSignedIn => '未登录。';

  @override
  String get secureChatIdentityLoadFailed => '无法加载聊天身份。请恢复原始身份。';

  @override
  String secureChatServerError(int status) {
    return '服务器错误（$status）。';
  }

  @override
  String get secureChatTitle => '端到端加密聊天';

  @override
  String get secureChatPickOrInvite => '选择一个对话，或通过邮箱邀请新的联系人。';

  @override
  String get secureChatBack => '聊天';

  @override
  String get secureChatNeedsSyncTitle => '聊天需要同步';

  @override
  String get secureChatNeedsSyncBody =>
      '请在“设置 → 同步与账户”中登录，即可邀请他人并聊天。消息在本设备上进行端到端加密，服务器只转发密文。';

  @override
  String get secureChatHeading => '聊天';

  @override
  String get secureChatNewChat => '新建聊天';

  @override
  String get secureChatInviteSent => '邀请已发送。';

  @override
  String get secureChatNoChatsYet => '还没有聊天';

  @override
  String get secureChatNoChatsHint => '用邮箱邀请一位联系人，打个招呼吧。';

  @override
  String get secureChatWaitingForEncryption => '等待对方设置加密…';

  @override
  String get secureChatNoMessagesYet => '还没有消息';

  @override
  String get secureChatInvites => '邀请';

  @override
  String secureChatWantsToChat(String email) {
    return '$email 想和你聊天';
  }

  @override
  String get secureChatSayHello => '打个招呼吧';

  @override
  String get secureChatMessagesEncrypted => '这里的消息均为端到端加密。';

  @override
  String secureChatPeerNotReady(String email) {
    return '$email 还没有在任何设备上设置聊天加密，对方设置后你就可以给TA发消息了。';
  }

  @override
  String get secureChatMessageHint => '消息…';

  @override
  String secureChatKeyChangedBanner(String email) {
    return '$email 的安全密钥已更改。这可能是对方在新设备上设置了聊天，也可能是有人试图偷看。请先和对方核对安全码，再信任新密钥。';
  }

  @override
  String secureChatKeyChangedSendBlocked(String email) {
    return '$email 的安全密钥已更改。请核对安全码并信任新密钥后再发送。';
  }

  @override
  String get secureChatTrustNewKey => '信任新密钥';

  @override
  String get secureChatSafetyNumberTitle => '安全码';

  @override
  String secureChatSafetyNumberBody(String email) {
    return '请当面或通话时与 $email 核对这串数字。如果两台设备上完全相同，说明没有人在中间截取这段聊天。';
  }

  @override
  String get secureChatUnverifiedSender => '来自旧版 luma 的消息 — 发送者未验证';

  @override
  String get secureChatCouldNotDecrypt => '无法解密此消息。';

  @override
  String get secureChatEnterValidEmail => '请输入有效的电子邮件地址。';

  @override
  String get secureChatInviteTitle => '发起加密聊天';

  @override
  String get secureChatInviteBody =>
      '对方下次打开 Luma 时会在“聊天 → 邀请”中看到邀请。接受后，每条消息都会端到端加密，只有你们两人能读取。';

  @override
  String get secureChatSendInvite => '发送邀请';

  @override
  String get serverTycoonAchFirstGrand => '首个千元';

  @override
  String get serverTycoonAchFiveFigures => '五位数';

  @override
  String get serverTycoonAchSixFigures => '六位数';

  @override
  String get serverTycoonAchMillionaire => '数据中心百万富翁';

  @override
  String get serverTycoonAchTrustedHost => '可信主机';

  @override
  String get serverTycoonAchWellRegarded => '口碑良好';

  @override
  String get serverTycoonAchIndustryLeader => '行业领袖';

  @override
  String get serverTycoonAchPerfectReputation => '完美声誉';

  @override
  String get serverTycoonAchOneWeekIn => '运营一周';

  @override
  String get serverTycoonAchOneMonthIn => '运营一个月';

  @override
  String get serverTycoonAchCenturyClub => '百日俱乐部';

  @override
  String get serverTycoonAchOldGuard => '元老';

  @override
  String get serverTycoonAchGigabitPipe => '千兆管道';

  @override
  String get serverTycoonAchTenGigBackbone => '万兆骨干';

  @override
  String get serverTycoonAchFirstDeal => '首单';

  @override
  String get serverTycoonAchDealMaker => '交易达人';

  @override
  String get serverTycoonAchContractMachine => '合同机器';

  @override
  String get serverTycoonAchReliableHost => '可靠主机';

  @override
  String get serverTycoonAchRockSolid => '坚如磐石';

  @override
  String get serverTycoonAchGrowingFleet => '不断壮大的机群';

  @override
  String get serverTycoonAchScaledUp => '规模扩大';

  @override
  String get serverTycoonAchMegaFleet => '超级机群';

  @override
  String get serverTycoonAchContractLegend => '合同传奇';

  @override
  String get serverTycoonAchBandwidthKing => '带宽之王';

  @override
  String get serverTycoonAchUnbreakable => '坚不可摧';

  @override
  String get serverTycoonAchPrestigeMaster => '声望大师';

  @override
  String get serverTycoonAchTenMillion => '千万俱乐部';

  @override
  String serverTycoonAchEarnTotalDesc(String amount) {
    return '累计赚取 $amount。';
  }

  @override
  String serverTycoonAchReputationDesc(int count) {
    return '达到 $count 点声誉。';
  }

  @override
  String serverTycoonAchSurviveDaysDesc(int count) {
    return '经营存活 $count 天。';
  }

  @override
  String serverTycoonAchBandwidthDesc(String amount) {
    return '同时提供 $amount Mbps 带宽。';
  }

  @override
  String get serverTycoonAchFirstDealDesc => '完成你的第一份合同。';

  @override
  String serverTycoonAchContractsDesc(int count) {
    return '完成 $count 份合同。';
  }

  @override
  String serverTycoonAchUptimeDesc(int count) {
    return '连续 $count 天稳定运行，没有过载或合同违约。';
  }

  @override
  String serverTycoonAchRigsDesc(int count) {
    return '同时拥有 $count 台服务器。';
  }

  @override
  String get serverTycoonAchRebirthDesc => '首次重生。';

  @override
  String serverTycoonAchPrestigeDesc(int count) {
    return '达到声望等级 $count。';
  }

  @override
  String get serverTycoonBoostOverclockName => '超频';

  @override
  String get serverTycoonBoostOverclockDescription =>
      '让每台机架设备超出规格 25%。耗电增加 30%，发热也更高。';

  @override
  String get serverTycoonBoostMarketingPushName => '营销推广';

  @override
  String get serverTycoonBoostMarketingPushDescription =>
      '广告投放每天带来一份额外合同报价，并使合同报酬提高 15%。';

  @override
  String get serverTycoonBoostColdSnapName => '寒潮';

  @override
  String get serverTycoonBoostColdSnapDescription =>
      '租用的便携式冷水机提供多 20% 的散热余量，硬件也更稳定。';

  @override
  String get serverTycoonBoostSurgePricingName => '高峰加价';

  @override
  String get serverTycoonBoostSurgePricingDescription =>
      '连续两天收取高峰价：期间服务收入增加 35%。';

  @override
  String get serverTycoonCompanyBakeryBlurb => '一家家庭面包店，只想把菜单放到网上，又不希望网站崩溃。';

  @override
  String get serverTycoonCompanyPixelPalsBlurb =>
      '独立游戏工作室，需要为社区 Discord 托管机器人。';

  @override
  String get serverTycoonCompanyStreamForgeBlurb =>
      '一个直播主合作组，需要在播客之夜使用稳定可靠的语音服务器。';

  @override
  String get serverTycoonCompanyNimbusSoftBlurb =>
      '一家 SaaS 初创公司，将其预发布 API 环境外包给你。';

  @override
  String get serverTycoonCompanyDataVaultBlurb => '备份转售商，正在寻找便宜又可靠的云存储容量。';

  @override
  String get serverTycoonCompanyCraftedRealmsBlurb =>
      '一个 Minecraft 社区网络，出租多余的玩家名额。';

  @override
  String get serverTycoonCompanyQuantumQuarryBlurb =>
      '数据分析公司，希望使用托管数据库，而无需运维团队。';

  @override
  String get serverTycoonCompanyAegisSecureBlurb => '一家隐私公司，以自有品牌转售 VPN 节点。';

  @override
  String get serverTycoonCompanyGlobexMediaBlurb => '一家媒体集团，需要靠近观众的 CDN 边缘容量。';

  @override
  String get serverTycoonCompanyHeliosAiBlurb => '一家 AI 实验室在自有集群缺货期间租用推理算力。';

  @override
  String get serverTycoonCompanyOmniCorpBlurb => '大型企业巨头。要求苛刻，但支票总能兑现，从不跳票。';

  @override
  String get serverTycoonCompanyDockerHarborBlurb =>
      '一家原生容器初创公司，在建设自有集群期间需要编排算力。';

  @override
  String get serverTycoonCompanyCodeForgeDevOpsBlurb =>
      '一家开发工具公司，将其 CI/CD 构建集群和预发布 API 外包出去。';

  @override
  String get serverTycoonCompanyMegacastNetworkBlurb =>
      '一家播客网络，需要低延迟语音和流媒体中继容量用于现场活动。';

  @override
  String get serverTycoonCompanyStreamVerseBlurb =>
      '一个流媒体平台，需要边缘 CDN 容量和中继节点，以应对观众高峰。';

  @override
  String get serverTycoonCompanyNexusContainersBlurb =>
      '一家企业容器平台，同时租用编排算力和后端存储容量。';

  @override
  String get serverTycoonCompanyOmnibuildCollectiveBlurb =>
      '一个独立工作室联合体，需要 CI/CD 运行器、游戏服务器和监控服务。';

  @override
  String get serverTycoonCompanyTitanCloudBlurb =>
      '一家超大规模云服务商，在扩张期间出租容器、数据库和 AI 算力。';

  @override
  String get serverTycoonCoolerStockName => '原装 CPU 散热器';

  @override
  String get serverTycoonCoolerCustomLoopName => '定制水冷回路 - 双 480mm 散热排';

  @override
  String get serverTycoonCoolerRackAirHandlerName => '机架式精密空气处理机';

  @override
  String get serverTycoonCoolerActiveArrayName => '4U 主动散热器阵列';

  @override
  String get serverTycoonCoolerRearDoorName => '后门热交换器';

  @override
  String get serverTycoonCoolerImmersionName => '两相浸没式冷却槽';

  @override
  String get serverTycoonCoolerChillerName => '工业数据中心冷水机组';

  @override
  String get serverTycoonCoolerNoNameHeatsinkName => '无品牌铝制散热片';

  @override
  String get serverTycoonCoolerPassive1UName => '1U 被动散热片（配机箱风道）';

  @override
  String get serverTycoonCoolingTypeAir => '风冷';

  @override
  String get serverTycoonCoolingTypeCustomLoop => '定制水冷';

  @override
  String get serverTycoonCoolingTypeIndustrial => '工业级';

  @override
  String get serverTycoonIncidentDdosName => 'DDoS 攻击';

  @override
  String get serverTycoonIncidentDdosDescription => '大量垃圾流量正在占满这台路由器的带宽。';

  @override
  String get serverTycoonIncidentDdosAction => '缓解';

  @override
  String get serverTycoonIncidentOverheatName => '过热飙升';

  @override
  String get serverTycoonIncidentOverheatDescription => '突然的温度飙升正在降低这台机器的性能。';

  @override
  String get serverTycoonIncidentOverheatAction => '紧急降温';

  @override
  String get serverTycoonIncidentDriveName => '硬盘故障';

  @override
  String get serverTycoonIncidentDriveDescription =>
      '这台机器的一块硬盘刚刚损坏。更换硬盘即可恢复完整服务。';

  @override
  String get serverTycoonIncidentDriveAction => '更换硬盘';

  @override
  String get serverTycoonIncidentLeakName => '冷却液泄漏';

  @override
  String get serverTycoonIncidentLeakDescription => '这台机器的水冷回路正在漏水，导致散热能力下降。';

  @override
  String get serverTycoonIncidentLeakAction => '修复';

  @override
  String get serverTycoonIncidentViralName => '爆红需求激增';

  @override
  String get serverTycoonIncidentViralDescription =>
      '你的一项服务刚刚爆红！当天剩余时间内获得额外收入。';

  @override
  String get serverTycoonIncidentViralAction => '太棒了！';

  @override
  String serverTycoonPlanHome(String speed) {
    return '家庭宽带 - $speed';
  }

  @override
  String serverTycoonPlanBusiness(String speed) {
    return '商业光纤 - $speed';
  }

  @override
  String serverTycoonPlanDedicated(String speed) {
    return '专线光纤 - $speed';
  }

  @override
  String serverTycoonPlanColocation(String speed) {
    return '托管机房上行链路 - $speed';
  }

  @override
  String get serverTycoonLicenseGameHosting => '游戏托管许可证';

  @override
  String get serverTycoonLicenseGameHostingDesc =>
      '合法地为付费客户托管 Minecraft 及其他游戏服务器。';

  @override
  String get serverTycoonLicenseCloudStorage => '云存储许可证';

  @override
  String get serverTycoonLicenseCloudStorageDesc => '提供付费的个人云存储和文件托管服务。';

  @override
  String get serverTycoonLicenseVpnHosting => 'VPN 托管许可证';

  @override
  String get serverTycoonLicenseVpnHostingDesc => '为客户运营 VPN 终端服务。';

  @override
  String get serverTycoonLicenseCdnHosting => 'CDN 托管许可证';

  @override
  String get serverTycoonLicenseCdnHostingDesc => '运行 CDN 边缘缓存节点以承载网站流量。';

  @override
  String get serverTycoonLicenseEmailHosting => '电子邮件托管许可证';

  @override
  String get serverTycoonLicenseEmailHostingDesc => '托管企业邮箱域名和邮箱。';

  @override
  String get serverTycoonLicenseDatabaseHosting => '数据库托管许可证';

  @override
  String get serverTycoonLicenseDatabaseHostingDesc => '向客户提供托管数据库实例。';

  @override
  String get serverTycoonLicenseAiHosting => 'AI 托管许可证';

  @override
  String get serverTycoonLicenseAiHostingDesc => '以付费服务的形式运行 AI 推理任务。';

  @override
  String get serverTycoonLicenseEnterpriseHosting => '企业级托管许可证';

  @override
  String get serverTycoonLicenseEnterpriseHostingDesc => '获得企业和政府合同的资质。';

  @override
  String get serverTycoonLicenseContainerHosting => '容器托管许可证';

  @override
  String get serverTycoonLicenseContainerHostingDesc =>
      '合法地为客户运营 Docker/Kubernetes 容器编排平台。';

  @override
  String get serverTycoonLicenseStreamingHosting => '流媒体托管许可证';

  @override
  String get serverTycoonLicenseStreamingHostingDesc => '为内容创作者运行视频流中继和转码基础设施。';

  @override
  String get serverTycoonMissionProfitableDay => '步入盈利';

  @override
  String get serverTycoonMissionProfitableDayDesc => '今天实现净利润。';

  @override
  String get serverTycoonMissionBigDay => '发薪日';

  @override
  String get serverTycoonMissionBigDayDesc => '单日实现可观的净利润。';

  @override
  String get serverTycoonMissionExpandServices => '全面启动';

  @override
  String get serverTycoonMissionExpandServicesDesc => '今天安装 2 项新服务。';

  @override
  String get serverTycoonMissionGoShopping => '采购跑腿';

  @override
  String get serverTycoonMissionGoShoppingDesc => '今天购买 3 个组件。';

  @override
  String get serverTycoonMissionCloseAContract => '交付完成';

  @override
  String get serverTycoonMissionCloseAContractDesc => '今天完成一份企业合同。';

  @override
  String get serverTycoonMissionFirefighter => '救火队员';

  @override
  String get serverTycoonMissionFirefighterDesc => '今天解决 2 起事件。';

  @override
  String get serverTycoonMissionLabWork => '实验室工作';

  @override
  String get serverTycoonMissionLabWorkDesc => '今天完成一个研究项目。';

  @override
  String get serverTycoonMissionPushTraffic => '流量激增';

  @override
  String get serverTycoonMissionPushTrafficDesc => '今天持续承载高流量负载。';

  @override
  String get serverTycoonMissionCleanRun => '平稳运行';

  @override
  String get serverTycoonMissionCleanRunDesc => '全天没有任何过载。';

  @override
  String get serverTycoonNicRealtekOnboard => 'Realtek 千兆以太网（板载）';

  @override
  String get serverTycoonNicGenericOnboard => '通用快速以太网（板载）';

  @override
  String get serverTycoonPsuRedundant2000 => '冗余服务器电源 2000W（双路）';

  @override
  String get serverTycoonPsuRedundant3000Titanium => '冗余服务器电源 3000W 钛金（双路）';

  @override
  String get serverTycoonPsuHyperscale5000 => '超大规模机架总线电源 5000W（N+1）';

  @override
  String get serverTycoonPsuGeneric300 => '通用 OEM 300W';

  @override
  String get serverTycoonPsuRedundant1200 => '冗余服务器电源 1200W（双路）';

  @override
  String get serverTycoonRamGenericDdr3Gb8 => '通用 DDR3 8GB 1600MHz';

  @override
  String get serverTycoonRamGenericDdr3Gb4 => '通用 DDR3 4GB 1333MHz';

  @override
  String get serverTycoonResearchBranchLab => '研发实验室';

  @override
  String get serverTycoonResearchBranchCompute => '计算';

  @override
  String get serverTycoonResearchBranchStorage => '存储与数据';

  @override
  String get serverTycoonResearchBranchNetworking => '网络';

  @override
  String get serverTycoonResearchBranchPower => '供电与散热';

  @override
  String get serverTycoonResearchBranchBusiness => '业务';

  @override
  String get serverTycoonResearchHomeLab => '家庭实验室';

  @override
  String get serverTycoonResearchHomeLabDesc => '办公室里专门用于测试的一角。每天增加 1.0 研究点。';

  @override
  String get serverTycoonResearchResearchWing => '研究大楼';

  @override
  String get serverTycoonResearchResearchWingDesc =>
      '配备实验台设备的正式实验室空间。每天增加 2.5 研究点，并增加一个队列槽位。';

  @override
  String get serverTycoonResearchRndDivision => '研发部门';

  @override
  String get serverTycoonResearchRndDivisionDesc =>
      '配备专职人员的研发部门。每天增加 6.0 研究点，并增加第三个队列槽位。';

  @override
  String get serverTycoonResearchAutomatedTelemetry => '自动遥测';

  @override
  String get serverTycoonResearchAutomatedTelemetryDesc =>
      '机架会自行上报性能数据，因此应用关闭时机群仍会继续赚钱。离线收益增加 15%。';

  @override
  String get serverTycoonResearchLightsOutOperations => '无人值守运营';

  @override
  String get serverTycoonResearchLightsOutOperationsDesc =>
      '机房整夜无人值守运行。离线收益再增加 20%。';

  @override
  String get serverTycoonResearchContinuousOptimization => '持续优化';

  @override
  String get serverTycoonResearchContinuousOptimizationDesc =>
      '一项持续进行的渐进式调优计划。每一级为所有服务收入增加 2%，且级数没有上限。';

  @override
  String get serverTycoonResearchKernelTuning => '内核调优';

  @override
  String get serverTycoonResearchKernelTuningDesc =>
      '调度器和中断（IRQ）调优可使每个 CPU 多产出 8% 的有效工作。';

  @override
  String get serverTycoonResearchHypervisorOptimization => 'Hypervisor 优化';

  @override
  String get serverTycoonResearchHypervisorOptimizationDesc =>
      '半虚拟化驱动和 CPU 绑定可减少虚拟化开销，再释放 12% 的 CPU 算力。';

  @override
  String get serverTycoonResearchOverclockProfiles => '超频配置';

  @override
  String get serverTycoonResearchOverclockProfilesDesc =>
      '为每颗芯片单独调校的频率可增加 15% 的 CPU 算力，但散热余量减少 10%。';

  @override
  String get serverTycoonResearchSiliconBinning => '芯片分级筛选';

  @override
  String get serverTycoonResearchSiliconBinningDesc =>
      '精心挑选的芯片运行更凉爽、更快速：CPU 算力增加 18%，散热余量增加 10%。';

  @override
  String get serverTycoonResearchBlockDedup => '块级去重';

  @override
  String get serverTycoonResearchBlockDedupDesc =>
      '相同的数据块只存储一次，使每项服务所需的存储减少 10%。';

  @override
  String get serverTycoonResearchCompressionI => '在线压缩';

  @override
  String get serverTycoonResearchCompressionIDesc =>
      '在写入磁盘前压缩数据，再减少 12% 的存储需求。';

  @override
  String get serverTycoonResearchCompressionIi => '自适应压缩';

  @override
  String get serverTycoonResearchCompressionIiDesc =>
      '针对不同工作负载的压缩算法可再减少 15% 的存储需求。';

  @override
  String get serverTycoonResearchTieredCaching => '分层缓存';

  @override
  String get serverTycoonResearchTieredCachingDesc =>
      '热数据由内存和 NVMe 提供服务，客户满意度提升 5%。';

  @override
  String get serverTycoonResearchMeshNetworking => '网状组网';

  @override
  String get serverTycoonResearchMeshNetworkingDesc =>
      '学习运行第二台路由器，使机架可分布在不同的 ISP 连接上。';

  @override
  String get serverTycoonResearchPacketShaping => '数据包整形';

  @override
  String get serverTycoonResearchPacketShapingDesc =>
      '更智能的排队机制可减少每项服务消耗的带宽 10%。';

  @override
  String get serverTycoonResearchBackboneRouting => '骨干网路由';

  @override
  String get serverTycoonResearchBackboneRoutingDesc => '高级路由表支持网络中的第三台路由器。';

  @override
  String get serverTycoonResearchQosPrioritization => 'QoS 优先级';

  @override
  String get serverTycoonResearchQosPrioritizationDesc =>
      '对延迟敏感的流量优先处理，客户满意度提升 4%。';

  @override
  String get serverTycoonResearchFiberBackhaul => '光纤回传';

  @override
  String get serverTycoonResearchFiberBackhaulDesc => '专用回传链路可让你总共运营最多五台路由器。';

  @override
  String get serverTycoonResearchAnycastEdge => 'Anycast 边缘节点';

  @override
  String get serverTycoonResearchAnycastEdgeDesc =>
      '流量会到达最近的边缘节点，再减少 15% 的带宽需求。';

  @override
  String get serverTycoonResearchHyperscaleNetworking => '超大规模网络';

  @override
  String get serverTycoonResearchHyperscaleNetworkingDesc =>
      '软件定义网络让你总共运营最多八台路由器。';

  @override
  String get serverTycoonResearchPowerTuning => '功耗调优';

  @override
  String get serverTycoonResearchPowerTuningDesc =>
      '降压运行和更智能的风扇曲线可使你的电费降低 10%。';

  @override
  String get serverTycoonResearchLiquidCoolingI => '液冷研究';

  @override
  String get serverTycoonResearchLiquidCoolingIDesc =>
      '自研冷却回路为每台机架增加 12% 的散热余量。';

  @override
  String get serverTycoonResearchSmartPdu => '智能配电';

  @override
  String get serverTycoonResearchSmartPduDesc => '机架级 PDU 可再降低 15% 的电费。';

  @override
  String get serverTycoonResearchLiquidCoolingIi => '直接芯片冷却';

  @override
  String get serverTycoonResearchLiquidCoolingIiDesc =>
      '直接贴装在芯片上的冷板再增加 15% 的散热余量。';

  @override
  String get serverTycoonResearchRenewableEnergy => '可再生能源合同';

  @override
  String get serverTycoonResearchRenewableEnergyDesc =>
      '太阳能和风能购电协议可再降低 15% 的电费。';

  @override
  String get serverTycoonResearchImmersionCooling => '浸没式冷却';

  @override
  String get serverTycoonResearchImmersionCoolingDesc =>
      '整机浸入绝缘液体中：散热余量增加 25%，温度也更加稳定。';

  @override
  String get serverTycoonResearchWasteHeatRecovery => '余热回收';

  @override
  String get serverTycoonResearchWasteHeatRecoveryDesc =>
      '将排出的热量出售给区域供热网络，再降低 12% 的电费。';

  @override
  String get serverTycoonResearchBulkPurchasing => '批量采购';

  @override
  String get serverTycoonResearchBulkPurchasingDesc => '供应商协议使每台新机架的价格降低 20%。';

  @override
  String get serverTycoonResearchSalesTeam => '销售团队';

  @override
  String get serverTycoonResearchSalesTeamDesc => '一名兼职销售代表让你可以同时处理多一份企业合同。';

  @override
  String get serverTycoonResearchRunbookAutomation => '运行手册自动化';

  @override
  String get serverTycoonResearchRunbookAutomationDesc =>
      '有据可查的自动化响应机制，让到达你面前的事件减少 20%。';

  @override
  String get serverTycoonResearchSupplyChainOptimization => '供应链优化';

  @override
  String get serverTycoonResearchSupplyChainOptimizationDesc =>
      '精简的采购流程使每台新机架再降低 15% 的价格。';

  @override
  String get serverTycoonResearchAccountManagers => '客户经理';

  @override
  String get serverTycoonResearchAccountManagersDesc => '专属客户经理可同时负责两份额外的合同。';

  @override
  String get serverTycoonResearchReputationManagement => '声誉管理';

  @override
  String get serverTycoonResearchReputationManagementDesc =>
      '公开的状态页面和主动沟通可使客户满意度提升 4%。';

  @override
  String get serverTycoonResearchPremiumSlas => '高级 SLA';

  @override
  String get serverTycoonResearchPremiumSlasDesc =>
      '客户愿意为之付费的可用性保障等级：每项服务的收入增加 8%。';

  @override
  String get serverTycoonResearchEnterpriseSales => '企业销售部门';

  @override
  String get serverTycoonResearchEnterpriseSalesDesc =>
      '专门的企业销售团队让你可同时管理多一份合同。';

  @override
  String get serverTycoonResearchAutoRenewal => '自动续约合同';

  @override
  String get serverTycoonResearchAutoRenewalDesc => '客户默认自动续约，所有服务收入增加 12%。';

  @override
  String get serverTycoonServiceDiscordBotName => 'Discord 机器人';

  @override
  String get serverTycoonServiceDiscordBotDesc =>
      '面向 Discord 社区的轻量级机器人。几乎不占用 CPU 或带宽。';

  @override
  String get serverTycoonServiceDiscordBotCapacity => '机器人实例';

  @override
  String get serverTycoonServiceStaticWebsiteName => '静态网站';

  @override
  String get serverTycoonServiceStaticWebsiteDesc =>
      '没有后端的 HTML/CSS 网站。任何规模下运行成本都很低。';

  @override
  String get serverTycoonServiceStaticWebsiteCapacity => '每月 1k 访客';

  @override
  String get serverTycoonServiceDynamicWebsiteApiName => '动态网站 / API';

  @override
  String get serverTycoonServiceDynamicWebsiteApiDesc =>
      '服务端渲染的网站和 API 端点。需要真正的 CPU 和内存。';

  @override
  String get serverTycoonServiceDynamicWebsiteApiCapacity => '请求等级';

  @override
  String get serverTycoonServiceMonitoringServerName => '监控服务器';

  @override
  String get serverTycoonServiceMonitoringServerDesc => '为他人的基础设施提供可用性和指标监控。';

  @override
  String get serverTycoonServiceMonitoringServerCapacity => '受监控主机';

  @override
  String get serverTycoonServiceVoiceServerName => '语音服务器';

  @override
  String get serverTycoonServiceVoiceServerDesc =>
      '低延迟语音聊天托管（类似 TeamSpeak/Mumble）。';

  @override
  String get serverTycoonServiceVoiceServerCapacity => '同时在线语音用户';

  @override
  String get serverTycoonServiceMinecraftServerName => 'Minecraft 服务器';

  @override
  String get serverTycoonServiceMinecraftServerDesc =>
      '高 CPU 占用，内存/存储/网络占用中等。对延迟敏感。';

  @override
  String get serverTycoonServiceMinecraftServerCapacity => '玩家位';

  @override
  String get serverTycoonServiceGenericGameServerName => '游戏服务器（生存/沙盒）';

  @override
  String get serverTycoonServiceGenericGameServerDesc =>
      '类似 Rust/Valheim 的专用服务器。每个玩家位比 Minecraft 更占资源。';

  @override
  String get serverTycoonServiceGenericGameServerCapacity => '玩家位';

  @override
  String get serverTycoonServiceCloudStorageName => '云存储';

  @override
  String get serverTycoonServiceCloudStorageDesc =>
      '个人云存储和文件托管。占用大量存储，但不占用太多 CPU。';

  @override
  String get serverTycoonServiceCloudStorageCapacity => '存储客户（约 50GB）';

  @override
  String get serverTycoonServiceVpnProviderName => 'VPN 服务商';

  @override
  String get serverTycoonServiceVpnProviderDesc => '为注重隐私的客户提供加密隧道端点。';

  @override
  String get serverTycoonServiceVpnProviderCapacity => '同时在线 VPN 用户';

  @override
  String get serverTycoonServiceCdnEdgeName => 'CDN 边缘节点';

  @override
  String get serverTycoonServiceCdnEdgeDesc => '缓存并就近为其他网站的静态资源提供服务，贴近其用户。';

  @override
  String get serverTycoonServiceCdnEdgeCapacity => '缓存层级（约 100GB/天）';

  @override
  String get serverTycoonServiceEmailHostingName => '邮件托管';

  @override
  String get serverTycoonServiceEmailHostingDesc => '企业邮箱域名和邮箱。负载较轻，收入稳定。';

  @override
  String get serverTycoonServiceEmailHostingCapacity => '邮箱';

  @override
  String get serverTycoonServiceDatabaseHostingName => '数据库托管';

  @override
  String get serverTycoonServiceDatabaseHostingDesc => '为其他企业提供托管数据库实例。';

  @override
  String get serverTycoonServiceDatabaseHostingCapacity => '数据库实例';

  @override
  String get serverTycoonServiceAiInferenceName => 'AI 推理托管';

  @override
  String get serverTycoonServiceAiInferenceDesc =>
      '基于 CPU 的推理工作负载。极度消耗 CPU 和内存。';

  @override
  String get serverTycoonServiceAiInferenceCapacity => '推理请求等级';

  @override
  String get serverTycoonServiceContainerHostingName => '容器托管';

  @override
  String get serverTycoonServiceContainerHostingDesc =>
      'Docker/Kubernetes 容器编排。CPU、内存和存储负载均衡。';

  @override
  String get serverTycoonServiceContainerHostingCapacity => '容器 Pod';

  @override
  String get serverTycoonServiceStreamingRelayName => '流媒体中继';

  @override
  String get serverTycoonServiceStreamingRelayDesc => '视频流中继和转码节点。极度消耗带宽。';

  @override
  String get serverTycoonServiceStreamingRelayCapacity => '流中继（约 500 观众）';

  @override
  String get serverTycoonServiceCiCdRunnerName => 'CI/CD 流水线运行器';

  @override
  String get serverTycoonServiceCiCdRunnerDesc =>
      '托管的构建和部署运行器。CPU 负载呈突发性，存储 I/O 量大。';

  @override
  String get serverTycoonServiceCiCdRunnerCapacity => '同时运行的构建流水线';

  @override
  String get serverTycoonServiceCategoryAutomation => '自动化';

  @override
  String get serverTycoonServiceCategoryWeb => '网页';

  @override
  String get serverTycoonServiceCategoryOps => '运维';

  @override
  String get serverTycoonServiceCategoryCommunication => '通讯';

  @override
  String get serverTycoonServiceCategoryGameHosting => '游戏托管';

  @override
  String get serverTycoonServiceCategoryStorage => '存储';

  @override
  String get serverTycoonServiceCategoryNetwork => '网络';

  @override
  String get serverTycoonServiceCategoryData => '数据';

  @override
  String get serverTycoonServiceCategoryAi => 'AI';

  @override
  String get serverTycoonServiceCategoryCloud => '云';

  @override
  String get serverTycoonServiceCategoryMedia => '媒体';

  @override
  String get serverTycoonServiceCategoryDevops => 'DevOps';

  @override
  String get serverTycoonStaffSysadminName => 'Jordan 系统管理员';

  @override
  String get serverTycoonStaffSysadminDesc =>
      '悄悄处理小故障（过热、冷却泄漏、DDoS），在它们让你付出任何代价之前解决。';

  @override
  String get serverTycoonStaffElectricianName => 'Sam 电工';

  @override
  String get serverTycoonStaffElectricianDesc =>
      '让你的布线和 PDU 保持高效，再为你的电费额外节省 8%。';

  @override
  String get serverTycoonStaffSalesRepName => 'Casey 销售代表';

  @override
  String get serverTycoonStaffSalesRepDesc => '每天多拉到一份合同报价，并争取更高的报酬。';

  @override
  String get serverTycoonStaffSysadminSeniorName => 'Riley 高级系统管理员';

  @override
  String get serverTycoonStaffSysadminSeniorDesc =>
      '经验丰富的运维老手，几乎总能解决故障。可与 Jordan 叠加。';

  @override
  String get serverTycoonStaffElectricianMasterName => 'Drew 首席电工';

  @override
  String get serverTycoonStaffElectricianMasterDesc =>
      '持证工业电工，再为你的电费节省 12%。可与 Sam 叠加。';

  @override
  String get serverTycoonStaffSalesDirectorName => 'Morgan 销售总监';

  @override
  String get serverTycoonStaffSalesDirectorDesc =>
      '人脉广泛的总监，每天再带来一份报价，谈判也更强硬。可与 Casey 叠加。';

  @override
  String get serverTycoonDriveGeneric500gbHdd => '通用 500GB 机械硬盘';

  @override
  String get serverTycoonDriveWdRed4tbNasHdd => 'WD Red 4TB NAS 机械硬盘';

  @override
  String get serverTycoonDriveEnterpriseSsd8tb => '企业级 NVMe U.2 8TB';

  @override
  String get serverTycoonDriveToshibaMg10Hdd => 'Toshiba MG10 20TB 企业级机械硬盘';

  @override
  String get serverTycoonDriveWdGold24tbHdd => 'WD Gold 24TB 企业级机械硬盘';

  @override
  String get serverTycoonDriveKioxiaCm7Nvme => 'Kioxia CM7-R 15.36TB 企业级 NVMe';

  @override
  String get serverTycoonDriveMicron9400Nvme =>
      'Micron 9400 Pro 30.72TB 企业级 NVMe';

  @override
  String get serverTycoonDriveSolidigmD5Nvme =>
      'Solidigm D5-P5336 61.44TB 企业级 NVMe';

  @override
  String get serverTycoonDriveGeneric128gbSsd => '通用 128GB SATA 固态硬盘';

  @override
  String get serverTycoonGradeServer => '服务器';

  @override
  String get serverTycoonGradePc => 'PC';

  @override
  String serverTycoonBuildPartGradeMismatch(
    String part,
    String grade,
    String rig,
  ) {
    return '$part 是$grade硬件，不适用于$rig主机';
  }

  @override
  String serverTycoonBuildUnknownCpu(String id) {
    return '未知 CPU：$id';
  }

  @override
  String serverTycoonBuildUnknownMotherboard(String id) {
    return '未知主板：$id';
  }

  @override
  String serverTycoonBuildSocketMismatch(
    String cpu,
    String cpuSocket,
    String board,
    String boardSocket,
  ) {
    return '$cpu 使用 $cpuSocket 插槽，$board 需要 $boardSocket';
  }

  @override
  String serverTycoonBuildRamSlotsExceeded(
    String board,
    int slots,
    int sticks,
  ) {
    String _temp0 = intl.Intl.pluralLogic(
      slots,
      locale: localeName,
      other: '$slots 个内存插槽',
    );
    String _temp1 = intl.Intl.pluralLogic(
      sticks,
      locale: localeName,
      other: '$sticks 根内存条',
    );
    return '$board 只有 $_temp0，已安装 $_temp1';
  }

  @override
  String serverTycoonBuildRamTypeMismatch(
    String stick,
    String stickType,
    String board,
    String boardType,
  ) {
    return '$stick 是 $stickType，$board 需要 $boardType';
  }

  @override
  String serverTycoonBuildEccUnsupported(String board, String stick) {
    return '$board 不支持注册/ECC 内存（$stick）';
  }

  @override
  String serverTycoonBuildRamCapExceeded(
    String board,
    int maxGb,
    int installedGb,
  ) {
    return '$board 最多支持 ${maxGb}GB 内存，当前已安装 ${installedGb}GB';
  }

  @override
  String serverTycoonBuildUnknownRam(String id) {
    return '未知内存条：$id';
  }

  @override
  String serverTycoonBuildUnknownDrive(String id) {
    return '未知硬盘：$id';
  }

  @override
  String serverTycoonBuildSataExceeded(String board, int ports, int drives) {
    return '$board 只有 $ports 个 SATA 接口，但有 $drives 块硬盘需要接口';
  }

  @override
  String serverTycoonBuildM2Exceeded(String board, int slots, int drives) {
    return '$board 只有 $slots 个 M.2 插槽，已安装 $drives 块 NVMe 硬盘';
  }

  @override
  String serverTycoonBuildPowerExceeded(
    int watts,
    String psu,
    int ratingWatts,
  ) {
    return '预计最大功耗 ${watts}W 超过了 $psu 的 ${ratingWatts}W 额定功率';
  }

  @override
  String serverTycoonDay(int day) {
    return '第 $day 天';
  }

  @override
  String get serverTycoonNextDay => '下一天';

  @override
  String serverTycoonNextDayIn(int seconds) {
    return '$seconds 秒后进入下一天';
  }

  @override
  String get serverTycoonResume => '继续';

  @override
  String get serverTycoonPause => '暂停';

  @override
  String get serverTycoonBuild => '建造';

  @override
  String get serverTycoonShop => '商店';

  @override
  String get serverTycoonContracts => '合同';

  @override
  String get serverTycoonResearch => '研究';

  @override
  String get serverTycoonMore => '更多';

  @override
  String get serverTycoonFitToView => '适应视图';

  @override
  String get serverTycoonAutoArrange => '自动排列';

  @override
  String get serverTycoonPhoneHint => '点按查看 · 长按移动';

  @override
  String get serverTycoonServerRig => '服务器主机';

  @override
  String get serverTycoonPcRig => 'PC 主机';

  @override
  String get serverTycoonIncompatibleHardware => '硬件不兼容 -- 每天收益 \$0';

  @override
  String serverTycoonDiskSpeed(String speed) {
    return '磁盘速度 ($speed MB/s)';
  }

  @override
  String serverTycoonThermalThrottling(String percent) {
    return '散热降频：$percent% 容量';
  }

  @override
  String get serverTycoonStorage => '存储';

  @override
  String get serverTycoonHardware => '硬件';

  @override
  String get serverTycoonMotherboard => '主板';

  @override
  String get serverTycoonCooling => '散热';

  @override
  String serverTycoonStorageGb(String gb) {
    return '存储 (${gb}GB)';
  }

  @override
  String get serverTycoonAdd => '+ 添加';

  @override
  String get serverTycoonServices => '服务';

  @override
  String get serverTycoonNothingPluggedIn => '尚未接入任何服务——将服务节点拖到此主机上。';

  @override
  String get serverTycoonInstallService => '安装服务';

  @override
  String get serverTycoonNetwork => '网络';

  @override
  String get serverTycoonNotConnected => '未连接';

  @override
  String get serverTycoonNoFixNeeded => '无需修复';

  @override
  String serverTycoonFixWith(String name) {
    return '修复：$name';
  }

  @override
  String get serverTycoonClone => '克隆';

  @override
  String get serverTycoonService => '服务';

  @override
  String get serverTycoonServiceNotPluggedIn => '未接入——将此节点的端口拖到一台主机上。';

  @override
  String serverTycoonRunningOn(String name) {
    return '运行于 $name';
  }

  @override
  String get serverTycoonCapacity => '容量';

  @override
  String serverTycoonMoneyPerDay(String amount) {
    return '$amount/天';
  }

  @override
  String get serverTycoonIncome => '收入';

  @override
  String get serverTycoonSatisfaction => '满意度';

  @override
  String get serverTycoonBottleneck => '瓶颈';

  @override
  String get serverTycoonUnplug => '断开连接';

  @override
  String get serverTycoonDeleteService => '删除服务';

  @override
  String get serverTycoonRouter => '路由器';

  @override
  String get serverTycoonUpgradeToNextPlan => '升级到下一套餐';

  @override
  String get serverTycoonInternetPlan => '网络套餐';

  @override
  String serverTycoonLatencyMs(String ms) {
    return '延迟：${ms}ms';
  }

  @override
  String serverTycoonMonthlyPrice(String price) {
    return '每月：$price';
  }

  @override
  String get serverTycoonUpgradePlan => '升级套餐';

  @override
  String get serverTycoonSelect => '选择';

  @override
  String get serverTycoonConnectedRigs => '已连接主机';

  @override
  String get serverTycoonPcRigTool => 'PC 主机';

  @override
  String get serverTycoonServerTool => '服务器';

  @override
  String get serverTycoonServiceTool => '服务';

  @override
  String get serverTycoonResearchTool => '研究';

  @override
  String get serverTycoonContractsTool => '合同';

  @override
  String get serverTycoonGoals => '目标';

  @override
  String get serverTycoonBoosts => '加成';

  @override
  String get serverTycoonLicenses => '许可证';

  @override
  String get serverTycoonAchievements => '成就';

  @override
  String get serverTycoonStaff => '员工';

  @override
  String get serverTycoonStats => '统计';

  @override
  String get serverTycoonAutoAdvanceDays => '自动推进天数';

  @override
  String get serverTycoonScaleUp => '扩容升级';

  @override
  String get serverTycoonReset => '重置';

  @override
  String get serverTycoonChange => '更换';

  @override
  String serverTycoonSatisfactionPercent(String percent) {
    return '$percent% 满意';
  }

  @override
  String serverTycoonBottleneckValue(String value) {
    return '瓶颈：$value';
  }

  @override
  String get serverTycoonSet => '设置';

  @override
  String get serverTycoonResetGameTitle => '重置游戏？';

  @override
  String get serverTycoonResetGameBody => '所有进度都将丢失，且无法撤销。';

  @override
  String serverTycoonScaleUpTitle(String tier) {
    return '升级到$tier？';
  }

  @override
  String serverTycoonScaleUpBody(String multiplier) {
    return '保留：声望等级、终身收益倍率（当前 ${multiplier}x）、成就以及终身收益记录。\n\n失去：所有主机、路由器、员工、研究、许可证、进行中的合同、库存、现金、声望和天数——将从第 0 天以 \$250 重新开始。';
  }

  @override
  String serverTycoonAddSlot(String slot) {
    return '添加$slot';
  }

  @override
  String serverTycoonSwapSlot(String slot) {
    return '更换$slot';
  }

  @override
  String serverTycoonInInventory(int count) {
    return '库存中 x$count';
  }

  @override
  String get serverTycoonConsumerHardware => '消费级硬件';

  @override
  String get serverTycoonServerHardware => '服务器级硬件';

  @override
  String get serverTycoonInstall => '安装';

  @override
  String get serverTycoonBuy => '购买';

  @override
  String get serverTycoonSwap => '更换';

  @override
  String serverTycoonBuildPcRigSub(String price) {
    return '$price • 适合入门的便宜主机';
  }

  @override
  String serverTycoonBuildServerRigSub(String price) {
    return '$price • 可使用服务器级配件';
  }

  @override
  String serverTycoonBuildRouterSub(String price, String used, String max) {
    return '$price • 已用 $used/$max';
  }

  @override
  String get serverTycoonBuildServiceSub => '在画布上放置一个服务节点，供你连线';

  @override
  String get serverTycoonAutoArrangeSub => '整体排列：路由器、主机，然后是它们的服务';

  @override
  String get serverTycoonAutoAdvanceSub => '直接进入下一天，而不必逐个点按报告';

  @override
  String get serverTycoonDailyGoals => '每日目标';

  @override
  String serverTycoonDailyGoalsSub(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '今日还有 $count 项未完成',
      zero: '今日已全部完成',
    );
    return '$_temp0';
  }

  @override
  String serverTycoonBoostsSub(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个进行中',
      zero: '没有进行中的',
    );
    return '$_temp0';
  }

  @override
  String get serverTycoonStatsSub => '收入与功耗历史';

  @override
  String serverTycoonLicensesHeld(int count) {
    return '持有 $count 个';
  }

  @override
  String serverTycoonStaffHired(int count) {
    return '已雇用 $count 人';
  }

  @override
  String serverTycoonAchievementsUnlocked(int count) {
    return '已解锁 $count 个';
  }

  @override
  String get serverTycoonScaleUpSub => '以更大规模重新开始，获得永久收益倍率';

  @override
  String get serverTycoonResetGame => '重置游戏';

  @override
  String get serverTycoonResetGameSub => '从第 0 天重新开始';

  @override
  String get serverTycoonCatMotherboards => '主板';

  @override
  String serverTycoonOwnedCount(int count) {
    return '已拥有 x$count';
  }

  @override
  String get serverTycoonLocked => '未解锁';

  @override
  String get serverTycoonBadgeServer => '服务器';

  @override
  String serverTycoonServiceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个服务',
    );
    return '$_temp0';
  }

  @override
  String serverTycoonServiceCountNoRouter(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个服务 · 无路由器',
    );
    return '$_temp0';
  }

  @override
  String get serverTycoonIncompatible => '不兼容';

  @override
  String serverTycoonRigCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 台主机',
    );
    return '$_temp0';
  }

  @override
  String serverTycoonServiceNodeStats(
    String capacity,
    String unit,
    String income,
  ) {
    return '$capacity $unit · $income';
  }

  @override
  String get serverTycoonNotPluggedIn => '未接入';

  @override
  String get serverTycoonNoOffersToday => '今天没有合同——提升声望并购买许可证以吸引公司。';

  @override
  String get serverTycoonActive => '进行中';

  @override
  String get serverTycoonTodaysOffers => '今日合同';

  @override
  String get serverTycoonAccept => '接受';

  @override
  String get serverTycoonFull => '已满';

  @override
  String get serverTycoonErrorGeneric => '错误';

  @override
  String serverTycoonOfferSubtitle(
    String capacity,
    String unit,
    int days,
    String payout,
    String bonus,
  ) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days 天',
    );
    return '$capacity $unit • $_temp0 • $payout + $bonus 奖金';
  }

  @override
  String serverTycoonDaysLeft(int count) {
    return '剩余 $count 天';
  }

  @override
  String serverTycoonContractNeeds(
    String capacity,
    String unit,
    String payout,
  ) {
    return '需要服务 $capacity $unit • $payout';
  }

  @override
  String serverTycoonResearchIdle(String rate) {
    return '实验室空闲——每天获得 $rate RP';
  }

  @override
  String serverTycoonResearchingValue(String name) {
    return '正在研究：$name';
  }

  @override
  String serverTycoonResearchProgress(
    String accrued,
    String needed,
    String rate,
  ) {
    return '$accrued / $needed RP · $rate/天';
  }

  @override
  String serverTycoonQueuedCount(int count) {
    return '排队 $count 项';
  }

  @override
  String serverTycoonTier(int tier) {
    return '第 $tier 层';
  }

  @override
  String serverTycoonResearchLevel(int level) {
    return '等级 $level — 可重复';
  }

  @override
  String get serverTycoonResearched => '已研究';

  @override
  String get serverTycoonCancelResearch => '取消（返还 50%）';

  @override
  String get serverTycoonRemoveFromQueue => '从队列中移除';

  @override
  String serverTycoonResearchCostDays(String cost, String days) {
    return '$cost · 约 $days天';
  }

  @override
  String serverTycoonNeedsResearch(String projects) {
    return '需要 $projects';
  }

  @override
  String serverTycoonNeedsReputation(String reputation) {
    return '需要 $reputation 声望';
  }

  @override
  String serverTycoonLicenseSubtitle(String description, String reputation) {
    return '$description\n需要 $reputation 声望';
  }

  @override
  String get serverTycoonHired => '已雇用';

  @override
  String serverTycoonSalary(String amount) {
    return '薪资：$amount';
  }

  @override
  String get serverTycoonRequirementsNotMet => '未满足条件';

  @override
  String get serverTycoonFire => '解雇';

  @override
  String serverTycoonHire(String amount) {
    return '雇用 $amount';
  }

  @override
  String get serverTycoonIncidentMitigate => '缓解';

  @override
  String get serverTycoonIncidentCooldown => '降温';

  @override
  String get serverTycoonIncidentRepair => '修复';

  @override
  String get serverTycoonIncidentReplaceDrive => '更换硬盘';

  @override
  String get serverTycoonIncidentNice => '太棒了！';

  @override
  String get serverTycoonIgnore => '忽略';

  @override
  String get serverTycoonAchievementUnlocked => '成就已解锁';

  @override
  String get serverTycoonContractIncome => '合同收入';

  @override
  String get serverTycoonElectricity => '电费';

  @override
  String get serverTycoonInternet => '网络';

  @override
  String get serverTycoonStaffSalaries => '员工薪资';

  @override
  String get serverTycoonNetProfit => '净利润';

  @override
  String get serverTycoonAvgSatisfaction => '平均满意度';

  @override
  String get serverTycoonReputation => '声望';

  @override
  String get serverTycoonContractEvents => '合同事件';

  @override
  String get serverTycoonGoalsCompleted => '已完成目标';

  @override
  String get serverTycoonContinue => '继续';

  @override
  String get serverTycoonDayReportFailedWord => '失败';

  @override
  String get serverTycoonGoalsIntro => '每天都会刷新一批新目标，达成目标后立即发放奖励。';

  @override
  String get serverTycoonNoGoalsToday => '今天没有目标。';

  @override
  String serverTycoonGoalProgressReward(
    String progress,
    String target,
    String rep,
  ) {
    return '$progress / $target · +$rep 声望';
  }

  @override
  String serverTycoonBoostExtend(String cost, String days) {
    return '延长 — $cost，持续 $days 天';
  }

  @override
  String serverTycoonBoostActivate(String cost, String days) {
    return '激活 — $cost，持续 $days 天';
  }

  @override
  String serverTycoonNetProfitLastDays(int count) {
    return '净利润 — 最近 $count 天';
  }

  @override
  String serverTycoonPowerDrawLastDays(int count) {
    return '功耗 — 最近 $count 天';
  }

  @override
  String get serverTycoonBestWorst => '最好与最差';

  @override
  String get serverTycoonBestDay => '最佳一天';

  @override
  String get serverTycoonWorstDay => '最差一天';

  @override
  String serverTycoonDayAmount(int day, String amount) {
    return '第 $day 天 · $amount';
  }

  @override
  String get serverTycoonIncomeByService => '各服务收入';

  @override
  String get serverTycoonLifetimeEarned => '累计收入';

  @override
  String get serverTycoonDaysRun => '已运行天数';

  @override
  String get serverTycoonUptimeStreak => '连续在线';

  @override
  String serverTycoonUptimeDays(int count) {
    return '$count 天';
  }

  @override
  String get serverTycoonPeakBandwidth => '峰值带宽';

  @override
  String get serverTycoonPeakPower => '峰值功率';

  @override
  String get serverTycoonContractsDone => '已完成合同';

  @override
  String get serverTycoonResearchDone => '已完成研究';

  @override
  String get serverTycoonResearchRate => '研究速率';

  @override
  String serverTycoonResearchRateValue(String rate) {
    return '$rate RP/天';
  }

  @override
  String get serverTycoonRigs => '主机';

  @override
  String get serverTycoonAwayRate => '离线速率';

  @override
  String get serverTycoonNotEnoughDays => '天数还不够';

  @override
  String get serverTycoonWhileYouWereAway => '离线期间';

  @override
  String serverTycoonAwayFor(String duration, int days, String rate) {
    return '离线 $duration，模拟了 $days 天，效率 $rate%。';
  }

  @override
  String serverTycoonAwayCapped(int maxDays, int elapsed) {
    return '上限为 $maxDays 天——已过去 $elapsed 天。研究 R&D 实验室分支可在离线时获得更多收益。';
  }

  @override
  String get serverTycoonRunningCosts => '运行成本';

  @override
  String get serverTycoonResearchPoints => '研究点数';

  @override
  String get serverTycoonWhatHappened => '发生了什么';

  @override
  String get serverTycoonBackToWork => '回去工作';

  @override
  String serverTycoonDurationDaysHours(int days, int hours) {
    return '$days 天 $hours 小时';
  }

  @override
  String serverTycoonDurationHoursMinutes(int hours, int minutes) {
    return '$hours 小时 $minutes 分钟';
  }

  @override
  String serverTycoonDurationMinutes(int minutes) {
    return '$minutes 分钟';
  }

  @override
  String get serverTycoonEccOk => '支持 ECC';

  @override
  String serverTycoonSpecRamSlots(int slots, String maxGb) {
    return '$slots 个内存插槽，最大 ${maxGb}GB';
  }

  @override
  String serverTycoonSpecSata(String sata, String m2) {
    return '$sata 个 SATA，$m2 个 M.2';
  }

  @override
  String get serverTycoonSpecRegistered => '注册型';

  @override
  String get serverTycoonSpecWaterLoop => '水冷回路';

  @override
  String get serverTycoonSpecCooling => '散热';

  @override
  String serverTycoonReqCpuSocket(String socket) {
    return '此主板需要 $socket 接口的 CPU';
  }

  @override
  String serverTycoonReqBoardSocket(String cpu, String socket) {
    return '你的 $cpu 需要 $socket 接口的主板';
  }

  @override
  String serverTycoonReqRam(
    String type,
    int used,
    int slots,
    String maxGb,
    String ecc,
  ) {
    return '支持 $type · 已用 $used/$slots 个插槽，最大 ${maxGb}GB$ecc';
  }

  @override
  String get serverTycoonReqNoEcc => '，不支持注册/ECC';

  @override
  String serverTycoonReqPorts(int sata, int sataMax, int m2, int m2Max) {
    return 'SATA 接口 $sata/$sataMax · M.2 插槽 $m2/$m2Max 已用';
  }

  @override
  String serverTycoonReqPower(String watts) {
    return '此配置最高耗电 ${watts}W';
  }

  @override
  String serverTycoonReqHeat(String cpu, String watts) {
    return '你的 $cpu 产生 ${watts}W 热量';
  }

  @override
  String serverTycoonRepoResearchCompleteLevel(String name, int level) {
    return '研究完成：$name（等级 $level）';
  }

  @override
  String serverTycoonRepoResearchComplete(String name) {
    return '研究完成：$name';
  }

  @override
  String get serverTycoonRepoUnknownResearch => '未知的研究项目';

  @override
  String get serverTycoonRepoAlreadyResearched => '已完成研究';

  @override
  String get serverTycoonRepoAlreadyQueued => '已在队列中';

  @override
  String get serverTycoonRepoMaxLevel => '已达到最高等级';

  @override
  String serverTycoonRepoRequiresProjectFirst(String name) {
    return '需要先完成$name';
  }

  @override
  String serverTycoonRepoRequiresReputation(String reputation) {
    return '需要 $reputation 点声望';
  }

  @override
  String get serverTycoonRepoOneProjectAtATime =>
      '一次只能进行一个项目——建造研发实验室分支以获得更多队列位';

  @override
  String serverTycoonRepoResearchSlotsBusy(String slots) {
    return '$slots 个研究位已全部占用';
  }

  @override
  String serverTycoonRepoNotEnoughMoneyNeeds(String cost) {
    return '资金不足（需要 $cost）';
  }

  @override
  String get serverTycoonRepoNotEnoughMoney => '资金不足';

  @override
  String get serverTycoonRepoNotInProgress => '该项目未在进行中';

  @override
  String get serverTycoonRepoUnknownBoost => '未知的加成';

  @override
  String serverTycoonRepoBoostWoreOff(String name) {
    return '$name已失效';
  }

  @override
  String get serverTycoonRepoIncidentNotFound => '未找到该事件';

  @override
  String get serverTycoonRepoIncidentNotMitigable => '该事件无法缓解';

  @override
  String get serverTycoonRepoIncidentNotCooled => '该事件无法降温';

  @override
  String get serverTycoonRepoCooldownsUsed => '今天已用完两次紧急降温';

  @override
  String get serverTycoonRepoIncidentNotRepairable => '该事件无法修复';

  @override
  String get serverTycoonRepoNeedRouterFirst => '你需要先拥有至少一台路由器';

  @override
  String get serverTycoonRepoResearchRouters => '研究更多网络技术才能运行更多路由器';

  @override
  String get serverTycoonRepoUnknownRig => '未知的机器';

  @override
  String get serverTycoonRepoUnknownRouter => '未知的路由器';

  @override
  String get serverTycoonRepoUnknownService => '未知的服务';

  @override
  String get serverTycoonRepoUnknownNodeKind => '未知的节点类型';

  @override
  String get serverTycoonRepoUnknownServiceType => '未知的服务类型';

  @override
  String serverTycoonRepoRequiresLicense(String license) {
    return '需要 $license 许可证';
  }

  @override
  String get serverTycoonRepoServiceInstanceNotFound => '未找到该服务实例';

  @override
  String get serverTycoonRepoSameKindConnect => '同类型的两个节点不能相互连接';

  @override
  String get serverTycoonRepoCannotConnect => '这两者无法连接';

  @override
  String get serverTycoonRepoNothingToDisconnect => '没有可断开的连接';

  @override
  String get serverTycoonRepoUnknownLicense => '未知的许可证';

  @override
  String get serverTycoonRepoAlreadyOwned => '已拥有';

  @override
  String serverTycoonRepoRequiresLicenseFirst(String license) {
    return '需要先获得 $license 许可证';
  }

  @override
  String get serverTycoonRepoUnknownStaff => '未知的员工';

  @override
  String get serverTycoonRepoAlreadyHired => '已雇用';

  @override
  String serverTycoonRepoRequiresResearch(String research) {
    return '需要完成 $research 研究';
  }

  @override
  String get serverTycoonRepoNotCurrentlyHired => '目前未雇用';

  @override
  String get serverTycoonRepoOfferAccepted => '该合同已接受';

  @override
  String get serverTycoonRepoOfferExpired => '该合同已过期';

  @override
  String serverTycoonRepoContractSlots(String slots) {
    return '同时只能执行 $slots 份合同（研究 Sales Team 可增加名额）';
  }

  @override
  String get serverTycoonRepoUnknownCategory => '未知的物品类别';

  @override
  String get serverTycoonRepoUnknownItem => '未知的物品';

  @override
  String get serverTycoonRepoUnknownSlot => '未知的组件插槽';

  @override
  String serverTycoonRepoPartBroken(String name, String problems) {
    return '$name 已安装，但无法工作：$problems。修复之前，该机器不会产生收入。';
  }

  @override
  String get serverTycoonRepoUnknownPlan => '未知的套餐';

  @override
  String get serverTycoonRepoUnknownRamStick => '未知的内存条';

  @override
  String get serverTycoonRepoUnknownDrive => '未知的硬盘';

  @override
  String get serverTycoonRepoNoRamAtSlot => '该插槽没有内存条';

  @override
  String get serverTycoonRepoNoDriveAtSlot => '该插槽没有硬盘';

  @override
  String get serverTycoonRepoFixIncompatible => '请先修复不兼容的部件';

  @override
  String get serverTycoonRepoNothingHoldingBack => '没有任何东西限制这台机器';

  @override
  String get serverTycoonRepoNoAffordableUpgrade => '没有能解决该瓶颈且负担得起的升级';

  @override
  String get serverTycoonRepoFastestPlan => '已是最快的套餐';

  @override
  String serverTycoonRepoCloned(String cost) {
    return '已以 $cost 克隆——为其安装服务即可开始赚钱';
  }

  @override
  String get serverTycoonRepoNothingToArrange => '没有可排列的内容';

  @override
  String serverTycoonRepoNeedNetWorth(String amount) {
    return '需要 $amount 净资产才能扩张';
  }

  @override
  String serverTycoonRepoContractCompleted(
    String company,
    String bonus,
    String rep,
  ) {
    return '$company合同已完成：+$bonus 奖金，+$rep 声望';
  }

  @override
  String serverTycoonRepoContractFailed(
    String company,
    String capacity,
    String rep,
  ) {
    return '$company合同失败（需要 $capacity 的服务容量）：-$rep 声望';
  }

  @override
  String serverTycoonRepoMissionReward(String name, String cash, String rep) {
    return '$name：+$cash，+$rep 声望';
  }

  @override
  String get sftpHostStorageAccessTitle => '其他设备暂时看不到你的文件';

  @override
  String get sftpHostStorageAccessBody =>
      '在 luma 获得\"所有文件访问权限\"之前，Android 会隐藏其他应用创建的照片和文件。在此之前，另一台设备看到的这个文件夹是空的。';

  @override
  String get sftpHostWaitingForSettings => '等待设置…';

  @override
  String get sftpHostAllowFileAccess => '允许访问文件';

  @override
  String sftpHostWantsToConnect(String name) {
    return '$name 想要连接';
  }

  @override
  String sftpHostApprovalDetail(String address) {
    return '它位于 $address，并且输入了正确的配对密码。';
  }

  @override
  String get sftpHostAllow => '允许';

  @override
  String get sftpHostRefuse => '拒绝';

  @override
  String get sftpHostNoDevicesConnected => '没有已连接的设备';

  @override
  String sftpHostDevicesConnected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已连接 $count 台设备',
    );
    return '$_temp0';
  }

  @override
  String sftpHostClientTraffic(String address, String sent, String received) {
    return '$address · 已发送 $sent · 已接收 $received';
  }

  @override
  String get sftpHostDisconnect => '断开连接';

  @override
  String get sftpHostChooseFolderTitle => '选择要共享的文件夹';

  @override
  String get sftpHostChooseFolderFirst => '请先选择要共享的文件夹。';

  @override
  String get sftpHostFolderGone => '该文件夹已不存在。';

  @override
  String get sftpHostPickPort => '请选择 1024 到 65535 之间的端口。';

  @override
  String sftpHostPasswordTooShort(String minLength) {
    return '配对密码至少需要 $minLength 个字符。';
  }

  @override
  String sftpHostValueCopied(String what) {
    return '已复制$what。';
  }

  @override
  String get sftpHostFieldAddress => '地址';

  @override
  String get sftpHostFieldPort => '端口';

  @override
  String get sftpHostFieldPassword => '配对密码';

  @override
  String get sftpHostPasswordRotated => '已生成新的配对密码。已连接的设备保持连接。';

  @override
  String sftpHostHostingFolder(String name) {
    return '正在共享 $name';
  }

  @override
  String get sftpHostAccessReadOnlyApproval => '只读 · 每台设备需您批准';

  @override
  String get sftpHostAccessReadOnlyPassword => '只读 · 仅需密码';

  @override
  String get sftpHostAccessReadWriteApproval => '读写 · 每台设备需您批准';

  @override
  String get sftpHostAccessReadWritePassword => '读写 · 仅需密码';

  @override
  String get sftpHostPairingInstructions =>
      '在另一台设备上打开此插件，点击“添加连接”，选择“另一台 luma 设备”，然后输入：';

  @override
  String get sftpHostNoNetwork => '没有网络连接';

  @override
  String sftpHostOtherAddresses(String addresses) {
    return '此设备的其他地址：$addresses';
  }

  @override
  String get sftpHostNewPassword => '新密码';

  @override
  String get sftpHostShow => '显示';

  @override
  String get sftpHostHide => '隐藏';

  @override
  String get sftpHostSetupTitle => '允许其他设备连接到这台设备';

  @override
  String get sftpHostSetupSubtitle => '通过网络共享一个文件夹。另一台设备会在其自己的“连接”标签页中打开它。';

  @override
  String get sftpHostFolderLabel => '要共享的文件夹';

  @override
  String get sftpHostNoFolderChosen => '尚未选择文件夹';

  @override
  String get sftpHostChoose => '选择';

  @override
  String get sftpHostFolderNote => '只共享这个文件夹。它上层的内容都无法访问，指向其外部的链接会被拒绝。';

  @override
  String get sftpHostAccessLabel => '另一台设备可以做什么';

  @override
  String get sftpHostAccessReadOnlyTab => '只读';

  @override
  String get sftpHostAccessReadWriteTab => '读写';

  @override
  String get sftpHostAccessReadOnlyHint => '它可以浏览和下载。此设备上的内容不会改变。';

  @override
  String get sftpHostAccessReadWriteHint => '它还可以在共享文件夹内上传、重命名和删除。';

  @override
  String get sftpHostApprovalToggle => '允许设备连接前先询问我';

  @override
  String get sftpHostApprovalToggleSubtitle => '即使密码正确，每台设备也需要您批准。';

  @override
  String get sftpHostOwnPasswordToggle => '自行设置配对密码';

  @override
  String get sftpHostOwnPasswordSubtitle => '默认关闭，luma 会生成更强的密码。';

  @override
  String sftpHostPasswordHint(String minLength) {
    return '至少 $minLength 个字符';
  }

  @override
  String get sftpHostPasswordTooShortWarn => '太短，将被拒绝。';

  @override
  String get sftpHostPasswordWeak => '较弱。任何能访问此端口的人都可能猜到。';

  @override
  String get sftpHostPasswordFair => '一般。更长的密码会更好。';

  @override
  String get sftpHostPasswordStrong => '强。';

  @override
  String get sftpHostStartHosting => '开始共享';

  @override
  String get sftpHostEmptyClients => '目前没有人在读取此文件夹。在您点击“停止”或关闭 luma 之前，它会一直共享。';

  @override
  String get sftpHostSecurityNote =>
      '两台设备会根据配对密码协商出一个密钥，然后加密彼此之间的所有内容。luma 的服务器不参与其中，也永远看不到文件夹、密码或文件。只有您选择的文件夹可以被访问。只要 luma 处于打开状态，共享就会持续进行，完成后请点击“停止”。';

  @override
  String get sftpHostNoAddress => '此设备没有地址。';

  @override
  String get sftpHostTypePassword => '请输入该设备上显示的配对密码。';

  @override
  String sftpHostCouldNotReach(String host, String port, String detail) {
    return '无法连接到 $host 的端口 $port。请确认另一台设备仍显示配对界面，并且两台设备位于同一网络中。\n$detail';
  }

  @override
  String sftpHostConnectTimedOut(String host, String port) {
    return '连接 $host 的端口 $port 超时。';
  }

  @override
  String get sftpHostDeviceClosed => '该设备已断开连接。';

  @override
  String sftpHostCouldNotConnect(String detail) {
    return '无法连接到该设备。\n$detail';
  }

  @override
  String get sftpHostExpectedAdmission => '应先获得允许连接。';

  @override
  String get sftpHostNotLetIn => '该设备没有允许此设备连接。';

  @override
  String get sftpHostDidNotAnswer => '该设备没有及时响应。请确认它仍在共享。';

  @override
  String get sftpHostApprovalTimedOut => '对方没有及时允许此设备连接。请让对方点击“允许”，然后重新连接。';

  @override
  String get sftpHostRefusedRequest => '该设备拒绝了该请求。';

  @override
  String get sftpHostTransferStopped => '传输意外中断。';

  @override
  String get sftpHostFolderUnreadable => '该设备发送的文件夹无法读取。';

  @override
  String get sftpHostItemUnreadable => '无法读取该项目。';

  @override
  String sftpHostReadOnlyHere(String host) {
    return '$host 以只读方式共享此文件夹，因此无法从此处修改。';
  }

  @override
  String sftpHostSaveFailed(String detail) {
    return '无法在此保存文件：$detail';
  }

  @override
  String get sftpHostConnectionClosed => '与该设备的连接已关闭。';

  @override
  String get sftpHostConnectionWasClosed => '连接已关闭。';

  @override
  String get sftpHostRecordTooShort => '数据记录太短，无法验证真实性。';

  @override
  String get sftpHostFrameFailedAuth => '某个数据帧未通过真实性校验，连接已关闭。';

  @override
  String get sftpHostOtherVersion => '另一台设备使用的版本不同。';

  @override
  String get sftpHostWrongPasswordAttempt => '有设备尝试使用错误的配对密码连接。';

  @override
  String get sftpHostWrongPassword => '该配对密码与此设备显示的不一致。';

  @override
  String get sftpHostVersionMismatch => '该设备运行的 luma 版本不同。请将两台设备更新到相同版本后重试。';

  @override
  String get sftpHostRefusedConnection => '该设备拒绝了连接。';

  @override
  String get sftpHostCouldNotProve => '该设备无法证明它就是显示此配对密码的设备。没有向它发送任何内容。';

  @override
  String get sftpHostPartSalt => '盐值';

  @override
  String get sftpHostPartKey => '密钥';

  @override
  String get sftpHostPartProof => '校验值';

  @override
  String sftpHostHandshakeMissing(String part) {
    return '握手消息缺少$part。';
  }

  @override
  String sftpHostHandshakeMalformed(String part) {
    return '握手消息中的$part格式错误。';
  }

  @override
  String sftpHostHandshakeWrongSize(String part) {
    return '握手消息中的$part长度不正确。';
  }

  @override
  String get sftpHostUnnamedDevice => 'luma 设备';

  @override
  String get sftpHostSharedFolderName => '共享';

  @override
  String get sftpHostEmptyFrame => '数据帧为空。';

  @override
  String get sftpHostControlNotJson => '控制数据帧不是有效的 JSON。';

  @override
  String get sftpHostControlNotObject => '控制数据帧不是对象。';

  @override
  String get sftpHostChunkTruncated => '数据块帧被截断。';

  @override
  String sftpHostUnknownFrameKind(String kind) {
    return '未知的数据帧类型 0x$kind。';
  }

  @override
  String sftpHostFrameTooLarge(String length) {
    return '数据帧大小 $length 字节超过了此连接允许的上限。';
  }

  @override
  String get sftpHostExpectedHandshake => '应为握手消息。';

  @override
  String sftpServerPasswordTooShort(int count) {
    return '配对密码至少需要 $count 个字符。';
  }

  @override
  String sftpServerListenerStopped(String error) {
    return '监听已停止:$error';
  }

  @override
  String sftpServerPortInUse(int port) {
    return '此设备上的端口 $port 已被占用,请选择其他端口。';
  }

  @override
  String sftpServerCouldNotListen(int port, String reason) {
    return '无法在端口 $port 上监听。$reason';
  }

  @override
  String sftpServerCouldNotStart(String error) {
    return '无法启动共享。$error';
  }

  @override
  String get sftpServerConnecting => '正在连接…';

  @override
  String get sftpThisDeviceTitle => '本设备';

  @override
  String get sftpThisDeviceUnknown => '未知';

  @override
  String get sftpThisDeviceChooseFolderTitle => '选择要共享的文件夹';

  @override
  String get sftpThisDevicePasswordRotated => '新的配对密码。已连接的设备保持连接。';

  @override
  String sftpThisDeviceCopied(String what) {
    return '已复制$what。';
  }

  @override
  String get sftpThisDeviceFieldDevice => '设备';

  @override
  String get sftpThisDeviceFieldDeviceName => '设备名称';

  @override
  String get sftpThisDeviceFieldUser => '用户';

  @override
  String get sftpThisDeviceFieldUserName => '用户名';

  @override
  String get sftpThisDeviceFieldAddress => '地址';

  @override
  String get sftpThisDeviceFieldPort => '端口';

  @override
  String get sftpThisDeviceFieldPassword => '配对密码';

  @override
  String get sftpThisDeviceShow => '显示';

  @override
  String get sftpThisDeviceHide => '隐藏';

  @override
  String get sftpThisDeviceNoNetwork => '无网络连接';

  @override
  String sftpThisDeviceOtherAddresses(String addresses) {
    return '此设备的其他地址:$addresses';
  }

  @override
  String get sftpThisDeviceCredentialsTitle => '本设备的凭据';

  @override
  String get sftpThisDeviceCredentialsHelp =>
      '在另一台设备上打开此插件，点击“添加连接”，选择“另一台 luma 设备”，然后输入以下信息。';

  @override
  String get sftpThisDeviceUserNameNote =>
      '用户名仅用于区分设备。luma 只通过密码配对——这不是 SSH 登录,本设备账户的任何信息都不会因此暴露。';

  @override
  String get sftpThisDeviceNewPassword => '新密码';

  @override
  String get sftpThisDeviceStatusChooseTitle => '选择要共享的文件夹';

  @override
  String get sftpThisDeviceStatusChooseBody =>
      '选择文件夹之前无法访问任何内容。只共享该文件夹,不会共享其上级目录。';

  @override
  String get sftpThisDeviceStatusOpeningTitle => '正在打开本设备…';

  @override
  String get sftpThisDeviceStatusOpeningBody => '正在设置监听。';

  @override
  String get sftpThisDeviceStatusPausedTitle => 'luma 在后台时已暂停';

  @override
  String get sftpThisDeviceStatusPausedBody => '当你回到此页面时会自动重新启动。';

  @override
  String get sftpThisDeviceStatusReachableTitle => '其他设备可以访问本设备';

  @override
  String get sftpThisDeviceStatusReachableBody => '仅在此页面打开期间有效。';

  @override
  String get sftpThisDeviceStatusUnreachableTitle => '无法访问';

  @override
  String get sftpThisDeviceStatusFailedBody => '无法启动共享。';

  @override
  String get sftpThisDeviceFolderLabel => '共享的文件夹';

  @override
  String get sftpThisDeviceNoFolder => '尚未选择文件夹';

  @override
  String get sftpThisDeviceChange => '更改';

  @override
  String get sftpThisDeviceTermsTitle => '另一台设备可以执行的操作';

  @override
  String get sftpThisDeviceReadOnly => '只读';

  @override
  String get sftpThisDeviceReadWrite => '读写';

  @override
  String get sftpThisDeviceReadOnlyHelp => '可以浏览和下载,本设备上的内容不会改变。';

  @override
  String get sftpThisDeviceReadWriteHelp => '还可以在共享文件夹中上传、重命名和删除。';

  @override
  String get sftpThisDeviceAskApproval => '允许设备接入前先询问我';

  @override
  String get sftpThisDeviceAskApprovalSub => '即使密码正确,也需要你逐一批准每台设备。';

  @override
  String get sftpThisDeviceRestartNote => '更改其中任一设置都会重启监听,因此当前所有已连接的设备都会断开。';

  @override
  String get sftpThisDeviceEmptyClients => '尚无设备读取此文件夹。请在另一台设备连接期间保持此页面打开。';

  @override
  String get sftpThisDeviceLifetimeNote =>
      '本设备仅在此页面打开时可以访问。返回或将 luma 切换到后台,监听即会关闭,所有已连接的设备都会在传输中途断开。如果需要在做其他事情时保持传输,请改用“共享”标签页。两台设备会根据配对密码协商出密钥,并对彼此之间的所有内容加密;luma 的服务器不参与其中,也永远看不到文件夹、密码或文件。';

  @override
  String get sftpHostKeyChangedTitle => '此服务器的密钥已更改';

  @override
  String get sftpHostKeyUnknownTitle => '未知的服务器密钥';

  @override
  String sftpHostKeyChangedBody(String host) {
    return '之前为 $host 信任的是另一个密钥。可能是服务器被重建，也可能是有人在冒充它。除非你确定服务器已更改，否则请勿继续。';
  }

  @override
  String sftpHostKeyUnknownBody(String host) {
    return 'luma 以前从未连接过 $host。请将指纹与服务器上的指纹核对，然后决定是否信任。';
  }

  @override
  String get sftpPreviouslyTrusted => '之前信任的密钥';

  @override
  String get sftpTrustNewKey => '信任新密钥';

  @override
  String get sftpTrustAndConnect => '信任并连接';

  @override
  String get sftpConnect => '连接';

  @override
  String get sftpShow => '显示';

  @override
  String get sftpHide => '隐藏';

  @override
  String get sftpRememberForSite => '为此站点记住';

  @override
  String get sftpEncryptedLocalNote => '在此设备上加密。绝不会上传到任何地方。';

  @override
  String sftpConnectToDevice(String deviceName) {
    return '连接到 $deviceName';
  }

  @override
  String get sftpPortRangeError => '端口必须是 1 到 65535 之间的数字。';

  @override
  String sftpPairingPasswordRequired(String deviceName) {
    return '请输入 $deviceName 上显示的配对密码。';
  }

  @override
  String sftpQuickConnectFound(String address) {
    return '在此网络的 $address 找到。请输入那台设备“共享”标签页或“本设备”页面上显示的端口和配对密码。';
  }

  @override
  String get sftpPortLabel => '端口';

  @override
  String get sftpPairingPasswordLabel => '配对密码';

  @override
  String get sftpRememberDevicePassword => '为此设备记住密码';

  @override
  String sftpDeleteOneTitle(String name) {
    return '删除 $name？';
  }

  @override
  String sftpDeleteManyTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '删除 $count 项？',
    );
    return '$_temp0';
  }

  @override
  String get sftpDeleteRemoteWarning => '这将在服务器上删除它们。文件夹及其中的所有内容都会被删除，且无法撤销。';

  @override
  String get sftpDeleteLocalWarning => '这将在此设备上删除它们。无法撤销。';

  @override
  String sftpPermissionsTitle(String name) {
    return '$name 的权限';
  }

  @override
  String get sftpPermissionsMode => '模式';

  @override
  String get sftpPermissionsHelper => '八进制（755）或符号格式（rwxr-xr-x）';

  @override
  String get sftpPermissionsInvalid => '无效的模式。';

  @override
  String get sftpLocalAppStorage => '应用存储';

  @override
  String get sftpLocalHome => '主目录';

  @override
  String sftpDropUploadTo(String name) {
    return '上传到 $name';
  }

  @override
  String get sftpDropDownloadHere => '下载到此处';

  @override
  String get sftpFolderEmpty => '此文件夹为空。';

  @override
  String get sftpNothingToShow => '没有可显示的内容。';

  @override
  String get sftpUpOneFolder => '上一级文件夹';

  @override
  String get sftpPlaces => '位置';

  @override
  String get sftpHomeFolder => '主文件夹';

  @override
  String get sftpNewFolder => '新建文件夹';

  @override
  String sftpSelectedOfCount(int selected, int count) {
    return '已选择 $selected / $count 项';
  }

  @override
  String sftpItemCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 项',
    );
    return '$_temp0';
  }

  @override
  String sftpSelectEntry(String name) {
    return '选择 $name';
  }

  @override
  String sftpCouldNotFindStartFolder(String error) {
    return '找不到可以开始的文件夹。$error';
  }

  @override
  String sftpCouldNotOpenFolder(String error) {
    return '无法打开此文件夹。$error';
  }

  @override
  String sftpCouldNotListFolder(String error) {
    return '无法列出此文件夹的内容。$error';
  }

  @override
  String sftpPairingPasswordFor(String name) {
    return '$name 的配对密码';
  }

  @override
  String sftpPasswordFor(String name) {
    return '$name 的密码';
  }

  @override
  String sftpPassphraseFor(String name) {
    return '$name 的密码短语';
  }

  @override
  String get sftpTypeDevicePasswordHint => '输入那台设备“共享”标签页上显示的密码。';

  @override
  String sftpSigningInAs(String username, String host) {
    return '以 $username 身份登录 $host。';
  }

  @override
  String sftpWaitingForApproval(String host) {
    return '等待 $host 上的用户允许此设备…';
  }

  @override
  String get sftpConnectionClosed => '与服务器的连接已关闭。';

  @override
  String sftpConnectionClosedWithReason(String reason) {
    return '连接已关闭：$reason';
  }

  @override
  String get sftpNothingToUpload => '没有可上传的内容。';

  @override
  String sftpQueuedForUpload(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已将 $count 项加入上传队列。',
    );
    return '$_temp0';
  }

  @override
  String get sftpNothingToDownload => '没有可下载的内容。';

  @override
  String sftpQueuedForDownload(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已将 $count 项加入下载队列。',
    );
    return '$_temp0';
  }

  @override
  String sftpCouldNotOpenName(String name, String message) {
    return '无法打开 $name。$message';
  }

  @override
  String get sftpFolderNameLabel => '文件夹名称';

  @override
  String get sftpCreate => '创建';

  @override
  String sftpCouldNotCreateFolder(String error) {
    return '无法创建文件夹。$error';
  }

  @override
  String get sftpNewNameLabel => '新名称';

  @override
  String sftpCouldNotRename(String name, String error) {
    return '无法重命名 $name。$error';
  }

  @override
  String sftpCouldNotDeleteAll(String error) {
    return '无法删除全部内容。$error';
  }

  @override
  String sftpCouldNotChangePermissions(String error) {
    return '无法更改权限。$error';
  }

  @override
  String sftpUploadLabel(String target) {
    return '上传 $target';
  }

  @override
  String sftpDownloadLabel(String target) {
    return '下载 $target';
  }

  @override
  String sftpDeleteLabel(String target) {
    return '删除 $target';
  }

  @override
  String get sftpPermissions => '权限';

  @override
  String get sftpOpenSettingsSync => '打开“设置”→“同步与账户”来设置此设备。';

  @override
  String get sftpAddToSharedFolder => '添加到共享文件夹';

  @override
  String sftpNameInShare(String name) {
    return '$name 已在共享文件夹中。';
  }

  @override
  String sftpItemsInShare(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 项已在共享文件夹中。',
    );
    return '$_temp0';
  }

  @override
  String sftpFolderAt(String path) {
    return '文件夹位于 $path';
  }

  @override
  String get sftpShareDeleteWarning => '下次连接时，它们也会从你其他设备的共享文件夹中消失。';

  @override
  String get sftpSiteManager => '已保存的连接';

  @override
  String get sftpDisconnect => '断开连接';

  @override
  String get sftpHostThisDevice => '共享本设备';

  @override
  String get sftpMyDevices => '我的设备';

  @override
  String get sftpServers => '连接';

  @override
  String get sftpHost => '共享';

  @override
  String get sftpSharingFolderNote => '正在共享文件夹——任何拥有配对密码的设备都可以连接。';

  @override
  String get sftpHostIdleNote => '让另一台设备通过 Wi-Fi 打开本设备上的文件夹。';

  @override
  String get sftpDevicesNote => '一个文件夹，通过你的网络在你自己的设备之间镜像同步。';

  @override
  String get sftpServersNote => '打开服务器或你其他设备上的文件。';

  @override
  String sftpConnectedTo(String endpoint) {
    return '已连接到 $endpoint';
  }

  @override
  String get sftpThisDevice => '本设备';

  @override
  String get sftpSharedFolder => '共享文件夹';

  @override
  String sftpShareItems(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '共享 $count 项',
    );
    return '$_temp0';
  }

  @override
  String sftpUploadItems(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '上传 $count 项',
    );
    return '$_temp0';
  }

  @override
  String sftpDownloadItems(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '下载 $count 项',
    );
    return '$_temp0';
  }

  @override
  String get sftpTabServer => '服务器';

  @override
  String get sftpTabQueue => '队列';

  @override
  String sftpQueueWithCount(int count) {
    return '队列（$count）';
  }

  @override
  String get sftpPutInShare => '将所选文件放入共享文件夹';

  @override
  String get sftpUploadSelected => '上传所选文件';

  @override
  String get sftpDownloadSelected => '下载所选文件';

  @override
  String get sftpUpsellTitle => 'SFTP 包含在 Orbit 和 Nova 中';

  @override
  String get sftpUpsellBody =>
      '使用主机地址、用户名、密码和端口连接到你自己的服务器，同时浏览两侧并拖放文件。连接直接从本设备到你的服务器，不经过任何 luma 服务器。';

  @override
  String sftpUpgradeTo(String plan) {
    return '升级到 $plan';
  }

  @override
  String get sftpQueueNothingQueued => '队列中没有内容。在两侧之间拖动文件，或选中一些文件后使用传输箭头。';

  @override
  String get sftpQueueTransferring => '正在传输';

  @override
  String get sftpQueueTitle => '传输队列';

  @override
  String get sftpQueueRetryAll => '全部重试';

  @override
  String sftpQueueFilesLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '剩余 $count 个文件',
    );
    return '$_temp0';
  }

  @override
  String sftpQueueFailedCount(int count) {
    return '$count 个失败';
  }

  @override
  String get sftpQueueIdle => '空';

  @override
  String get sftpQueueAllDone => '全部完成';

  @override
  String get sftpQueueWaiting => '等待中';

  @override
  String sftpQueueRunningDetail(String done, String total, String rate) {
    return '$done / $total · $rate';
  }

  @override
  String get sftpQueueStopped => '已停止';

  @override
  String get sftpQueueFailed => '失败';

  @override
  String get sftpErrNoHostName => '此站点没有主机名。';

  @override
  String sftpErrCouldNotReachHost(String host, String port, String reason) {
    return '无法连接到端口 $port 上的 $host。\n$reason';
  }

  @override
  String sftpErrConnectTimedOut(String host, String port) {
    return '连接端口 $port 上的 $host 超时。';
  }

  @override
  String get sftpErrHostKeyNotAccepted => '服务器的密钥未被接受，因此未向其发送任何内容。';

  @override
  String sftpErrNoSftpChannel(String error) {
    return '已登录，但服务器未能打开 SFTP 通道。其 SSH 服务可能禁用了 SFTP 子系统。\n($error)';
  }

  @override
  String get sftpErrKeyAuthNoFile => '此站点设置为密钥认证，但未选择密钥文件。';

  @override
  String sftpErrKeyNotFound(String path) {
    return '在 $path 未找到私钥';
  }

  @override
  String sftpErrKeyReadFailed(String error) {
    return '无法读取私钥。\n($error)';
  }

  @override
  String get sftpErrKeyPassphraseRequired => '此私钥受口令保护。';

  @override
  String get sftpErrPassphraseWrong => '该口令无法解锁此私钥。';

  @override
  String sftpErrNotPrivateKey(String error) {
    return 'luma 无法读取该文件，它不是私钥。\n($error)';
  }

  @override
  String sftpErrKeyRejected(String username) {
    return '服务器拒绝了 $username 的该密钥。';
  }

  @override
  String get sftpErrPasswordRejected => '服务器拒绝了该用户名或密码。';

  @override
  String sftpErrSignInAborted(String message) {
    return '服务器在登录过程中关闭了连接。\n$message';
  }

  @override
  String sftpErrCouldNotSignIn(String host, String error) {
    return '无法登录到 $host。\n$error';
  }

  @override
  String get sftpTransferCancelled => '传输已取消';

  @override
  String get sftpSiteSnapshotInvalid => '无效的 SFTP 站点快照。';

  @override
  String get sftpNearbyTitle => '附近的设备';

  @override
  String get sftpNearbyEmpty =>
      '目前没有其他 luma 设备在共享。在另一台设备上打开此插件并进入“共享”，它就会出现在这里。';

  @override
  String sftpNearbyOtherVersion(String address) {
    return '$address · 运行的 luma 版本不同，请两端都更新后再连接';
  }

  @override
  String get sftpSiteNew => '添加连接';

  @override
  String get sftpTitle => '文件传输';

  @override
  String get sftpStartTitle => '你想做什么？';

  @override
  String get sftpStartSubtitle => '选择一项开始，之后随时可以回来使用其他功能。';

  @override
  String get sftpStartServerTitle => '打开服务器上的文件';

  @override
  String get sftpStartServerBody => '你有网站主机、NAS 或树莓派的地址、用户名和密码。';

  @override
  String get sftpStartDeviceTitle => '打开我另一台设备上的文件';

  @override
  String get sftpStartDeviceBody => '浏览笔记本、电脑或手机上的文件夹，那台设备也需要打开 luma。';

  @override
  String get sftpStartShareTitle => '让另一台设备打开本设备上的文件';

  @override
  String get sftpStartShareBody => '选择一个文件夹，然后在另一台设备上输入本设备显示的信息。';

  @override
  String get sftpStartSyncTitle => '让一个文件夹在我所有设备上保持一致';

  @override
  String get sftpStartSyncBody => '放进去的任何内容都会出现在同一网络中你的其他 luma 设备上。';

  @override
  String get sftpThisDeviceTooltip => '显示另一台设备连接到本设备所需的信息';

  @override
  String get sftpSiteManagerTitle => '已保存的连接';

  @override
  String get sftpSiteManagerSubtitle => '你打开文件的位置，仅保存在本设备上。';

  @override
  String get sftpPrivacyNote =>
      '文件直接从本设备传到另一端，不经过任何 luma 服务器；已保存的密码在本设备上加密保存，从不同步。';

  @override
  String get sftpPasswordSavedTooltip => '密码已保存，并在本设备上加密';

  @override
  String get sftpEditSiteTooltip => '编辑';

  @override
  String get sftpRemoveSiteTooltip => '移除';

  @override
  String get sftpEditSiteTitle => '编辑连接';

  @override
  String get sftpChoosePrivateKey => '选择私钥';

  @override
  String get sftpErrHostRequired => '需要填写主机名或 IP 地址。';

  @override
  String get sftpErrUsernameRequired => '需要填写用户名。';

  @override
  String get sftpErrKeyFileRequired => '请选择用于登录的私钥文件。';

  @override
  String get sftpEndpointQuestion => '你要连接到什么？';

  @override
  String get sftpTransportSshServer => '服务器';

  @override
  String get sftpTransportLumaDevice => '另一台 luma 设备';

  @override
  String get sftpLumaDeviceHint =>
      '你自己打开了 luma 的笔记本、电脑或手机。在那台设备上进入“共享”（或“本设备”），抄下地址、端口和配对密码。';

  @override
  String get sftpSshServerHint =>
      '通过 SSH 登录的网站主机、NAS、树莓派或其他电脑。管理它的人会给你地址、用户名和密码。';

  @override
  String get sftpSiteNameHintLuma => '我的笔记本';

  @override
  String get sftpSiteNameHintServer => '我的 VPS';

  @override
  String get sftpSiteFieldHost => '服务器地址';

  @override
  String get sftpSiteHostHint => 'example.com 或 203.0.113.10';

  @override
  String get sftpSignInWith => '登录方式';

  @override
  String get sftpSignInSshKey => 'SSH 密钥';

  @override
  String get sftpPairingPasswordHelper => '该设备当前显示的密码。';

  @override
  String get sftpKeyPassphrase => '密钥口令';

  @override
  String get sftpKeyPassphraseHelper => '如果密钥没有口令，请留空。';

  @override
  String get sftpSaveDeviceSecret => '为此设备保存配对密码';

  @override
  String get sftpSaveKeyPassphrase => '为此站点保存口令';

  @override
  String get sftpSaveSitePassword => '为此站点保存密码';

  @override
  String get sftpSaveDeviceSecretNote => '在本设备上加密保存，但对方设备每次开始托管时都会更改此密码。';

  @override
  String get sftpSaveSiteSecretNote => '在本设备上加密保存。取消勾选后，每次连接时 luma 都会询问。';

  @override
  String get sftpOpenFolderOnConnect => '从此文件夹开始';

  @override
  String get sftpLumaFolderHint => '/photos（可选）';

  @override
  String get sftpSftpFolderHint => '/var/www（可选）';

  @override
  String get sftpSaveSite => '保存';

  @override
  String get sftpNoKeyChosen => '未选择私钥';

  @override
  String sftpShareCouldNotAdd(String name, String error) {
    return '无法添加 $name：$error';
  }

  @override
  String get sftpShareOutOfStep => '传输出现错位，将重新开始。';

  @override
  String get sftpShareMismatch => '收到的副本与原件不一致，将重新获取。';

  @override
  String get sftpShareDeviceWentAway => '设备已断开。';

  @override
  String sftpShareSummary(int count, String size) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个文件',
    );
    return '$_temp0 · $size';
  }

  @override
  String get sftpShareFolderTitle => '共享文件夹';

  @override
  String sftpShareSelectedCount(int count) {
    return '已选择 $count 项';
  }

  @override
  String sftpShareSummaryOnEveryDevice(String summary) {
    return '$summary · 每台设备上都有';
  }

  @override
  String get sftpShareDeleteEverywhere => '在所有设备上删除';

  @override
  String get sftpShareAddFiles => '添加文件';

  @override
  String get sftpShareOpenFolderHere => '在此设备上打开文件夹';

  @override
  String get sftpShareRescan => '重新扫描';

  @override
  String get sftpShareDropToShare => '松开即可共享';

  @override
  String get sftpShareNothingYet => '尚未共享任何内容';

  @override
  String get sftpShareEmptyHint =>
      '从左侧拖入文件，或使用 +。这里的所有内容都会出现在你其他设备的同一文件夹中，直接通过你的网络发送，从不经过 luma 服务器。';

  @override
  String get sftpShareOpen => '打开';

  @override
  String get sftpShareLookingForDevices =>
      '正在本网络上查找你的其他设备。请在其中一台上打开 luma，并登录同一账户。';

  @override
  String get sftpShareSyncOff => '设备同步已关闭。请在“设置 → 同步与账户”中开启，以连接你的其他设备。';

  @override
  String sftpShareFilesToGo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '还剩 $count 个文件',
    );
    return '$_temp0';
  }

  @override
  String get sftpShareUpToDate => '已是最新';

  @override
  String sftpShareWaitingForReturn(int count) {
    return '$count 项等待其重新上线';
  }

  @override
  String get sftpShareNotOnNetwork => '不在本网络上';

  @override
  String get sftpShareFailed => '失败';

  @override
  String sftpShareFromDevice(String device) {
    return '来自 $device';
  }

  @override
  String sftpShareToDevice(String device) {
    return '发送到 $device';
  }

  @override
  String get sftpShareSignInFirstTitle => '请先在两台设备上登录';

  @override
  String get sftpShareSignInFirstBody =>
      '共享文件夹通过你自己的网络，在登录同一 luma 账户的设备之间直接传输文件。请在每台设备的“设置 → 同步与账户”中设置设备同步，然后再回到这里。';

  @override
  String get sftpShareOpenSettings => '打开设置';

  @override
  String get sendToDevicesTitle => '发送到你的设备';

  @override
  String sendToDevicesItemCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 项',
    );
    return '$_temp0';
  }

  @override
  String get sendToDevicesFolderLabel => '共享文件夹中的文件夹';

  @override
  String get sendToDevicesFolderHint => '留空则放在最上层';

  @override
  String sendToDevicesCopying(int done, int total) {
    return '正在复制 $done/$total…';
  }

  @override
  String get sendToDevicesNoneReadable => '这些内容都无法在此设备上读取。';

  @override
  String sendToDevicesOnTheWay(int count, int deviceCount) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个文件',
    );
    String _temp1 = intl.Intl.pluralLogic(
      deviceCount,
      locale: localeName,
      other: '$deviceCount 台设备',
    );
    return '$_temp0正在发往你的其他$_temp1。';
  }

  @override
  String sendToDevicesQueued(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个文件',
    );
    return '$_temp0已准备好 — 一旦此网络上有其他设备，就会发送过去。';
  }

  @override
  String get sendToDevicesNoPeers =>
      '此网络上暂时没有其他设备。你发送的内容会先放在共享文件夹中，一旦有设备出现就会发送过去。';

  @override
  String get sendToDevicesSyncOff =>
      '设备同步已关闭。请在“设置”→“同步与账户”中打开，你的其他设备就能接收这些内容。';

  @override
  String get sendToDevicesHere => '在线';

  @override
  String get sendToDevicesAway => '离线';

  @override
  String get sendToDevicesUnavailable =>
      '此设备上没有运行共享文件夹。它随 Orbit 和 Nova 提供，需要在此设备和你要发送到的设备上，于“设置”→“同步与账户”中开启设备同步。';

  @override
  String get bingoExportSaveTitle => '将 BINGO 卡片保存为 PDF';

  @override
  String bingoExportCardNumber(String number) {
    return '卡片 $number';
  }

  @override
  String get bingoExportInstructions => '横、竖或斜线连成五个即可。';

  @override
  String get bingoExportFree => '免费';

  @override
  String get bingoExportFooter => '小游戏  /  BINGO';

  @override
  String get bingoExportEncodeFailed => '无法编码 BINGO 卡片。';

  @override
  String get cardGamesHandHighCard => '高牌';

  @override
  String get cardGamesHandOnePair => '一对';

  @override
  String get cardGamesHandTwoPair => '两对';

  @override
  String get cardGamesHandThreeOfKind => '三条';

  @override
  String get cardGamesHandStraight => '顺子';

  @override
  String get cardGamesHandFlush => '同花';

  @override
  String get cardGamesHandFullHouse => '葫芦';

  @override
  String get cardGamesHandFourOfKind => '四条';

  @override
  String get cardGamesHandStraightFlush => '同花顺';

  @override
  String get cardGamesBjPushBlackjack => '平局 — 双方都是 21 点。';

  @override
  String get cardGamesBjPlayerBlackjack => '21 点！你赢了。';

  @override
  String get cardGamesBjDealerBlackjack => '庄家是 21 点。';

  @override
  String get cardGamesBjBust => '爆牌 — 庄家获胜。';

  @override
  String get cardGamesBjPlayerWins => '你赢了这一局！';

  @override
  String get cardGamesBjPushTie => '平局。';

  @override
  String get cardGamesBjDealerWins => '这一局庄家获胜。';

  @override
  String cardGamesPokerPlayerWins(String yours, String theirs) {
    return '你赢了！$yours胜过$theirs。';
  }

  @override
  String cardGamesPokerDealerWins(String yours, String theirs) {
    return '庄家获胜。$theirs胜过$yours。';
  }

  @override
  String cardGamesPokerPush(String hand) {
    return '平局 — 双方都是$hand。';
  }

  @override
  String get cardGamesPatienceStart => '翻一张牌，或点击正面朝上的牌来选中它。';

  @override
  String get cardGamesPatienceDrawn => '点击翻出的牌，然后点击一列或基础堆。';

  @override
  String get cardGamesPatienceRecycled => '牌堆已回收。请再次翻牌。';

  @override
  String get cardGamesPatienceChooseTarget => '选择一列或基础堆。';

  @override
  String get cardGamesPatienceChooseAnother => '选择另一列，或把最上面的牌移到基础堆。';

  @override
  String get cardGamesPatienceChooseColumn => '选择一列。';

  @override
  String get cardGamesPatienceOnlyKing => '只有 K 可以放到空列上。';

  @override
  String get cardGamesPatienceBuildDown => '按点数递减排列，红黑交替。';

  @override
  String get cardGamesPatienceNiceMove => '走得好！继续堆砌基础堆。';

  @override
  String get cardGamesPatienceWon => '你赢得了接龙！';

  @override
  String get cardGamesPatienceMoved => '已将牌移到基础堆。';

  @override
  String get cardGamesPatienceFoundationRule => '基础堆从 A 开始，按花色依次堆叠。';

  @override
  String get cardGamesTableTitle => '牌桌';

  @override
  String get cardGamesAllGames => '全部游戏';

  @override
  String get cardGamesBackToTable => '返回牌桌';

  @override
  String get cardGamesHeader => '小游戏  /  纸牌游戏';

  @override
  String get cardGamesNewGame => '新游戏';

  @override
  String get cardGamesDealer => '庄家';

  @override
  String get cardGamesYouSeat => '你 • 1 号座位';

  @override
  String get cardGamesPullUpChair => '请入座';

  @override
  String get cardGamesWhatToPlay => '你想玩什么？';

  @override
  String get cardGamesLobbyBlurb => '安静的牌桌、崭新的牌组，还有为你预留的座位。';

  @override
  String get cardGamesPoker => '扑克';

  @override
  String get cardGamesPokerBlurb => '留住最好的牌，击败庄家。';

  @override
  String get cardGamesFiveCardDraw => '五张牌抽换';

  @override
  String get cardGamesBlackjack => '21 点';

  @override
  String get cardGamesBlackjackType => '凑出 21 点';

  @override
  String get cardGamesBlackjackBlurb => '要牌或停牌，与庄家对决。';

  @override
  String get cardGamesPatience => '接龙';

  @override
  String get cardGamesSolitaire => '单人纸牌';

  @override
  String get cardGamesPatienceBlurb => '按花色堆满四个基础堆。';

  @override
  String get cardGamesDealerHand => '庄家手牌';

  @override
  String get cardGamesYourHand => '你的手牌';

  @override
  String cardGamesDealerTotal(int total) {
    return '庄家：$total';
  }

  @override
  String cardGamesDealerShowing(int total) {
    return '庄家：$total + ?';
  }

  @override
  String cardGamesYouTotal(int total) {
    return '你：$total';
  }

  @override
  String get cardGamesHit => '要牌';

  @override
  String get cardGamesStand => '停牌';

  @override
  String get cardGamesDealAgain => '再发一局';

  @override
  String get cardGamesBlackjackHint =>
      '在不超过 21 点的前提下比庄家更接近 21 点。A 可算作 1 或 11 点。';

  @override
  String get cardGamesHold => '保留';

  @override
  String get cardGamesDrawCards => '抽牌';

  @override
  String get cardGamesPokerHint => '点击牌可保留，然后抽牌一次。庄家也会抽一次。五张牌中最大的牌型获胜。';

  @override
  String get cardGamesPatienceSection => '接龙 • 每次翻一张';

  @override
  String get cardGamesStock => '牌堆';

  @override
  String get cardGamesWaste => '弃牌堆';

  @override
  String cardGamesFoundation(String number) {
    return '基$number';
  }

  @override
  String get cardGamesPatienceHint => '按红黑交替向下移动牌。空列只能放 K。按花色从 A 堆到 K。';

  @override
  String get smallGamesTitle => '小游戏';

  @override
  String get smallGamesChooseGame => '选择一个游戏开始玩。';

  @override
  String get smallGamesBingoName => '宾果';

  @override
  String get smallGamesBingoDescription => '从摇奖笼中抽取号码，并制作可打印的卡片。';

  @override
  String get smallGamesOpenBingo => '打开宾果';

  @override
  String get smallGamesCardGamesName => '纸牌游戏';

  @override
  String get smallGamesCardGamesDescription => '坐到赌场牌桌旁，玩扑克、21点或接龙。';

  @override
  String get smallGamesOpenCardGames => '打开纸牌游戏';

  @override
  String get smallGamesAllGames => '所有游戏';

  @override
  String smallGamesCalledCount(int count) {
    return '已叫 $count / 75';
  }

  @override
  String get smallGamesEnterQuantity => '请输入 1 到 500 之间的数字。';

  @override
  String smallGamesSavedCards(int count, String path) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已将 $count 张卡片保存到 $path',
    );
    return '$_temp0';
  }

  @override
  String smallGamesExportFailed(String error) {
    return '无法导出卡片：$error';
  }

  @override
  String get smallGamesCageTitle => '摇奖笼';

  @override
  String get smallGamesCageSubtitle => '抽取一个球来叫出下一个号码。';

  @override
  String get smallGamesReady => '准备';

  @override
  String get smallGamesDrawNextBall => '抽取下一个球';

  @override
  String get smallGamesAllBallsDrawn => '所有球已抽完';

  @override
  String get smallGamesNewGame => '新游戏';

  @override
  String get smallGamesCalledNumbers => '已叫号码';

  @override
  String get smallGamesCalledNumbersHint => '每个已叫出的球都会保持高亮。';

  @override
  String get smallGamesRecentDraws => '最近抽取';

  @override
  String get smallGamesNoNumbersYet => '还没有叫出任何号码。';

  @override
  String get smallGamesExportTitle => '导出宾果卡片';

  @override
  String get smallGamesExportDescription =>
      '生成一个可打印的 PDF，包含唯一的 5×5 卡片，每页以 2×2 排列四张。最后一页可以少于四张。每张卡片中央都是免费格。';

  @override
  String get smallGamesNumberOfCards => '卡片数量';

  @override
  String get smallGamesExportPdf => '导出 PDF';

  @override
  String smallGamesOpenGame(String name) {
    return '打开$name';
  }

  @override
  String get smallGamesMinesName => '雷区';

  @override
  String get smallGamesMinesDescription => '清空棋盘，不要踩到任何地雷。';

  @override
  String get smallGamesSnakeName => '贪吃蛇';

  @override
  String get smallGamesSnakeDescription => '引导不断变长的蛇去吃食物，别撞墙也别咬到自己。';

  @override
  String get smallGamesMemoryName => '记忆配对';

  @override
  String get smallGamesMemoryDescription => '每次翻开两张牌，找出所有配对。';

  @override
  String get smallGamesFourName => '四子连珠';

  @override
  String get smallGamesFourDescription => '与电脑轮流落子，率先连成四子即获胜。';

  @override
  String smallGamesMinesLeft(int count) {
    return '剩余 $count 颗地雷';
  }

  @override
  String get smallGamesMinesHint =>
      '点击揭开方格。长按、右键或使用插旗模式来标记地雷。第一次点击总是安全的；点击周围地雷已全部标记的数字会打开相邻方格。';

  @override
  String get smallGamesMinesWon => '棋盘已清空，玩得好！';

  @override
  String get smallGamesMinesLost => '轰！你踩到地雷了。';

  @override
  String get smallGamesEasy => '简单';

  @override
  String get smallGamesMedium => '中等';

  @override
  String get smallGamesHard => '困难';

  @override
  String get smallGamesFlagMode => '插旗模式';

  @override
  String smallGamesScore(int score, int best) {
    return '得分 $score · 最高 $best';
  }

  @override
  String get smallGamesStart => '开始';

  @override
  String get smallGamesPause => '暂停';

  @override
  String get smallGamesResume => '继续';

  @override
  String smallGamesSnakeOver(int score) {
    return '游戏结束，你得了 $score 分。';
  }

  @override
  String get smallGamesSnakeHint => '使用方向键或 WASD，或下方按钮操作。空格键暂停。蛇越长速度越快。';

  @override
  String get smallGamesUp => '上';

  @override
  String get smallGamesDown => '下';

  @override
  String get smallGamesLeft => '左';

  @override
  String get smallGamesRight => '右';

  @override
  String smallGamesMemoryProgress(int found, int total, int moves) {
    return '$found / $total 对 · $moves 步';
  }

  @override
  String smallGamesMemoryWon(int moves) {
    return '用 $moves 步找出了所有配对！';
  }

  @override
  String get smallGamesMemoryHint => '翻开两张牌。配对成功的牌保持翻开，不匹配则翻回去。';

  @override
  String get smallGamesYourTurn => '轮到你了';

  @override
  String get smallGamesYouWin => '你赢了！';

  @override
  String get smallGamesComputerWins => '电脑获胜。';

  @override
  String get smallGamesDraw => '平局。';

  @override
  String get smallGamesYou => '你';

  @override
  String get smallGamesComputer => '电脑';

  @override
  String get smallGamesFourHint => '点击某一列落下棋子。抢在电脑之前横向、纵向或斜向连成四子。';

  @override
  String get smartHomeRefreshLights => '刷新灯具';

  @override
  String get smartHomeSubtitle => '通过此网络上的 DIRIGERA 网关控制宜家灯具。';

  @override
  String get smartHomeIkeaLamp => '宜家灯具';

  @override
  String get smartHomeOffline => '离线';

  @override
  String get smartHomeNoLampsFound => '未找到宜家灯具';

  @override
  String get smartHomeAddLampHint => '请先在 IKEA Home 应用中添加灯具，然后在此处刷新。';

  @override
  String smartHomeLampsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 盏灯',
    );
    return '$_temp0';
  }

  @override
  String get smartHomeConnectHub => '连接 DIRIGERA 网关';

  @override
  String get smartHomeSameNetworkHint => '请确保此设备与网关位于同一个家庭网络中。';

  @override
  String get smartHomeLookingForHubs => '正在查找 DIRIGERA 网关…';

  @override
  String get smartHomeHubsFound => '已找到的网关';

  @override
  String get smartHomeNoHubFound =>
      '未找到网关。请检查 DIRIGERA 是否已开机，并确保此设备与其位于同一个家庭网络中。';

  @override
  String get smartHomeFindMyHub => '查找我的网关';

  @override
  String get smartHomeHideManualAddress => '隐藏手动地址';

  @override
  String get smartHomeEnterIpManually => '手动输入 IP 地址';

  @override
  String get smartHomeHubIpAddress => '网关 IP 地址';

  @override
  String get smartHomeStartPairing => '开始配对';

  @override
  String get smartHomePressHubButton => '请按下 DIRIGERA 网关底部的操作按钮。';

  @override
  String get smartHomePressedButton => '我已按下按钮';

  @override
  String get smartHomePairingExpires => '如果配对超时，请重新开始。';

  @override
  String get smartHomeStartAgain => '重新开始';

  @override
  String get smartHomeConnected => 'DIRIGERA 已连接';

  @override
  String get smartHomeDisconnect => '断开连接';

  @override
  String get smartHomePresetsTitle => '预设';

  @override
  String get smartHomeNewPreset => '新建预设';

  @override
  String get smartHomePresetsEmpty => '保存一组灯具及其亮度和颜色，然后在这里一键开启。';

  @override
  String get smartHomePresetsTapHint => '点击预设即可开启其中的灯具。';

  @override
  String smartHomeEditPreset(String name) {
    return '编辑 $name';
  }

  @override
  String smartHomePresetApplied(String name) {
    return '已应用“$name”。';
  }

  @override
  String get smartHomeNewPresetTitle => '新建预设';

  @override
  String get smartHomeEditPresetTitle => '编辑预设';

  @override
  String get smartHomeDeletePresetTitle => '删除预设？';

  @override
  String smartHomeDeletePresetBody(String name) {
    return '“$name”将被删除，你的灯具不会有任何变化。';
  }

  @override
  String get smartHomePresetNameLabel => '预设名称';

  @override
  String get smartHomePresetNameHint => '晚间';

  @override
  String get smartHomeChooseLamps => '选择此预设要开启的灯具。';

  @override
  String get smartHomeCouldNotSavePreset => '无法保存此预设。';

  @override
  String get smartHomeCouldNotDeletePreset => '无法删除此预设。';

  @override
  String get smartHomeSavingPreset => '正在保存…';

  @override
  String get smartHomeSavePreset => '保存预设';

  @override
  String smartHomeBrightnessPercent(int percent) {
    return '亮度 $percent%';
  }

  @override
  String smartHomeColorIntensityPercent(int percent) {
    return '颜色强度 $percent%';
  }

  @override
  String smartHomeWhiteTemperatureKelvin(int kelvin) {
    return '白色色温 $kelvin K';
  }

  @override
  String get smartHomeNoColorSupport => '此灯具不支持更改颜色。';

  @override
  String get smartHomeColorRed => '红色';

  @override
  String get smartHomeColorOrange => '橙色';

  @override
  String get smartHomeColorGreen => '绿色';

  @override
  String get smartHomeColorBlue => '蓝色';

  @override
  String get smartHomeColorPurple => '紫色';

  @override
  String get smartHomeDefaultHubName => 'DIRIGERA 网关';

  @override
  String get smartHomeEnterHubAddress => '请输入路由器中显示的网关私有 IPv4 地址。';

  @override
  String get smartHomeNoPairingChallenge => '网关未返回配对请求。';

  @override
  String get smartHomeNoAccessToken => '网关未返回访问令牌。';

  @override
  String get smartHomeInvalidDeviceList => '网关设备列表无效。';

  @override
  String get smartHomeHubAddressMustBePrivate => '网关地址必须是私有 IPv4 地址。';

  @override
  String get smartHomeInvalidPresetLamp => '预设中的灯具设置无效。';

  @override
  String get smartHomeLampFallbackName => '宜家灯';

  @override
  String get smartHomePresetsLoadFailed => '无法加载已保存的智能家居预设。';

  @override
  String get smartHomeHubConnectionReadFailed => '无法从安全存储中读取已保存的网关连接。';

  @override
  String get smartHomeDiscoverFailed =>
      '无法在本地网络中搜索 DIRIGERA 网关。请检查本地网络权限后重试，或输入其 IP 地址。';

  @override
  String get smartHomePresetNeedsNameAndLamp => '请为预设命名并至少选择一盏灯。';

  @override
  String get smartHomePresetUnsupportedSettings => '所选灯具包含其不支持的设置。请刷新灯具后重试。';

  @override
  String smartHomePresetSaveFailed(String error) {
    return '无法保存预设。（$error）';
  }

  @override
  String smartHomePresetDeleteFailed(String error) {
    return '无法删除预设。（$error）';
  }

  @override
  String get smartHomeInvalidSnapshot => '无效的智能家居快照。';

  @override
  String get smartHomeLampMissing => '缺少灯具';

  @override
  String smartHomeLampSettingsChanged(String name) {
    return '$name（设置已更改）';
  }

  @override
  String get smartHomeStatusRefreshItem => '状态刷新';

  @override
  String smartHomePresetPartialApply(String name, String lamps) {
    return '预设“$name”未能完全应用：$lamps。';
  }

  @override
  String get smartHomeHubNoResponse =>
      'DIRIGERA 网关没有响应。请确保此设备和网关处于同一家庭网络，然后重新查找网关。访客 Wi-Fi 或 VPN 可能会阻止连接。';

  @override
  String get smartHomeHubUnreachable => '无法连接 DIRIGERA 网关。请检查其连接后重试。';

  @override
  String get spaceColonyLinuxSubtitle => '太空殖民地需要内嵌的 WebView，此平台暂不支持。';

  @override
  String get steamCs2CatalogUnreachable => '无法连接物品目录。请检查网络连接后重试。';

  @override
  String steamCs2CatalogHttpError(int status) {
    return '物品目录返回了错误（HTTP $status）。';
  }

  @override
  String get steamCs2CatalogUnreadable => '物品目录返回了无法读取的内容。';

  @override
  String get steamCs2MarketUnreachable => '无法连接 Steam 社区市场。请检查网络连接后重试。';

  @override
  String get steamCs2MarketRateLimited => 'Steam 社区市场正在限制此设备的请求。请等待几分钟后重试。';

  @override
  String steamCs2MarketHttpError(int status) {
    return 'Steam 社区市场无法为该物品定价（HTTP $status）。';
  }

  @override
  String get steamCs2MarketUnreadable => 'Steam 社区市场返回了无法读取的响应。';

  @override
  String steamCs2OfflineLoadFailed(String error) {
    return '无法加载离线市场存档：$error';
  }

  @override
  String steamCs2OfflineSaveFailed(String error) {
    return '无法保存离线市场设置：$error';
  }

  @override
  String steamCs2InventoryHidden(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '你最近获得的 $count 件物品被 Steam 隐藏。',
    );
    return '$_temp0 Steam 会将处于交易保护期的物品从公开库存中隐藏最多 7 天，保护期结束后 luma 会自动添加它们。';
  }

  @override
  String get steamCs2SignInExplain =>
      'Steam 会在公开库存中隐藏你最近 7 天内获得的物品。登录 Steam 即可立即包含这些物品。你是在 Steam 自己的页面上登录：luma 永远看不到你的密码，登录状态只保存在本设备上。';

  @override
  String get steamCs2SignInButton => '登录 Steam';

  @override
  String get steamCs2PurchaseHistoryExplain =>
      '登录 Steam 即可为库存中匹配的物品导入社区市场购买价格（含购买手续费），查看盈亏。其他货币按当前汇率换算为美元。你手动输入的成本保持不变。礼物、交易和开箱的成本需要手动设置。';

  @override
  String get steamCs2PurchaseHistoryLoading => '正在导入 Steam 购买价格…';

  @override
  String steamCs2PurchaseHistoryFailed(String error) {
    return '购买历史：$error 你的库存和已保存的成本将保留。';
  }

  @override
  String get steamCs2SignOutButton => '退出 Steam';

  @override
  String get steamCs2SessionActive => '已登录 Steam。已包含交易保护中的物品。';

  @override
  String get steamCs2SessionExpired =>
      '你的 Steam 登录已失效，因此只读取了公开库存。重新登录即可包含交易保护中的物品。';

  @override
  String get steamCs2SessionOtherAccount =>
      '你登录的 Steam 账户与此个人资料不同，因此无法读取交易保护中的物品。';

  @override
  String get steamCs2SessionFailed => 'luma 这次无法通过你的 Steam 登录读取，因此使用了公开库存。';

  @override
  String get steamCs2SignedOut => '已退出 Steam。';

  @override
  String get steamCs2SignInWindowNote =>
      '请在下方 Steam 自己的页面上登录。luma 永远看不到你的密码；登录状态只保存在本设备上，仅用于读取你的 CS2 库存。';

  @override
  String steamCs2OfflineSyncFailed(String error) {
    return '无法同步离线市场存档：$error';
  }

  @override
  String steamCs2CatalogUpdateFailed(String error) {
    return '无法更新物品目录：$error';
  }

  @override
  String steamCs2CheckPriceFailed(String error) {
    return '无法查询该价格：$error';
  }

  @override
  String get steamApiEnterIdOrUrl => '请输入你的 Steam ID 或个人资料链接。';

  @override
  String get steamApiNotSteamIdOrUrl =>
      '这看起来不是 Steam ID 或个人资料链接。请使用 17 位数字 ID，或你个人资料的完整链接。';

  @override
  String steamApiUnknownProfile(String vanity) {
    return 'Steam 中没有名为“$vanity”的个人资料。请检查名称，或改为粘贴你的 17 位 Steam ID。';
  }

  @override
  String get steamApiNoGames =>
      'Steam 没有返回任何游戏。请打开 Steam 隐私设置，将“游戏详情”设为公开，然后重试。';

  @override
  String get steamApiRejectedKey =>
      'Steam 拒绝了该 API 密钥。请在“连接”中检查，或在 steamcommunity.com/dev/apikey 生成新密钥。';

  @override
  String get steamApiRateLimited => 'Steam 正在限制此设备的请求。请等待几分钟后重试。';

  @override
  String steamApiUnreachable(String task) {
    String _temp0 = intl.Intl.selectLogic(task, {
      'resolveProfile': '查找该个人资料名称',
      'readLibrary': '读取你的游戏库',
      'readStorePage': '读取该商店页面',
      'searchStore': '搜索商店',
      'other': '完成该操作',
    });
    return '无法连接 Steam 以$_temp0。请检查网络连接后重试。';
  }

  @override
  String steamApiHttpError(String task, int status) {
    String _temp0 = intl.Intl.selectLogic(task, {
      'resolveProfile': '查找该个人资料名称',
      'readLibrary': '读取你的游戏库',
      'readStorePage': '读取该商店页面',
      'searchStore': '搜索商店',
      'other': '完成该操作',
    });
    return 'Steam 无法$_temp0（HTTP $status）。';
  }

  @override
  String steamApiUnreadable(String task) {
    String _temp0 = intl.Intl.selectLogic(task, {
      'resolveProfile': '查找该个人资料名称',
      'readLibrary': '读取你的游戏库',
      'readStorePage': '读取该商店页面',
      'searchStore': '搜索商店',
      'other': '完成该操作',
    });
    return 'Steam 返回了无法读取的响应（$_temp0）。';
  }

  @override
  String get itadApiUnexpectedHistory => 'IsThereAnyDeal 返回了异常的价格历史。';

  @override
  String get itadApiNotConfigured => '服务器管理员尚未设置价格历史。请让其添加 IsThereAnyDeal 密钥。';

  @override
  String get itadApiNeedsAccount => '此功能需要已登录的 luma 账户。请在“设置 → 同步与账户”中登录。';

  @override
  String get itadApiRateLimited => '当前价格历史请求过多。请稍等片刻后重试。';

  @override
  String itadApiUnreachable(String task) {
    String _temp0 = intl.Intl.selectLogic(task, {
      'lookupGame': '查找该游戏',
      'priceHistory': '读取该价格历史',
      'readGame': '读取该游戏',
      'other': '完成该操作',
    });
    return '无法连接 luma 服务器以$_temp0。请检查网络连接后重试。';
  }

  @override
  String itadApiHttpError(String task, int status) {
    String _temp0 = intl.Intl.selectLogic(task, {
      'lookupGame': '查找该游戏',
      'priceHistory': '读取该价格历史',
      'readGame': '读取该游戏',
      'other': '完成该操作',
    });
    return '无法$_temp0（HTTP $status）。';
  }

  @override
  String get steamLibraryNeverPlayed => '从未游玩';

  @override
  String steamLibraryMinutes(int minutes) {
    return '$minutes 分钟';
  }

  @override
  String steamLibraryHours(String hours) {
    return '$hours 小时';
  }

  @override
  String get steamRangeFiveYears => '最近五年';

  @override
  String get steamRangeYear => '最近一年';

  @override
  String get steamRangeSixMonths => '最近六个月';

  @override
  String get steamRangeMonth => '最近一个月';

  @override
  String get steamRangeWeek => '最近一周';

  @override
  String get steamRangeDay => '最近一天';

  @override
  String get steamRepoEnterApiKey => '请输入你的 Steam Web API 密钥。';

  @override
  String steamRepoConnectFailed(String error) {
    return '无法连接到 Steam：$error';
  }

  @override
  String steamRepoRefreshFailed(String error) {
    return '无法刷新你的游戏库：$error';
  }

  @override
  String get cs2CalcSubtitle => '查看扣除市场手续费后，预计存入你 Steam 钱包的金额。';

  @override
  String get cs2CalcBuyerPays => '买家支付';

  @override
  String get cs2CalcCurrency => '货币';

  @override
  String get cs2CalcYouReceive => '你将收到';

  @override
  String get cs2CalcSteamFee => 'Steam 手续费（5%）';

  @override
  String get cs2CalcGameFee => 'CS2 手续费（10%）';

  @override
  String get cs2CalcDisclaimer =>
      '仅为估算。两项手续费分别计算并向下取整到分，每项最低 1 分。Steam 对其他货币的处理方式可能不同。';

  @override
  String get cs2MarketOfflineTitle => '离线时继续保存';

  @override
  String get cs2MarketOfflineSignIn => '登录已获批准的 Orbit 或 Nova 账户即可启用。';

  @override
  String get cs2MarketOfflineLoading => '正在加载共享市场追踪器…';

  @override
  String get cs2MarketOfflineSaving => '正在保存你追踪的商品…';

  @override
  String cs2MarketOfflineIntervalOff(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '启用后，服务器每 $hours 小时检查一次已追踪的饰品。',
    );
    return '$_temp0';
  }

  @override
  String get cs2MarketOfflineScheduled => '已启用服务器定时检查。';

  @override
  String cs2MarketOfflineNextCheck(int hours, String time) {
    return '服务器每 $hours 小时检查一次 · 下次 $time';
  }

  @override
  String get cs2MarketSubtitleLoading => '正在加载物品目录…';

  @override
  String get cs2MarketSubtitleNotLoaded => '物品目录尚未加载。';

  @override
  String cs2MarketSubtitleCatalogued(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已编目 $count 件物品。',
    );
    return '$_temp0';
  }

  @override
  String cs2MarketSubtitleUpdatedDays(int count, int days) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已编目 $count 件物品，$days 天前更新。',
    );
    return '$_temp0';
  }

  @override
  String cs2MarketSubtitleUpdatedHours(int count, int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已编目 $count 件物品，$hours 小时前更新。',
    );
    return '$_temp0';
  }

  @override
  String cs2MarketSubtitleUpdatedJustNow(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已编目 $count 件物品，刚刚更新。',
    );
    return '$_temp0';
  }

  @override
  String get cs2MarketTrackedSettings => '追踪设置';

  @override
  String get cs2MarketCountAsInvestments => '将 CS2 价值计入投资';

  @override
  String get cs2MarketCountAsInvestmentsHint => '将追踪的武器价值计入“财务”和仪表盘。';

  @override
  String get cs2MarketRefreshCatalog => '刷新目录';

  @override
  String get cs2MarketUpdating => '正在更新…';

  @override
  String get cs2MarketRefreshPrices => '刷新价格';

  @override
  String get cs2MarketChecking => '正在检查…';

  @override
  String get cs2MarketBrowse => '浏览';

  @override
  String get cs2MarketTracked => '已追踪';

  @override
  String get cs2MarketSearchTracked => '搜索已追踪的物品：名称、武器、稀有度';

  @override
  String get cs2MarketSearchAny => '搜索任意 CS2 物品：名称、武器、稀有度、武器箱';

  @override
  String get cs2MarketWaitingForSteam => 'Steam 正在限制价格查询。稍后将重试…';

  @override
  String cs2MarketCheckingProgress(int done, int total) {
    return '正在检查价格 — $done/$total';
  }

  @override
  String get cs2MarketDismiss => '关闭';

  @override
  String get cs2MarketCatalogEmpty => '目录为空';

  @override
  String get cs2MarketCatalogEmptyHint => '刷新目录以加载所有 CS2 物品。';

  @override
  String get cs2MarketKeepTyping => '继续输入';

  @override
  String get cs2MarketKeepTypingHint => '一个字母匹配的物品太多，没有参考价值——再多输入几个字符即可缩小范围。';

  @override
  String cs2MarketNoMatch(String query) {
    return '没有与“$query”匹配的物品';
  }

  @override
  String get cs2MarketNoMatchHint => '试试武器名称、稀有度（如“Covert”）或武器箱名称。';

  @override
  String cs2MarketTileLabelCase(String name, String rarity, String caseName) {
    return '$name，$rarity。来自 $caseName';
  }

  @override
  String cs2MarketTileLabelNoCase(String name, String rarity) {
    return '$name，$rarity。无武器箱';
  }

  @override
  String cs2MarketTileLabelCasePinned(
    String name,
    String rarity,
    String caseName,
  ) {
    return '$name，$rarity。来自 $caseName。已置顶';
  }

  @override
  String cs2MarketTileLabelNoCasePinned(String name, String rarity) {
    return '$name，$rarity。无武器箱。已置顶';
  }

  @override
  String get cs2MarketNoCase => '无武器箱';

  @override
  String get cs2MarketPinToTop => '置顶';

  @override
  String get cs2MarketUnpin => '取消置顶';

  @override
  String get cs2TrackListing => '追踪此商品';

  @override
  String get cs2TrackAnotherCopy => '追踪另一件';

  @override
  String get cs2ItemSubtitleAnotherCopy => '用于计算此件盈亏的价格。';

  @override
  String get cs2ItemSubtitleNewListing => '选择磨损等级，以及用于计算盈亏的价格。';

  @override
  String get cs2ItemSetStartingPrice => '设置起始价格';

  @override
  String get cs2ItemEditStartingPrice => '编辑起始价格';

  @override
  String get cs2ItemStartingPriceSubtitle => '用于计算此件盈亏的起始价格。';

  @override
  String get cs2ItemNotFound => '未找到物品';

  @override
  String get cs2ItemNotFoundHint => '它可能已在最近一次目录更新中被移除，请尝试刷新目录。';

  @override
  String get cs2ItemBackToMarket => '返回市场';

  @override
  String get cs2ItemWear => '磨损';

  @override
  String get cs2ItemVariant => '版本';

  @override
  String get cs2ItemNormal => '普通';

  @override
  String get cs2ItemLowestListed => '最低挂牌价';

  @override
  String get cs2ItemCouldNotCheck => '无法检查价格';

  @override
  String get cs2ItemNotCheckedYet => '尚未检查';

  @override
  String cs2ItemMedian(String price) {
    return '中位数 $price';
  }

  @override
  String get cs2ItemCheckNow => '立即检查';

  @override
  String get cs2ItemQuickCheckNotSaved => '这是快速检查，不会保存——追踪此商品即可保存价格历史。';

  @override
  String get cs2ItemStatusNotChecked => '尚未检查。';

  @override
  String get cs2ItemCheckedJustNow => '刚刚检查。';

  @override
  String cs2ItemCheckedMinutes(int minutes) {
    return '$minutes 分钟前检查。';
  }

  @override
  String cs2ItemCheckedHours(int hours) {
    return '$hours 小时前检查。';
  }

  @override
  String cs2ItemCheckedOn(String date) {
    return '检查于 $date。';
  }

  @override
  String cs2ItemTrackedOn(String date) {
    return '追踪于 $date';
  }

  @override
  String cs2ItemYourCopies(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '你的物品（$count）',
    );
    return '$_temp0';
  }

  @override
  String get cs2ItemNoStartingPrice => '未设置起始价格';

  @override
  String get cs2ItemSetPrice => '设置价格';

  @override
  String get cs2ItemClearPrice => '清除价格';

  @override
  String get cs2ItemStopTrackingCopy => '停止追踪此件';

  @override
  String get cs2ItemFactWeapon => '武器';

  @override
  String get cs2ItemFactRarity => '稀有度';

  @override
  String get cs2ItemFactCase => '武器箱';

  @override
  String get cs2ItemFactNoCase => '无武器箱——收藏品或活动物品';

  @override
  String get cs2ItemFactAvailable => '此涂装可用';

  @override
  String get cs2ItemFactSouvenir => '纪念版';

  @override
  String get cs2ItemOpenOnMarket => '在 Steam 市场中打开';

  @override
  String get cs2ChartPriceHistory => '价格历史';

  @override
  String get cs2ChartGainLoss => '盈亏';

  @override
  String get cs2ChartNoReadings => '没有可用的价格读数。';

  @override
  String cs2ChartGainLossUnchanged(String delta) {
    return '在所示读数中，相对起始价格保持在 $delta。';
  }

  @override
  String cs2ChartGainLossBetween(String low, String high) {
    return '在所示读数中，相对起始价格介于 $low 与 $high 之间。';
  }

  @override
  String get cs2ChartOneReading => '目前只有一个读数，趋势至少需要两个。';

  @override
  String cs2ChartUnchangedAcrossCount(String delta, int count) {
    return '在 $count 个读数中保持在 $delta。';
  }

  @override
  String cs2ChartBetweenShown(String low, String high) {
    return '所示读数的价格介于 $low 与 $high 之间。';
  }

  @override
  String cs2ChartUnchangedShown(String price) {
    return '所示读数的价格保持在 $price。';
  }

  @override
  String get cs2ChartBest => '最佳';

  @override
  String get cs2ChartWorst => '最差';

  @override
  String get cs2ChartLowest => '最低';

  @override
  String get cs2ChartHighest => '最高';

  @override
  String get cs2ChartNoHistory => '暂无历史';

  @override
  String get cs2ChartNoHistoryHint =>
      'Steam 市场本身不提供历史价格——追踪此商品后，luma 会从此刻开始记录。';

  @override
  String get cs2ChartNoReadingsInRange => '此范围内没有读数';

  @override
  String get cs2ChartTryWiderRange => '请尝试更长的时间范围，或重新检查价格。';

  @override
  String get steamFreeToPlay => '免费游玩';

  @override
  String get steamFreeToPlaySemantics => '免费游玩。';

  @override
  String get steamPriceNotChecked => '尚未检查';

  @override
  String get steamPriceNotCheckedSemantics => '尚未检查价格。';

  @override
  String get steamPriceChecking => '检查中…';

  @override
  String steamPriceCosts(String price) {
    return '价格 $price。';
  }

  @override
  String get steamTrackAGame => '添加追踪的游戏';

  @override
  String get steamDismiss => '关闭';

  @override
  String get steamAccountSettingsTooltip => 'Steam 账户设置';

  @override
  String get cs2StartPriceEnterValid => '请输入有效的价格。';

  @override
  String get cs2StartPriceGrade => '磨损等级';

  @override
  String get cs2StartPriceGradeHelper => '磨损和价格需一起设置，开始追踪后无法单独修改。';

  @override
  String get cs2StartPriceGradeFixedHelper => '已固定 — 此基准价对应该具体商品。';

  @override
  String get cs2StartPriceStartingPrice => '起始价格';

  @override
  String get cs2StartPriceStartingPriceHelper =>
      '您的购入价，或用于计算盈亏的价格，不从 Steam 获取。';

  @override
  String get cs2TrackedEmptyTitle => '尚未追踪任何物品';

  @override
  String get cs2TrackedEmptySubtitle =>
      '在“浏览”中追踪一件物品即可开始监控其价格，它会显示在这里与其他追踪项目一起。';

  @override
  String cs2TrackedNoMatchTitle(String query) {
    return '没有与“$query”匹配的追踪项目';
  }

  @override
  String get cs2TrackedNoMatchSubtitle => '请尝试其他武器名称或稀有度。';

  @override
  String get cs2TrackedTotalValue => '总价值';

  @override
  String cs2TrackedCopiesTracked(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 件已追踪',
    );
    return '$_temp0';
  }

  @override
  String cs2TrackedQuantity(int count) {
    return '×$count';
  }

  @override
  String get cs2TrackedSetCost => '设置购买价或钥匙成本';

  @override
  String get cs2TrackedSetCostEach => '设置每件的成本';

  @override
  String get cs2TrackedRemove => '停止追踪';

  @override
  String get cs2TrackedRemoveOne => '移除一件';

  @override
  String cs2TrackedRemoveAll(int count) {
    return '移除全部 $count 件';
  }

  @override
  String cs2MarketPausedUntil(String time) {
    return 'Steam 正在限制价格查询，将于 $time 自动恢复。';
  }

  @override
  String cs2MarketBackfilling(int done, int total) {
    return '正在加载 Steam 价格历史：$done / $total';
  }

  @override
  String cs2TrackedGainLossCoverage(int withStart, int total) {
    return '盈亏仅统计设置了起始价格的 $withStart/$total 件。';
  }

  @override
  String get cs2NoWearVariants => '无磨损变体';

  @override
  String get cs2RangeAll => '全部';

  @override
  String get steamAccountTitle => 'Steam 账户';

  @override
  String get steamAccountSubtitle => '让 luma 列出您拥有的游戏。';

  @override
  String get steamAccountConnected => '已连接';

  @override
  String steamAccountConnectedWithKey(String maskedKey) {
    return '已连接 — $maskedKey';
  }

  @override
  String get steamAccountApiKeyLabel => 'Steam Web API 密钥';

  @override
  String get steamAccountKeyHelperConnected => '留空则保留已保存的密钥。';

  @override
  String get steamAccountKeyHelperNew => '免费，并与您自己的账户绑定。';

  @override
  String get steamAccountKeyHintReplace => '输入新密钥以替换';

  @override
  String get steamAccountHideKey => '隐藏密钥';

  @override
  String get steamAccountShowKey => '显示密钥';

  @override
  String get steamAccountGetKey => '从 Steam 获取密钥';

  @override
  String get steamAccountIdLabel => 'Steam ID 或个人资料链接';

  @override
  String get steamAccountIdHelper =>
      '您的 17 位数字 ID，或类似 steamcommunity.com/id/yourname 的链接。';

  @override
  String get steamAccountErrorNoKey => '请粘贴您的 Steam Web API 密钥。';

  @override
  String get steamAccountErrorNoId => '请输入您的 Steam ID 或个人资料链接。';

  @override
  String get steamAccountConnect => '连接';

  @override
  String get steamAccountDisconnect => '断开连接';

  @override
  String get steamAccountEncryptedNote =>
      '您的密钥以加密形式保存在此设备上，仅发送给 Steam，绝不会发送到 luma 服务器。';

  @override
  String get steamAccountPrivacyNote => '只有在隐私设置中将“游戏详情”设为公开，Steam 才会返回您的游戏库。';

  @override
  String get steamAccountHistoryNote =>
      '价格历史同样需要登录 luma 账户——它通过服务器获取，因此无需单独的密钥。';

  @override
  String get steamDetailNoLongerInLibraryTitle => '该游戏已不在您的游戏库中';

  @override
  String get steamDetailNoLongerInLibrarySubtitle => '刷新您的游戏库以查看变化。';

  @override
  String get steamDetailBackTooltip => '返回游戏库';

  @override
  String get steamDetailPriceNow => '当前价格';

  @override
  String get steamDetailCheckNow => '立即检查';

  @override
  String steamDetailWasPrice(String price) {
    return '原价 $price';
  }

  @override
  String get steamDetailNeverPriced => '该游戏尚未查询价格。';

  @override
  String get steamDetailCheckedJustNow => '刚刚检查。';

  @override
  String steamDetailCheckedMinutes(int count) {
    return '$count 分钟前检查。';
  }

  @override
  String steamDetailCheckedHours(int count) {
    return '$count 小时前检查。';
  }

  @override
  String steamDetailCheckedOn(String date) {
    return '检查于 $date。';
  }

  @override
  String get steamDetailAboutTitle => '关于本游戏';

  @override
  String get steamDetailTags => '标签';

  @override
  String get steamDetailRequirementsTitle => '系统要求';

  @override
  String get steamDetailReadingStore => '正在读取商店页面…';

  @override
  String get steamDetailNoPcRequirements => 'Steam 未列出该游戏的 PC 系统要求。';

  @override
  String get steamDetailReqMinimum => '最低配置';

  @override
  String get steamDetailReqRecommended => '推荐配置';

  @override
  String get steamDetailDeveloper => '开发商';

  @override
  String get steamDetailPublisher => '发行商';

  @override
  String get steamDetailReleased => '发行日期';

  @override
  String get steamDetailPlatforms => '平台';

  @override
  String get steamDetailYourPlaytime => '您的游戏时长';

  @override
  String get steamDetailPlaytimeNever => '从未游玩';

  @override
  String steamDetailPlaytimeMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 分钟',
    );
    return '$_temp0';
  }

  @override
  String steamDetailPlaytimeHours(String hours) {
    return '$hours 小时';
  }

  @override
  String steamDetailPlaytimeHoursWhole(int count) {
    return '$count 小时';
  }

  @override
  String get steamDetailOpenOnSteam => '在 Steam 中打开';

  @override
  String get steamDetailStopTracking => '停止追踪';

  @override
  String steamDetailStopTrackingTitle(String name) {
    return '停止追踪 $name？';
  }

  @override
  String get steamDetailStopTrackingOwned =>
      '这将把它从您追踪的游戏中移除，并删除本设备上的价格历史。它仍在您的 Steam 游戏库中，因此之后刷新游戏库时会重新添加。';

  @override
  String get steamDetailStopTrackingUnowned => '这将把它从您追踪的游戏中移除，并删除本设备上的价格历史。';

  @override
  String get steamChartTitle => '价格历史';

  @override
  String get steamChartNoHistory => '没有可用的价格历史。';

  @override
  String get steamChartRangeFiveYears => '过去五年';

  @override
  String get steamChartRangeYear => '过去一年';

  @override
  String get steamChartRangeSixMonths => '过去六个月';

  @override
  String get steamChartRangeMonth => '过去一个月';

  @override
  String get steamChartRangeWeek => '过去一周';

  @override
  String get steamChartRangeDay => '过去一天';

  @override
  String steamChartSummaryFlat(String range, String price) {
    return '$range内的价格历史：保持在 $price。';
  }

  @override
  String steamChartSummaryRange(String range, String low, String high) {
    return '$range内的价格历史：在 $low 到 $high 之间。';
  }

  @override
  String steamChartUnchangedAcross(String price, String range) {
    return '在$range内保持在 $price。';
  }

  @override
  String get steamChartLowestInRange => '区间最低';

  @override
  String get steamChartHighestInRange => '区间最高';

  @override
  String get steamChartAllTimeLow => '历史最低';

  @override
  String steamChartAllTimeLowSince(String date) {
    return '历史最低（$date）';
  }

  @override
  String get steamChartFromIsThereAnyDeal => 'Steam 价格历史来自 IsThereAnyDeal。';

  @override
  String steamChartFromIsThereAnyDealFull(String range) {
    return 'Steam 价格历史来自 IsThereAnyDeal，涵盖$range的全部记录。';
  }

  @override
  String steamChartShortHistory(String date, String range) {
    return 'IsThereAnyDeal 自 $date 起才有这款游戏的记录，不足$range。';
  }

  @override
  String get steamChartSignInTitle => '登录以查看价格历史';

  @override
  String get steamChartSignInBody =>
      'Steam 只公布游戏的当前价格。登录的 luma 账户可读取其往年价格，无需查找或粘贴额外密钥。';

  @override
  String steamChartNoHistoryOver(String range) {
    return '$range内没有价格历史';
  }

  @override
  String get steamChartNothingOnFile => 'IsThereAnyDeal 没有该游戏的任何记录。';

  @override
  String get steamSearchSubtitle => '搜索 Steam 商店——无需账户。';

  @override
  String get steamSearchHint => '搜索游戏';

  @override
  String get steamSearchStartHint => '输入游戏名称以开始追踪其价格。';

  @override
  String steamSearchCouldNot(String error) {
    return '无法搜索 Steam：$error';
  }

  @override
  String steamSearchNoMatch(String query) {
    return '没有与“$query”匹配的游戏。';
  }

  @override
  String steamSearchAlreadyTracked(String name) {
    return '$name，已在追踪中';
  }

  @override
  String steamSearchTapToTrack(String name) {
    return '$name，点击以追踪';
  }

  @override
  String get steamTrackerSortPlaytime => '游戏时长';

  @override
  String get steamTrackerTitle => '价格追踪';

  @override
  String get steamTrackerSubtitleDisconnected =>
      '正在追踪价格——连接 Steam 账户即可一次性添加您的游戏库。';

  @override
  String get steamTrackerSubtitleNoSync => '已连接。刷新游戏库以导入。';

  @override
  String get steamTrackerSyncedJustNow => '游戏库刚刚同步。';

  @override
  String steamTrackerSyncedMinutes(int count) {
    return '游戏库已于 $count 分钟前同步。';
  }

  @override
  String steamTrackerSyncedHours(int count) {
    return '游戏库已于 $count 小时前同步。';
  }

  @override
  String steamTrackerSyncedDays(int count) {
    return '游戏库已于 $count 天前同步。';
  }

  @override
  String get steamTrackerRefreshLibrary => '刷新游戏库';

  @override
  String get steamTrackerRefreshPrices => '刷新价格';

  @override
  String get steamTrackerSearchHint => '搜索已追踪的游戏';

  @override
  String steamTrackerCheckingPrices(int done, int total) {
    return '正在检查价格——$done/$total';
  }

  @override
  String get steamTrackerEmptyTitle => '添加第一款追踪的游戏';

  @override
  String get steamTrackerEmptySubtitle => '搜索游戏即可开始监控其价格——无需 Steam 账户。';

  @override
  String steamTrackerNoMatchTitle(String query) {
    return '没有与“$query”匹配的游戏';
  }

  @override
  String get steamTrackerNoMatchSubtitle => '请尝试更简短的搜索。';

  @override
  String steamTrackerPlaytimeMinutes(int count) {
    return '$count 分钟';
  }

  @override
  String steamTrackerPlaytimeHours(String hours) {
    return '$hours 小时';
  }

  @override
  String steamTrackerPlaytimeHoursWhole(int count) {
    return '$count 小时';
  }

  @override
  String get steamTrackerUnplayed => '未游玩';

  @override
  String get subwayBuilderNotOnLinuxTitle => '在 Linux 上不可用';

  @override
  String get subwayBuilderNotOnLinuxSubtitle =>
      'Subway Builder 需要内嵌的 WebView，而此平台暂不支持。';

  @override
  String get textLibraryClassroomSignIn => '请登录已获批准的 luma 账户以使用教室。';

  @override
  String get textLibraryClassroomOffline => '无法连接 luma 服务器。请检查网络连接后重试。';

  @override
  String textLibraryClassroomFailed(int status) {
    return '教室出错（HTTP $status）。';
  }

  @override
  String get textLibraryClassroomMalformed => '服务器返回了格式错误的响应。';

  @override
  String get textLibraryClassroomUnknownRequest => '未知的教室请求。';

  @override
  String get textLibraryDefaultSubjectName => '科目';

  @override
  String transportTrackerConnectionError(String error) {
    return '连接错误：$error';
  }

  @override
  String transportTrackerCouldNotConnect(String error) {
    return '无法连接：$error';
  }

  @override
  String transitArchivePartialUnsupported(int code) {
    return '交通数据存档不支持部分下载（HTTP $code）。';
  }

  @override
  String get transitArchiveSizeUnknown => '无法确定存档大小。';

  @override
  String get transitArchiveIndexUnreadable => '无法读取存档索引。';

  @override
  String get transitArchiveIndexUnreadableZip64 => '无法读取存档索引（zip64）。';

  @override
  String transitArchiveMemberMissing(String name) {
    return '存档中没有 $name。';
  }

  @override
  String get transitRoutesEmpty => '线路列表为空。';

  @override
  String get transitStopsEmpty => '站点列表为空。';

  @override
  String get transitStopsMissingColumns => '站点列表缺少预期的列。';

  @override
  String transitFeedRateLimited(int minutes) {
    return '交通数据源正在限制此设备的请求频率，暂停 $minutes 分钟。';
  }

  @override
  String transitFeedHttpError(int code) {
    return '交通数据源返回 HTTP $code。';
  }

  @override
  String transitFeedLoadFailed(String error) {
    return '无法加载交通数据：$error';
  }

  @override
  String get transitModeHighSpeed => '高速';

  @override
  String get transitModeTrain => '火车';

  @override
  String get transitModeMetro => '地铁';

  @override
  String get transitModeTram => '有轨电车';

  @override
  String get transitModeBus => '公交车';

  @override
  String get transitModeFerry => '渡轮';

  @override
  String get transportPrefsInvalidSnapshot => '无效的交通追踪快照。';

  @override
  String get transportTrackerLinuxSubtitle => '交通追踪需要内嵌 WebView，而此平台暂不支持。';

  @override
  String get transportTrackerLive => '实时';

  @override
  String get transportTrackerConnecting => '正在连接…';

  @override
  String get transportTrackerStopped => '已停止';

  @override
  String get transportTrackerIdle => '空闲';

  @override
  String get transportTrackerStopFeedTooltip => '停止实时 AIS 数据';

  @override
  String get transportTrackerStartFeedTooltip => '为当前屏幕区域启动实时 AIS 数据';

  @override
  String get transportTrackerWaitingForMapTooltip => '等待地图加载完成';

  @override
  String get transportTrackerStopTracking => '停止追踪';

  @override
  String get transportTrackerTrackView => '追踪此视图';

  @override
  String get transportTrackerChooseLayersTooltip => '选择要追踪的内容';

  @override
  String get transportTrackerApiKeySettingsTooltip => 'AISStream.io API 密钥设置';

  @override
  String transportTrackerVesselsCount(int count) {
    return '船舶（$count）';
  }

  @override
  String transportTrackerVesselsAndTransitCount(int vessels, int transit) {
    return '船舶（$vessels）· 公共交通（$transit）';
  }

  @override
  String get transportTrackerAddKeyToSeeShips =>
      '添加免费的 AISStream.io API 密钥即可查看实时船只。';

  @override
  String get transportTrackerConnectedWaiting =>
      '已连接，正在等待位置报告。繁忙航道几秒内即可显示；远洋可能需要更长时间。';

  @override
  String transportTrackerNoVesselsYet(String label) {
    return '暂无船舶。点击“$label”即可为当前屏幕区域启动实时数据。';
  }

  @override
  String get transportTrackerNoAisYet =>
      '尚未收到 AIS 消息。如果一直为零，可能是密钥被拒绝，或此区域没有报告流量。';

  @override
  String transportTrackerAisMessagesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已收到 $count 条 AIS 消息。',
    );
    return '$_temp0';
  }

  @override
  String transportTrackerMapLoadFailed(String error) {
    return '地图未能完全加载，请检查此设备的网络连接。（$error）';
  }

  @override
  String get transportTrackerAddKeyPrompt => '添加你的免费 API 密钥';

  @override
  String transportTrackerKnots(String value) {
    return '$value 节';
  }

  @override
  String get transportTrackerBackToVessels => '返回船舶列表';

  @override
  String get transportTrackerCallSign => '呼号';

  @override
  String get transportTrackerSpeed => '速度';

  @override
  String get transportTrackerCourse => '航向';

  @override
  String get transportTrackerHeading => '真航向';

  @override
  String get transportTrackerDestination => '目的地';

  @override
  String get transportTrackerDraught => '吃水';

  @override
  String get transportTrackerPosition => '位置';

  @override
  String get transportTrackerLastReport => '最后报告';

  @override
  String transportTrackerMetres(String value) {
    return '$value 米';
  }

  @override
  String transportTrackerKmh(String value) {
    return '$value 公里/小时';
  }

  @override
  String get transportTrackerBackToList => '返回列表';

  @override
  String get transportTrackerLine => '线路';

  @override
  String get transportTrackerMode => '方式';

  @override
  String get transportTrackerVehicleNumber => '车辆编号';

  @override
  String get transportTrackerOperator => '运营商';

  @override
  String get transportTrackerLastUpdate => '最后更新';

  @override
  String get transportTrackerInterpolatedNote =>
      '根据时刻表估算——列车不会在开放数据中广播其位置，因此这是站点之间的插值结果。';

  @override
  String get transportTrackerDownloadingStops => '正在下载站点名称（约 1.4 MB，仅一次）…';

  @override
  String transportTrackerStopNamesUnavailable(String error) {
    return '站点名称不可用：$error';
  }

  @override
  String get transportTrackerNoPredictions => '此行程未发布站点预报。';

  @override
  String get transportTrackerNoRemainingStops => '此行程已没有剩余站点。';

  @override
  String get transportTrackerNextStops => '接下来的站点';

  @override
  String get transportTrackerUnknownStop => '未知站点';

  @override
  String transportTrackerCountdownSeconds(int count) {
    return '$count 秒';
  }

  @override
  String transportTrackerCountdownMinutes(int count) {
    return '$count 分钟';
  }

  @override
  String transportTrackerCountdownHoursMinutes(int hours, String minutes) {
    return '$hours 小时 $minutes 分钟';
  }

  @override
  String transportTrackerSecondsAgo(int count) {
    return '$count 秒前';
  }

  @override
  String transportTrackerMinutesAgo(int count) {
    return '$count 分钟前';
  }

  @override
  String transportTrackerHoursAgo(int count) {
    return '$count 小时前';
  }

  @override
  String get transportTrackerLayersTitle => '追踪内容';

  @override
  String get transportTrackerShips => '船舶';

  @override
  String get transportTrackerShipsSubtitle =>
      '全球实时 AIS 船舶位置。需要你自己的免费 AISStream.io 密钥。';

  @override
  String get transportTrackerTransitTitle => '公共交通 — 荷兰';

  @override
  String get transportTrackerTransitSubtitle =>
      '来自荷兰开放数据源的实时火车、地铁、有轨电车、公交车和渡轮。无需密钥。';

  @override
  String get transportTrackerModes => '方式';

  @override
  String get transportTrackerKeyDialogTitle => 'AISStream.io API 密钥';

  @override
  String get transportTrackerGetKeyHint =>
      '在 aisstream.io 获取免费密钥：登录后从控制台复制你的 API 密钥。';

  @override
  String get transportTrackerKeyHintReplace => '输入新密钥以替换';

  @override
  String get transportTrackerKeyHintPaste => '粘贴你的 API 密钥';

  @override
  String get transportTrackerShowKey => '显示密钥';

  @override
  String get transportTrackerHideKey => '隐藏密钥';

  @override
  String get transportTrackerKeyPrivacyNote =>
      '仅保存在此设备上并加密存储。追踪时直接发送至 aisstream.io，绝不会发送到任何 luma 服务器。';

  @override
  String get vesselCategoryCargo => '货船';

  @override
  String get vesselCategoryTanker => '油轮';

  @override
  String get vesselCategoryPassenger => '客轮';

  @override
  String get vesselCategoryFishing => '渔船';

  @override
  String get vesselCategoryHighSpeed => '高速船';

  @override
  String get vesselCategoryTug => '拖船 / 作业船';

  @override
  String get vesselCategoryLawEnforcement => '执法船';

  @override
  String get vesselCategorySearchAndRescue => '搜救船';

  @override
  String get vesselCategoryPleasureCraft => '休闲船';

  @override
  String get vesselCategoryUnspecified => '未指定';

  @override
  String get vesselNavUnderWayEngine => '航行中（机动）';

  @override
  String get vesselNavAtAnchor => '锚泊';

  @override
  String get vesselNavNotUnderCommand => '失控';

  @override
  String get vesselNavRestrictedManoeuvrability => '操纵能力受限';

  @override
  String get vesselNavConstrainedByDraught => '受吃水限制';

  @override
  String get vesselNavMoored => '系泊';

  @override
  String get vesselNavAground => '搁浅';

  @override
  String get vesselNavUnderWaySailing => '航行中（帆船）';

  @override
  String get vesselNavAisSart => 'AIS-SART（遇险信标）';

  @override
  String vesselMmsiName(int mmsi) {
    return 'MMSI $mmsi';
  }

  @override
  String get usageRangeLast7Days => '最近一周';

  @override
  String get usageRangeThisMonth => '本月';

  @override
  String get usageRangeLast30Days => '最近一个月';

  @override
  String get usageRangeCustom => '自定义…';

  @override
  String get usageWindowsOnlyTitle => '仅限 Windows';

  @override
  String get usageWindowsOnlySubtitle =>
      '用量统计会读取前台窗口，这只能在 luma 的 Windows 桌面版中完成。';

  @override
  String get usageStatusPaused => '已暂停';

  @override
  String get usageStatusIdle => '空闲';

  @override
  String usageStatusTracking(String appName) {
    return '正在跟踪 $appName';
  }

  @override
  String get usageSummaryTotalTracked => '总计时长';

  @override
  String get usageSummaryAppsUsed => '使用的应用';

  @override
  String get usageSummaryTopApp => '最常用应用';

  @override
  String get usageNeedWiderRange => '选择更长的时间范围以查看每日明细';

  @override
  String get usageEmptyTitle => '暂无使用记录';

  @override
  String get usageEmptySubtitle => '在这台电脑上使用应用后，使用记录会显示在这里。';

  @override
  String get usageClearConfirmTitle => '清除所有使用记录？';

  @override
  String get usageClearConfirmBody => '这将删除所有已记录的会话，且无法撤销。';

  @override
  String get usageClearAllHistory => '清除所有记录';

  @override
  String get usagePauseTracking => '暂停跟踪';

  @override
  String usageSampleEvery(int seconds) {
    return '每 $seconds 秒采样一次';
  }

  @override
  String usageDurationSeconds(String seconds) {
    return '$seconds秒';
  }

  @override
  String usageDurationMinutes(String minutes) {
    return '$minutes分';
  }

  @override
  String usageDurationHours(String hours) {
    return '$hours小时';
  }

  @override
  String usageDurationHoursMinutes(String hours, String minutes) {
    return '$hours小时$minutes分';
  }

  @override
  String get usageInvalidSnapshot => '无效的使用记录快照。';

  @override
  String get whiteboardToolSelect => '选择';

  @override
  String get whiteboardToolPan => '平移';

  @override
  String get whiteboardToolPen => '画笔';

  @override
  String get whiteboardToolHighlighter => '荧光笔';

  @override
  String get whiteboardToolEraser => '橡皮擦';

  @override
  String get whiteboardToolLine => '直线';

  @override
  String get whiteboardToolArrow => '箭头';

  @override
  String get whiteboardToolRectangle => '矩形';

  @override
  String get whiteboardToolEllipse => '椭圆';

  @override
  String get whiteboardToolStickyNote => '便签';

  @override
  String get whiteboardToolText => '文本';

  @override
  String get whiteboardInkGraphite => '石墨黑';

  @override
  String get whiteboardInkRed => '红色';

  @override
  String get whiteboardInkOrange => '橙色';

  @override
  String get whiteboardInkGreen => '绿色';

  @override
  String get whiteboardInkBlue => '蓝色';

  @override
  String get whiteboardInkPurple => '紫色';

  @override
  String get whiteboardInkPink => '粉色';

  @override
  String get whiteboardWidthFine => '细';

  @override
  String get whiteboardWidthMedium => '中';

  @override
  String get whiteboardWidthBold => '粗';

  @override
  String get whiteboardExportEmpty => '这块白板上没有可导出的内容。';

  @override
  String get whiteboardExportEncodeFailed => '无法编码图像。';

  @override
  String get whiteboardExportDialogTitle => '保存白板图片';

  @override
  String whiteboardToolTooltip(String label, String shortcut) {
    return '$label（$shortcut）';
  }

  @override
  String get whiteboardUndoTooltip => '撤销（Ctrl+Z）';

  @override
  String get whiteboardRedoTooltip => '重做（Ctrl+Shift+Z）';

  @override
  String get whiteboardDeleteSelectionTooltip => '删除所选内容（Del）';

  @override
  String whiteboardInkSemantics(String name) {
    return '$name墨水';
  }

  @override
  String whiteboardStrokeTooltip(String name) {
    return '$name线宽';
  }

  @override
  String get whiteboardZoomOut => '缩小';

  @override
  String get whiteboardZoomIn => '放大';

  @override
  String get whiteboardResetZoomTooltip => '重置缩放（Ctrl+0）';

  @override
  String get whiteboardShowGrid => '显示网格';

  @override
  String get whiteboardHideGrid => '隐藏网格';

  @override
  String get whiteboardExportPng => '导出为 PNG';

  @override
  String get whiteboardClearBoardTooltip => '清空画板';

  @override
  String whiteboardItemCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 项',
    );
    return '$_temp0';
  }

  @override
  String get whiteboardBackTooltip => '返回画板列表（Esc）';

  @override
  String get whiteboardNewStickyNote => '新建便签';

  @override
  String get whiteboardNewText => '新建文本';

  @override
  String get whiteboardEditNote => '编辑便签';

  @override
  String get whiteboardEditText => '编辑文本';

  @override
  String get whiteboardTextLabel => '文本';

  @override
  String get whiteboardNewLineHint => '按 Shift+Enter 换行';

  @override
  String get whiteboardClearTitle => '清空画板？';

  @override
  String whiteboardClearContent(int count, String title) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '将删除“$title”上的全部 $count 项内容，之后可以立即撤销。',
    );
    return '$_temp0';
  }

  @override
  String whiteboardExportFailed(String error) {
    return '无法导出画板：$error';
  }

  @override
  String get whiteboardNameHint => '为新画板命名';

  @override
  String get whiteboardEmptyTitle => '还没有画板';

  @override
  String get whiteboardEmptySubtitle =>
      '在上方为它命名，然后开始绘制。可使用画笔、形状、箭头和便签，整个画板会随时自动保存。';

  @override
  String get whiteboardRenameTooltip => '重命名画板';

  @override
  String get whiteboardDeleteBoardTooltip => '删除画板';

  @override
  String whiteboardDeleteBoardTitle(String title) {
    return '删除“$title”？';
  }

  @override
  String whiteboardDeleteBoardContent(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '画板上绘制的 $count 项内容将被永久删除，此操作无法撤销。',
      zero: '这个画板是空的，将被永久删除。',
    );
    return '$_temp0';
  }

  @override
  String get speedTestTryAgain => '重试';

  @override
  String get speedTestStart => '开始测试';

  @override
  String get speedTestTesting => '正在测试，请稍候…';

  @override
  String get speedTestFailed => '测试失败。请检查网络连接后重试。';

  @override
  String get speedTestReady => '准备就绪';

  @override
  String get speedTestPinging => '正在测延迟…';

  @override
  String get speedTestDownloading => '下载中';

  @override
  String get speedTestUploading => '上传中';

  @override
  String get speedTestCheckingNetwork => '正在检查网络…';

  @override
  String get speedTestShowName => '显示名称';

  @override
  String get speedTestShowDetails => '显示详情';

  @override
  String get speedTestPing => '延迟';

  @override
  String get speedTestClearHistoryTitle => '清除历史记录？';

  @override
  String get speedTestClearHistoryContent => '所有历史测速结果都将被删除。';

  @override
  String get speedTestClearAll => '全部清除';

  @override
  String get speedTestNoTests => '还没有测试';

  @override
  String get speedTestNoTestsSubtitle => '运行第一次测速，开始长期追踪您的网络连接。';

  @override
  String get speedTestDownloadHistory => '下载速度（Mbps）';

  @override
  String get speedTestUploadHistory => '上传速度（Mbps）';

  @override
  String get speedTestNetworkWifi => 'Wi-Fi';

  @override
  String speedTestNetworkWithName(String network, String name) {
    return '$network · $name';
  }

  @override
  String get speedTestNetworkEthernet => '以太网';

  @override
  String get speedTestNetworkMobileData => '移动数据';

  @override
  String speedTestNetworkMobileGeneration(String generation) {
    return '移动数据 · $generation';
  }

  @override
  String get speedTestNetworkVpn => 'VPN';

  @override
  String get speedTestNetworkOffline => '无连接';

  @override
  String get speedTestNetworkUnknown => '未知网络';

  @override
  String get wifiSpeedTestInvalidSnapshot => '无效的测速快照。';

  @override
  String get worthCounterInvalidSnapshot => '无效的价值计数器快照。';

  @override
  String get worthCounterAddProduct => '添加商品';

  @override
  String get worthCounterNoProducts => '还没有商品';

  @override
  String get worthCounterEmptySubtitle =>
      '添加一个商品并填写单件价值，然后用 + 和 - 计数。总价值显示在底部。';

  @override
  String get worthCounterDeleteProductTitle => '删除商品？';

  @override
  String worthCounterDeleteProductBody(String name) {
    return '这将从合计中移除“$name”及其数量。';
  }

  @override
  String get worthCounterResetAllTitle => '重置所有数量？';

  @override
  String get worthCounterResetAllBody => '所有商品都会保留在列表中，但它们的数量会归零。';

  @override
  String get worthCounterEditProduct => '编辑商品';

  @override
  String get worthCounterResetCount => '重置数量';

  @override
  String get worthCounterResetAll => '全部重置';

  @override
  String get worthCounterResetAllCounts => '重置所有数量';

  @override
  String get worthCounterOneLess => '减一';

  @override
  String get worthCounterOneMore => '加一';

  @override
  String worthCounterItemsCounted(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已计数 $count 件',
    );
    return '$_temp0';
  }

  @override
  String worthCounterPricePerItem(String price) {
    return '每件 $price';
  }

  @override
  String get worthCounterNameRequired => '请为商品填写名称。';

  @override
  String get worthCounterPriceInvalid => '请输入单件价值，例如 2.50。';

  @override
  String get worthCounterWorthPerItemLabel => '单件价值（€）';

  @override
  String get worthCounterNameHint => '例如：咖啡';

  @override
  String get worthCounterPriceHint => '例如：2.00';

  @override
  String get financeSeedCategoryGroceries => '杂货';

  @override
  String get financeSeedCategoryEatingOut => '外出就餐';

  @override
  String get financeSeedCategoryClothing => '服饰';

  @override
  String get financeSeedCategoryTransport => '交通';

  @override
  String get financeSeedCategorySubscriptions => '订阅';

  @override
  String get financeSeedCategoryHousing => '住房';

  @override
  String get financeSeedCategoryUtilities => '公用事业';

  @override
  String get financeSeedCategoryHealth => '健康与医疗';

  @override
  String get financeSeedCategoryEntertainment => '娱乐';

  @override
  String get financeSeedCategoryShopping => '购物';

  @override
  String get financeTabTransactions => '交易';

  @override
  String get financeTabPots => '储蓄罐';

  @override
  String get financeTabRecurring => '定期';

  @override
  String get financeTabDebts => '债务';

  @override
  String get financeTabStocks => '股票';

  @override
  String get financeTabReports => '报告';

  @override
  String get financeExistingTransaction => '已有交易';

  @override
  String get financeImportMatchChanged => '此匹配已变更，请重新检查该条目。';

  @override
  String get financeManualAllocationNote => '手动分配';

  @override
  String financeDividendNote(String ticker) {
    return '$ticker 股息';
  }

  @override
  String financeDebtRepaymentNote(String name) {
    return '还款：$name';
  }

  @override
  String financeDebtRepaidToMeNote(String name) {
    return '已还给我：$name';
  }

  @override
  String get financeDebtBalanceAdjustmentNote => '余额调整';

  @override
  String get financeAutoAllocationNote => '自动分配';

  @override
  String get financeUnknownMerchant => '未知商户';

  @override
  String get financeAllocationLabel => '分配';

  @override
  String get financeTypeIncome => '收入';

  @override
  String get financeTypeExpense => '支出';

  @override
  String get financeImportOr => '或';

  @override
  String financeImportFileType(String type) {
    return '$type 文件';
  }

  @override
  String get financeImportHintAbnAmro => '将交易下载为 TXT（制表符分隔）。';

  @override
  String get financeImportHintRabobank => '下载 CSV 格式的交易概览。';

  @override
  String get financeImportHintBunq => '将欧元账户对账单导出为 CSV。';

  @override
  String get financeImportHintSns => '从 Mijn SNS 下载 CSV 格式的交易。';

  @override
  String get financeImportHintKnab => '使用“搜索并下载”导出 CSV。';

  @override
  String get financeMainPotName => '主账户';

  @override
  String financeImportSelectStatementTitle(String bank) {
    return '选择 $bank 对账单';
  }

  @override
  String get financeImportNoTransactions => '所选文件中未找到交易。';

  @override
  String financeImportReadFailed(String detail) {
    return '无法读取文件：$detail';
  }

  @override
  String get financeImportTitle => '导入数据';

  @override
  String get financeImportIntro => '选择您的银行和导出的对账单。';

  @override
  String get financeImportStart => '导入交易';

  @override
  String get financeImportComplete => '导入完成';

  @override
  String get financeImportUseDecisionModel => '使用决策模型';

  @override
  String get financeImportDecisionModelPrivacy =>
      '通过零数据保留端点将交易备注、收支方向和资金罐名称发送给 OpenRouter。';

  @override
  String get financeImportDecisionModelUnavailable => '决策模型未能处理完毕。请检查剩余交易。';

  @override
  String financeImportProgressModel(int done, int total) {
    return '正在用决策模型分类… $done / $total';
  }

  @override
  String financeImportProgressSaving(int done, int total) {
    return '正在保存交易… $done / $total';
  }

  @override
  String financeImportAutomaticHelp(int count) {
    return '找到 $count 笔交易。置信度达到 75% 的资金罐分配将自动保存。之后请检查不确定的分配和可能匹配的付款。';
  }

  @override
  String financeImportWrongFileType(String fileType, String bank) {
    return '请选择 $bank 导出的 $fileType 文件。';
  }

  @override
  String get financeImportIncompleteUtf16 => 'UTF-16 对账单不完整。';

  @override
  String get financeImportUnexpectedAfterQuote => '引号字段之后出现意外文本。';

  @override
  String get financeImportUnclosedQuote => '对账单中有未闭合的引号。';

  @override
  String get financeReviewEntryTitle => '检查条目';

  @override
  String financeReviewSavedSkipped(int saved, int skipped) {
    return '已保存 $saved · 已跳过 $skipped';
  }

  @override
  String get financeReviewMerchant => '商户';

  @override
  String get financeReviewCompany => '公司';

  @override
  String financeReviewMatchSubtitle(String date, String status) {
    return '$date · $status';
  }

  @override
  String get financeReviewAlreadyRecorded => '已记录';

  @override
  String get financeReviewRecurringPayment => '定期付款';

  @override
  String get financeReviewPossibleMatches => '可能的匹配';

  @override
  String get financeReviewMatchHelp => '选择相同的付款即可只计算一次。已有条目会保留其储蓄罐和类别。';

  @override
  String get financeReviewPot => '储蓄罐';

  @override
  String get financeReviewSkip => '跳过';

  @override
  String get financeReviewAddNext => '添加并下一个';

  @override
  String get financeReviewMatchNext => '匹配并下一个';

  @override
  String get financeNoCategory => '无分类';

  @override
  String get financeNewCategory => '新建分类';

  @override
  String get financeCategoryNameHint => '例如：工资';

  @override
  String get financeReviewPickCompany => '选择公司（可选）';

  @override
  String get financeReviewSearchCompanies => '搜索公司';

  @override
  String get financeEntryAmountInvalid => '请输入大于零的有效金额。';

  @override
  String get financeEntryEdit => '编辑记录';

  @override
  String get financeEntryNew => '新建记录';

  @override
  String get financeEntryAllocationToPot => '分配到储蓄罐';

  @override
  String get financeKindExpense => '支出';

  @override
  String get financeKindIncome => '收入';

  @override
  String get financeCompany => '商家';

  @override
  String get financePot => '储蓄罐';

  @override
  String get financeFromMainBalance => '从主余额';

  @override
  String get financeToMainBalance => '转入主余额';

  @override
  String get financeNoteOptional => '备注（可选）';

  @override
  String get financeNoteHint => '例如：每周采购';

  @override
  String get financeSaveChanges => '保存更改';

  @override
  String get financeAddEntry => '添加记录';

  @override
  String get financeSearchCompanies => '搜索商家';

  @override
  String get financePickCompany => '选择商家（可选）';

  @override
  String get financePickDate => '选择日期';

  @override
  String get financeNoExpensesThisMonth => '本月没有支出';

  @override
  String get financeNetWorthComeBack => '明天再来，即可开始查看净资产趋势。';

  @override
  String get financeIncomeThisMonth => '本月收入';

  @override
  String get financeSpentThisMonth => '本月支出';

  @override
  String get financeCashFlowForecast => '现金流预测';

  @override
  String get financeBudgets => '预算';

  @override
  String get financeDashboard => '仪表板';

  @override
  String get financePots => '储蓄罐';

  @override
  String get financeOverviewNoPots => '还没有储蓄罐——在“储蓄罐”标签页创建一个，把钱分开存放吧。';

  @override
  String get financeThisWeek => '本周';

  @override
  String get financeInvestments => '投资';

  @override
  String get financeUpcoming => '即将到来';

  @override
  String get financeAddGraph => '添加图表';

  @override
  String get financeGraphNetWorth => '净资产变化';

  @override
  String get financeGraphCategorySpending => '按分类的支出';

  @override
  String get financeGraphIncomeVsExpense => '收入与支出对比';

  @override
  String get financeGraphUnknown => '未知图表';

  @override
  String get financeGraphLineChart => '折线图';

  @override
  String get financeGraphPieChart => '饼图';

  @override
  String get financeGraphBarChart => '柱状图';

  @override
  String get financeGraphChart => '图表';

  @override
  String get financeNetWorth => '净资产';

  @override
  String get financeAvailable => '可用';

  @override
  String get financeInPots => '在储蓄罐中';

  @override
  String get financeDebts => '债务';

  @override
  String get financeOwedToYou => '应收给你';

  @override
  String get financeYouOwe => '你欠的';

  @override
  String get financeNoSpendingThisWeek => '本周尚无支出记录。';

  @override
  String get financeSpentThisWeek => '本周支出';

  @override
  String get financeUncategorized => '未分类';

  @override
  String get financePortfolioValue => '投资组合价值';

  @override
  String get financeGainLoss => '盈亏';

  @override
  String get financeCadenceWeekly => '每周';

  @override
  String get financeCadenceMonthly => '每月';

  @override
  String financeUpcomingNext(String cadence, String date) {
    return '$cadence · 下次 $date';
  }

  @override
  String get financeUpcomingEmpty => '还没有固定支出或收入——请在“定期”标签页中添加。';

  @override
  String get financeAddDebt => '添加债务';

  @override
  String get financeDebtsEmpty => '没有记录的债务';

  @override
  String get financeDebtsEmptySubtitle => '添加学生贷款、房贷或朋友欠你的钱，即可查看何时还清。';

  @override
  String get financeDebtsNet => '净额';

  @override
  String financeDebtsDebtFreeBy(String date) {
    return '预计 $date 无债';
  }

  @override
  String get financeDebtsDebtFree => '已无债务';

  @override
  String financeDebtsOpenSummary(int open, int percent) {
    return '$open 笔未结 · 已还 $percent%';
  }

  @override
  String get financeDebtsSettledSection => '已结清';

  @override
  String get financePaidOff => '已还清';

  @override
  String get financeFullyRepaid => '已全部归还';

  @override
  String get financeRepaid => '已归还';

  @override
  String get financeDebtsSetMonthlyPayment => '设置每月还款额，即可查看何时还清。';

  @override
  String financeDebtsDoesNotCoverInterest(String amount) {
    return '每月 $amount 不足以支付利息。';
  }

  @override
  String financeDebtsPayoffOutlook(
    String verb,
    String date,
    int count,
    String interest,
  ) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 次还款',
    );
    return '$verb，预计 $date · $_temp0$interest';
  }

  @override
  String financeDebtsInterest(String amount) {
    return '利息 $amount';
  }

  @override
  String financeDebtsProgressPaid(String percent, String outlook) {
    return '已还 $percent% · $outlook';
  }

  @override
  String financeDebtsProgressRepaid(String percent, String outlook) {
    return '已归还 $percent% · $outlook';
  }

  @override
  String financeDebtsOfTotal(String amount) {
    return '共 $amount';
  }

  @override
  String financeDebtsInterestRate(String rate) {
    return '年利率 $rate%';
  }

  @override
  String financeDebtsMonthlyAmount(String amount) {
    return '每月 $amount';
  }

  @override
  String get financeDebtsLogPayment => '记录还款';

  @override
  String get financeDebtsLogRepayment => '记录归还';

  @override
  String get financeDebtsUpdateBalance => '更新余额';

  @override
  String get financeDebtsPaymentHistory => '还款记录';

  @override
  String financeDebtsDeleteTitle(String name) {
    return '删除“$name”？';
  }

  @override
  String get financeDebtsDeleteMessage => '其还款记录也会一并删除。已记入交易的还款会保留在交易中。';

  @override
  String get financeEditDebt => '编辑债务';

  @override
  String get financeDebtsIOwe => '我欠款';

  @override
  String get financeDebtsOwedToMe => '欠我的';

  @override
  String get financeDebtsNameHintOwe => '例如：学生贷款（DUO）';

  @override
  String get financeDebtsNameHintOwed => '例如：Sam — 演唱会门票';

  @override
  String get financeDebtsOriginalAmount => '原始金额';

  @override
  String get financeDebtsInterestOptional => '利率（可选）';

  @override
  String get financeDebtsPerYear => '% / 年';

  @override
  String get financeDebtsMonthlyPayment => '每月还款';

  @override
  String get financeDebtsStarted => '开始日期';

  @override
  String get financeDebtsNameAmountRequired => '请填写名称，并输入大于 €0 的金额。';

  @override
  String get financeDebtsNumbersRequired => '利率和每月还款额必须是数字。';

  @override
  String financeDebtsPaymentOn(String name) {
    return '$name 的还款';
  }

  @override
  String financeDebtsRepaymentFrom(String name) {
    return '$name 的归还';
  }

  @override
  String get financeDebtsLog => '记录';

  @override
  String get financeDebtsAmountAboveZero => '请输入大于 €0 的金额。';

  @override
  String get financeDebtsBookExpense => '同时记为主余额的支出';

  @override
  String get financeDebtsBookIncome => '同时记为主余额的收入';

  @override
  String get financeDebtsEnterBalance => '请以金额形式输入余额。';

  @override
  String get financeDebtsAdjustExplainer =>
      '请输入最新对账单上的余额。差额会作为调整项（利息、费用）记录，不会改动你的交易。';

  @override
  String get financeDebtsCurrentBalance => '当前余额';

  @override
  String financeDebtsHistoryTitle(String name) {
    return '$name — 记录';
  }

  @override
  String get financeDebtsNoPayments => '还没有还款记录。';

  @override
  String get financeDebtsPaymentBooked => '还款（已记账）';

  @override
  String get financeDebtsPayment => '还款';

  @override
  String get financePlanningNoBudgets => '还没有预算';

  @override
  String financePlanningSpentOfBudget(
    String spent,
    String budget,
    String month,
  ) {
    return '$spent / $budget · $month';
  }

  @override
  String get financePlanningSetBudgets => '设置预算';

  @override
  String get financePlanningBudgetsHint => '为分类设置每月上限，随时查看还剩多少。';

  @override
  String financePlanningOver(String amount) {
    return '超支 $amount';
  }

  @override
  String financePlanningLeft(String amount) {
    return '剩余 $amount';
  }

  @override
  String get financePlanningBudgetsTitle => '每月预算';

  @override
  String get financePlanningBudgetsEditHint => '留空表示该分类不设上限。';

  @override
  String get financePlanningNoLimit => '无上限';

  @override
  String financePlanningNotAnAmount(String text, String name) {
    return '$name 的金额「$text」无效。';
  }

  @override
  String financeForecastAvailableIn(int days) {
    return '$days 天后可用';
  }

  @override
  String get financeForecast30Days => '30天';

  @override
  String get financeForecast90Days => '90天';

  @override
  String financeForecastBelowZero(
    String date,
    String lowest,
    String lowestDate,
  ) {
    return '将于 $date 跌破 €0 — 最低 $lowest（$lowestDate）。';
  }

  @override
  String financeForecastLowest(String amount, String date) {
    return '最低点 $amount，出现在 $date。';
  }

  @override
  String get financeForecastNothingScheduled => '暂无计划 — 请在“定期”标签页添加固定支出和收入。';

  @override
  String get financePlanningGoalReached => '已达成目标';

  @override
  String financePlanningGoalShortWasDue(String amount, String date) {
    return '差 $amount · 应于 $date 完成';
  }

  @override
  String financePlanningGoalMonthly(String amount, String month) {
    return '每月 $amount，直至 $month';
  }

  @override
  String financePlanningGoalToGo(String amount) {
    return '还差 $amount';
  }

  @override
  String financePlanningGoalTarget(String amount) {
    return '目标 $amount';
  }

  @override
  String financePlanningGoalPercent(String percent, String amount) {
    return '$percent（共 $amount）';
  }

  @override
  String get financePotDetailEmpty => '这个储蓄罐里还没有任何内容。';

  @override
  String get financePotDetailBalanceOverTime => '余额变化';

  @override
  String get financePotDetailTransactions => '交易';

  @override
  String get financePotDetailSpendingByCategory => '按分类的支出';

  @override
  String get financePotDetailUncategorized => '未分类';

  @override
  String get financePotDetailIncome => '收入';

  @override
  String get financePotDetailAllocation => '分配';

  @override
  String financePotsAvailableToAllocate(String amount) {
    return '可分配金额：$amount';
  }

  @override
  String get financePotsNewPot => '新建储蓄罐';

  @override
  String get financePotsEmptyTitle => '还没有储蓄罐';

  @override
  String get financePotsEmptySubtitle => '创建“房租”“日用品”或“假期”等储蓄罐，把钱分开管理。';

  @override
  String get financePotsAddMoney => '添加资金';

  @override
  String get financePotsBalance => '余额';

  @override
  String financePotsDeleteTitle(String name) {
    return '删除“$name”？';
  }

  @override
  String get financePotsDeleteBody => '分配到此储蓄罐的记录将退回到主余额。';

  @override
  String financePotsAddMoneyTitle(String name) {
    return '向“$name”添加资金';
  }

  @override
  String get financePotsGoalNotPositive => '目标金额必须大于 €0。';

  @override
  String get financePotsEditPot => '编辑储蓄罐';

  @override
  String get financePotsNameHint => '储蓄罐名称（例如：假期）';

  @override
  String get financePotsColor => '颜色';

  @override
  String get financePotsIcon => '图标';

  @override
  String get financePotsSavingsGoal => '储蓄目标（可选）';

  @override
  String get financePotsNoGoal => '无目标';

  @override
  String get financePotsReachBy => '截止日期';

  @override
  String get financePotsAnyTime => '任何时间';

  @override
  String get financePotsWithdrawReason => '原因（必填）';

  @override
  String get financePotsWithdrawReasonRequired => '请输入取款原因。';

  @override
  String financePotsMovedToNote(String name) {
    return '转至 $name';
  }

  @override
  String financePotsMovedFromNote(String name) {
    return '来自 $name';
  }

  @override
  String get financePotsSummaryInPots => '储蓄罐合计';

  @override
  String get financePotsSummaryAvailable => '可分配金额';

  @override
  String get financePotsSummaryGoals => '目标';

  @override
  String financePotsSummaryGoalsReached(int reached, int total) {
    return '已达成 $reached/$total';
  }

  @override
  String get financePotsSummaryNoGoals => '暂无目标';

  @override
  String get financePotsWithdraw => '取出';

  @override
  String get financePotsMoveMoney => '转到其他储蓄罐';

  @override
  String get financePotsMove => '转移';

  @override
  String get financePotsAutoSave => '自动存钱';

  @override
  String get financePotsSetUpAutoSave => '设置自动存钱';

  @override
  String get financePotsMoveEarlier => '前移';

  @override
  String get financePotsMoveLater => '后移';

  @override
  String financePotsWithdrawTitle(String name) {
    return '从「$name」取钱';
  }

  @override
  String financePotsMoveTitle(String name) {
    return '从「$name」转钱';
  }

  @override
  String get financePotsMoveTo => '转至';

  @override
  String financePotsInThisPot(String amount) {
    return '此储蓄罐中：$amount';
  }

  @override
  String financePotsNotEnough(String amount) {
    return '此储蓄罐中只有 $amount。';
  }

  @override
  String financePotsAll(String amount) {
    return '全部（$amount）';
  }

  @override
  String financePotsFillGoal(String amount) {
    return '补足目标（$amount）';
  }

  @override
  String get financePotsAmount => '金额';

  @override
  String financePotsAutoSaveChip(String amount, String cadence) {
    return '$amount · $cadence';
  }

  @override
  String financePotsAutoSaveNext(String date) {
    return '下次：$date';
  }

  @override
  String get financePotsAutoSavePaused => '已暂停';

  @override
  String financePotsPaceOnTrack(String date) {
    return '按计划将于 $date 达成';
  }

  @override
  String financePotsPaceBehind(String date) {
    return '落后：按当前速度将于 $date 达成';
  }

  @override
  String financePotsPaceProjected(String date) {
    return '按当前速度将于 $date 达成';
  }

  @override
  String get financePotsPaceStalled => '最近没有增长。存入一些钱开始吧。';

  @override
  String get financePotsSavingsGoalTitle => '储蓄目标';

  @override
  String get financePotDetailInThisMonth => '本月存入';

  @override
  String get financePotDetailOutThisMonth => '本月支出';

  @override
  String get financePotDetailMonthlyPace => '月均速度（90 天）';

  @override
  String get financePotDetailWithdrawal => '取出';

  @override
  String get financeRecurringApplyDue => '立即执行到期项';

  @override
  String financeRecurringApplied(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已执行 $count 条到期记录。',
    );
    return '$_temp0';
  }

  @override
  String get financeRecurringFixedHeader => '固定支出和收入';

  @override
  String get financeRecurringEmpty => '可以添加房租、Spotify 或工资等项目。';

  @override
  String get financeRecurringAutoHeader => '自动分配';

  @override
  String get financeRecurringCreatePotFirst => '请先创建一个储蓄罐。';

  @override
  String get financeRecurringAutoHint => '每周或每月自动把主余额中的资金转入储蓄罐。';

  @override
  String get financeRecurringNoRules => '还没有分配规则。';

  @override
  String financeRecurringBillsDueSoon(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 笔账单即将到期',
    );
    return '$_temp0';
  }

  @override
  String get financeRecurringOverdue => '已逾期';

  @override
  String get financeRecurringDueToday => '今天到期';

  @override
  String get financeRecurringDueTomorrow => '明天到期';

  @override
  String financeRecurringDueInDays(int days) {
    return '$days 天后到期';
  }

  @override
  String get financeRecurringWeekly => '每周';

  @override
  String get financeRecurringMonthly => '每月';

  @override
  String financeRecurringRowSubtitle(String cadence, String date) {
    return '$cadence · 下次 $date';
  }

  @override
  String financeRecurringRowBillSubtitle(
    String cadence,
    int days,
    String date,
  ) {
    return '$cadence · 账单，提前 $days 天提醒 · 下次 $date';
  }

  @override
  String financeRecurringToPot(String name) {
    return '转入 $name';
  }

  @override
  String get financeRecurringPotFallback => '储蓄罐';

  @override
  String get financeRecurringNewEntry => '新建定期记录';

  @override
  String get financeRecurringFixedCost => '固定支出';

  @override
  String get financeRecurringFixedIncome => '固定收入';

  @override
  String get financeRecurringNameHint => '例如：Spotify';

  @override
  String get financeRecurringRepeats => '重复';

  @override
  String get financeRecurringFirstDue => '首次到期日';

  @override
  String get financeRecurringPotOptional => '储蓄罐（可选）';

  @override
  String get financeRecurringFromMain => '从主余额';

  @override
  String get financeRecurringToMain => '转入主余额';

  @override
  String get financeRecurringCategoryOptional => '分类（可选）';

  @override
  String get financeRecurringNoCategory => '无分类';

  @override
  String get financeRecurringTreatAsBill => '设为账单/订阅，并显示在“即将到期”中';

  @override
  String get financeRecurringRemindDays => '到期前提前多少天提醒我';

  @override
  String get financeRecurringEnterNameAndAmount => '请输入名称和有效金额。';

  @override
  String get financeRecurringInvalidReminder => '请输入有效的提醒天数。';

  @override
  String get financeRecurringNewRule => '新建分配规则';

  @override
  String get financeRecurringPot => '储蓄罐';

  @override
  String get financeRecurringAmountType => '金额类型';

  @override
  String get financeRecurringFixedEuro => '固定 €';

  @override
  String get financeRecurringPercentOfBalance => '余额的 %';

  @override
  String get financeRecurringAmountPerPeriod => '每期金额';

  @override
  String get financeRecurringPercent => '百分比';

  @override
  String get financeRecurringPercentHint => '例如：25';

  @override
  String get financeRecurringFirstRun => '首次执行日期';

  @override
  String get financeRecurringEnterValidAmount => '请输入有效金额。';

  @override
  String get financeRecurringPercentRange => '请输入 0 到 100 之间的百分比。';

  @override
  String get financeRecurringAddRule => '添加规则';

  @override
  String financeSubsPossibleCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 项可能的订阅',
    );
    return '$_temp0';
  }

  @override
  String financeSubsMonthlyEstimate(String amount) {
    return '≈ $amount/月';
  }

  @override
  String get financeSubsExplainer => '这些扣款定期重复出现，但尚未被追踪。';

  @override
  String get financeSubsCadenceWeekly => '每周';

  @override
  String get financeSubsCadenceMonthly => '每月';

  @override
  String financeSubsRowDetail(
    String cadence,
    String amount,
    String count,
    String date,
  ) {
    return '$cadence · $amount · 出现 $count 次 · 最近 $date';
  }

  @override
  String get financeSubsNotSubscription => '不是订阅';

  @override
  String financeSubsTrackedSnack(String name, String date) {
    return '$name 已加入账单，下次到期日为 $date。';
  }

  @override
  String get financeSubsTrackAsBill => '作为账单追踪';

  @override
  String get financeReportsNothingToExport => '此期间没有可导出的内容。';

  @override
  String get financeReportsExportTitle => '导出交易';

  @override
  String financeReportsExported(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已导出 $count 笔交易。',
    );
    return '$_temp0';
  }

  @override
  String financeReportsExportFailed(String error) {
    return '导出失败：$error';
  }

  @override
  String get financeReportsExporting => '正在导出…';

  @override
  String get financeReportsMonthTab => '月';

  @override
  String get financeReportsYearTab => '年';

  @override
  String get financeReportsIncome => '收入';

  @override
  String get financeReportsSpent => '支出';

  @override
  String get financeReportsNet => '净额';

  @override
  String get financeReportsSavingsRate => '储蓄率';

  @override
  String get financeReportsSavingsRateNote => '未花费的收入占比';

  @override
  String get financeReportsLastMonth => '上个月';

  @override
  String get financeReportsLastYear => '去年';

  @override
  String financeReportsVsPrevious(String delta, String period) {
    return '$delta，相比$period';
  }

  @override
  String get financeReportsSpendingByCategory => '按类别的支出';

  @override
  String get financeReportsComparedMonth => '与上一个月相比。';

  @override
  String get financeReportsComparedYear => '与上一年相比。';

  @override
  String get financeReportsNoSpending => '此期间没有支出。';

  @override
  String get financeReportsUncategorized => '未分类';

  @override
  String financeReportsPercentOfSpending(int percent) {
    return '占支出的 $percent%';
  }

  @override
  String financeReportsOverBudget(String amount) {
    return '超出预算 $amount';
  }

  @override
  String financeReportsWithinBudget(String amount) {
    return '在 $amount 预算之内';
  }

  @override
  String get financeReportsTopMerchants => '主要商家';

  @override
  String get financeReportsMonthByMonth => '逐月';

  @override
  String get financeReportsYearNotStarted => '今年尚未开始。';

  @override
  String financeReportsNoEntriesTitle(String period) {
    return '$period 没有记录';
  }

  @override
  String get financeReportsNoEntriesBody => '添加一笔交易或导入银行对账单，这份报告就会自动填充。';

  @override
  String financeReportsJumpTo(String period) {
    return '前往 $period';
  }

  @override
  String financeReportsRatePoints(String delta, String period) {
    return '与$period相比 $delta 个百分点';
  }

  @override
  String get financeReportsSpendingPace => '支出节奏';

  @override
  String get financeReportsPaceMonth => '按天累计，与上个月对比。';

  @override
  String get financeReportsPaceYear => '按月累计，与上一年对比。';

  @override
  String financeReportsProjected(String amount) {
    return '预计达到 $amount';
  }

  @override
  String financeReportsPerDay(String amount) {
    return '每天 $amount';
  }

  @override
  String get financeReportsLargestExpenses => '最大支出';

  @override
  String get financeReportsIncomeSources => '收入来源';

  @override
  String financeReportsExpenseCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 笔支出',
    );
    return '$_temp0';
  }

  @override
  String financeReportsMoreCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '还有 $count 笔',
    );
    return '$_temp0';
  }

  @override
  String get financeReportsTapMonth => '点按某个月份即可打开。';

  @override
  String get financeReportsProjection => '预测';

  @override
  String get financeReconTitle => '对账单核对';

  @override
  String get financeReconEndBeforeStart => '结束日期必须等于或晚于开始日期。';

  @override
  String get financeReconInvalidBalances => '请以欧元输入有效的期初和期末余额。';

  @override
  String get financeReconIntro =>
      '请输入开始日期前一刻的期初余额，以及结束日期结束时的期末余额。Luma 会计入所有钱袋的收入和支出；钱袋之间的分配不会改变这一余额。';

  @override
  String get financeReconStartDate => '开始日期';

  @override
  String get financeReconClosingDate => '结束日期';

  @override
  String get financeReconOpeningBalance => '对账单期初余额';

  @override
  String get financeReconClosingBalance => '对账单期末余额';

  @override
  String get financeReconLoadEntries => '加载对账单明细';

  @override
  String get financeReconReplaceEntries => '替换对账单明细';

  @override
  String get financeReconClearEntries => '清除对账单明细';

  @override
  String get financeReconOptionalHelp =>
      '可选：读取导出的交易文件以查找明细。请在上方输入对账单余额；加载文件不会添加任何内容。';

  @override
  String financeReconEntriesLoaded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已加载 $count 条对账单明细。',
    );
    return '$_temp0 请使用上方整个对账单期间的日期。';
  }

  @override
  String get financeReconReadMerchantsFailed => '无法读取商家。';

  @override
  String get financeReconReadTransactionsFailed => '无法读取交易。';

  @override
  String get financeReconCompare => '比较余额';

  @override
  String financeReconCalculatedClosing(String amount) {
    return '计算得出的期末余额：$amount';
  }

  @override
  String financeReconStatementClosing(String amount) {
    return '对账单期末余额：$amount';
  }

  @override
  String get financeReconMatch => '余额一致';

  @override
  String financeReconDifferenceLower(String amount) {
    return '差额：$amount（Luma 偏低）';
  }

  @override
  String financeReconDifferenceHigher(String amount) {
    return '差额：$amount（Luma 偏高）';
  }

  @override
  String get financeReconCheckHint =>
      '请检查期初余额、日期和已包含的明细。如果您记录了多个银行账户，请在下方排除属于其他账户的资金变动。建议并不代表某条明细有误。';

  @override
  String financeReconClosingFromFile(String amount) {
    return '根据文件明细得出的期末余额：$amount';
  }

  @override
  String get financeReconFileDoesNotReach =>
      '文件明细与期初余额无法得出对账单期末余额。请检查导出文件是否涵盖整个期间。';

  @override
  String financeReconOutsidePeriod(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '有 $count 条文件明细不在所选期间内。',
    );
    return '$_temp0';
  }

  @override
  String financeReconMatchedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已按日期、方向和金额配对 $count 条明细。描述可能不同；日期错位的记录会显示为未配对。',
    );
    return '$_temp0';
  }

  @override
  String financeReconReviewPairs(int count) {
    return '检查描述不同的配对（$count）';
  }

  @override
  String financeReconLumaEntry(String note) {
    return 'Luma：$note';
  }

  @override
  String financeReconStatementSubtitle(String description, String details) {
    return '对账单：$description\n$details';
  }

  @override
  String financeReconPossiblyMissing(int count) {
    return 'Luma 中可能缺少（$count）';
  }

  @override
  String get financeReconReviewMissing => '检查缺失明细以导入';

  @override
  String financeReconNotPaired(int count) {
    return '未与对账单配对的 Luma 记录（$count）';
  }

  @override
  String get financeReconNoUnmatched => '没有未配对的明细。';

  @override
  String financeReconDuplicateTitle(int count, String note) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 条记录：$note',
    );
    return '$_temp0';
  }

  @override
  String get financeReconSameDescription => '相同描述';

  @override
  String financeReconDuplicateDetail(String date, String amount, String ids) {
    return '$date · 每笔 $amount · ID $ids';
  }

  @override
  String financeReconPossibleDuplicates(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '可能的重复记录（$count 组）',
    );
    return '$_temp0';
  }

  @override
  String get financeReconRemovalExplains => '删除后可解释差额的记录';

  @override
  String get financeReconReviewIncluded => '检查已包含的现金记录';

  @override
  String get financeReconNoCashEntries => '此期间没有现金记录。';

  @override
  String get financeReconIncludeAll => '重新包含所有记录';

  @override
  String financeReconKindId(String kind, int id) {
    return '$kind #$id';
  }

  @override
  String get financeReconKindIncome => '收入';

  @override
  String get financeReconKindExpense => '支出';

  @override
  String get financeReconKindAllocation => '分配';

  @override
  String get financeReconMainPot => '主要';

  @override
  String get financeStocksNoChartDataAvailable => '没有可用的图表数据。';

  @override
  String get financeStocksNoChartData => '没有图表数据。';

  @override
  String get financeStocksPricesUpdated => '价格已更新。';

  @override
  String financeStocksUpdatedWithFailures(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已更新，但有 $count 个代码无法获取。',
    );
    return '$_temp0';
  }

  @override
  String financeStocksPortfolio(String amount) {
    return '投资组合 $amount';
  }

  @override
  String get financeStocksUpdatingPrices => '正在更新价格…';

  @override
  String get financeStocksAtCostNoQuote => '按成本价计算，暂无实时报价';

  @override
  String financeStocksPricesAsOf(String stamp) {
    return '价格截至 $stamp';
  }

  @override
  String get financeStocksForeignNotConverted => '部分外币价格尚未换算为欧元';

  @override
  String financeStocksDividendsButton(String amount) {
    return '股息 $amount';
  }

  @override
  String get financeStocksRefreshing => '正在刷新…';

  @override
  String get financeStocksAddHolding => '添加持仓';

  @override
  String get financeStocksNoHoldings => '暂无持仓';

  @override
  String get financeStocksNoHoldingsHint => '添加股票（如 AAPL 或 ASML）以关注其价格。';

  @override
  String financeStocksRemoveTitle(String ticker) {
    return '移除 $ticker？';
  }

  @override
  String get financeStocksDividendsKept => '其股息记录将被保留。';

  @override
  String get financeStocksAllHoldings => '全部持仓';

  @override
  String financeStocksHoldingsCombined(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '共 $count 项持仓',
    );
    return '$_temp0';
  }

  @override
  String get financeStocksShowAll => '显示全部';

  @override
  String financeStocksHoldingLine(String shares, String price, String details) {
    return '$shares @ $price$details';
  }

  @override
  String get financeStocksAtCost => '（成本）';

  @override
  String get financeStocksNoFxRate => '无汇率';

  @override
  String get financeStocksLogDividend => '记录股息';

  @override
  String get financeStocksEnterHoldingFields => '请输入代码、股数和平均成本。';

  @override
  String get financeStocksTicker => '代码';

  @override
  String get financeStocksTickerHint => '例如 AAPL 或 ASML.NL';

  @override
  String get financeStocksNameOptional => '名称（可选）';

  @override
  String get financeStocksNameHint => '留空则自动填写';

  @override
  String get financeStocksShares => '股数';

  @override
  String get financeStocksSharesHint => '例如 10';

  @override
  String get financeStocksAvgCost => '每股平均成本（以该股票的货币计）';

  @override
  String get financeStocksEnterAmount => '请输入您收到的金额。';

  @override
  String financeStocksDividendFrom(String ticker) {
    return '来自 $ticker 的股息';
  }

  @override
  String get financeStocksLog => '记录';

  @override
  String get financeStocksReceived => '实收（税后，欧元）';

  @override
  String get financeStocksPaidOn => '支付日期';

  @override
  String get financeStocksNoteOptional => '备注（可选）';

  @override
  String get financeStocksAlsoIncome => '同时将其作为收入计入我的主余额';

  @override
  String get financeStocksDividendsTitle => '股息';

  @override
  String financeStocksDividendTotals(String thisYear, String allTime) {
    return '今年 $thisYear · 累计 $allTime';
  }

  @override
  String get financeStocksLogOneHint => '请从持仓的 ⋮ 菜单中记录。';

  @override
  String get financeStocksPortfolioTitle => '投资组合';

  @override
  String get financeStocksMarketValue => '市值';

  @override
  String get financeStocksTotalReturn => '总收益';

  @override
  String get financeStocksToday => '今日';

  @override
  String get financeStocksInvested => '投入成本';

  @override
  String financeStocksHoldingsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个持仓',
      one: '1 个持仓',
    );
    return '$_temp0';
  }

  @override
  String financeStocksAllTime(String amount) {
    return '累计 $amount';
  }

  @override
  String get financeStocksColHolding => '持仓';

  @override
  String get financeStocksColAvgCost => '平均成本';

  @override
  String get financeStocksColPrice => '价格';

  @override
  String get financeStocksColDay => '当日';

  @override
  String get financeStocksColValue => '价值';

  @override
  String get financeStocksColReturn => '收益';

  @override
  String get financeStocksColWeight => '占比';

  @override
  String get financeStocksRangeStart => '起始';

  @override
  String get financeStocksRangeHigh => '最高';

  @override
  String get financeStocksRangeLow => '最低';

  @override
  String get financeStocksRangeChange => '变动';

  @override
  String get financeStocksKeyStats => '关键数据';

  @override
  String get financeStocksPrevClose => '昨收';

  @override
  String get financeStocksDayRange => '日内区间';

  @override
  String get financeStocksYearRange => '52 周区间';

  @override
  String get financeStocksVolume => '成交量';

  @override
  String get financeStocksExchange => '交易所';

  @override
  String get financeStocksFxRate => '汇率';

  @override
  String get financeStocksCostBasis => '成本基础';

  @override
  String get financeStocksUnrealized => '未实现收益';

  @override
  String get financeStocksDividendsReceived => '已收股息';

  @override
  String get financeStocksYieldOnCost => '成本收益率';

  @override
  String get financeStocksLiveStatsUnavailable => '暂时无法获取该代码的实时数据。';

  @override
  String get financeStocksInsights => '洞察';

  @override
  String get financeStocksLargestPosition => '最大持仓';

  @override
  String get financeStocksBestPerformer => '表现最佳';

  @override
  String get financeStocksWorstPerformer => '表现最差';

  @override
  String get financeStocksSelectHint => '选择一个持仓以查看其关键数据。';

  @override
  String get financeStocksAllocation => '配置';

  @override
  String get financeTxnImportData => '导入数据';

  @override
  String get financeTxnAddEntry => '添加记录';

  @override
  String get financeTxnEmptySubtitle => '添加您的支出或收入，它会显示在这里。';

  @override
  String get financeTxnNoMatchTitle => '没有匹配的记录';

  @override
  String get financeTxnNoMatchSubtitle => '请尝试其他搜索或清除筛选条件。';

  @override
  String get financeTxnClearFilters => '清除筛选';

  @override
  String get financeTxnSearchHint => '搜索备注、公司、类别…';

  @override
  String get financeTxnReconcile => '核对对账单';

  @override
  String get financeTxnCategoryAll => '所有类别';

  @override
  String get financeTxnPotAll => '所有储蓄罐';

  @override
  String get financeTxnPot => '储蓄罐';

  @override
  String get financeTxnAllTypes => '所有类型';

  @override
  String get financeTxnKindExpenses => '支出';

  @override
  String get financeTxnKindIncome => '收入';

  @override
  String get financeTxnKindAllocations => '分配';

  @override
  String get financeTxnExpenseTitle => '支出';

  @override
  String get financeTxnAllocationTitle => '分配';

  @override
  String financeTxnEntriesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 条记录',
    );
    return '$_temp0';
  }

  @override
  String get financeTxnSummaryIn => '收入';

  @override
  String get financeTxnSummaryOut => '支出';

  @override
  String get financeTxnSummaryNet => '净额';

  @override
  String get financeTxnDuplicate => '复制';

  @override
  String syncLabelHomeLayout(String family) {
    return '主页布局（$family）';
  }

  @override
  String get syncLabelFamilyDesktop => '桌面';

  @override
  String get syncLabelFamilyPhone => '手机';

  @override
  String get syncLabelAssistantMemory => '助手记忆';

  @override
  String get syncLabelAiUsage => 'AI 用量（智能体、资料库和用量）';

  @override
  String get syncLabelQrCodes => '二维码';

  @override
  String get syncLabelMindMaps => '思维导图';

  @override
  String get syncLabelWhiteboards => '白板';

  @override
  String get syncLabelSteamTools => 'Steam 工具';

  @override
  String get syncLabelServerTycoon => '服务器大亨';

  @override
  String get syncLabelSmartHomePresets => '智能家居预设';

  @override
  String get syncLabelAudioToolsEq => '音频工具均衡器';

  @override
  String get syncLabelSftpSites => 'SFTP 站点';

  @override
  String get syncLabelMediaDownloaderHistory => '媒体下载历史';

  @override
  String get splashDevBuild => '开发版';

  @override
  String get splashFreeEdition => '免费版';

  @override
  String splashPlanEdition(String plan) {
    return '$plan 版';
  }

  @override
  String get p2pDebugLogEmpty => '还没有调试日志。';

  @override
  String p2pDebugLogReadFailed(String error) {
    return '无法读取调试日志：$error';
  }

  @override
  String p2pLinkConnectionError(String error) {
    return '连接错误：$error';
  }

  @override
  String p2pLinkInvalidFrame(String error) {
    return '无效数据帧：$error';
  }

  @override
  String get p2pLinkMalformedControl => '控制消息格式错误。';

  @override
  String get p2pLinkMalformedBlob => '数据块头格式错误。';

  @override
  String get p2pLinkMalformedShareChunk => '共享数据块头格式错误。';

  @override
  String get p2pLinkHandshakeNotSameAccount => '握手失败：不是同一个账户。';

  @override
  String p2pLinkHandshakeStartFailed(String error) {
    return '无法开始握手：$error';
  }

  @override
  String p2pLinkSendFailed(String error) {
    return '无法发送到另一台设备：$error';
  }

  @override
  String get p2pLinkAuthFailed => '一个数据帧未通过真实性校验；连接已关闭。';

  @override
  String get p2pLinkPayloadMismatch => '数据长度与其头部不符。';

  @override
  String get p2pLinkHandshakeUnexpected => '握手失败：意外的消息。';

  @override
  String get p2pLinkHandshakeNotSignedIn => '握手失败：此设备未登录。';

  @override
  String get p2pLinkHandshakeUpdateBoth => '握手失败：请在两台设备上更新 luma。';

  @override
  String get p2pLinkHandshakeInvalidHello => '握手失败：无效的 hello。';

  @override
  String get p2pSetUpSyncFirst => '请先设置设备同步。';

  @override
  String get p2pAccountNotReady => '账户尚未就绪。';

  @override
  String p2pCouldNotStartDiscovery(String error) {
    return '无法开始搜索设备：$error';
  }

  @override
  String p2pCouldNotResolvePeer(String name) {
    return '无法找到 $name。';
  }

  @override
  String p2pCouldNotConnectTo(String endpoint, String error) {
    return '无法连接到 $endpoint（$error）。';
  }

  @override
  String get p2pUnknownDevice => '未知设备';

  @override
  String get p2pDefaultDeviceName => 'luma 设备';

  @override
  String get securityRequiresHttps => '私有服务器连接需要使用 HTTPS。';

  @override
  String get petAutoClickerBackToPet => '返回宠物';

  @override
  String get petAutoClickerIntervalTitle => '间隔';

  @override
  String get petAutoClickerClickTitle => '点击';

  @override
  String get petAutoClickerLocationRepeatTitle => '位置与重复';

  @override
  String get petAutoClickerMilliseconds => '毫秒';

  @override
  String get petAutoClickerDoubleClick => '双击';

  @override
  String get petAutoClickerCursor => '光标';

  @override
  String get petAutoClickerFixed => '固定';

  @override
  String get petAutoClickerNoPointSelected => '未选择位置';

  @override
  String petAutoClickerMoveCursor(int seconds) {
    return '移动光标… $seconds';
  }

  @override
  String get petAutoClickerPickPoint => '选择位置';

  @override
  String get petAutoClickerStopAfterAmount => '达到设定次数后停止';

  @override
  String get petAutoClickerNumberOfClicks => '点击次数';

  @override
  String petAutoClickerClicksDone(String count) {
    return '$count 次点击';
  }

  @override
  String petAutoClickerReady(String hotKey) {
    return '就绪 · $hotKey';
  }

  @override
  String get secretStoreVerificationFailed => '安全存储验证失败。';

  @override
  String get secretStoreConflictingKeys => '加密密钥冲突；恢复前需要检查。';

  @override
  String get secretStoreInvalidKey => '已保存的加密密钥无效。';

  @override
  String get devicesSetupTitle => '在设备之间直接同步';

  @override
  String get devicesSetupBody =>
      '无需服务器——只需在你的设备之间共享一个邮箱和密码，仅用于在 Wi-Fi 中互相识别。已有 luma 云账户？请在上方登录，这项功能会自动开启。';

  @override
  String get devicesErrorInvalidEmail => '请输入有效的邮箱地址。';

  @override
  String get devicesErrorPasswordShort => '至少使用 10 个字符——此密码同时也保护你的加密数据。';

  @override
  String get devicesEnableTitle => '启用设备同步';

  @override
  String get devicesEnableBody =>
      '在每台要配对的设备上输入相同的邮箱和密码——它们永远不会离开这台设备，也不会接触服务器。它们只用来证明你的设备属于同一个人。';

  @override
  String get devicesPasswordWarning =>
      '如果在配对第二台设备时输错密码，它就不会被识别为同一个账户——没有服务器可以用来核对或重置。';

  @override
  String devicesLocalOnly(String email) {
    return '仅本地 — $email（未备份到任何地方）';
  }

  @override
  String get devicesTurnOff => '关闭';

  @override
  String get devicesConnectedHeading => '已连接';

  @override
  String get devicesNoneConnected => '尚未连接任何设备。';

  @override
  String get devicesNearby => '附近';

  @override
  String get devicesTurnOnDiscovery => '开启发现功能，以查找此 Wi-Fi 上的其他设备。';

  @override
  String get devicesSearching => '正在搜索……尚未找到其他设备。';

  @override
  String get devicesSameNetworkHint => '两台设备必须处于同一网络。使用移动数据（5G/4G）？请改用热点。';

  @override
  String get devicesHowHotspot => '如何操作？';

  @override
  String get devicesConnectManually => '手动连接……';

  @override
  String get devicesAutoSync => '自动同步';

  @override
  String get devicesAutoSyncHint => '自动同步会在几秒内把更改推送到已连接的设备。关闭时，点按设备并选择“立即同步”。';

  @override
  String get devicesViewDebugLog => '查看调试日志';

  @override
  String get devicesThisDevice => '本设备';

  @override
  String devicesIpHint(String addresses) {
    return 'IP：$addresses——另一台设备必须处于同一网络才能找到此设备。';
  }

  @override
  String devicesListeningOnPort(String name, String port) {
    return '$name · 正在监听端口 $port';
  }

  @override
  String get devicesSync => '同步';

  @override
  String get devicesDisconnect => '断开连接';

  @override
  String get devicesConnect => '连接';

  @override
  String get devicesHotspotTitle => '没有共享 Wi-Fi？请使用热点';

  @override
  String get devicesHotspotBody =>
      '发现功能只能找到同一网络中的设备。如果你的手机使用移动数据而非 Wi-Fi，就没有可以互相找到的局域网——请改为开启手机自带的热点，并让另一台设备连接它。两台设备都连上同一网络后，这里的一切都会完全相同地运行。';

  @override
  String get devicesHotspotStep1 => '在手机上：设置 → 网络和互联网 → 热点和网络共享 → 开启 Wi-Fi 热点。';

  @override
  String get devicesHotspotStep2 => '在另一台设备上：像连接其他网络一样，连接该热点的 Wi-Fi。';

  @override
  String get devicesHotspotStep3 => '回到这里，在两台设备上开启发现功能（或先关闭再重新开启）。';

  @override
  String get devicesGotIt => '知道了';

  @override
  String get devicesDebugLogTitle => 'P2P 调试日志';

  @override
  String get devicesTurnOffTitle => '关闭设备同步？';

  @override
  String get devicesTurnOffBody =>
      '这会断开所有已配对的设备，并忘记本设备的同步身份。你随时可以用相同的邮箱和密码重新设置。';

  @override
  String get devicesErrorHostPort => '请输入主机地址和有效端口（1–65535）。';

  @override
  String get devicesConnectManualTitle => '手动连接';

  @override
  String get devicesManualBody =>
      '当发现功能无法看到另一台设备时使用，例如防火墙阻止了 mDNS。请输入对方“设备”界面中显示的地址。';

  @override
  String get devicesHost => '主机';

  @override
  String get devicesPort => '端口';

  @override
  String get settingsAccentLavender => '薰衣草色';

  @override
  String get settingsAccentIndigo => '靛蓝色';

  @override
  String get settingsAccentOcean => '海洋蓝';

  @override
  String get settingsAccentTeal => '青绿色';

  @override
  String get settingsAccentForest => '森林绿';

  @override
  String get settingsAccentAmber => '琥珀色';

  @override
  String get settingsAccentCoral => '珊瑚色';

  @override
  String get settingsAccentRose => '玫瑰色';

  @override
  String get settingsHomeScreenTitle => '你的主屏幕';

  @override
  String get settingsHomeScreenSub =>
      '排列和调整方块大小，固定你常用的内容，并选择要显示的内容。布局会在相同设备格式内同步。';

  @override
  String get settingsHomeScreenEdit => '编辑主屏幕';

  @override
  String get syncSettingsHeadline => '在每台设备上保留你的内容';

  @override
  String get syncSettingsSignedOutBody =>
      '设置账户后，可在设备之间同步功能，支持 Google、GitHub 或邮箱加密码登录。所有内容在离开本设备前都会加密；只有在你为每项功能开启后才会同步。你也可以完全不使用服务器，通过自己的网络配对设备。';

  @override
  String get syncSettingsSessionExpired => '你的云端会话已过期，请重新登录。';

  @override
  String get syncSettingsSetUpAccount => '设置账户';

  @override
  String get syncSettingsEnterCode => '输入验证码';

  @override
  String syncSettingsPendingEmailCode(String email) {
    return '$email 正在等待批准。请输入我们发送到你邮箱的 6 位验证码以完成登录。在此之前，本设备不会与服务器联系，依赖服务器的插件将保持关闭。';
  }

  @override
  String syncSettingsAwaitingApproval(String email) {
    return '$email 已创建并验证，正在等待服务器管理员批准。批准后直接登录即可。在此之前，本设备不会与服务器联系，依赖服务器的插件将保持关闭。';
  }

  @override
  String syncSettingsPendingApproval(String email) {
    return '$email 正在等待服务器管理员批准。在此期间无需任何操作，管理员批准后直接登录即可。在此之前，本设备不会与服务器联系，依赖服务器的插件将保持关闭。';
  }

  @override
  String get syncSettingsResendCode => '重新发送验证码';

  @override
  String get syncSettingsUseDifferentEmail => '使用其他邮箱';

  @override
  String get syncSettingsSyncedToCloud => '已同步到云端';

  @override
  String syncSettingsSyncedToCloudWith(String providers) {
    return '已同步到云端 — 使用 $providers 登录';
  }

  @override
  String get syncSettingsWaitingForReapproval => '等待批准。此设备每分钟会重新检查一次';

  @override
  String get syncSettingsCheckApprovalNow => '立即检查';

  @override
  String syncSettingsSyncError(String error) {
    return '同步出现问题：$error';
  }

  @override
  String get syncSettingsProviderSeparator => ' 或 ';

  @override
  String get syncSettingsLocalOnly => '仅本地 — 在你的设备之间直接同步，不经过服务器';

  @override
  String get syncSettingsBackUpToServer => '备份到服务器…';

  @override
  String get syncSettingsWhatSyncs => '从本设备同步的内容';

  @override
  String get syncSettingsWhatSyncsBody =>
      '默认全部关闭。只有你在这里开启的内容才会离开本设备，并在上传前用你的密码加密。首次开启已有同步数据的功能时，服务器上的副本会替换本设备上的副本。';

  @override
  String get syncSettingsAutomaticTooltip => '偏好设置、助手记忆和匹配设备的主页布局始终同步，无法关闭。';

  @override
  String get syncSettingsAlwaysOn => '始终开启';

  @override
  String syncSettingsPlanSyncsOn(String label, String plan) {
    return '$label 从 $plan 套餐及以上开始同步。';
  }

  @override
  String syncSettingsPlanBadge(String plan) {
    return '$plan 套餐';
  }

  @override
  String syncSettingsStopSyncingTitle(String label) {
    return '停止同步 $label？';
  }

  @override
  String syncSettingsStopSyncingBody(String label) {
    return '本设备将停止上传 $label。是否同时删除服务器上保存的副本？（仍在同步 $label 的其他设备可能会再次上传。）';
  }

  @override
  String get syncSettingsKeepOnServer => '保留在服务器上';

  @override
  String get syncSettingsDeleteFromServer => '从服务器删除';

  @override
  String syncSettingsPlanNeededTitle(String plan) {
    return '需要 $plan 套餐';
  }

  @override
  String syncSettingsPlanNeededBody(String label, String plan) {
    return '$label 在 $plan 套餐及以上会同步到服务器。无论如何它都可以在本设备上正常使用，只有在设备之间同步时才需要该套餐。';
  }

  @override
  String get syncSettingsSeePlans => '查看套餐';

  @override
  String get syncSettingsLimitTitle => '已达到同步上限';

  @override
  String syncSettingsLimitBody(int limit) {
    String _temp0 = intl.Intl.pluralLogic(
      limit,
      locale: localeName,
      other: '$limit 项',
    );
    return '你的套餐一次最多可将 $_temp0功能同步到服务器。关闭一项，或升级套餐以同步更多。';
  }

  @override
  String get syncSettingsUpgradePlan => '升级套餐';

  @override
  String get syncSettingsWhatSyncsShort => '默认关闭，离开此设备前会用你的密码加密。';

  @override
  String get syncSettingsAlwaysSynced => '始终同步';

  @override
  String syncSettingsEnabledCount(int count, int total) {
    return '已开启 $count/$total';
  }

  @override
  String syncSettingsSlotsUsed(int count, int limit) {
    return '已用 $count/$limit 个名额';
  }

  @override
  String get syncSettingsNoMatches => '没有匹配的功能。';

  @override
  String get syncSettingsAccountOptions => '账户选项';

  @override
  String get syncSettingsStorage => '存储空间';

  @override
  String get syncSettingsSyncToSeeUsage => '同步后查看用量';

  @override
  String syncSettingsUsedOf(String used, String quota) {
    return '已用 $used，共 $quota';
  }

  @override
  String get syncSettingsNothingSavedYet => '服务器上还没有保存任何内容，请在下方开启某项以进行备份。';

  @override
  String get syncSettingsSyncing => '正在同步…';

  @override
  String get syncSettingsSyncFailed => '同步失败。';

  @override
  String get syncSettingsNotSyncedYet => '尚未同步。';

  @override
  String syncSettingsLastSynced(String time) {
    return '上次同步：$time';
  }

  @override
  String get syncSettingsSyncNow => '立即同步';

  @override
  String get syncSettingsSyncAll => '全部同步';

  @override
  String get syncSettingsChangePassword => '更改密码';

  @override
  String get syncSettingsCurrentPassword => '当前密码';

  @override
  String get syncSettingsNewPassword => '新密码';

  @override
  String get syncSettingsConfirmNewPassword => '确认新密码';

  @override
  String get syncSettingsPasswordReencryptNote =>
      '所有已同步的数据都将用新密码重新加密。其他设备会要求你重新登录。';

  @override
  String get syncSettingsPasswordTooShort => '请至少使用 10 个字符。';

  @override
  String get syncSettingsPasswordMismatch => '两次输入的新密码不一致。';

  @override
  String get syncSettingsDevicesSignedInTitle => '已登录的设备';

  @override
  String get syncSettingsDevicesSignedIn => '已登录的设备…';

  @override
  String get syncSettingsAskDeleteData => '申请删除我的数据…';

  @override
  String get syncSettingsDeleteAccount => '删除账户…';

  @override
  String get syncSettingsDataSyncsDirectly =>
      '这些数据直接与已配对的设备同步。请见下方的“设备”来连接或关闭设备。';

  @override
  String get syncSettingsRecoveryKeySetUp => '已设置恢复密钥 — 即使忘记密码，也不会丢失已同步的数据。';

  @override
  String get syncSettingsRecoveryKeyMissing =>
      '没有恢复密钥。如果忘记密码，重置密码会清除服务器上你已同步的数据。';

  @override
  String get syncSettingsManage => '管理…';

  @override
  String get syncSettingsSetUp => '设置…';

  @override
  String get syncSettingsRecoveryKeyCopied => '恢复密钥已复制。';

  @override
  String get syncSettingsRecoveryKeyWriteDown =>
      '请把它记下来，或保存在密码管理器中。luma 不会保存副本，也无法再次显示。';

  @override
  String get syncSettingsRecoveryKeyFooter => '如果忘记密码，请在重置页面输入此密钥，你已同步的数据将会保留。';

  @override
  String get syncSettingsRecoveryKeySaved => '我已保存';

  @override
  String get syncSettingsRecoveryKeyTitle => '恢复密钥';

  @override
  String get syncSettingsYourRecoveryKey => '你的恢复密钥';

  @override
  String get syncSettingsRecoveryHasKeyBody =>
      '此账户已有恢复密钥。如果你丢失了它，请重新生成一个 — 一旦生成，旧密钥会立即失效。';

  @override
  String get syncSettingsRecoveryNoKeyBody =>
      '你的同步数据使用由密码派生的密钥加密，因此任何人（包括服务器）都无法读取。这也意味着，忘记密码通常会清除这些数据。\n\n恢复密钥是另一种进入账户的方式。请妥善保存，这样重置密码时所有已同步的数据都会保留。';

  @override
  String get syncSettingsMakeNewKey => '生成新密钥';

  @override
  String get syncSettingsCreateRecoveryKey => '创建恢复密钥';

  @override
  String get syncSettingsUnknownDevice => '未知设备';

  @override
  String get syncSettingsThisDevice => '本设备';

  @override
  String syncSettingsSignedInOn(String date) {
    return '登录于 $date';
  }

  @override
  String get syncSettingsCurrentSession => '当前';

  @override
  String get syncSettingsRevoke => '撤销';

  @override
  String get syncSettingsNoOtherSessions => '没有其他活动会话。';

  @override
  String get syncSettingsDeletionPending => '已申请删除数据 — 等待服务器管理员决定。';

  @override
  String get syncSettingsDeletionDeclined => '服务器管理员拒绝了你的数据删除申请。';

  @override
  String syncSettingsDeletionSentNothingDeleted(String date) {
    return '发送于 $date。尚未删除任何内容。';
  }

  @override
  String syncSettingsDeletionDecided(String date) {
    return '决定于 $date。';
  }

  @override
  String syncSettingsDeletionDecidedWithNote(String date, String note) {
    return '决定于 $date。管理员留言：“$note”';
  }

  @override
  String get syncSettingsWithdraw => '撤回';

  @override
  String get syncSettingsDeletionWithdrawn => '已撤回删除申请。';

  @override
  String get syncSettingsAskDeleteTitle => '申请删除我的数据';

  @override
  String get syncSettingsDeletionPendingBody =>
      '你已有一条等待处理的申请。如果想发送另一条，请先在“同步与账户”面板中撤回它。';

  @override
  String get syncSettingsDeletionRequestBody =>
      '这将向服务器管理员发送申请，要求删除你的账户以及服务器上保存的所有同步快照。在管理员接受之前不会删除任何内容，你设备上的数据也不会受到影响。';

  @override
  String get syncSettingsWhyOptional => '原因（可选）';

  @override
  String get syncSettingsWhyHint => '你无需说明原因。';

  @override
  String get syncSettingsSendRequest => '发送申请';

  @override
  String get syncSettingsRequestSent => '申请已发送给服务器管理员。';

  @override
  String get syncSettingsDeleteAccountTitle => '删除账户？';

  @override
  String get syncSettingsDeleteAccountBody =>
      '这将永久删除你的账户以及服务器上所有的同步快照。你设备上的数据不会受影响。请输入密码以确认。';

  @override
  String get syncSettingsDeleteForever => '永久删除';

  @override
  String syncCollectionHomeLayout(Object family) {
    return '主页布局（$family）';
  }

  @override
  String get syncCollectionSettings => '设置';

  @override
  String get syncCollectionAssistantMemory => '助手记忆';

  @override
  String get syncCollectionAssistantChats => '助手对话';

  @override
  String get syncCollectionAssistantArtifacts => '助手文件';

  @override
  String get syncCollectionNotes => '笔记';

  @override
  String get syncCollectionFinance => '财务';

  @override
  String get syncCollectionPasswords => '密码';

  @override
  String get syncCollectionCalendar => '日历';

  @override
  String get syncCollectionBulletinBoard => '公告板';

  @override
  String get syncCollectionQrCodes => '二维码';

  @override
  String get syncCollectionCardWallet => '卡包';

  @override
  String get syncCollectionErrands => '待办事项';

  @override
  String get syncCollectionDataManagement => '数据管理';

  @override
  String get syncCollectionMoodJournal => '心情日记';

  @override
  String get syncCollectionAiUsage => 'AI 使用情况（智能体、资料库和用量）';

  @override
  String get syncCollectionSchool => '学校';

  @override
  String get syncCollectionMindMaps => '思维导图';

  @override
  String get syncCollectionWhiteboards => '白板';

  @override
  String get syncCollectionTextLibrary => '文本库';

  @override
  String get syncCollectionPriceTracker => '价格跟踪';

  @override
  String get syncCollectionWifiSpeedTest => 'Wi-Fi 速度测试';

  @override
  String get syncCollectionGroceries => '杂货清单';

  @override
  String get syncCollectionAirlineTycoon => '航空大亨';

  @override
  String get syncCollectionSteamTools => 'Steam 工具';

  @override
  String get syncCollectionServerTycoon => '服务器托管大亨';

  @override
  String get syncCollectionRecipeBook => '食谱';

  @override
  String get syncCollectionMinecraftLauncher => 'Minecraft 启动器';

  @override
  String get syncCollectionUsage => '使用情况';

  @override
  String get syncCollectionFreeSketch => '自由速写';

  @override
  String get syncCollectionSmartHomePresets => '智能家居预设';

  @override
  String get syncCollectionAudioToolsEq => 'Audio Tools 均衡器';

  @override
  String get syncCollectionAutoClicker => '自动点击器';

  @override
  String get syncCollectionCalculator => '计算器';

  @override
  String get syncCollectionWorthCounter => '价值计数器';

  @override
  String get syncCollectionNfcTagEditor => 'NFC 标签编辑器';

  @override
  String get syncCollectionSftpSites => 'SFTP 站点';

  @override
  String get syncCollectionMediaDownloaderHistory => '媒体下载历史记录';

  @override
  String get syncCollectionTransportTracker => '交通跟踪';

  @override
  String get syncSettingsDeletionReasonLabel => '原因？（可选）';

  @override
  String get syncSettingsDeletionReasonHint => '你不必提供原因。';

  @override
  String get sceneAirlineTycoonDismissAwayReport => '关闭离线报告';

  @override
  String get sceneAirlineTycoonDismissMessage => '关闭消息';

  @override
  String get sceneAirlineTycoonConfirmDemolition => '确认拆除';

  @override
  String get sceneAirlineTycoonEarlier => '更早';

  @override
  String get sceneAirlineTycoonDragOntoAStand => '拖到停机位';

  @override
  String get sceneAirlineTycoonJetBridge => '登机桥';

  @override
  String get sceneAirlineTycoonCancelFlight => '取消航班';

  @override
  String get sceneAirlineTycoonLumaAirport => 'Luma 机场';

  @override
  String get sceneAirlineTycoonPreparingYourAirport => '正在准备你的机场…';

  @override
  String get sceneAirlineTycoonScenePreviewNoSave => '场景预览 · 不保存';

  @override
  String get sceneAirlineTycoonAirport => '机场';

  @override
  String get sceneAirlineTycoonDay10000 => '第 1 天 · 00:00';

  @override
  String get sceneAirlineTycoonResumeAirportSpace => '继续机场模拟（空格）';

  @override
  String get sceneAirlineTycoonResumeAirport => '继续机场模拟';

  @override
  String get sceneAirlineTycoonSimulationSpeed => '模拟速度';

  @override
  String get sceneAirlineTycoonNormalSpeed1 => '正常速度（1）';

  @override
  String get sceneAirlineTycoonFast2 => '快速（2）';

  @override
  String get sceneAirlineTycoonFastest3 => '最快（3）';

  @override
  String get sceneAirlineTycoonViewMode => '视图模式';

  @override
  String get sceneAirlineTycoonAirfieldRunwaysStandsAndBuildingsT =>
      '飞行区：跑道、停机位和建筑（T）';

  @override
  String get sceneAirlineTycoonAirportModeZoomInOnTheTerminalAndFurnishIt =>
      '机场模式：放大航站楼并布置大厅（T）';

  @override
  String get sceneAirlineTycoonFitAirport => '显示整个机场';

  @override
  String get sceneAirlineTycoonResetCamera => '重置相机';

  @override
  String get sceneAirlineTycoonTerminalCutawayC => '航站楼剖面（C）';

  @override
  String get sceneAirlineTycoonTerminalCutaway => '航站楼剖面';

  @override
  String get sceneAirlineTycoonConstructionGridG => '建造网格（G）';

  @override
  String get sceneAirlineTycoonConstructionGrid => '建造网格';

  @override
  String get sceneAirlineTycoonPerformanceStatsF3 => '性能统计（F3）';

  @override
  String get sceneAirlineTycoonPerformanceStats => '性能统计';

  @override
  String get sceneAirlineTycoonClosePanelEsc => '关闭面板（Esc）';

  @override
  String get sceneAirlineTycoonClosePanel => '关闭面板';

  @override
  String get sceneAirlineTycoonYourFirstDeparture => '你的首次起飞';

  @override
  String get sceneAirlineTycoonSignARegionalAirlineOrOpenYourOwnRoute =>
      '签约一家支线航空公司，或开通自己的航线。';

  @override
  String get sceneAirlineTycoonCheckTheFlightSchedule => '查看航班时刻表。';

  @override
  String get sceneAirlineTycoonResumeYourAirportAndFollowTheTurnaround =>
      '继续机场模拟并观察飞机周转。';

  @override
  String get sceneAirlineTycoonMeetTheAirlines => '了解航空公司';

  @override
  String get sceneAirlineTycoonRotate90R => '旋转 90°（R）';

  @override
  String get sceneAirlineTycoonCancelConstructionEsc => '取消建造（Esc）';

  @override
  String get sceneAirlineTycoonCancelConstruction => '取消建造';

  @override
  String get sceneAirlineTycoonAirportPanels => '机场面板';

  @override
  String get sceneAirlineTycoonCloseEsc => '关闭（Esc）';

  @override
  String get sceneAirlineTycoonCloseBuildingWindow => '关闭建筑窗口';

  @override
  String get sceneAirlineTycoonBuildingSections => '建筑分区';

  @override
  String get sceneAirlineTycoonNorth => '北';

  @override
  String get sceneAirlineTycoonN => '北 ↑';

  @override
  String get sceneTextLibraryBuildingYourLibrary => '正在构建你的书库…';

  @override
  String get sceneTextLibraryPreviousShelf => '上一个书架';

  @override
  String get sceneTextLibraryNextShelf => '下一个书架';

  @override
  String get sceneTextLibraryForward => '前进';

  @override
  String get sceneTextLibraryTurnLeft => '向左转';

  @override
  String get sceneTextLibraryTurnRight => '向右转';

  @override
  String get sceneTextLibraryPreviousPage => '上一页';

  @override
  String get sceneTextLibraryNextPage => '下一页';

  @override
  String syncServiceSyncLimitExceeded(Object limit) {
    return '你的方案最多可同时同步 $limit 项功能。升级方案即可同步更多功能。';
  }

  @override
  String syncServicePlanRequired(Object label, Object plan) {
    return '$label 需使用 $plan 方案或更高级别方案才能同步。';
  }

  @override
  String get syncOAuthSignInCancelled => '登录已取消。';

  @override
  String get syncOAuthBrowserTimeout => '等待浏览器响应超时。请重试。';

  @override
  String get syncOAuthDidNotComplete => '登录未完成。';

  @override
  String get syncServiceApprovalNotPending => '此设备上没有等待批准的账户。';

  @override
  String get syncServiceEmailVerificationNotPending => '此设备上没有待处理的邮箱验证。';

  @override
  String get syncServiceRecoveryKeyIncomplete =>
      '恢复密钥不完整。它由 8 组、每组 4 个字母和数字组成。';

  @override
  String get syncServiceNoRecoveryKey => '此账户没有恢复密钥。留空仍可重置；服务器上的同步副本将被删除。';

  @override
  String get syncServiceRecoveryKeyMismatch => '此恢复密钥不属于该账户。没有进行任何更改。';

  @override
  String get syncServiceApprovedAccountRequired => '请先使用已批准的账户登录。';

  @override
  String get syncServiceWrongDevicePassword => '此设备现有同步身份的密码错误。';

  @override
  String get syncServicePasswordReencryptFailed =>
      '密码已更改，但部分同步数据无法重新加密。旧密钥已保留在此设备的安全存储中以供恢复。请保留此设备及其数据。';

  @override
  String get syncCollectionInvalidSnapshot => '快照无效。';

  @override
  String get syncCollectionSnapshotNewerVersion => '此快照来自较新版本的应用。请先更新此设备上的应用。';

  @override
  String syncCollectionPasswordDecryptFailed(Object entryId) {
    return '无法解密用于同步的密码条目 $entryId（数据损坏或密钥文件已更改）。';
  }

  @override
  String get syncCollectionTotpDecryptFailed => '无法解密用于同步的 TOTP 条目。';

  @override
  String get syncCollectionSnapshotMissingPassword => '保险库快照中缺少密码。';

  @override
  String get syncCollectionSnapshotUnreadableTotp => '保险库快照中的 TOTP 无法读取。';

  @override
  String get syncSnapshotCollectionMismatch => '快照与此集合不匹配。';

  @override
  String get securityUnsupportedEncryptedData => '不支持的加密数据。';

  @override
  String get securityInvalidEncryptionKeyLength => '加密密钥长度无效。';

  @override
  String get cs2MarketTitle => 'CS2 市场';

  @override
  String get aiDetectorVerdictGeneratedClaude => '由 Claude 生成';

  @override
  String get aiDetectorVerdictHiddenCharacters => '包含隐藏字符';

  @override
  String get aiDetectorVerdictVeryLikelyHuman => '极有可能由人类撰写';

  @override
  String get aiDetectorVerdictLikelyHuman => '很可能由人类撰写';

  @override
  String get aiDetectorVerdictMixed => '信号混杂';

  @override
  String get aiDetectorVerdictLikelyAi => '很可能由 AI 生成';

  @override
  String get aiDetectorVerdictVeryLikelyAi => '极有可能由 AI 生成';

  @override
  String get aiDetectorHighlightEmDash => '长破折号';

  @override
  String get aiDetectorHighlightPassiveVoice => '被动语态';

  @override
  String get aiDetectorHighlightTransitionOpener => '过渡词开头';

  @override
  String get aiDetectorHighlightAiFavoritePhrase => 'AI 常用表达';

  @override
  String get aiDetectorHighlightAssistantBoilerplate => '助手套话';

  @override
  String get aiDetectorHighlightClaudeSignature => 'Claude 特征标记';

  @override
  String get aiDetectorHighlightClaudeWatermark => '隐藏字符';

  @override
  String get airportErrorUnknownZone => '未知区域。';

  @override
  String get airportErrorLargerFloor => '请拖出更大的地板区域：至少 2 米。';

  @override
  String get airportErrorNoPaintedZone => '这里没有绘制区域。';

  @override
  String get airportErrorZoneInsideTerminal => '请在航站楼内划分区域。';

  @override
  String get airportErrorBuildingGone => '该建筑已不存在。';

  @override
  String get airportErrorHighestLevel => '已达到最高等级。';

  @override
  String get airportErrorUpgradeCash => '资金不足，无法升级。';

  @override
  String get airportErrorUnknownBuilding => '未知建筑。';

  @override
  String get airportErrorBoundary => '请在机场边界内建造（±4 千米）。';

  @override
  String get airportErrorBeyondLand => '建筑超出了机场用地范围。';

  @override
  String get airportErrorUseTerminalZones => '请建造航站楼并划分其地板区域。';

  @override
  String get airportErrorBridgeMainHall => '使用登机桥时，此停机位必须与主大厅相接。';

  @override
  String get airportErrorConstructionCash => '资金不足，无法建造。';

  @override
  String get airportErrorFinishOperations => '更改机场设施前，请取消即将执行的航班并完成进行中的作业。';

  @override
  String get airportErrorRemoveFurnishings => '请先移除航站楼内的设施。';

  @override
  String get airportErrorUnknownVehicle => '未知车辆。';

  @override
  String get airportErrorVehicleCost => '一辆服务车辆售价为 120,000 欧元。';

  @override
  String get airportErrorSelectDepot => '请选择车辆库以购买服务车辆。';

  @override
  String get airportErrorConnectDepot => '请先将车辆库连接到服务道路。';

  @override
  String get airportErrorSelectConnectedDepot => '请选择已连接的车辆库以购买服务车辆。';

  @override
  String get airportErrorOfferGone => '此报价已不可用。';

  @override
  String get airportErrorContractFlying => '该航空公司仍在执行当前合同。';

  @override
  String get airportErrorChooseStand => '请选择停机位。';

  @override
  String get airportErrorStandRunway => '该停机位未连接到长度足够的跑道。';

  @override
  String get airportErrorPlanAhead => '请至少提前 30 分钟安排。';

  @override
  String get airportErrorUnknownFlight => '未知航班。';

  @override
  String get airportErrorMoveBeforeArrival => '只能调整尚未到达的航班。';

  @override
  String get airportErrorAircraftBusy => '该飞机在此时正在执行其他航班。';

  @override
  String get airportErrorUnscheduleBeforeArrival => '只能移除尚未到达航班的安排。';

  @override
  String get airportErrorNoContract => '没有有效合同。';

  @override
  String get airportErrorAllFlightsPlanned => '此合同的所有航班均已安排。';

  @override
  String get airportErrorChooseAircraftRoute => '请选择可用飞机和有效航线。';

  @override
  String get airportErrorDepartureWindow => '请选择从现在起 90 分钟到七天内的起飞时间。';

  @override
  String get airportErrorMaintenance => '该飞机正在维修。';

  @override
  String get airportErrorUnknownDestination => '未知目的地。';

  @override
  String get airportErrorBeyondRange => '此目的地超出了飞机航程。';

  @override
  String get airportErrorAircraftScheduled => '该飞机已有安排或仍在从其他航班返航。';

  @override
  String get airportErrorNoFreeStand => '此时段没有可用且已连接的合适停机位。';

  @override
  String get airportErrorFlightClosed => '该航班已结束。';

  @override
  String get airportErrorFinishTurnaround => '必须先完成进行中的飞机周转作业才能移除。';

  @override
  String get airportErrorSaveVersion => '不支持此机场存档版本';

  @override
  String aiDetectorNeedsSentences(int count) {
    return '至少需要 $count 个句子才能进行测量。';
  }

  @override
  String aiDetectorNeedsWords(int count) {
    return '至少需要 $count 个词才能进行测量。';
  }

  @override
  String aiDetectorNeedsLines(int count) {
    return '至少需要 $count 行才能进行测量。';
  }

  @override
  String aiDetectorNeedsParagraphs(int count) {
    return '至少需要 $count 个段落才能进行测量。';
  }

  @override
  String get aiDetectorTriggerBurstiness => '句子长度变化';

  @override
  String get aiDetectorTriggerBurstinessStrong => '句子长度非常均匀';

  @override
  String get aiDetectorTriggerPhraseFound => 'AI 常用表达';

  @override
  String get aiDetectorTriggerPhraseNone => '没有 AI 常用表达';

  @override
  String get aiDetectorTriggerExtremesFound => '没有短句或长句';

  @override
  String get aiDetectorTriggerExtremesNone => '句子长度涵盖两个极端';

  @override
  String get aiDetectorTriggerImpersonal => '非个人化语气';

  @override
  String get aiDetectorTriggerPersonal => '个人化语气';

  @override
  String get aiDetectorTriggerChatFound => '聊天回答格式';

  @override
  String get aiDetectorTriggerChatNone => '没有聊天回答格式';

  @override
  String get aiDetectorTriggerContrastFound => '先否定再转折的表达';

  @override
  String get aiDetectorTriggerContrastNone => '没有这种对比表达习惯';

  @override
  String get aiDetectorTriggerOpeners => '过渡词开头的句子';

  @override
  String get aiDetectorTriggerContractionsMissing => '缺少缩写形式';

  @override
  String get aiDetectorTriggerContractionsNatural => '自然使用缩写形式';

  @override
  String get aiDetectorTriggerEmDash => '长破折号使用过多';

  @override
  String get aiDetectorTriggerPassive => '被动语态密度';

  @override
  String get aiDetectorTriggerParagraphsUniform => '段落长度均匀';

  @override
  String get aiDetectorTriggerParagraphsVaried => '段落长度有变化';

  @override
  String get aiDetectorTriggerRepeatedOpeners => '重复的句子开头';

  @override
  String get aiDetectorTriggerWatermarkFound => '发现隐藏字符';

  @override
  String get aiDetectorTriggerClaudeSignature => '文本中含有 Claude 特征标记';

  @override
  String get aiDetectorTriggerAssistantBoilerplate => '助手套话';

  @override
  String get aiDetectorTriggerNoWatermark => '没有隐藏签名';

  @override
  String aiDetectorWatermarkExplanation(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: ' $count 个不可见字符',
      one: ' 1 个不可见字符',
    );
    return '文本中含有$_temp0，它们在屏幕上不占空间。键盘打不出这些字符，所以它们是从别处粘贴进来的：AI 工具、“改写”工具、网页或文字处理软件。这值得仔细检查，但并不能说明作者是谁，因此结论不点名任何作者。';
  }

  @override
  String get aiDetectorSignatureExplanation =>
      '文本自行表明作者身份：以产品语境提及 Claude 或 Anthropic，而非普通人名。这属于直接归属证据，其优先级高于下方所有风格统计。';

  @override
  String get aiDetectorAssistantExplanation =>
      '典型聊天助手措辞表明文本来自与模型的对话，但无法确定具体模型，因此判定不点名，仅提高分数。';

  @override
  String get aiDetectorNoWatermarkExplanation =>
      '没有不可见字符，也没有自称 Claude 的内容。这并不能证明是人写的：很多 AI 生成的文本根本没有签名，所以下面的风格检查仍然是关键。';

  @override
  String get aiDetectorBurstinessExplanationHigh =>
      '每句话的长度都很接近。人类写作通常长短交替；稳定的句长可能意味着生成器在保持统一节奏。';

  @override
  String get aiDetectorBurstinessExplanationLow =>
      '句长自然变化，这是人类作者常有的特征，也是模型较难模仿的特点。';

  @override
  String get aiDetectorPhraseExplanationHigh =>
      '这些词语和句式在模型生成文本中比日常人类写作更常见。下方每个标签都对应文本中的字面匹配。';

  @override
  String get aiDetectorPhraseExplanationLow =>
      '未发现模型常用的固定表达。这本身不支持人类写作判断，因为许多生成文本也会避开它们。因此本项不参与评分，而非降低分数。';

  @override
  String get aiDetectorExtremesExplanationHigh =>
      '没有一句话特别短，也没有一句话特别长。人们会自然地混用两者，而生成器往往停留在安全的中间范围。';

  @override
  String get aiDetectorExtremesExplanationLow =>
      '文本既有简短句，也有长句，符合未经润色的人类写作常见特点。';

  @override
  String get aiDetectorVoiceExplanationHigh =>
      '几乎没有“我”“我们”“你”、随意用语或直接提问。生成文本常采用这种疏离语气，但正式的人类写作也如此，因此其权重低于节奏检查。';

  @override
  String get aiDetectorVoiceExplanationLow =>
      '文本采用个人化语气，包含代词和随意表达，而生成文本通常不会在无提示时主动使用这些措辞。';

  @override
  String get aiDetectorFormattingExplanationHigh =>
      '文本结构类似聊天模型回答：标题、项目列表和粗体标签。复制到其他位置后，这种结构仍会保留。';

  @override
  String get aiDetectorFormattingExplanationLow =>
      '文本采用普通散文形式，而非格式化聊天回答。许多生成文本也采用散文形式，因此本项只在检测到相关结构时计分。';

  @override
  String get aiDetectorContrastExplanationHigh =>
      '先提出某种回答再予以否定的句式，例如“并非只是 X，而是 Y”“真正的问题是”，是模型常用来显得有见解的修辞手法。';

  @override
  String get aiDetectorContrastExplanationLow =>
      '未发现模型常用的先铺垫再否定句式。仅凭其缺失无法得出结论。';

  @override
  String aiDetectorOpenersExplanationHigh(int used, int total) {
    return '$total 句话中有 $used 句以正式连接词开头。模型文章使用“Moreover,”和“Furthermore,”开头的频率远高于人类。';
  }

  @override
  String get aiDetectorOpenersExplanationLow => '句子并不依赖正式连接词开头。这本身不能说明作者身份。';

  @override
  String get aiDetectorContractionsExplanationHigh =>
      '几乎没有“don’t”“it’s”等英语缩写形式。生成文本通常偏向更生硬的完整形式。';

  @override
  String get aiDetectorContractionsExplanationLow => '缩写形式的使用频率符合人类自然写作。';

  @override
  String get aiDetectorDashExplanationHigh =>
      '破折号的使用远超普通人类写作中的常见频率，是模型广为人知的习惯。';

  @override
  String get aiDetectorDashExplanationLow => '破折号使用频率在正常范围内。';

  @override
  String get aiDetectorDashExplanationNone => '未发现破折号，但这不能支持任何一方的判断。';

  @override
  String get aiDetectorPassiveExplanationHigh =>
      '大量使用“was designed to”“is considered”等被动结构，会淡化动作主体，这是生成文本的常见特征。';

  @override
  String get aiDetectorPassiveExplanationLow => '被动语态保持在正常水平，大多数生成文本也如此。';

  @override
  String get aiDetectorParagraphExplanationHigh =>
      '所有段落长度几乎一致，像是被均匀分配到容器中。人类草稿通常长短不一。';

  @override
  String get aiDetectorParagraphExplanationLow => '段落长度自然变化。';

  @override
  String aiDetectorRepeatedOpenersExplanationHigh(String word, int count) {
    return '“$word”出现在 $count 句话的开头。真实作者很少反复使用同一开头，而模板化生成常会这样做。';
  }

  @override
  String get aiDetectorRepeatedOpenersExplanationLow =>
      '句子开头多样，符合多数文本的常见特点，无论其来源如何。';

  @override
  String get aiDetectorPhraseNoMatches => '无匹配';

  @override
  String get aiDetectorPhraseSoftMatch => '弱匹配';

  @override
  String aiDetectorPhraseMatchCount(int count) {
    return '$count 处匹配';
  }

  @override
  String aiDetectorPhraseWeightedRate(String rate) {
    return '每 1000 词加权出现 $rate 次';
  }

  @override
  String get aiDetectorEvidenceNoHiddenSignature => '无隐藏字符或签名';

  @override
  String airportErrorNoUpgrade(String building) {
    return '$building 没有此升级。';
  }

  @override
  String airportErrorPlaceInside(String hall) {
    return '请将其完全放在$hall内。';
  }

  @override
  String airportErrorOverlap(String building) {
    return '与$building重叠。';
  }

  @override
  String airportErrorConnectedServiceFirst(String building) {
    return '请先提供已连接的$building。';
  }

  @override
  String airportErrorNoHaulStand(String haul) {
    return '没有适合$haul且连接到足够长跑道的停机位。';
  }

  @override
  String airportErrorStandAircraft(String building, String aircraft) {
    return '$building无法容纳$aircraft。';
  }

  @override
  String airportErrorHorizon(int days) {
    return '时刻表仅涵盖未来 $days 天。';
  }

  @override
  String airportErrorCarrierSlot(String carrier, String slot) {
    return '$carrier要求该航班在$slot开始。';
  }

  @override
  String airportErrorStandBusy(String time) {
    return '该停机位在$time被占用。';
  }

  @override
  String airportErrorCarrierFlightsSlot(String carrier, String slot) {
    return '$carrier要求其航班在$slot开始。';
  }

  @override
  String airportErrorStartDay(int day) {
    return '此系列必须在第 $day 天之前开始。';
  }

  @override
  String airportErrorCharterDay(int day) {
    return '包机航班必须在第 $day 天之前执行。';
  }

  @override
  String airportErrorConnectedServiceRequired(String building) {
    return '需要已连接的$building。';
  }

  @override
  String get airportArrivalHall => '进港大厅';

  @override
  String get airportDepartureHall => '出港大厅';

  @override
  String get airportMainHall => '主大厅';

  @override
  String get airportTerminal => '航站楼';

  @override
  String airportClock(int day, String time) {
    return '第 $day 天 $time';
  }

  @override
  String get airportArrivalZoneHelp => '此设施应放在进港大厅，供乘客入场、购票、值机和安检。请先划定进港大厅区域。';

  @override
  String get airportDepartureZoneHelp =>
      '此设施应放在出港大厅，供到达乘客领取行李、通关并离开。请先划定出港大厅区域。';

  @override
  String get airportMainInArrival =>
      '商店、餐饮、座位和登机口应放在主大厅。此处为进港大厅，仅可放置入口、售票、值机和安检设施。';

  @override
  String get airportMainInDeparture =>
      '商店、餐饮、座位和登机口应放在主大厅。此处为出港大厅，仅可放置行李领取、海关和出口设施。';

  @override
  String get airportFacilityRunwayName => '跑道 · 1,800 米';

  @override
  String get airportFacilityRunwayDescription => '支线跑道。通过滑行道将其连接到停机位。';

  @override
  String get airportFacilityRunwayMediumName => '跑道 · 2,600 米';

  @override
  String get airportFacilityRunwayMediumDescription => '可供窄体飞机使用。';

  @override
  String get airportFacilityRunwayLongName => '跑道 · 3,400 米';

  @override
  String get airportFacilityRunwayLongDescription => '可供远程宽体飞机使用。';

  @override
  String get airportFacilityTaxiwayName => '滑行道';

  @override
  String get airportFacilityTaxiwayDescription => '在跑道和停机位之间连接相邻的滑行道。';

  @override
  String get airportFacilityStandRegionalName => '支线停机位';

  @override
  String get airportFacilityStandRegionalDescription =>
      '可停放 45 吨以下的涡桨飞机和支线喷气机。需要滑行道、服务道路及附近的登机口。';

  @override
  String get airportFacilityStandName => '远机位';

  @override
  String get airportFacilityStandDescription =>
      '适用于所有飞机。乘客乘坐摆渡车。需要滑行道、服务道路及附近的登机口。';

  @override
  String get airportFacilityStandContactName => '近机位 · 登机桥';

  @override
  String get airportFacilityStandContactDescription =>
      '紧贴航站楼建造。乘客步行登机：无需摆渡车，登机更快，旅客更满意。';

  @override
  String get airportFacilityServiceRoadName => '服务道路';

  @override
  String get airportFacilityServiceRoadDescription => '将车辆库和服务设施连接到停机位。';

  @override
  String get airportFacilityTerminalName => '航站楼';

  @override
  String get airportFacilityTerminalDescription =>
      '整个航站楼共用一个大厅。可按需并排建造，并在机场模式中免费划分地板：道路侧为进港区，中部为主大厅，出港区供到达乘客使用。';

  @override
  String get airportFacilityTerminalLandsideName => '进港大厅';

  @override
  String get airportFacilityTerminalLandsideDescription =>
      '旧版独立进港大厅。请改用航站楼地板分区。';

  @override
  String get airportFacilityTerminalReclaimName => '出港大厅';

  @override
  String get airportFacilityTerminalReclaimDescription =>
      '旧版独立出港大厅。请改用航站楼地板分区。';

  @override
  String get airportFacilityHangarName => '维修机库';

  @override
  String get airportFacilityHangarDescription => '已连接的机库可降低飞机维修费用。';

  @override
  String get airportFacilityFuelDepotName => '燃料库';

  @override
  String get airportFacilityFuelDepotDescription => '为地面服务车辆供应燃料。';

  @override
  String get airportFacilityBaggageName => '行李处理设施';

  @override
  String get airportFacilityBaggageDescription => '为每次起飞处理行李。';

  @override
  String get airportFacilityVehicleDepotName => '车辆库';

  @override
  String get airportFacilityVehicleDepotDescription =>
      '选择此车辆库以购买服务车辆，并将其连接到服务道路。';

  @override
  String get airportFacilityTowerName => '塔台';

  @override
  String get airportFacilityTowerDescription => '机场地标和飞行管制中心。';

  @override
  String get airportFacilityEntranceName => '入口';

  @override
  String get airportFacilityEntranceDescription => '进港大厅内通往路边的入口。';

  @override
  String get airportFacilityCheckInName => '值机柜台';

  @override
  String get airportFacilityCheckInDescription => '每个游戏分钟处理 8 名乘客。';

  @override
  String get airportFacilityInfoDeskName => '问讯处';

  @override
  String get airportFacilityInfoDeskDescription =>
      '工作人员解答问题并指引方向。每个已连接的问讯处都能提高整个航站楼的乘客满意度。';

  @override
  String get airportFacilityCheckInCounterName => '人工值机柜台';

  @override
  String get airportFacilityCheckInCounterDescription =>
      '两名工作人员及行李托运点：每个游戏分钟处理 10 名乘客。计入值机柜台。';

  @override
  String get airportFacilityTicketMachineName => '售票机';

  @override
  String get airportFacilityTicketMachineDescription =>
      '柜台旁的自助值机：每个游戏分钟处理 4 名乘客。';

  @override
  String get airportFacilitySecurityName => '安检通道';

  @override
  String get airportFacilitySecurityDescription =>
      '进港大厅与主大厅之间的护照及行李检查：每个游戏分钟处理 6 名乘客。必需设施。';

  @override
  String get airportFacilityCustomsName => '海关';

  @override
  String get airportFacilityCustomsDescription => '到达乘客在此通关，每个游戏分钟处理 6 人。必需设施。';

  @override
  String get airportFacilityCheckOutName => '到达出口';

  @override
  String get airportFacilityCheckOutDescription =>
      '到达乘客在此完成出港手续，经最近的门前往路边。每个游戏分钟处理 10 人。必需设施。';

  @override
  String get airportFacilitySeatingName => '座位';

  @override
  String get airportFacilitySeatingDescription => '为候机乘客提供舒适座位。';

  @override
  String get airportFacilityToiletsName => '洗手间';

  @override
  String get airportFacilityToiletsDescription => '乘客必需设施。';

  @override
  String get airportFacilityBoardingGateName => '登机口';

  @override
  String get airportFacilityBoardingGateDescription => '请放置在停机位 25 米以内。';

  @override
  String get airportFacilityCafeName => '咖啡馆';

  @override
  String get airportFacilityCafeDescription => '提高乘客满意度并提供零售收入。';

  @override
  String get airportFacilityVendingMachineName => '自动售货机';

  @override
  String get airportFacilityVendingMachineDescription =>
      '替代咖啡馆的便捷小吃：每位乘客消费 3 欧元，用时一分钟。';

  @override
  String get airportFacilityPerfumeShopName => '香水店';

  @override
  String get airportFacilityPerfumeShopDescription =>
      '顾客少但客单价高：四分之一的乘客在此消费 90 欧元。';

  @override
  String get airportFacilityFlowerShopName => '花店';

  @override
  String get airportFacilityFlowerShopDescription =>
      '安检后的鲜花店：每位乘客消费 16 欧元，用时两分钟。';

  @override
  String get airportFacilityFoodShopName => '免税食品饮料店';

  @override
  String get airportFacilityFoodShopDescription =>
      '安检后的零食、糖果和冷饮区：每位乘客消费 20 欧元，用时两分半钟。';

  @override
  String get airportFacilityKioskName => '报刊亭';

  @override
  String get airportFacilityKioskDescription =>
      '安检后的人工报刊和小吃柜台：每位乘客消费 9 欧元，用时九十秒。';

  @override
  String get airportFacilityRestaurantName => '餐厅';

  @override
  String get airportFacilityRestaurantDescription =>
      '替代咖啡馆的堂食餐厅：每位乘客消费 26 欧元，用时五分钟，候机更愉快。';

  @override
  String get airportFacilityCoffeeToGoName => '外带咖啡';

  @override
  String get airportFacilityCoffeeToGoDescription =>
      '安检后的快捷浓缩咖啡：每位乘客消费 6 欧元，用时九十秒。';

  @override
  String get airportFacilityFoodCartName => '餐车';

  @override
  String get airportFacilityFoodCartDescription =>
      '适合狭小角落的平价外带摊位：每位乘客消费 4 欧元，用时一分钟。';

  @override
  String get airportFacilityShopName => '免税店';

  @override
  String get airportFacilityShopDescription => '乘客在安检后购物：每人产生 14 欧元零售收入。';

  @override
  String get airportFacilityClothingShopName => '时装店';

  @override
  String get airportFacilityClothingShopDescription =>
      '安检后的免税服装：每位乘客消费 18 欧元，用时三分钟。';

  @override
  String get airportFacilityLuxuryBoutiqueName => '奢侈品店';

  @override
  String get airportFacilityLuxuryBoutiqueDescription =>
      '安检后的高档针织服装：每位乘客消费 26 欧元，用时四分钟，候机更加平静。';

  @override
  String get airportFacilityLoungeName => '高级休息室';

  @override
  String get airportFacilityLoungeDescription => '每位乘客产生 20 欧元收入的候机区，并改善乘客心情。';

  @override
  String get airportFacilityBaggageCarouselName => '行李转盘';

  @override
  String airportFacilityBaggageCarouselDescription(int capacity) {
    return '中程和远程合同的到达乘客在此领取行李。最多同时服务 $capacity 人。';
  }

  @override
  String get airportFacilityVipLoungeName => '贵宾休息室和酒吧';

  @override
  String get airportFacilityVipLoungeDescription =>
      '头等舱候机区：每位乘客消费 35 欧元，候机更加愉快。';

  @override
  String get airportFacilityBinsName => '分类垃圾桶';

  @override
  String get airportFacilityBinsDescription =>
      '分类收集废物、纸张和瓶子。干净的航站楼让乘客满意：每组提高 4% 清洁度，从 60% 至最多 100%。';

  @override
  String get airportFacilityArcadeName => '游戏厅';

  @override
  String get airportFacilityArcadeDescription =>
      '街机、空气曲棍球和抓娃娃机：每位乘客消费 12 欧元，大幅改善候机心情。';

  @override
  String get airportFacilityCasinoName => '赌场';

  @override
  String get airportFacilityCasinoDescription =>
      '老虎机、轮盘和牌桌：每位乘客消费 40 欧元，显著改善候机心情。';

  @override
  String get airportFacilityPlantName => '棕榈盆栽';

  @override
  String get airportFacilityPlantDescription => '装饰品。航站楼中的每件装饰都能略微改善乘客心情。';

  @override
  String get airportFacilityFountainName => '喷泉';

  @override
  String get airportFacilityFountainDescription => '中心装饰品。改善乘客心情。';

  @override
  String get airportFacilityInfoBoardName => '航班信息牌';

  @override
  String get airportFacilityInfoBoardDescription => '装饰品。帮助乘客轻松找到登机口。';

  @override
  String get airportFacilityInfoPanelName => '航班信息屏';

  @override
  String get airportFacilityInfoPanelDescription =>
      '立柱上的小型出发信息屏。成本更低，但与大型信息牌具有相同的减压效果。';

  @override
  String get sceneAssetStudioAirformAssetStudio => 'Airform 资源工作室';

  @override
  String get sceneAssetStudioAirform => 'Airform';

  @override
  String get sceneAssetStudioAssetStudio => '资源工作室';

  @override
  String get sceneAssetStudioSavedLocally => '已保存在本地';

  @override
  String get sceneAssetStudioQuickGuide => '快速指南';

  @override
  String get sceneAssetStudioExportModel => '导出模型';

  @override
  String get sceneAssetStudioAirportAssets => '机场资源';

  @override
  String get sceneAssetStudioProcedural => '程序生成';

  @override
  String get sceneAssetStudioTerminalCollectionAssets => '航站楼集合资源';

  @override
  String get sceneAssetStudioTerminalCollection => '航站楼资源集';

  @override
  String get sceneAssetStudioModelWorkspace => '模型工作区';

  @override
  String get sceneAssetStudioWorkspaceView => '工作区视图';

  @override
  String get sceneAssetStudioSourceCode => '源代码';

  @override
  String get sceneAssetStudioCameraView => '相机视图';

  @override
  String get sceneAssetStudioIsometric => '等轴测';

  @override
  String get sceneAssetStudioFrontView => '正视图';

  @override
  String get sceneAssetStudioRightView => '右视图';

  @override
  String get sceneAssetStudioBackView => '后视图';

  @override
  String get sceneAssetStudioTopView => '俯视图';

  @override
  String get sceneAssetStudioExpandViewport => '展开视口';

  @override
  String get sceneAssetStudioLivePreview => '实时预览';

  @override
  String get sceneAssetStudio1Unit1Meter => '1 个单位 = 1 米';

  @override
  String get sceneAssetStudioResetToIsometricView => '重置为等轴测视图';

  @override
  String get sceneAssetStudioIsometricViewF => '等轴测视图 (F)';

  @override
  String get sceneAssetStudioTop => '顶部';

  @override
  String get sceneAssetStudioFront => '前方';

  @override
  String get sceneAssetStudioRight => '右侧';

  @override
  String get sceneAssetStudioYUp => 'Y 轴向上';

  @override
  String get sceneAssetStudioViewportTools => '视口工具';

  @override
  String get sceneAssetStudioOrbitTool => '环绕工具';

  @override
  String get sceneAssetStudioOrbitO => '环绕 (O)';

  @override
  String get sceneAssetStudioPanTool => '平移工具';

  @override
  String get sceneAssetStudioPanH => '平移 (H)';

  @override
  String get sceneAssetStudioToggleFootprintDimensions => '切换占地尺寸显示';

  @override
  String get sceneAssetStudioFootprintBoundsB => '占地边界 (B)';

  @override
  String get sceneAssetStudioToggleGroundGrid => '切换地面网格';

  @override
  String get sceneAssetStudioGridG => '网格 (G)';

  @override
  String get sceneAssetStudioYUpCoordinateSystem => 'Y 轴向上的坐标系';

  @override
  String get sceneAssetStudioDragToOrbit => '拖动以环绕查看';

  @override
  String get sceneAssetStudioScrollToZoom => '滚动以缩放';

  @override
  String get sceneAssetStudioStartTurntable => '开始转台旋转';

  @override
  String get sceneAssetStudioAutoOrbit => '自动环绕';

  @override
  String get sceneAssetStudioSavePreviewImage => '保存预览图像';

  @override
  String get sceneAssetStudioResetCameraF => '重置相机 (F)';

  @override
  String get sceneAssetStudioOnlyDonorHelpersNoTexturesFontsOrExternalA =>
      '仅使用供体辅助资源。不含纹理、字体或外部资源。';

  @override
  String get sceneAssetStudioViewWiring => '视图连线';

  @override
  String get sceneAssetStudioRenderStyle => '渲染样式';

  @override
  String get sceneAssetStudioSolid => '实体';

  @override
  String get sceneAssetStudioWireframe => '线框';

  @override
  String get sceneAssetStudioQuarterTurnRotation => '旋转四分之一圈';

  @override
  String get sceneAssetStudioJavascript => 'JavaScript';

  @override
  String get sceneAssetStudioStaticGeometryDonorHelpers => '静态几何 / 供体辅助资源';

  @override
  String get sceneAssetStudioCopyFullSnippet => '复制完整代码片段';

  @override
  String get sceneAssetStudioModelInspector => '模型检查器';

  @override
  String get sceneAssetStudioInspector => '检查器';

  @override
  String get sceneAssetStudioProperties => '属性';

  @override
  String get sceneAssetStudioChecks => '检查项';

  @override
  String get sceneAssetStudioMeters => '米';

  @override
  String get sceneAssetStudioWidth => '宽度';

  @override
  String get sceneAssetStudioWidthInMeters => '宽度（米）';

  @override
  String get sceneAssetStudioDepthInMeters => '深度（米）';

  @override
  String get sceneAssetStudioModelHeight => '模型高度';

  @override
  String get sceneAssetStudioColorPalette => '调色板';

  @override
  String get sceneAssetStudioVertexColors => '顶点颜色';

  @override
  String get sceneAssetStudioModelColorPalette => '模型调色板';

  @override
  String get sceneAssetStudioCopyColorValue => '复制颜色值';

  @override
  String get sceneAssetStudioSceneSettings => '场景设置';

  @override
  String get sceneAssetStudioGroundGrid => '地面网格';

  @override
  String get sceneAssetStudioFootprintBounds => '占地边界';

  @override
  String get sceneAssetStudioScreenEmission => '屏幕发光';

  @override
  String get sceneAssetStudioBuiltToFitYourTerminal => '专为你的航站楼设计。';

  @override
  String get sceneAssetStudioLowPolyAndMadeToFitYourWorld => '低多边形设计，适配你的世界。';

  @override
  String get sceneAssetStudioGeometryChecks => '几何检查';

  @override
  String get sceneAssetStudioRealChecksOnYourLiveModel => '对当前模型执行真实检查。';

  @override
  String get sceneAssetStudioUsesPreviewHelpersConfirmWith =>
      '使用预览辅助资源。请使用以下内容确认：';

  @override
  String get sceneAssetStudioAirportmodelsBakeG => 'AirportModels.bake(g)';

  @override
  String get sceneAssetStudioInYourDonorBeforeShipping => '发布前在你的供体中运行。';

  @override
  String get sceneAssetStudioResetToDefaults => '恢复默认值';

  @override
  String get sceneAssetStudioRunChecksAgain => '重新运行检查';

  @override
  String get sceneAssetStudioV10 => 'v1.0';

  @override
  String get sceneAssetStudioPreparingGeometry => '正在准备几何体';

  @override
  String get sceneAssetStudioHelperCalls => '辅助函数调用';

  @override
  String get sceneAssetStudioTriangles => '三角形';

  @override
  String get sceneAssetStudioTextures => '纹理';

  @override
  String get sceneAssetStudioThreeJs => 'THREE.JS';

  @override
  String get sceneAssetStudioWebgl => 'WEBGL';

  @override
  String get sceneAssetStudioDismissNotification => '关闭通知';

  @override
  String get sceneAssetStudioCloseDialog => '关闭对话框';

  @override
  String get sceneAssetStudioExportSections => '导出区段';

  @override
  String get sceneAssetStudioModelFunction => '模型函数';

  @override
  String get sceneAssetStudioJs => 'JS';

  @override
  String get sceneAssetStudioIntegration => '集成';

  @override
  String get sceneAssetStudioJsDart => 'JS + DART';

  @override
  String get sceneAssetStudioFindYourAngle => '找到合适的角度';

  @override
  String get sceneAssetStudioDragToOrbitScrollToZoomOrHoldShiftWhileDra =>
      '拖动以环绕查看，滚动以缩放，或按住 Shift 拖动以平移。使用视图菜单可精确切换正面、侧面和顶部视图。';

  @override
  String get sceneAssetStudioMakeSureItFits => '确认尺寸合适';

  @override
  String get sceneAssetStudioAdjustTheFootprintInMetersOpenChecksToInsp =>
      '以米为单位调整占地尺寸。打开“检查项”查看边界、颜色属性和辅助函数调用预算。';

  @override
  String get sceneAssetStudioGrid => '网格';

  @override
  String get sceneAssetStudioBounds => '边界';

  @override
  String get sceneAssetStudioGiveItAHome => '为它安排位置';

  @override
  String get sceneAssetStudioExportTheFunctionIntoYourExistingHelperSco =>
      '将函数导出到现有辅助作用域，添加 JavaScript 设施分支，并注册 Dart 目录条目。发布前使用你的供体进行烘焙。';

  @override
  String get sceneAssetStudioThePreviewAdapterUsesCenteredBoxesAndSizeS =>
      '预览适配器使用居中的方盒和按尺寸构建的轻量网格。模型不需要外部文件、材质，也不会逐帧分配几何体。设置保存在此浏览器中。';

  @override
  String get sceneCityPlannerMetroplanStadsplanner => 'MetroPlan — 城市规划师';

  @override
  String get sceneCityPlannerMetroplan => 'MetroPlan';

  @override
  String get sceneCityPlanner1Jan1925 => '1925年1月1日';

  @override
  String get sceneCityPlannerPauze => '暂停';

  @override
  String get sceneCityPlannerNormaal => '正常';

  @override
  String get sceneCityPlannerSnel => '快速';

  @override
  String get sceneCityPlannerZeerSnel => '非常快';

  @override
  String get sceneCityPlannerStadsfase => '城市阶段';

  @override
  String get sceneCityPlannerFase1Dorp => '阶段 1 · 村庄';

  @override
  String get sceneCityPlannerDataWeergaveHeatmap => '数据视图（热力图）';

  @override
  String get sceneCityPlannerOpslaanLaden => '保存与加载';

  @override
  String get sceneCityPlannerNieuweKaart => '新地图';

  @override
  String get sceneCityPlannerRechtermuisknop => '右键';

  @override
  String get sceneCityPlannerSchuiven => '平移 ·';

  @override
  String get sceneCityPlannerScroll => '滚动';

  @override
  String get sceneCityPlannerZoomen => '缩放 ·';

  @override
  String get sceneCityPlannerGrid => '网格 ·';

  @override
  String get sceneCityPlannerSnappen => '吸附 ·';

  @override
  String get sceneCityPlannerAlt => 'Alt';

  @override
  String get sceneCityPlannerVrijPlaatsen => '自由放置';

  @override
  String get sceneCityPlannerInspecteur => '检查器';

  @override
  String get sceneCityPlannerOnderzoek => '研究';

  @override
  String get sceneCityPlannerFinanciN => '财务';

  @override
  String get sceneCityPlannerBeleid => '政策';

  @override
  String get sceneCityPlannerOv => '公共交通';

  @override
  String get sceneCityPlannerStad => '城市';

  @override
  String get sceneCityPlannerGemiddeldeTevredenheid => '平均满意度';

  @override
  String get sceneCityPlannerMaandelijksSaldo => '月度收支';

  @override
  String get sceneCityPlannerWoningmarkt => '住房市场';

  @override
  String get sceneCityPlannerVerkeersdrukte => '交通拥堵';

  @override
  String get sceneCityPlannerOnderwijsdekking => '教育覆盖率';

  @override
  String get sceneCityPlannerZorgdekking => '医疗覆盖率';

  @override
  String get sceneCityPlannerMilieuLuchtkwaliteit => '环境 / 空气质量';

  @override
  String get sceneCityPlannerElektriciteit => '电力';

  @override
  String get sceneCityPlannerDrinkwater => '饮用水';

  @override
  String get sceneCityPlannerVoedsel => '食物';

  @override
  String get sceneCityPlannerSluiten => '关闭';

  @override
  String get sceneCityPlannerOpslaanAmpLaden => '保存与加载';

  @override
  String get sceneCityPlannerBergenBlokkerenDitTrac => '山脉阻挡了这条路线。';

  @override
  String get sceneCityPlannerRotondePastHierNiet => '这里放不下环岛。';

  @override
  String get sceneCityPlannerWegsegmentVerwijderd => '道路路段已删除。';

  @override
  String get sceneCityPlannerHierKunJeNietBouwenWaterBergWegOfBezet =>
      '此处无法建造（水域、山地、道路或已占用）。';

  @override
  String get sceneCityPlannerDeVormMoetNAaneengeslotenGeheelZijn =>
      '形状必须是一个连通整体。';

  @override
  String get sceneCityPlannerLetOpDitGebouwHeeftNogGeenWegHetWerktPasAl =>
      '注意：此建筑尚未连接道路。旁边有道路后才能运作。';

  @override
  String get sceneCityPlannerHaltesMoetenOpEenWegLiggen => '站点必须建在道路上。';

  @override
  String get sceneCityPlannerOnvoldoendeGeldVoorDezeHalte => '建造此站点的资金不足。';

  @override
  String get sceneCityPlannerEenLijnHeeftMinstens2HaltesNodig =>
      '线路至少需要 2 个站点。';

  @override
  String get sceneCityPlannerSpelOpgeslagen => '游戏已保存。';

  @override
  String get sceneCityPlannerOpslaanMislukt => '保存失败：';

  @override
  String get sceneCityPlannerGeenOpgeslagenSpelGevonden => '未找到已保存的游戏。';

  @override
  String get sceneCityPlannerSaveBestandBeschadigd => '存档文件已损坏。';

  @override
  String get sceneCityPlannerDezeSaveKomtVanEenOudereVersieOfAndereKaar =>
      '此存档来自较旧版本或不同地图尺寸，无法加载。';

  @override
  String get sceneCityPlannerSpelGeladen => '游戏已加载。';

  @override
  String get sceneCityPlannerSandboxEenLeegWitCanvasOnbeperktGeldAllesO =>
      '沙盒模式！空白画布：资金无限，全部解锁。建造梦想中的城市吧。';

  @override
  String get sceneCityPlannerNieuweKaartBeginMetEenWegHuizenEenAkkerEnE =>
      '新地图！从道路、房屋、农田和水泵开始。';

  @override
  String get sceneCityPlannerLijnVerwijderen => '删除线路';

  @override
  String get sceneCityPlannerSaveVerwijderen => '删除存档';

  @override
  String get sceneCityPlannerDezeSaveVerwijderen => '删除此存档？';

  @override
  String get sceneCityPlannerSleepVrijOverDeKaartDeEngineMaaktErAutomat =>
      '在地图上自由拖动 — 引擎会自动生成平滑道路。交叉道路会自动形成路口。';

  @override
  String get sceneCityPlannerKlikOmEenRotondeTePlaatsenSluitErWegenOpAa =>
      '点击放置环岛，并连接道路。';

  @override
  String get sceneCityPlannerKlikHaltesOpWegenDubbelklikOfEnterOmDeLijn =>
      '在道路上点击设置站点；双击或按 Enter 完成线路。';

  @override
  String get sceneCityPlannerOnvoldoendeGeld => '资金不足。';

  @override
  String get sceneCityPlannerKlikOpEenGebouwOmHetTeInspecterenEnAanTePa =>
      '点击建筑以查看并调整。';

  @override
  String get sceneCityPlannerTips => '提示：';

  @override
  String get sceneCityPlannerTekenGebouwenInElkeVormDoorCellenTeSlepen =>
      '· 拖动网格单元可绘制任意形状的建筑。';

  @override
  String get sceneCityPlannerGebouwenHebbenEenWegNodigEnStroomWaterViaD =>
      '· 建筑需要道路，并通过道路网络接入电力和供水。';

  @override
  String get sceneCityPlannerGebruikDeHeatmapsAnalyseOfRechtsbovenOmPro =>
      '· 使用热力图（分析面板或右上角）查找问题。';

  @override
  String get sceneSpaceColonySol10800 => 'Sol 1 · 08:00';

  @override
  String get sceneSpaceColonyGettingStarted => '入门指南';

  @override
  String get sceneSpaceColonyDemolishMode => '🧨 拆除模式';

  @override
  String get sceneSpaceColonyColony => '殖民地';

  @override
  String get sceneSpaceColonyResearch => '🔬 研究';

  @override
  String get sceneSpaceColonySendRoverToRuins => '🛰️ 派遣探测车前往遗迹';

  @override
  String get sceneSpaceColonySave => '💾 保存';

  @override
  String get sceneSpaceColonyLoad => '📂 加载';

  @override
  String get sceneSpaceColonyTutorial => '❓ 教程';

  @override
  String get sceneSpaceColonyDragWasdToPanScrollToZoomClickToBuildRight =>
      '拖动 / WASD 平移 · 滚动缩放 · 点击建造 · 右键取消 · 悬停地块查看信息 · 点击殖民者查看属性。在矿石（橙色）或晶体（紫色）矿脉上放置采矿钻机，在冰面（浅蓝色）放置水提取器。古代遗迹（灰紫色）可从车库派遣探测车探索。';

  @override
  String get sceneSpaceColonyMinimap => '小地图';

  @override
  String get sceneSpaceColonyColonists => '殖民者';

  @override
  String get sceneSpaceColonyEventLog => '事件日志';

  @override
  String get sceneSpaceColonyWelcomeToSpaceColony => '🚀 欢迎来到 Space Colony';

  @override
  String get sceneSpaceColonyYouVeLandedWith3ColonistsALandingModuleASm =>
      '你带着 3 名殖民者、着陆舱、小型电池、太阳能板和基础材料降落。你的任务是让所有人活下去，并发展自给自足的殖民地。';

  @override
  String get sceneSpaceColonyBeforeAnythingElse => '首先';

  @override
  String get sceneSpaceColonyPlaceTheseFiveBuildingsWithoutThemYourColo =>
      '，放置以下五种建筑——否则一两天内殖民地就会失去电力、空气或水：';

  @override
  String get sceneSpaceColonySolarPanel => '太阳能板';

  @override
  String get sceneSpaceColonyPowerDuringTheDay => '— 白天供电。';

  @override
  String get sceneSpaceColonyStoresPowerSoSystemsKeepRunningAtNight =>
      '— 储存电力，让系统在夜间继续运行。';

  @override
  String get sceneSpaceColonyOxygenGenerator => '制氧机';

  @override
  String get sceneSpaceColonyTurnsWaterIntoBreathableAir => '— 将水转化为可呼吸的空气。';

  @override
  String get sceneSpaceColonyWaterExtractor => '水提取器';

  @override
  String get sceneSpaceColonyPlaceItOnAnIceFieldLightBlueTilesForAWater =>
      '— 放在冰原（浅蓝地块）上以获取水源。';

  @override
  String get sceneSpaceColonyMiningRig => '采矿钻机';

  @override
  String get sceneSpaceColonyPlaceItOnAMetalDepositOrangeTilesSoYouCanK =>
      '— 放在金属矿脉（橙色）上，以便继续建造。';

  @override
  String get sceneSpaceColonyWatchTheResourceBarAtTheTopAnythingShownIn =>
      '留意顶部资源栏——红色表示资源不足。矿石和晶体矿脉会逐渐枯竭，请继续探索新矿脉。点击殖民者姓名查看详细属性。随时可通过 ❓ 教程按钮重新打开。';

  @override
  String get sceneSpaceColonyLetSGo => '开始吧！';

  @override
  String get sceneSpaceColonySciencePoints => '科研点数：';

  @override
  String get sceneSpaceColonyProducedByLaboratories => '（由实验室产出）';

  @override
  String get sceneSpaceColonyColonyLost => '殖民地失守';

  @override
  String get sceneSpaceColonyAllColonistsHavePerished => '所有殖民者均已死亡。';

  @override
  String get sceneSpaceColonyNewColony => '新殖民地';

  @override
  String get sceneSpaceColonyHungerOSleepHappyHealth =>
      '饥饿 / 氧气 / 睡眠 / 快乐 / 健康';

  @override
  String get sceneSpaceColonyNextSkillUp => '· 下一个技能提升：%';

  @override
  String get sceneSpaceColonySkills => '技能';

  @override
  String get sceneSpaceColonyHp => '生命值 /';

  @override
  String get sceneSubwayBuilderDayTimeWeekday => '日期 · 时间 · 星期';

  @override
  String get sceneSubwayBuilderWeather => '天气';

  @override
  String get sceneSubwayBuilderTreasury => '国库';

  @override
  String get sceneSubwayBuilderDailyTransitRiders => '每日公共交通乘客';

  @override
  String get sceneSubwayBuilderShareOfAllCommutesOnYourNetwork => '网络承担的通勤比例';

  @override
  String get sceneSubwayBuilderPauseSpace => '暂停（空格）';

  @override
  String get sceneSubwayBuilder1RealSecond1InGameMinute => '现实 1 秒 = 游戏 1 分钟';

  @override
  String get sceneSubwayBuilder6InGameMinutesSecond => '每秒游戏 6 分钟';

  @override
  String get sceneSubwayBuilder30InGameMinutesSecond => '每秒游戏 30 分钟';

  @override
  String get sceneSubwayBuilderTiltTheCameraFor3DBuildings => '倾斜视角查看 3D 建筑';

  @override
  String get sceneSubwayBuilder3D => '3D';

  @override
  String get sceneSubwayBuilderNetworkAnalysis => '网络分析';

  @override
  String get sceneSubwayBuilderChangeLocation => '更改地点';

  @override
  String get sceneSubwayBuilderPlayTogetherCoOp => '一起游玩（合作）';

  @override
  String get sceneSubwayBuilderCoOp => '合作模式';

  @override
  String get sceneSubwayBuilderToggleDarkLightTheme => '切换深色 / 浅色主题';

  @override
  String get sceneSubwayBuilderHowToPlay => '玩法说明';

  @override
  String get sceneSubwayBuilderCloseMenu => '关闭菜单';

  @override
  String get sceneSubwayBuilderShortHopsFastTunnelsAnywhere => '短途、快速，隧道可任意铺设';

  @override
  String get sceneSubwayBuilderShortHopsCheapRunsOnStreets => '短途、便宜，沿街道行驶';

  @override
  String get sceneSubwayBuilderAnyDistanceCheapestSlow => '任意距离，最便宜，速度慢';

  @override
  String get sceneSubwayBuilderLongHopsOnRealStationsAndTracks => '长途经由真实车站和轨道';

  @override
  String get sceneSubwayBuilderVeryLongHopsVeryFastFewStopsRealStationsAn =>
      '超长途、极快、少停靠 — 使用真实车站和轨道';

  @override
  String get sceneSubwayBuilderSelectPan => '选择 / 平移';

  @override
  String get sceneSubwayBuilderDrawLine => '绘制线路';

  @override
  String get sceneSubwayBuilderBulldoze => '拆除';

  @override
  String get sceneSubwayBuilderFetchEveryOfficialRailwayStationCurrentlyO =>
      '获取当前屏幕内所有官方铁路车站';

  @override
  String get sceneSubwayBuilderLoadStations => '加载车站';

  @override
  String get sceneSubwayBuilderDataViews => '数据视图';

  @override
  String get sceneSubwayBuilderResidents => '居民';

  @override
  String get sceneSubwayBuilderJobs => '工作岗位';

  @override
  String get sceneSubwayBuilderStopReach => '站点覆盖范围';

  @override
  String get sceneSubwayBuilderLineLoad => '线路负载';

  @override
  String get sceneSubwayBuilderLines => '线路';

  @override
  String get sceneSubwayBuilderNewLine => '新建线路';

  @override
  String get sceneSubwayBuilderTakeLoan => '贷款';

  @override
  String get sceneSubwayBuilderRepay => '还款';

  @override
  String get sceneSubwayBuilderRendering => '渲染';

  @override
  String get sceneSubwayBuilder3DBuildings => '3D 建筑';

  @override
  String get sceneSubwayBuilder2DMode => '2D 模式';

  @override
  String get sceneSubwayBuilderRenderDistance => '渲染距离';

  @override
  String get sceneSubwayBuilderLodDistance => 'LOD 距离';

  @override
  String get sceneSubwayBuilderMenu => '菜单';

  @override
  String get sceneSubwayBuilderToggle2DMode => '切换 2D 模式';

  @override
  String get sceneSubwayBuilder2D => '2D';

  @override
  String get sceneSubwayBuilderSurveying => '勘测中';

  @override
  String get sceneSubwayBuilderWelcomeBackTo => '欢迎回到';

  @override
  String get sceneSubwayBuilderStillSyncingWithTheHost => '仍在与主机同步…';

  @override
  String get sceneSubwayBuilderClickOneOfTheTwoEndStationsOf => '点击其中一个终点站：';

  @override
  String get sceneSubwayBuilderSurveyingTheRailCorridor => '正在勘测铁路走廊…';

  @override
  String get sceneSubwayBuilderAlreadyOnThisDraft => '已在此草稿中';

  @override
  String get sceneSubwayBuilderTreasuryIsInTheRedConsiderALoanOrHigherFar =>
      '国库赤字 — 可考虑贷款或提高票价';

  @override
  String get sceneSubwayBuilderCouldNotConnectToTheRoom => '无法连接到房间：';

  @override
  String get sceneSubwayBuilderCouldNotReachTheCoOpServer => '无法连接合作服务器';

  @override
  String get sceneSubwayBuilderLostConnectionToTheRoomReconnecting =>
      '与房间断开连接 — 正在重新连接…';

  @override
  String get sceneSubwayBuilderRunningTheClockForThisRoom => '管理此房间的时钟';

  @override
  String get sceneSubwayBuilderCouldNotJoinThatRoom => '无法加入该房间：';

  @override
  String get sceneSubwayBuilderTravellingTo => '正在前往';

  @override
  String get sceneSubwayBuilderJoinedRoom => '已加入房间';

  @override
  String get sceneSubwayBuilderLoadACityFirst => '请先加载城市';

  @override
  String get sceneSubwayBuilderCouldNotCreateARoom => '无法创建房间：';

  @override
  String get sceneSubwayBuilderRoom => '房间';

  @override
  String get sceneSubwayBuilderNoLinesYetPickAModePlaceStopsThenConnectTh =>
      '还没有线路。选择模式、放置站点，然后使用线路工具连接。';

  @override
  String get sceneSubwayBuilderToggleOvernight22000500Service =>
      '切换夜间服务（22:00–05:00）';

  @override
  String get sceneSubwayBuilderToggleWeekendService => '切换周末服务';

  @override
  String get sceneSubwayBuilderRoomCode => '房间代码';

  @override
  String get sceneSubwayBuilderSearchAnyCityTownOrAddress => '搜索城市、城镇或地址…';

  @override
  String get sceneSubwayBuilderTakeA => '贷款';

  @override
  String get sceneSubwayBuilderLineDrawingCancelled => '线路绘制已取消';

  @override
  String get sceneSubwayBuilderLeftTheCoOpRoom => '已离开合作房间';

  @override
  String get sceneSubwayBuilderInviteSent => '邀请已发送';

  @override
  String get sceneSubwayBuilderCouldNotSendInvite => '无法发送邀请：';

  @override
  String get sceneSubwayBuilderEnterARoomCode => '输入房间代码';

  @override
  String get sceneSubwayBuilderTurnOff2DModeInSettingsToTiltTheCamera =>
      '在设置中关闭 2D 模式以倾斜视角';

  @override
  String get sceneSubwayBuilderLoadingOfficialStationsInView =>
      '正在加载当前视图中的官方车站…';

  @override
  String get sceneSubwayBuilderStationLookupFailedTheMapDataServiceIsBusy =>
      '车站查询失败 — 地图数据服务繁忙，请重试';

  @override
  String get sceneSubwayBuilderNoNewOfficialStationsFoundInView =>
      '当前视图中没有新的官方车站';

  @override
  String get sceneSubwayBuilderOnlyWhoeverIsRunningTheClockManagesTheTrea =>
      '只有控制时钟的人可以管理国库。';

  @override
  String aiDetectorHiddenCharacterEvidence(String name, int count) {
    return '“$name ×$count（隐藏）”';
  }

  @override
  String aiDetectorSignatureEvidence(String name, int count) {
    return '“$name ×$count”';
  }

  @override
  String aiDetectorAssistantEvidence(String name, int count) {
    return '“$name ×$count”';
  }

  @override
  String get aiDetectorInvisibleSoftHyphen => '软连字符';

  @override
  String get aiDetectorInvisibleGraphemeJoiner => '组合字素连接符';

  @override
  String get aiDetectorInvisibleMongolianSeparator => '蒙古文元音分隔符';

  @override
  String get aiDetectorInvisibleZeroWidthSpace => '零宽空格';

  @override
  String get aiDetectorInvisibleZeroWidthNonJoiner => '零宽非连接符';

  @override
  String get aiDetectorInvisibleZeroWidthJoiner => '零宽连接符';

  @override
  String get aiDetectorInvisibleWordJoiner => '单词连接符';

  @override
  String get aiDetectorInvisibleFunctionApplication => '函数应用符';

  @override
  String get aiDetectorInvisibleTimes => '不可见乘号';

  @override
  String get aiDetectorInvisibleSeparator => '不可见分隔符';

  @override
  String get aiDetectorInvisiblePlus => '不可见加号';

  @override
  String get aiDetectorInvisibleNoBreakSpace => '零宽不换行空格';

  @override
  String get aiDetectorInvisibleUnicodeTag => 'Unicode 标签字符';

  @override
  String get aiDetectorInvisibleVariationSelector => '变体选择符';

  @override
  String get aiDetectorEvidenceClaudeAi => '提及 claude.ai';

  @override
  String get aiDetectorEvidenceAnthropic => '提及 Anthropic';

  @override
  String get aiDetectorEvidenceClaudeModel => 'Claude 模型标识';

  @override
  String get aiDetectorEvidenceClaudeSelfReference => 'Claude 自我指称';

  @override
  String get aiDetectorEvidenceAsAnAi => '“As an AI”声明';

  @override
  String get aiDetectorEvidenceCapabilityDisclaimer => '能力免责声明';

  @override
  String get aiDetectorEvidenceChatSignOff => '聊天结束语';

  @override
  String get aiDetectorEvidenceContrastNotJust => '“并非只是 X，而是 Y”句式';

  @override
  String get aiDetectorEvidenceContrastNotAbout => '“不是 X，而是 Y”句式';

  @override
  String get aiDetectorEvidenceContrastIsntJust => '“不仅仅是”句式';

  @override
  String get aiDetectorEvidenceContrastStagedReveal => '铺垫式揭示';

  @override
  String get aiDetectorEvidenceContrastThatsPoint => '“这就是重点”结尾';

  @override
  String get aiDetectorEvidenceContrastHeresThing => '“问题在于”转折';

  @override
  String aiDetectorEvidenceSentenceRange(int min, int max) {
    return '句长范围为 $min–$max 词';
  }

  @override
  String aiDetectorEvidenceVariationIndex(String index) {
    return '变异指数 $index（低值表示均匀）';
  }

  @override
  String aiDetectorPhraseEvidence(String phrase, int count, String soft) {
    String _temp0 = intl.Intl.selectLogic(soft, {'true': '（弱匹配）', 'other': ''});
    return '“$phrase” ×$count$_temp0';
  }

  @override
  String aiDetectorEvidenceShortSentences(int short, int total) {
    return '$total 句话中有 $short 句少于 6 词';
  }

  @override
  String aiDetectorEvidenceLongSentences(int long, int total) {
    return '$total 句话中有 $long 句超过 27 词';
  }

  @override
  String aiDetectorEvidenceVoiceCounts(
    int pronouns,
    int informal,
    int questions,
  ) {
    return '$pronouns 个人称代词，$informal 个随意用词，$questions 个问题';
  }

  @override
  String aiDetectorEvidenceVoiceRate(String rate) {
    return '每 1000 词 $rate 次（低值表示非个人化）';
  }

  @override
  String aiDetectorEvidenceMarkdownHeadings(int count) {
    return '$count 个 Markdown 标题';
  }

  @override
  String aiDetectorEvidenceBulletLines(int count) {
    return '$count 行项目符号或编号列表';
  }

  @override
  String aiDetectorEvidenceBoldLeads(int count) {
    return '$count 个粗体开头';
  }

  @override
  String aiDetectorEvidenceLabelLines(int count) {
    return '$count 行“标签：文本”';
  }

  @override
  String get aiDetectorEvidencePlainProse => '普通散文，无列表结构';

  @override
  String aiDetectorEvidenceScaffoldLines(int count, int total) {
    return '$total 行中有 $count 行属于结构框架';
  }

  @override
  String aiDetectorEvidenceContrast(String label, int count) {
    return '$label ×$count';
  }

  @override
  String get aiDetectorEvidenceNoneFound => '未发现';

  @override
  String aiDetectorEvidencePerThousand(String rate) {
    return '每 1000 词 $rate 次';
  }

  @override
  String aiDetectorEvidenceOpener(String word, int count) {
    return '句首“$word”出现 $count 次';
  }

  @override
  String get aiDetectorEvidenceNoneUsed => '未使用';

  @override
  String aiDetectorEvidenceContractions(int count, int words) {
    return '$words 词中有 $count 个缩写形式';
  }

  @override
  String aiDetectorEvidenceEmDashes(int count, String rate) {
    return '$count 个破折号（每 1000 词 $rate 个）';
  }

  @override
  String aiDetectorEvidencePassive(int count, String rate) {
    return '$count 个被动结构（每 100 词 $rate 个）';
  }

  @override
  String aiDetectorEvidenceParagraphSizes(int count, String sizes) {
    return '$count 个段落：$sizes';
  }

  @override
  String aiDetectorEvidenceRepeatedOpener(String word, int count, int total) {
    return '“$word”出现在 $total 句话中 $count 句的开头';
  }

  @override
  String get aiDetectorRepeatedOpenersNotEnough => '不同的句首数量不足，无法测量。';

  @override
  String aiDetectorHighlightPhraseNote(String phrase) {
    return '大语言模型常用表达：“$phrase”';
  }

  @override
  String aiDetectorHighlightContrastNote(String label) {
    return '纠正式对比：$label';
  }

  @override
  String aiDetectorHighlightSignatureNote(String label) {
    return '$label';
  }

  @override
  String aiDetectorHighlightAssistantNote(String label) {
    return '$label';
  }

  @override
  String get aiDetectorHighlightPassiveNote => '被动结构';

  @override
  String aiDetectorHighlightOpenerNote(String word) {
    return '句子以“$word”开头';
  }

  @override
  String get aiDetectorHighlightEmDashNote => '破折号';

  @override
  String aiDetectorHighlightHiddenNote(String name) {
    return '此词中隐藏的$name';
  }

  @override
  String get mcLauncherJvmArgsHint => '可选 JVM 参数，例如：-XX:+UseG1GC';

  @override
  String get airportUpgradeBoardingLanes => '登机通道';

  @override
  String get airportUpgradeBoardingLanesEffect => '每级增加一条可同时供旅客登机的通道。';

  @override
  String get airportUpgradeBoardingSpeed => '登机速度';

  @override
  String get airportUpgradeBoardingSpeedEffect => '每条通道每分钟可多处理 1.5 名旅客。';

  @override
  String get airportUpgradeSurfaceLighting => '道面与照明';

  @override
  String get airportUpgradeSurfaceLightingEffect => '每级使飞机起降后离开跑道的速度提高 15%。';

  @override
  String get airportUpgradeAsphalt => '沥青道面';

  @override
  String get airportUpgradeAsphaltStandsEffect => '每级使地勤和登机速度提高 15%。';

  @override
  String get airportUpgradeQuality => '品质';

  @override
  String get airportUpgradeQualityEffect => '每级相当于增加一件装饰。';

  @override
  String get airportUpgradeStockStaff => '库存与员工';

  @override
  String get airportUpgradeStockStaffEffect => '每级销售额提高 15%，服务速度提高 25%。';

  @override
  String get airportUpgradeComfort => '舒适度';

  @override
  String get airportUpgradeComfortEffect => '每级满意度提高 1%，收入提高 15%。';

  @override
  String get airportUpgradeStaff => '员工';

  @override
  String get airportUpgradeInfoDeskEffect => '每级相当于增加一个有员工值守的服务台。';

  @override
  String get airportUpgradeStaffEffect => '每级使旅客处理速度提高 25%。';

  @override
  String get airportUpgradeAsphaltTaxiwayEffect => '每级使飞机滑行速度提高 10%。';

  @override
  String get airportUpgradeComfortTerminalEffect => '每级使旅客满意度平均提高 1%。';

  @override
  String get airportUpgradeEquipment => '设备';

  @override
  String get airportUpgradeEquipmentEffect => '每级使从此处派出的地勤服务速度提高 20%。';

  @override
  String get airportUpgradeRadar => '雷达';

  @override
  String get airportUpgradeRadarEffect => '每级使进近用时缩短 10%。';

  @override
  String get airportUpgradeService => '服务';

  @override
  String get airportUpgradeServiceEffect => '每级相当于增加一组垃圾桶。';

  @override
  String get airportUpgradeBeltSpeed => '传送带速度';

  @override
  String get airportUpgradeBeltSpeedEffect => '每级使旅客领取行李的速度提高 25%。';

  @override
  String get airportSlotEarlyMorning => '清晨';

  @override
  String get airportSlotMorning => '上午';

  @override
  String get airportSlotAfternoon => '下午';

  @override
  String get airportSlotEvening => '傍晚';

  @override
  String get airportSlotAnyTime => '不限时段';

  @override
  String get airportHaulShort => '短途';

  @override
  String get airportHaulMedium => '中程';

  @override
  String get airportHaulLong => '长途';

  @override
  String get airportLedgerConstruction => '建设';

  @override
  String get airportLedgerVehicles => '车辆';

  @override
  String get airportLedgerPenalty => '罚款';

  @override
  String get airportLedgerUpkeep => '维护';

  @override
  String get airportLedgerService => '服务';

  @override
  String get airportLedgerLease => '租赁';

  @override
  String get airportLedgerHandling => '地面保障';

  @override
  String get airportLedgerRetail => '零售';

  @override
  String get airportLedgerCargo => '货运';

  @override
  String get airportLedgerFuel => '燃油';

  @override
  String get airportLedgerCrew => '机组';

  @override
  String get airportLedgerLanding => '着陆';

  @override
  String get airportLedgerMaintenance => '维修';

  @override
  String get airportLedgerTickets => '机票';

  @override
  String get airportLedgerDay => '天';

  @override
  String get airportLedgerBoarded => '已登机';

  @override
  String get airportLedgerDelay => '延误';

  @override
  String get airportLedgerFee => '费用';

  @override
  String get airportLedgerNoTransactions => '交易记录将在此处显示.';

  @override
  String get airportIssueCancelledByOperator => '已由运营方取消';

  @override
  String get airportIssueContractCancelled => '合同已取消';

  @override
  String get airportIssueStandRemoved => '停机位已移除';

  @override
  String get airportIssueAirportAccessDisconnected => '机场通道未连通';

  @override
  String get airportIssueAircraftUnavailable => '飞机不可用';

  @override
  String get airportIssueWaitingForStand => '正在等待停机位';

  @override
  String get airportIssueWaitingForRunwayClearance => '正在等待跑道放行';

  @override
  String get airportIssueWaitingForTaxiwayClearance => '正在等待滑行道放行';

  @override
  String get airportIssueRequiredContractFacilityUnavailable => '合同所需设施不可用';

  @override
  String airportIssueTerminalNeeds(Object facility) {
    return '航站楼需要$facility';
  }

  @override
  String get airportIssueWaitingForGroundServices => '正在等待地面服务';

  @override
  String get airportIssuePassengersStillInTerminal => '旅客仍在航站楼内';

  @override
  String get airportIssueWaitingForPushbackTug => '正在等待推出牵引车';

  @override
  String airportLedgerDemolished(Object facility) {
    return '已拆除$facility';
  }

  @override
  String airportLedgerPurchasedVehicle(Object vehicle) {
    return '已购买$vehicle车辆';
  }

  @override
  String get airportLedgerInfrastructureUpkeep => '机场基础设施维护';

  @override
  String get airportLedgerVehicleStaffingMaintenance => '车辆人员与维护';

  @override
  String airportLedgerUnplannedFlights(Object carrier, Object count) {
    return '$carrier：$count 个未安排航班';
  }

  @override
  String airportLedgerLateIncompleteService(Object flightId) {
    return '航班 $flightId 服务延误或未完成';
  }

  @override
  String airportLedgerGroundServices(Object flightId) {
    return '地面服务 $flightId';
  }

  @override
  String airportLedgerCargoFlight(Object flightId) {
    return '货运 $flightId';
  }

  @override
  String airportLedgerFlightFuel(Object flightId) {
    return '航班燃油 $flightId';
  }

  @override
  String airportLedgerFlightCrew(Object flightId) {
    return '航班机组 $flightId';
  }

  @override
  String airportLedgerLandingFlight(Object flightId) {
    return '着陆 $flightId';
  }

  @override
  String airportLedgerFlightMaintenance(Object flightId) {
    return '航班维护 $flightId';
  }

  @override
  String airportLedgerHeavyCheck(Object registration) {
    return '重型检修 $registration';
  }

  @override
  String airportLedgerLeaseAircraft(Object registration) {
    return '租赁 $registration';
  }

  @override
  String airportLedgerContractHandling(Object carrier, Object flightId) {
    return '$carrier $flightId';
  }

  @override
  String airportLedgerTicketFlight(
    Object destination,
    Object flightId,
    Object returnSuffix,
  ) {
    return '$destination $flightId$returnSuffix';
  }

  @override
  String airportLedgerUpgradeLevel(
    Object facility,
    Object attribute,
    Object level,
  ) {
    return '$facility：$attribute等级 $level';
  }

  @override
  String get airportLedgerReturnSuffix => '返程';

  @override
  String airportLedgerBuiltFacility(Object facility) {
    return '已建造$facility';
  }

  @override
  String airportLedgerFacilitySales(Object facility) {
    return '$facility销售';
  }

  @override
  String get airportVehicleFuel => '加油车';

  @override
  String get airportVehicleBaggage => '行李牵引车';

  @override
  String get airportVehicleBus => '摆渡车';

  @override
  String get airportVehiclePushback => '飞机牵引车';

  @override
  String get syncCryptoCorruptedRecoveryEnvelope => '恢复信封已损坏。';

  @override
  String get syncCryptoCorruptedRecoveryKeyBox => '恢复密钥盒已损坏。';

  @override
  String get syncCryptoCorruptedSnapshot => '同步快照已损坏。';

  @override
  String get syncCryptoAuthenticationFailed => '无法验证加密数据。';

  @override
  String get syncCryptoUnrecognizedEncryptedData => '无法识别加密数据格式。';

  @override
  String get syncCryptoDifferentPassword => '无法解密。该数据使用了不同的密码加密。';

  @override
  String get syncStateInvalid => '同步状态无效。';

  @override
  String get syncStateReadFailed => '无法读取同步状态。请保留此文件以便恢复。';

  @override
  String get syncStateInvalidEncryptionKey => '同步加密密钥无效。';

  @override
  String get syncStateRestoreCredentials => '同步状态无效。请恢复原始凭据。';

  @override
  String get mcNbtExpectedCompound => '预期根标签为复合类型。';

  @override
  String mcNbtUnknownTag(Object type, Object position) {
    return '未知的 NBT 标签类型 $type，位于字节 $position。';
  }

  @override
  String mcWorldNoLongerExists(Object folderName) {
    return '世界“$folderName”已不存在。';
  }

  @override
  String get aiUsageUnknownModel => '未知模型';

  @override
  String sceneAirlineTycoonUpgradeAttributeToLevel(
    String attribute,
    String level,
  ) {
    return '将$attribute升级到 $level 级';
  }

  @override
  String sceneAirlineTycoonCancelPenalty(String cost) {
    return '取消：罚金 $cost';
  }

  @override
  String sceneAirlineTycoonDemolishFacilityQuestion(String facility) {
    return '拆除$facility？';
  }

  @override
  String sceneAirlineTycoonDemolishRefund(String refund) {
    return '你将获得 $refund 退款。此操作无法撤销。';
  }

  @override
  String sceneAirlineTycoonCarrierStartsInSlot(String carrier, String slot) {
    return '$carrier在$slot开始';
  }

  @override
  String sceneAssetStudioRotateToDegrees(String degrees) {
    return '旋转至 $degrees 度';
  }

  @override
  String sceneCityPlannerInsufficientFunds(String amount) {
    return '资金不足：需要 $amount。';
  }

  @override
  String sceneCityPlannerMustBuildByWater(String building) {
    return '$building必须建在水边。';
  }

  @override
  String sceneCityPlannerLinePausedDepot(String type) {
    return '线路已创建但暂停：请先建造$type车辆库。';
  }

  @override
  String sceneCityPlannerLineRuns(String line) {
    return '$line已开始运行！请在公共交通面板中调整班次。';
  }

  @override
  String sceneSubwayWelcomeBack(String place, String day) {
    return '欢迎回到$place——第 $day 天';
  }

  @override
  String sceneSubwayDeleteLineQuestion(String line) {
    return '删除$line？';
  }

  @override
  String sceneSubwayStationLeased(String station, String cost) {
    return '已租用$station · $cost';
  }

  @override
  String sceneSubwayStationBuilt(String station, String cost) {
    return '已建造$station · $cost';
  }

  @override
  String sceneSubwayLineRemoved(String line, String refund) {
    return '已移除$line · 退款 $refund';
  }

  @override
  String sceneSubwayLineExtended(String line, String station) {
    return '$line已延伸至$station';
  }

  @override
  String sceneSubwayStationModeStop(String station, String mode) {
    return '$station是$mode站点——请切换交通模式以连接';
  }

  @override
  String sceneSubwaySelectLineEndpoint(String line) {
    return '点击$line的两个终点站之一';
  }

  @override
  String sceneSubwayStationDemolished(String station, String refund) {
    return '已拆除$station · 退款 $refund';
  }

  @override
  String sceneSubwayRouteHopsMax(Object mode, Object maxKm) {
    return '$mode 每段最多 $maxKm 公里；请添加中途站，或乘坐火车进行长途行驶';
  }

  @override
  String get sceneSubwayRouteNoRailConnection => '这些车站之间没有铁路连接';

  @override
  String get sceneSubwayRouteNoStreetRoute => '这些站点之间没有道路路线';

  @override
  String get sceneSubwayStationInOpenWater => '这里是开阔水域';

  @override
  String sceneSubwayPlaceModeStopsOnStreet(Object mode) {
    return '请将 $mode 站点放在道路上';
  }

  @override
  String get sceneSubwayNotEnoughFunds => '资金不足';

  @override
  String sceneSubwayModeServicesRealRailStations(Object mode) {
    return '$mode 线路只能停靠真实火车站，请点击一个车站';
  }

  @override
  String sceneSubwayModeServicesHighlightedRailStations(Object mode) {
    return '$mode 线路只能停靠真实火车站，请点击高亮显示的车站';
  }

  @override
  String get sceneSubwayLineRequiresTwoStops => '线路至少需要两个站点';

  @override
  String get sceneSubwayUnknownLineOrStation => '未知线路或车站';

  @override
  String get sceneSubwayStopDifferentMode => '该站点属于其他交通方式';

  @override
  String get sceneSubwayStopAlreadyOnLine => '该站点已在线路上';

  @override
  String get sceneSubwayUnknownStation => '未知车站';

  @override
  String get sceneSubwayUnknownLine => '未知线路';

  @override
  String sceneSubwayLineFleetLimit(Object maxVehicles) {
    return '线路已达到车辆上限（$maxVehicles）';
  }

  @override
  String get sceneSubwayLineRequiresVehicle => '线路至少需要一辆车';

  @override
  String get sceneSubwayNoOutstandingLoans => '没有未偿还贷款';

  @override
  String sceneSubwayDraftStopsCost(Object count, Object distance, Object cost) {
    return '$count 个站点 · $distance · $cost — 按 Enter 修建，按 Esc 取消。';
  }

  @override
  String sceneSubwayDraftStopsCostTunnel(
    Object count,
    Object distance,
    Object cost,
  ) {
    return '$count 个站点 · $distance · $cost（含水下隧道）— 按 Enter 修建，按 Esc 取消。';
  }

  @override
  String sceneSubwayLineOpened(Object line, Object cost) {
    return '线路 $line 已开通 — $cost，含两辆车';
  }

  @override
  String sceneSubwayLineOpenedTunnel(Object line, Object cost) {
    return '线路 $line 已开通 — $cost，含两辆车和水下隧道';
  }

  @override
  String get sceneSubwayOfficialStationLoadedOne => '已加载 1 个官方车站';

  @override
  String sceneSubwayOfficialStationsLoaded(Object count) {
    return '已加载 $count 个官方车站';
  }

  @override
  String sceneSubwayJoinedRoomCode(Object code) {
    return '已加入房间 $code';
  }

  @override
  String sceneSubwayRoomCreatedReady(Object code) {
    return '房间 $code 已创建 — 开始建设';
  }

  @override
  String sceneSubwayRoomCreatedShare(Object code) {
    return '房间 $code 已创建 — 分享代码或邀请联系人';
  }

  @override
  String sceneSubwayCouldNotConnectRoom(Object error) {
    return '无法连接到房间：$error';
  }

  @override
  String sceneSubwayCouldNotJoinRoom(Object error) {
    return '无法加入该房间：$error';
  }

  @override
  String sceneSubwayCouldNotCreateRoom(Object error) {
    return '无法创建房间：$error';
  }

  @override
  String sceneSubwayCouldNotSendInvite(Object error) {
    return '无法发送邀请：$error';
  }

  @override
  String sceneSubwayGrantAwarded(Object label, Object amount) {
    return '$label：获得 $amount 建设资金';
  }

  @override
  String sceneSubwayLoanReceived(Object amount) {
    return '已收到 $amount 贷款';
  }

  @override
  String get sceneSubwayDeleteLineRefundDetails => '你将获得 25% 的建设费用和车辆转售价退款。';

  @override
  String get sceneSubwayAchievementCommuterFavourite => '通勤者的最爱';

  @override
  String get sceneSubwayAchievementCommuterFavouriteSub => '每日 1,000 名乘客';

  @override
  String get sceneSubwayAchievementCityMover => '城市推动者';

  @override
  String get sceneSubwayAchievementCityMoverSub => '每日 25,000 名乘客';

  @override
  String get sceneSubwayAchievementMetropolisMachine => '大都会引擎';

  @override
  String get sceneSubwayAchievementMetropolisMachineSub => '每日 100,000 名乘客';

  @override
  String get sceneSubwayAchievementNetworkEffect => '网络效应';

  @override
  String get sceneSubwayAchievementNetworkEffectSub => '10 个车站投入运营';

  @override
  String get sceneSubwayAchievementEveryCorner => '站站相连';

  @override
  String get sceneSubwayAchievementEveryCornerSub => '40 个车站投入运营';

  @override
  String get sceneSubwayAchievementGoingDistance => '一路延伸';

  @override
  String get sceneSubwayAchievementGoingDistanceSub => '50 公里线路';

  @override
  String get sceneSubwayAchievementSteelSpine => '钢铁脊梁';

  @override
  String get sceneSubwayAchievementSteelSpineSub => '250 公里线路';

  @override
  String get sceneSubwayAchievementFullSpectrum => '全线覆盖';

  @override
  String get sceneSubwayAchievementFullSpectrumSub => '五种交通方式全部运营';

  @override
  String get sceneSubwayAchievementUnderRiver => '穿越河底';

  @override
  String get sceneSubwayAchievementUnderRiverSub => '一条水下隧道';

  @override
  String get sceneSubwayAchievementIntercityExpress => '城际快线';

  @override
  String get sceneSubwayAchievementIntercityExpressSub =>
      '同一线路上两座相距 15 公里以上的真实车站';

  @override
  String get sceneSubwayAchievementAirportLink => '机场连接线';

  @override
  String get sceneSubwayAchievementAirportLinkSub => '网络中设有机场车站';

  @override
  String get sceneSubwayAchievementRingLine => '环线';

  @override
  String get sceneSubwayAchievementRingLineSub => '一条首尾相连的线路';

  @override
  String get sceneSubwayAchievementBulletService => '高速列车服务';

  @override
  String get sceneSubwayAchievementBulletServiceSub => '一条正在运营的高速线路';

  @override
  String get sceneSubwayAchievementCityNeverSleeps => '不夜城';

  @override
  String get sceneSubwayAchievementCityNeverSleepsSub =>
      '所有线路整夜运营并服务 10,000 名乘客';

  @override
  String get sceneSubwayAchievementInTheBlack => '扭亏为盈';

  @override
  String get sceneSubwayAchievementInTheBlackSub => '单日盈利且乘客超过 5,000 人';

  @override
  String get sceneSubwayMilestoneCityHall => '市政厅开始关注';

  @override
  String get sceneSubwayMilestoneStateGrant => '州级交通补助';

  @override
  String get sceneSubwayMilestoneFederalGrant => '联邦基础设施补助';

  @override
  String get sceneSubwayMilestoneTransitCityAward => '交通城市奖';

  @override
  String get sceneSubwayMilestoneWorldMetroFund => '世界级地铁基金';

  @override
  String get sceneSubwayMilestoneTransitCapital => '世界交通之都';

  @override
  String get sceneSubwayLineColorRed => '红色';

  @override
  String get sceneSubwayLineColorBlue => '蓝色';

  @override
  String get sceneSubwayLineColorGreen => '绿色';

  @override
  String get sceneSubwayLineColorOrange => '橙色';

  @override
  String get sceneSubwayLineColorPurple => '紫色';

  @override
  String get sceneSubwayLineColorYellow => '黄色';

  @override
  String get sceneSubwayLineColorTeal => '青绿色';

  @override
  String get sceneSubwayLineColorPink => '粉色';

  @override
  String get sceneSubwayLineColorLime => '酸橙绿';

  @override
  String get sceneSubwayLineColorIndigo => '靛蓝';

  @override
  String get sceneSubwayLineColorAmber => '琥珀色';

  @override
  String get sceneSubwayLineColorCyan => '青色';

  @override
  String get sceneSubwayVehicleTrain => '火车';

  @override
  String get sceneSubwayVehicleTram => '有轨电车';

  @override
  String get sceneSubwayVehicleBus => '公交车';

  @override
  String sceneSubwayLinePanelModeSpeed(Object mode, Object speed) {
    return '交通方式 $mode · $speed 公里/小时';
  }

  @override
  String sceneSubwayLinePanelStopsLength(Object count, Object length) {
    return '站点 $count · 长度 $length';
  }

  @override
  String sceneSubwayLinePanelFleetHeadway(
    Object count,
    Object vehicle,
    Object headway,
  ) {
    return '车队 $count 辆$vehicle · 间隔 $headway';
  }

  @override
  String sceneSubwayLinePanelRidersRevenue(Object count, Object revenue) {
    return '乘客 $count/天 · 收入 $revenue/天';
  }

  @override
  String sceneSubwayLinePanelPeakCrowding(Object percent) {
    return '高峰拥挤度 $percent%';
  }

  @override
  String sceneSubwayLinePanelDelays(Object factor) {
    return '延误 ×$factor';
  }

  @override
  String sceneSubwayLinePanelDisruption(Object label) {
    return '$label — 事件结束前服务速度会降低';
  }

  @override
  String get sceneSubwayLinePanelServiceWindow => '运营时段';

  @override
  String get sceneSubwayLinePanelNight => '夜间';

  @override
  String get sceneSubwayLinePanelWeekend => '周末';

  @override
  String get sceneSubwayLinePanelExtend => '延伸';

  @override
  String get sceneSubwayStatsTransitShare => '公共交通占比';

  @override
  String get sceneSubwayStatsDailyRiders => '每日乘客';

  @override
  String get sceneSubwayStatsCoverage => '覆盖率';

  @override
  String get sceneSubwayStatsResidentsNearStop => '站点附近居民';

  @override
  String get sceneSubwayStatsTransfers => '换乘';

  @override
  String get sceneSubwayStatsAvgTransitTrip => '公共交通平均行程';

  @override
  String get sceneSubwayStatsAvgCarTrip => '汽车平均行程';

  @override
  String get sceneSubwayStatsRouteLength => '线路长度';

  @override
  String get sceneSubwayStatsStops => '站点';

  @override
  String get sceneSubwayStatsFleet => '车队';

  @override
  String get sceneSubwayStatsSpentToDate => '累计支出';

  @override
  String sceneSubwayStatsTransitLegend(Object percent) {
    return '公共交通 $percent%';
  }

  @override
  String sceneSubwayStatsDrivingLegend(Object percent) {
    return '驾车 $percent%';
  }

  @override
  String get sceneSubwayStatsBoardingsByMode => '各交通方式乘车人数';

  @override
  String get sceneSubwayStatsBusiestStops => '最繁忙的站点';

  @override
  String get sceneSubwayStatsPlayDaysForData => '运行几天后即可查看数据…';

  @override
  String get sceneSubwayCoopSignedOut =>
      '合作房间与 Luma 账户关联，以支持邀请和成员管理。请在应用账户设置中登录后返回。';

  @override
  String sceneSubwayCoopRoomCodeTitle(Object code) {
    return '合作 — 房间 $code';
  }

  @override
  String get sceneSubwayCoopRoomCodeDescription =>
      '任何拥有代码或收到邀请的人都可以加入并共同建设此网络。';

  @override
  String get sceneSubwayCoopClockYou => '你正在控制此房间的时钟。';

  @override
  String get sceneSubwayCoopClockPeer => '另一位玩家正在控制时钟；如果对方离开，你将自动接管。';

  @override
  String get sceneSubwayCoopInviteContact => '邀请聊天联系人';

  @override
  String sceneSubwayCoopNoChatContacts(Object code) {
    return '还没有聊天联系人 — 请先设置聊天插件，或直接分享房间代码 $code。';
  }

  @override
  String get sceneSubwayCoopInviteInstruction => '会向对方发送房间代码；对方仍需点击加入。';

  @override
  String get sceneSubwayCoopLoadingContacts => '正在加载聊天联系人…';

  @override
  String get sceneSubwayCoopLoadingRooms => '正在加载你的房间…';

  @override
  String get sceneSubwayCoopRoomsEmpty =>
      '与好友共同建设同一网络 — 通过聊天邀请或分享房间代码。在线玩家会让时钟继续运行，你可以随时离开并重新加入。';

  @override
  String get sceneSubwayCoopCreateRoom => '创建新房间';

  @override
  String get sceneSubwayCoopJoinByCode => '— 或使用代码加入 —';

  @override
  String get sceneSubwayCoopJoinRoom => '加入房间';

  @override
  String sceneSubwayCoopMemberCountOne(Object count) {
    return '$count 位成员';
  }

  @override
  String sceneSubwayCoopMemberCountMany(Object count) {
    return '$count 位成员';
  }

  @override
  String get sceneSubwayCoopRoomYours => '你的';

  @override
  String get sceneSubwayCoopOpenRoom => '打开';

  @override
  String get sceneSubwayCoopNoRoom => '没有房间';

  @override
  String get sftpHostWindowsPermissionsUnsupported => '此设备不支持 POSIX 权限。';

  @override
  String serverTycoonGeneratedPcRigName(Object id) {
    return '设备 $id';
  }

  @override
  String serverTycoonGeneratedServerRigName(Object id) {
    return '服务器 $id';
  }

  @override
  String serverTycoonGeneratedRouterName(Object id) {
    return '路由器 $id';
  }

  @override
  String get sftpHostTooManyPairingFailures =>
      '此设备尝试了过多错误的配对密码。请等待几分钟，或显示新的配对密码并使用它。';

  @override
  String sftpHostTooManyDevices(Object maxClients) {
    return '此设备已连接 $maxClients 台设备。请断开其中一台后重试。';
  }

  @override
  String get githubConnectTokenHint => 'ghp_… 或 github_pat_…';

  @override
  String get mcWorldModeSurvival => '生存';

  @override
  String get mcWorldModeCreative => '创造';

  @override
  String get mcWorldModeAdventure => '冒险';

  @override
  String get mcWorldModeSpectator => '旁观';

  @override
  String get sceneAirlineTycoonStageApproach => '进近中';

  @override
  String get sceneAirlineTycoonStagePositioning => '拖至机位';

  @override
  String get sceneAirlineTycoonStageToHangar => '拖至机库';

  @override
  String get sceneAirlineTycoonStageLanding => '着陆中';

  @override
  String get sceneAirlineTycoonStagePushback => '推出中';

  @override
  String get sceneAirlineTycoonStageBoarding => '登机中';

  @override
  String get sceneAirlineTycoonStageTaxiIn => '滑行至机位';

  @override
  String get sceneAirlineTycoonStageTaxiOut => '滑行至跑道';

  @override
  String get sceneAirlineTycoonStageUnloading => '乘客下机中';

  @override
  String get sceneAirlineTycoonStageServicing => '地面服务中';

  @override
  String get sceneAirlineTycoonStageDeparting => '起飞中';

  @override
  String get sceneAirlineTycoonStageRemote => '航线飞行中';

  @override
  String get sceneAirlineTycoonStageAwaitingStand => '等待机位';

  @override
  String get sceneAirlineTycoonStageAwaitingAirport => '等待机场通行';

  @override
  String sceneAirlineTycoonStandName(Object code) {
    return '机位 $code';
  }

  @override
  String get sceneAirlineTycoonUnassignedStand => '未分配机位';

  @override
  String sceneAirlineTycoonContractCharter(Object flights) {
    return '包机 · $flights 班次';
  }

  @override
  String sceneAirlineTycoonContractDaily(Object flights) {
    return '每日 · $flights 天';
  }

  @override
  String sceneSubwayMilestoneShareReached(Object grant, Object share) {
    return '公共交通占比达到 $share% — 已发放 $grant 补助！';
  }

  @override
  String sceneSubwayAchievementBonus(Object grant, Object sub) {
    return '$sub — 奖励 $grant';
  }

  @override
  String sceneSubwayCrowdingGrantReduced(Object grant, Object label) {
    return '$label — 拥挤使额外奖励降至 $grant';
  }

  @override
  String sceneSubwaySurgeGrant(Object grant, Object label) {
    return '$label 带来客流高峰：+$grant';
  }

  @override
  String get cardWalletNameHintExample => 'Albert Heijn 忠诚卡';

  @override
  String get sceneCityPlannerDataGras => '草地';

  @override
  String get sceneCityPlannerDataBos => '森林';

  @override
  String get sceneCityPlannerDataHeuvels => '丘陵';

  @override
  String get sceneCityPlannerDataBergen => '山地';

  @override
  String get sceneCityPlannerDataRivier => '河流';

  @override
  String get sceneCityPlannerDataMeer => '湖泊';

  @override
  String get sceneCityPlannerDataKustwater => '沿海水域';

  @override
  String get sceneCityPlannerDataZand => '沙地';

  @override
  String get sceneCityPlannerDataLandbouwgrond => '农田';

  @override
  String get sceneCityPlannerDataKleineStraat => '小街';

  @override
  String get sceneCityPlannerDataNormaleWeg => '普通道路';

  @override
  String get sceneCityPlannerDataHoofdweg => '主干道';

  @override
  String get sceneCityPlannerDataSnelweg => '高速公路';

  @override
  String get sceneCityPlannerDataLeeg => '空置';

  @override
  String get sceneCityPlannerDataWonen => '住宅';

  @override
  String get sceneCityPlannerDataLuxeWonen => '高档住宅';

  @override
  String get sceneCityPlannerDataStudentenwoningen => '学生住房';

  @override
  String get sceneCityPlannerDataWinkel => '商店';

  @override
  String get sceneCityPlannerDataRestaurant => '餐厅';

  @override
  String get sceneCityPlannerDataKantoor => '办公室';

  @override
  String get sceneCityPlannerDataIndustrie => '工业';

  @override
  String get sceneCityPlannerDataOpslag => '仓储';

  @override
  String get sceneCityPlannerDataPubliekeFunctie => '公共服务';

  @override
  String get sceneCityPlannerDataHuis => '房屋';

  @override
  String get sceneCityPlannerDataAppartement => '公寓';

  @override
  String get sceneCityPlannerDataFlat => '公寓楼';

  @override
  String get sceneCityPlannerDataWoontoren => '住宅塔楼';

  @override
  String get sceneCityPlannerDataLuxeWoning => '豪宅';

  @override
  String get sceneCityPlannerDataStudentenwoning => '学生宿舍';

  @override
  String get sceneCityPlannerDataSupermarkt => '超市';

  @override
  String get sceneCityPlannerDataWinkelcentrum => '购物中心';

  @override
  String get sceneCityPlannerDataFabriek => '工厂';

  @override
  String get sceneCityPlannerDataMagazijn => '仓库';

  @override
  String get sceneCityPlannerDataTechnologiebedrijf => '科技公司';

  @override
  String get sceneCityPlannerDataAkker => '耕地';

  @override
  String get sceneCityPlannerDataBoerderij => '农场';

  @override
  String get sceneCityPlannerDataKas => '温室';

  @override
  String get sceneCityPlannerDataVerticalFarm => '垂直农场';

  @override
  String get sceneCityPlannerDataVoedselfabriek => '食品工厂';

  @override
  String get sceneCityPlannerDataBasisschool => '小学';

  @override
  String get sceneCityPlannerDataMiddelbareSchool => '中学';

  @override
  String get sceneCityPlannerDataUniversiteit => '大学';

  @override
  String get sceneCityPlannerDataHuisartsenpost => '诊所';

  @override
  String get sceneCityPlannerDataZiekenhuis => '医院';

  @override
  String get sceneCityPlannerDataPolitiebureau => '警察局';

  @override
  String get sceneCityPlannerDataBrandweerkazerne => '消防站';

  @override
  String get sceneCityPlannerDataGemeentehuis => '市政厅';

  @override
  String get sceneCityPlannerDataPark => '公园';

  @override
  String get sceneCityPlannerDataKolencentrale => '燃煤电厂';

  @override
  String get sceneCityPlannerDataGascentrale => '燃气电厂';

  @override
  String get sceneCityPlannerDataWindmolen => '风力发电机';

  @override
  String get sceneCityPlannerDataZonnepark => '太阳能电站';

  @override
  String get sceneCityPlannerDataWaterkrachtcentrale => '水力发电站';

  @override
  String get sceneCityPlannerDataKerncentrale => '核电站';

  @override
  String get sceneCityPlannerDataFusiereactor => '聚变反应堆';

  @override
  String get sceneCityPlannerDataBatterijopslag => '电池储能';

  @override
  String get sceneCityPlannerDataWaterpomp => '水泵';

  @override
  String get sceneCityPlannerDataWaterzuivering => '净水厂';

  @override
  String get sceneCityPlannerDataRioolwaterzuivering => '污水处理厂';

  @override
  String get sceneCityPlannerDataVuilstortplaats => '垃圾填埋场';

  @override
  String get sceneCityPlannerDataRecyclingcentrum => '回收中心';

  @override
  String get sceneCityPlannerDataAfvalenergiecentrale => '垃圾发电厂';

  @override
  String get sceneCityPlannerDataParkeerterrein => '停车场';

  @override
  String get sceneCityPlannerDataParkeergarage => '立体停车库';

  @override
  String get sceneCityPlannerDataBusdepot => '公交车场';

  @override
  String get sceneCityPlannerDataTramremise => '有轨电车场';

  @override
  String get sceneCityPlannerDataMetrodepot => '地铁车场';

  @override
  String get sceneCityPlannerDataTreinstation => '火车站';

  @override
  String get sceneCityPlannerDataLuchthaven => '机场';

  @override
  String get sceneCityPlannerDataHaven => '港口';

  @override
  String get sceneCityPlannerDataBuslijn => '公交线路';

  @override
  String get sceneCityPlannerDataTramlijn => '有轨电车线路';

  @override
  String get sceneCityPlannerDataMetrolijn => '地铁线路';

  @override
  String get sceneCityPlannerDataTreinlijn => '铁路线路';

  @override
  String get sceneCityPlannerDataDorp => '村庄';

  @override
  String get sceneCityPlannerDataGemeente => '城镇';

  @override
  String get sceneCityPlannerDataStad => '城市';

  @override
  String get sceneCityPlannerDataMetropool => '大都市';

  @override
  String get sceneCityPlannerDataToekomststad => '未来城市';

  @override
  String get sceneCityPlannerDataVerkeerslichten => '交通信号灯';

  @override
  String get sceneCityPlannerData15WegcapaciteitOpKruispunten => '路口通行能力增加15%。';

  @override
  String get sceneCityPlannerDataRotondes => '环岛';

  @override
  String get sceneCityPlannerData10DoorstromingOpAlleWegen => '所有道路通行效率增加10%。';

  @override
  String get sceneCityPlannerDataTramnetwerk => '有轨电车网络';

  @override
  String get sceneCityPlannerDataOntgrendeltTramsEnTramremises => '解锁有轨电车及车场。';

  @override
  String get sceneCityPlannerDataSnelwegen => '高速公路';

  @override
  String get sceneCityPlannerDataOntgrendeltSnelwegen => '解锁高速公路。';

  @override
  String get sceneCityPlannerDataParkeergarages => '立体停车库';

  @override
  String get sceneCityPlannerDataOntgrendeltMeerlaagsParkeren => '解锁多层停车设施。';

  @override
  String get sceneCityPlannerDataMetro => '地铁';

  @override
  String get sceneCityPlannerDataOntgrendeltMetrolijnen => '解锁地铁线路。';

  @override
  String get sceneCityPlannerDataSpoorwegen => '铁路';

  @override
  String get sceneCityPlannerDataOntgrendeltTreinenEnStations => '解锁火车及车站。';

  @override
  String get sceneCityPlannerDataLuchtvaart => '航空';

  @override
  String get sceneCityPlannerDataOntgrendeltDeLuchthavenToerisme => '解锁机场（旅游）。';

  @override
  String get sceneCityPlannerDataHavenlogistiek => '港口物流';

  @override
  String get sceneCityPlannerDataOntgrendeltDeHavenMaterialenToerisme =>
      '解锁港口（物资和旅游）。';

  @override
  String get sceneCityPlannerDataAiVerkeersbeheer => '人工智能交通管理';

  @override
  String get sceneCityPlannerData30Wegcapaciteit20Files =>
      '道路通行能力增加30%，拥堵减少20%。';

  @override
  String get sceneCityPlannerDataAutonomeVoertuigen => '自动驾驶车辆';

  @override
  String get sceneCityPlannerData25ParkeerbehoefteSnellereReistijden =>
      '停车需求减少25%，出行时间缩短。';

  @override
  String get sceneCityPlannerDataModernBeton => '现代混凝土';

  @override
  String get sceneCityPlannerData10Bouwkosten => '建造成本降低10%。';

  @override
  String get sceneCityPlannerDataPrefabBouw => '预制建筑';

  @override
  String get sceneCityPlannerData15Bouwkosten => '建造成本降低15%。';

  @override
  String get sceneCityPlannerDataWolkenkrabbers => '摩天大楼';

  @override
  String get sceneCityPlannerDataOntgrendeltWoontorensTot40Verdiepingen =>
      '解锁最高40层的住宅塔楼。';

  @override
  String get sceneCityPlannerDataSlimmeGebouwen => '智能建筑';

  @override
  String get sceneCityPlannerData20EnergieEnWaterverbruikVanGebouwen =>
      '建筑能源和用水消耗降低20%。';

  @override
  String get sceneCityPlannerDataWindenergie => '风能';

  @override
  String get sceneCityPlannerDataOntgrendeltWindmolens => '解锁风力发电机。';

  @override
  String get sceneCityPlannerDataZonneEnergie => '太阳能';

  @override
  String get sceneCityPlannerDataOntgrendeltZonneparken => '解锁太阳能电站。';

  @override
  String get sceneCityPlannerDataGascentrales => '燃气电厂';

  @override
  String get sceneCityPlannerDataOntgrendeltGascentralesSchonerDanKolen =>
      '解锁燃气电厂（比燃煤更清洁）。';

  @override
  String get sceneCityPlannerDataWaterkracht => '水力发电';

  @override
  String get sceneCityPlannerDataOntgrendeltWaterkrachtcentralesAanWater =>
      '解锁水力发电站（需靠近水域）。';

  @override
  String get sceneCityPlannerDataEnergieopslag => '储能';

  @override
  String
  get sceneCityPlannerDataOntgrendeltBatterijenDemptSchommelingenVanWindZon =>
      '解锁电池，平抑风能和太阳能波动。';

  @override
  String get sceneCityPlannerDataKernenergie => '核能';

  @override
  String get sceneCityPlannerDataOntgrendeltKerncentrales => '解锁核电站。';

  @override
  String get sceneCityPlannerDataFusieEnergie => '聚变能源';

  @override
  String get sceneCityPlannerDataOntgrendeltDeFusiereactor => '解锁聚变反应堆。';

  @override
  String get sceneCityPlannerDataOntgrendeltGroteDrinkwaterzuivering =>
      '解锁大型饮用水净化厂。';

  @override
  String get sceneCityPlannerDataModernRiool => '现代排水系统';

  @override
  String
  get sceneCityPlannerDataOntgrendeltRioolwaterzuiveringMinderVervuiling =>
      '解锁污水处理，减少污染。';

  @override
  String get sceneCityPlannerDataRecycling => '回收利用';

  @override
  String get sceneCityPlannerDataOntgrendeltHetRecyclingcentrum => '解锁回收中心。';

  @override
  String get sceneCityPlannerDataAfvalenergie => '垃圾能源';

  @override
  String get sceneCityPlannerDataOntgrendeltDeAfvalenergiecentrale =>
      '解锁垃圾发电厂。';

  @override
  String get sceneCityPlannerDataGroeneDaken => '绿色屋顶';

  @override
  String get sceneCityPlannerData15VervuilingInWoongebieden => '住宅区污染减少15%。';

  @override
  String get sceneCityPlannerDataNatuurbeheer => '自然环境管理';

  @override
  String get sceneCityPlannerDataParkenEnBosWerken50Sterker => '公园和森林效果提高50%。';

  @override
  String get sceneCityPlannerDataVerticalFarming => '垂直农业';

  @override
  String get sceneCityPlannerDataOntgrendeltVerticalFarmsInDeStad =>
      '解锁城市垂直农场。';

  @override
  String get sceneCityPlannerDataBeterOnderwijs => '改善教育';

  @override
  String get sceneCityPlannerData25SchoolcapaciteitEnKwaliteit =>
      '学校容量和教育质量提高25%。';

  @override
  String get sceneCityPlannerDataModerneZorg => '现代医疗';

  @override
  String get sceneCityPlannerData25ZorgcapaciteitGezondereInwoners =>
      '医疗容量提高25%，居民更健康。';

  @override
  String get sceneCityPlannerDataSocialeWoningbouw => '社会住房';

  @override
  String get sceneCityPlannerDataGoedkoperWonenTevredenheidLageInkomens =>
      '降低住房成本，提高低收入居民满意度。';

  @override
  String get sceneCityPlannerDataSubsidieZonnepanelen => '太阳能板补贴';

  @override
  String get sceneCityPlannerDataGebouwenWekkenZelfWatStroomOp8Netvraag =>
      '建筑自行发电，电网需求降低8%。';

  @override
  String get sceneCityPlannerDataBelastingOpVervuiling => '污染税';

  @override
  String
  get sceneCityPlannerDataExtraInkomsten10Industrieproductie15Vervuiling =>
      '增加收入，工业产出降低10%，污染减少15%。';

  @override
  String get sceneCityPlannerDataKernenergieVerbieden => '禁止核能';

  @override
  String
  get sceneCityPlannerDataKerncentralesWordenUitgeschakeldSommigeInwonersBlijAnderenNiet =>
      '关闭核电站，部分居民赞同，其他居民不赞同。';

  @override
  String get sceneCityPlannerDataLokaleLandbouwStimuleren => '支持本地农业';

  @override
  String get sceneCityPlannerData25OpbrengstVanAkkersKassenEnBoerderijen =>
      '耕地、温室和农场产量提高25%。';

  @override
  String get sceneCityPlannerDataGoedkopeVoedselimport => '低价食品进口';

  @override
  String
  get sceneCityPlannerDataVoedseltekortenWordenGoedkoperOpgevangen40Importkosten =>
      '弥补食品短缺更便宜，进口成本降低40%。';

  @override
  String get sceneCityPlannerDataBenzinebelasting => '燃油税';

  @override
  String get sceneCityPlannerDataInkomsten10AutoverkeerKleineTevredenheid =>
      '增加收入，汽车流量减少10%，满意度略有下降。';

  @override
  String get sceneCityPlannerDataElektrischRijdenStimuleren => '鼓励电动车';

  @override
  String get sceneCityPlannerData30VerkeersvervuilingEnergievraag =>
      '交通污染减少30%，能源需求增加。';

  @override
  String get sceneCityPlannerDataOvSubsidie => '公共交通补贴';

  @override
  String get sceneCityPlannerDataGratisErOV40OVGebruikMinderFiles =>
      '免费或优惠公共交通：使用率提高40%，拥堵减少。';

  @override
  String get sceneCityPlannerDataGroeneGebouwenVerplicht => '强制绿色建筑';

  @override
  String get sceneCityPlannerData15Bouwkosten20EnergieverbruikNieuweGebouwen =>
      '建造成本增加15%，新建筑能耗降低20%。';

  @override
  String get sceneCityPlannerDataGoedkopeWoningbouw => '经济适用房';

  @override
  String
  get sceneCityPlannerDataTevredenheidEnSnellereMigratieBijWoningtekort =>
      '住房短缺时提高满意度并加快迁入。';

  @override
  String get sceneCityPlannerDataKaartweergaveNormaal => '地图视图：普通';

  @override
  String get sceneCityPlannerDataHeatmapVerkeersdrukte => '热力图：交通';

  @override
  String get sceneCityPlannerDataHeatmapGeluid => '热力图：噪声';

  @override
  String get sceneCityPlannerDataHeatmapLuchtkwaliteit => '热力图：空气质量';

  @override
  String get sceneCityPlannerDataHeatmapGeluk => '热力图：幸福度';

  @override
  String get sceneCityPlannerDataHeatmapGrondwaarde => '热力图：地价';

  @override
  String get sceneCityPlannerDataHeatmapOVBereikbaarheid => '热力图：公共交通可达性';

  @override
  String get sceneCityPlannerDataHeatmapOnderwijs => '热力图：教育';

  @override
  String get sceneCityPlannerDataHeatmapGezondheid => '热力图：健康';

  @override
  String get sceneCityPlannerDataHeatmapVeiligheid => '热力图：安全';

  @override
  String get sceneCityPlannerDataHeatmapGroen => '热力图：绿地';

  @override
  String get sceneCityPlannerDataHeatmapEnergienet => '热力图：电网';

  @override
  String get sceneCityPlannerDataHeatmapWaternet => '热力图：供水网';

  @override
  String get sceneCityPlannerDataEgaliserenGras => '平整地形（→草地）';

  @override
  String get sceneCityPlannerDataMaaktBosHeuvelZandBouwrijp =>
      '使森林、丘陵和沙地可用于建造。';

  @override
  String get sceneCityPlannerDataWaterGraven => '挖掘水域';

  @override
  String get sceneCityPlannerDataGraaftEenMeerOfKanaal => '挖掘湖泊或运河。';

  @override
  String get sceneCityPlannerDataBosPlanten => '种植森林';

  @override
  String get sceneCityPlannerDataPlantBosMinderVervuilingMooierWonen =>
      '种植森林，减少污染，改善居住环境。';

  @override
  String get sceneCityPlannerDataVruchtbareGrondVoorAkkers => '适合种植作物的肥沃土地。';

  @override
  String get sceneSpaceColonyDataLandingModule => 'Módulo de aterrizaje';

  @override
  String
  get sceneSpaceColonyDataYourStartingHomeGeneratesATrickleOfPowerAndSheltersColonists =>
      'Tu refugio inicial. Genera un poco de energía y da cobijo a los colonos.';

  @override
  String get sceneSpaceColonyDataSolarPanel => 'Panel solar';

  @override
  String get sceneSpaceColonyData6PowerDuringTheDay =>
      '+6 de energía durante el día.';

  @override
  String get sceneSpaceColonyDataWindTurbine => 'Turbina eólica';

  @override
  String get sceneSpaceColonyData4PowerDayAndNightBoostedDuringDustStorms =>
      '+4 de energía día y noche. Aumenta durante las tormentas de polvo.';

  @override
  String get sceneSpaceColonyDataBattery => 'Batería';

  @override
  String get sceneSpaceColonyDataStores120PowerForTheNight =>
      'Almacena 120 unidades de energía para la noche.';

  @override
  String get sceneSpaceColonyDataGeothermalPlant => 'Central geotérmica';

  @override
  String get sceneSpaceColonyData18PowerMustBeBuiltOnALavaZone =>
      '+18 de energía. Debe construirse en una zona de lava.';

  @override
  String get sceneSpaceColonyDataNuclearReactor => 'Reactor nuclear';

  @override
  String get sceneSpaceColonyData45PowerDayAndNight =>
      '+45 de energía día y noche.';

  @override
  String get sceneSpaceColonyDataOxygenGenerator => 'Generador de oxígeno';

  @override
  String get sceneSpaceColonyDataElectrolysesWater6OHUsesPowerAndALittleWater =>
      'Electroliza agua: +6 O₂/h; consume energía y un poco de agua.';

  @override
  String get sceneSpaceColonyDataWaterExtractor => 'Extractor de agua';

  @override
  String get sceneSpaceColonyData5WaterHMustBeBuiltOnAnIceField =>
      '+5 de agua/h. Debe construirse en un campo de hielo.';

  @override
  String get sceneSpaceColonyDataWaterRecycler => 'Reciclador de agua';

  @override
  String get sceneSpaceColonyData25WaterHAnywhereReclaimedFromWaste =>
      '+2,5 de agua/h en cualquier lugar, recuperada de residuos.';

  @override
  String get sceneSpaceColonyDataGreenhouse => 'Invernadero';

  @override
  String
  get sceneSpaceColonyData3FoodAnd1OPerHourUsesWaterFarmingSkillBoostsYield =>
      '+3 de comida y +1 O₂ por hora. Consume agua. La habilidad de cultivo aumenta la producción.';

  @override
  String get sceneSpaceColonyDataHydroponicFarm => 'Granja hidropónica';

  @override
  String get sceneSpaceColonyData7FoodHHighDensityFarming =>
      '+7 de comida/h mediante cultivo de alta densidad.';

  @override
  String get sceneSpaceColonyDataMiningRig => 'Equipo minero';

  @override
  String
  get sceneSpaceColonyData25MetalHMustBeOnAMetalDepositMiningSkillBoostsYield =>
      '+2,5 de metal/h. Debe colocarse sobre un yacimiento metálico. La habilidad minera aumenta la producción.';

  @override
  String get sceneSpaceColonyDataCrystalExtractor => 'Extractor de cristales';

  @override
  String get sceneSpaceColonyData08AlienCrystalHMustBeOnACrystalDeposit =>
      '+0,8 de cristal alienígena/h. Debe colocarse sobre un yacimiento de cristales.';

  @override
  String get sceneSpaceColonyDataGlassworks => 'Fábrica de vidrio';

  @override
  String get sceneSpaceColonyDataSmeltsSand2GlassH =>
      'Funde arena: +2 de vidrio/h.';

  @override
  String get sceneSpaceColonyDataElectronicsFab => 'Fábrica de electrónica';

  @override
  String get sceneSpaceColonyData15ElectronicsHConsumes1MetalH =>
      '+1,5 de componentes electrónicos/h; consume 1 metal/h.';

  @override
  String get sceneSpaceColonyDataLivingQuarters => 'Módulos habitacionales';

  @override
  String get sceneSpaceColonyDataHouses3ColonistsAndLetsThemSleepComfortably =>
      'Aloja a 3 colonos y les permite dormir cómodamente.';

  @override
  String get sceneSpaceColonyDataPark => 'Parque';

  @override
  String
  get sceneSpaceColonyDataAGreenOasisAmongTheDustSlowlyBoostsColonistHappinessNoResearchRequired =>
      'Un oasis verde entre el polvo. Aumenta poco a poco la felicidad de los colonos. No requiere investigación.';

  @override
  String get sceneSpaceColonyDataLaboratory => 'Laboratorio';

  @override
  String get sceneSpaceColonyData15ScienceHScienceSkillBoostsOutput =>
      '+1,5 de ciencia/h. La habilidad científica aumenta la producción.';

  @override
  String get sceneSpaceColonyDataMedicalBay => 'Enfermería';

  @override
  String get sceneSpaceColonyDataSlowlyHealsSickAndInjuredColonists =>
      'Cura poco a poco a los colonos enfermos y heridos.';

  @override
  String get sceneSpaceColonyDataStorageDepot => 'Depósito de almacenamiento';

  @override
  String get sceneSpaceColonyData150CapacityForAllMaterials =>
      '+150 de capacidad para todos los materiales.';

  @override
  String get sceneSpaceColonyDataDroneBay => 'Hangar de drones';

  @override
  String get sceneSpaceColonyDataAutomation25OutputFromAllProducersStacks =>
      'Automatización: +25 % de producción de todos los productores (acumulable).';

  @override
  String get sceneSpaceColonyDataTradeBeacon => 'Baliza comercial';

  @override
  String
  get sceneSpaceColonyDataEvery24hSells5CrystalToEarthFor20Metal10GlassAnd6Electronics =>
      'Cada 24 h, vende 5 cristales a la Tierra a cambio de 20 metales, 10 vidrios y 6 componentes electrónicos.';

  @override
  String get sceneSpaceColonyDataVehicleGarage => 'Garaje de vehículos';

  @override
  String
  get sceneSpaceColonyDataUnlocksRoverDispatchSendARoverToExploreAnAncientRuinsTileForAOneTimeReward =>
      'Desbloquea las expediciones: envía un rover a una casilla de Ruinas antiguas para obtener una recompensa única.';

  @override
  String get sceneSpaceColonyDataObservatory => 'Observatorio';

  @override
  String
  get sceneSpaceColonyData1ScienceHAndGivesEarlyWarningOfIncomingMeteorsHalvingTheDamageTheyDeal =>
      '+1 de ciencia/h y avisa con antelación de los meteoritos, reduciendo a la mitad el daño que causan.';

  @override
  String get sceneSpaceColonyDataDefenseTurret => 'Torreta defensiva';

  @override
  String
  get sceneSpaceColonyDataAutomaticallyShootsDownIncomingMeteorsBeforeTheyHit75InterceptChance =>
      'Derriba automáticamente los meteoritos antes del impacto: 75 % de probabilidad de interceptarlos.';

  @override
  String get sceneSpaceColonyDataWindTurbines => 'Turbinas eólicas';

  @override
  String get sceneSpaceColonyDataEnergy => 'Energía';

  @override
  String get sceneSpaceColonyDataUnlocksWindPowerWorksAtNight =>
      'Desbloquea la energía eólica, que también funciona de noche.';

  @override
  String get sceneSpaceColonyDataGeothermalPower => 'Energía geotérmica';

  @override
  String get sceneSpaceColonyDataUnlocksGeothermalPlantsOnLavaZones =>
      'Desbloquea las centrales geotérmicas en zonas de lava.';

  @override
  String get sceneSpaceColonyDataNuclearPower => 'Energía nuclear';

  @override
  String get sceneSpaceColonyDataUnlocksTheNuclearReactor =>
      'Desbloquea el reactor nuclear.';

  @override
  String get sceneSpaceColonyDataHydroponics => 'Hidroponía';

  @override
  String get sceneSpaceColonyDataBiology => 'Biología';

  @override
  String get sceneSpaceColonyDataUnlocksHighYieldHydroponicFarms =>
      'Desbloquea granjas hidropónicas de alto rendimiento.';

  @override
  String get sceneSpaceColonyDataWaterRecycling => 'Reciclaje de agua';

  @override
  String get sceneSpaceColonyDataUnlocksWaterRecyclersNoIceNeeded =>
      'Desbloquea los recicladores de agua (no necesitan hielo).';

  @override
  String get sceneSpaceColonyDataMedicine => 'Medicina';

  @override
  String get sceneSpaceColonyDataUnlocksTheMedicalBay =>
      'Desbloquea la enfermería.';

  @override
  String get sceneSpaceColonyDataCrystalExtraction => 'Extracción de cristales';

  @override
  String get sceneSpaceColonyDataEngineering => 'Ingeniería';

  @override
  String get sceneSpaceColonyDataUnlocksCrystalExtractors =>
      'Desbloquea los extractores de cristales.';

  @override
  String get sceneSpaceColonyDataImprovedBatteries => 'Baterías mejoradas';

  @override
  String get sceneSpaceColonyDataBatteriesStore60Power =>
      'Las baterías almacenan +60 unidades de energía.';

  @override
  String get sceneSpaceColonyDataRobotics => 'Robótica';

  @override
  String get sceneSpaceColonyDataUnlocksDroneBays25Production =>
      'Desbloquea hangares de drones (+25 % de producción).';

  @override
  String get sceneSpaceColonyDataOrbitalTrade => 'Comercio orbital';

  @override
  String get sceneSpaceColonyDataSpace => 'Espacio';

  @override
  String get sceneSpaceColonyDataUnlocksTheTradeBeacon =>
      'Desbloquea la baliza comercial.';

  @override
  String get sceneSpaceColonyDataExplorationRovers => 'Rovers de exploración';

  @override
  String
  get sceneSpaceColonyDataUnlocksTheVehicleGarageAndObservatoryLettingYouExploreAncientRuins =>
      'Desbloquea el garaje de vehículos y el observatorio para explorar las Ruinas antiguas.';

  @override
  String get sceneSpaceColonyDataAdvancedMining => 'Minería avanzada';

  @override
  String get sceneSpaceColonyData50OutputFromMiningRigsAndCrystalExtractors =>
      '+50 % de producción de equipos mineros y extractores de cristales.';

  @override
  String get sceneSpaceColonyDataDefenseSystems => 'Sistemas de defensa';

  @override
  String
  get sceneSpaceColonyDataUnlocksTheDefenseTurretWhichShootsDownIncomingMeteors =>
      'Desbloquea la torreta defensiva, que derriba los meteoritos.';

  @override
  String get sceneSpaceColonyDataTerraforming => 'Terraformación';

  @override
  String
  get sceneSpaceColonyDataCapstoneTechYourColonyIsNowAdvancedEnoughToBeginTerraformingThePlanet =>
      'Tecnología final: tu colonia ya está lo bastante avanzada para iniciar la terraformación del planeta.';

  @override
  String sceneCityPlannerDrawBuildingShape(Object building, Object cost) {
    return '拖动单元格以绘制$building的形状。每个单元格每层费用：$cost。';
  }

  @override
  String sceneCityPlannerAvailableFromPhase(Object name, Object phase) {
    return '从第 $phase 阶段（$name）开始可用。';
  }

  @override
  String sceneSubwayVehicleBuyTitle(Object cost, Object vehicle) {
    return '购买一辆$vehicle（$cost）';
  }

  @override
  String sceneSubwayVehicleSellTitle(Object vehicle) {
    return '出售一辆$vehicle';
  }

  @override
  String get sceneCityPlannerMonthJanuary => '1月';

  @override
  String get sceneCityPlannerMonthFebruary => '2月';

  @override
  String get sceneCityPlannerMonthMarch => '3月';

  @override
  String get sceneCityPlannerMonthApril => '4月';

  @override
  String get sceneCityPlannerMonthMay => '5月';

  @override
  String get sceneCityPlannerMonthJune => '6月';

  @override
  String get sceneCityPlannerMonthJuly => '7月';

  @override
  String get sceneCityPlannerMonthAugust => '8月';

  @override
  String get sceneCityPlannerMonthSeptember => '9月';

  @override
  String get sceneCityPlannerMonthOctober => '10月';

  @override
  String get sceneCityPlannerMonthNovember => '11月';

  @override
  String get sceneCityPlannerMonthDecember => '12月';

  @override
  String sceneCityPlannerSaveFailed(Object error) {
    return '保存失败：$error';
  }

  @override
  String get schoolFormulaDefaultCategory => '自定义';

  @override
  String get marketplaceLoadFailedDetail => '请检查网络连接后重试。';

  @override
  String fileTreeErrorDetail(Object detail) {
    return '扫描失败：$detail';
  }

  @override
  String get sceneSpaceColonyStatusBroken => '损坏 — 点击修复 (2🔩)';

  @override
  String get sceneSpaceColonyStatusDepleted => '已耗尽 — 矿藏已枯竭，拆除以回收地块';

  @override
  String get sceneSpaceColonyStatusOnline => '在线';

  @override
  String get sceneSpaceColonyStatusNoPowerInput => '无电力/输入';

  @override
  String get sceneSpaceColonyColonistNeedsTitle => '饥饿 / O₂ / 睡眠 / 幸福 / 健康';

  @override
  String sceneSpaceColonyClockFormat(Object sol, Object time) {
    return '火星日 $sol · $time';
  }

  @override
  String sceneSpaceColonyLogTimestamp(Object message, Object sol, Object time) {
    return '[火星日 $sol $time] $message';
  }

  @override
  String sceneSpaceColonyCostLabel(Object resources) {
    return '成本：$resources';
  }

  @override
  String sceneSpaceColonyRequiresResearch(Object technology) {
    return '（需要研究：$technology）';
  }

  @override
  String get sceneSpaceColonyMeterHunger => '饥饿';

  @override
  String get sceneSpaceColonyMeterOxygen => '氧气';

  @override
  String get sceneSpaceColonyMeterSleep => '睡眠';

  @override
  String get sceneSpaceColonyMeterHappiness => '幸福';

  @override
  String get sceneSpaceColonyMeterHealth => '健康';

  @override
  String sceneSpaceColonyPowerLabel(Object power) {
    return '电力 $power';
  }

  @override
  String sceneCityPlannerNewsResearchCompleted(Object technology) {
    return '🔬 研究完成：$technology';
  }

  @override
  String sceneCityPlannerNewsPhaseGrowth(Object name, Object phase) {
    return '🏙 城市发展至第 $phase 阶段：$name！已解锁新建筑。';
  }

  @override
  String get sceneCityPlannerNewsBankruptcy => '💸 城市即将破产！请削减支出或提高税收。';

  @override
  String get sceneCityPlannerNewsPowerOutage => '⚡ 停电！电网负荷过高，部分城区断电。';

  @override
  String get sceneCityPlannerNewsDrought => '🌵 干旱！用水需求接近供应上限。请建造更多水泵或净化设施。';

  @override
  String get sceneCityPlannerNewsCloudyWeek => '🌥 连续阴天一周：风能和太阳能产量下降。';

  @override
  String get sceneCityPlannerNewsFoodShortage => '🌾 粮食短缺将至：本月进口成本上升。';

  @override
  String sceneCityPlannerNewsRegionalGrant(Object amount) {
    return '🎉 获得地区补助：€ $amount。';
  }

  @override
  String get sceneCityPlannerNewsEconomicDownturn => '📉 经济下滑：本月企业税收入减少 20%。';

  @override
  String sceneCityPlannerNewsBuildingFire(Object building) {
    return '🔥 $building发生火灾！附近没有消防服务，建筑已被毁。';
  }

  @override
  String get sceneSpaceColonyEventMeteorWarningNote => '（天文台减轻了撞击）';

  @override
  String get sceneSpaceColonyEventLandingSuccess =>
      '着陆成功。第 1 太阳日将在这片未探索的星球上开始。';

  @override
  String get sceneSpaceColonyEventSurvivalTip => '保持氧气、食物和电力为正，才能生存。';

  @override
  String get sceneSpaceColonyEventMoraleLow => '😠 士气低得危险，生产正受到影响。';

  @override
  String sceneSpaceColonyEventDepositDepleted(
    Object building,
    Object resource,
  ) {
    return '$building 下方的 $resource 矿藏已枯竭，建筑现已停用。请迁移或拆除。';
  }

  @override
  String sceneSpaceColonyEventDepositExhausted(Object resource) {
    return '⛏️ $resource 矿藏已耗尽！';
  }

  @override
  String sceneSpaceColonyEventRecoveredMedical(Object colonist) {
    return '$colonist 在医疗舱中康复了。';
  }

  @override
  String sceneSpaceColonyEventRecovered(Object colonist) {
    return '$colonist 康复了。';
  }

  @override
  String sceneSpaceColonyEventSkillImproved(
    Object colonist,
    Object level,
    Object skill,
  ) {
    return '$colonist 将 $skill 提升到了 $level。';
  }

  @override
  String sceneSpaceColonyEventColonistDied(Object colonist) {
    return '$colonist 已死亡。';
  }

  @override
  String sceneSpaceColonyEventNewColonist(Object name) {
    return '新殖民者 $name 从地球抵达！';
  }

  @override
  String get sceneSpaceColonyEventTradeBeacon =>
      '贸易信标：售出 5 水晶 → +20 金属、+10 玻璃、+6 电子元件。';

  @override
  String get sceneSpaceColonyEventDustStormPassed => '沙尘暴已结束。';

  @override
  String get sceneSpaceColonyEventSolarFlareOver => '太阳耀斑结束，电力生成已恢复。';

  @override
  String get sceneSpaceColonyAlertMoraleLow => '😠 士气低得危险，生产正受到影响。';

  @override
  String get sceneSpaceColonyAlertDustStorm => '🌪️ 沙尘暴！太阳能输出减半。';

  @override
  String get sceneSpaceColonyEventDustStorm => '沙尘暴来袭。太阳能板效率降低，风力涡轮机效率提高。';

  @override
  String get sceneSpaceColonyAlertSolarFlare => '☀️ 太阳耀斑！发电量 −80%。';

  @override
  String get sceneSpaceColonyEventSolarFlare => '检测到太阳耀斑！所有发电暂时严重受阻。';

  @override
  String sceneSpaceColonyAlertBuildingBreakdown(Object building) {
    return '🔧 $building 故障了！';
  }

  @override
  String sceneSpaceColonyEventBuildingFailure(Object building) {
    return '$building 发生设备故障。点击它进行维修（消耗 2 金属）。';
  }

  @override
  String sceneSpaceColonyAlertColonistIll(Object colonist) {
    return '🤒 $colonist 生病了。';
  }

  @override
  String sceneSpaceColonyEventColonistIll(Object colonist) {
    return '$colonist 感染了外星微生物。医疗舱可以提供帮助。';
  }

  @override
  String sceneSpaceColonyEventMeteorIntercepted(Object building) {
    return '防御炮塔在陨石击中 $building 前将其击落。';
  }

  @override
  String get sceneSpaceColonyAlertMeteorIntercepted => '🛡️ 陨石已拦截！';

  @override
  String sceneSpaceColonyEventMeteorDestroyed(Object building) {
    return '陨石摧毁了 $building！';
  }

  @override
  String sceneSpaceColonyAlertMeteorDestroyed(Object building) {
    return '☄️ 陨石撞击摧毁了 $building！';
  }

  @override
  String sceneSpaceColonyEventMeteorDamage(
    Object building,
    Object observatoryNote,
  ) {
    return '陨石雨损坏了 $building$observatoryNote';
  }

  @override
  String get sceneSpaceColonyAlertMeteorShower => '☄️ 陨石雨！';

  @override
  String sceneSpaceColonyEventScavengedMetal(Object amount) {
    return '拾荒者在旧陨石残骸中发现了 $amount 金属。';
  }

  @override
  String get sceneSpaceColonyAlertCannotBuild => '这里无法建造。';

  @override
  String get sceneSpaceColonyAlertNotEnoughMaterials => '材料不足。';

  @override
  String sceneSpaceColonyEventBuildingBuilt(Object building) {
    return '已建造 $building。';
  }

  @override
  String sceneSpaceColonyEventRoverData(Object science) {
    return '漫游车回收了古代数据：+$science 科研点。';
  }

  @override
  String sceneSpaceColonyAlertRoverData(Object science) {
    return '🛰️ 漫游车带着 +$science 科研点返回！';
  }

  @override
  String sceneSpaceColonyEventRoverCrystal(Object amount) {
    return '漫游车从遗迹中找到 $amount 外星水晶。';
  }

  @override
  String sceneSpaceColonyAlertRoverCrystal(Object amount) {
    return '🛰️ 漫游车找到 $amount 外星水晶！';
  }

  @override
  String sceneSpaceColonyEventRoverMaterials(Object glass, Object metal) {
    return '漫游车回收了 $metal 金属和 $glass 玻璃。';
  }

  @override
  String get sceneSpaceColonyAlertRoverMaterials => '🛰️ 漫游车回收了材料！';

  @override
  String sceneSpaceColonyEventRoverTech(Object technology) {
    return '漫游车发现古代知识，免费解锁了 $technology！';
  }

  @override
  String sceneSpaceColonyAlertRoverTech(Object technology) {
    return '🛰️ 发现古代科技：已解锁 $technology！';
  }

  @override
  String get sceneSpaceColonyEventRoverScience => '漫游车从遗迹中回收了 +30 科研点。';

  @override
  String get sceneSpaceColonyAlertRoverScience => '🛰️ 漫游车带着 +30 科研点返回！';

  @override
  String get sceneSpaceColonyAlertRoverNeedsPower => '电力不足（需要 15）无法派出漫游车。';

  @override
  String get sceneSpaceColonyAlertRoverChooseRuins => '为漫游车选择一块古代遗迹（灰紫色）地块。';

  @override
  String sceneSpaceColonyEventBuildingDemolished(Object building) {
    return '已拆除 $building。';
  }

  @override
  String sceneSpaceColonyEventBuildingRepaired(Object building) {
    return '已修复 $building。';
  }

  @override
  String get sceneSpaceColonyAlertRepairNeedsMetal => '维修需要 2 金属。';

  @override
  String get sceneSpaceColonyAlertSendRover => '点击一块古代遗迹（灰紫色）地块派出漫游车。';

  @override
  String sceneSpaceColonyEventResearchComplete(Object technology) {
    return '研究完成：$technology！';
  }

  @override
  String get sceneSpaceColonyAlertTerraformUnlocked =>
      '🌍 已解锁地球化改造，殖民地的未来有保障了！';

  @override
  String get sceneSpaceColonyEventTerraformAchievement =>
      '成就：地球化改造研究完成。长期生存已得到保障。';

  @override
  String get sceneSpaceColonyEventGameSaved => '游戏已保存。';

  @override
  String get sceneSpaceColonyEventGameLoaded => '游戏已载入。';

  @override
  String get sceneSpaceColonyAlertNoSave => '未找到存档。';

  @override
  String get sceneSubwayCouldNotReachCoopServer => '无法连接合作服务器';

  @override
  String get sceneSubwayLostConnectionReconnecting => '与房间断开连接，正在重新连接…';

  @override
  String get sceneSubwayClockAuthorityRunning => '正在为此房间运行时钟';

  @override
  String sceneSubwayTravellingToPlace(Object place) {
    return '正在前往 $place…';
  }

  @override
  String sceneSubwayJoinedRoom(Object code) {
    return '已加入房间 $code';
  }

  @override
  String sceneSubwayRoomCreatedStartBuilding(Object code) {
    return '房间 $code 已创建，开始建设吧';
  }

  @override
  String get sceneSubwayLoadCityFirst => '请先加载一座城市';

  @override
  String sceneSubwayRoomCreatedShareCode(Object code) {
    return '房间 $code 已创建，分享代码或邀请联系人';
  }

  @override
  String sceneSubwayInviteChatMessage(Object code) {
    return '加入我的 Subway Builder 合作房间：打开 Subway Builder，点击 Co-op → 加入，然后输入代码 $code。';
  }

  @override
  String sceneSubwayFailedToSendInvite(Object error) {
    return '发送邀请消息失败：$error';
  }

  @override
  String get sceneSubwayStillSyncing => '仍在与房主同步…';

  @override
  String sceneSubwaySurveyingPlace(Object place) {
    return '正在勘测 $place…读取 OpenStreetMap 的土地利用、水域和街区数据';
  }

  @override
  String get sceneSubwayTracingStreets => '正在绘制街道和铁路…获取真实铁路数据';

  @override
  String get sceneSubwaySurveyingRailCorridor => '正在勘测铁路走廊…';

  @override
  String get sceneSubwayAlreadyOnDraft => '已在此草稿中';

  @override
  String get sceneSubwayNativeBridgeTimedOut => '本机桥接响应超时';

  @override
  String get sceneSubwayNativeBridgeUnavailable => '本机桥接不可用';

  @override
  String get schoolQuizSubjectRekenen => '数学';

  @override
  String get schoolQuizSubjectTaalverzorging => '语言规范';

  @override
  String get schoolQuizSubjectLezen => '阅读理解';

  @override
  String get schoolQuizSubjectEngels => '英语';

  @override
  String get schoolQuizSubjectAardrijkskunde => '地理';

  @override
  String get schoolQuizSubjectGeschiedenis => '历史';

  @override
  String get schoolQuizSubjectBiologie => '自然与技术';

  @override
  String sceneSubwayUiClockDay(String day, String weekday) {
    return '第$day天 · $weekday';
  }

  @override
  String get sceneSubwayUiRushHour => '高峰';

  @override
  String get sceneSubwayUiNight => '夜间';

  @override
  String sceneSubwayUiSurfaceSlowdown(String factor) {
    return '—地面交通减速 ×$factor';
  }

  @override
  String sceneSubwayUiAchievementSummary(String done, String total) {
    return '已解锁$done / $total——关于你实际建造的网络的真实数据。';
  }

  @override
  String sceneSubwayUiLoanOwed(String amount) {
    return '欠款$amount';
  }

  @override
  String get sceneSubwayUiNoDebt => '无债务';

  @override
  String sceneSubwayUiFundingSubsidy(String amount) {
    return '运营补贴$amount/天';
  }

  @override
  String sceneSubwayUiLoanQuestion(String amount) {
    return '借款$amount？';
  }

  @override
  String get sceneSubwayUiLoanInterest => '每日利息为未偿金额的0.06%。';

  @override
  String sceneSubwayUiBoardings(String count) {
    return '每日上车$count人';
  }

  @override
  String get sceneSubwayUiSelectHint => '点击车站或线路查看详情。拖动以平移，滚动以缩放，按住右键拖动以旋转。';

  @override
  String sceneSubwayUiRailStationHint(String mode) {
    return '只有$mode线路会停靠地图上标出的真实车站。点击即可租用。';
  }

  @override
  String get sceneSubwayUiMetroStationHint => '点击地图挖掘地铁站。人口密集区域的费用更高。';

  @override
  String sceneSubwayUiStreetStationHint(String mode) {
    return '在街道附近点击以放置$mode站点，站点会自动贴合道路。';
  }

  @override
  String get sceneSubwayUiRailLineHint =>
      '按顺序点击真实车站，路线将沿现有轨道铺设。按 Enter 完成，或再次点击首个车站以闭合环线。';

  @override
  String get sceneSubwayUiMetroLineHint =>
      '按顺序点击车站以在其间挖掘隧道。按 Enter 完成，或再次点击首个车站以闭合环线。';

  @override
  String get sceneSubwayUiStreetLineHint =>
      '按顺序点击站点，路线将沿真实街道铺设。按 Enter 完成，或再次点击首个站点以闭合环线。';

  @override
  String get sceneSubwayUiBulldozeHint => '点击站点将其拆除（返还 25%）。点击线路可移除整条线路。';

  @override
  String sceneSubwayUiExtendNextStop(String line) {
    return '延长线路 $line — 点击下一个站点。按 Esc 停止。';
  }

  @override
  String sceneSubwayUiExtendNewStop(String line) {
    return '延长线路 $line：先点击任一端的站点，再点击新站点。';
  }

  @override
  String sceneSubwayUiDraftCost(String count, String distance, String cost) {
    return '$count 个站点 · $distance · $cost — 按 Enter 建造，按 Esc 取消。';
  }

  @override
  String sceneSubwayUiDraftCostWater(
    String count,
    String distance,
    String cost,
  ) {
    return '$count 个站点 · $distance · $cost（含水下隧道）— 按 Enter 建造，按 Esc 取消。';
  }

  @override
  String get sceneSubwaySeasonSpring => '春季';

  @override
  String get sceneSubwaySeasonSummer => '夏季';

  @override
  String get sceneSubwaySeasonAutumn => '秋季';

  @override
  String get sceneSubwaySeasonWinter => '冬季';

  @override
  String get sceneSubwayWeatherClear => '晴朗';

  @override
  String get sceneSubwayWeatherCloudy => '多云';

  @override
  String get sceneSubwayWeatherRain => '下雨';

  @override
  String get sceneSubwayWeatherStorm => '暴风雨';

  @override
  String get sceneSubwayWeatherSnow => '下雪';

  @override
  String get sceneSubwayWeatherHeatwave => '热浪';

  @override
  String get sceneSubwayWeatherFog => '雾';

  @override
  String get sceneSubwayDisruptionSignalFailure => '信号故障';

  @override
  String get sceneSubwayDisruptionTrackFault => '轨道故障';

  @override
  String get sceneSubwayDisruptionPowerOutage => '停电';

  @override
  String get sceneSubwayDisruptionStaffShortage => '人员短缺';

  @override
  String get sceneSubwayDisruptionStalledVehicle => '车辆停驶';

  @override
  String get sceneSubwayEventStadiumMatch => '体育场比赛';

  @override
  String get sceneSubwayEventArenaConcert => '竞技场音乐会';

  @override
  String get sceneSubwayEventStreetFestival => '街头节';

  @override
  String get sceneSubwayEventTradeConvention => '贸易展会';

  @override
  String get sceneSubwayEventNightMarket => '夜市';

  @override
  String get sceneSubwayEventMarathonFinish => '马拉松终点';

  @override
  String get sceneSubwayEventFireworksShow => '烟花表演';

  @override
  String get sceneSubwayEventFootballDerby => '足球德比';

  @override
  String sceneSubwayWeatherNews(Object weather) {
    return '天气：$weather';
  }

  @override
  String sceneSubwayWeatherSlowedNews(Object weather) {
    return '天气：$weather — 地面交通速度减慢';
  }

  @override
  String sceneSubwayDisruptionNews(
    Object disruption,
    Object line,
    Object hours,
  ) {
    return '⚠️ $line发生$disruption，预计延误约$hours小时';
  }

  @override
  String sceneSubwayEventNews(Object event, Object station) {
    return '🎪 今晚$station附近有$event，预计客流增加！';
  }

  @override
  String sceneSubwayEventDayReport(Object event, Object station) {
    return '$station的$event';
  }

  @override
  String get sceneSubwayUiRealStation => '真实车站';

  @override
  String get sceneSubwayUiNoLinesYet => '暂无线路';

  @override
  String get sceneSubwayUiPlayTogether => '一起游玩';

  @override
  String get sceneSubwayUiLeaveRoom => '离开房间';

  @override
  String get sceneSubwayUiYourRooms => '你的房间';

  @override
  String get sceneSubwayUiYourCities => '你的城市';

  @override
  String get sceneSubwayUiDeleteSave => '删除存档';

  @override
  String get sceneSubwayUiPlacePickerDescription => '选择地球上的真实地点，并为其建造配得上的交通网络';

  @override
  String get sceneSubwayUiFeaturedCities => '精选城市';

  @override
  String get sceneSubwayUiBackToMap => '返回地图';

  @override
  String get sceneSubwayUiNoPlacesFound => '未找到地点。';

  @override
  String sceneAirlineTycoonClockDay(Object day) {
    return '第$day天';
  }

  @override
  String sceneAirlineTycoonMoveFacilityTitle(Object facility, Object rotation) {
    return '移动$facility · $rotation°';
  }

  @override
  String sceneAirlineTycoonPlaceFacilityTitle(
    Object facility,
    Object rotation,
  ) {
    return '放置$facility · $rotation°';
  }

  @override
  String sceneAirlineTycoonPlaceFacilityCostTitle(
    Object facility,
    Object cost,
    Object rotation,
  ) {
    return '放置$facility · $cost · $rotation°';
  }

  @override
  String sceneAirlineTycoonConsecutiveDays(Object count) {
    return '连续$count天';
  }

  @override
  String get sceneAirlineTycoonPlacementInstruction => '单击放置 · 拖动移动 · 右键拖动旋转';

  @override
  String sceneAirlineTycoonCashStatus(Object cash) {
    return '现金 $cash';
  }

  @override
  String get sceneAirlineTycoonClickToConfirm => '单击确认';

  @override
  String sceneAirlineTycoonSceneStartFailure(Object details) {
    return '3D机场无法启动。$details 请更新显卡驱动或 Android System WebView，然后重新打开机场。';
  }

  @override
  String get sceneAirlineTycoonAirportMissingAsset => '缺少随附的场景资源。';

  @override
  String get sceneAirlineTycoonAirportLabel => '机场';

  @override
  String get sceneAirlineTycoonZoneRubOut => '拖动以擦除区域';

  @override
  String sceneAirlineTycoonZoneMarkType(Object zone) {
    return '在航站楼地面上拖动，将其标记为$zone';
  }

  @override
  String get sceneAirlineTycoonAirfieldLabel => '机场区域';

  @override
  String get sceneAirlineTycoonDaytimeTitle => '白天';

  @override
  String get sceneAirlineTycoonNightTitle => '夜间：机场灯光已开启';

  @override
  String get sceneAirlineTycoonResumeTitle => '恢复机场（空格键）';

  @override
  String get sceneAirlineTycoonPauseTitle => '暂停机场（空格键）';

  @override
  String get sceneAirlineTycoonResumeLabel => '恢复机场';

  @override
  String get sceneAirlineTycoonPauseLabel => '暂停机场';

  @override
  String get sceneAirlineTycoonQualityHighTitle => '画质：高（点击切换为性能模式）';

  @override
  String get sceneAirlineTycoonQualityPerformanceTitle => '画质：性能（点击切换为高画质）';

  @override
  String get sceneAirlineTycoonReleaseToPlace => '松开放置';

  @override
  String get sceneAirlineTycoonOpenPlanningLabel => '打开规划';

  @override
  String get sceneAirlineTycoonPanelBuild => '建造';

  @override
  String get sceneAirlineTycoonPanelContracts => '合同';

  @override
  String get sceneAirlineTycoonPanelPlanning => '规划';

  @override
  String get sceneAirlineTycoonPanelFleet => '机队';

  @override
  String get sceneAirlineTycoonPanelRoutes => '航线';

  @override
  String get sceneAirlineTycoonPanelSchedule => '时刻表';

  @override
  String get sceneAirlineTycoonPanelFinances => '财务';

  @override
  String sceneCityPlannerRidersPerDay(Object count) {
    return '$count/天';
  }

  @override
  String get sceneCityPlannerRidersLabel => '乘客';

  @override
  String get sceneCityPlannerActiveLabel => '运营中';

  @override
  String get sceneCityPlannerPausedLabel => '已暂停';

  @override
  String get sceneCityPlannerLowFrequency => '低频';

  @override
  String get sceneCityPlannerNormalFrequency => '正常频率';

  @override
  String get sceneCityPlannerHighFrequency => '高频';

  @override
  String get sceneCityPlannerNoLines => '还没有线路。';

  @override
  String sceneCityPlannerPhaseLabel(Object phase, Object name) {
    return '阶段$phase · $name';
  }

  @override
  String get sceneAssetStudioSessionWorkspace => '会话工作区';

  @override
  String get sceneAssetStudioDragToPan => '拖动以平移';

  @override
  String get sceneAssetStudioPauseTurntable => '暂停转台';

  @override
  String get sceneAssetStudioFootprintTight => '占地范围合规';

  @override
  String get sceneAssetStudioBoundsAllRotations => '四种旋转方向均在边界内';

  @override
  String get sceneAssetStudioGroundedAtZero => '贴地于 y = 0';

  @override
  String get sceneAssetStudioNoGeometryBelowGround => '没有地下几何体';

  @override
  String get sceneAssetStudioWithinHeightLimit => '在高度限制内';

  @override
  String get sceneAssetStudioVertexColorsOnly => '仅顶点颜色';

  @override
  String get sceneAssetStudioNoModelTexturesOrFonts => '没有模型纹理或字体资源';

  @override
  String get sceneAssetStudioLocalGeometryMergePassed => '本地几何合并通过';

  @override
  String get sceneAssetStudioStaticMeshesBakedTransforms => '变换已烘焙的静态网格';

  @override
  String get sceneAssetStudioGeometryChecksPassed => '几何检查通过';

  @override
  String get sceneAssetStudioReviewGeometryChecks => '查看几何检查';

  @override
  String sceneAssetStudioHeightCheckDetail(String height, String maximum) {
    return '高度$height米，最大$maximum米';
  }

  @override
  String sceneAssetStudioHelperCallBudget(String calls) {
    return '在$calls次几何调用预算以内';
  }

  @override
  String get sceneAssetStudioInteractiveModelAria => '交互式3D模型。拖动以环绕，滚动以缩放。';

  @override
  String get sceneAssetStudioClipboardUnavailable => '剪贴板不可用，请改用下载.js。';

  @override
  String get sceneAssetStudioModelFunctionCopied => '模型函数已复制';

  @override
  String get sceneAssetStudioWebglPreviewRequired => '保存图片需要WebGL预览。';

  @override
  String get sceneAssetStudioModelRestored => '模型已恢复原始规格';

  @override
  String get sceneAssetStudioLiveValidationWebglRequired =>
      '实时验证需要支持WebGL的浏览器。';

  @override
  String get sceneAssetStudioAllGeometryChecksPassed => '全部6项几何检查通过';

  @override
  String get sceneAssetStudioGeometryCheckNeedsAttention => '有一项几何检查需要关注';

  @override
  String sceneAssetStudioFileDownloaded(String filename) {
    return '已下载$filename';
  }

  @override
  String sceneAssetStudioLoadedAsset(String name) {
    return '已加载$name';
  }

  @override
  String sceneAssetStudioPreviewSaved(String filename) {
    return '预览已保存为$filename';
  }

  @override
  String get sceneAssetStudioCatalogJewelryStoreName => '珠宝店';

  @override
  String get sceneAssetStudioCatalogJewelryStoreDescription =>
      '机场高端精品店，出售珠宝、腕表和奢华配饰。';

  @override
  String get sceneAssetStudioCatalogJewelryStoreKeywords =>
      '镀金展示柜、皇家项链模特、腕表陈列区和咨询台';

  @override
  String get sceneAssetStudioCategoryRetail => '零售';

  @override
  String get sceneAssetStudioCatalogOneWayCustomsName => '单向海关';

  @override
  String get sceneAssetStudioCatalogOneWayCustomsDescription =>
      '单向海关检查点，在抵达旅客继续行程前进行检查。';

  @override
  String get sceneAssetStudioCatalogOneWayCustomsKeywords =>
      '地面方向箭头、玻璃通道、工作人员和检查闸门';

  @override
  String get sceneAssetStudioCategorySecurity => '安保';

  @override
  String get sceneAssetStudioCatalogCoffeeToGoName => '外带咖啡';

  @override
  String get sceneAssetStudioCatalogCoffeeToGoDescription =>
      '为赶路的旅客提供外带咖啡、热饮和小吃。';

  @override
  String get sceneAssetStudioCatalogCoffeeToGoKeywords =>
      '三面墙售货亭、意式咖啡机、咖啡师和刀旗招牌';

  @override
  String get sceneAssetStudioCategoryFood => '餐饮';

  @override
  String get sceneAssetStudioCatalogAirportArcadeName => '街机厅';

  @override
  String get sceneAssetStudioCatalogAirportArcadeDescription =>
      '旅客候机时可以游玩的娱乐街机厅。';

  @override
  String get sceneAssetStudioCatalogAirportArcadeKeywords =>
      '霓虹招牌、5 台复古街机、双人赛车座舱、气垫球和舞池';

  @override
  String get sceneAssetStudioCategoryEntertainment => '娱乐';

  @override
  String get sceneAssetStudioCatalogAirportCasinoName => '赌场休息厅';

  @override
  String get sceneAssetStudioCatalogAirportCasinoDescription =>
      '位于安检后的华丽赌场，设有老虎机、博彩桌和鸡尾酒吧，适合长时间转机旅客。';

  @override
  String get sceneAssetStudioCatalogAirportCasinoKeywords =>
      '金色立柱、老虎机组、纸牌桌和鸡尾酒吧';

  @override
  String get sceneAssetStudioCatalogFlowerShopName => '花店';

  @override
  String get sceneAssetStudioCatalogFlowerShopDescription =>
      '机场花店，出售鲜花、花束、盆栽和小礼品。';

  @override
  String get sceneAssetStudioCatalogFlowerShopKeywords => '藤架入口、花墙、花束桌和冷藏柜';

  @override
  String get sceneAssetStudioCatalogCustomsCheckerName => '海关检查';

  @override
  String get sceneAssetStudioCatalogCustomsCheckerDescription =>
      '检查抵达旅客及其行李的海关检查点。';

  @override
  String get sceneAssetStudioCatalogCustomsCheckerKeywords =>
      '工作人员检查、人工行李桌、受控海关通道';

  @override
  String get sceneAssetStudioCatalogFoodCartName => '餐车';

  @override
  String get sceneAssetStudioCatalogFoodCartDescription =>
      '由工作人员经营的小型餐车，出售快餐、小吃和饮料。';

  @override
  String get sceneAssetStudioCatalogFoodCartKeywords => '带轮餐车、玻璃糕点柜、遮阳棚和咖啡站';

  @override
  String get sceneAssetStudioCatalogFlightInfoPanelName => '航班信息屏';

  @override
  String get sceneAssetStudioCatalogFlightInfoPanelDescription =>
      '显示即将起飞航班和登机口的紧凑型航站楼显示屏。';

  @override
  String get sceneAssetStudioCatalogFlightInfoPanelKeywords =>
      '单块竖屏、纤细底座、五行航班信息';

  @override
  String get sceneAssetStudioCategoryPassenger => '旅客';

  @override
  String get sceneAssetStudioCatalogFlightInformationBoardName => '航班信息牌';

  @override
  String get sceneAssetStudioCatalogFlightInformationBoardDescription =>
      '显示即将起飞的航班、出发时间、登机口和当前状态。';

  @override
  String get sceneAssetStudioCatalogFlightInformationBoardKeywords =>
      '双面航班信息显示屏、航班行、状态颜色、双时钟';

  @override
  String get sceneAssetStudioCatalogTrashBinsName => '垃圾桶';

  @override
  String get sceneAssetStudioCatalogTrashBinsDescription =>
      '用于保持航站楼整洁的垃圾桶和回收桶。';

  @override
  String get sceneAssetStudioCatalogTrashBinsKeywords => '三分类回收站、独立投口、颜色标识条';

  @override
  String get sceneAssetStudioCategoryInterior => '室内设施';

  @override
  String get sceneAssetStudioCatalogInformationDeskName => '问讯台';

  @override
  String get sceneAssetStudioCatalogInformationDeskDescription =>
      '机场问讯中心，提供工作人员协助和自助信息服务。';

  @override
  String get sceneAssetStudioCatalogInformationDeskKeywords =>
      '两个服务台、两名员工、独立自助屏幕';

  @override
  String get sceneAssetStudioCatalogAirportRestaurantName => '餐厅';

  @override
  String get sceneAssetStudioCatalogAirportRestaurantDescription =>
      '机场全服务餐厅，提供堂食和新鲜烹制的餐点。';

  @override
  String get sceneAssetStudioCatalogAirportRestaurantKeywords =>
      '迎宾入口、多样化餐区、酒吧和开放式厨房';

  @override
  String get sceneAssetStudioCatalogPerfumeCornerShopName => '香水店';

  @override
  String get sceneAssetStudioCatalogPerfumeCornerShopDescription =>
      '高端转角店，出售奢华免税香水和香氛。';

  @override
  String get sceneAssetStudioCatalogPerfumeCornerShopKeywords =>
      'L 形转角门面、橱窗陈列、试香托盘';

  @override
  String get sceneAssetStudioCatalogDutyFreeFoodDrinksName => '免税食品饮料店';

  @override
  String get sceneAssetStudioCatalogDutyFreeFoodDrinksDescription =>
      '机场免税店，出售食品、小吃和饮料。';

  @override
  String get sceneAssetStudioCatalogDutyFreeFoodDrinksKeywords =>
      '开放式店面、备货充足的货架、冷饮墙';

  @override
  String get sceneAssetStudioCatalogCheckoutCounterName => '收银台';

  @override
  String get sceneAssetStudioCatalogCheckoutCounterDescription =>
      '由店员服务的零售收银台，供旅客结账。';

  @override
  String get sceneAssetStudioCatalogCheckoutCounterKeywords =>
      '人工收银台、刷卡终端、装袋区和短队列';

  @override
  String get sceneAssetStudioCatalogCheckInCounterName => '值机柜台';

  @override
  String get sceneAssetStudioCatalogCheckInCounterDescription =>
      '由航空公司工作人员办理旅客值机和托运行李。';

  @override
  String get sceneAssetStudioCatalogCheckInCounterKeywords =>
      '人工柜台、行李传送带和秤、引导队列';

  @override
  String get sceneAssetStudioCatalogVipLoungeName => '贵宾休息厅';

  @override
  String get sceneAssetStudioCatalogVipLoungeDescription =>
      '专属头等舱机场休息厅，配有豪华座椅和茶点。';

  @override
  String get sceneAssetStudioCatalogVipLoungeKeywords =>
      '烟熏胡桃木、天鹅绒切斯特菲尔德沙发、鸡尾酒吧和出发屏';

  @override
  String get sceneAssetStudioCatalogCozyClothingName => 'Noir & Co. Atelier';

  @override
  String get sceneAssetStudioCatalogCozyClothingDescription =>
      '为出发旅客打造的暗色优雅奢侈时装精品店。';

  @override
  String get sceneAssetStudioCatalogCozyClothingKeywords =>
      '浓缩咖啡色木材、擦亮黄铜、天鹅绒休息区';

  @override
  String get sceneAssetStudioCatalogDutyFreeClothingName => '免税服装店';

  @override
  String get sceneAssetStudioCatalogDutyFreeClothingDescription =>
      '机场时装和服装店，面向出发旅客。';

  @override
  String get sceneAssetStudioCatalogDutyFreeClothingKeywords =>
      '开放式店面、衣架和模特、收银台';

  @override
  String get sceneAssetStudioCatalogBaggageCarouselName => '行李转盘';

  @override
  String get sceneAssetStudioCatalogBaggageCarouselDescription =>
      '在行李提取转盘领取抵达旅客的行李。';

  @override
  String get sceneAssetStudioCatalogBaggageCarouselKeywords =>
      '环形传送带、金属槽边、行李提取指示柱';

  @override
  String get sceneAssetStudioCatalogWaitingSeatsName => '候机座椅';

  @override
  String get sceneAssetStudioCatalogWaitingSeatsDescription =>
      '供机场候机区和登机口使用的旅客座椅。';

  @override
  String get sceneAssetStudioCatalogWaitingSeatsKeywords => '四把座椅、共用横梁、五个扶手';

  @override
  String get sceneAssetStudioCatalogVendingMachineName => '自动售货机';

  @override
  String get sceneAssetStudioCatalogVendingMachineDescription => '为旅客提供小吃和饮料。';

  @override
  String get sceneAssetStudioCatalogVendingMachineKeywords =>
      '玻璃展示柜、三层商品货架、操作面板柱';

  @override
  String get sceneAssetStudioCatalogTicketMachineName => '售票机';

  @override
  String get sceneAssetStudioCatalogTicketMachineDescription => '航站楼自助售票机。';

  @override
  String get sceneAssetStudioCatalogTicketMachineKeywords => '倾斜屏幕、读卡器、票据出口';

  @override
  String get sceneAssetStudioColorWarmIvory => '暖象牙色';

  @override
  String get sceneAssetStudioColorDarkLuxury => '深色奢华';

  @override
  String get sceneAssetStudioColorChampagneGold => '香槟金';

  @override
  String get sceneAssetStudioColorVelvetEmerald => '祖母绿天鹅绒';

  @override
  String get sceneAssetStudioColorVelvetBurgundy => '勃艮第红天鹅绒';

  @override
  String get sceneAssetStudioColorJewelryCoolLight => '珠宝冷光';

  @override
  String get sceneAssetStudioColorBody => '主体';

  @override
  String get sceneAssetStudioColorTealAccent => '蓝绿色点缀';

  @override
  String get sceneAssetStudioColorScreen => '屏幕';

  @override
  String get sceneAssetStudioColorEmission => '发光';

  @override
  String get sceneAssetStudioColorBase => '底色';

  @override
  String get sceneAssetStudioColorSafetyStrip => '安全条';

  @override
  String get sceneAssetStudioColorSmokedWalnut => '烟熏胡桃木';

  @override
  String get sceneAssetStudioColorAcousticCharcoal => '吸音炭灰';

  @override
  String get sceneAssetStudioColorBurnishedBrass => '擦亮黄铜';

  @override
  String get sceneAssetStudioColorBordeauxVelvet => '勃艮第天鹅绒';

  @override
  String get sceneAssetStudioColorCognacLeather => '干邑色皮革';

  @override
  String get sceneAssetStudioColorAmberDownlight => '琥珀色下照灯';

  @override
  String get sceneAssetStudioColorKioskIvory => '售货亭象牙白';

  @override
  String get sceneAssetStudioColorRoastWood => '烘烤木色';

  @override
  String get sceneAssetStudioColorEspresso => '浓缩咖啡色';

  @override
  String get sceneAssetStudioColorBeanBrown => '咖啡豆棕';

  @override
  String get sceneAssetStudioColorApronGreen => '围裙绿';

  @override
  String get sceneAssetStudioColorWarmLight => '暖光';

  @override
  String get sceneAssetStudioColorArcadeDark => '街机深色';

  @override
  String get sceneAssetStudioColorNeonPurple => '霓虹紫';

  @override
  String get sceneAssetStudioColorLaserPink => '激光粉';

  @override
  String get sceneAssetStudioColorCyberBlue => '赛博蓝';

  @override
  String get sceneAssetStudioColorNeonGlow => '霓虹辉光';

  @override
  String get sceneAssetStudioColorSpeedYellow => '速度黄';

  @override
  String get sceneAssetStudioColorCasinoCharcoal => '赌场炭灰';

  @override
  String get sceneAssetStudioColorDeepRed => '深红';

  @override
  String get sceneAssetStudioColorCasinoGold => '赌场金';

  @override
  String get sceneAssetStudioColorTableGreen => '牌桌绿';

  @override
  String get sceneAssetStudioColorMidnightBlue => '午夜蓝';

  @override
  String get sceneAssetStudioColorWarmGlow => '暖色辉光';

  @override
  String sceneAssetStudioColorCopied(String color) {
    return '已复制$color颜色';
  }

  @override
  String sceneAssetStudioSourceCodeAria(String filename) {
    return '$filename源代码';
  }

  @override
  String sceneAssetStudioCatalogFootprint(String width, String depth) {
    return '目录占地尺寸：$width x $depth米。模型接受现有模型的w和d参数。';
  }

  @override
  String get gameToolsMinecraftBlurb => '建造、管理与数据包';

  @override
  String mcToolsKicker(String version) {
    return 'Minecraft Java $version';
  }

  @override
  String get mcToolsHeadline => '为建造者和创作者打造的 Minecraft 工具';

  @override
  String get mcToolsSubtitle => '规划建筑、设计装备、管理服务器、编写数据包。一切都在本设备上运行。';

  @override
  String get mcToolsSearchHint => '搜索工具';

  @override
  String get mcToolsAudiencePlayers => '玩家';

  @override
  String get mcToolsAudiencePlayersBlurb => '建造、合成与查询';

  @override
  String get mcToolsAudienceAdmins => '管理员';

  @override
  String get mcToolsAudienceAdminsBlurb => '世界、聊天与命令';

  @override
  String get mcToolsAudienceDevelopers => '开发者';

  @override
  String get mcToolsAudienceDevelopersBlurb => '素材与数据包文件';

  @override
  String get mcToolsGroupBuild => '建造与设计';

  @override
  String get mcToolsGroupGear => '装备与合成';

  @override
  String get mcToolsGroupGuides => '指南';

  @override
  String get mcToolsGroupWorlds => '世界';

  @override
  String get mcToolsGroupChat => '聊天与文本';

  @override
  String get mcToolsGroupGameplay => '命令与玩法';

  @override
  String get mcToolsGroupAssets => '素材';

  @override
  String get mcToolsGroupDatapacks => '数据包生成器';

  @override
  String mcToolsSearchResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个工具',
      zero: '没有匹配的工具',
    );
    return '$_temp0';
  }

  @override
  String get mcToolsNoMatchBody => '换个词试试——每个工具都能按名称或用途搜索到。';

  @override
  String get mcToolsDisclaimer =>
      '非 Minecraft 官方产品。未经 Mojang 或 Microsoft 认可，亦与其无关。';

  @override
  String mcToolsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个工具',
    );
    return '$_temp0';
  }

  @override
  String get mcToolEnchantOptimizer => '附魔优化器';

  @override
  String get mcToolEnchantOptimizerBlurb => '找出最省经验的铁砧附魔顺序。';

  @override
  String get mcToolShapeGenerator => '形状生成器';

  @override
  String get mcToolShapeGeneratorBlurb => '圆、拱、球、穹顶与圆柱，逐块规划。';

  @override
  String get mcToolSkinEditor => '皮肤编辑器';

  @override
  String get mcToolSkinEditorBlurb => '在实时 3D 模型上绘制皮肤并保存 PNG。';

  @override
  String get mcToolSchematicOrganizer => '原理图整理器';

  @override
  String get mcToolSchematicOrganizerBlurb => '预览、收藏、分组和重命名整个文件夹的原理图。';

  @override
  String get mcToolVillagerGuide => '村民交易';

  @override
  String get mcToolVillagerGuideBlurb => '所有交易、价格、等级及出现概率。';

  @override
  String get mcToolOreGuide => '矿石分布';

  @override
  String get mcToolOreGuideBlurb => '来自游戏文件的矿石曲线与每种矿石的最佳 Y 层。';

  @override
  String get mcToolPotionGuide => '药水指南';

  @override
  String get mcToolPotionGuideBlurb => '配方、材料、持续时间与升级路线。';

  @override
  String get mcToolSulfurCubeGuide => '硫磺立方指南';

  @override
  String get mcToolSulfurCubeGuideBlurb => '硫磺立方吞下每种方块后会怎样。';

  @override
  String get mcToolBeaconGuide => '信标指南';

  @override
  String get mcToolBeaconGuideBlurb => '金字塔规模、各层级范围及每种效果的作用。';

  @override
  String get mcToolShieldMaker => '盾牌制作器';

  @override
  String get mcToolShieldMakerBlurb => '在盾牌上叠加旗帜图案并获取命令。';

  @override
  String get mcToolFireworkMaker => '烟花制作器';

  @override
  String get mcToolFireworkMakerBlurb => '逐个设计烟花之星，附配方与命令。';

  @override
  String get mcToolBannerMaker => '旗帜制作器';

  @override
  String get mcToolBannerMakerBlurb => '叠加最多 16 层图案，获取织布机步骤与命令。';

  @override
  String get mcToolBuildPlanner => '建筑规划器';

  @override
  String get mcToolBuildPlannerBlurb => '以 3D 打开原理图，逐层浏览并获取材料清单。';

  @override
  String get mcToolMapArtGenerator => '地图画生成器';

  @override
  String get mcToolMapArtGeneratorBlurb => '把任意图片变成可建造的地图画。';

  @override
  String get mcToolRoofGenerator => '屋顶设计器';

  @override
  String get mcToolRoofGeneratorBlurb => '人字顶、四坡顶、复折顶等，导出为原理图。';

  @override
  String get mcToolArmorDesigner => '盔甲纹饰与染色';

  @override
  String get mcToolArmorDesignerBlurb => '预览纹饰与皮革颜色，并找出染料配比。';

  @override
  String get mcToolFlatPreset => '超平坦世界生成器';

  @override
  String get mcToolFlatPresetBlurb => '堆叠超平坦图层并获取预设。';

  @override
  String get mcToolCustomWorld => '自定义世界预设';

  @override
  String get mcToolCustomWorldBlurb => '以数据包调整海平面、地形方块与生物群系。';

  @override
  String get mcToolColorCodes => '颜色代码';

  @override
  String get mcToolColorCodesBlurb => '所有 § 颜色与格式代码，附实时预览。';

  @override
  String get mcToolTitleGenerator => '标题生成器';

  @override
  String get mcToolTitleGeneratorBlurb => '标题、副标题与动作栏，含时间设置。';

  @override
  String get mcToolTellrawGenerator => 'Tellraw 生成器';

  @override
  String get mcToolTellrawGeneratorBlurb => '带悬停与点击动作的富文本聊天消息。';

  @override
  String get mcToolMotdGenerator => 'MOTD 生成器';

  @override
  String get mcToolMotdGeneratorBlurb => '设计服务器列表消息并预览。';

  @override
  String get mcToolLootTables => '战利品表';

  @override
  String get mcToolLootTablesBlurb => '以 JSON 构建箱子、生物与方块战利品表。';

  @override
  String get mcToolCustomPotions => '自定义药水';

  @override
  String get mcToolCustomPotionsBlurb => '任意效果的药水、喷溅药水与药箭。';

  @override
  String get mcToolCommandGenerator => '命令生成器';

  @override
  String get mcToolCommandGeneratorBlurb =>
      'give、summon、effect、teleport 等命令，自动帮你填好。';

  @override
  String get mcToolAssetLibrary => '素材库';

  @override
  String get mcToolAssetLibraryBlurb => '来自你自己游戏的所有方块、物品、生物材质与音效。';

  @override
  String get mcToolRecipeGenerator => '配方生成器';

  @override
  String get mcToolRecipeGeneratorBlurb => '合成、熔炼、切石与锻造配方。';

  @override
  String get mcToolEnchantmentGenerator => '附魔生成器';

  @override
  String get mcToolEnchantmentGeneratorBlurb => '编写自定义的数据驱动附魔。';

  @override
  String get mcToolAdvancementGenerator => '进度生成器';

  @override
  String get mcToolAdvancementGeneratorBlurb => '构建带条件、显示与奖励的进度。';

  @override
  String get mcCopiedToClipboard => '已复制到剪贴板';

  @override
  String mcCouldNotSave(String error) {
    return '无法保存：$error';
  }

  @override
  String get mcAllTools => '所有工具';

  @override
  String get mcBackToTools => '返回所有 Minecraft 工具';

  @override
  String get mcOutput => '输出';

  @override
  String get mcSave => '保存';

  @override
  String get mcCopy => '复制';

  @override
  String get mcSearchIds => '搜索 ID…';

  @override
  String get mcStatBlocks => '方块';

  @override
  String get mcStatFootprint => '占地';

  @override
  String get mcStatTall => '高';

  @override
  String get mcExport => '导出';

  @override
  String mcSaveExtension(String extension) {
    return '保存为 .$extension';
  }

  @override
  String get mcMaterials => '材料';

  @override
  String get mcCopyList => '复制清单';

  @override
  String get mcMaterialListCopied => '已复制材料清单';

  @override
  String get mcShowFewer => '收起';

  @override
  String mcShowAllCount(int count) {
    return '显示全部 $count 项';
  }

  @override
  String get mcSpanAddPart => '添加带样式的片段';

  @override
  String get mcSpanText => '文本';

  @override
  String get mcSpanMore => ' 更多';

  @override
  String get mcBold => '粗体';

  @override
  String get mcItalic => '斜体';

  @override
  String get mcUnderlined => '下划线';

  @override
  String get mcStrikethrough => '删除线';

  @override
  String get mcObfuscated => '乱码';

  @override
  String get mcRemovePart => '移除片段';

  @override
  String get mcOnClickNothing => '点击：无操作';

  @override
  String get mcClickOpenUrl => '打开网址';

  @override
  String get mcClickRunCommand => '执行命令';

  @override
  String get mcClickSuggestCommand => '建议命令';

  @override
  String get mcClickCopy => '复制到剪贴板';

  @override
  String get mcClickChangePage => '翻页（书本）';

  @override
  String get mcClickNothing => '无';

  @override
  String get mcHintPageNumber => '页码';

  @override
  String get mcHintTextToCopy => '要复制的文本';

  @override
  String get mcHintHoverText => '悬停文本（可选）';

  @override
  String get mcTextColour => '文本颜色';

  @override
  String get mcHexColour => '十六进制颜色';

  @override
  String get mcDefault => '默认';

  @override
  String get mcUseHex => '使用十六进制';

  @override
  String get mcTagFiles => '文件';

  @override
  String get mcTagExport => '导出';

  @override
  String get mcTagPaint => '绘制';

  @override
  String get mcTagPopular => '热门';

  @override
  String get mcTagDesign => '设计';

  @override
  String get mcTagGuide => '指南';

  @override
  String get mcTagNew => '新';

  @override
  String get mcTagWorld => '世界';

  @override
  String get mcTagDatapack => '数据包';

  @override
  String get mcTagText => '文本';

  @override
  String get mcTagCommand => '命令';

  @override
  String get mcTagServer => '服务器';

  @override
  String get mcTagBrowse => '浏览';

  @override
  String get mcEnchItemSword => '剑';

  @override
  String get mcEnchItemSpear => '矛';

  @override
  String get mcEnchItemAxe => '斧';

  @override
  String get mcEnchItemMace => '重锤';

  @override
  String get mcEnchItemTrident => '三叉戟';

  @override
  String get mcEnchItemBow => '弓';

  @override
  String get mcEnchItemCrossbow => '弩';

  @override
  String get mcEnchItemPickaxe => '镐';

  @override
  String get mcEnchItemShovel => '锹';

  @override
  String get mcEnchItemHoe => '锄';

  @override
  String get mcEnchItemHelmet => '头盔';

  @override
  String get mcEnchItemChestplate => '胸甲';

  @override
  String get mcEnchItemLeggings => '护腿';

  @override
  String get mcEnchItemBoots => '靴子';

  @override
  String get mcEnchItemElytra => '鞘翅';

  @override
  String get mcEnchItemFishingRod => '钓鱼竿';

  @override
  String get mcEnchItemShield => '盾牌';

  @override
  String get mcEnchItemShears => '剪刀';

  @override
  String get mcEnchItemFlintAndSteel => '打火石';

  @override
  String get mcEnchItemBrush => '刷子';

  @override
  String get mcEnchItemCarrotOnAStick => '胡萝卜钓竿';

  @override
  String get mcEnchItemBookMerge => '书（合并）';

  @override
  String get mcEnchNeedTwo => '至少选择两个附魔才能合并成一本书。';

  @override
  String get mcEnchTooExpensive =>
      '在生存模式下，每种顺序都会出现“过于昂贵！”。请去掉一个附魔、换一件新物品，或关闭生存限制。';

  @override
  String get mcEnchItem => '物品';

  @override
  String get mcEnchEnchantments => '附魔';

  @override
  String get mcEnchMaxAll => '全部最高';

  @override
  String get mcEnchAnvilSettings => '铁砧设置';

  @override
  String get mcEnchPriorUses => '该物品已使用铁砧的次数';

  @override
  String get mcEnchSurvivalLimit => '生存限制';

  @override
  String get mcEnchSurvivalLimitDetail => '超过 39 级的步骤会“过于昂贵！”';

  @override
  String mcEnchConflicts(String other) {
    return '与 $other 冲突——点按以替换';
  }

  @override
  String get mcEnchNoOrder => '没有可行的顺序';

  @override
  String get mcEnchPickSome => '选择一些附魔';

  @override
  String get mcEnchPickSomeBody => '选择一件物品和想要的等级。程序会尝试所有可能的铁砧顺序，并逐步列出最省经验的方案。';

  @override
  String get mcEnchLevelsTotal => '总等级';

  @override
  String mcEnchAnvilUses(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '次铁砧操作',
    );
    return '$_temp0';
  }

  @override
  String get mcEnchMostExpensive => '最贵的一步';

  @override
  String get mcEnchXpPoints => '经验值';

  @override
  String get mcEnchSteps => '步骤';

  @override
  String mcEnchFootnote(int penalty, int cost) {
    return '该物品最终的累积惩罚为 $penalty，因此下次使用铁砧时，在附魔费用之前就要 $cost 级。费用依照 Java 版 26.3 规则：每个被牺牲的附魔花费“等级 × 附魔书倍率”，两侧的累积惩罚各加 2ⁿ−1。';
  }

  @override
  String mcEnchLevelsShort(int levels) {
    return '$levels 级';
  }

  @override
  String mcEnchBook(String enchantments) {
    return '附魔书（$enchantments）';
  }

  @override
  String get mcShapeCircle => '圆形';

  @override
  String get mcShapeArch => '拱与曲线';

  @override
  String get mcShape3d => '3D 形状';

  @override
  String get mcShapeRound => '圆拱';

  @override
  String get mcShapePointed => '尖拱（哥特式）';

  @override
  String get mcShapeParabolic => '抛物线拱';

  @override
  String get mcShapeSegmental => '弓形拱';

  @override
  String get mcShapeSphere => '球体';

  @override
  String get mcShapeDome => '穹顶';

  @override
  String get mcShapeCylinder => '圆柱';

  @override
  String get mcShapeCone => '圆锥';

  @override
  String get mcShapePyramid => '金字塔';

  @override
  String get mcShapeTorus => '圆环';

  @override
  String get mcShapeSize => '尺寸';

  @override
  String get mcShapeSpan => '跨度';

  @override
  String get mcShapeWidth => '宽度';

  @override
  String get mcShapePerfectCircle => '正圆';

  @override
  String get mcShapeSameSize => '各轴尺寸相同';

  @override
  String get mcShapeRise => '拱高';

  @override
  String get mcShapeLength => '长度';

  @override
  String get mcShapeHeight => '高度';

  @override
  String get mcShapeDepth => '深度';

  @override
  String get mcShapeTube => '管半径';

  @override
  String get mcShapeArchDepth => '深度（嵌入墙内的方块数）';

  @override
  String get mcShapeStyle => '样式';

  @override
  String get mcShapeFilled => '实心';

  @override
  String get mcShapeHollow => '空心';

  @override
  String get mcShapeHollowDetail => '只有外壳——方块少得多';

  @override
  String get mcShapeWall => '墙厚';

  @override
  String get mcShapeThick => '粗轮廓';

  @override
  String get mcShapeThickDetail => '没有斜向缝隙——生物无法穿过';

  @override
  String get mcShapeBlock => '方块';

  @override
  String mcShapeLayerOf(int layer, int count) {
    return '第 $layer 层，共 $count 层';
  }

  @override
  String get mcShapePlan => '平面图';

  @override
  String get mcShapeLayer => '层';

  @override
  String get mcShapeGhost => '灰点是下一层，用来对齐每一层。';

  @override
  String mcShapeRuns(String runs) {
    return '从最上排开始的段长：$runs。其余四分之一镜像照做即可。';
  }

  @override
  String get mcVillNovice => '新手';

  @override
  String get mcVillApprentice => '学徒';

  @override
  String get mcVillJourneyman => '老手';

  @override
  String get mcVillExpert => '专家';

  @override
  String get mcVillMaster => '大师';

  @override
  String get mcVillSearch => '哪个村民交易……（例如 mending、glass、emerald）';

  @override
  String get mcVillTraderBody => '偶尔出现在玩家附近，从不补货。每次到访都从下面的列表中随机抽取交易。';

  @override
  String mcVillBody(String workstation) {
    return '工作站点：$workstation。每个等级都会解锁新交易，从该等级的交易池中随机抽取。';
  }

  @override
  String mcVillPicks(int picks, int total) {
    return '$total 选 $picks';
  }

  @override
  String mcVillLevelTitle(int level, String name) {
    return '等级 $level · $name';
  }

  @override
  String mcVillLevelXp(int xp) {
    return '（$xp 经验）';
  }

  @override
  String get mcVillNoTrades => '没有村民交易这个';

  @override
  String get mcVillNoTradesBody => '试试 “book”、“glass” 或 “diamond” 这样的物品 ID。';

  @override
  String mcVillUses(int count) {
    return '$count 次';
  }

  @override
  String mcVillXp(int xp) {
    return '$xp 经验';
  }

  @override
  String mcVillNoteEnchant(String min, String max) {
    return '以 $min–$max 级附魔';
  }

  @override
  String get mcVillNoteRandomEnchant => '随机附魔';

  @override
  String mcVillNoteMap(String place) {
    return '指向最近的 $place 的地图';
  }

  @override
  String get mcVillNoteExplorer => '探险家地图';

  @override
  String get mcVillNoteDyes => '随机染色';

  @override
  String get mcVillNoteStew => '随机炖菜效果';

  @override
  String get mcVillNoteRandomPotion => '随机药水效果';

  @override
  String mcVillNotePotion(String potion) {
    return '药水：$potion';
  }

  @override
  String get mcVillNoteTreasure => '宝藏附魔价格翻倍';

  @override
  String mcVillNoteVariants(String variants) {
    return '仅限 $variants 村民';
  }

  @override
  String get mcVillNotePrice => '价格随附魔等级变化';

  @override
  String get mcOreTipCoal =>
      '海平面以上随处可见；山地还有一条一直延伸到建筑上限的矿带。Y 136 以下接触空气的煤有一半会被跳过，所以地下洞穴里看到的更少。';

  @override
  String get mcOreTipIron =>
      '两条矿带：一条较小，峰值在 Y 16；一条巨大的山地矿带，峰值接近 Y 232；另外 Y 72 以下有零散小矿脉。';

  @override
  String get mcOreTipCopper => '峰值在 Y 48。溶洞在同样高度还会生成第二批更大的矿脉。';

  @override
  String get mcOreTipGold =>
      '峰值在 Y −16，最底部还有额外的小矿脉。恶地每个区块再增加 50 次生成尝试，范围 Y 32 到 Y 256。';

  @override
  String get mcOreTipRedstone => '集中在世界底部。在基岩上方挖矿——大约 Y −58。';

  @override
  String get mcOreTipLapis =>
      '一条在 Y 0 处达到峰值的窄矿带，以及从 Y −64 到 64 的“埋藏”分布，永远不会出现在洞壁上。';

  @override
  String get mcOreTipDiamond =>
      '越深越好，直到基岩。大多数接触空气的钻石会被丢弃，所以在 Y −58 开支道挖矿，而不是探索洞穴。';

  @override
  String get mcOreTipEmerald => '只在山地生物群系中以单个方块出现，峰值接近 Y 232。';

  @override
  String get mcOreTipQuartz => '在下界 Y 10 到 117 之间均匀分布；玄武岩三角洲的矿脉多一倍。';

  @override
  String get mcOreTipNetherGold => '在 Y 10 到 117 之间均匀分布；玄武岩三角洲数量翻倍。';

  @override
  String get mcOreTipDebris =>
      '主要位于 Y 8 到 24 之间，峰值在 Y 16。它从不暴露在空气中——用条带挖矿，或用床、TNT 快速清理。';

  @override
  String get mcOreBestLevel => '最佳挖矿高度';

  @override
  String get mcOreRange => '可能出现的范围';

  @override
  String get mcOreAttempts => '每区块矿脉尝试次数';

  @override
  String get mcOreLargest => '最大矿脉规模';

  @override
  String mcOreDistribution(String ore) {
    return '$ore 的分布';
  }

  @override
  String get mcOreBiomeBonus => '生物群系加成';

  @override
  String get mcOreTips => '提示';

  @override
  String get mcOrePlacements => '生成规则';

  @override
  String get mcOreAllOverworld => '主世界全部矿石';

  @override
  String get mcOreNether => '下界';

  @override
  String mcOreTriangle(int y) {
    return '三角分布，峰值 Y $y';
  }

  @override
  String get mcOreEven => '均匀分布';

  @override
  String mcOrePerChunk(int count) {
    return '每区块 $count 次';
  }

  @override
  String mcOreOneIn(int count) {
    return '每 $count 个区块 1 次';
  }

  @override
  String mcOrePlacementLine(
    int min,
    int max,
    String shape,
    String attempts,
    int size,
  ) {
    return 'Y $min 到 $max，$shape · $attempts · 规模 $size';
  }

  @override
  String mcOreAirSkip(int percent) {
    return '贴近空气时跳过 $percent%';
  }

  @override
  String mcOrePeak(int y) {
    return '峰值 Y $y';
  }

  @override
  String get mcPotionDescSwiftness => '速度 I 使行走速度提高 20%（速度 II：40%）。';

  @override
  String get mcPotionDescLeaping => '跳得更高，摔落伤害更少。';

  @override
  String get mcPotionDescStrength => '每级近战伤害 +3。';

  @override
  String get mcPotionDescHealing => '恢复 4 点生命（II 级为 8 点）。会伤害亡灵生物。';

  @override
  String get mcPotionDescRegeneration => '每 2.5 秒恢复一颗心（II 级为 1.2 秒）。';

  @override
  String get mcPotionDescPoison => '持续扣血直到剩半颗心；不会致死。';

  @override
  String get mcPotionDescFireResistance => '免疫火焰、熔岩和岩浆块。';

  @override
  String get mcPotionDescWaterBreathing => '持续期间可在水下呼吸。';

  @override
  String get mcPotionDescNightVision => '在黑暗中视物，水下也看得清。';

  @override
  String get mcPotionDescSlowFalling => '缓慢下落，不受摔落伤害。';

  @override
  String get mcPotionDescTurtleMaster => '缓慢 IV 与抗性提升 III（加强版为 VI 与 IV）。';

  @override
  String get mcPotionDescWindCharged => '死亡时释放一阵风爆。';

  @override
  String get mcPotionDescWeaving => '死亡时生成蜘蛛网；在蜘蛛网中移动更快。';

  @override
  String get mcPotionDescOozing => '死亡时释放两只中型史莱姆。';

  @override
  String get mcPotionDescInfested => '受伤时有几率放出蠹虫。';

  @override
  String get mcPotionDescSlowness => '缓慢 I 使速度降低 15%（IV：60%）。';

  @override
  String get mcPotionDescHarming => '造成 6 点伤害（II 级 12 点）。会治疗亡灵生物。';

  @override
  String get mcPotionDescInvisibility => '生物不再注意你，除非你穿着盔甲。';

  @override
  String get mcPotionDescWeakness => '近战伤害 −4。治愈僵尸村民时需要。';

  @override
  String get mcPotionSearch => '搜索药水或材料';

  @override
  String get mcPotionExtended => '延长版';

  @override
  String get mcPotionRedstone => '+ 红石粉';

  @override
  String get mcPotionLevel2 => 'II 级';

  @override
  String get mcPotionGlowstone => '+ 萤石粉';

  @override
  String get mcPotionBeneficial => '有益';

  @override
  String get mcPotionHarmful => '有害';

  @override
  String mcPotionEffect(String effect) {
    return '效果：$effect';
  }

  @override
  String get mcPotionBrewing => '酿造路线';

  @override
  String get mcPotionDurations => '持续时间';

  @override
  String get mcPotionDrinkSplash => '饮用 / 喷溅';

  @override
  String get mcPotionLingering => '滞留';

  @override
  String get mcPotionArrow => '箭';

  @override
  String get mcPotionInstant => '瞬间';

  @override
  String get mcPotionVariants => '变体';

  @override
  String get mcPotionSplash => '喷溅型：加入火药酿造。持续时间相同；溅到的所有生物都会受影响。';

  @override
  String get mcPotionLingeringNote => '滞留型：用龙息酿造喷溅药水。会产生持续四分之一时长的药水云。';

  @override
  String get mcPotionArrows => '药箭：在工作台中把 8 支箭围在一瓶滞留药水周围。持续时间为八分之一。';

  @override
  String mcPotionCorrupts(String potion) {
    return '发酵蛛眼会把它变成 $potion——点按打开。';
  }

  @override
  String get mcPotionFuel => '酿造台每 20 次酿造消耗一份烈焰粉，一次最多放三瓶。';

  @override
  String get mcCubeRegular => '普通';

  @override
  String get mcCubeRegularBlocks => '混凝土粉末、泥土与软方块';

  @override
  String get mcCubeBouncy => '弹跳';

  @override
  String get mcCubeBouncyBlocks => '原木、木板与竹子';

  @override
  String get mcCubeSlowBouncy => '慢速弹跳';

  @override
  String get mcCubeSlowBouncyBlocks => '石头、矿石与陶瓦';

  @override
  String get mcCubeSlowFlat => '慢速扁平';

  @override
  String get mcCubeSlowFlatBlocks => '金属矿石与金属块';

  @override
  String get mcCubeFastFlat => '快速扁平';

  @override
  String get mcCubeFastFlatBlocks => '苔藓、珊瑚、南瓜与海绵';

  @override
  String get mcCubeLight => '轻盈';

  @override
  String get mcCubeLightBlocks => '羊毛';

  @override
  String get mcCubeFastSliding => '快速滑行';

  @override
  String get mcCubeFastSlidingBlocks => '冰与雪';

  @override
  String get mcCubeSlowSliding => '慢速滑行';

  @override
  String get mcCubeSlowSlidingBlocks => '蘑菇方块与疣块';

  @override
  String get mcCubeHighResistance => '高抗性';

  @override
  String get mcCubeHighResistanceBlocks => '灵魂沙与灵魂土';

  @override
  String get mcCubeSticky => '黏性';

  @override
  String get mcCubeStickyBlocks => '蜜脾';

  @override
  String get mcCubeExplosive => '爆炸';

  @override
  String get mcCubeExplosiveBlocks => 'TNT';

  @override
  String get mcCubeHot => '炽热';

  @override
  String get mcCubeHotBlocks => '岩浆';

  @override
  String get mcCubeDmgArrow => '箭';

  @override
  String get mcCubeDmgCactus => '仙人掌';

  @override
  String get mcCubeDmgDryOut => '脱水';

  @override
  String get mcCubeDmgFall => '摔落伤害';

  @override
  String get mcCubeDmgFallingAnvil => '下落的铁砧';

  @override
  String get mcCubeDmgFallingBlock => '下落的方块';

  @override
  String get mcCubeDmgFallingStalactite => '下落的钟乳石';

  @override
  String get mcCubeDmgFreeze => '冰冻';

  @override
  String get mcCubeDmgMaceSmash => '重锤猛击';

  @override
  String get mcCubeDmgHotFloor => '岩浆地面';

  @override
  String get mcCubeDmgMobAttack => '生物近战';

  @override
  String get mcCubeDmgMobAttackNoAggro => '生物近战（不仇恨）';

  @override
  String get mcCubeDmgMobProjectile => '生物弹射物';

  @override
  String get mcCubeDmgPlayerAttack => '玩家近战';

  @override
  String get mcCubeDmgSpear => '矛';

  @override
  String get mcCubeDmgSpit => '羊驼唾沫';

  @override
  String get mcCubeDmgStalagmite => '石笋';

  @override
  String get mcCubeDmgSting => '蜜蜂蜇刺';

  @override
  String get mcCubeDmgSulfurCubeHot => '另一个立方的高温';

  @override
  String get mcCubeDmgSweetBerryBush => '甜浆果丛';

  @override
  String get mcCubeDmgThrown => '投掷物';

  @override
  String get mcCubeDmgTrident => '三叉戟';

  @override
  String get mcCubeDmgWindCharge => '风弹';

  @override
  String get mcCubeVeryEasyShove => '非常容易推动';

  @override
  String get mcCubeShovesEasily => '容易推动';

  @override
  String get mcCubeResists => '不易推动';

  @override
  String get mcCubeHardToBudge => '几乎推不动';

  @override
  String get mcCubeSuperBouncy => '超级弹跳';

  @override
  String get mcCubeBouncyDesc => '有弹性';

  @override
  String get mcCubeLittleBouncy => '略有弹性';

  @override
  String get mcCubeBarely => '几乎不弹';

  @override
  String get mcCubeNoBounce => '不弹跳';

  @override
  String get mcCubeSticks => '原地粘住';

  @override
  String get mcCubeGrippy => '抓地力强';

  @override
  String get mcCubeSlidesBit => '略微打滑';

  @override
  String get mcCubeSlidesIce => '像在冰上一样滑';

  @override
  String get mcCubeFloaty => '飘浮缓慢';

  @override
  String get mcCubeDamps => '很快减速';

  @override
  String get mcCubeHolds => '保持惯性';

  @override
  String get mcCubeKeepsFlying => '一直飞行';

  @override
  String get mcCubeEatsTitle => '如果我的立方吞下……会怎样';

  @override
  String mcCubeSearchHint(int count) {
    return '搜索全部 $count 种可吞下的方块';
  }

  @override
  String get mcCubeNotSwallowable => '立方不会吞下它——只会吞下十二种行为中列出的方块。';

  @override
  String get mcCubeMeet => '认识硫磺立方';

  @override
  String get mcCubeSpawnsIn => '生成于';

  @override
  String get mcCubeSpawnsInValue => '硫磺洞穴';

  @override
  String get mcCubeHealth => '生命值';

  @override
  String get mcCubeHealthValue => '成体 8 · 幼体 4';

  @override
  String get mcCubeOnDeath => '死亡时';

  @override
  String get mcCubeOnDeathValue => '成体立方分裂成 2 只幼体';

  @override
  String get mcCubeExperience => '经验';

  @override
  String get mcCubeExperienceValue => '1 到 2';

  @override
  String get mcCubeFood => '幼体食物';

  @override
  String get mcCubeFoodValue => '黏液球能让幼体长大和繁殖';

  @override
  String get mcCubeHome => '带回家';

  @override
  String get mcCubeHomeValue => '用桶把整个立方装走';

  @override
  String get mcCubeChange => '更换方块';

  @override
  String get mcCubeChangeValue => '剪刀能把方块弹出（5 秒后才能再吞）';

  @override
  String get mcCubeTempt => '引诱范围';

  @override
  String get mcCubeTemptValue => '8 格';

  @override
  String get mcCubeShrugs => '持有方块时，它不会受到……';

  @override
  String get mcCubeShrugsNote =>
      '它还能在水下呼吸、不会被冻住。爆炸仍然有效——即使正在吞方块，TNT 也能炸掉它——而且每次被免疫的攻击仍会把它击退。';

  @override
  String get mcCubeHow => '吞咽机制';

  @override
  String get mcCubeHowBody =>
      '只有成体立方会吞方块：拿着可吞方块右键它、让它走过掉落的方块，或用发射器喂它。方块会放进它的身体栏位；再喂一个就会替换并切换行为。持有方块时它不再四处游荡，而是被玩家和生物推来推去，击退距离取决于它的抗性。';

  @override
  String get mcCubeExplodes => '会爆炸';

  @override
  String get mcCubeBurns => '会灼烧';

  @override
  String get mcCubeFloats => '会漂浮';

  @override
  String get mcCubeSinks => '会下沉';

  @override
  String mcCubeBehaviour(String name) {
    return '$name行为';
  }

  @override
  String mcCubeBlockCount(int count) {
    return '$count 种方块';
  }

  @override
  String get mcCubeMobility => '机动性';

  @override
  String mcCubeKbRes(String value) {
    return '击退抗性 $value';
  }

  @override
  String get mcCubeBounce => '弹跳';

  @override
  String mcCubeBounciness(String value) {
    return '弹性 +$value';
  }

  @override
  String get mcCubeGrip => '抓地';

  @override
  String mcCubeFriction(String value) {
    return '摩擦 $value';
  }

  @override
  String get mcCubeAirDrag => '空气阻力';

  @override
  String mcCubeAirDragValue(String value) {
    return '空气阻力 $value';
  }

  @override
  String get mcCubeKnockback => '击退';

  @override
  String get mcCubeKnockbackDetail => '水平 · 垂直';

  @override
  String get mcCubePush => '推动';

  @override
  String mcCubePushValue(String seconds) {
    return '每 $seconds 秒';
  }

  @override
  String get mcCubePushDetail => '推动生效的频率';

  @override
  String get mcCubeExplosion => '爆炸';

  @override
  String mcCubePower(String power) {
    return '威力 $power';
  }

  @override
  String mcCubeFuse(String seconds) {
    return '引信 $seconds 秒';
  }

  @override
  String get mcCubeSetsFire => '会引火';

  @override
  String get mcCubeNoFire => '不引火';

  @override
  String get mcCubeContact => '接触';

  @override
  String mcCubeBurnDamage(String amount) {
    return '$amount 点灼烧伤害';
  }

  @override
  String get mcCubeWhenTouched => '触碰时';

  @override
  String get mcCubeWater => '水中';

  @override
  String get mcCubeBuoyant => '有浮力';

  @override
  String get mcCubeNotBuoyant => '无浮力';

  @override
  String get mcBeaconSpeed => '移动速度提高 20%（II 级 40%）。';

  @override
  String get mcBeaconHaste => '挖掘和攻击更快。';

  @override
  String get mcBeaconResistance => '受到的伤害减少 20%（II 级 40%）。';

  @override
  String get mcBeaconJump => '跳得更高，落地更轻。';

  @override
  String get mcBeaconStrength => '近战伤害 +3（II 级 +6）。';

  @override
  String get mcBeaconRegen => '次要效果：缓慢回血。';

  @override
  String get mcBeaconTier => '金字塔层级';

  @override
  String mcBeaconTierN(int tier) {
    return '$tier 级';
  }

  @override
  String get mcBeaconBuildFrom => '建造材料';

  @override
  String get mcBeaconLayers => '层';

  @override
  String mcBeaconLayerN(int layer) {
    return '第 $layer 层';
  }

  @override
  String mcBeaconBlocksOf(String mineral) {
    return '$mineral块';
  }

  @override
  String get mcBeaconRange => '格范围';

  @override
  String get mcBeaconEffectLength => '效果时长';

  @override
  String mcBeaconEffectsAt(int tier) {
    return '$tier 级可用效果';
  }

  @override
  String get mcBeaconUnlocked => '已解锁';

  @override
  String get mcBeaconHow => '工作原理';

  @override
  String mcBeaconHowBody(int range, int seconds, String mineral) {
    return '范围是信标周围 $range 格（10 + 每级 10），向下延伸 $range 格并一直到天空。效果每 4 秒重新施加一次，持续 $seconds 秒，所以离开后还会短暂保留。完整的 4 级金字塔会解锁第二种能力：生命恢复，或主效果的 II 级。用一个铁锭、金锭、绿宝石、钻石或下界合金锭支付。光柱需要能直接看到天空；在上面放染色玻璃可以改变颜色。金字塔中混用不同矿物块完全可以——上面只是按 $mineral 计算。';
  }

  @override
  String get mcCommand => '命令';

  @override
  String get mcCommands => '命令';

  @override
  String get mcGiveTo => '给予';

  @override
  String get mcCancel => '取消';

  @override
  String get mcBannerRandomize => '随机';

  @override
  String get mcBannerBase => '底色';

  @override
  String get mcBannerAdd => '添加图案';

  @override
  String get mcBannerDye => '染料';

  @override
  String mcBannerLoomLimit(int limit) {
    return '织布机最多 $limit 层。更多图层只能通过命令实现。';
  }

  @override
  String get mcBannerLayers => '图层';

  @override
  String get mcBannerEmpty => '在左侧选择图案，叠加到这里。';

  @override
  String get mcBannerSteps => '织布机步骤';

  @override
  String mcBannerCraft(String banner, String wool) {
    return '合成 $banner：6 个 $wool 放在木棍上方。';
  }

  @override
  String get mcBannerShieldStep => '然后把做好的旗帜和盾牌放进合成格合成。';

  @override
  String mcBannerLoomStep(String inputs, String pattern) {
    return '织布机：旗帜 + $inputs → $pattern';
  }

  @override
  String mcBannerNeeds(String pattern, String item) {
    return '$pattern——需要 $item';
  }

  @override
  String get mcBannerChangeColour => '更改颜色';

  @override
  String get mcBannerRemoveLayer => '移除图层';

  @override
  String get mcFwSmallBall => '小型球状';

  @override
  String get mcFwLargeBall => '大型球状';

  @override
  String get mcFwStar => '星形';

  @override
  String get mcFwCreeper => '苦力怕状';

  @override
  String get mcFwBurst => '爆裂状';

  @override
  String get mcFwRocket => '火箭';

  @override
  String get mcFwFlight => '飞行时间（火药）';

  @override
  String get mcFwCount => '火箭数量';

  @override
  String get mcFwStars => '烟火之星';

  @override
  String get mcFwAddStar => '添加烟火之星';

  @override
  String get mcFwNoStars => '没有烟火之星：火箭只会飞行——适合鞘翅加速。';

  @override
  String mcFwStarN(int number) {
    return '烟火之星 $number';
  }

  @override
  String mcFwFadeN(int number) {
    return '渐变 $number';
  }

  @override
  String get mcFwShape => '形状';

  @override
  String mcFwColours(int count) {
    return '颜色（$count/8）';
  }

  @override
  String mcFwFade(int count) {
    return '渐变为（$count/8）';
  }

  @override
  String get mcFwTrail => '拖尾';

  @override
  String get mcFwTrailDetail => '加入一颗钻石';

  @override
  String get mcFwTwinkle => '闪烁';

  @override
  String get mcFwTwinkleDetail => '加入萤石粉';

  @override
  String get mcFwCrafting => '合成';

  @override
  String get mcFwRocketX3 => '火箭 ×3';

  @override
  String get mcArmorPiece => '部位';

  @override
  String get mcArmorApplyAll => '应用到全部';

  @override
  String get mcArmorWear => '穿戴此部位';

  @override
  String get mcArmorMaterial => '材质';

  @override
  String get mcArmorTrim => '纹饰';

  @override
  String get mcArmorNone => '无';

  @override
  String mcArmorFoundIn(String place) {
    return '模板来源：$place';
  }

  @override
  String get mcArmorTrimMaterial => '纹饰材料';

  @override
  String get mcArmorLeather => '皮革颜色';

  @override
  String get mcArmorSearching => '正在搜索 73.5 万种配比……';

  @override
  String get mcArmorFindMix => '找出这个颜色的染料配比';

  @override
  String get mcArmorMixYourself => '或者自己混合染料（一次合成，最多 8 个）：';

  @override
  String get mcArmorRemoveDye => '移除最后一个染料';

  @override
  String get mcArmorSmithing => '锻造';

  @override
  String mcArmorSmithStep(
    String template,
    String armor,
    String material,
    String piece,
  ) {
    return '$template + $armor + $material → 带纹饰的$piece';
  }

  @override
  String get mcArmorCopyTemplate => '在合成格中用 7 颗钻石和对应方块复制模板。';

  @override
  String get mcArmorNoPieces => '# 未选择部位';

  @override
  String get mcArmorIndistinguishable => '几乎一样';

  @override
  String get mcArmorVeryClose => '非常接近';

  @override
  String get mcArmorClose => '接近';

  @override
  String get mcArmorNearest => '最接近的可能';

  @override
  String get mcArmorUse => '使用';

  @override
  String get mcTrimSentry => '掠夺者前哨站';

  @override
  String get mcTrimDune => '沙漠神殿';

  @override
  String get mcTrimCoast => '沉船';

  @override
  String get mcTrimWild => '丛林神庙';

  @override
  String get mcTrimTide => '远古守卫者（海底神殿）';

  @override
  String get mcTrimWard => '远古城市';

  @override
  String get mcTrimSilence => '远古城市（稀有）';

  @override
  String get mcTrimVex => '林地府邸';

  @override
  String get mcTrimEye => '要塞';

  @override
  String get mcTrimSnout => '堡垒遗迹';

  @override
  String get mcTrimRib => '下界要塞';

  @override
  String get mcTrimSpire => '末地城';

  @override
  String get mcTrimTrail => '古迹废墟（可疑的沙砾）';

  @override
  String get mcTrimFlow => '试炼密室（不祥宝库）';

  @override
  String get mcTrimBolt => '试炼密室（宝库）';

  @override
  String get mcPlanOpen => '打开原理图';

  @override
  String get mcPlanOpenAnother => '打开另一个';

  @override
  String get mcPlanOpenTitle => '打开一个建筑来规划';

  @override
  String get mcPlanUnreadable => '无法读取该文件';

  @override
  String get mcPlanFormats =>
      '支持 Litematica（.litematic）、Sponge（.schem）、Axiom（.bp）、MCEdit（.schematic）、结构方块（.nbt）和基岩版（.mcstructure）。';

  @override
  String get mcPlanFile => '文件';

  @override
  String get mcPlanSize => '尺寸（宽×高×长）';

  @override
  String get mcPlanBlockTypes => '方块种类';

  @override
  String get mcPlanLayerMaterials => '本层材料';

  @override
  String get mcPlanShopping => '采购清单';

  @override
  String get mcPlanShoppingCopied => '已复制采购清单';

  @override
  String get mcPlanCsv => '保存为 CSV';

  @override
  String get mcPlanLayerOnly => '仅当前层';

  @override
  String mcPlanGathered(int total, int done, int count) {
    return '$total 个方块 · 已收集 $done/$count';
  }

  @override
  String get mcOrgUnreadable => '无法读取';

  @override
  String get mcOrgTooLarge => '太大，无法预览';

  @override
  String get mcOrgSortName => '名称';

  @override
  String get mcOrgSortNewest => '最新';

  @override
  String get mcOrgSortLargest => '文件最大';

  @override
  String get mcOrgSortBlocks => '方块最多';

  @override
  String get mcOrgChooseFolderTitle => '选择原理图文件夹';

  @override
  String mcOrgFolderError(String error) {
    return '无法读取该文件夹：$error';
  }

  @override
  String get mcOrgRenameTitle => '重命名原理图';

  @override
  String get mcOrgRename => '重命名';

  @override
  String mcOrgExists(String name) {
    return '已存在名为 $name 的文件。';
  }

  @override
  String mcOrgRenameError(String error) {
    return '无法重命名：$error';
  }

  @override
  String get mcOrgGroup => '分组';

  @override
  String get mcOrgGroupHint => '例如：房屋、农场、红石';

  @override
  String get mcOrgNoGroup => '不分组';

  @override
  String mcOrgReadError(String name, String error) {
    return '无法读取 $name：$error';
  }

  @override
  String get mcOrgChooseFolder => '选择文件夹';

  @override
  String get mcOrgChangeFolder => '更换文件夹';

  @override
  String get mcOrgRescan => '重新扫描';

  @override
  String get mcOrgPointTitle => '指向你的原理图';

  @override
  String get mcOrgPointBody =>
      '选择存放原理图的文件夹——Litematica 的 “schematics” 文件夹、WorldEdit 的或任何其他文件夹。文件就地读取；只有重命名会修改磁盘内容。';

  @override
  String get mcOrgSearch => '按名称搜索';

  @override
  String mcOrgSortBy(String order) {
    return '排序：$order';
  }

  @override
  String get mcOrgSubfolders => '子文件夹';

  @override
  String mcOrgAll(int count) {
    return '全部（$count）';
  }

  @override
  String get mcOrgFavourites => '★ 收藏';

  @override
  String get mcOrgEmpty => '此文件夹中没有原理图';

  @override
  String get mcOrgNothing => '没有匹配项';

  @override
  String mcOrgLookingFor(String extensions) {
    return '正在查找 $extensions 文件。';
  }

  @override
  String get mcOrgUnfavourite => '取消收藏';

  @override
  String get mcOrgFavourite => '收藏';

  @override
  String mcOrgBlocks(int count) {
    return '$count 个方块';
  }

  @override
  String get mcOrgMore => '更多';

  @override
  String get mcOrgPreview => '预览';

  @override
  String get mcOrgRenameMenu => '重命名…';

  @override
  String get mcOrgGroupMenu => '分组…';

  @override
  String get mcMapCrop => '裁剪填满';

  @override
  String get mcMapContain => '完整放入';

  @override
  String get mcMapStretch => '拉伸';

  @override
  String get mcMapPaletteAll => '全部颜色';

  @override
  String get mcMapPaletteSurvival => '适合生存';

  @override
  String get mcMapPaletteConcrete => '混凝土与陶瓦';

  @override
  String get mcMapPaletteGreys => '灰度';

  @override
  String get mcMapDitherNone => '无';

  @override
  String get mcMapDitherFs => 'Floyd–Steinberg';

  @override
  String get mcMapDitherOrdered => '有序（Bayer）';

  @override
  String get mcMapStaircase => '阶梯';

  @override
  String get mcMapTabMap => '地图';

  @override
  String get mcMapTab3d => '3D 建筑';

  @override
  String get mcMapTabGuide => '指南';

  @override
  String get mcMapSectionImage => '图片';

  @override
  String get mcMapSectionSize => '尺寸';

  @override
  String get mcMapSectionStyle => '样式';

  @override
  String get mcMapSectionBlocks => '方块';

  @override
  String get mcMapByMaps => '按地图';

  @override
  String get mcMapFreeSize => '自由尺寸';

  @override
  String get mcMapWidth => '宽度';

  @override
  String get mcMapHeight => '高度';

  @override
  String get mcMapScale => '地图比例';

  @override
  String mcMapSizeSummary(int width, int height, int count) {
    return '$width × $height 方块 · $count 张地图';
  }

  @override
  String get mcMapBuildMode => '建造方式';

  @override
  String get mcMapFlat => '平面';

  @override
  String get mcMapStaircaseStyle => '阶梯样式';

  @override
  String get mcMapCompact => '紧凑';

  @override
  String get mcMapAligned => '对齐';

  @override
  String get mcMapColourMatch => '颜色匹配';

  @override
  String get mcMapMatchBalanced => '均衡';

  @override
  String get mcMapMatchBest => '最佳';

  @override
  String get mcMapMatchFast => '快速';

  @override
  String get mcMapDitherStrength => '抖动强度';

  @override
  String get mcMapPaletteCheap => '最便宜';

  @override
  String get mcMapAdvanced => '高级';

  @override
  String get mcMapDownload => '下载';

  @override
  String get mcMapOtherFormats => '其他格式';

  @override
  String get mcMapDownloadPng => '地图图片（.png）';

  @override
  String get mcMapFlattened => '尺寸太大，无法做成阶梯，因此改为平面建造。';

  @override
  String get mcMapPanHint => '滚动缩放 · 拖动平移';

  @override
  String get mcMapMapsStat => '张地图';

  @override
  String get mcMapGuideTitle => '建造步骤';

  @override
  String mcMapGuideMaps(int count) {
    return '合成 $count 张空地图。';
  }

  @override
  String mcMapGuideZoom(int times, int size) {
    return '在制图台上把每张地图缩小 $times 次（地图加纸），让它覆盖 $size × $size 方块。';
  }

  @override
  String mcMapGuideArea(int size) {
    return '每张地图显示与世界地图网格对齐的固定 $size × $size 方块区域。在想放作品的地方打开一张新地图，就能看到它覆盖的范围。';
  }

  @override
  String get mcMapGuideFree => '自由尺寸不会与整张地图对齐。如果作品要正好填满地图，请选择“按地图”。';

  @override
  String get mcMapGuideNoobline => '先沿北边铺好圆石条，它决定第一行的明暗。';

  @override
  String get mcMapGuideBuild => '从北向南建造。在 Litematica 中载入原理图，让它的北边与圆石条对齐。';

  @override
  String get mcMapGuideStair => '这个建筑逐列起伏。用 3D 视图和图层滑块检查每个方块的高度。';

  @override
  String get mcMapGuideFlat => '所有方块都在同一层，任何平地都可以。';

  @override
  String get mcMapGuideDone => '手持地图站在区域内让它绘制完成，然后在制图台上用玻璃板锁定，使它不再改变。';

  @override
  String get mcMapNotImage => '该文件不是 luma 能读取的图片。';

  @override
  String mcMapCouldNotConvert(String error) {
    return '无法转换：$error';
  }

  @override
  String get mcMapChooseImage => '选择图片';

  @override
  String get mcMapChangeImage => '更换图片';

  @override
  String get mcMapAcross => '横向';

  @override
  String get mcMapDown => '纵向';

  @override
  String mcMapBlocksSize(int width, int height) {
    return '$width × $height 格';
  }

  @override
  String get mcMapDithering => '抖动';

  @override
  String mcMapBlocksToUse(int count) {
    return '可用方块（$count）';
  }

  @override
  String get mcMapChooseTitle => '选择一张图片';

  @override
  String get mcMapChooseBody =>
      '任意 PNG 或 JPG。图片会被切成 128 格的地图，匹配到地图能显示的颜色，再变成可粘贴或逐块建造的原理图。';

  @override
  String get mcMapSavePng => '保存 PNG';

  @override
  String get mcMapTallest => '最高的一列';

  @override
  String get mcRoofGable => '人字顶';

  @override
  String get mcRoofSteepGable => '陡人字顶';

  @override
  String get mcRoofGentleGable => '缓人字顶（台阶）';

  @override
  String get mcRoofGambrel => '复折顶（谷仓）';

  @override
  String get mcRoofHip => '四坡顶';

  @override
  String get mcRoofGentleHip => '缓四坡顶（台阶）';

  @override
  String get mcRoofMansard => '孟莎顶';

  @override
  String get mcRoofShed => '单坡顶';

  @override
  String get mcRoofAFrame => 'A 字形';

  @override
  String get mcRoofFootprint => '占地';

  @override
  String get mcRoofWidthX => '宽度（X）';

  @override
  String get mcRoofDepthZ => '深度（Z）';

  @override
  String get mcRoofOverhang => '出檐';

  @override
  String get mcRoofSizeNote => '宽度和深度是墙体外沿尺寸；出檐会加在每一边。';

  @override
  String get mcRoofRoof => '屋顶';

  @override
  String get mcRoofRidge => '屋脊盖';

  @override
  String get mcRoofRidgeDetail => '沿屋脊铺台阶';

  @override
  String get mcRoofFillGables => '填充山墙';

  @override
  String get mcRoofStairs => '楼梯';

  @override
  String get mcRoofSlabs => '台阶';

  @override
  String get mcSkinPencil => '铅笔';

  @override
  String get mcSkinEraser => '橡皮擦';

  @override
  String get mcSkinFill => '填充';

  @override
  String get mcSkinPicker => '取色';

  @override
  String get mcSkinNotSkin => '该 PNG 不是 64×64 或 64×32 的皮肤。';

  @override
  String get mcSkinLoadTitle => '加载玩家皮肤';

  @override
  String get mcSkinLoadBody => '通过 Mojang 公共档案服务查找该用户名并下载其当前皮肤。';

  @override
  String get mcSkinUsername => '用户名';

  @override
  String get mcSkinLoad => '加载';

  @override
  String get mcSkinUnsupported => '该皮肤的格式 luma 无法编辑。';

  @override
  String mcSkinLoadError(String error) {
    return '无法加载该皮肤（$error）。';
  }

  @override
  String get mcSkinUndo => '撤销';

  @override
  String get mcSkinRedo => '重做';

  @override
  String get mcSkinPaintOuter => '绘制外层';

  @override
  String get mcSkinShowOuter => '显示外层';

  @override
  String get mcSkinSlim => '纤细手臂';

  @override
  String get mcSkinColour => '颜色';

  @override
  String get mcSkinRecent => '最近使用';

  @override
  String get mcSkinLightness => '亮度';

  @override
  String get mcSkinModel => '3D 模型';

  @override
  String get mcSkinResetView => '重置视角';

  @override
  String get mcSkinTurn => '旋转';

  @override
  String get mcSkinTexture => '贴图';

  @override
  String get mcSkinOpenPng => '打开 PNG';

  @override
  String get mcSkinFromUser => '通过用户名';

  @override
  String get mcSkinHelp =>
      '按住鼠标右键拖动（或使用“旋转”滑块）来转动模型；左键绘制。“绘制外层”会在帽子、外套、袖子和裤子那一层上绘制，而不是基础层。';

  @override
  String mcVersionAndNewer(String version) {
    return '$version 及更新版本';
  }

  @override
  String get mcSaveDatapack => '保存为数据包';

  @override
  String get mcSaveDatapackShort => '保存数据包';

  @override
  String get mcSendTo => '发送给';

  @override
  String get mcShowTo => '显示给';

  @override
  String get mcAdd => '添加';

  @override
  String get mcRemove => '移除';

  @override
  String get mcFlatStart => '从预设开始';

  @override
  String get mcFlatLayers => '图层（从上到下）';

  @override
  String mcFlatTotal(int count) {
    return '$count 格';
  }

  @override
  String get mcFlatRemoveLayer => '移除图层';

  @override
  String get mcFlatAddLayer => '在顶部添加图层';

  @override
  String get mcFlatWorld => '世界';

  @override
  String get mcFlatBiome => '生物群系';

  @override
  String get mcFlatDecorations => '装饰（树木、草……）';

  @override
  String get mcFlatLakes => '湖泊';

  @override
  String get mcFlatStructures => '结构';

  @override
  String get mcFlatCrossSection => '剖面';

  @override
  String get mcFlatPresetString => '预设字符串';

  @override
  String get mcFlatPresetNote => '创建世界 → 世界类型：超平坦 → 自定义 → 预设，然后把它粘贴到输入框中。';

  @override
  String get mcFlatServerNote => '仅在服务器创建新世界时读取。';

  @override
  String get mcFlatPresetName => '数据包预设名称';

  @override
  String get mcFlatDatapackNote =>
      '保存会生成一个数据包压缩包，把它作为世界类型添加到“创建世界”界面（通过“数据包”拖入）。';

  @override
  String mcFlatDatapackDesc(String name) {
    return '用 luma 制作的超平坦预设“$name”';
  }

  @override
  String get mcWorldNormalTerrain => '普通';

  @override
  String get mcWorldAmplified => '放大化';

  @override
  String get mcWorldLargeBiomes => '巨型生物群系';

  @override
  String get mcWorldEveryBiome => '全部生物群系';

  @override
  String get mcWorldOneBiome => '单一生物群系';

  @override
  String get mcWorldCheckerboard => '棋盘格';

  @override
  String get mcWorldHeightStandard => '标准（Y −64 到 319）';

  @override
  String get mcWorldHeightTall => '加高（Y −64 到 447）';

  @override
  String get mcWorldHeightDeep => '加深（Y −128 到 319）';

  @override
  String get mcWorldHeightShort => '矮（Y 0 到 255）';

  @override
  String mcWorldDatapackDesc(String name) {
    return '用 luma 制作的自定义世界“$name”';
  }

  @override
  String get mcWorldPreset => '预设';

  @override
  String get mcWorldTerrain => '地形';

  @override
  String get mcWorldSeaLevel => '海平面';

  @override
  String get mcWorldBuildHeight => '建筑高度';

  @override
  String get mcWorldTerrainBlock => '地形方块';

  @override
  String get mcWorldFluid => '海洋与湖泊的流体';

  @override
  String get mcWorldAnimals => '生成世界时的动物';

  @override
  String get mcWorldBiomes => '生物群系';

  @override
  String get mcWorldSquare => '方格大小';

  @override
  String mcWorldSquareBlocks(int count) {
    return '$count 格';
  }

  @override
  String get mcWorldUsing => '使用方法';

  @override
  String mcWorldUsingBody(String name, String version) {
    return '单人：创建世界 → 数据包，拖入压缩包，然后在世界类型中选择“luma:$name”。服务器：在世界生成前把压缩包放进 world/datapacks，并在 server.properties 中设置 level-type=luma\\:$name。为 Minecraft $version 制作；地形和噪声路由指向游戏自带的密度函数，所以只有你在这里改动的部分与原版不同。';
  }

  @override
  String get mcColorTry => '试一试';

  @override
  String get mcColorHelp =>
      '输入 & 代码，或用 &#RRGGBB 表示十六进制颜色（需要服务器有聊天插件；原版聊天只认识 16 种颜色）。';

  @override
  String get mcColorSection => '分节符（§）——告示牌、书、MOTD';

  @override
  String get mcColorAmpersand => '& 代码——插件';

  @override
  String get mcColorMiniMessage => 'MiniMessage——Paper / Adventure';

  @override
  String get mcColorJson => 'JSON 文本组件——tellraw、标题';

  @override
  String get mcColorCodes => '颜色代码';

  @override
  String get mcColorName => '名称';

  @override
  String get mcColorCode => '代码';

  @override
  String get mcColorSectionCol => '分节符';

  @override
  String get mcColorHex => '十六进制';

  @override
  String get mcColorFormatting => '格式代码';

  @override
  String get mcColorObfuscatedDetail => '乱码——不断变化';

  @override
  String get mcColorReset => '重置——恢复为普通白色';

  @override
  String get mcColorOrderNote => '颜色代码会清除它前面的格式，所以先写颜色：&c&l，而不是 &l&c。';

  @override
  String mcColorCopied(String code) {
    return '已复制 $code';
  }

  @override
  String get mcTitleTitle => '标题';

  @override
  String get mcTitleSubtitle => '副标题';

  @override
  String get mcTitleActionbar => '动作栏';

  @override
  String get mcTitleTiming => '时间';

  @override
  String get mcTitleFadeIn => '淡入';

  @override
  String get mcTitleStay => '停留';

  @override
  String get mcTitleFadeOut => '淡出';

  @override
  String mcTitleTicks(int ticks, String seconds) {
    return '$ticks 刻 · $seconds 秒';
  }

  @override
  String get mcTitlePlay => '播放预览';

  @override
  String get mcTitleOrder => '请按此顺序执行：时间和副标题会保留到标题发送时。';

  @override
  String get mcTellMessage => '消息';

  @override
  String get mcTellHoverHelp => '把鼠标悬停在预览中的某部分上即可看到悬停文本。';

  @override
  String get mcTellPretty => '格式化 JSON';

  @override
  String get mcTellComponent => '文本组件';

  @override
  String get mcTellNote =>
      '使用 26.x 的组件字段名（click_event、hover_event），1.21.5 及更新版本需要这种写法。';

  @override
  String get mcMotdLines => '行';

  @override
  String get mcMotdTooLong => '超过约 45 个字符的行会在服务器列表中被截断。';

  @override
  String get mcMotdServerName => '列表中的服务器名称';

  @override
  String get mcMotdPlayers => '玩家';

  @override
  String get mcMotdOf => '/';

  @override
  String get mcMotdEscapeNote => '§ 以及所有非 ASCII 字符在这里都必须写成 \\u 转义。';

  @override
  String get mcMotdRaw => '带 § 代码的原始文本（Bukkit、Paper、BungeeCord 配置）';

  @override
  String get mcMotdMiniMessage => 'MiniMessage（Velocity、Paper 插件）';

  @override
  String get mcLootTable => '战利品表';

  @override
  String get mcLootVersion => '游戏版本';

  @override
  String get mcLootUsedFor => '用途';

  @override
  String get mcLootPath => '数据包内路径';

  @override
  String mcLootPool(int number) {
    return '随机池 $number';
  }

  @override
  String get mcLootRemovePool => '移除随机池';

  @override
  String get mcLootAddPool => '添加随机池';

  @override
  String get mcLootDatapackDesc => '用 luma 制作的战利品表';

  @override
  String mcLootUse(String give, String setblock) {
    return '用 $give 使用，或让箱子指向它：$setblock';
  }

  @override
  String get mcLootRolls => '抽取次数';

  @override
  String get mcLootTo => '到';

  @override
  String get mcLootPlayerKill => '仅在被玩家击杀时';

  @override
  String get mcLootAddEntry => '添加条目';

  @override
  String get mcLootNothing => '无（空抽取）';

  @override
  String get mcLootRemoveEntry => '移除条目';

  @override
  String get mcLootWeight => '权重';

  @override
  String get mcLootCount => '数量';

  @override
  String get mcLootEmpty => '空';

  @override
  String get mcLootRandomEnchant => '随机附魔';

  @override
  String get mcLootEnchantLevels => '按等级附魔';

  @override
  String get mcLootLooting => '抢夺加成';

  @override
  String get mcLootSmelt => '着火时熔炼';

  @override
  String get mcLootDecay => '爆炸损耗';

  @override
  String get mcLootLevels => '等级';

  @override
  String get mcLootCustomName => '自定义名称（可选）';

  @override
  String get mcLootChance => '掉落概率';

  @override
  String get mcPotItem => '物品';

  @override
  String get mcPotCustomName => '自定义名称';

  @override
  String get mcPotCustomColour => '自定义颜色';

  @override
  String get mcPotEffects => '效果';

  @override
  String get mcPotRemoveEffect => '移除效果';

  @override
  String get mcPotDuration => '持续时间';

  @override
  String get mcPotInfinite => '无限';

  @override
  String get mcPotParticles => '粒子';

  @override
  String get mcPotIcon => '图标';

  @override
  String get mcPotAmbient => '环境';

  @override
  String get mcPotNoEffects => '没有效果——它会是一瓶有颜色的水。';

  @override
  String get mcPotDurationNote => '提示中的时长是饮用药水的；滞留药水云持续四分之一，药箭持续八分之一。';

  @override
  String get mcCmdItem => '物品';

  @override
  String get mcCmdCount => '数量';

  @override
  String get mcCmdCustomName => '自定义名称';

  @override
  String get mcCmdEnchantments => '附魔';

  @override
  String get mcCmdAddEnchantment => '添加附魔';

  @override
  String get mcCmdLore => '描述行';

  @override
  String get mcCmdRemoveLine => '移除此行';

  @override
  String get mcCmdAddLore => '添加描述行';

  @override
  String get mcCmdUnbreakable => '无法破坏';

  @override
  String get mcCmdGlint => '始终附魔光效';

  @override
  String get mcCmdEntity => '实体';

  @override
  String get mcCmdPosition => '位置';

  @override
  String get mcCmdName => '名称';

  @override
  String get mcCmdOptional => '可选';

  @override
  String get mcCmdNameVisible => '名称始终可见';

  @override
  String get mcCmdNoAi => '无 AI';

  @override
  String get mcCmdSilent => '静音';

  @override
  String get mcCmdInvulnerable => '无敌';

  @override
  String get mcCmdGlowing => '发光';

  @override
  String get mcCmdPersistent => '永不消失';

  @override
  String get mcCmdNoGravity => '无重力';

  @override
  String get mcCmdBaby => '幼年（僵尸）';

  @override
  String get mcCmdClear => '清除';

  @override
  String get mcCmdGive => '给予';

  @override
  String get mcCmdEffect => '效果';

  @override
  String get mcCmdLevel => '等级';

  @override
  String get mcCmdSeconds => '秒';

  @override
  String get mcCmdHideParticles => '隐藏粒子';

  @override
  String get mcCmdYaw => '朝向（偏航）';

  @override
  String get mcCmdPitch => '朝向（俯仰）';

  @override
  String get mcCmdYawHint => '可选，例如 90';

  @override
  String get mcCmdPitchHint => '可选，例如 0';

  @override
  String get mcCmdCoordsHelp => '用 ~ 表示相对坐标，用 ^ 表示局部坐标。';

  @override
  String get mcCmdOneBlock => '单个方块';

  @override
  String get mcCmdArea => '区域';

  @override
  String get mcCmdBlock => '方块';

  @override
  String get mcCmdAt => '位置';

  @override
  String get mcCmdFrom => '从';

  @override
  String get mcCmdTo => '到';

  @override
  String get mcCmdFillLimit => '每条 /fill 命令最多 32768 个方块。';

  @override
  String get mcCmdRule => '规则';

  @override
  String get mcCmdValue => '值';

  @override
  String get mcCmdNumber => '数字';

  @override
  String get mcCmdRuleNote => '26.x 的游戏规则使用 snake_case 形式的 ID。';

  @override
  String get mcCmdSet => '设为';

  @override
  String get mcCmdAddXp => '增加';

  @override
  String get mcCmdLevels => '等级';

  @override
  String get mcCmdPoints => '点数';

  @override
  String get mcCmdAmount => '数量';

  @override
  String mcCmdXpNote(int points, int level) {
    return '从零升到 $level 级需要 $points 点经验。';
  }

  @override
  String get mcCmdTime => '时间';

  @override
  String get mcCmdWeather => '天气';

  @override
  String get mcCmdWeatherLasts => '天气持续';

  @override
  String get mcCmdRandom => '随机';

  @override
  String get mcCmdTarget => '目标';

  @override
  String get mcCmdPlayerName => '或玩家名';

  @override
  String mcCmdLength(int length) {
    return '超过 256 个字符的命令需要用命令方块——聊天栏会截断。当前命令有 $length 个字符。';
  }

  @override
  String get mcAdvObtain => '拥有物品';

  @override
  String get mcAdvEat => '吃或喝';

  @override
  String get mcAdvPlace => '放置方块';

  @override
  String get mcAdvKill => '击杀生物';

  @override
  String get mcAdvTravel => '进入维度';

  @override
  String get mcAdvCraft => '合成配方';

  @override
  String get mcAdvManual => '仅通过命令';

  @override
  String get mcAdvAdvancement => '进度';

  @override
  String get mcAdvFileName => '文件名';

  @override
  String get mcAdvTitle => '标题';

  @override
  String get mcAdvDescription => '描述';

  @override
  String get mcAdvIcon => '图标';

  @override
  String get mcAdvFrame => '边框';

  @override
  String get mcAdvRoot => '新标签页的根';

  @override
  String get mcAdvBackground => '背景贴图';

  @override
  String get mcAdvParent => '父进度';

  @override
  String get mcAdvToast => '显示弹窗提示';

  @override
  String get mcAdvChat => '在聊天中公告';

  @override
  String get mcAdvHidden => '达成前隐藏';

  @override
  String get mcAdvCriteria => '条件';

  @override
  String get mcAdvAnyOne => '任意一个';

  @override
  String get mcAdvAllOf => '全部';

  @override
  String get mcAdvRewards => '奖励';

  @override
  String get mcAdvXp => '经验值';

  @override
  String get mcAdvRecipeHint => '解锁配方（ID，可选）';

  @override
  String get mcAdvLootHint => '给予战利品表（ID，可选）';

  @override
  String get mcAdvFunctionHint => '运行函数（ID，可选）';

  @override
  String get mcAdvChallenge => '挑战完成！';

  @override
  String get mcAdvGoal => '目标达成！';

  @override
  String get mcAdvMade => '达成进度！';

  @override
  String get mcAdvDatapackDesc => '用 luma 制作的进度';

  @override
  String mcAdvGrant(String command) {
    return '用 $command 授予或测试。';
  }

  @override
  String mcAssetReadError(String source, String error) {
    return '无法读取 $source：$error';
  }

  @override
  String get mcAssetAsking => '正在向 Mojang 查询最新版本……';

  @override
  String mcAssetDownloadFailed(String error) {
    return '下载失败：$error';
  }

  @override
  String get mcAssetNoCopy => '未找到 Minecraft';

  @override
  String mcAssetNoCopyBody(int megabytes) {
    return 'luma 不附带任何游戏素材。请指定一个客户端 jar 或资源包，或让它从 Mojang 公共服务器下载原版客户端（约 $megabytes MB，保存在本设备上，并与 Minecraft 启动器插件共享）。';
  }

  @override
  String get mcAssetChooseJar => '选择 jar 或资源包';

  @override
  String get mcAssetDownload => '从 Mojang 下载';

  @override
  String get mcAssetOtherFile => '其他文件';

  @override
  String mcAssetSounds(int count) {
    return '音效（$count）';
  }

  @override
  String mcAssetImages(int count) {
    return '图片（$count）';
  }

  @override
  String get mcAssetSearch => '搜索所有素材';

  @override
  String get mcAssetFirst600 => '仅显示前 600 个——搜索以缩小范围。';

  @override
  String get mcAssetNoSounds => '此版本没有音效';

  @override
  String get mcAssetNoSoundsBody =>
      '音效来自启动器的素材库，只有在游戏至少启动过一次后才会存在。资源包或下载的 jar 只有图片。';

  @override
  String get mcAssetPlay => '播放';

  @override
  String get mcAssetCannotPlay => '此设备无法在这里播放 .ogg——请保存后用播放器打开。';

  @override
  String get mcAssetSaveOgg => '保存 .ogg';

  @override
  String get mcAssetNotice => '素材 © Mojang。它们从你自己的文件中读取，仅供参考，不属于 luma。';

  @override
  String get mcAssetClose => '关闭';

  @override
  String get mcAssetCopyId => '复制 ID';

  @override
  String get mcEnchGenDamage => '额外伤害';

  @override
  String get mcEnchGenProtection => '伤害保护';

  @override
  String get mcEnchGenAttribute => '属性加成';

  @override
  String get mcEnchGenMobEffect => '对目标施加效果';

  @override
  String get mcEnchGenIgnite => '点燃目标';

  @override
  String get mcEnchGenKnockback => '额外击退';

  @override
  String get mcEnchGenExperience => '更多生物经验';

  @override
  String get mcEnchGenPierce => '破甲';

  @override
  String get mcEnchGenTitle => '附魔';

  @override
  String get mcEnchGenName => '名称';

  @override
  String get mcEnchGenGoesOn => '可用于';

  @override
  String get mcEnchGenTable => '附魔台提供于';

  @override
  String get mcEnchGenSame => '同上';

  @override
  String get mcEnchGenExclusive => '不能与之共存';

  @override
  String get mcEnchGenAnything => '无限制';

  @override
  String mcEnchGenSetName(String set) {
    return '$set 类附魔';
  }

  @override
  String get mcEnchGenSlots => '生效栏位';

  @override
  String get mcEnchGenLevels => '等级与花费';

  @override
  String get mcEnchGenMaxLevel => '最高等级';

  @override
  String get mcEnchGenWeight => '稀有度权重（1 稀有 – 10 常见）';

  @override
  String get mcEnchGenAnvil => '铁砧花费';

  @override
  String get mcEnchGenMin => '最低附魔等级';

  @override
  String get mcEnchGenPerLevel => '……每级增加';

  @override
  String get mcEnchGenMax => '最高附魔等级';

  @override
  String get mcEnchGenEffects => '效果';

  @override
  String get mcEnchGenAddEffect => '添加效果';

  @override
  String get mcEnchGenNoEffects => '没有效果——能附魔，但不起作用。';

  @override
  String mcEnchGenDatapackDesc(String name) {
    return '用 luma 制作的附魔“$name”';
  }

  @override
  String mcEnchGenNote(String command) {
    return '数据包还会把它加入附魔台和随机战利品标签，让它在生存模式中出现。用 $command 试试。';
  }

  @override
  String get mcEnchGenUnitDamage => '伤害';

  @override
  String get mcEnchGenUnitProtection => '保护点数';

  @override
  String get mcEnchGenUnitSeconds => '秒';

  @override
  String get mcEnchGenUnitKnockback => '击退';

  @override
  String get mcEnchGenUnitPierce => '× 忽略 10% 护甲';

  @override
  String get mcEnchGenRemoveEffect => '移除效果';

  @override
  String get mcEnchGenOpAdd => '加';

  @override
  String get mcEnchGenOpBase => '× 基础值';

  @override
  String get mcEnchGenOpTotal => '× 总值';

  @override
  String get mcEnchGenEffectLevel => '效果等级';

  @override
  String mcEnchGenAtLevel1(String unit) {
    return 'I 级时（$unit）';
  }

  @override
  String get mcEnchGenEachLevel => '之后每级';

  @override
  String get mcEnchGenDirect => '仅直接命中';

  @override
  String get mcEnchGenDirectDetail => '不包括荆棘或弹射物';

  @override
  String get mcRecShaped => '有序合成';

  @override
  String get mcRecShapeless => '无序合成';

  @override
  String get mcRecFurnace => '熔炉';

  @override
  String get mcRecBlast => '高炉';

  @override
  String get mcRecSmoker => '烟熏炉';

  @override
  String get mcRecCampfire => '营火';

  @override
  String get mcRecStonecutter => '切石机';

  @override
  String get mcRecSmithing => '锻造台';

  @override
  String mcRecEmptySlot(String item) {
    return '空——点击放入 $item';
  }

  @override
  String mcRecFilledSlot(String item) {
    return '$item——再次点击或右键清除';
  }

  @override
  String get mcRecIdOrTag => '物品 ID 或 #标签';

  @override
  String get mcRecId => '物品 ID';

  @override
  String get mcRecStation => '工作站';

  @override
  String get mcRecIngredients => '材料';

  @override
  String get mcRecBrush => '画笔——点击格子放置';

  @override
  String get mcRecClear => '清空网格';

  @override
  String get mcRecFill => '填满网格';

  @override
  String get mcRecTemplate => '模板';

  @override
  String get mcRecBase => '基础物品';

  @override
  String get mcRecAddition => '附加材料';

  @override
  String get mcRecInput => '输入';

  @override
  String get mcRecXp => '经验';

  @override
  String get mcRecTime => '烹饪时间';

  @override
  String get mcRecResult => '产物';

  @override
  String get mcRecTab => '配方书分类';

  @override
  String get mcRecGroup => '分组（可选——合并配方书条目）';

  @override
  String get mcRecDatapackDesc => '用 luma 制作的配方';

  @override
  String mcRecNote(String command) {
    return '材料可以是物品 ID 或物品标签（#minecraft:planks）。自定义配方立即可用；要在配方书中显示，请运行 $command。';
  }

  @override
  String get pluginNameTeamClipboard => '团队剪贴板';

  @override
  String get serverGateTeamClipboardTitle => '团队剪贴板需要已批准的账户';

  @override
  String get serverGateTeamClipboardDescription =>
      '看板保存在 luma 服务器上。请先登录已批准的账户，之后管理员才能把你加入团队。';

  @override
  String teamClipboardSubtitle(int open, int finished) {
    return '$open 项待办 · $finished 项已完成';
  }

  @override
  String get teamClipboardRoleLead => '负责人';

  @override
  String get teamClipboardRoleMember => '成员';

  @override
  String get teamClipboardNewEntry => '新建条目';

  @override
  String get teamClipboardSearchHint => '搜索标题、说明和文件';

  @override
  String get teamClipboardFilterBugs => 'Bug';

  @override
  String get teamClipboardFilterSuggestions => '建议';

  @override
  String get teamClipboardFilterModels => '模型';

  @override
  String get teamClipboardKindBug => 'Bug';

  @override
  String get teamClipboardKindSuggestion => '建议';

  @override
  String get teamClipboardKindModel => '模型';

  @override
  String get teamClipboardStageIdea => '想法';

  @override
  String get teamClipboardStageOpen => '待处理';

  @override
  String get teamClipboardStageClaimed => '已认领';

  @override
  String get teamClipboardStageDone => '完成';

  @override
  String get teamClipboardStageAdded => '已添加';

  @override
  String get teamClipboardStageFixed => '已修复';

  @override
  String get teamClipboardClosed => '已关闭';

  @override
  String teamClipboardClaimedBy(String name) {
    return '$name 已认领';
  }

  @override
  String teamClipboardByAuthor(String name) {
    return '来自 $name';
  }

  @override
  String get teamClipboardYou => '你';

  @override
  String get teamClipboardFormerMember => '前成员';

  @override
  String get teamClipboardSectionToDo => '待办';

  @override
  String get teamClipboardSectionFinished => '已完成';

  @override
  String get teamClipboardEmptyTitle => '看板是空的';

  @override
  String get teamClipboardEmptySubtitle => '添加第一个 bug、建议或模型，让团队知道接下来做什么。';

  @override
  String get teamClipboardSelectHint => '选择一个条目，查看说明、文件和讨论';

  @override
  String get teamClipboardErrorTitle => '无法连接到看板';

  @override
  String get teamClipboardRefresh => '刷新';

  @override
  String get teamClipboardNews => '有新动态';

  @override
  String get teamClipboardGateTitle => '等待加入团队';

  @override
  String teamClipboardGateBody(String email) {
    return '团队剪贴板仅限受邀使用。请让管理员在管理面板中添加 $email，然后再检查一次。';
  }

  @override
  String get teamClipboardGateBodyNoEmail =>
      '团队剪贴板仅限受邀使用。请让管理员在管理面板中添加你的 luma 账户，然后再检查一次。';

  @override
  String get teamClipboardGateCheckAgain => '再次检查';

  @override
  String get teamClipboardBrief => '说明';

  @override
  String get teamClipboardNoBrief => '还没有说明。';

  @override
  String get teamClipboardFiles => '文件';

  @override
  String get teamClipboardNoFiles => '还没有文件。在这里附上模型 .json、.png 贴图以及 .mcmeta。';

  @override
  String get teamClipboardAddFiles => '添加文件';

  @override
  String get teamClipboardDownloadAll => '全部下载';

  @override
  String get teamClipboardRemoveFile => '移除文件';

  @override
  String teamClipboardRemoveFileConfirm(String name) {
    return '从该条目中移除 $name？';
  }

  @override
  String teamClipboardFileBy(String size, String name) {
    return '$size · $name';
  }

  @override
  String teamClipboardFrames(int count) {
    return '$count 帧';
  }

  @override
  String teamClipboardSavedTo(String path) {
    return '已保存到 $path';
  }

  @override
  String teamClipboardSavedFiles(int count, String path) {
    return '已将 $count 个文件保存到 $path';
  }

  @override
  String get teamClipboardCouldNotLoad => '无法加载此文件。';

  @override
  String teamClipboardUploadFailed(String names) {
    return '无法附加：$names';
  }

  @override
  String teamClipboardFileTooLarge(String name) {
    return '$name 超过 10 MB。';
  }

  @override
  String teamClipboardFileWrongType(String name) {
    return '$name 不是 .png、.json、.mcmeta、.log 或 .txt 文件。';
  }

  @override
  String get teamClipboardChat => '讨论';

  @override
  String get teamClipboardTabOverview => '概览';

  @override
  String get teamClipboardViewer2d => '2D';

  @override
  String get teamClipboardViewer3d => '3D';

  @override
  String get teamClipboardViewerShowJson => '查看 JSON';

  @override
  String get teamClipboardViewerReset => '重置视角';

  @override
  String get teamClipboardViewerPick => '查看其他文件';

  @override
  String get teamClipboardViewerHint => '拖动旋转 · 滚动缩放 · 双击重置';

  @override
  String teamClipboardViewerMissing(String names) {
    return '缺少贴图：$names';
  }

  @override
  String get teamClipboardViewerNotModel => '此 .json 不是方块或物品模型。';

  @override
  String get teamClipboardViewerEmpty => '暂无可绘制内容。请附上此模型使用的贴图，或它所继承的父模型。';

  @override
  String get teamClipboardNoMessages => '还没有消息，开始讨论吧。';

  @override
  String get teamClipboardMessageHint => '输入消息…';

  @override
  String get teamClipboardSend => '发送';

  @override
  String get teamClipboardThreadClosed => '此讨论已关闭。';

  @override
  String get teamClipboardReopen => '重新打开';

  @override
  String get teamClipboardCloseThread => '关闭讨论';

  @override
  String get teamClipboardClaim => '认领';

  @override
  String get teamClipboardUnclaim => '取消认领';

  @override
  String get teamClipboardMarkDone => '标记为完成';

  @override
  String get teamClipboardMarkAdded => '标记为已添加';

  @override
  String get teamClipboardMarkFixed => '标记为已修复';

  @override
  String get teamClipboardLeadOnlyAdded => '只有团队负责人可以将其标记为已添加。';

  @override
  String get teamClipboardEditEntry => '编辑条目';

  @override
  String get teamClipboardChangeName => '你在看板上的名字';

  @override
  String get teamClipboardChangeNameBody => '团队会在每个条目、文件和消息上看到这个名字。留空则恢复使用邮箱名。';

  @override
  String get teamClipboardNameHint => '名字';

  @override
  String get teamClipboardMainThread => '主线程';

  @override
  String get teamClipboardEditorNoParent => '无，独立条目';

  @override
  String get teamClipboardNewSubEntry => '新建子条目';

  @override
  String get teamClipboardSubEntries => '子条目';

  @override
  String get teamClipboardAddSubEntry => '添加子条目';

  @override
  String get teamClipboardNoSubEntries => '把它拆分成更小的条目。每个条目都有自己的阶段、文件和聊天。';

  @override
  String teamClipboardPartOf(String title) {
    return '属于 $title';
  }

  @override
  String teamClipboardSubProgress(int done, int total) {
    return '已完成 $done/$total';
  }

  @override
  String get teamClipboardDeleteEntry => '删除条目';

  @override
  String get teamClipboardDeleteConfirmTitle => '删除此条目？';

  @override
  String get teamClipboardDeleteConfirmBody => '它的说明、文件和讨论将对整个团队删除。';

  @override
  String get teamClipboardEditorNewTitle => '新建条目';

  @override
  String get teamClipboardEditorTags => '标签';

  @override
  String get teamClipboardEditorKind => '类型';

  @override
  String get teamClipboardEditorTitleLabel => '标题';

  @override
  String get teamClipboardEditorTitleHint => '例如：红宝石矿石方块';

  @override
  String get teamClipboardEditorTitleRequired => '请填写标题。';

  @override
  String get teamClipboardEditorBriefLabel => '说明';

  @override
  String get teamClipboardEditorBriefHint => '用几行话描述你的想法：它是什么，应该是什么样子或有什么行为。';

  @override
  String get teamClipboardEditorFilesHint => '.png、.json 和 .mcmeta，每个最大 10 MB';

  @override
  String get teamClipboardCreate => '添加到看板';

  @override
  String teamClipboardServerError(int status) {
    return '服务器错误（$status）。';
  }

  @override
  String get teamClipboardMe => '你';

  @override
  String teamClipboardFileEmpty(String name) {
    return '$name 是空文件。';
  }

  @override
  String teamClipboardFileBadPng(String name) {
    return '$name 不是有效的 PNG 图片。';
  }

  @override
  String teamClipboardFileImageTooBig(String name, int width, int height) {
    return '$name 图片过大：贴图最大为 $width × $height 像素。';
  }

  @override
  String teamClipboardFileNotText(String name) {
    return '$name 不是 UTF-8 文本。';
  }

  @override
  String teamClipboardFileBadJson(String name, int line, int column) {
    return '$name 不是有效的 JSON（第 $line 行，第 $column 列）。';
  }

  @override
  String teamClipboardFileNotObject(String name) {
    return '$name 必须包含一个 JSON 对象。';
  }

  @override
  String teamClipboardFileTooDeep(String name, int depth) {
    return '$name 的嵌套层级超过 $depth 层。';
  }

  @override
  String get aiTestDeciderTitle => 'Decider 测试（内容审核）';

  @override
  String get aiDeciderIntro =>
      '决策模型回答一套高难度的审核题：虚构的平台规则，正确判断取决于日期、计算、计数以及哪条规则优先。每个点是一个模型最近一次运行——从左到右是 1,000 道题的成本，越高表示答对越多。';

  @override
  String get aiDeciderChartTitle => '成本与表现';

  @override
  String get aiDeciderCostAxis => '每 1,000 道题的成本（对数刻度）';

  @override
  String aiDeciderGuessing(String pct) {
    return '随机猜测 $pct%';
  }

  @override
  String get aiDeciderCeiling => '50% 上限';

  @override
  String get aiDeciderFree => '免费';

  @override
  String get aiDeciderRanking => '模型';

  @override
  String aiDeciderRight(String pct) {
    return '答对 $pct%';
  }

  @override
  String aiDeciderPerThousand(String cost) {
    return '每 1,000 道题 $cost';
  }

  @override
  String aiDeciderSuiteLine(String cases, String pct) {
    return '$cases 道题 · 随机猜测得 $pct%';
  }

  @override
  String get aiDeciderEmpty => '还没有测试过的模型';

  @override
  String get aiDeciderEmptyDetail => '决策模型跑完这套题后，结果会显示在这里。';

  @override
  String get aiDeciderDirect => '经由 Perplexity';

  @override
  String aiDeciderHidden(String old, String unfinished) {
    return '已略过：$old 个模型使用旧题库测试，$unfinished 个模型的运行未完成。请从管理后台重新运行。';
  }

  @override
  String get aiBenchmarkWhatDecider => 'Decider 结果';

  @override
  String get aiBenchmarkWhatTts => '文字转语音结果';

  @override
  String get aiBenchmarkWhatClip => '音频片段';

  @override
  String get aiTestTtsTitle => '文字转语音';

  @override
  String get aiTtsIntro => '语音模型朗读同样的四段文本：女声的火车站广播和一首诗，男声的同一首诗和一段演讲。点按模型即可收听。';

  @override
  String get aiTtsEmpty => '还没有测试过语音模型';

  @override
  String get aiTtsEmptyDetail => '语音模型读完这些文本后，结果会显示在这里。';

  @override
  String aiTtsHidden(String count) {
    return '未显示：$count 次朗读的是旧文本。';
  }

  @override
  String aiTtsModelLine(String cost, String time) {
    return '四段共 $cost · 生成用时 $time';
  }

  @override
  String aiTtsClipMeta(String cost, String time) {
    return '$cost · 生成用时 $time';
  }

  @override
  String aiTtsPlays(String length) {
    return '时长 $length';
  }

  @override
  String aiTtsVoice(String voice) {
    return '声音：$voice';
  }

  @override
  String get aiTtsDefaultVoice => '服务商默认声音';

  @override
  String get aiTtsClipFailed => '此模型未能朗读这段文本。';

  @override
  String get aiTtsPlay => '播放';

  @override
  String get aiTtsPause => '暂停';

  @override
  String get aiTtsShowText => '显示文本';

  @override
  String get aiTtsHideText => '隐藏文本';

  @override
  String get aiTtsWoman => '女声';

  @override
  String get aiTtsMan => '男声';

  @override
  String get aiTtsTestStation => '火车站广播';

  @override
  String get aiTtsTestPoemFemale => '诗歌朗读（女声）';

  @override
  String get aiTtsTestPoemMale => '诗歌朗读（男声）';

  @override
  String get aiTtsTestSpeechMale => '演讲（男声）';

  @override
  String get pluginNameCommandDashboard => '命令面板';

  @override
  String get cmdDashWindowsOnlyTitle => '命令面板仅限 Windows';

  @override
  String get cmdDashWindowsOnlySubtitle =>
      '它通过 cmd.exe 运行命令和 .bat 文件，因此目前只能在 Windows 上使用。';

  @override
  String cmdDashSummary(int count, int running) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个命令',
    );
    return '$_temp0 · $running 个运行中';
  }

  @override
  String get cmdDashAddCommand => '添加命令';

  @override
  String get cmdDashAddScript => '添加 .bat 文件';

  @override
  String get cmdDashEmptyTitle => '还没有命令';

  @override
  String get cmdDashEmptySubtitle => '添加一个命令或 .bat 文件，它就会变成一键运行的按钮。';

  @override
  String get cmdDashKindCommand => '命令';

  @override
  String get cmdDashKindScript => '脚本文件';

  @override
  String get cmdDashBadgeAdmin => '管理员';

  @override
  String get cmdDashBadgeHost => '主机';

  @override
  String get cmdDashBadgeWindow => '独立窗口';

  @override
  String get cmdDashStatusIdle => '尚未运行';

  @override
  String get cmdDashStatusStarting => '正在启动…';

  @override
  String get cmdDashStatusRunning => '运行中';

  @override
  String get cmdDashStatusStopped => '已停止';

  @override
  String get cmdDashStatusFinished => '已完成';

  @override
  String get cmdDashStatusFailedToStart => '无法启动';

  @override
  String cmdDashStatusFailed(int code) {
    return '失败（退出代码 $code）';
  }

  @override
  String get cmdDashRun => '运行';

  @override
  String get cmdDashStop => '停止';

  @override
  String cmdDashCopyName(String name) {
    return '$name（副本）';
  }

  @override
  String cmdDashDeleteTitle(String name) {
    return '删除“$name”？';
  }

  @override
  String get cmdDashDeleteBody => '该按钮会从面板中移除。磁盘上的脚本文件不受影响。';

  @override
  String get cmdDashCancel => '取消';

  @override
  String get cmdDashDelete => '删除';

  @override
  String get cmdDashSave => '保存';

  @override
  String get cmdDashMoreActions => '更多操作';

  @override
  String get cmdDashEdit => '编辑';

  @override
  String get cmdDashDuplicate => '复制';

  @override
  String cmdDashStartedAt(String time) {
    return '启动于 $time';
  }

  @override
  String get cmdDashAdminNote => '以管理员身份运行：Windows 每次都会请求授权，停止时还会再请求一次。';

  @override
  String get cmdDashOwnWindowOutput => '此命令在独立的控制台窗口中运行，输出会显示在那里。';

  @override
  String get cmdDashNoOutput => '还没有输出。';

  @override
  String get cmdDashOutput => '输出';

  @override
  String get cmdDashCopyOutput => '复制输出';

  @override
  String get cmdDashClearOutput => '清除输出';

  @override
  String get cmdDashConnection => '连接';

  @override
  String get cmdDashHostOffline => '未运行。按“运行”启动主机。';

  @override
  String get cmdDashWaitingForPort => '正在等待主机报告端口…';

  @override
  String get cmdDashAddress => '地址';

  @override
  String get cmdDashCopyAddress => '复制地址';

  @override
  String get cmdDashCopied => '已复制';

  @override
  String get cmdDashOpenInBrowser => '在浏览器中打开';

  @override
  String get cmdDashChecking => '正在检查连接…';

  @override
  String get cmdDashListening => '正在接受连接';

  @override
  String get cmdDashNotListening => '尚未接受连接';

  @override
  String cmdDashRojoServer(String version) {
    return 'Rojo $version';
  }

  @override
  String get cmdDashRojoStudioConnected => 'Roblox Studio 已连接';

  @override
  String get cmdDashRojoStudioNotConnected => 'Roblox Studio 未连接';

  @override
  String get cmdDashRojoStudioHint => '打开 Roblox Studio，在 Rojo 插件中点击 Connect。';

  @override
  String cmdDashClients(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已连接 $count 个客户端',
      zero: '没有已连接的客户端',
    );
    return '$_temp0';
  }

  @override
  String get cmdDashNoClients => '目前没有任何连接到此端口。';

  @override
  String get cmdDashEditorAddTitle => '新建命令';

  @override
  String get cmdDashEditorEditTitle => '编辑命令';

  @override
  String get cmdDashPresets => '快速开始';

  @override
  String get cmdDashFieldName => '名称';

  @override
  String get cmdDashFieldCommand => '命令行';

  @override
  String get cmdDashFieldCommandHint => '例如 rojo serve';

  @override
  String get cmdDashFieldScript => '脚本文件（.bat、.cmd、.ps1）';

  @override
  String get cmdDashBrowse => '浏览';

  @override
  String get cmdDashFieldWorkingDir => '运行目录（可选）';

  @override
  String get cmdDashFieldWorkingDirHelper => '除非另选目录，脚本文件会在其所在文件夹中运行。';

  @override
  String get cmdDashAdminToggle => '以管理员身份运行';

  @override
  String get cmdDashAdminToggleHelp => '每次运行时 Windows 都会显示授权提示。输出仍会被捕获。';

  @override
  String get cmdDashHostToggle => '保持运行（托管服务）';

  @override
  String get cmdDashHostToggleHelp => '适用于 rojo serve 等服务器：面板会显示地址和已连接的对象。';

  @override
  String get cmdDashFieldPort => '端口（可选）';

  @override
  String get cmdDashFieldPortHelper => '留空则从输出中读取。';

  @override
  String get cmdDashOwnWindowToggle => '在独立的控制台窗口中打开';

  @override
  String get cmdDashOwnWindowToggleHelp => '适用于需要输入的脚本。输出保留在该窗口中。';

  @override
  String get cmdDashIcon => '图标';

  @override
  String get cmdDashErrorName => '请为按钮命名。';

  @override
  String get cmdDashErrorCommand => '请输入要运行的命令。';

  @override
  String get cmdDashErrorScript => '请选择一个脚本文件。';

  @override
  String get cmdDashErrorPort => '请输入 1 到 65535 之间的端口。';

  @override
  String get mapMakerCityLayers => '图层';

  @override
  String get mapMakerCityProperties => '要素属性';

  @override
  String get mapMakerCityDigitizing => '绘制';

  @override
  String get mapMakerCityStraight => '直线';

  @override
  String get mapMakerCityCurved => '曲线';

  @override
  String get mapMakerCityCurveHint => '放置至少三个点。使用选择工具拖动顶点来调整曲线。';

  @override
  String get mapMakerCitySnap => '捕捉';

  @override
  String get mapMakerCitySnapGrid => '网格';

  @override
  String get mapMakerCitySnapVertices => '顶点';

  @override
  String get mapMakerCitySnapSegments => '线段';

  @override
  String get mapMakerCitySnapIntersections => '交点';

  @override
  String get mapMakerCitySnapTolerance => '容差';

  @override
  String mapMakerCitySnapStatus(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'grid': '网格捕捉',
      'vertex': '顶点捕捉',
      'segment': '线段捕捉',
      'intersection': '交点捕捉',
      'other': '自由光标',
    });
    return '$_temp0';
  }

  @override
  String get mapMakerCityAutoConnect => '临街地块';

  @override
  String get mapMakerCityAutoConnectHint => '将建筑沿本地道路对齐并添加出入口连接。';

  @override
  String get mapMakerCityParcels => '地块';

  @override
  String get mapMakerCityConnections => '出入口连接';

  @override
  String get mapMakerCityJunctions => '道路节点';

  @override
  String get mapMakerCityLocalPlan => '本地规划 · 米';

  @override
  String mapMakerCityCoordinates(String x, String y) {
    return 'X $x 米 · Y $y 米';
  }

  @override
  String mapMakerCityLength(String value) {
    return '长度：$value 米';
  }

  @override
  String mapMakerCityArea(String value) {
    return '面积：$value 平方米';
  }

  @override
  String get mapMakerCityConnected => '已连接道路';

  @override
  String get mapMakerCityDisconnected => '未连接道路';

  @override
  String get mapMakerCityNoSelection => '选择要素以查看几何形状和属性。';

  @override
  String get mapMakerCityInvalidPlacement => '此处没有可通达的空间。请先绘制街道、沿道路移动，或关闭临街地块。';

  @override
  String get mapMakerCityRoadClass => '道路类型';

  @override
  String get mapMakerCityGeometry => '几何形状';

  @override
  String mapMakerCityConnectedCount(int connected, int total) {
    return '道路连接：$connected/$total 栋建筑';
  }

  @override
  String get mapMakerCityInfiniteCanvas => '无限画布';

  @override
  String get mapMakerCityDuplicate => '复制';

  @override
  String get mapMakerCityFitSelection => '适应所选要素';

  @override
  String get mapMakerCityOrigin => '返回原点';

  @override
  String get mapMakerCityMeasure => '测量距离';

  @override
  String get mapMakerCityMeasureHint => '点击两点测量距离，按 Esc 清除测量。';

  @override
  String mapMakerCityMeasuredDistance(String value) {
    return '$value 米';
  }

  @override
  String get mapMakerCityShortcuts => '键盘快捷键';

  @override
  String get mapMakerCityNavigationHint => '滚动缩放 · 空格键或鼠标中键 + 拖动平移 · F 适应全部';

  @override
  String get mapMakerCityLabels => '标签';

  @override
  String get mapMakerCityOverview => '规划概览';

  @override
  String get mapMakerCityRoadLength => '道路网络';

  @override
  String get mapMakerCityDevelopedArea => '建筑占地面积';

  @override
  String get mapMakerCityGreenSpace => '公园面积';

  @override
  String get mapMakerCityInfiniteHint => '城市没有边界，向任意方向平移即可继续建设。';

  @override
  String get mapMakerCityStartRoad => '绘制第一条道路';

  @override
  String get mapMakerCityFootprint => '占地面积';

  @override
  String mapMakerCityDimensions(String width, String height) {
    return '$width × $height 米';
  }

  @override
  String get mapMakerCityDuplicateFailed => '附近没有空间可放置副本，请腾出空间或关闭道路临街设置。';

  @override
  String get mapMakerCitySelection => '所选要素';

  @override
  String get mapMakerCityNavigator => '规划导航器';

  @override
  String get mealChefTitle => '餐食大厨';

  @override
  String get mealChefOpen => '用 AI 规划一餐';

  @override
  String get mealChefSubtitle => 'Nebula 为你挑选一餐并告诉你该买什么';

  @override
  String get mealChefPaidOnly => 'Orbit 和 Nova 套餐包含';

  @override
  String get mealChefUsageNote => 'Nebula · 使用你每周的 Luma AI 额度';

  @override
  String get mealChefGateTitle => '餐食大厨是付费功能';

  @override
  String get mealChefGateSubtitle =>
      '升级到 Orbit 或 Nova，Nebula 就会为你规划餐食和购物清单。这会使用你每周的 Luma AI 额度。';

  @override
  String mealChefUpgradeTo(String plan) {
    return '升级到 $plan';
  }

  @override
  String get mealChefSignInTitle => '登录以使用餐食大厨';

  @override
  String get mealChefSignInSubtitle =>
      '大厨运行在 luma 服务器上。请在“设置 → 同步与账户”中使用已批准的账户登录。';

  @override
  String get mealChefGreeting =>
      '你好！我是你的餐食大厨。我会规划一餐，并告诉你具体要买什么。首先：用餐的人中有人有过敏或不耐受吗？';

  @override
  String get mealChefAskPeople => '有几个人用餐？';

  @override
  String get mealChefAskDeals => '要我主要使用目前正在打折的商品吗？';

  @override
  String get mealChefAskStores => '你在哪些超市购物？可选择一个或多个。';

  @override
  String get mealChefAskNotes => '还有什么需要我知道的吗？饮食、菜系、有多少时间、预算、没有烤箱……';

  @override
  String get mealChefNoAllergies => '没有过敏';

  @override
  String get mealChefNoNotes => '没有了';

  @override
  String get mealChefYesDeals => '好，用打折商品';

  @override
  String get mealChefNoDeals => '不用，无所谓';

  @override
  String get mealChefContinue => '继续';

  @override
  String get mealChefPeopleInvalid => '请输入 1 到 20 之间的数字。';

  @override
  String get mealChefInputHint => '输入你的回答……';

  @override
  String get mealChefFeedbackHint => '提出修改，例如不要鱼或更快一点……';

  @override
  String get mealChefSend => '发送';

  @override
  String get mealChefFindingDeals => '正在查看本周折扣……';

  @override
  String get mealChefCooking => '正在构思一餐……';

  @override
  String get mealChefIngredients => '食材';

  @override
  String get mealChefSteps => '步骤';

  @override
  String get mealChefOnSale => '打折';

  @override
  String get mealChefPantry => '常备';

  @override
  String get mealChefAskGroceries => '要我把这些食材加入“购物清单”中的一个清单吗？';

  @override
  String get mealChefMakeList => '生成购物清单';

  @override
  String get mealChefNoList => '不用了，谢谢';

  @override
  String get mealChefBuildingList => '正在查找商品……';

  @override
  String mealChefListCreated(int count, String name) {
    return '已将 $count 件商品加入“购物清单”中的清单“$name”。';
  }

  @override
  String mealChefListMissing(String items) {
    return '在你选择的商店中没有找到：$items。请自行添加。';
  }

  @override
  String get mealChefListFailed => '在商品数据库中找不到这些商品，因此没有创建清单。';

  @override
  String get mealChefListInstallHint => '从插件商店安装“购物清单”即可打开它。';

  @override
  String get mealChefAddToPlanner => '加入计划';

  @override
  String get mealChefSaveRecipe => '保存食谱';

  @override
  String get mealChefSaved => '已保存到你的食谱。';

  @override
  String mealChefPlanned(String date) {
    return '已加入你 $date 的计划。';
  }

  @override
  String get mealChefAnother => '换一道菜';

  @override
  String get mealChefAnotherFeedback => '请换一道完全不同的菜。';

  @override
  String get mealChefAfterMeal => '想要修改吗？告诉我要调整什么就行。';

  @override
  String get mealChefStartOver => '重新开始';

  @override
  String get mealChefRetry => '重试';

  @override
  String get mealChefSignInError => '请使用已批准的账户登录以使用餐食大厨。';

  @override
  String get mealChefUnreachable => '无法连接到大厨。请检查网络连接后重试。';

  @override
  String recipePlannedCount(int planned, int total) {
    return '已计划 $planned/$total 天';
  }

  @override
  String recipeMealsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 餐',
    );
    return '$_temp0';
  }

  @override
  String get recipePlanDayWithAi => '用 AI 规划这一天';

  @override
  String get mealChefIntroTitle => '今天吃什么？';

  @override
  String get mealChefIntroBody => '回答几个简单的问题——这部分免费。只有生成餐食才会消耗你的 AI 额度。';

  @override
  String mealChefStepOf(int current, int total) {
    return '第 $current 步，共 $total 步';
  }

  @override
  String get mealChefStepAllergies => '过敏';

  @override
  String get mealChefStepPeople => '人数';

  @override
  String get mealChefStepDeals => '优惠';

  @override
  String get mealChefStepStores => '超市';

  @override
  String get mealChefStepNotes => '备注';

  @override
  String get mealChefStepMeal => '你的餐食';

  @override
  String get mealChefPickAbove => '请在上方选择一个选项';

  @override
  String get pluginNameWiki => 'Wiki';

  @override
  String get wikiForward => '前进';

  @override
  String get wikiHome => 'Wiki 首页';

  @override
  String get wikiOfflineCopy => '离线副本';

  @override
  String wikiOfflineCopyFrom(String date, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个页面',
    );
    return '$date 的离线副本 · $_temp0';
  }

  @override
  String get wikiOpenLive => '在线上网站打开此页面';

  @override
  String get wikiStartFailed => '离线 Wiki 无法启动';

  @override
  String get wikiNotBundledTitle => '此版本未包含离线 Wiki';

  @override
  String get wikiNotBundledSubtitle => '此版本的 luma 构建时未包含 Wiki 副本。更新 luma 即可获取。';

  @override
  String get wikiLinuxTitle => '打开离线 Wiki';

  @override
  String get wikiLinuxSubtitle =>
      'luma 在 Linux 上还没有内置网页视图，因此离线副本会在浏览器中打开。只要此页面保持打开，它就能继续使用。';

  @override
  String get wikiLinuxOpen => '在浏览器中打开';

  @override
  String get pluginNameModelViewer => '模型查看器';

  @override
  String get modelViewerConnectGithub => '连接 GitHub';

  @override
  String get modelViewerChangeGithub => '更改 GitHub 连接';

  @override
  String get modelViewerSignOut => '断开 GitHub 连接';

  @override
  String get modelViewerGithubRepository => 'GitHub 仓库';

  @override
  String get modelViewerRef => '分支、标签或提交';

  @override
  String get modelViewerDefaultBranch => '默认分支';

  @override
  String get modelViewerLoadRepository => '加载模型';

  @override
  String get modelViewerRecent => '最近的仓库';

  @override
  String get modelViewerForgetRecent => '从最近中移除';

  @override
  String get modelViewerEmptyTitle => '打开 GitHub 仓库';

  @override
  String get modelViewerEmptyDescription =>
      '粘贴仓库网址即可浏览其中的 GLB、glTF、FBX、OBJ、STL 和 PLY 文件。连接 GitHub 可访问私有仓库。';

  @override
  String modelViewerModelCount(int count) {
    return '$count 个模型';
  }

  @override
  String get modelViewerNoModels => '此引用中没有受支持的模型';

  @override
  String get modelViewerNoMatches => '没有符合搜索条件的模型';

  @override
  String get modelViewerSearch => '按文件名或文件夹搜索';

  @override
  String get modelViewerPrevious => '上一个模型';

  @override
  String get modelViewerNext => '下一个模型';

  @override
  String get modelViewerInvalidRepo => '请输入 GitHub 仓库网址或“所有者/仓库”。';

  @override
  String get modelViewerScanFailed => '无法加载仓库';

  @override
  String get modelViewerSignInFailed => '无法连接到 GitHub，请重试。';

  @override
  String get modelViewerSignOutFailed => '无法删除已保存的 GitHub 连接。';

  @override
  String get modelViewerRepoSignInRequired => '请检查仓库网址和引用。如果仓库是私有的，请连接 GitHub。';

  @override
  String get modelViewerRepoUnavailable => '请检查仓库网址、引用和 GitHub 读取权限。';

  @override
  String get modelViewerTreeTooLarge => 'GitHub 只能返回部分仓库文件树。';

  @override
  String get modelViewerMissingFile => '仓库中缺少此模型所需的文件。';

  @override
  String get modelViewerInvalidBlob => 'GitHub 返回的文件不完整或与预期不符。';

  @override
  String get modelViewerAssetTooLarge => '模型或其资源超出预览大小上限。';

  @override
  String get modelViewerLfsPointer => '此文件存储在 Git LFS 中。GitHub 返回的是指针，而非模型数据。';

  @override
  String get modelViewerSignInBrowser => '在 GitHub 上登录';

  @override
  String get modelViewerEnterCode => '在 GitHub 上输入此一次性验证码以授权该设备。';

  @override
  String get modelViewerCodeExpired => '验证码已过期，请重新登录。';

  @override
  String get modelViewerOpenGithub => '打开 GitHub';

  @override
  String get modelViewerTokenInstructions =>
      '请使用细粒度 GitHub 令牌，并为要打开的仓库授予 Contents 只读权限。Luma 会将令牌安全地保存在此设备上。';

  @override
  String get modelViewerCreateToken => '创建 GitHub 令牌';

  @override
  String get modelViewerUseToken => '使用令牌连接';

  @override
  String get modelViewerOpenBrowser => '在浏览器中打开 3D 预览';

  @override
  String get modelViewerOpenBrowserFailed => '无法打开浏览器。';

  @override
  String get modelViewerLoadingModel => '正在加载模型…';

  @override
  String get modelViewerPreviewFailed => '无法预览此模型。';

  @override
  String get modelViewerMissingResources => '无法加载部分模型资源。';

  @override
  String get modelViewerResetCamera => '重置视角';

  @override
  String get modelViewerPlayAnimation => '播放动画';

  @override
  String get modelViewerPauseAnimation => '暂停动画';

  @override
  String modelViewerGithubError(int status) {
    return 'GitHub 返回错误（$status）。';
  }

  @override
  String get assistantPictureNoReferenceImages => '此图片模型不支持参考图片。请选择其他模型来上传图片。';

  @override
  String get assistantFileNotOpened => '无法打开此文件。';

  @override
  String get assistantMoveChat => '移动聊天';

  @override
  String get assistantMainChats => '主聊天';

  @override
  String get assistantCreateProjectFirst => '请先在“项目”中创建一个项目。';

  @override
  String get assistantArtifactsTitle => '产出文件';

  @override
  String get assistantArtifactsLoadFailed => '无法加载产出文件。';

  @override
  String get assistantArtifactsEmpty => '还没有产出文件。生成的文件和图片会显示在这里。';

  @override
  String get assistantArtifactSaveCopy => '另存副本';

  @override
  String get assistantArtifactViewChat => '查看聊天';

  @override
  String get assistantArtifactsSearchHint => '搜索产出文件';

  @override
  String get assistantArtifactsTabDocuments => '文档';

  @override
  String get assistantArtifactsTabSlides => '幻灯片';

  @override
  String get assistantArtifactsTabSpreadsheets => '表格';

  @override
  String get assistantArtifactsTabImages => '图片';

  @override
  String get assistantArtifactsTabOther => '其他';

  @override
  String get assistantArtifactsGridView => '网格视图';

  @override
  String get assistantArtifactsListView => '列表视图';

  @override
  String get assistantArtifactsYou => '你';

  @override
  String assistantArtifactsWeeksAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 周前',
    );
    return '$_temp0';
  }

  @override
  String get assistantArtifactsTemplatesTitle => '从模板开始';

  @override
  String get assistantArtifactsHideTemplates => '隐藏模板';

  @override
  String get assistantArtifactsTemplateForDocument => '文档模板';

  @override
  String get assistantArtifactsTemplateForSlides => '幻灯片模板';

  @override
  String get assistantArtifactsTemplateForSpreadsheet => '表格模板';

  @override
  String get assistantArtifactsTemplateTodo => '待办清单';

  @override
  String get assistantArtifactsTemplatePitch => '项目提案';

  @override
  String get assistantArtifactsTemplateBudget => '月度预算';

  @override
  String get assistantArtifactsTemplateTodoPrompt =>
      '制作一份本周的清晰待办清单，按天分组，每项任务前加一个复选框，末尾附一小段备注。';

  @override
  String get assistantArtifactsTemplatePitchPrompt =>
      '制作一份六页的项目提案幻灯片：标题页、问题、我们的方案、工作原理、时间线和下一步。';

  @override
  String get assistantArtifactsTemplateBudgetPrompt =>
      '制作一份月度预算表格，包含收入、固定支出和可变支出类别，计划与实际两列，以及自动求和的合计。';

  @override
  String get assistantProjectsAll => '全部项目';

  @override
  String get assistantProjectsTitle => '项目';

  @override
  String get assistantProjectsSubtitle => '按项目把聊天和记忆放在一起。';

  @override
  String get assistantProjectsNew => '新建项目';

  @override
  String get assistantProjectsLoadFailed => '无法加载项目。';

  @override
  String get assistantProjectsEmpty => '创建你的第一个项目，开启专属聊天空间。';

  @override
  String get assistantProjectMemory => '项目记忆';

  @override
  String get assistantProjectEdit => '编辑项目';

  @override
  String get assistantProjectMemoryHint => '只有此项目中的聊天能使用这份记忆。“自定义”中的记忆设置同样适用。';

  @override
  String get assistantProjectNoChats => '此项目中还没有聊天。';

  @override
  String get assistantProjectDelete => '删除项目';

  @override
  String get assistantProjectDeleteMessage =>
      '这会删除该项目及其记忆。其中的聊天会回到主聊天列表；生成的文件保留在“产出文件”中。';

  @override
  String assistantProjectChatCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个聊天',
      zero: '暂无聊天',
    );
    return '$_temp0';
  }

  @override
  String get assistantProjectMemorySaved => '已保存记忆';

  @override
  String get assistantProjectMemoryNone => '暂无记忆';

  @override
  String assistantProjectLastActive(String date) {
    return '$date 活跃';
  }

  @override
  String get assistantProjectDescriptionFallback => '这里的聊天会使用你的全局记忆和此项目的记忆。';

  @override
  String get assistantProjectNoChatsTitle => '开始第一个聊天';

  @override
  String get assistantProjectNoChatsBody => '在这里开始的聊天会归入此项目，并共享它的记忆。';

  @override
  String get assistantProjectStartChat => '开始聊天';

  @override
  String get assistantProjectMemoryEmpty => '还没有项目记忆。可以在这里添加笔记，或让助手记住一个项目事实。';

  @override
  String get assistantProjectAddMemory => '添加记忆';

  @override
  String get assistantProjectHowTitle => '项目如何运作';

  @override
  String get assistantProjectHowChats => '在这里开始的每个聊天都会归入此项目。';

  @override
  String get assistantProjectHowMemory => '项目记忆只与此项目的聊天共享。';

  @override
  String get assistantProjectHowDelete => '删除项目后，其聊天和文件仍会保留。';

  @override
  String get assistantProjectNotes => '项目笔记';

  @override
  String get assistantProjectNotesEmpty =>
      '添加背景、需求或助手应该知道的任何内容。此项目中的每个聊天都会读取这些笔记。';

  @override
  String get assistantProjectNotesHint => '无论记忆设置如何，笔记都会随此项目中的每个聊天一起发送。';

  @override
  String get assistantProjectAddNote => '添加笔记';

  @override
  String get assistantProjectAddFromNotes => '从笔记添加';

  @override
  String get assistantProjectImportNotesEmpty => '没有可添加的笔记。';

  @override
  String get assistantProjectNewNote => '新建笔记';

  @override
  String get assistantProjectEditNote => '编辑笔记';

  @override
  String get assistantProjectDeleteNote => '删除笔记';

  @override
  String get assistantProjectNoteTitle => '标题';

  @override
  String get assistantProjectNoteBody => '笔记';

  @override
  String get assistantProjectNoteBodyHint => '背景、需求、链接、截止日期…';

  @override
  String get assistantProjectNoteUntitled => '未命名笔记';

  @override
  String get assistantProjectHowNotes => '你在这里添加的笔记会被此项目中的每个聊天读取。';

  @override
  String assistantProjectNoteCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 条笔记',
    );
    return '$_temp0';
  }

  @override
  String get assistantProjectNoArtifactsTitle => '暂无产出文件';

  @override
  String get assistantProjectNoArtifactsBody => '助手在此项目聊天中生成的图片和文件会显示在这里。';

  @override
  String get assistantUploadFiles => '上传文件';

  @override
  String get assistantUploadFilesHint => '文本、PDF 和支持的图片';

  @override
  String get assistantRequiresOrbitOrNova => '需要 Orbit 或 Nova';

  @override
  String get assistantArtifactGeneration => '生成产出文件';

  @override
  String get assistantArtifactChooseType => '选择文件类型';

  @override
  String get assistantArtifactPicturesOnly => '仅限图片 · 文件需要 Orbit 或 Nova';

  @override
  String assistantArtifactSelected(String type) {
    return '已选择$type';
  }

  @override
  String get assistantArtifactGroupOffice => 'Office';

  @override
  String get assistantArtifactGroupText => '文本';

  @override
  String get assistantArtifactGroupData => '数据与网页';

  @override
  String get assistantArtifactGroupImage => '图片';

  @override
  String get assistantModesHeader => '模式';

  @override
  String assistantPictureWeeklyCost(String percent) {
    return '占每周用量的 $percent%';
  }

  @override
  String get assistantPictureUnavailable => '暂不可用';

  @override
  String get aiWikiSearchCostTitle => '成本与性能';

  @override
  String get aiWikiSearchCostHint =>
      '检索得分与 OpenRouter 目录中每 100 万输入 token 价格的对比。价格可能来自缓存。悬停或点按某个点可查看模型详情。';

  @override
  String get aiWikiSearchNoPrices => '此对比没有可用的模型价格。';

  @override
  String get aiWikiSearchRetrievalScore => '检索得分';

  @override
  String get aiWikiSearchCostAxis => '每 100 万输入 token 成本（美元）';

  @override
  String get aiWikiSearchPricesAndScores => '模型价格与得分';

  @override
  String get aiWikiSearchTitle => 'Wiki 搜索测试';

  @override
  String get aiWikiSearchIntro =>
      '嵌入模型需要在高度相似的干扰项中为虚构的参考段落排序。得分为前 10 名的平均倒数排名：第一个结果正确得 100%，排名越靠后得分越低。';

  @override
  String get aiWikiSearchComparison => '嵌入模型对比';

  @override
  String get aiWikiSearchConclusions => '模型结论';

  @override
  String get mapMakerHubTitle => '地图制作';

  @override
  String get mapMakerHubSubtitle => '创建自定义的幻想地铁线路、城市路网和平面图。';

  @override
  String get mapMakerHomePlannerSoon => '户型规划即将推出！';

  @override
  String get mapMakerHubSaves => '存档';

  @override
  String get mapMakerHubSavesHint => '浏览、编辑并继续你保存的地图、线路示意图和蓝图。';

  @override
  String get mapMakerComingSoon => '即将推出';

  @override
  String get mapMakerTransitNewLineTitle => '新建线路';

  @override
  String get mapMakerTransitLineColor => '线路颜色';

  @override
  String get mapMakerTransitEditLine => '编辑线路';

  @override
  String get mapMakerTransitDeleteLine => '删除线路';

  @override
  String get mapMakerTransitFinishRiver => '完成河流';

  @override
  String get mapMakerTransitLinesLabel => '线路：';

  @override
  String get mapMakerTransitNewLine => '新线路';

  @override
  String get mapMakerTransitWaterway => '水道';

  @override
  String get mapMakerTransitClosedShape => '闭合形状（湖 / 海）';

  @override
  String get mapMakerTransitDeleteWaterway => '删除水道';

  @override
  String get mapMakerTransitStationDetails => '车站详情';

  @override
  String get mapMakerTransitStationType => '车站类型';

  @override
  String get mapMakerTransitDeleteStop => '删除站点';

  @override
  String get monitorSimWindowsOnly => 'HDMI 采集查看器仅在 Windows 上可用。';

  @override
  String get monitorSimTitle => '显示器模拟';

  @override
  String get monitorSimSubtitle => '通过 HDMI 采集卡查看另一台电脑。';

  @override
  String get monitorSimHowToConnect => '连接方法';

  @override
  String get monitorSimSteps =>
      '1. 将电脑的 HDMI 输出接到 USB HDMI 采集卡。\n2. 把采集卡插到这台笔记本电脑上，然后在下方选择它。\n3. 开始预览。如果没有画面，请检查电脑是否已开机并输出受支持的信号。\n\n大多数笔记本电脑的 HDMI 接口是输出口，无法直接接收电脑的视频。请使用连接在该电脑上的键盘和鼠标进行操作。';

  @override
  String get steamCs2InventoryTitle => 'Steam CS2 库存';

  @override
  String get steamCs2InventoryIntro =>
      '输入你的 Steam 个人资料链接或 17 位 Steam ID，即可导入 CS2 皮肤、印花、箱子以及市场上出售的其他物品。无需 Steam 密码或 API 密钥。';

  @override
  String get steamCs2InventoryPublic => '你的 Steam 个人资料和库存必须设为公开，luma 才能读取。';

  @override
  String get steamCs2InventoryPrivacy => '打开 Steam 隐私设置';

  @override
  String get steamCs2InventoryRefreshNote =>
      'CS2 Market 打开期间，luma 每六小时检查一次你的库存。你卖出或交易掉的物品会在下次检查时移除。断开连接后，已导入的物品会保留。';

  @override
  String get steamCs2Disconnect => '断开连接';

  @override
  String get steamCs2RefreshInventory => '刷新库存';

  @override
  String get assistantPreviewNotFound => '此设备上已没有这个文件。';

  @override
  String get assistantPreviewNoApp => '此设备上没有可以打开这类文件的应用。';

  @override
  String get assistantPreviewSaveError => '文件已在其他应用中打开，只有 luma 中的副本是最新的。';

  @override
  String get assistantPreviewOpenExternally => '在其他应用中打开';

  @override
  String get assistantPreviewShowInFolder => '在文件夹中显示';

  @override
  String get assistantPreviewClose => '关闭预览';

  @override
  String get assistantPreviewWorking => '正在处理文件…';

  @override
  String get assistantPicturePanelTitle => '图片';

  @override
  String assistantPictureEditingWith(String model, String elapsed) {
    return '正在用 $model 编辑 · $elapsed';
  }

  @override
  String assistantPictureDrawingWith(String model, String elapsed) {
    return '正在用 $model 绘制 · $elapsed';
  }

  @override
  String get assistantPictureFailedStatus => '无法生成图片';

  @override
  String assistantPictureVersionOf(int current, int total) {
    return '第 $current 版，共 $total 版';
  }

  @override
  String get assistantPictureCompare => '与之前对比';

  @override
  String get assistantPictureBefore => '之前';

  @override
  String get assistantPictureAfter => '之后';

  @override
  String get assistantPreviewReadingOutline => '正在阅读大纲';

  @override
  String assistantPreviewReading(String part) {
    return '正在阅读$part';
  }

  @override
  String assistantPreviewWriting(String part) {
    return '正在写入$part';
  }

  @override
  String assistantPreviewDeleting(String part) {
    return '正在删除$part';
  }

  @override
  String assistantPreviewPartBlock(String range) {
    return '第 $range 块';
  }

  @override
  String assistantPreviewPartSlide(String range) {
    return '第 $range 张幻灯片';
  }

  @override
  String get assistantPreviewTagReading => '阅读中';

  @override
  String get assistantPreviewTagWriting => '写入中';

  @override
  String assistantPreviewTransition(String name, String seconds) {
    return '$name · $seconds 秒';
  }

  @override
  String get assistantTransitionMorph => '平滑';

  @override
  String get assistantTransitionFade => '淡化';

  @override
  String get assistantTransitionPush => '推入';

  @override
  String get assistantTransitionWipe => '擦除';

  @override
  String get assistantTransitionCover => '覆盖';

  @override
  String get assistantTransitionUncover => '揭开';

  @override
  String get assistantTransitionSplit => '分割';

  @override
  String get assistantTransitionZoom => '缩放';

  @override
  String get assistantTransitionCut => '切换';

  @override
  String get assistantPreviewTagDeleting => '删除中';

  @override
  String get assistantPreviewEmptyDocument => '助手正在开始这个文件…';

  @override
  String get assistantPreviewUnsupported => 'luma 无法预览此文件。';

  @override
  String get assistantPreviewNoPdfText => '此 PDF 没有可读文本。';

  @override
  String get assistantEffortTitle => '思考强度';

  @override
  String get assistantEffortDescription => '强度越高，回答越周全，但耗时更长，也会更快用完你的额度。';

  @override
  String get assistantEffortLow => '低';

  @override
  String get assistantEffortMedium => '中';

  @override
  String get assistantEffortHigh => '高';

  @override
  String get assistantEffortExtra => '超高';

  @override
  String get assistantEffortMax => '最高';

  @override
  String get assistantEffortRecommended => '推荐';

  @override
  String assistantEffortUsage(String multiplier) {
    return '$multiplier× 或更多用量';
  }

  @override
  String assistantEffortBadge(String level) {
    return '$level强度';
  }

  @override
  String get assistantUltraReasoning => 'Ultra Reasoning';

  @override
  String get assistantUltraReasoningDescription =>
      '先进行研究，再以最高强度多轮检查并改进答案。耗时更长，也会消耗更多额度。';

  @override
  String get assistantUltraReasoningPlan => '需要 Nova';

  @override
  String assistantUltraChecking(int round, int rounds) {
    return '正在检查答案（$round/$rounds）';
  }

  @override
  String assistantUltraImproving(int round, int rounds) {
    return '正在改进答案（$round/$rounds）';
  }

  @override
  String assistantUltraBadge(int checks) {
    String _temp0 = intl.Intl.pluralLogic(
      checks,
      locale: localeName,
      other: 'Ultra Reasoning · 已检查 $checks 次',
    );
    return '$_temp0';
  }

  @override
  String get gameToolsOverlaysLabel => '覆盖层';

  @override
  String get gameToolsOverlaysBlurb => '聊天翻译与炸弹计时器';

  @override
  String get cs2OverlaysTitle => 'CS2 覆盖层';

  @override
  String get cs2OverlaysSubtitle =>
      '显示在游戏上方的透明窗口。它们只读取 CS2 自己输出的内容，从不触碰游戏，因此不会触发 VAC。';

  @override
  String get cs2OverlaysWindowsOnly => '覆盖层需要在运行 CS2 的 Windows 上使用。';

  @override
  String get cs2OverlayRunning => '运行中';

  @override
  String get cs2OverlayOff => '已关闭';

  @override
  String get cs2BombTitle => '炸弹计时器';

  @override
  String get cs2BombDescription =>
      '从安放 C4 的那一刻起按秒倒计时。颜色表示是否还能拆除：白色表示谁都可以，橙色表示只有带拆弹器才行，红色表示已经来不及。';

  @override
  String get cs2BombSetupStep => '先安装一次游戏状态配置，然后重启 CS2。游戏只会在启动时读取它。';

  @override
  String get cs2BombInstall => '安装配置';

  @override
  String get cs2BombReinstall => '重新安装';

  @override
  String get cs2BombInstalled => '配置已安装到 CS2 的 cfg 文件夹。';

  @override
  String get cs2BombNotInstalled => '尚未安装。';

  @override
  String get cs2BombCs2Missing => '在你的 Steam 库中找不到 CS2，因此无法安装配置。';

  @override
  String cs2BombInstallFailed(String error) {
    return '无法安装配置：$error';
  }

  @override
  String get cs2BombStart => '启动炸弹计时器';

  @override
  String get cs2BombStop => '停止炸弹计时器';

  @override
  String get cs2BombTry => '模拟安放';

  @override
  String get cs2BombMove => '移动覆盖层';

  @override
  String get cs2BombResetPosition => '重置位置';

  @override
  String get cs2BombWaiting => '正在等待 CS2。如果游戏已经打开，请重启它以加载配置。';

  @override
  String get cs2BombRestartNeeded =>
      '安装配置时 CS2 已经在运行，所以它没有加载配置。关闭 CS2 并重新启动，计时器就会连接。';

  @override
  String get cs2BombConnected => '已连接到 CS2。';

  @override
  String get cs2BombIdle => '没有安放炸弹。';

  @override
  String get cs2BombAnyone => '无需拆弹器即可拆除';

  @override
  String get cs2BombKitOnly => '需拆弹器';

  @override
  String get cs2BombTooLate => '来不及了';

  @override
  String get cs2BombDefused => '已拆除';

  @override
  String get cs2BombExploded => '已爆炸';

  @override
  String get cs2BombDragHint => '拖动以移动';

  @override
  String get cs2BombFuse => '引信时长（秒）';

  @override
  String get cs2BombFuseHint =>
      '竞技和优先模式中为 40。可输入小数（如 39.85），在计时偏早或偏晚时精确到毫秒进行校准。';

  @override
  String cs2BombPortInUse(int port) {
    return '另一个程序已占用端口 $port，CS2 无法连接到 luma。';
  }

  @override
  String cs2BombStartFailed(String error) {
    return '无法启动炸弹计时器：$error';
  }

  @override
  String get cs2BombRunningHint => '拖动计时器可移动它；右键单击可关闭。';

  @override
  String get cs2BombHowItWorks =>
      '使用 CS2 的游戏状态集成（Game State Integration），这是 Valve 为覆盖层和直播提供的官方功能：游戏会把回合状态发送给本机上的 luma。不会读取游戏内存。';

  @override
  String get cs2MarketSellCalculator => '出售计算器';

  @override
  String get mcContentTypeModpacks => '整合包';

  @override
  String get mcLauncherAddAccount => '添加账户';

  @override
  String get mcLauncherAddContent => '添加内容';

  @override
  String get mcLauncherDiscover => '发现内容';

  @override
  String get mcLauncherDiscoverAnyInstance => '显示全部内容，安装时再选择实例。';

  @override
  String get mcLauncherDownloadingModpack => '正在下载整合包…';

  @override
  String get mcLauncherGetAServer => '获取服务器';

  @override
  String get mcLauncherGroupLoader => '加载器';

  @override
  String get mcLauncherGroupNone => '不分组';

  @override
  String get mcLauncherHideSection => '隐藏';

  @override
  String get mcLauncherShowSection => '显示';

  @override
  String get mcLauncherHome => '主页';

  @override
  String mcLauncherHoursMinutes(int hours, int minutes) {
    return '$hours 小时 $minutes 分钟';
  }

  @override
  String get mcLauncherInstallAsInstance => '安装为新实例';

  @override
  String mcLauncherInstancesRunning(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个实例正在运行',
    );
    return '$_temp0';
  }

  @override
  String get mcLauncherJumpIn => '快速进入';

  @override
  String get mcLauncherManageAccounts => '管理账户';

  @override
  String get mcLauncherModpackNoFile => '此整合包没有可下载的文件。';

  @override
  String get mcLauncherModpacksBecomeInstances => '每个整合包都会安装为一个新实例。';

  @override
  String get mcLauncherMostPlayed => '最常玩';

  @override
  String get mcLauncherNoInstancesMatch => '没有匹配的实例';

  @override
  String get mcLauncherNoInstancesRunning => '没有正在运行的实例';

  @override
  String mcLauncherPlayedAgo(String time) {
    return '上次游玩：$time';
  }

  @override
  String mcLauncherPlayersOnline(int count) {
    return '$count 人在线';
  }

  @override
  String get mcLauncherPlayingAs => '当前玩家';

  @override
  String get mcLauncherPlaytime => '游戏时长';

  @override
  String get mcLauncherRunningNow => '正在运行';

  @override
  String get mcLauncherServerOffline => '离线';

  @override
  String get mcLauncherServerOnline => '在线';

  @override
  String get mcLauncherSortDateCreated => '创建日期';

  @override
  String get mcLauncherSortGameVersion => '游戏版本';

  @override
  String get mcLauncherSortLastPlayed => '最近游玩';

  @override
  String get mcLauncherSortName => '名称';

  @override
  String mcLauncherStopInstance(String name) {
    return '停止 $name';
  }

  @override
  String get mcLauncherSwitchAccount => '切换账户';

  @override
  String get mcLauncherViewInstance => '查看实例';

  @override
  String get mcLauncherYourStats => '你的统计';

  @override
  String get aiArenaVoteAction => '投票';

  @override
  String aiArenaTitle(String test) {
    return '$test 竞技场';
  }

  @override
  String get aiArenaTabVote => '投票';

  @override
  String get aiArenaTabLeaderboard => '排行榜';

  @override
  String get aiArenaModelA => '模型 A';

  @override
  String get aiArenaModelB => '模型 B';

  @override
  String get aiArenaBlindHint => '哪个更好？投票前不会显示模型名称。';

  @override
  String get aiArenaLeftBetter => '左边更好';

  @override
  String get aiArenaRightBetter => '右边更好';

  @override
  String get aiArenaTie => '平局';

  @override
  String get aiArenaSkip => '跳过';

  @override
  String get aiArenaNextPair => '下一组';

  @override
  String get aiArenaUndo => '撤销上一票';

  @override
  String get aiArenaReset => '重置投票';

  @override
  String aiArenaResetTitle(String test) {
    return '要重置 $test 的投票吗？';
  }

  @override
  String get aiArenaResetBody => '这会清除你在此测试中的所有投票，并再次隐藏排行榜。此操作无法撤销。';

  @override
  String get aiArenaWinner => '胜者';

  @override
  String aiArenaVoteCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 票',
    );
    return '$_temp0';
  }

  @override
  String aiArenaProgress(int done, int needed) {
    return '$done / $needed 票';
  }

  @override
  String get aiArenaLockedTitle => '继续投票以解锁排行榜';

  @override
  String aiArenaLockedBody(int needed, int left) {
    return '投满 $needed 票后显示排名，确保每个模型都被评判过几次。还差 $left 票。';
  }

  @override
  String get aiArenaKeepVoting => '继续投票';

  @override
  String get aiArenaUnlocked => '排行榜已解锁，看看各模型的排名吧。';

  @override
  String get aiArenaView => '查看';

  @override
  String get aiArenaNeedTwo => '此测试至少需要两个模型才能投票。';

  @override
  String get aiArenaShortcuts => '快捷键：← 左 · ↓ 平局 · → 右 · Enter 下一组';

  @override
  String get aiArenaTopRated => '评分最高';

  @override
  String aiArenaTopRatedBody(String rating, String gap) {
    return '指数 $rating，领先第 2 名 $gap 分。';
  }

  @override
  String get aiArenaFastest => '最快';

  @override
  String aiArenaFastestBody(String rating, String time) {
    return '指数 $rating，用时 $time。';
  }

  @override
  String get aiArenaLeanest => '最省';

  @override
  String aiArenaLeanestBody(String rating, String tokens) {
    return '指数 $rating，仅用 $tokens 个 token。';
  }

  @override
  String get aiArenaPreliminary => '初步';

  @override
  String get aiArenaIndexTitle => '竞技场指数';

  @override
  String get aiArenaColRanking => '模型排名';

  @override
  String get aiArenaColIndex => '指数';

  @override
  String get aiArenaColVotes => '票数';

  @override
  String get aiArenaColWinRate => '胜率';

  @override
  String get aiArenaColTokens => 'Token';

  @override
  String get aiArenaColTime => '用时';

  @override
  String aiArenaMethodNote(int count, int min) {
    return '指数 = 对其余模型的预期胜率（0–100），基于 $count 票计算。每个模型都从几场平局起步，因此靠几次侥幸获胜无法登顶。误差线为 95% 区间；少于 $min 票的模型为初步结果。';
  }

  @override
  String aiArenaBarTooltip(
    String model,
    String rating,
    String low,
    String high,
    String votes,
  ) {
    return '$model：$rating（$low–$high）· $votes';
  }

  @override
  String aiArenaServerFailed(int status) {
    return '服务器无法加载投票（HTTP $status）。';
  }

  @override
  String get aiArenaLoadFailed => '无法加载投票';

  @override
  String get aiArenaLocalOnly => '投票仅保存在此设备上。登录已批准的 luma 账户即可为共享排行榜投票。';

  @override
  String get aiArenaAllJudgedTitle => '你已评判了所有组合';

  @override
  String get aiArenaAllJudgedBody => '每组最多计入你的三票。看看大家的投票如何为模型排名。';

  @override
  String aiArenaVoteFailed(String error) {
    return '投票未成功：$error';
  }

  @override
  String get aiArenaPairLimit => '你对这一组的投票次数已达上限。';

  @override
  String aiArenaYours(int count) {
    return '你投了 $count 票';
  }

  @override
  String get aiArenaResetBodyShared =>
      '这会撤回你在此测试中的所有投票，其他人的投票仍保留在排行榜上。此操作无法撤销。';

  @override
  String get aiArenaReport => '举报';

  @override
  String get aiArenaReportTitle => '举报此场景';

  @override
  String get aiArenaReportBody => '告诉 luma 团队它有什么问题。在你投票之前，模型名称仍保持隐藏。';

  @override
  String get aiArenaReportReasonBroken => '损坏或无法加载';

  @override
  String get aiArenaReportReasonBlank => '空白或未完成';

  @override
  String get aiArenaReportReasonOffensive => '冒犯性内容';

  @override
  String get aiArenaReportReasonOffPrompt => '与测试不符';

  @override
  String get aiArenaReportReasonOther => '其他问题';

  @override
  String get aiArenaReportNoteHint => '补充详情（可选）';

  @override
  String get aiArenaReportSend => '发送举报';

  @override
  String get aiArenaReportSent => '举报已发送。审核期间你不会再看到该场景。';

  @override
  String get aiArenaReportDuplicate => '你已经举报过此场景，正在等待审核。';

  @override
  String aiArenaReportFailed(String error) {
    return '举报未能发送：$error';
  }

  @override
  String get aiArenaReportNeedsAccount => '举报需要已获批准的 luma 账户。';

  @override
  String get aiArenaSceneHidden => '该场景已从竞技场移除。换一对看看。';

  @override
  String get aiArenaSlowDown => '请求过多，请稍等片刻再试。';

  @override
  String airportErrorAirlineRefuses(String carrier) {
    return '在信誉恢复之前，$carrier不会与你的机场签约。';
  }

  @override
  String sceneAirlineTycoonStanding(String percent) {
    return '信誉 $percent%';
  }

  @override
  String sceneAirlineTycoonAirportRating(String percent) {
    return '机场评分：$percent%';
  }

  @override
  String get sceneAirlineTycoonAirportRatingNew => '机场评分：尚无航空公司在此飞行';

  @override
  String sceneAirlineTycoonStandingPay(String change) {
    return '因信誉调整报酬 $change';
  }

  @override
  String get sceneAirlineTycoonStandingHelp =>
      '航空公司会为每个航班打分。准时且乘客满意的航班会提高信誉和报酬。取消、未安排或延误的航班会降低信誉，低于 25% 时航空公司将停止签约，直到淡忘为止。';

  @override
  String get notesAiTooltip => 'AI 助手：撰写文字和排版';

  @override
  String get notesAiTitle => 'AI 助手';

  @override
  String get notesAiLimitHint => '使用你的助手模型，并计入你的 AI 额度。';

  @override
  String get notesAiNewChat => '新对话';

  @override
  String get notesAiEmpty => '可以让它写新内容、改写、总结、做表格或排版整篇笔记。助手可以读取这篇笔记。';

  @override
  String get notesAiPromptHint => '让 AI 撰写或修改内容…';

  @override
  String notesAiSelection(String text) {
    return '使用所选内容：$text';
  }

  @override
  String get notesAiWriting => '正在撰写…';

  @override
  String get notesAiInsert => '插入';

  @override
  String get notesAiReplaceSelection => '替换所选内容';

  @override
  String get notesAiReplaceNote => '替换整篇笔记';

  @override
  String get notesAiInserted => '已添加到笔记';

  @override
  String get notesAiUnavailable =>
      '要在笔记中使用 AI，请登录已获批准的 luma 账户，或在助手设置中添加你自己的 API 密钥。';

  @override
  String get notesAiActionContinue => '继续写';

  @override
  String get notesAiActionSummarize => '总结';

  @override
  String get notesAiActionImprove => '润色文字';

  @override
  String get notesAiActionFix => '修正拼写和语法';

  @override
  String get notesAiActionShorter => '缩短';

  @override
  String get notesAiActionFormat => '格式与排版';

  @override
  String get notesAiActionOutline => '拟一个提纲';

  @override
  String get notesAiActionTable => '做成表格';

  @override
  String get notesAiActionChecklist => '转成清单';

  @override
  String get navHoldStillToMove => '请按住不动才能移动：图标浮起之前不要移动指针。';

  @override
  String get notesEditorTabLayout => '布局';

  @override
  String get notesPageDialogTitle => '选择页面大小';

  @override
  String get notesPageDialogHint => '选择此笔记使用的纸张。之后可以在“布局”中更改。';

  @override
  String get notesPageDialogCreate => '创建笔记';

  @override
  String get notesPagePortrait => '纵向';

  @override
  String get notesPageLandscape => '横向';

  @override
  String get notesEditorPageSize => '纸张大小';

  @override
  String get notesEditorOrientation => '方向';

  @override
  String get notesEditorMargins => '页边距';

  @override
  String get notesMarginsNormal => '常规';

  @override
  String get notesMarginsNarrow => '窄';

  @override
  String get notesMarginsModerate => '适中';

  @override
  String get notesMarginsWide => '宽';

  @override
  String get notesPaperLetter => 'Letter';

  @override
  String get notesPaperLegal => 'Legal';

  @override
  String get notesPaperTabloid => 'Tabloid';

  @override
  String get notesPaperExecutive => 'Executive';

  @override
  String notesEditorPageOf(int current, int total) {
    return '第 $current 页，共 $total 页';
  }

  @override
  String get notesEditorCut => '剪切 (Ctrl+X)';

  @override
  String get notesEditorCopy => '复制 (Ctrl+C)';

  @override
  String get notesEditorPaste => '粘贴 (Ctrl+V)';

  @override
  String get notesEditorPasteTextOnly => '仅粘贴文本';

  @override
  String get notesEditorFormatPainter => '格式刷：复制此格式，然后选择文本以应用';

  @override
  String get notesEditorGrowFont => '增大字号';

  @override
  String get notesEditorShrinkFont => '减小字号';

  @override
  String get notesEditorChangeCase => '更改大小写';

  @override
  String get notesCaseSentence => '句首字母大写';

  @override
  String get notesCaseLower => '全部小写';

  @override
  String get notesCaseUpper => '全部大写';

  @override
  String get notesCaseCapitalize => '每个单词首字母大写';

  @override
  String get notesCaseToggle => '切换大小写';

  @override
  String get notesEditorRuler => '标尺';

  @override
  String get notesEditorNavigation => '导航';

  @override
  String get notesEditorNavigationTooltip => '导航窗格：在标题之间跳转';

  @override
  String get notesEditorNavigationEmpty => '你添加的标题会显示在这里。';

  @override
  String get notesEditorFocusMode => '专注';

  @override
  String get notesEditorFocusModeTooltip => '专注模式：隐藏功能区（按 Esc 退出）';

  @override
  String get notesEditorExitFocus => '退出专注';

  @override
  String get notesEditorExport => '导出';

  @override
  String get notesExportWord => 'Word 文档 (.docx)';

  @override
  String get notesExportMarkdown => 'Markdown (.md)';

  @override
  String get notesExportText => '纯文本 (.txt)';

  @override
  String get notesExportSaved => '笔记已导出';

  @override
  String get notesExportFailed => '无法保存文件。';

  @override
  String get iconPngUpload => '上传 PNG';

  @override
  String get iconPngHint => 'PNG 或 JPG，最大 350 KB。';

  @override
  String get iconPngNotPng => '该文件不是 PNG 或 JPG。';

  @override
  String iconPngTooLarge(int kb) {
    return '该 PNG 为 $kb KB，图标最大 350 KB。';
  }

  @override
  String get iconPngUnreadable => '无法读取该文件。';

  @override
  String get iconCompressTitle => '压缩这张图片';

  @override
  String iconCompressBody(int kb) {
    return '它有 $kb KB，图标最大 350 KB。luma 已选好合适的设置；可随意调整，然后使用。图片不会离开此设备。';
  }

  @override
  String get iconCompressWorking => '正在寻找合适的设置…';

  @override
  String get iconCompressSize => '尺寸';

  @override
  String iconCompressPixels(int px) {
    return '$px px';
  }

  @override
  String get iconCompressSquare => '裁剪为正方形';

  @override
  String iconCompressResult(int kb) {
    return '$kb KB / 350 KB';
  }

  @override
  String get iconCompressOver => '仍然太大。请尝试更小的尺寸或更少的颜色。';

  @override
  String get iconCompressUse => '使用这张图片';

  @override
  String get iconCompressFromConverter => '使用文件转换器的图片压缩工具。';

  @override
  String get assistantProjectIconChange => '更换图标';

  @override
  String get financeRecurringIncomeMonthly => '每月收入';

  @override
  String get financeRecurringCostsMonthly => '每月固定支出';

  @override
  String get financeRecurringToPotsMonthly => '每月存入储蓄罐';

  @override
  String get financeRecurringLeftOver => '每月结余';

  @override
  String get financeRecurringLeftOverHint => '扣除固定支出和储蓄后可自由支配';

  @override
  String get financeRecurringLeftOverShort => '固定支出和储蓄超过了固定收入';

  @override
  String financeRecurringPerYear(String amount) {
    return '每年 $amount';
  }

  @override
  String financeRecurringPerMonth(String amount) {
    return '$amount / 月';
  }

  @override
  String financeRecurringCostShare(int percent) {
    return '占固定收入的 $percent%';
  }

  @override
  String financeRecurringPercentRulesExtra(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '+ $count 条百分比规则',
    );
    return '$_temp0';
  }

  @override
  String financeRecurringSkipped(String name) {
    return '已跳过下一次“$name”。';
  }

  @override
  String get financeRecurringSkipNext => '跳过下一次';

  @override
  String financeRecurringDeleteTitle(String name) {
    return '删除“$name”？';
  }

  @override
  String get financeRecurringDeleteBody => '已记账的条目会保留在交易记录中。';

  @override
  String get financeRecurringEditEntry => '编辑周期条目';

  @override
  String get financeRecurringEditRule => '编辑分配规则';

  @override
  String get financeRecurringNextDue => '下次到期日';

  @override
  String get financeRecurringFilterAll => '全部';

  @override
  String get financeRecurringFilterCosts => '支出';

  @override
  String get financeRecurringFilterIncome => '收入';

  @override
  String get financeRecurringFilterBills => '账单';

  @override
  String get financeRecurringFilterPaused => '已暂停';

  @override
  String get financeRecurringNoMatches => '没有符合此筛选的条目。';

  @override
  String get financeRecurringBillTag => '账单';

  @override
  String get financeRecurringPausedTag => '已暂停';

  @override
  String financeRecurringNextOn(String date, String relative) {
    return '下次 $date · $relative';
  }

  @override
  String get financeRecurringOfMainBalance => '主余额的比例';

  @override
  String get financeRecurringComingUp => '即将到来';

  @override
  String get financeRecurringNext30Days => '未来 30 天';

  @override
  String get financeRecurringComingUpEmpty => '未来 30 天没有安排。';

  @override
  String financeRecurringApplyDueCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '记入 $count 笔',
    );
    return '$_temp0';
  }

  @override
  String financeRecurringShowMore(int count) {
    return '再显示 $count 条';
  }

  @override
  String get financeRecurringShowLess => '收起';

  @override
  String get financeRecurringIn => '收入';

  @override
  String get financeRecurringOut => '支出';

  @override
  String get financeRecurringNet => '净额';

  @override
  String get financeRecurringToday => '今天';

  @override
  String get financeRecurringTomorrow => '明天';

  @override
  String get financeRecurringWhereCostsGo => '固定支出去向';

  @override
  String get financeRecurringNoCosts => '添加一项固定支出即可查看明细。';

  @override
  String get financeRecurringUncategorized => '未分类';

  @override
  String get homeAddSheetSubtitle => '选择要添加的磁贴，之后可以移动和调整大小。';

  @override
  String get homeAddSheetNoMatches => '没有符合搜索条件的磁贴。';

  @override
  String get homeTileCategoryMoney => '财务';

  @override
  String get homeTileCategoryEveryday => '日常';

  @override
  String get homeTileCategoryShortcuts => '快捷方式';

  @override
  String get homeTileCategoryGames => '游戏';

  @override
  String get homeTileCategoryDeveloper => '开发与 AI';

  @override
  String get homeTileCalendar => '日历';

  @override
  String get homeTileCountdown => '倒计时';

  @override
  String get homeTileSticky => '便利贴';

  @override
  String get homeTileTimeProgress => '时间进度';

  @override
  String get homeTileStopwatch => '秒表';

  @override
  String get homeTileRecentNotes => '最近的笔记';

  @override
  String get homeTilePotGoals => '储蓄罐目标';

  @override
  String get homeTileTopSpending => '钱花在哪里';

  @override
  String get homeTileUpcomingBills => '即将到期的账单';

  @override
  String get homeTileCashFlow => '现金流';

  @override
  String get homeTileDescIncome => '本月的全部收入。';

  @override
  String get homeTileDescSpending => '本月的全部支出。';

  @override
  String get homeTileDescPots => '存入储蓄罐的总额。';

  @override
  String get homeTileDescInvestments => '投资组合今天的价值。';

  @override
  String get homeTileDescShortcut => '一个通往 luma 某个页面的大按钮。';

  @override
  String get homeTileDescRecentActivity => '一眼看到最近的交易。';

  @override
  String get homeTileDescFinance => '可用余额、储蓄罐和总现金。';

  @override
  String get homeTileDescNote => '把一条笔记放在仪表板上，包括清单。';

  @override
  String get homeTileDescPlugin => '一键打开已安装的插件。';

  @override
  String get homeTileDescMinecraft => '直接从主页启动 Minecraft 实例。';

  @override
  String get homeTileDescErrands => '勾选今天的待办事项。';

  @override
  String get homeTileDescStocks => '单只股票的价格图表。';

  @override
  String get homeTileDescSteamGame => '关注 Steam 游戏的价格。';

  @override
  String get homeTileDescCs2Skin => '跟踪 CS2 皮肤的市场价格。';

  @override
  String get homeTileDescCs2Graph => '所跟踪 CS2 皮肤的走势。';

  @override
  String get homeTileDescGithubGraph => '你的 GitHub 贡献图。';

  @override
  String get homeTileDescGithubIssues => '某个仓库的未关闭 issue。';

  @override
  String get homeTileDescAiUsage => '剩余的 AI 额度。';

  @override
  String get homeTileDescCalculator => '无需离开主页即可快速计算。';

  @override
  String get homeTileDescClock => '当前时间和日期。';

  @override
  String get homeTileDescTimer => '时间到会响铃的专注计时器。';

  @override
  String get homeTileDescQuickLinks => '一排用于在 luma 中快速跳转的按钮。';

  @override
  String get homeTileDescCalendar => '本月日历，标出今天。';

  @override
  String get homeTileDescCountdown => '距离重要日期还剩几天。';

  @override
  String get homeTileDescSticky => '直接放在仪表板上的一小段文字。';

  @override
  String get homeTileDescTimeProgress => '今天、本周、本月和今年已过去多少。';

  @override
  String get homeTileDescStopwatch => '计时任何事情，支持分圈。';

  @override
  String get homeTileDescRecentNotes => '最近编辑的笔记。';

  @override
  String get homeTileDescPotGoals => '每个储蓄罐目标的进度。';

  @override
  String get homeTileDescTopSpending => '本月按类别的支出。';

  @override
  String get homeTileDescUpcomingBills => '即将到来的定期付款。';

  @override
  String get homeTileDescCashFlow => '过去六个月的收入与支出。';

  @override
  String get homeCountdownPickDate => '是哪一天？';

  @override
  String get homeCountdownLabelInput => '你在倒数什么？';

  @override
  String homeCountdownDaysLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '天后',
    );
    return '$_temp0';
  }

  @override
  String homeCountdownDaysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '天前',
    );
    return '$_temp0';
  }

  @override
  String get homeCountdownToday => '就是今天！';

  @override
  String get homeCountdownEmpty => '请在此磁贴的设置中选择日期。';

  @override
  String get homeStickyInput => '便利贴';

  @override
  String get homeStickyEmpty => '请在此磁贴的设置中写点什么。';

  @override
  String get homeProgressDay => '今天';

  @override
  String get homeProgressWeek => '本周';

  @override
  String get homeProgressMonth => '本月';

  @override
  String get homeProgressYear => '今年';

  @override
  String get homeStopwatchLap => '分圈';

  @override
  String homeStopwatchLapNumber(int number) {
    return '第 $number 圈';
  }

  @override
  String get homeRecentNotesEmpty => '还没有笔记。';

  @override
  String get homePotGoalsEmpty => '给储蓄罐设定储蓄目标后会显示在这里。';

  @override
  String homePotGoalProgress(String saved, String goal) {
    return '$saved / $goal';
  }

  @override
  String get homeTopSpendingEmpty => '本月还没有支出。';

  @override
  String get homeTopSpendingUncategorized => '未分类';

  @override
  String get homeBillsEmpty => '没有即将到来的定期付款。';

  @override
  String homeBillDueIn(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 天后到期',
      one: '明天到期',
      zero: '今天到期',
    );
    return '$_temp0';
  }

  @override
  String get homeBillOverdue => '已逾期';

  @override
  String get homeCashFlowIn => '收入';

  @override
  String get homeCashFlowOut => '支出';

  @override
  String get mailAccounts => '账户';

  @override
  String get mailAddAccount => '添加账户';

  @override
  String get mailAdvanced => '服务器设置';

  @override
  String get mailAlwaysLoadImages => '始终信任此发件人';

  @override
  String mailAppPasswordHint(String provider) {
    return '$provider 在这里需要应用专用密码，而不是你的常用密码。';
  }

  @override
  String get mailAttach => '添加附件';

  @override
  String get mailAttachmentsTooLarge => '每封邮件的附件上限为 25 MB。';

  @override
  String get mailBcc => '密送';

  @override
  String get mailCancel => '取消';

  @override
  String get mailCc => '抄送';

  @override
  String get mailCreateAppPassword => '创建一个';

  @override
  String get mailDate => '日期';

  @override
  String get mailDelete => '删除';

  @override
  String get mailDeleted => '邮件已删除';

  @override
  String get mailDirectNote => '邮件直接在本设备和你的邮件服务商之间传输，绝不经过 luma。';

  @override
  String get mailDiscard => '放弃';

  @override
  String get mailDiscardTitle => '放弃这封邮件？';

  @override
  String get mailDisplayName => '你的名字';

  @override
  String get mailEmail => '电子邮件地址';

  @override
  String get mailEmptyFolder => '这里什么都没有';

  @override
  String get mailEncryptedOnly =>
      'luma 只使用加密连接：IMAP 使用 993 端口，SMTP 使用 465 端口或带 STARTTLS 的 587 端口。';

  @override
  String get mailErrorAuth =>
      '你的邮件服务商拒绝了此密码。Gmail、iCloud 和 Yahoo 需要使用应用专用密码，而不是常用密码。';

  @override
  String get mailErrorConnection => '无法通过安全连接访问邮件服务器。请检查网络连接和服务器设置。';

  @override
  String get mailErrorInvalidEmail => '请输入有效的电子邮件地址。';

  @override
  String get mailErrorRequired => '请填写此项。';

  @override
  String mailErrorServer(String detail) {
    return '邮件服务器拒绝了请求：$detail';
  }

  @override
  String get mailFlag => '标记';

  @override
  String get mailFolderArchive => '归档';

  @override
  String get mailFolderDrafts => '草稿';

  @override
  String get mailFolderInbox => '收件箱';

  @override
  String get mailFolderJunk => '垃圾邮件';

  @override
  String get mailFolderSent => '已发送';

  @override
  String get mailFolderTrash => '已删除';

  @override
  String get mailForward => '转发';

  @override
  String get mailForwardHeader => '---------- 转发的邮件 ----------';

  @override
  String get mailFrom => '发件人';

  @override
  String mailImagesBlocked(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '为保护你的隐私，已阻止 $count 张图片。',
      one: '为保护你的隐私，已阻止 1 张图片。',
    );
    return '$_temp0';
  }

  @override
  String get mailImapServer => '收件服务器 (IMAP)';

  @override
  String mailInvalidAddresses(String list) {
    return '这些地址似乎不正确：$list';
  }

  @override
  String get mailLoadFailed => '无法加载这封邮件。';

  @override
  String get mailLoadImages => '加载图片';

  @override
  String get mailLoadOlder => '加载更早的邮件';

  @override
  String get mailLock => '锁定';

  @override
  String get mailLockedOffline =>
      '无法连接到你的邮件服务器，因此此邮箱保持锁定。一旦邮件服务商能再次验证你的密码，它就会打开。';

  @override
  String get mailLockedSubtitle => '在你的邮件服务商在本设备上接受你的密码之前，此邮箱保持锁定。';

  @override
  String mailLockedTitle(String email) {
    return '登录以打开 $email';
  }

  @override
  String get mailMarkRead => '标记为已读';

  @override
  String get mailMarkUnread => '标记为未读';

  @override
  String get mailMessageHint => '撰写邮件';

  @override
  String get mailNewMail => '新邮件';

  @override
  String get mailNoRecipients => '请至少添加一位收件人。';

  @override
  String get mailNoSelection => '选择一封邮件来阅读';

  @override
  String get mailNoSubject => '（无主题）';

  @override
  String get mailOpen => '打开';

  @override
  String get mailOpenLinkBody => '此链接将前往：';

  @override
  String get mailOpenLinkTitle => '打开此链接？';

  @override
  String get mailOpenLinkWarning => '请核对地址。邮件可能显示一个链接，实际却指向别处。';

  @override
  String get mailPassword => '密码';

  @override
  String get mailPort => '端口';

  @override
  String get mailRefresh => '刷新';

  @override
  String get mailRemember => '在本设备上记住密码';

  @override
  String get mailRememberHint => '它绝不会离开本设备，并且每次启动 luma 时，邮件服务商仍会验证它。';

  @override
  String get mailRemove => '移除';

  @override
  String get mailRemoveAccount => '从本设备移除';

  @override
  String mailRemoveAccountConfirm(String email) {
    return '要从本设备移除 $email 吗？此处缓存的邮件和保存的密码将被删除。你的邮箱和其他设备不受影响。';
  }

  @override
  String get mailReply => '回复';

  @override
  String get mailReplyAll => '全部回复';

  @override
  String mailReplyHeader(String date, String sender) {
    return '$sender 于 $date 写道：';
  }

  @override
  String get mailReplyToLabel => '回复至';

  @override
  String mailRiskyAttachmentBody(String name) {
    return '$name 是一种打开后可能更改你设备的文件类型。只有在你信任发件人且确实在等这个文件时才保存它。';
  }

  @override
  String get mailRiskyAttachmentTitle => '此文件可以运行代码';

  @override
  String get mailSaveAnyway => '仍然保存';

  @override
  String get mailSaveAttachment => '保存';

  @override
  String get mailSaveFailed => '无法保存附件。';

  @override
  String mailSaved(String path) {
    return '已保存到 $path';
  }

  @override
  String get mailSend => '发送';

  @override
  String mailSendFailed(String detail) {
    return '无法发送：$detail';
  }

  @override
  String get mailSending => '正在发送…';

  @override
  String get mailSent => '已发送';

  @override
  String get mailShowCcBcc => '抄送/密送';

  @override
  String get mailSignIn => '登录';

  @override
  String get mailSignInSubtitle => 'luma 直接连接你的邮件服务商。你的密码只保存在本设备上，每台设备都需要单独登录。';

  @override
  String get mailSignInTitle => '登录你的邮箱';

  @override
  String get mailSigningIn => '正在登录…';

  @override
  String get mailSmtpServer => '发件服务器 (SMTP)';

  @override
  String get mailSubject => '主题';

  @override
  String get mailTo => '收件人';

  @override
  String get mailTryAgain => '重试';

  @override
  String get mailUnflag => '取消标记';

  @override
  String get mailUnknownSender => '未知发件人';

  @override
  String get mailUsername => '用户名';

  @override
  String get mailProviderOther => '其他';

  @override
  String get mailGmailAppPasswordSteps =>
      'Gmail 需要应用专用密码：先在 Google 账号中开启两步验证，然后创建一个并粘贴到这里。空格无关紧要。';

  @override
  String get mailMicrosoftHint =>
      'Outlook 在 Microsoft 自己的页面上登录。luma 永远看不到你的 Microsoft 密码，只会获得读取和发送邮件的权限。';

  @override
  String get mailMicrosoftNotConfigured => '此版本的 luma 尚未设置 Microsoft 登录。';

  @override
  String get mailSignInMicrosoft => '使用 Microsoft 登录';

  @override
  String get mailMicrosoftDialogBody =>
      '打开 Microsoft 登录页面，输入此代码并授权 luma。完成后此窗口会自动继续。';

  @override
  String get mailMicrosoftCopyAndOpen => '复制代码并打开 Microsoft';

  @override
  String get mailMicrosoftWaiting => '正在等待你授权 luma…';

  @override
  String get mailMicrosoftCancelled => '登录已取消、被拒绝或代码已过期。请重试以获取新代码。';

  @override
  String get notesEditorTabReview => '审阅';

  @override
  String get notesProofSpellingGrammar => '拼写和语法';

  @override
  String get notesProofSpellingGrammarTooltip => '检查拼写和语法 (F7)';

  @override
  String get notesProofCheckAsYouType => '键入时检查';

  @override
  String get notesProofCheckAsYouTypeTooltip => '键入时在错误下方显示波浪线';

  @override
  String get notesProofLanguage => '校对语言';

  @override
  String get notesProofLanguageApp => '与应用语言相同';

  @override
  String get notesProofRecheck => '重新检查';

  @override
  String get notesProofRecheckTooltip => '忘记已忽略的词并重新检查笔记';

  @override
  String get notesProofDictionary => '词典';

  @override
  String get notesProofDictionaryEmpty => '你添加的词会显示在这里。';

  @override
  String notesProofDictionaryRemove(String word) {
    return '移除\"$word\"';
  }

  @override
  String notesProofIssueCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个问题',
      zero: '没有问题',
    );
    return '$_temp0';
  }

  @override
  String get notesProofChecking => '正在检查…';

  @override
  String get notesProofNoIssues => '未发现拼写或语法问题。';

  @override
  String notesProofNoDictionary(String language) {
    return '此设备未安装$language词典，因此只能发现常见拼写错误。在系统设置中添加该语言即可进行完整的拼写检查。';
  }

  @override
  String get notesProofOff => '键入时检查已关闭。';

  @override
  String get notesProofTurnOn => '开启';

  @override
  String get notesProofIgnore => '忽略';

  @override
  String get notesProofAddToDictionary => '添加到词典';

  @override
  String get notesProofNoSuggestions => '没有建议';

  @override
  String get notesProofDelete => '删除';

  @override
  String get notesProofSpelling => '拼写';

  @override
  String get notesProofGrammar => '语法';

  @override
  String get notesProofRuleSpelling => '可能的拼写错误';

  @override
  String get notesProofRuleRepeatedWord => '重复的词';

  @override
  String get notesProofRuleCapitalization => '句子应以大写字母开头';

  @override
  String get notesProofRuleLowercaseI => '英语中 \"I\" 始终大写';

  @override
  String get notesProofRuleArticle => '英语中元音前用 \"an\"，辅音前用 \"a\"';

  @override
  String get notesProofRuleDoubleSpace => '词之间有多余的空格';

  @override
  String get notesProofRuleSpaceBefore => '此标点前不应有空格';

  @override
  String get notesProofRuleMissingSpace => '在此标点后添加空格';

  @override
  String get notesProofRuleWordChoice => '可能用错了词';

  @override
  String get notesProofRuleAgreement => '动词与主语不一致';

  @override
  String assistantSyncConfirmTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '开始同步 $count 项功能？',
    );
    return '$_temp0';
  }

  @override
  String get assistantSyncConfirmBody => '助手想为以下功能开启同步。它们的数据会复制到你的其他设备。';

  @override
  String get assistantSyncConfirmAction => '开始同步';

  @override
  String get pluginNameLanGames => '局域网游戏';

  @override
  String get lanGamesTitle => '局域网游戏';

  @override
  String get lanGamesSubtitle =>
      '与登录同一账号的其他设备进行回合制游戏。游戏只通过本地网络传输，不经过 luma 服务器。';

  @override
  String get lanGamesNeedsSignInTitle => '局域网游戏需要账号';

  @override
  String get lanGamesNeedsSignInDescription =>
      '局域网游戏让自己的设备互相竞技，因此这台设备必须先登录你的 luma 账号。游戏时不会向 luma 服务器发送任何内容。';

  @override
  String get lanGamesNoDevicesTitle => '没有其他已连接的设备';

  @override
  String get lanGamesNoDevicesHint =>
      '通过点对点同步将这台设备与另一台设备连接（同一网络、同一账号），它就会出现在这里。';

  @override
  String get lanGamesRecentGames => '已结束的对局';

  @override
  String get lanGamesDismiss => '清除';

  @override
  String get lanGamesInGame => '对局中';

  @override
  String get lanGamesTooOld => '这台设备的 luma 版本太旧，无法进行游戏';

  @override
  String get lanGamesConnected => '已连接';

  @override
  String get lanGamesAvailable => '可用';

  @override
  String get lanGamesInviteFour => '邀请玩四子棋';

  @override
  String get lanGamesInviteBattleship => '邀请玩海战棋';

  @override
  String get lanGamesLeave => '离开';

  @override
  String lanGamesWaiting(String name) {
    return '等待 $name…';
  }

  @override
  String lanGamesInvitedYou(String name, String game) {
    return '$name 邀请你玩一局$game。';
  }

  @override
  String get lanGamesAccept => '接受';

  @override
  String get lanGamesDecline => '拒绝';

  @override
  String get lanGamesFourName => '四子棋';

  @override
  String get lanGamesBattleshipName => '海战棋';

  @override
  String get lanGamesOpponentDisconnected => '对手已断开连接';

  @override
  String get lanGamesPausedHint => '对局已暂停。如果对方在 2 分钟内重新连接，将继绣进行。';

  @override
  String get lanGamesResign => '认输';

  @override
  String get lanGamesYourTurn => '你的回合';

  @override
  String lanGamesOpponentTurn(String name) {
    return '$name 的回合';
  }

  @override
  String get lanGamesYouWin => '你赢了！';

  @override
  String lanGamesOpponentWins(String name) {
    return '$name 赢了。';
  }

  @override
  String get lanGamesDraw => '平局。';

  @override
  String get lanGamesYou => '你';

  @override
  String get lanGamesYouResigned => '你认输了。';

  @override
  String get lanGamesYouLeft => '你离开了对局。';

  @override
  String lanGamesOpponentLeft(String name) {
    return '$name 离开了对局。';
  }

  @override
  String lanGamesPeerDeclined(String name) {
    return '$name 拒绝了你的邀请。';
  }

  @override
  String get lanGamesAbandoned => '会话已放弃——对手一直处于断开状态。';

  @override
  String get lanGamesCheated => '另一台设备作弊了：揭示的舦队与承诺不一致。';

  @override
  String get lanGamesIllegalEnded => '对局结束：对手有三次非法移动。';

  @override
  String get lanGamesConnect4Hint => '点击某一刉落子。横、竖或斜连成四子即获胜。';

  @override
  String get lanGamesPlaceShipsTitle => '部署你的舆船';

  @override
  String get lanGamesPlaceShipsHint => '选择一舵舆船，然后点击棋盘放置。舆船不能重叠。';

  @override
  String get lanGamesRotate => '旋转';

  @override
  String get lanGamesRandomFill => '随机';

  @override
  String get lanGamesClearShips => '清除';

  @override
  String lanGamesShipLength(int length) {
    return '长度为 $length 的舆船';
  }

  @override
  String get lanGamesCommitLayout => '锁定布局';

  @override
  String lanGamesWaitingForOpponentShips(String name) {
    return '等待 $name 部署舆船…';
  }

  @override
  String get lanGamesYourFleet => '你的舦队';

  @override
  String get lanGamesOpponentFleet => '对手舦队';

  @override
  String get lanGamesTapToShoot => '轮到你时，点击对手舦队的格子开火。';

  @override
  String get lanGamesHit => '命中！';

  @override
  String get lanGamesYouSunkShip => '你击沉了一舵舆船！';

  @override
  String lanGamesOpponentSunkShip(String name) {
    return '$name 击沉了你的一舵舆船。';
  }

  @override
  String get lanGamesOpponentFleetRevealed => '对手舦队（已揭示）';

  @override
  String get lanGamesBackToLobby => '返回大厅';

  @override
  String get pluginNameMusicPlayer => '音乐播放器';

  @override
  String get musicSearchHint => '搜索歌曲、艺人、专辑…';

  @override
  String get musicSort => '排序';

  @override
  String get musicSortTitle => '标题';

  @override
  String get musicSortArtist => '艺人';

  @override
  String get musicSortAlbum => '专辑';

  @override
  String get musicSortDateAdded => '添加日期';

  @override
  String get musicSortRecentlyPlayed => '最近播放';

  @override
  String get musicAllSongs => '所有歌曲';

  @override
  String get musicArtists => '艺人';

  @override
  String get musicAlbums => '专辑';

  @override
  String get musicPlaylists => '播放列表';

  @override
  String get musicFolders => '文件夹';

  @override
  String get musicUnknownArtist => '未知艺人';

  @override
  String get musicUnknownAlbum => '未知专辑';

  @override
  String get musicNoMusicTitle => '未找到音乐';

  @override
  String get musicNoMusicBody =>
      '在你的音乐文件夹中未找到可播放的音频文件。在下方添加文件夹，将其他位置存储的音乐包含进来。';

  @override
  String get musicScanning => '正在扫描你的音乐…';

  @override
  String get musicPermissionTitle => '需要音乐访问权限';

  @override
  String get musicPermissionBody => 'luma 需要访问此设备上的音频才能列出你的歌曲。不会上传或分享任何内容。';

  @override
  String get musicOpenSettings => '打开设置';

  @override
  String get musicRescan => '重新扫描';

  @override
  String get musicAddFolder => '添加文件夹';

  @override
  String get musicFolderListTitle => '音乐文件夹';

  @override
  String get musicRemoveFolder => '移除文件夹';

  @override
  String get musicDefaultFoldersHint => '你的音乐文件夹始终会被扫描。';

  @override
  String get musicNewPlaylist => '新建播放列表';

  @override
  String get musicPlaylistNameHint => '播放列表名称';

  @override
  String get musicCreate => '创建';

  @override
  String get musicCancel => '取消';

  @override
  String get musicRename => '重命名';

  @override
  String get musicRenamePlaylist => '重命名播放列表';

  @override
  String get musicDelete => '删除';

  @override
  String musicDeletePlaylistConfirm(String name) {
    return '删除“$name”？其中的歌曲会保留在曲库中。';
  }

  @override
  String get musicAddToPlaylist => '添加到播放列表';

  @override
  String get musicRemoveFromPlaylist => '从播放列表移除';

  @override
  String get musicPlaylistEmpty => '此播放列表为空。从曲库添加歌曲。';

  @override
  String get musicNoPlaylists => '还没有播放列表。创建一个播放列表来整理你喜欢的歌曲。';

  @override
  String get musicNowPlaying => '正在播放';

  @override
  String get musicQueue => '播放队列';

  @override
  String get musicQueueEmpty => '队列为空。';

  @override
  String get musicRemoveFromQueue => '从队列移除';

  @override
  String get musicClearQueue => '清空队列';

  @override
  String get musicShuffle => '随机播放';

  @override
  String get musicRepeatOff => '不重复';

  @override
  String get musicRepeatAll => '循环全部';

  @override
  String get musicRepeatOne => '单曲循环';

  @override
  String get musicPlay => '播放';

  @override
  String get musicPause => '暂停';

  @override
  String get musicNextTrack => '下一首';

  @override
  String get musicPreviousTrack => '上一首';

  @override
  String get musicVolume => '音量';

  @override
  String get musicCannotPlay => '无法播放此文件';

  @override
  String musicCannotPlayTrack(String title) {
    return '“$title”无法在此设备上播放。';
  }

  @override
  String musicSongsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 首歌曲',
      one: '1 首歌曲',
      zero: '没有歌曲',
    );
    return '$_temp0';
  }

  @override
  String get musicPlayAll => '播放全部';

  @override
  String get musicShuffleAll => '随机播放全部';

  @override
  String get musicClosePlayer => '关闭播放器';

  @override
  String get musicOpenPlayer => '打开音乐播放器';

  @override
  String musicAddedToPlaylist(String title, String playlist) {
    return '已将“$title”添加到“$playlist”';
  }

  @override
  String get settingsPricingCurrency => '默认货币';

  @override
  String get settingsPricingCurrencyAuto => '自动';

  @override
  String get settingsPricingCurrencySub => '适用于财务金额和 Steam 商店价格。';

  @override
  String get settingsPricingCurrencyRateUnavailable => '在汇率可用之前，财务功能将使用欧元。';

  @override
  String get settingsMonthlySpendCap => '每月支出上限';

  @override
  String get settingsMonthlySpendCapSub => '当本月已记录的支出达到上限的 80% 时，财务功能会提醒你。';

  @override
  String get settingsMonthlySpendCapOff => '关闭';

  @override
  String financeSpendCapProgress(String spent, String cap) {
    return '已支出 $spent，上限为 $cap';
  }

  @override
  String get financeSpendCapWarning => '你已用掉至少 80% 的每月支出上限。';

  @override
  String get financeSpendCapReached => '你已达到每月支出上限。';

  @override
  String get pluginNameEmergencyInfoCard => '紧急信息卡';

  @override
  String get emergencyInfoAndroidOnly => '紧急信息卡适用于 Android。';

  @override
  String get emergencyInfoMedicalDetails => '医疗信息';

  @override
  String get emergencyInfoAllergies => '过敏情况';

  @override
  String get emergencyInfoBloodType => '血型';

  @override
  String get emergencyInfoMedicalNotes => '医疗备注';

  @override
  String get emergencyInfoContacts => '紧急联系人';

  @override
  String get emergencyInfoAddContact => '添加联系人';

  @override
  String get emergencyInfoEditContact => '编辑联系人';

  @override
  String get emergencyInfoPhone => '电话号码';

  @override
  String get emergencyInfoContactRequired => '请输入姓名和电话号码。';

  @override
  String get emergencyInfoLockScreen => '在锁屏上显示';

  @override
  String get emergencyInfoLockScreenDescription =>
      '启用后，任何拿到这部手机的人都可以从锁屏查看已保存的信息。';

  @override
  String get emergencyInfoConsent =>
      '手机锁定时，任何拿到这部手机的人都可以打开通知，查看你保存的医疗信息和紧急联系人。';

  @override
  String get emergencyInfoAddDetailsFirst => '请至少添加一项医疗信息或一位紧急联系人，以显示信息卡。';

  @override
  String get emergencyInfoLockScreenHint => '请锁定手机，然后点按紧急信息卡通知进行测试。';

  @override
  String get emergencyInfoNotificationsBlocked =>
      '请在 Android 设置中允许 Luma 发送通知，以显示信息卡。';

  @override
  String get emergencyInfoLockScreenBlocked =>
      'Android 在锁屏上隐藏了信息卡。请在 Android 设置中允许锁屏通知显示内容。';

  @override
  String get emergencyInfoNotificationHidden => '信息卡通知目前处于隐藏状态。';

  @override
  String get emergencyInfoShowNotification => '重新显示通知';

  @override
  String get emergencyInfoNotificationSettings => '通知设置';

  @override
  String get emergencyInfoLockScreenSettings => '锁屏设置';

  @override
  String get emergencyInfoSaveAndShow => '保存并显示';

  @override
  String get emergencyInfoSaved => '紧急信息已保存。';

  @override
  String get emergencyInfoLoadFailed => '无法加载紧急信息卡。';

  @override
  String get emergencyInfoSaveFailed => '无法保存紧急信息卡。';

  @override
  String get emergencyInfoSettingsFailed => '无法打开 Android 设置。';

  @override
  String get emergencyInfoLockScreenRequiresAndroid10 =>
      '从锁屏访问需要 Android 10 或更高版本。';

  @override
  String get pluginNamePlantCare => '植物养护';

  @override
  String get pluginTagGarden => '园艺';

  @override
  String get plantCareAddPlant => '添加植物';

  @override
  String get plantCarePlants => '植物';

  @override
  String get plantCareDueToday => '今天应浇水';

  @override
  String get plantCareOverdue => '浇水已逾期';

  @override
  String get plantCareAllCaughtUp => '目前没有需要浇水的植物。';

  @override
  String get plantCareEmpty => '添加植物以记录养护情况。';

  @override
  String get plantCareWater => '浇水';

  @override
  String plantCareNextWatering(String date) {
    return '下次浇水 $date';
  }

  @override
  String plantCareEstimatedWatering(String date) {
    return '预计下次浇水 $date';
  }

  @override
  String get plantCareBrowseSpecies => '浏览物种';

  @override
  String get plantCareSearchSpecies => '按俗名或拉丁名搜索';

  @override
  String get plantCareNoSpecies => '没有找到匹配的物种。';

  @override
  String get plantCareBarcode => '条形码';

  @override
  String get plantCareFindBarcode => '查找条形码';

  @override
  String get plantCareScanCamera => '扫描条形码';

  @override
  String get plantCarePhotographLabel => '拍摄标签';

  @override
  String get plantCareReadLabelFile => '选择标签照片';

  @override
  String get plantCareLabelReadFailed => '无法读取标签。请换一张照片或搜索目录。';

  @override
  String get plantCareCameraFailed => '无法打开相机。';

  @override
  String get plantCareFindManually => '请选择物种以识别此标签。';

  @override
  String get plantCareChooseSpecies => '选择物种';

  @override
  String get plantCareNickname => '昵称';

  @override
  String plantCareAcquiredOn(String date) {
    return '购入日期 $date';
  }

  @override
  String get plantCareLocation => '摆放位置';

  @override
  String get plantCareIndoor => '室内';

  @override
  String get plantCareOutdoorPot => '室外盆栽';

  @override
  String get plantCareInGround => '地栽';

  @override
  String get plantCarePotSize => '花盆大小';

  @override
  String get plantCareSmallPot => '小盆';

  @override
  String get plantCareMediumPot => '中盆';

  @override
  String get plantCareLargePot => '大盆';

  @override
  String get plantCareAddPhoto => '添加植物照片';

  @override
  String get plantCareRemovePhoto => '移除植物照片';

  @override
  String get plantCarePhotoSelected => '已选择植物照片';

  @override
  String get plantCarePhotoFailed => '无法打开所选照片。';

  @override
  String get plantCareLoadFailed => '无法加载植物养护。';

  @override
  String get plantCareSaveFailed => '无法保存更改。';

  @override
  String get plantCareSchedule => '浇水计划';

  @override
  String plantCareScheduleSummary(
    int days,
    String season,
    String location,
    String pot,
  ) {
    return '每 $days 天 · $season · $location · $pot';
  }

  @override
  String plantCareScheduleCalculation(
    int base,
    String location,
    String pot,
    String adjustment,
  ) {
    return '基础 $base 天 × 位置系数 $location × 花盆系数 $pot。土壤湿度调整 $adjustment 天。';
  }

  @override
  String plantCareGroundCalculation(
    int base,
    String location,
    String adjustment,
  ) {
    return '基础 $base 天 × 位置系数 $location。土壤湿度调整 $adjustment 天。';
  }

  @override
  String get plantCareNoPot => '无花盆';

  @override
  String get plantCareEstimate => '估算 · 浇水前请检查土壤。';

  @override
  String get plantCareSummer => '夏季';

  @override
  String get plantCareWinter => '冬季';

  @override
  String plantCareRange(int min, int max) {
    return '$min–$max 天';
  }

  @override
  String get plantCareCategory => '类别';

  @override
  String get plantCareHouseplant => '室内植物';

  @override
  String get plantCareHerb => '香草';

  @override
  String get plantCareVegetable => '蔬菜';

  @override
  String get plantCareShrub => '灌木';

  @override
  String get plantCarePerennial => '多年生植物';

  @override
  String get plantCareSucculent => '多肉植物';

  @override
  String get plantCareCactus => '仙人掌';

  @override
  String get plantCareTree => '乔木';

  @override
  String get plantCareLight => '光照';

  @override
  String get plantCareDirectSun => '阳光直射';

  @override
  String get plantCareBrightIndirect => '明亮的间接光';

  @override
  String get plantCarePartialShade => '半阴';

  @override
  String get plantCareShade => '阴处';

  @override
  String get plantCareLetTopDry => '土壤表面摸起来干燥时再浇水。';

  @override
  String get plantCareKeepEvenlyMoist => '保持土壤均匀湿润，让多余的水排出。';

  @override
  String get plantCareLetDryBetween => '等土壤干透后再浇水。';

  @override
  String get plantCareWaterDeeply => '根部土壤开始变干时，在植株基部浇透。';

  @override
  String get plantCareSparinglyInWinter => '等土壤干透后再浇水，冬季少浇水。';

  @override
  String get plantCareCheckAfterRain => '雨后先检查土壤，再决定是否浇水。';

  @override
  String get plantCareTimeline => '养护记录';

  @override
  String get plantCareNoEvents => '暂无养护记录。';

  @override
  String get plantCareLogEvent => '记录养护';

  @override
  String get plantCareEventType => '养护类型';

  @override
  String get plantCareWatered => '已浇水';

  @override
  String get plantCareFertilize => '施肥';

  @override
  String get plantCareRepot => '换盆';

  @override
  String get plantCarePrune => '修剪';

  @override
  String get plantCareNote => '备注';

  @override
  String get plantCareSoil => '土壤湿度';

  @override
  String get plantCareSoilMoist => '仍然湿润';

  @override
  String get plantCareSoilDry => '干燥';

  @override
  String get plantCareSoilNone => '无观察记录';

  @override
  String get plantCareSoilCheck => '土壤检查';

  @override
  String get videoMakerFieldKicker => '顶部文字';

  @override
  String get videoMakerFieldTitle => '标题';

  @override
  String get videoMakerFieldNote => '底部文字';

  @override
  String get videoMakerFieldNumber => '数字';

  @override
  String get videoMakerFieldUnit => '数字旁的文字';

  @override
  String get videoMakerFieldName => '名称';

  @override
  String get videoMakerFieldSubtitle => '小字';

  @override
  String get videoMakerFieldPicture => '图片';

  @override
  String get videoMakerFieldYear => '年份';

  @override
  String get videoMakerFieldSong => '歌曲';

  @override
  String get videoMakerFieldArtist => '歌手';

  @override
  String get videoMakerFieldCaption => '说明文字';

  @override
  String get videoMakerFieldDescription => '描述';

  @override
  String get videoMakerWrappedName => '年度回顾';

  @override
  String get videoMakerWrappedDescription => '把你的音乐年度做成故事。挑选模块，填入自己的歌曲、数字和图片。';

  @override
  String get videoMakerModIntro => '开场';

  @override
  String get videoMakerModNumber => '大数字';

  @override
  String get videoMakerModSong => '最爱歌曲';

  @override
  String get videoMakerModArtist => '最爱歌手';

  @override
  String get videoMakerModTopFive => '前五名';

  @override
  String get videoMakerModRace => '条形竞赛';

  @override
  String get videoMakerModGenres => '曲风';

  @override
  String get videoMakerModAge => '听歌年龄';

  @override
  String get videoMakerModFan => '头号粉丝';

  @override
  String get videoMakerModMonths => '月份';

  @override
  String get videoMakerModPhotos => '照片';

  @override
  String get videoMakerModType => '音乐人格';

  @override
  String get videoMakerModSummary => '总结';

  @override
  String get videoMakerModOutro => '结尾';

  @override
  String get videoMakerIntroKicker => '你的音乐年度';

  @override
  String get videoMakerIntroName => '你的名字';

  @override
  String get videoMakerNumberKicker => '今年你听了';

  @override
  String get videoMakerNumberUnit => '分钟';

  @override
  String get videoMakerNumberNote => '相当于连续 33 天';

  @override
  String get videoMakerSongKicker => '你最爱的歌';

  @override
  String get videoMakerSongUnit => '次播放';

  @override
  String get videoMakerArtistKicker => '你最爱的歌手';

  @override
  String get videoMakerArtistUnit => '分钟的陪伴';

  @override
  String get videoMakerTopFiveTitle => '你的热门歌曲';

  @override
  String get videoMakerRaceTitle => '你听得最多的歌手';

  @override
  String get videoMakerRaceUnit => '小时';

  @override
  String get videoMakerGenresTitle => '你的一年层层叠叠';

  @override
  String get videoMakerAgeKicker => '你的听歌年龄';

  @override
  String get videoMakerAgeNote => '你喜欢更早年代的音乐';

  @override
  String get videoMakerFanKicker => '你位列前';

  @override
  String videoMakerFanNote(String artist) {
    return '的 $artist 歌迷';
  }

  @override
  String get videoMakerMonthsTitle => '你的一年，逐月回顾';

  @override
  String get videoMakerMonthsNote => '七月听得最多';

  @override
  String get videoMakerPhotosTitle => '那些瞬间';

  @override
  String get videoMakerTypeKicker => '你的音乐人格';

  @override
  String get videoMakerTypeTitle => '探索者';

  @override
  String get videoMakerTypeNote => '你从不重复听同样的歌，总是最先发现新歌手。';

  @override
  String get videoMakerSummaryArtists => '热门歌手';

  @override
  String get videoMakerSummarySongs => '热门歌曲';

  @override
  String get videoMakerSummaryMinutes => '收听分钟数';

  @override
  String get videoMakerSummaryGenre => '最爱曲风';

  @override
  String get videoMakerOutroTitle => '圆满收官';

  @override
  String get videoMakerOutroNote => '明年再见';

  @override
  String get converterHubVideoMakerTitle => '视频制作';

  @override
  String get converterHubVideoMakerSubtitle => '剪辑视频，自带现成场景';

  @override
  String get videoMakerTitle => '视频制作';

  @override
  String get videoMakerSubtitle => '把图片、视频、音乐和现成场景拼在一起';

  @override
  String get videoMakerAddFiles => '添加文件';

  @override
  String get videoMakerAddOnTop => '叠加到视频上';

  @override
  String get videoMakerAnimPop => '弹出';

  @override
  String get videoMakerAnimation => '动画';

  @override
  String get videoMakerAspectPortrait => '竖屏';

  @override
  String get videoMakerAspectLandscape => '横屏';

  @override
  String get videoMakerAspectSquare => '方形';

  @override
  String get videoMakerAspectSocial => '帖子';

  @override
  String get videoMakerBlank => '空白视频';

  @override
  String get videoMakerBlankBody => '用自己的文件从头开始';

  @override
  String videoMakerCannotUse(String files) {
    return '无法使用：$files';
  }

  @override
  String get videoMakerChoosePicture => '选择图片';

  @override
  String get videoMakerColors => '配色';

  @override
  String get videoMakerDeleteTitle => '删除这个视频？';

  @override
  String videoMakerDeleteBody(String name) {
    return '“$name”将被永久删除。用到的文件会保留。';
  }

  @override
  String get videoMakerDropFiles => '松开即可添加';

  @override
  String get videoMakerDuplicate => '复制一份';

  @override
  String get videoMakerEmptyHint => '添加模块或文件即可开始';

  @override
  String get videoMakerExportDone => '视频已完成';

  @override
  String get videoMakerExportFailed => '无法生成视频。';

  @override
  String get videoMakerExportTitle => '导出视频';

  @override
  String get videoMakerFadeIn => '淡入';

  @override
  String get videoMakerFadeOut => '淡出';

  @override
  String get videoMakerFileMissing => '找不到文件';

  @override
  String get videoMakerFit => '适应方式';

  @override
  String get videoMakerFitFill => '填满画面';

  @override
  String get videoMakerFitWhole => '完整显示';

  @override
  String get videoMakerFont => '字体';

  @override
  String get videoMakerFontHeavy => '粗体';

  @override
  String get videoMakerFontPixel => '像素';

  @override
  String get videoMakerFontSans => '简洁';

  @override
  String get videoMakerFontSerif => '经典';

  @override
  String get videoMakerFontTall => '窄高';

  @override
  String get videoMakerLength => '时长';

  @override
  String get videoMakerLook => '样式';

  @override
  String get videoMakerLookPlain => '普通';

  @override
  String get videoMakerMediaEmpty => '你添加的图片、视频和音乐会显示在这里，也可以把文件拖到窗口任意位置。';

  @override
  String get videoMakerMotion => '运动';

  @override
  String get videoMakerMotionLeft => '向左';

  @override
  String get videoMakerMotionRight => '向右';

  @override
  String get videoMakerMotionZoomIn => '放大';

  @override
  String get videoMakerMotionZoomOut => '缩小';

  @override
  String get videoMakerNewVideo => '新视频';

  @override
  String get videoMakerOpenVideo => '播放视频';

  @override
  String get videoMakerPlay => '播放';

  @override
  String get videoMakerQuality => '画质';

  @override
  String get videoMakerQualityBest => '最佳';

  @override
  String get videoMakerQualityGood => '良好';

  @override
  String get videoMakerQualitySmall => '小文件';

  @override
  String get videoMakerReplacePicture => '更换图片';

  @override
  String get videoMakerResolution => '分辨率';

  @override
  String get videoMakerRotation => '旋转';

  @override
  String get videoMakerSaveFailed => '无法保存视频。';

  @override
  String get videoMakerSelectHint => '点击时间轴或预览中的内容即可修改。';

  @override
  String get videoMakerShape => '画面比例';

  @override
  String get videoMakerSmoothness => '帧率';

  @override
  String get videoMakerSplit => '分割';

  @override
  String get videoMakerStartsAt => '起始位置';

  @override
  String get videoMakerTabMedia => '素材';

  @override
  String get videoMakerTabModules => '模块';

  @override
  String get videoMakerTabText => '文字';

  @override
  String get videoMakerTextBoxed => '色块';

  @override
  String get videoMakerTextCaption => '字幕';

  @override
  String get videoMakerTextHeadline => '大标题';

  @override
  String get videoMakerTextOutline => '描边';

  @override
  String get videoMakerTextTyped => '打字机';

  @override
  String videoMakerTimeLeft(String time) {
    return '剩余 $time';
  }

  @override
  String get videoMakerTimelineEmpty => '把模块或文件拖到这里';

  @override
  String get videoMakerToStart => '回到开头';

  @override
  String get videoMakerTransCircle => '圆形';

  @override
  String get videoMakerTransFade => '淡化';

  @override
  String get videoMakerTransPush => '推动';

  @override
  String get videoMakerTransRise => '上滑';

  @override
  String get videoMakerTransStripes => '条纹';

  @override
  String get videoMakerTransZoom => '缩放';

  @override
  String get videoMakerTransition => '进入此片段的转场';

  @override
  String get videoMakerTransitionAll => '应用到全部';

  @override
  String get videoMakerVolume => '音量';

  @override
  String get videoMakerYourVideo => '你的视频';

  @override
  String get videoMakerYourVideos => '你的视频';

  @override
  String get videoMakerZoom => '时间轴缩放';

  @override
  String get videoMakerZoomFit => '适应窗口';
}
