/// OpenRouter's app attribution (https://openrouter.ai/docs/app-attribution).
///
/// Every request luma sends to openrouter.ai carries these, so its usage is
/// counted under one app page and in the rankings. Only the Discord bot has a
/// page of its own ([openRouterDiscordBotHeaders]). The referer is what
/// OpenRouter keys the app on, so it is always the app's primary domain,
/// never the sync subdomain or a localhost `LUMA_PUBLIC_URL`. Only send them
/// to OpenRouter; other upstreams have no use for them.
const String kOpenRouterReferer = 'https://luma-app.cc';

const String kOpenRouterTitle = 'luma';

/// At most two per request, from OpenRouter's fixed list. OpenRouter adds up
/// what an app has sent, to at most ten, so each feature names its own kind of
/// work and luma is listed in every group those belong to.
const String kOpenRouterCategories = 'general-chat,personal-agent';

const String kOpenRouterImageCategories = 'image-gen';

const String kOpenRouterAudioCategories = 'audio-gen';

/// Work luma does on its own: sorting imported transactions. OpenRouter's
/// Business group.
const String kOpenRouterAutomationCategories = 'workflow-automation';

/// The Fishing Waters fish editor, which writes the game's own Luau modules.
/// OpenRouter's Entertainment and Coding groups.
const String kOpenRouterGameCategories = 'game,programming-app';

/// Fixing the code of a benchmark scene.
const String kOpenRouterCodingCategories = 'programming-app';

/// The Notes writing panel and the book reviewer.
const String kOpenRouterWritingCategories = 'writing-assistant';

/// The Assistant's Deep Research.
const String kOpenRouterResearchCategories = 'research';

/// The tutor in the Minecraft hall's classroom.
const String kOpenRouterClassroomCategories = 'education,game';

/// The Team Clipboard's Discord bot, as an app of its own. OpenRouter ranks an
/// app as a whole and keeps at most ten categories for it, which luma already
/// fills, so under luma's referer this category would be dropped.
const String kOpenRouterDiscordBotReferer = 'https://discord.luma-app.cc';

const String kOpenRouterDiscordBotTitle = 'luma Discord bot';

/// OpenRouter's Customer Support ranking.
const String kOpenRouterDiscordBotCategories = 'customer-support';

/// The categories for an Assistant request, from the `luma_feature` the app
/// sends along. It only labels the request; older apps don't send it.
String openRouterCategoriesForFeature(Object? feature) => switch (feature) {
      'notes' => kOpenRouterWritingCategories,
      'research' => kOpenRouterResearchCategories,
      _ => kOpenRouterCategories,
    };

/// The attribution headers for one OpenRouter request. `X-Title` is the
/// legacy name for `X-OpenRouter-Title`, still sent for compatibility.
Map<String, String> openRouterAttributionHeaders(
        {String categories = kOpenRouterCategories}) =>
    _attributionHeaders(kOpenRouterReferer, kOpenRouterTitle, categories);

/// The attribution headers for every OpenRouter request the Discord bot makes.
Map<String, String> openRouterDiscordBotHeaders() => _attributionHeaders(
    kOpenRouterDiscordBotReferer,
    kOpenRouterDiscordBotTitle,
    kOpenRouterDiscordBotCategories);

Map<String, String> _attributionHeaders(
        String referer, String title, String categories) =>
    {
      'HTTP-Referer': referer,
      'X-OpenRouter-Title': title,
      'X-Title': title,
      'X-OpenRouter-Categories': categories,
    };
