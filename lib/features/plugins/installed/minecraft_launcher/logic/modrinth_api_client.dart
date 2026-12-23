import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../../../l10n/current_l.dart';
import 'browse_filters.dart';

class ModrinthApiException implements Exception {
  ModrinthApiException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Sort orders Modrinth's search accepts, in the order its own site shows
/// them. The key goes straight into the `index` query parameter; show
/// [modrinthSortLabel] to the user.
const modrinthSortIndexes = {
  'relevance': 'relevance',
  'downloads': 'downloads',
  'follows': 'follows',
  'newest': 'newest',
  'updated': 'updated',
};

/// The display name of a [modrinthSortIndexes] key, in the app language.
String modrinthSortLabel(String index) => switch (index) {
      'downloads' => currentL.mcSortDownloads,
      'follows' => currentL.mcSortFollows,
      'newest' => currentL.mcSortNewest,
      'updated' => currentL.mcSortRecentlyUpdated,
      _ => currentL.mcSortRelevance,
    };

class ModrinthSearchHit {
  ModrinthSearchHit({
    required this.projectId,
    required this.slug,
    required this.title,
    required this.description,
    required this.iconUrl,
    required this.downloads,
    required this.follows,
    required this.projectType,
    required this.categories,
    required this.displayCategories,
    required this.author,
    required this.dateModified,
    required this.gallery,
    required this.featuredGallery,
    required this.color,
    required this.clientSide,
    required this.serverSide,
    required this.gameVersions,
  });

  final String projectId;
  final String slug;
  final String title;
  final String description;
  final String? iconUrl;
  final int downloads;
  final int follows;
  final String projectType; // mod | resourcepack | shader | datapack | modpack
  final List<String> categories;

  /// The subset Modrinth actually prints on a card — `categories` also holds
  /// loader tags (`fabric`, `forge`, …) that would just be noise there.
  final List<String> displayCategories;
  final String? author;
  final DateTime? dateModified;
  final List<String> gallery;
  final String? featuredGallery;

  /// Modrinth's own accent colour for the project, sampled from its icon and
  /// served as a packed RGB int.
  final int? color;
  final String clientSide; // required | optional | unsupported | unknown
  final String serverSide;
  final List<String> gameVersions;

  /// Modrinth calls a data pack a mod, and tags it with every loader its mod
  /// version runs on. Only the subjects are left here.
  factory ModrinthSearchHit.dataPack(Map<String, dynamic> json) {
    final subjects = {
      for (final group in modrinthFilterGroups('datapack'))
        for (final option in group.options) option.id,
    };
    List<String> only(String key) => [
          for (final tag in (json[key] as List?) ?? const [])
            if (subjects.contains(tag)) tag as String,
        ];
    return ModrinthSearchHit.fromJson({
      ...json,
      'project_type': 'datapack',
      'categories': only('categories'),
      'display_categories': only('display_categories'),
    });
  }

  factory ModrinthSearchHit.fromJson(Map<String, dynamic> json) => ModrinthSearchHit(
        projectId: json['project_id'] as String,
        slug: json['slug'] as String? ?? json['project_id'] as String,
        title: json['title'] as String? ?? currentL.commonUntitled,
        description: json['description'] as String? ?? '',
        iconUrl: _nonEmpty(json['icon_url'] as String?),
        downloads: (json['downloads'] as num?)?.toInt() ?? 0,
        follows: (json['follows'] as num?)?.toInt() ?? 0,
        projectType: json['project_type'] as String? ?? 'mod',
        categories: (json['categories'] as List?)?.cast<String>() ?? const [],
        displayCategories:
            (json['display_categories'] as List?)?.cast<String>() ?? const [],
        author: _nonEmpty(json['author'] as String?),
        dateModified: DateTime.tryParse(json['date_modified'] as String? ?? ''),
        gallery: (json['gallery'] as List?)?.cast<String>() ?? const [],
        featuredGallery: _nonEmpty(json['featured_gallery'] as String?),
        color: (json['color'] as num?)?.toInt(),
        clientSide: json['client_side'] as String? ?? 'unknown',
        serverSide: json['server_side'] as String? ?? 'unknown',
        gameVersions: (json['versions'] as List?)?.cast<String>() ?? const [],
      );
}

class ModrinthSearchResult {
  ModrinthSearchResult({required this.hits, required this.totalHits});
  final List<ModrinthSearchHit> hits;
  final int totalHits;
}

/// One image from a project's gallery, with the caption Modrinth prints
/// underneath it.
class ModrinthGalleryImage {
  ModrinthGalleryImage({
    required this.url,
    required this.title,
    required this.description,
    required this.featured,
  });
  final String url;
  final String? title;
  final String? description;
  final bool featured;

  factory ModrinthGalleryImage.fromJson(Map<String, dynamic> json) =>
      ModrinthGalleryImage(
        url: json['url'] as String,
        title: _nonEmpty(json['title'] as String?),
        description: _nonEmpty(json['description'] as String?),
        featured: json['featured'] as bool? ?? false,
      );
}

class ModrinthProject {
  ModrinthProject({
    required this.id,
    required this.slug,
    required this.title,
    required this.description,
    required this.body,
    required this.iconUrl,
    required this.downloads,
    required this.followers,
    required this.gameVersions,
    required this.loaders,
    required this.sourceUrl,
    required this.issuesUrl,
    required this.wikiUrl,
    required this.discordUrl,
    required this.gallery,
    required this.categories,
    required this.projectType,
    required this.clientSide,
    required this.serverSide,
    required this.licenseName,
    required this.licenseUrl,
    required this.published,
    required this.updated,
    required this.color,
    this.pageUrl,
  });

  final String id;
  final String slug;
  final String title;
  final String description;
  final String body;

  /// The project's public page when it lives somewhere other than Modrinth;
  /// null means [ModrinthApiClient.projectUrl] builds it.
  final String? pageUrl;
  final String? iconUrl;
  final int downloads;
  final int followers;
  final List<String> gameVersions;
  final List<String> loaders;
  final String? sourceUrl;
  final String? issuesUrl;
  final String? wikiUrl;
  final String? discordUrl;
  final List<ModrinthGalleryImage> gallery;
  final List<String> categories;
  final String projectType;
  final String clientSide;
  final String serverSide;
  final String? licenseName;
  final String? licenseUrl;
  final DateTime? published;
  final DateTime? updated;
  final int? color;

  /// The gallery in the order Modrinth's carousel uses: featured shot first.
  List<ModrinthGalleryImage> get orderedGallery {
    final sorted = [...gallery];
    sorted.sort((a, b) {
      if (a.featured == b.featured) return 0;
      return a.featured ? -1 : 1;
    });
    return sorted;
  }

  factory ModrinthProject.fromJson(Map<String, dynamic> json) {
    final license = json['license'] as Map<String, dynamic>?;
    return ModrinthProject(
      id: json['id'] as String,
      slug: json['slug'] as String,
      title: json['title'] as String,
      description: json['description'] as String? ?? '',
      body: json['body'] as String? ?? '',
      iconUrl: _nonEmpty(json['icon_url'] as String?),
      downloads: (json['downloads'] as num?)?.toInt() ?? 0,
      followers: (json['followers'] as num?)?.toInt() ?? 0,
      gameVersions: (json['game_versions'] as List?)?.cast<String>() ?? const [],
      loaders: (json['loaders'] as List?)?.cast<String>() ?? const [],
      sourceUrl: _nonEmpty(json['source_url'] as String?),
      issuesUrl: _nonEmpty(json['issues_url'] as String?),
      wikiUrl: _nonEmpty(json['wiki_url'] as String?),
      discordUrl: _nonEmpty(json['discord_url'] as String?),
      gallery: ((json['gallery'] as List?) ?? const [])
          .map((e) => ModrinthGalleryImage.fromJson(e as Map<String, dynamic>))
          .toList(),
      categories: [
        ...((json['categories'] as List?)?.cast<String>() ?? const []),
        ...((json['additional_categories'] as List?)?.cast<String>() ?? const []),
      ],
      projectType: json['project_type'] as String? ?? 'mod',
      clientSide: json['client_side'] as String? ?? 'unknown',
      serverSide: json['server_side'] as String? ?? 'unknown',
      licenseName: _nonEmpty(license?['name'] as String?) ??
          _nonEmpty(license?['id'] as String?),
      licenseUrl: _nonEmpty(license?['url'] as String?),
      published: DateTime.tryParse(json['published'] as String? ?? ''),
      updated: DateTime.tryParse(json['updated'] as String? ?? ''),
      color: (json['color'] as num?)?.toInt(),
    );
  }
}

/// A member of a project's team — the project endpoint itself carries no
/// author name, so the detail page's `by <owner>` line comes from here.
class ModrinthTeamMember {
  ModrinthTeamMember({
    required this.username,
    required this.role,
    required this.avatarUrl,
  });
  final String username;
  final String role;
  final String? avatarUrl;

  factory ModrinthTeamMember.fromJson(Map<String, dynamic> json) {
    final user = (json['user'] as Map<String, dynamic>?) ?? const {};
    return ModrinthTeamMember(
      username: user['username'] as String? ?? '',
      role: json['role'] as String? ?? '',
      avatarUrl: _nonEmpty(user['avatar_url'] as String?),
    );
  }
}

class ModrinthVersionFile {
  ModrinthVersionFile({
    required this.url,
    required this.filename,
    required this.sha1,
    required this.size,
    required this.primary,
  });
  final String url;
  final String filename;
  final String sha1;
  final int size;
  final bool primary;

  factory ModrinthVersionFile.fromJson(Map<String, dynamic> json) => ModrinthVersionFile(
        url: json['url'] as String,
        filename: json['filename'] as String,
        sha1: (json['hashes'] as Map<String, dynamic>?)?['sha1'] as String? ?? '',
        size: (json['size'] as num?)?.toInt() ?? 0,
        primary: json['primary'] as bool? ?? false,
      );
}

class ModrinthDependency {
  ModrinthDependency({this.versionId, this.projectId, required this.dependencyType});
  final String? versionId;
  final String? projectId;
  final String dependencyType; // required | optional | incompatible | embedded

  factory ModrinthDependency.fromJson(Map<String, dynamic> json) => ModrinthDependency(
        versionId: json['version_id'] as String?,
        projectId: json['project_id'] as String?,
        dependencyType: json['dependency_type'] as String? ?? 'optional',
      );
}

class ModrinthVersion {
  ModrinthVersion({
    required this.id,
    required this.projectId,
    required this.versionNumber,
    required this.name,
    required this.versionType,
    required this.gameVersions,
    required this.loaders,
    required this.files,
    required this.dependencies,
    required this.datePublished,
    required this.downloads,
    required this.changelog,
  });

  final String id;
  final String projectId;
  final String versionNumber;
  final String name;
  final String versionType; // release | beta | alpha
  final List<String> gameVersions;
  final List<String> loaders;
  final List<ModrinthVersionFile> files;
  final List<ModrinthDependency> dependencies;
  final DateTime datePublished;
  final int downloads;
  final String changelog;

  ModrinthVersionFile get primaryFile => files.firstWhere(
        (f) => f.primary,
        orElse: () => files.first,
      );

  factory ModrinthVersion.fromJson(Map<String, dynamic> json) => ModrinthVersion(
        id: json['id'] as String,
        projectId: json['project_id'] as String,
        versionNumber: json['version_number'] as String? ?? '',
        name: json['name'] as String? ?? '',
        versionType: json['version_type'] as String? ?? 'release',
        gameVersions: (json['game_versions'] as List?)?.cast<String>() ?? const [],
        loaders: (json['loaders'] as List?)?.cast<String>() ?? const [],
        files: ((json['files'] as List?) ?? const [])
            .map((e) => ModrinthVersionFile.fromJson(e as Map<String, dynamic>))
            .toList(),
        dependencies: ((json['dependencies'] as List?) ?? const [])
            .map((e) => ModrinthDependency.fromJson(e as Map<String, dynamic>))
            .toList(),
        datePublished:
            DateTime.tryParse(json['date_published'] as String? ?? '') ?? DateTime(2000),
        downloads: (json['downloads'] as num?)?.toInt() ?? 0,
        changelog: json['changelog'] as String? ?? '',
      );
}

String? _nonEmpty(String? value) =>
    (value == null || value.trim().isEmpty) ? null : value;

/// Thin client for Modrinth's public v2 API — read-only, no auth required.
/// Used for browsing/installing mods, resource packs, shader packs and
/// datapacks (Modrinth calls all of these "projects", distinguished by
/// `project_type`).
class ModrinthApiClient {
  ModrinthApiClient._();
  static final ModrinthApiClient instance = ModrinthApiClient._();

  static const _base = 'https://api.modrinth.com/v2';

  /// The public site, for "Open on Modrinth" links.
  static const site = 'https://modrinth.com';

  // Modrinth asks integrations to identify themselves with a descriptive
  // User-Agent rather than a registered API key for read-only usage.
  static const _headers = {'User-Agent': 'luma-app/minecraft-launcher (github.com/Hyperlinkhyper1/luma-app)'};

  /// The public page for a project. Modrinth's URL segment matches the
  /// project type for everything this launcher browses.
  static String projectUrl(String projectType, String slug) =>
      '$site/$projectType/$slug';

  /// Each list in [facets] is an "or"; the lists themselves all have to hold.
  Future<ModrinthSearchResult> search({
    String query = '',
    required String projectType, // mod | resourcepack | shader | datapack
    String? gameVersion,
    String? loader,
    String index = 'relevance',
    List<List<String>> facets = const [],
    int limit = 20,
    int offset = 0,
  }) async {
    final allFacets = [
      ['project_type:$projectType'],
      if (gameVersion != null) ['versions:$gameVersion'],
      // Shader packs are tagged with Iris or OptiFine, never with a mod loader.
      if (loader != null && projectType == 'mod') ['categories:$loader'],
      ...facets,
    ];
    final uri = Uri.parse('$_base/search').replace(queryParameters: {
      'query': query,
      'limit': '$limit',
      'offset': '$offset',
      'index': index,
      'facets': jsonEncode(allFacets),
    });
    final json = await _getJson(uri);
    return ModrinthSearchResult(
      hits: (json['hits'] as List)
          .cast<Map<String, dynamic>>()
          .map(projectType == 'datapack' ? ModrinthSearchHit.dataPack : ModrinthSearchHit.fromJson)
          .toList(),
      totalHits: (json['total_hits'] as num?)?.toInt() ?? 0,
    );
  }

  Future<ModrinthProject> getProject(String idOrSlug) async {
    final json = await _getJson(Uri.parse('$_base/project/$idOrSlug'));
    return ModrinthProject.fromJson(json);
  }

  Future<List<ModrinthTeamMember>> getProjectMembers(String idOrSlug) async {
    final list = await _getJsonList(Uri.parse('$_base/project/$idOrSlug/members'));
    return list
        .map((e) => ModrinthTeamMember.fromJson(e as Map<String, dynamic>))
        .where((m) => m.username.isNotEmpty)
        .toList();
  }

  Future<List<ModrinthVersion>> getProjectVersions(
    String idOrSlug, {
    String? gameVersion,
    String? loader,
  }) async {
    final query = <String, String>{};
    if (gameVersion != null) query['game_versions'] = jsonEncode([gameVersion]);
    if (loader != null) query['loaders'] = jsonEncode([loader]);
    final uri = Uri.parse('$_base/project/$idOrSlug/version').replace(queryParameters: query);
    final list = await _getJsonList(uri);
    return list.map((e) => ModrinthVersion.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<ModrinthVersion> getVersion(String versionId) async {
    final json = await _getJson(Uri.parse('$_base/version/$versionId'));
    return ModrinthVersion.fromJson(json);
  }

  /// Several versions in one request. Ids Modrinth doesn't know are absent.
  Future<List<ModrinthVersion>> getVersions(List<String> ids) async {
    if (ids.isEmpty) return const [];
    final uri = Uri.parse('$_base/versions').replace(queryParameters: {'ids': jsonEncode(ids)});
    final list = await _getJsonList(uri);
    return list.map((e) => ModrinthVersion.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Looks up which Modrinth version each file belongs to by its SHA-1, for
  /// files that arrived without catalogue ids (an instance imported from
  /// another launcher). Files Modrinth doesn't know are simply absent.
  Future<Map<String, ModrinthVersion>> versionsFromSha1(List<String> hashes) async {
    if (hashes.isEmpty) return const {};
    final http.Response res;
    try {
      res = await http
          .post(
            Uri.parse('$_base/version_files'),
            headers: {..._headers, 'Content-Type': 'application/json'},
            body: jsonEncode({'hashes': hashes, 'algorithm': 'sha1'}),
          )
          .timeout(const Duration(seconds: 30));
    } catch (_) {
      throw ModrinthApiException(currentL.mcModrinthUnreachable);
    }
    if (res.statusCode != 200) {
      throw ModrinthApiException(currentL.mcModrinthRequestFailed('${res.statusCode}'));
    }
    final json = jsonDecode(res.body) as Map<String, dynamic>;
    return json.map((hash, v) => MapEntry(hash, ModrinthVersion.fromJson(v as Map<String, dynamic>)));
  }

  Future<List<ModrinthProject>> getProjects(List<String> ids) async {
    if (ids.isEmpty) return const [];
    final uri = Uri.parse('$_base/projects').replace(queryParameters: {'ids': jsonEncode(ids)});
    final list = await _getJsonList(uri);
    return list.map((e) => ModrinthProject.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<Map<String, dynamic>> _getJson(Uri uri) async {
    final http.Response res;
    try {
      res = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 20));
    } catch (_) {
      throw ModrinthApiException(currentL.mcModrinthUnreachable);
    }
    if (res.statusCode != 200) {
      throw ModrinthApiException(currentL.mcModrinthRequestFailed('${res.statusCode}'));
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  Future<List<dynamic>> _getJsonList(Uri uri) async {
    final http.Response res;
    try {
      res = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 20));
    } catch (_) {
      throw ModrinthApiException(currentL.mcModrinthUnreachable);
    }
    if (res.statusCode != 200) {
      throw ModrinthApiException(currentL.mcModrinthRequestFailed('${res.statusCode}'));
    }
    return jsonDecode(res.body) as List<dynamic>;
  }
}
