import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import 'ai_benchmark.dart';
import 'ai_benchmark_repository.dart';
import 'ai_benchmark_scope.dart';
import 'arena/arena_page.dart';
import 'benchmark_token_bar.dart';
import 'benchmark_webview.dart';
import 'model_banner.dart';
import 'model_search_field.dart';
import 'pagoda_test_page.dart' show ModelButton;
import 'test_view_prefs.dart';

/// The **Cathedral Test** page: each entry is a `.glb` model of a cathedral,
/// shown in an embedded WebView with orbit controls.
///
/// Entries live on the luma server like the other tests (see
/// [AiBenchmarkScope]); each downloads on first open and is cached on disk.
/// There are none yet, so the page shows its empty state until some are added.
class CathedralTestPage extends StatefulWidget {
  const CathedralTestPage({super.key, this.openId});

  /// Start on this entry; going back leaves the page.
  final String? openId;

  @override
  State<CathedralTestPage> createState() => _CathedralTestPageState();
}

class _CathedralTestPageState extends State<CathedralTestPage> {
  late String? _selectedId = widget.openId;
  bool _bannerView = false;
  final _searchController = TextEditingController();
  String _query = '';
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    AiBenchmarkScope.of(context).load();
    TestViewPrefs.loadBannerView('cathedral').then((banners) {
      if (mounted && banners != _bannerView) {
        setState(() => _bannerView = banners);
      }
    });
  }

  void _close() {
    if (widget.openId != null) {
      Navigator.of(context).pop();
    } else {
      setState(() => _selectedId = null);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repo = AiBenchmarkScope.of(context);
    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        final benchmarks = repo.benchmarksOfKind('cathedral');
        final query = _query.trim().toLowerCase();
        final filtered = query.isEmpty
            ? benchmarks
            : [
                for (final b in benchmarks)
                  if (b.model.toLowerCase().contains(query)) b,
              ];

        if (_selectedId != null) {
          final selected = repo.byId(_selectedId!);
          if (selected == null) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) setState(() => _selectedId = null);
            });
          } else {
            return _sceneView(context, selected);
          }
        }

        return _listView(context, filtered);
      },
    );
  }

  Widget _listView(BuildContext context, List<AiBenchmark> filtered) {
    final luma = context.luma;
    final t = L.of(context);
    final repo = AiBenchmarkScope.of(context);
    final arenaLabels = (
      outside: t.aiCathedralViewOutside,
      inside: t.aiCathedralViewInside,
    );
    return Scaffold(
      backgroundColor: luma.background,
      appBar: AppBar(
        backgroundColor: luma.background,
        elevation: 0,
        title: Text(t.aiCathedralTitle),
        actions: [
          ArenaVoteAction(
            kind: 'cathedral',
            title: t.aiCathedralTitle,
            contestants: repo.benchmarksOfKind('cathedral'),
            loadScene: (b) async => ArenaScene.file(
              (await _viewerFile(repo, b, arena: arenaLabels)).path,
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              t.aiCathedralHeading,
              style: TextStyle(
                color: luma.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              t.aiCathedralIntro,
              style: TextStyle(color: luma.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 20),
            ModelSearchField(
              controller: _searchController,
              onChanged: (v) => setState(() => _query = v),
            ),
            const SizedBox(height: 20),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 16,
              runSpacing: 8,
              children: [
                Text(
                  t.aiBenchmarkSelectModel,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                LumaSegmentedTabs(
                  tabs: [t.aiBenchmarkViewList, t.aiBenchmarkViewBanners],
                  selectedIndex: _bannerView ? 1 : 0,
                  onSelect: (i) {
                    final banners = i == 1;
                    setState(() => _bannerView = banners);
                    TestViewPrefs.saveBannerView('cathedral', banners);
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (repo.loading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.4),
                  ),
                ),
              )
            else if (filtered.isEmpty && _query.trim().isNotEmpty)
              LumaEmptyState(
                icon: Icons.search_off_rounded,
                title: t.aiBenchmarkNoMatch(_query.trim()),
                subtitle: t.aiBenchmarkTryShorterSearch,
              )
            else if (filtered.isEmpty)
              LumaEmptyState(
                icon: Icons.church_rounded,
                title: t.aiBenchmarkNoEntries,
                subtitle: repo.canRefresh
                    ? t.aiCathedralEmptyNone
                    : t.aiBenchmarkSignInToFetch,
                action: LumaGhostButton(
                  label: repo.refreshing
                      ? t.accountOverviewRefreshing
                      : t.commonRefresh,
                  icon: Icons.refresh_rounded,
                  onTap: repo.refreshing || !repo.canRefresh
                      ? null
                      : () => repo.refreshFromServer(force: true),
                ),
              )
            else if (_bannerView)
              ModelBannerGrid(
                models: filtered,
                fallbackIcon: Icons.church_rounded,
                onPick: (b) => setState(() => _selectedId = b.id),
              )
            else
              for (final entry in filtered) ...[
                ModelButton(
                  model: entry.model,
                  vendor: entry.vendor,
                  description: entry.description,
                  onTap: () => setState(() => _selectedId = entry.id),
                  isSelected: false,
                ),
                const SizedBox(height: 12),
              ],
          ],
        ),
      ),
    );
  }

  Widget _sceneView(BuildContext context, AiBenchmark benchmark) {
    final luma = context.luma;
    final t = L.of(context);
    final repo = AiBenchmarkScope.of(context);
    final back = IconButton(
      icon: const Icon(Icons.arrow_back_rounded),
      onPressed: _close,
    );

    if (!BenchmarkWebview.supported) {
      return Scaffold(
        backgroundColor: luma.background,
        appBar: AppBar(
          backgroundColor: luma.background,
          elevation: 0,
          title: Text(t.aiCathedralTitle),
          leading: back,
          bottom: BenchmarkTokenBar(benchmark.tokenUse),
        ),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: LumaEmptyState(
            icon: Icons.computer_rounded,
            title: t.aiCathedralUnsupportedTitle,
            subtitle: t.aiCathedralUnsupportedBody,
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: luma.background,
      appBar: AppBar(
        backgroundColor: luma.background,
        elevation: 0,
        title: Text(t.aiCathedralTitle),
        leading: back,
        bottom: BenchmarkTokenBar(benchmark.tokenUse),
      ),
      body: FutureBuilder<File>(
        future: _viewerFile(repo, benchmark),
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(
                    valueColor: AlwaysStoppedAnimation<Color>(luma.accent),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    t.aiBenchmarkDownloading(benchmark.model),
                    style: TextStyle(color: luma.textMuted, fontSize: 13),
                  ),
                ],
              ),
            );
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return Padding(
              padding: const EdgeInsets.all(24),
              child: LumaEmptyState(
                icon: Icons.cloud_off_rounded,
                title: t.aiBenchmarkCouldNotLoad(benchmark.model),
                subtitle: t.aiBenchmarkLoadFailedDetail(
                  snapshot.error?.toString() ?? t.aiBenchmarkDownloadFailed,
                ),
                action: LumaGhostButton(
                  label: t.commonRetry,
                  icon: Icons.refresh_rounded,
                  onTap: () => setState(() {}),
                ),
              ),
            );
          }
          return _GlbWebview(path: snapshot.data!.path);
        },
      ),
    );
  }

  /// The downloaded `.glb`, wrapped in a page that renders it. The model is
  /// inlined as base64 because a `file://` page cannot fetch a sibling file.
  /// With [arena] set it is the arena's page instead, which takes the voter
  /// inside the cathedral (see [cathedralArenaViewerHtml]).
  Future<File> _viewerFile(
    AiBenchmarkRepository repo,
    AiBenchmark benchmark, {
    CathedralViewLabels? arena,
  }) async {
    final glb = await repo.sceneFile(benchmark.id, extension: 'glb');
    final viewer = File(
      arena == null
          ? '${glb.path}.viewer.html'
          : '${glb.path}.arena-${_stableHash('$_arenaViewerVersion'
            '|${arena.outside}|${arena.inside}')}.html',
    );
    if (await viewer.exists() &&
        await viewer.lastModified().then(
          (t) => !t.isBefore(glb.lastModifiedSync()),
        )) {
      return viewer;
    }
    final data = base64Encode(await glb.readAsBytes());
    await viewer.writeAsString(
      arena == null ? _viewerHtml(data) : cathedralArenaViewerHtml(data, arena),
      flush: true,
    );
    return viewer;
  }
}

/// Part of the arena page's cache name: bump it when
/// [cathedralArenaViewerHtml] changes, so stale copies are not reused.
const _arenaViewerVersion = 1;

String _stableHash(String text) {
  var hash = 0x811c9dc5;
  for (final unit in utf8.encode(text)) {
    hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
  }
  return hash.toRadixString(16);
}

/// The localized labels of the arena viewer's Outside / Inside bar.
typedef CathedralViewLabels = ({String outside, String inside});

/// The arena's page for a cathedral: the same model-viewer as the entry
/// page, plus a bar under the model to switch between orbiting it from
/// outside and standing inside it. A voter judging only the facade would
/// miss half the test, so the page starts outside and moves in on its own
/// after a few seconds unless the voter already picked a side.
///
/// Inside, the camera stands at the middle of the model's footprint, a
/// little above its floor, and orbits a tiny radius: dragging looks around,
/// panning walks, and zoom is off so it cannot back out through a wall.
/// model-viewer keeps the camera at least 2.2 bounding radii out by
/// default, which is why the limits are set explicitly. The bar sits below
/// the canvas rather than over it, so it is no overlay a voter is not
/// meant to see.
@visibleForTesting
String cathedralArenaViewerHtml(String base64Glb, CathedralViewLabels labels) {
  const escape = HtmlEscape();
  return '''<!doctype html>
<html><head><meta charset="utf-8">
<style>html,body{margin:0;height:100%;background:#0d0d12}
body{display:flex;flex-direction:column;font:600 13px system-ui,sans-serif}
model-viewer{flex:1;min-height:0;width:100%;--poster-color:transparent}
#bar{flex:none;display:flex;gap:6px;justify-content:center;padding:6px;border-top:1px solid #26263a}
#bar button{font:inherit;color:#b8b8cc;background:transparent;border:1px solid #2e2e44;border-radius:8px;padding:6px 18px;cursor:pointer}
#bar button[aria-pressed=true]{color:#14121c;background:#b39dfa;border-color:#b39dfa}</style>
<script type="module" src="https://cdn.jsdelivr.net/npm/@google/model-viewer@3.5.0/dist/model-viewer.min.js"></script>
</head><body>
<model-viewer id="m" camera-controls auto-rotate shadow-intensity="1"
  environment-image="neutral" exposure="1" interaction-prompt="none"></model-viewer>
<div id="bar"><button id="outside" aria-pressed="true">${escape.convert(labels.outside)}</button><button id="inside" aria-pressed="false">${escape.convert(labels.inside)}</button></div>
<script>
const b=atob("$base64Glb"),a=new Uint8Array(b.length);
for(let i=0;i<b.length;i++)a[i]=b.charCodeAt(i);
const m=document.getElementById('m');
const buttons={outside:document.getElementById('outside'),inside:document.getElementById('inside')};
let loaded=false,picked=false;
const set=(k,v)=>m.setAttribute(k,v);
const show=mode=>{
  for(const k in buttons)buttons[k].setAttribute('aria-pressed',String(k===mode));
  if(!loaded)return;
  if(mode==='inside'){
    const c=m.getBoundingBoxCenter(),d=m.getDimensions();
    const r=Math.max(d.x,d.y,d.z,1e-3)*0.002;
    const y=c.y-d.y/2+d.y*0.18;
    const theta=m.getCameraOrbit().theta;
    m.disableZoom=true;
    set('min-camera-orbit','auto 1deg '+r+'m');
    set('max-camera-orbit','auto 179deg '+r+'m');
    set('field-of-view','70deg');
    set('max-field-of-view','70deg');
    set('rotation-per-second','10deg');
    set('camera-target',c.x+'m '+y+'m '+c.z+'m');
    set('camera-orbit',theta+'rad 95deg '+r+'m');
  }else{
    m.disableZoom=false;
    set('field-of-view','auto');
    set('max-field-of-view','auto');
    set('min-camera-orbit','auto');
    set('max-camera-orbit','auto auto '+framed.radius+'m');
    set('rotation-per-second','auto');
    set('camera-target','auto auto auto');
    set('camera-orbit',m.getCameraOrbit().theta+'rad '+framed.phi+'rad '+framed.radius+'m');
  }
};
let mode='outside',framed=null;
for(const k in buttons)buttons[k].addEventListener('click',()=>{picked=true;mode=k;show(k);});
m.addEventListener('load',()=>{
  loaded=true;framed=m.getCameraOrbit();
  if(mode==='inside')show(mode);
  setTimeout(()=>{if(!picked){mode='inside';show(mode);}},4000);
},{once:true});
m.src=URL.createObjectURL(new Blob([a],{type:'model/gltf-binary'}));
</script></body></html>''';
}

/// A page next to [glb] that shows it with orbit controls, written once per
/// download. The model is inlined because a `file://` page cannot fetch a
/// sibling file.
Future<File> glbViewerFile(File glb) async {
  final viewer = File('${glb.path}.viewer.html');
  if (!await viewer.exists() ||
      (await viewer.lastModified()).isBefore(await glb.lastModified())) {
    await viewer.writeAsString(
      _viewerHtml(base64Encode(await glb.readAsBytes())),
      flush: true,
    );
  }
  return viewer;
}

String _viewerHtml(String base64Glb) =>
    '''<!doctype html>
<html><head><meta charset="utf-8">
<style>html,body{margin:0;height:100%;background:#0d0d12}
model-viewer{width:100%;height:100%;--poster-color:transparent}</style>
<script type="module" src="https://cdn.jsdelivr.net/npm/@google/model-viewer@3.5.0/dist/model-viewer.min.js"></script>
</head><body>
<model-viewer id="m" camera-controls auto-rotate shadow-intensity="1"
  environment-image="neutral" exposure="1"></model-viewer>
<script>
const b=atob("$base64Glb"),a=new Uint8Array(b.length);
for(let i=0;i<b.length;i++)a[i]=b.charCodeAt(i);
document.getElementById('m').src=URL.createObjectURL(new Blob([a],{type:'model/gltf-binary'}));
</script></body></html>''';

class _GlbWebview extends StatefulWidget {
  const _GlbWebview({required this.path});

  final String path;

  @override
  State<_GlbWebview> createState() => _GlbWebviewState();
}

class _GlbWebviewState extends State<_GlbWebview> {
  bool _loading = true;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Stack(
      children: [
        Positioned.fill(
          child: BenchmarkWebview(
            key: ValueKey(widget.path),
            path: widget.path,
            onLoaded: () {
              if (mounted) setState(() => _loading = false);
            },
          ),
        ),
        if (_loading)
          Center(
            child: CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(luma.accent),
            ),
          ),
      ],
    );
  }
}
