import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../../app/smooth_scroll.dart';
import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/minecraft_launcher_database.dart';
import '../logic/modrinth_api_client.dart';
import '../minecraft_launcher_repository.dart';
import '../minecraft_launcher_scope.dart';
import '../logic/library_view.dart';
import 'launcher_kit.dart';
import 'modrinth_ui.dart';
import 'project_detail_page.dart';

/// Searches across the user's own instances (client-side, instant) and
/// Modrinth's mod catalog (debounced network search) from one box.
class GlobalSearchPage extends StatefulWidget {
  const GlobalSearchPage({super.key});

  @override
  State<GlobalSearchPage> createState() => _GlobalSearchPageState();
}

class _GlobalSearchPageState extends State<GlobalSearchPage> {
  final _controller = TextEditingController();
  Timer? _debounce;
  String _query = '';
  List<ModrinthSearchHit> _modHits = const [];
  bool _searchingMods = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    setState(() => _query = value);
    _debounce?.cancel();
    if (value.trim().isEmpty) {
      setState(() => _modHits = const []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () => _searchMods(value.trim()));
  }

  Future<void> _searchMods(String query) async {
    setState(() => _searchingMods = true);
    try {
      final result = await ModrinthApiClient.instance.search(query: query, projectType: 'mod', limit: 15);
      if (!mounted || query != _query.trim()) return;
      setState(() {
        _modHits = result.hits;
        _searchingMods = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _searchingMods = false);
    }
  }

  /// Opens the project page without asking for an instance first — the
  /// detail page only prompts for one if the user actually installs, so
  /// browsing from global search costs no decisions up front.
  void _openModHit(ModrinthSearchHit hit, MinecraftLauncherRepository repository) {
    Navigator.of(context).push(MaterialPageRoute(
      settings: RouteSettings(arguments: LauncherRouteInfo(title: hit.title)),
      builder: (_) => ProjectDetailPage(
        projectId: hit.projectId,
        instance: null,
        kind: 'mod',
        repository: repository,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final repository = MinecraftLauncherScope.of(context);
    final luma = context.luma;
    final t = L.of(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: TextField(
          controller: _controller,
          autofocus: true,
          decoration: InputDecoration(
            hintText: t.minecraftLauncherSearchHint,
            border: InputBorder.none,
            filled: false,
          ),
          onChanged: _onChanged,
        ),
      ),
      body: SmoothScroll(
        child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          StreamBuilder<List<McInstance>>(
            stream: repository.watchInstances(),
            builder: (context, snapshot) {
              final instances = (snapshot.data ?? const [])
                  .where((i) => _query.isEmpty || i.name.toLowerCase().contains(_query.toLowerCase()))
                  .toList();
              if (instances.isEmpty) return const SizedBox.shrink();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.minecraftLauncherInstances, style: TextStyle(color: luma.textSecondary, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  for (final instance in instances)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: LumaCard(
                        child: InkWell(
                          onTap: () => openInstancePage(context, instance),
                          child: Row(
                            children: [
                              McInstanceIcon(instance: instance, size: 40, radius: 10),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(instance.name,
                                        style: TextStyle(color: luma.textPrimary, fontWeight: FontWeight.w700)),
                                    Text(instanceSubtitle(instance),
                                        style: TextStyle(color: luma.textMuted, fontSize: 12)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                ],
              );
            },
          ),
          if (_query.isNotEmpty) ...[
            Text(t.minecraftLauncherMods, style: TextStyle(color: luma.textSecondary, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            if (_searchingMods)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2.4)),
              )
            else if (_modHits.isEmpty)
              Text(t.minecraftLauncherNoModsFound, style: TextStyle(color: luma.textMuted, fontSize: 13))
            else
              for (final hit in _modHits)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: ModrinthProjectTile(
                    hit: hit,
                    dense: true,
                    onOpen: () => _openModHit(hit, repository),
                  ),
                ),
          ],
        ],
        ),
      ),
    );
  }
}
