/// OpenRouter's app attribution (https://openrouter.ai/docs/app-attribution).
///
/// Every request luma sends to openrouter.ai carries these, so its usage is
/// counted under one app page and in the rankings. The referer is what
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

/// Work luma does on its own: sorting imported transactions and moderating a
/// team's Discord. OpenRouter's Business group.
const String kOpenRouterAutomationCategories = 'workflow-automation';

/// The Fishing Waters fish editor. OpenRouter's Entertainment group.
const String kOpenRouterGameCategories = 'game';

/// The tutor in the Minecraft hall's classroom.
const String kOpenRouterClassroomCategories = 'education,game';

/// The attribution headers for one OpenRouter request. `X-Title` is the
/// legacy name for `X-OpenRouter-Title`, still sent for compatibility.
Map<String, String> openRouterAttributionHeaders(
        {String categories = kOpenRouterCategories}) =>
    {
      'HTTP-Referer': kOpenRouterReferer,
      'X-OpenRouter-Title': kOpenRouterTitle,
      'X-Title': kOpenRouterTitle,
      'X-OpenRouter-Categories': categories,
    };
