import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../spotify_history.dart';
import '../spotify_models.dart';
import '../spotify_repository.dart';
import '../spotify_scope.dart';
import 'account_shared.dart';
import 'spotify_connect_dialog.dart';

class SpotifyTab extends StatefulWidget {
  const SpotifyTab({super.key});

  @override
  State<SpotifyTab> createState() => _SpotifyTabState();
}

class _SpotifyTabState extends State<SpotifyTab> {
  bool _picking = false;
  bool _showLive = false;
  String _historyRange = 'long_term';

  Future<void> _importHistory(SpotifyRepository repository) async {
    final t = L.of(context);
    setState(() => _picking = true);
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['zip', 'json'],
      );
      if (result == null || !mounted) return;
      final file = result.files.single;
      if (file.size > SpotifyHistory.maxFileBytes) {
        throw const FormatException();
      }
      await repository.importHistory(
        await file.xFile.readAsBytes(),
        zip: file.extension?.toLowerCase() == 'zip',
      );
      if (mounted) setState(() => _showLive = false);
    } on FormatException {
      _showMessage(t.spotifyHistoryInvalid);
    } catch (_) {
      _showMessage(t.spotifyHistoryImportFailed);
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _removeHistory(SpotifyRepository repository) async {
    final t = L.of(context);
    try {
      await repository.clearHistory();
    } catch (_) {
      _showMessage(t.spotifyHistoryRemoveFailed);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final repository = SpotifyScope.of(context);
    final luma = context.luma;
    final t = L.of(context);
    if (!repository.loaded) {
      return Center(child: CircularProgressIndicator(color: luma.accent));
    }
    final history = repository.history;
    final busy = _picking || repository.updatingHistory;
    final importButton = OutlinedButton.icon(
      onPressed: busy ? null : () => _importHistory(repository),
      icon: const Icon(Icons.file_upload_outlined),
      label: Text(
        history == null ? t.spotifyHistoryImport : t.spotifyHistoryReplace,
      ),
    );
    if (history != null && (!_showLive || !repository.connected)) {
      final summary = switch (_historyRange) {
        'short_term' => history.fourWeeks,
        'medium_term' => history.sixMonths,
        _ => history.all,
      };
      return ListView(
        key: const PageStorageKey('spotify-history'),
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
        children: [
          Text(
            t.spotifyHistoryLocal,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 4),
          Text(t.spotifyHistoryPrivacy),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              importButton,
              TextButton(
                onPressed: busy ? null : () => _removeHistory(repository),
                child: Text(t.spotifyHistoryRemove),
              ),
              if (repository.connected)
                TextButton(
                  onPressed: () => setState(() => _showLive = true),
                  child: Text(t.spotifyHistoryConnectedStats),
                ),
            ],
          ),
          if (busy) const LinearProgressIndicator(),
          const SizedBox(height: 16),
          Text(
            t.spotifyHistoryDates(
              formatDate(history.first.toLocal()),
              formatDate(history.last.toLocal()),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            t.spotifyHistoryRanking,
            style: TextStyle(color: luma.textMuted, fontSize: 12),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (range, label) in [
                ('short_term', t.spotifyRangeShort),
                ('medium_term', t.spotifyRangeMedium),
                ('long_term', t.spotifyHistoryAll),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: _historyRange == range,
                  onSelected: (_) => setState(() => _historyRange = range),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: AccountStatTile(
                  icon: Icons.timer_outlined,
                  label: t.spotifyHistoryMinutes,
                  value: t.spotifyMinutesShort(summary.minutes),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AccountStatTile(
                  icon: Icons.play_arrow_rounded,
                  label: t.spotifyHistoryPlays,
                  value: summary.plays.toString(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _ItemPanel(
            title: t.spotifyTopArtists,
            icon: Icons.person_outline_rounded,
            items: summary.artists,
            empty: t.spotifyNoTopArtists,
          ),
          const SizedBox(height: 14),
          _ItemPanel(
            title: t.spotifyTopTracks,
            icon: Icons.multitrack_audio_rounded,
            items: summary.tracks,
            empty: t.spotifyNoTopTracks,
          ),
          const SizedBox(height: 14),
          _ItemPanel(
            title: t.spotifyRecentlyPlayed,
            icon: Icons.history_rounded,
            items: history.recent,
            empty: t.spotifyNoRecentTracks,
          ),
        ],
      );
    }
    if (!repository.connected) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (repository.error case final error?) ...[
                  AccountNotice(message: error, tone: luma.danger),
                  const SizedBox(height: 16),
                ],
                LumaEmptyState(
                  icon: Icons.music_note_rounded,
                  title: t.spotifyEmptyTitle,
                  subtitle: t.spotifyEmptySubtitle,
                  action: LumaPrimaryButton(
                    label: t.spotifyConnectTitle,
                    icon: Icons.link_rounded,
                    onTap: () => showSpotifyConnectDialog(context),
                  ),
                ),
                const SizedBox(height: 16),
                importButton,
                const SizedBox(height: 8),
                Text(t.spotifyHistoryPrivacy, textAlign: TextAlign.center),
                if (busy) const LinearProgressIndicator(),
              ],
            ),
          ),
        ),
      );
    }

    final snapshot = repository.snapshot;
    return ListView(
      key: const PageStorageKey('spotify-live'),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: history == null
              ? importButton
              : OutlinedButton.icon(
                  onPressed: () => setState(() => _showLive = false),
                  icon: const Icon(Icons.history_rounded),
                  label: Text(t.spotifyHistoryLocal),
                ),
        ),
        if (busy) const LinearProgressIndicator(),
        const SizedBox(height: 14),
        if (repository.error case final error?) ...[
          AccountNotice(
            message: error,
            icon: Icons.error_outline_rounded,
            tone: luma.danger,
            onDismiss: repository.clearError,
          ),
          const SizedBox(height: 14),
        ],
        if (repository.warnings.isNotEmpty && !repository.loading) ...[
          AccountNotice(message: repository.warnings.join('\n')),
          const SizedBox(height: 14),
        ],
        if (repository.loading) ...[
          LinearProgressIndicator(color: luma.accent),
          const SizedBox(height: 14),
        ],
        Row(
          children: [
            Icon(Icons.music_note_rounded, color: luma.accent, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                snapshot?.displayName ?? repository.credentials!.displayName,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (snapshot?.profileUrl case final url?)
              AccountLinkButton(
                label: t.accountTabProfile,
                icon: Icons.open_in_new_rounded,
                onTap: () => openExternal(url),
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (snapshot != null) ...[
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth < 520 ? 2 : 4;
              final width =
                  (constraints.maxWidth - (columns - 1) * 10) / columns;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  SizedBox(
                    width: width,
                    child: AccountStatTile(
                      icon: Icons.people_outline_rounded,
                      label: t.spotifyStatFollowers,
                      value: snapshot.followers?.toString() ?? '—',
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: AccountStatTile(
                      icon: Icons.favorite_outline_rounded,
                      label: t.spotifyStatSavedTracks,
                      value: snapshot.savedTracks?.toString() ?? '—',
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: AccountStatTile(
                      icon: Icons.queue_music_rounded,
                      label: t.spotifyStatPlaylists,
                      value: snapshot.playlists?.toString() ?? '—',
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: AccountStatTile(
                      icon: Icons.timer_outlined,
                      label: t.spotifyStatTrackedMinutes,
                      value: t.spotifyMinutesShort(
                        repository.listeningTotal.minutes,
                      ),
                      caption: repository.listeningTotal.firstPlayedAt == null
                          ? t.spotifyWaitingForPlays
                          : t.spotifyFromDate(
                              formatDate(
                                repository.listeningTotal.firstPlayedAt!
                                    .toLocal(),
                              ),
                            ),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 8),
          Text(
            t.spotifyEstimateNote,
            style: TextStyle(color: luma.textMuted, fontSize: 11),
          ),
          const SizedBox(height: 22),
          Text(
            t.spotifyFavoritesTitle,
            style: TextStyle(
              color: luma.textPrimary,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            t.spotifyFavoritesSubtitle,
            style: TextStyle(color: luma.textMuted, fontSize: 12),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (range, label) in [
                ('short_term', t.spotifyRangeShort),
                ('medium_term', t.spotifyRangeMedium),
                ('long_term', t.spotifyRangeLong),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: repository.timeRange == range,
                  onSelected: (_) => repository.setTimeRange(range),
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (snapshot.timeRange != repository.timeRange)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(),
              ),
            )
          else ...[
            _ItemPanel(
              title: t.spotifyTopArtists,
              icon: Icons.person_outline_rounded,
              items: snapshot.topArtists,
              empty: t.spotifyNoTopArtists,
            ),
            const SizedBox(height: 14),
            _ItemPanel(
              title: t.spotifyTopTracks,
              icon: Icons.multitrack_audio_rounded,
              items: snapshot.topTracks,
              empty: t.spotifyNoTopTracks,
            ),
          ],
          const SizedBox(height: 14),
          _ItemPanel(
            title: t.spotifyRecentlyPlayed,
            icon: Icons.history_rounded,
            items: snapshot.recentTracks,
            empty: t.spotifyNoRecentTracks,
          ),
          const SizedBox(height: 18),
          Center(
            child: Text(
              t.spotifyUpdatedAgo(formatRelative(snapshot.fetchedAt)),
              style: TextStyle(color: luma.textMuted, fontSize: 11),
            ),
          ),
        ] else if (!repository.loading)
          Text(
            t.spotifyRefreshToLoad,
            style: TextStyle(color: luma.textSecondary),
          ),
      ],
    );
  }
}

class _ItemPanel extends StatelessWidget {
  const _ItemPanel({
    required this.title,
    required this.icon,
    required this.items,
    required this.empty,
  });
  final String title;
  final IconData icon;
  final List<SpotifyItem> items;
  final String empty;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return AccountPanel(
      title: title,
      icon: icon,
      child: items.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(18),
              child: Text(
                empty,
                style: TextStyle(color: luma.textMuted, fontSize: 12),
              ),
            )
          : Column(
              children: [
                for (var index = 0; index < items.length; index++)
                  ListTile(
                    dense: true,
                    leading: SizedBox(
                      width: 42,
                      child: Row(
                        children: [
                          SizedBox(
                            width: 18,
                            child: Text(
                              '${index + 1}',
                              style: TextStyle(
                                color: luma.textMuted,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          if (items[index].imageUrl case final imageUrl?)
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: Image.network(
                                imageUrl,
                                width: 24,
                                height: 24,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) =>
                                    const Icon(Icons.music_note, size: 20),
                              ),
                            ),
                        ],
                      ),
                    ),
                    title: Text(
                      items[index].name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: luma.textPrimary, fontSize: 13),
                    ),
                    subtitle: items[index].subtitle.isEmpty
                        ? null
                        : Text(
                            items[index].subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: luma.textMuted,
                              fontSize: 11,
                            ),
                          ),
                    trailing: items[index].url == null
                        ? null
                        : Icon(
                            Icons.open_in_new_rounded,
                            size: 16,
                            color: luma.textMuted,
                          ),
                    onTap: items[index].url == null
                        ? null
                        : () => openExternal(items[index].url!),
                  ),
              ],
            ),
    );
  }
}
