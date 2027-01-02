import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../app/widgets.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../theme/luma_theme.dart';
import 'music_mini_player.dart';
import 'music_player_repository.dart';
import 'music_player_scope.dart';
import 'music_store.dart';
import 'music_track.dart';

enum _MusicSection { allSongs, artists, albums, playlists, folders }

/// The Music Player plugin page: a searchable, sortable library with the
/// Gallery-style collections (All songs, Artists, Albums, Playlists,
/// Folders). Playback itself lives in the app-level repository — this
/// page only drives it and shows an in-page now-playing bar.
class MusicPlayerPage extends StatefulWidget {
  const MusicPlayerPage({super.key});

  @override
  State<MusicPlayerPage> createState() => _MusicPlayerPageState();
}

class _MusicPlayerPageState extends State<MusicPlayerPage> {
  final _searchController = TextEditingController();
  MusicSort _sort = MusicSort.title;
  _MusicSection _section = _MusicSection.allSongs;

  String? _drillArtist;
  String? _drillAlbumKey;
  String? _drillFolder;
  String? _drillPlaylistId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      MusicPlayerScope.of(context).initialise();
    });
    _searchController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _selectSection(_MusicSection section) {
    setState(() {
      _section = section;
      _drillArtist = null;
      _drillAlbumKey = null;
      _drillFolder = null;
      _drillPlaylistId = null;
    });
  }

  /// Search filter + chosen sort applied to [source].
  List<MusicTrack> _visible(MusicPlayerRepository repo, List<MusicTrack> source) {
    final query = _searchController.text.trim().toLowerCase();
    final filtered = query.isEmpty
        ? source
        : [
            for (final t in source)
              if (t.title.toLowerCase().contains(query) ||
                  t.artist.toLowerCase().contains(query) ||
                  t.album.toLowerCase().contains(query))
                t,
          ];
    return sortMusicTracks(filtered, _sort);
  }

  String _artistLabel(L t, String artist) =>
      artist.isEmpty ? t.musicUnknownArtist : artist;

  String _albumLabel(L t, String album) =>
      album.isEmpty ? t.musicUnknownAlbum : album;

  @override
  Widget build(BuildContext context) {
    final repo = MusicPlayerScope.of(context);
    final luma = context.luma;
    final t = L.of(context);
    final phone = context.isPhoneWidth;

    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        return Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                phone ? 12 : 20,
                14,
                phone ? 12 : 20,
                8,
              ),
              child: _header(context, repo),
            ),
            if (repo.isScanning)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  children: [
                    LinearProgressIndicator(
                      backgroundColor: luma.surfaceHover,
                      valueColor: AlwaysStoppedAnimation(luma.accent),
                    ),
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${t.musicScanning} ${repo.scannedCount}',
                        style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
                      ),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: EdgeInsets.fromLTRB(phone ? 12 : 20, 6, phone ? 12 : 20, 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: LumaSegmentedTabs(
                  scrollable: true,
                  tabs: [
                    t.musicAllSongs,
                    t.musicArtists,
                    t.musicAlbums,
                    t.musicPlaylists,
                    t.musicFolders,
                  ],
                  selectedIndex: _section.index,
                  onSelect: (i) => _selectSection(_MusicSection.values[i]),
                ),
              ),
            ),
            Expanded(child: _body(context, repo)),
            _PageNowPlayingBar(repo: repo, store: repo.store),
          ],
        );
      },
    );
  }

  Widget _header(BuildContext context, MusicPlayerRepository repo) {
    final luma = context.luma;
    final t = L.of(context);
    String sortLabel(MusicSort s) => switch (s) {
          MusicSort.title => t.musicSortTitle,
          MusicSort.artist => t.musicSortArtist,
          MusicSort.album => t.musicSortAlbum,
          MusicSort.dateAdded => t.musicSortDateAdded,
          MusicSort.recentlyPlayed => t.musicSortRecentlyPlayed,
        };
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _searchController,
            decoration: InputDecoration(
              hintText: t.musicSearchHint,
              prefixIcon: Icon(Icons.search_rounded, color: luma.textMuted),
              filled: true,
              fillColor: luma.surfaceHover,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: luma.accent),
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
              isDense: true,
            ),
          ),
        ),
        PopupMenuButton<MusicSort>(
          tooltip: t.musicSort,
          initialValue: _sort,
          onSelected: (s) => setState(() => _sort = s),
          icon: Icon(Icons.sort_rounded, color: luma.textSecondary),
          itemBuilder: (context) => [
            for (final s in MusicSort.values)
              PopupMenuItem<MusicSort>(
                value: s,
                child: Row(
                  children: [
                    SizedBox(
                      width: 24,
                      child: _sort == s
                          ? Icon(Icons.check_rounded,
                              size: 16, color: luma.accent)
                          : null,
                    ),
                    Text(sortLabel(s)),
                  ],
                ),
              ),
          ],
        ),
        IconButton(
          tooltip: t.musicRescan,
          onPressed: repo.isScanning ? null : repo.refresh,
          icon: repo.isScanning
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    valueColor: AlwaysStoppedAnimation(luma.accent),
                  ),
                )
              : Icon(Icons.refresh_rounded, color: luma.textSecondary),
        ),
        if (repo.supportsCustomFolders)
          IconButton(
            tooltip: t.musicFolderListTitle,
            onPressed: () => _showFoldersDialog(context, repo),
            icon: Icon(Icons.folder_open_outlined, color: luma.textSecondary),
          ),
      ],
    );
  }

  Widget _body(BuildContext context, MusicPlayerRepository repo) {
    final t = L.of(context);

    if (repo.status == MusicStatus.askingAccess ||
        (repo.status == MusicStatus.idle && repo.tracks.isEmpty)) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(strokeWidth: 2.4),
            const SizedBox(height: 14),
            Text(t.musicScanning,
                style: TextStyle(color: context.luma.textSecondary)),
          ],
        ),
      );
    }

    if (repo.status == MusicStatus.noAccess) {
      return LumaEmptyState(
        icon: Icons.library_music_outlined,
        title: t.musicPermissionTitle,
        subtitle: t.musicPermissionBody,
        action: LumaPrimaryButton(
          label: t.musicOpenSettings,
          icon: Icons.open_in_new_rounded,
          onTap: repo.openSettings,
        ),
      );
    }

    if (repo.tracks.isEmpty && !repo.isScanning) {
      return LumaEmptyState(
        icon: Icons.music_off_rounded,
        title: t.musicNoMusicTitle,
        subtitle: t.musicNoMusicBody,
        action: Wrap(
          spacing: 10,
          children: [
            LumaGhostButton(
              label: t.musicRescan,
              icon: Icons.refresh_rounded,
              onTap: repo.refresh,
            ),
            if (repo.supportsCustomFolders)
              LumaPrimaryButton(
                label: t.musicAddFolder,
                icon: Icons.create_new_folder_outlined,
                onTap: () => _addFolder(context, repo),
              ),
          ],
        ),
      );
    }

    return switch (_section) {
      _MusicSection.allSongs =>
        _trackList(context, repo, _visible(repo, repo.tracks), showPlayAll: true),
      _MusicSection.artists => _artistsView(context, repo),
      _MusicSection.albums => _albumsView(context, repo),
      _MusicSection.playlists => _playlistsView(context, repo),
      _MusicSection.folders => _foldersView(context, repo),
    };
  }

  // -------------------------------------------------------------- lists

  Widget _trackList(
    BuildContext context,
    MusicPlayerRepository repo,
    List<MusicTrack> tracks, {
    bool showPlayAll = false,
    String? playlistId,
    Widget? header,
  }) {
    final luma = context.luma;
    final t = L.of(context);
    if (tracks.isEmpty && header == null) {
      return Center(
        child: Text(t.musicSongsCount(0),
            style: TextStyle(color: luma.textSecondary)),
      );
    }
    return Column(
      children: [
        if (showPlayAll && tracks.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 6),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Text(
                  t.musicSongsCount(tracks.length),
                  style: TextStyle(color: luma.textMuted, fontSize: 12.5),
                ),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    TextButton.icon(
                      onPressed: () => repo.playQueue(tracks, 0),
                      icon: const Icon(Icons.play_arrow_rounded, size: 18),
                      label: Text(t.musicPlayAll),
                    ),
                    TextButton.icon(
                      onPressed: () async {
                        await repo.playQueue(tracks, 0);
                        repo.setShuffle(true);
                      },
                      icon: const Icon(Icons.shuffle_rounded, size: 16),
                      label: Text(t.musicShuffleAll),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ?header,
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
            itemCount: tracks.length,
            itemBuilder: (context, index) => _trackTile(
              context,
              repo,
              tracks[index],
              queueTracks: tracks,
              queueIndex: index,
              playlistId: playlistId,
            ),
          ),
        ),
      ],
    );
  }

  Widget _trackTile(
    BuildContext context,
    MusicPlayerRepository repo,
    MusicTrack track, {
    required List<MusicTrack> queueTracks,
    required int queueIndex,
    String? playlistId,
  }) {
    final luma = context.luma;
    final t = L.of(context);
    final isCurrent = repo.currentTrack?.path == track.path &&
        repo.queue.any((q) => q.path == track.path) &&
        repo.currentTrack != null;
    final unplayable = repo.isUnplayable(track.path);
    final duration = formatMusicDuration(track.duration);
    final subtitleParts = [
      _artistLabel(t, track.artist),
      _albumLabel(t, track.album),
      if (duration.isNotEmpty) duration,
    ];
    return ListTile(
      leading: MusicCover(track: track, store: repo.store, size: 46),
      title: Row(
        children: [
          Expanded(
            child: Text(
              track.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: unplayable ? luma.danger : luma.textPrimary,
                fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
          if (unplayable) ...[
            Icon(Icons.error_outline_rounded, size: 16, color: luma.danger),
            const SizedBox(width: 4),
          ],
          if (isCurrent && repo.isPlaying)
            Icon(Icons.equalizer_rounded, size: 16, color: luma.accent),
        ],
      ),
      subtitle: Text(
        unplayable ? t.musicCannotPlay : subtitleParts.join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: unplayable ? luma.danger : luma.textSecondary,
          fontSize: 12.5,
        ),
      ),
      trailing: PopupMenuButton<String>(
        onSelected: (value) {
          switch (value) {
            case 'playNext':
              repo.playNext(track);
            case 'addPlaylist':
              _showAddToPlaylist(context, repo, track);
            case 'removePlaylist':
              if (playlistId != null) {
                repo.removeFromPlaylist(playlistId, track.path);
              }
          }
        },
        itemBuilder: (context) => [
          PopupMenuItem(value: 'playNext', child: Text(t.musicNextTrack)),
          PopupMenuItem(
              value: 'addPlaylist', child: Text(t.musicAddToPlaylist)),
          if (playlistId != null)
            PopupMenuItem(
              value: 'removePlaylist',
              child: Text(t.musicRemoveFromPlaylist),
            ),
        ],
      ),
      onTap: () => repo.playQueue(queueTracks, queueIndex),
    );
  }

  Widget _drillHeader(
    BuildContext context, {
    required String title,
    String? subtitle,
    List<Widget> actions = const [],
  }) {
    final luma = context.luma;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 2, 12, 4),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            color: luma.textPrimary,
            onPressed: () => setState(() {
              _drillArtist = null;
              _drillAlbumKey = null;
              _drillFolder = null;
              _drillPlaylistId = null;
            }),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
                  ),
              ],
            ),
          ),
          ...actions,
        ],
      ),
    );
  }

  // ------------------------------------------------------------ artists

  Widget _artistsView(BuildContext context, MusicPlayerRepository repo) {
    final t = L.of(context);
    final luma = context.luma;
    if (_drillArtist != null) {
      final artist = _drillArtist!;
      final tracks = _visible(repo, [
        for (final tr in repo.tracks)
          if (tr.artist == artist) tr,
      ]);
      return _trackList(
        context,
        repo,
        tracks,
        header: _drillHeader(
          context,
          title: _artistLabel(t, artist),
          subtitle: t.musicSongsCount(tracks.length),
        ),
      );
    }
    final groups = <String, int>{};
    for (final track in repo.tracks) {
      groups[track.artist] = (groups[track.artist] ?? 0) + 1;
    }
    final artists = groups.keys.toList()
      ..sort((a, b) => _artistLabel(t, a)
          .toLowerCase()
          .compareTo(_artistLabel(t, b).toLowerCase()));
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
      itemCount: artists.length,
      itemBuilder: (context, index) {
        final artist = artists[index];
        return ListTile(
          leading: CircleAvatar(
            backgroundColor: luma.accentSubtle,
            child: Icon(Icons.person_rounded, color: luma.accent, size: 20),
          ),
          title: Text(
            _artistLabel(t, artist),
            style: TextStyle(color: luma.textPrimary, fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            t.musicSongsCount(groups[artist] ?? 0),
            style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
          ),
          trailing: Icon(Icons.chevron_right_rounded, color: luma.textMuted),
          onTap: () => setState(() => _drillArtist = artist),
        );
      },
    );
  }

  // ------------------------------------------------------------- albums

  Widget _albumsView(BuildContext context, MusicPlayerRepository repo) {
    final t = L.of(context);
    final luma = context.luma;
    if (_drillAlbumKey != null) {
      final sep = _drillAlbumKey!.indexOf('\x00');
      final artist = _drillAlbumKey!.substring(0, sep);
      final album = _drillAlbumKey!.substring(sep + 1);
      final tracks = _visible(repo, [
        for (final tr in repo.tracks)
          if (tr.artist == artist && tr.album == album) tr,
      ]);
      return _trackList(
        context,
        repo,
        tracks,
        header: _drillHeader(
          context,
          title: _albumLabel(t, album),
          subtitle: _artistLabel(t, artist),
        ),
      );
    }
    final groups = <String, List<MusicTrack>>{};
    for (final track in repo.tracks) {
      groups.putIfAbsent('${track.artist}\x00${track.album}', () => []).add(track);
    }
    final keys = groups.keys.toList()
      ..sort((a, b) {
        final ai = a.indexOf('\x00');
        final bi = b.indexOf('\x00');
        final byAlbum = _albumLabel(t, a.substring(ai + 1))
            .toLowerCase()
            .compareTo(_albumLabel(t, b.substring(bi + 1)).toLowerCase());
        if (byAlbum != 0) return byAlbum;
        return _artistLabel(t, a.substring(0, ai))
            .toLowerCase()
            .compareTo(_artistLabel(t, b.substring(0, bi)).toLowerCase());
      });
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
      itemCount: keys.length,
      itemBuilder: (context, index) {
        final key = keys[index];
        final sep = key.indexOf('\x00');
        final artist = key.substring(0, sep);
        final album = key.substring(sep + 1);
        final tracks = groups[key]!;
        final coverTrack =
            tracks.firstWhere((tr) => tr.hasCover, orElse: () => tracks.first);
        return ListTile(
          leading: MusicCover(track: coverTrack, store: repo.store, size: 48),
          title: Text(
            _albumLabel(t, album),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: luma.textPrimary, fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            '${_artistLabel(t, artist)} · ${t.musicSongsCount(tracks.length)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
          ),
          trailing: Icon(Icons.chevron_right_rounded, color: luma.textMuted),
          onTap: () => setState(() => _drillAlbumKey = key),
        );
      },
    );
  }

  // ----------------------------------------------------------- playlists

  Widget _playlistsView(BuildContext context, MusicPlayerRepository repo) {
    final t = L.of(context);
    final luma = context.luma;
    final playlistId = _drillPlaylistId;
    if (playlistId != null) {
      final playlist = repo.playlistById(playlistId);
      if (playlist == null) {
        return Center(
          child: Text(t.musicQueueEmpty,
              style: TextStyle(color: luma.textSecondary)),
        );
      }
      return _playlistDetail(context, repo, playlist);
    }

    final playlists = repo.playlists;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 12, 6),
          child: Row(
            children: [
              const Spacer(),
              TextButton.icon(
                onPressed: () => _createPlaylist(context, repo),
                icon: const Icon(Icons.playlist_add_rounded, size: 18),
                label: Text(t.musicNewPlaylist),
              ),
            ],
          ),
        ),
        Expanded(
          child: playlists.isEmpty
              ? LumaEmptyState(
                  icon: Icons.queue_music_rounded,
                  title: t.musicPlaylists,
                  subtitle: t.musicNoPlaylists,
                  action: LumaPrimaryButton(
                    label: t.musicNewPlaylist,
                    icon: Icons.add_rounded,
                    onTap: () => _createPlaylist(context, repo),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                  itemCount: playlists.length,
                  itemBuilder: (context, index) {
                    final playlist = playlists[index];
                    final tracks = repo.playlistTracks(playlist);
                    return ListTile(
                      leading: tracks.isEmpty
                          ? MusicCover(
                              track: MusicTrack(
                                path: '',
                                title: '',
                                artist: '',
                                album: '',
                                folder: '',
                              ),
                              store: repo.store,
                              size: 48,
                            )
                          : MusicCover(
                              track: tracks.first,
                              store: repo.store,
                              size: 48,
                            ),
                      title: Text(
                        playlist.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: luma.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        t.musicSongsCount(playlist.trackPaths.length),
                        style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
                      ),
                      trailing: PopupMenuButton<String>(
                        onSelected: (value) {
                          switch (value) {
                            case 'rename':
                              _renamePlaylist(context, repo, playlist);
                            case 'delete':
                              _deletePlaylist(context, repo, playlist);
                          }
                        },
                        itemBuilder: (context) => [
                          PopupMenuItem(
                              value: 'rename', child: Text(t.musicRename)),
                          PopupMenuItem(
                              value: 'delete', child: Text(t.musicDelete)),
                        ],
                      ),
                      onTap: () =>
                          setState(() => _drillPlaylistId = playlist.id),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _playlistDetail(
    BuildContext context,
    MusicPlayerRepository repo,
    MusicPlaylist playlist,
  ) {
    final t = L.of(context);
    final luma = context.luma;
    final tracks = repo.playlistTracks(playlist);
    return Column(
      children: [
        _drillHeader(
          context,
          title: playlist.name,
          subtitle: t.musicSongsCount(tracks.length),
          actions: [
            if (tracks.isNotEmpty)
              IconButton(
                tooltip: t.musicPlayAll,
                icon: Icon(Icons.play_circle_filled_rounded,
                    color: luma.accent, size: 28),
                onPressed: () => repo.playPlaylist(playlist),
              ),
            PopupMenuButton<String>(
              onSelected: (value) {
                switch (value) {
                  case 'rename':
                    _renamePlaylist(context, repo, playlist);
                  case 'delete':
                    _deletePlaylist(context, repo, playlist);
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(value: 'rename', child: Text(t.musicRename)),
                PopupMenuItem(value: 'delete', child: Text(t.musicDelete)),
              ],
            ),
          ],
        ),
        Expanded(
          child: tracks.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      t.musicPlaylistEmpty,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: luma.textSecondary),
                    ),
                  ),
                )
              : ReorderableListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                  itemCount: tracks.length,
                  onReorderItem: (from, to) =>
                      repo.moveInPlaylist(playlist.id, from, to),
                  itemBuilder: (context, index) {
                    final track = tracks[index];
                    return Row(
                      key: ValueKey('${playlist.id}:${track.path}:$index'),
                      children: [
                        ReorderableDragStartListener(
                          index: index,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Icon(
                              Icons.drag_handle_rounded,
                              color: luma.textMuted,
                              size: 20,
                            ),
                          ),
                        ),
                        Expanded(
                          child: _trackTile(
                            context,
                            repo,
                            track,
                            queueTracks: tracks,
                            queueIndex: index,
                            playlistId: playlist.id,
                          ),
                        ),
                      ],
                    );
                  },
                ),
        ),
      ],
    );
  }

  // ------------------------------------------------------------- folders

  Widget _foldersView(BuildContext context, MusicPlayerRepository repo) {
    final t = L.of(context);
    final luma = context.luma;
    if (_drillFolder != null) {
      final folder = _drillFolder!;
      final tracks = _visible(repo, [
        for (final tr in repo.tracks)
          if (tr.folder == folder) tr,
      ]);
      return _trackList(
        context,
        repo,
        tracks,
        header: _drillHeader(
          context,
          title: folder.isEmpty ? t.musicFolders : folder,
          subtitle: t.musicSongsCount(tracks.length),
        ),
      );
    }
    final groups = <String, int>{};
    for (final track in repo.tracks) {
      groups[track.folder] = (groups[track.folder] ?? 0) + 1;
    }
    final folders = groups.keys.toList()..sort();
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
      itemCount: folders.length,
      itemBuilder: (context, index) {
        final folder = folders[index];
        return ListTile(
          leading: CircleAvatar(
            backgroundColor: luma.accentSubtle,
            child: Icon(Icons.folder_rounded, color: luma.accent, size: 20),
          ),
          title: Text(
            folder.isEmpty ? t.musicFolders : folder,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: luma.textPrimary, fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            t.musicSongsCount(groups[folder] ?? 0),
            style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
          ),
          trailing: Icon(Icons.chevron_right_rounded, color: luma.textMuted),
          onTap: () => setState(() => _drillFolder = folder),
        );
      },
    );
  }

  // ------------------------------------------------------------- dialogs

  Future<String?> _nameDialog(
    BuildContext context, {
    required String title,
    required String confirmLabel,
    String initial = '',
  }) {
    final t = L.of(context);
    final controller = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: lumaDialogWidth(context, 360),
          child: TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(hintText: t.musicPlaylistNameHint),
            onSubmitted: (value) {
              if (value.trim().isNotEmpty) Navigator.of(context).pop(value.trim());
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(t.musicCancel),
          ),
          FilledButton(
            onPressed: () {
              final value = controller.text.trim();
              if (value.isNotEmpty) Navigator.of(context).pop(value);
            },
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
  }

  Future<void> _createPlaylist(
    BuildContext context,
    MusicPlayerRepository repo,
  ) async {
    final t = L.of(context);
    final name = await _nameDialog(
      context,
      title: t.musicNewPlaylist,
      confirmLabel: t.musicCreate,
    );
    if (name == null || !mounted) return;
    repo.createPlaylist(name);
  }

  Future<void> _renamePlaylist(
    BuildContext context,
    MusicPlayerRepository repo,
    MusicPlaylist playlist,
  ) async {
    final t = L.of(context);
    final name = await _nameDialog(
      context,
      title: t.musicRenamePlaylist,
      confirmLabel: t.musicRename,
      initial: playlist.name,
    );
    if (name == null || !mounted) return;
    repo.renamePlaylist(playlist.id, name);
  }

  Future<void> _deletePlaylist(
    BuildContext context,
    MusicPlayerRepository repo,
    MusicPlaylist playlist,
  ) async {
    final t = L.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(playlist.name),
        content: Text(t.musicDeletePlaylistConfirm(playlist.name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(t.musicCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(t.musicDelete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    repo.deletePlaylist(playlist.id);
    if (_drillPlaylistId == playlist.id) {
      setState(() => _drillPlaylistId = null);
    }
  }

  Future<void> _showAddToPlaylist(
    BuildContext context,
    MusicPlayerRepository repo,
    MusicTrack track,
  ) async {
    final t = L.of(context);
    final luma = context.luma;
    final chosen = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.musicAddToPlaylist),
        content: SizedBox(
          width: lumaDialogWidth(context, 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final playlist in repo.playlists)
                ListTile(
                  leading: Icon(Icons.queue_music_rounded, color: luma.accent),
                  title: Text(playlist.name),
                  subtitle: Text(t.musicSongsCount(playlist.trackPaths.length)),
                  onTap: () => Navigator.of(context).pop(playlist.id),
                ),
              ListTile(
                leading: Icon(Icons.add_rounded, color: luma.accent),
                title: Text(t.musicNewPlaylist),
                onTap: () => Navigator.of(context).pop('__new__'),
              ),
            ],
          ),
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    var playlistId = chosen;
    MusicPlaylist? playlist = repo.playlistById(chosen);
    if (chosen == '__new__') {
      if (!context.mounted) return;
      final name = await _nameDialog(
        context,
        title: t.musicNewPlaylist,
        confirmLabel: t.musicCreate,
      );
      if (name == null || !mounted) return;
      playlist = repo.createPlaylist(name);
      playlistId = playlist.id;
    }
    if (playlist == null) return;
    repo.addToPlaylist(playlistId, track.path);
    if (!mounted || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(t.musicAddedToPlaylist(track.title, playlist.name))),
    );
  }

  Future<void> _addFolder(
    BuildContext context,
    MusicPlayerRepository repo,
  ) async {
    final t = L.of(context);
    final path = await FilePicker.getDirectoryPath(dialogTitle: t.musicAddFolder);
    if (path == null || !mounted) return;
    await repo.addFolder(path);
  }

  Future<void> _showFoldersDialog(
    BuildContext context,
    MusicPlayerRepository repo,
  ) async {
    final t = L.of(context);
    final luma = context.luma;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.musicFolderListTitle),
        content: SizedBox(
          width: lumaDialogWidth(context, 440),
          child: ListenableBuilder(
            listenable: repo,
            builder: (context, _) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.musicDefaultFoldersHint,
                  style: TextStyle(color: luma.textSecondary, fontSize: 13),
                ),
                const SizedBox(height: 10),
                for (final root in repo.customRoots)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading:
                        Icon(Icons.folder_rounded, color: luma.accent),
                    title: Text(root, maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: IconButton(
                      tooltip: t.musicRemoveFolder,
                      icon: Icon(Icons.close_rounded, color: luma.textMuted),
                      onPressed: () => repo.removeFolder(root),
                    ),
                  ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: LumaGhostButton(
                    label: t.musicAddFolder,
                    icon: Icons.create_new_folder_outlined,
                    onTap: () => _addFolder(context, repo),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(t.musicCancel),
          ),
        ],
      ),
    );
  }
}

/// The in-page now-playing bar (the shell's mini-player hides itself on
/// this page, so the page carries its own).
class _PageNowPlayingBar extends StatelessWidget {
  const _PageNowPlayingBar({required this.repo, required this.store});

  final MusicPlayerRepository repo;
  final MusicStore store;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        if (!repo.hasQueue) return const SizedBox.shrink();
        final luma = context.luma;
        final t = L.of(context);
        final track = repo.currentTrack!;
        final unplayable = repo.isUnplayable(track.path);
        final durationMs = repo.duration.inMilliseconds;
        final progress = durationMs <= 0
            ? 0.0
            : (repo.position.inMilliseconds / durationMs).clamp(0.0, 1.0);
        return Container(
          decoration: BoxDecoration(
            color: luma.surface,
            border: Border(top: BorderSide(color: luma.border)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LinearProgressIndicator(
                value: progress,
                minHeight: 2.5,
                backgroundColor: luma.surfaceHover,
                valueColor: AlwaysStoppedAnimation(luma.accent),
              ),
              InkWell(
                onTap: () => showMusicNowPlaying(context, repo, store),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 8, 10),
                  child: Row(
                    children: [
                      MusicCover(track: track, store: store, size: 44),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              track.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: luma.textPrimary,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              unplayable
                                  ? t.musicCannotPlay
                                  : [
                                      if (track.artist.isNotEmpty) track.artist,
                                      if (track.album.isNotEmpty) track.album,
                                    ].join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: unplayable
                                    ? luma.danger
                                    : luma.textSecondary,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!context.isPhoneWidth)
                        IconButton(
                          tooltip: t.musicPreviousTrack,
                          onPressed: repo.previous,
                          icon: Icon(
                            Icons.skip_previous_rounded,
                            color: luma.textPrimary,
                          ),
                        ),
                      IconButton(
                        tooltip: repo.isPlaying ? t.musicPause : t.musicPlay,
                        visualDensity: context.isPhoneWidth
                            ? VisualDensity.compact
                            : VisualDensity.standard,
                        onPressed: repo.togglePlayPause,
                        icon: Icon(
                          repo.isPlaying
                              ? Icons.pause_circle_filled_rounded
                              : Icons.play_circle_filled_rounded,
                          color: luma.accent,
                          size: 36,
                        ),
                      ),
                      IconButton(
                        tooltip: t.musicNextTrack,
                        visualDensity: context.isPhoneWidth
                            ? VisualDensity.compact
                            : VisualDensity.standard,
                        onPressed: repo.next,
                        icon: Icon(
                          Icons.skip_next_rounded,
                          color: luma.textPrimary,
                        ),
                      ),
                      if (!context.isPhoneWidth)
                        IconButton(
                          tooltip: t.musicQueue,
                          onPressed: () =>
                              showMusicNowPlaying(context, repo, store),
                          icon: Icon(
                            Icons.queue_music_rounded,
                            color: luma.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
