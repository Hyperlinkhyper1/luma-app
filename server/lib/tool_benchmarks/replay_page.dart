part of '../tool_benchmarks.dart';

/// The run as one self-contained page: luma's Assistant on the left, typing
/// and calling tools at the speed the model really did, and the files it was
/// making on the right. The finished Office files and the film ride along in
/// `<script class="luma-file">`, where the app's "Open file" menu finds them.
String renderToolReplay(ToolWorkspace desk, List<ToolCheck> checks, Map<String, Object?> header) {
  final recorder = desk.recorder;
  final finals = <String, Object>{};
  final attached = StringBuffer();
  for (final file in desk.files.values) {
    if (file.empty) continue;
    String? bytes;
    if (file.build != null) {
      bytes = file.build!.file;
      finals[file.name] = {
        'pages': [
          for (final p in file.build!.pages) {'n': p.name, 'i': recorder.image(p.jpeg)},
        ],
      };
    } else if (file.png != null) {
      bytes = file.png;
      finals[file.name] = {'png': true, 'w': file.imageWidth, 'h': file.imageHeight};
    } else if (file.glb != null) {
      bytes = file.glb;
      finals[file.name] = {'glb': true, 'bytes': file.glbBytes};
    } else if (file.film?.mp4 != null) {
      bytes = file.film!.mp4;
      finals[file.name] = {'film': true};
    }
    if (bytes != null) {
      attached.write('<script type="application/octet-stream" class="luma-file" '
          'data-name="${const HtmlEscape().convert(file.name)}">$bytes</script>\n');
    }
  }
  final events = recorder.timeline;
  final data = {
    ...header,
    'files': [
      for (final f in desk.files.values) {'name': f.name, 'title': f.title, 'ext': f.ext},
    ],
    'calls': recorder.calls,
    'events': events,
    'versions': recorder.versions,
    'finals': finals,
    'images': recorder.images,
    'checks': checks,
    'summary': desk.summary ?? '',
    'total': math.max(recorder.now, events.isEmpty ? 0 : events.last[1] as int),
  };
  return _replayWith(attached.toString(), jsonEncode(data));
}

const _dataTag = '<script type="application/json" $_replayMarker>';

String _replayWith(String attached, String json) {
  final files = _replayPage.indexOf('<!--FILES-->'), data = _replayPage.indexOf('<!--DATA-->');
  return (StringBuffer()
        ..write(_replayPage.substring(0, files))
        ..write(attached)
        ..write(_replayPage.substring(files + 12, data))
        ..write(_dataTag)
        // `<` can't end the script element or open a comment once escaped.
        ..write(json.replaceAll('<', r'\u003c'))
        ..write('</script>')
        ..write(_replayPage.substring(data + 11)))
      .toString();
}

/// Where things are in a stored replay: the attached files up to [data], and
/// the JSON from [from] to [to]. Works on bytes, since a page is tens of
/// megabytes and the server answers others while it reads one.
///
/// Pages made before `<` was escaped can hold a `</script>` of the model's
/// own; the one that ends the data is the first with a line break after it,
/// which JSON never has.
({int files, int data, int from, int to})? _replayParts(Uint8List page) {
  final tag = ascii.encode(_dataTag);
  final data = _find(page, tag, 0);
  if (data < 0) return null;
  var to = _find(page, _scriptEnd, data);
  while (to >= 0 && page[to + 9] != 10 && page[to + 9] != 13) {
    to = _find(page, _scriptEnd, to + 9);
  }
  if (to < 0) return null;
  final files = _find(page, ascii.encode('<script type="application/octet-stream" class="luma-file" '), 0);
  return (files: files < 0 || files > data ? data : files, data: data, from: data + tag.length, to: to);
}

final _scriptEnd = ascii.encode('</script>');

int _find(Uint8List bytes, List<int> what, int from) {
  final first = what.first, last = bytes.length - what.length;
  search:
  for (var i = from; i <= last; i++) {
    if (bytes[i] != first) continue;
    for (var k = 1; k < what.length; k++) {
      if (bytes[i + k] != what[k]) continue search;
    }
    return i;
  }
  return -1;
}

/// A stored replay [page] in today's player. The recording and the files in
/// it stay exactly as they are; only the page around them is new, so a better
/// player also reaches the runs made before it.
List<int> currentToolReplay(List<int> page) {
  final bytes = page is Uint8List ? page : Uint8List.fromList(page);
  final parts = _replayParts(bytes);
  if (parts == null) return page;
  final files = _replayPage.indexOf('<!--FILES-->'), data = _replayPage.indexOf('<!--DATA-->');
  final out = BytesBuilder(copy: false)
    ..add(utf8.encode(_replayPage.substring(0, files)))
    ..add(Uint8List.sublistView(bytes, parts.files, parts.data))
    ..add(utf8.encode('${_replayPage.substring(files + 12 + (parts.files < parts.data ? 1 : 0), data)}$_dataTag'));
  final escaped = ascii.encode(r'\u003c');
  var from = parts.from;
  for (var i = from; i < parts.to; i++) {
    if (bytes[i] != 60) continue;
    out
      ..add(Uint8List.sublistView(bytes, from, i))
      ..add(escaped);
    from = i + 1;
  }
  return (out
        ..add(Uint8List.sublistView(bytes, from, parts.to))
        ..add(utf8.encode('</script>${_replayPage.substring(data + 11)}')))
      .takeBytes();
}

/// The data of a stored replay [page], or null when it isn't one.
Map<String, dynamic>? toolReplayData(List<int> page) {
  final bytes = page is Uint8List ? page : Uint8List.fromList(page);
  final parts = _replayParts(bytes);
  if (parts == null) return null;
  return utf8.decoder.fuse(json.decoder).convert(Uint8List.sublistView(bytes, parts.from, parts.to)) as Map<String, dynamic>;
}

/// The checks stored at the end of a replay [page], or null when absent.
List<Map<String, dynamic>>? toolReplayChecks(List<int> page) {
  final bytes = page is Uint8List ? page : Uint8List.fromList(page);
  final parts = _replayParts(bytes);
  if (parts == null) return null;
  final tail = utf8.decode(
      Uint8List.sublistView(bytes, math.max(parts.from, parts.to - 40000), parts.to),
      allowMalformed: true);
  final at = tail.lastIndexOf('"checks":[');
  if (at < 0) return null;
  final end = tail.indexOf('],"summary":', at);
  if (end < 0) return null;
  try {
    return (jsonDecode(tail.substring(at + 9, end + 1)) as List).cast<Map<String, dynamic>>();
  } on FormatException {
    return null;
  } on TypeError {
    return null;
  }
}

/// Whether the run in a stored replay [page] failed a check that going on
/// with it can still put right ([toolCheckMendable]), or
/// ended without all deliverables or without calling finish.
bool toolReplayUnfinished(List<int> page) {
  final checks = toolReplayChecks(page);
  if (checks != null) return checks.any((c) => c['pass'] != true && toolCheckMendable('${c['label']}'));
  final bytes = page is Uint8List ? page : Uint8List.fromList(page);
  final parts = _replayParts(bytes);
  if (parts == null) return false;
  final tail = utf8.decode(Uint8List.sublistView(bytes, math.max(parts.from, parts.to - 40000), parts.to), allowMalformed: true);
  return tail.contains('"label":"All five files made","pass":false') ||
      tail.contains('"label":"All deliverables made","pass":false') ||
      tail.contains('"label":"Finished the job itself","pass":false');
}

const _replayPage = r'''<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data: blob:; media-src data: blob:; font-src data:; style-src 'unsafe-inline'; script-src 'unsafe-inline'">
<title>Longitude Launch Package</title>
<style>
:root{--rail:#121019;--bg:#17141f;--surface:#1e1b28;--hover:#272232;--border:#2c2839;--accent:#b49df5;--soft:#b49df533;--on:#1a1526;--text:#eceaf4;--text2:#a9a3bd;--muted:#858098;--good:#57d9a3;--bad:#ff6b81;--warn:#ffc15e;--sd:#1580ee;--sd2:#74b4ff;--desk:#110f17;--shade:#0008;color-scheme:dark}
@media (prefers-color-scheme:light){:root{--rail:#e9e4f3;--bg:#f2f0f7;--surface:#fff;--hover:#ece8f5;--border:#d8d2e5;--accent:#6847cc;--soft:#6847cc24;--on:#fff;--text:#1a1626;--text2:#4a4460;--muted:#6a647e;--good:#0a7a55;--bad:#c62f3d;--warn:#9a5a00;--sd:#1580ee;--sd2:#0b62bd;--desk:#e4dfee;--shade:#2a204033;color-scheme:light}}
*{box-sizing:border-box}
[hidden]{display:none!important}
html,body{height:100%;margin:0}
body{display:grid;grid-template:auto minmax(0,1fr)/minmax(340px,44fr) minmax(0,56fr);background:var(--bg);color:var(--text);font:14px/1.5 "Segoe UI",system-ui,sans-serif;overflow:hidden}
button{font:inherit;color:inherit;background:none;border:0;padding:0;cursor:pointer}
:focus-visible{outline:2px solid var(--accent);outline-offset:2px}
svg{display:block;flex:none}
.ico{width:16px;height:16px;fill:none;stroke:currentColor;stroke-width:1.7;stroke-linecap:round;stroke-linejoin:round}
.num{font-variant-numeric:tabular-nums}

/* top bar */
header{grid-column:1/-1;display:flex;align-items:center;gap:10px;height:50px;padding:0 16px;border-bottom:1px solid var(--border);background:var(--rail);min-width:0}
header h1{font-size:14px;font-weight:600;margin:0;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.pill{display:inline-flex;align-items:center;gap:6px;height:26px;padding:0 10px;border:1px solid var(--border);border-radius:99px;font-size:12px;color:var(--text2);white-space:nowrap;background:var(--surface)}
.pill.sd{border-color:color-mix(in srgb,var(--sd) 55%,transparent);color:var(--sd2);background:color-mix(in srgb,var(--sd) 13%,transparent)}
.grow{flex:1}
.switch{display:none}

/* chat */
#chat{display:flex;flex-direction:column;min-height:0;min-width:0;border-right:1px solid var(--border)}
#log{flex:1;min-height:0;overflow-y:auto;padding:24px 22px 12px;scrollbar-width:thin;scrollbar-color:var(--border) transparent}
#log>*{max-width:680px;margin-inline:auto}
.me{width:fit-content;max-width:min(88%,600px);margin:0 max(0px,calc((100% - 680px)/2)) 22px auto!important;background:var(--hover);border-radius:18px 18px 5px 18px;padding:11px 15px;position:relative}
.me .body{max-height:118px;overflow:hidden;-webkit-mask:linear-gradient(#000 60%,transparent);mask:linear-gradient(#000 60%,transparent)}
.me.open .body{max-height:none;-webkit-mask:none;mask:none}
.more{color:var(--accent);font-size:12.5px;font-weight:600;margin-top:4px}
.say{margin:10px 0 12px;overflow-wrap:anywhere}
.say p{margin:0 0 9px}.say p:last-child{margin:0}
.say ul{margin:0 0 9px;padding-left:20px}
.say code{background:var(--hover);border-radius:5px;padding:1px 5px;font:12.5px Consolas,monospace}
.caret::after{content:"";display:inline-block;width:8px;height:15px;margin-left:3px;border-radius:2px;background:var(--accent);vertical-align:-2px;animation:blink 1s steps(2) infinite}
@keyframes blink{50%{opacity:.15}}
.think{margin:4px 0}
.row{display:flex;align-items:center;gap:8px;min-height:30px;color:var(--text2);font-size:13px;text-align:left;width:100%}
button.row:hover{color:var(--text)}
.row .chev{transition:transform .16s;color:var(--muted)}
.open>.row .chev{transform:rotate(90deg)}
.dots{width:18px;height:18px;flex:none}
.dots circle{fill:var(--accent);animation:dot 1.1s infinite}
.dots circle:nth-child(2){animation-delay:.27s}.dots circle:nth-child(3){animation-delay:.55s}.dots circle:nth-child(4){animation-delay:.82s}
@keyframes dot{0%,100%{opacity:1;r:2.6px}50%{opacity:.3;r:1.9px}}
.paused .dots circle,.paused .caret::after,.paused .sheen{animation-play-state:paused}
.thoughts{white-space:pre-wrap;overflow-wrap:anywhere;font-size:12.5px;line-height:1.55;color:var(--muted);border-left:2px solid var(--border);margin:2px 0 8px 8px;padding-left:14px;display:none}
.think.live .thoughts{display:block;max-height:118px;overflow:hidden;-webkit-mask:linear-gradient(transparent,#000 45%);mask:linear-gradient(transparent,#000 45%)}
.think.open .thoughts{display:block;max-height:420px;overflow:auto;-webkit-mask:none;mask:none}
.calls{border:1px solid var(--border);border-radius:12px;margin:8px 0 12px;background:color-mix(in srgb,var(--surface) 55%,transparent);overflow:hidden}
.call+.call{border-top:1px solid var(--border)}
.call>.row{padding:7px 12px;min-height:40px}
.call .what{min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.call .side{margin-left:auto;color:var(--muted);font-size:12px;white-space:nowrap;display:flex;align-items:center;gap:6px}
.call.bad .what,.call.bad .mark{color:var(--bad)}
.call .via{color:var(--sd2);font-weight:600;font-size:11.5px;display:inline-flex;align-items:center;gap:4px}
.call .more-in{display:none;border-top:1px solid var(--border);padding:10px 12px;background:var(--rail)}
.call.open .more-in{display:block}
.more-in h4{margin:0 0 4px;font-size:11.5px;color:var(--text2);font-weight:600}
.more-in pre{margin:0 0 10px;max-height:210px;overflow:auto;white-space:pre-wrap;overflow-wrap:anywhere;font:11.5px/1.5 Consolas,monospace;color:var(--text2)}
.more-in pre:last-child{margin:0}
.step{border-left:2px solid var(--sd);padding:1px 0 1px 12px;margin:10px 0;color:var(--text2);font-size:13px}
.attach{display:inline-flex;gap:6px;align-items:center;margin-top:5px;background:var(--hover);border-radius:8px;padding:3px 9px;font-size:12px;color:var(--text2)}

/* results */
.result{border:1px solid var(--border);border-radius:16px;background:var(--surface);padding:18px;margin:16px 0 22px}
.result .top{display:flex;align-items:center;gap:16px}
.ring{position:relative;width:70px;height:70px;flex:none}
.ring svg{width:70px;height:70px;transform:rotate(-90deg)}
.ring circle{fill:none;stroke-width:7;stroke:var(--border)}
.ring circle+circle{stroke:var(--good);stroke-linecap:round}
.ring b{position:absolute;inset:0;display:grid;place-items:center;font-size:17px}
.result h2{margin:0;font-size:16px}
.result .top p{margin:2px 0 0;color:var(--text2);font-size:13px}
.nums{display:grid;grid-template-columns:repeat(auto-fit,minmax(80px,1fr));gap:12px;margin:16px 0;padding:14px 0;border-block:1px solid var(--border)}
.nums b{display:block;font-size:17px;line-height:1.3}.nums span{color:var(--muted);font-size:12px}
.group{font-size:12.5px;font-weight:600;color:var(--text2);margin:12px 0 4px}
.check{display:grid;grid-template-columns:18px 1fr auto;gap:8px;font-size:13px;padding:3px 0;align-items:start}
.check svg{margin-top:2px;color:var(--good)}.check.no svg{color:var(--bad)}
.check span:last-child{color:var(--muted);font-size:12px;text-align:right}
.chips{display:flex;flex-wrap:wrap;gap:8px;margin:10px 0}
.chip{display:inline-flex;align-items:center;gap:8px;border:1px solid var(--border);border-radius:10px;background:var(--surface);padding:6px 11px 6px 7px;font-size:12.5px}
.chip:hover{background:var(--hover)}

/* what it cost, above the message bar */
#usage{display:grid;gap:6px;margin:0 22px 10px;font-size:12.5px;color:var(--text2)}
#usage>div{display:flex;align-items:center;gap:6px 14px;flex-wrap:wrap;padding:8px 13px;border:1px solid var(--border);border-radius:12px;background:var(--surface);animation:tab .4s}
#usage .who{display:flex;align-items:center;gap:7px;font-weight:600;color:var(--text);margin-right:auto;min-width:0}
#usage .helper{border-color:color-mix(in srgb,var(--sd) 45%,transparent);background:color-mix(in srgb,var(--sd) 9%,var(--surface))}
#usage .helper .who{color:var(--sd2)}
#usage b{color:var(--text)}

/* player */
#player{margin:0 18px 16px;border:1px solid var(--border);border-radius:18px;background:var(--surface);padding:12px 14px 10px;box-shadow:0 6px 24px var(--shade)}
#bar{position:relative;height:22px;cursor:pointer;touch-action:none;border-radius:6px}
#bar canvas{position:absolute;inset:7px 0;width:100%;height:8px;border-radius:4px}
#head{position:absolute;top:2px;width:4px;height:18px;margin-left:-2px;border-radius:2px;background:var(--text);box-shadow:0 0 0 2px var(--surface);pointer-events:none}
.controls{display:flex;align-items:center;gap:8px;margin-top:8px;flex-wrap:wrap}
#play{width:36px;height:36px;border-radius:50%;background:var(--accent);color:var(--on);display:grid;place-items:center}
#play svg{fill:currentColor;stroke:none}
#time{font-size:12.5px;color:var(--text2);white-space:nowrap}
.speeds{display:flex;border:1px solid var(--border);border-radius:99px;overflow:hidden}
.speeds button{font-size:12px;padding:4px 9px;color:var(--text2)}
.speeds button[aria-pressed=true]{background:var(--soft);color:var(--text);font-weight:600}
.skip{display:inline-flex;align-items:center;gap:6px;font-size:12.5px;height:30px;border-radius:99px;padding:0 12px;border:1px solid var(--border);white-space:nowrap}
.skip:hover{background:var(--hover)}.skip:disabled{opacity:.4;cursor:default;background:none}

/* files */
#files{display:flex;flex-direction:column;min-height:0;min-width:0;background:var(--desk)}
#tabs{display:flex;gap:4px;padding:8px 12px 0;overflow-x:auto;scrollbar-width:none;background:var(--rail);border-bottom:1px solid var(--border);min-height:47px}
#tabs button{flex:0 1 auto;min-width:78px;display:flex;align-items:center;gap:8px;height:38px;padding:0 13px 0 9px;border:1px solid transparent;border-bottom:0;border-radius:10px 10px 0 0;color:var(--text2);font-size:12.5px;white-space:nowrap;animation:tab .4s cubic-bezier(.2,.9,.3,1.2)}
#tabs button span:nth-child(2){min-width:0;overflow:hidden;text-overflow:ellipsis}
#tabs button[aria-selected=true]{flex-shrink:0;background:var(--desk);border-color:var(--border);color:var(--text);margin-bottom:-1px}
#tabs button:hover{color:var(--text)}
@keyframes tab{from{opacity:0;transform:translateY(14px)}}
.kind{width:22px;height:22px;border-radius:6px;display:grid;place-items:center;color:#fff;font-size:11.5px;font-weight:700;flex:none;background:var(--c)}
.busy{width:7px;height:7px;border-radius:50%;background:var(--accent);animation:blink 1s infinite}
#tool{display:flex;align-items:center;gap:12px;min-height:44px;padding:6px 16px;font-size:12.5px;color:var(--text2)}
#now{display:flex;align-items:center;gap:8px;min-width:0}#now span{overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
#follow{display:inline-flex;align-items:center;gap:7px;margin-left:auto;white-space:nowrap}
#follow i{width:28px;height:16px;border-radius:9px;background:var(--border);position:relative;transition:background .15s}
#follow i::after{content:"";position:absolute;width:12px;height:12px;border-radius:50%;background:var(--text);top:2px;left:2px;transition:left .15s}
#follow[aria-pressed=true] i{background:var(--accent)}#follow[aria-pressed=true] i::after{left:14px;background:var(--on)}
#view{flex:1;min-height:0;position:relative}
.pane{position:absolute;inset:0;display:flex;flex-direction:column}
.scroll{flex:1;min-height:0;overflow:auto;scrollbar-width:thin;scrollbar-color:var(--border) transparent}
.empty{position:absolute;inset:0;display:grid;place-content:center;justify-items:center;gap:12px;color:var(--muted);text-align:center;padding:24px}
.empty .kind{width:52px;height:52px;border-radius:14px;font-size:24px}
.pages{padding:6px 24px 40px}
.sheet{position:relative;margin:0 auto 22px;background:#fff;box-shadow:0 3px 18px var(--shade);overflow:hidden;max-width:820px}
.sheet img,.stage img,.grid img{display:block;width:100%}
.new::after{content:"";position:absolute;inset:0;pointer-events:none;box-shadow:inset 0 0 0 2px var(--accent);animation:glow 1.8s forwards}
.new img{animation:reveal .9s cubic-bezier(.2,.7,.2,1)}
@keyframes glow{60%{opacity:1}to{opacity:0}}
@keyframes reveal{from{clip-path:inset(0 0 100% 0);filter:blur(7px) saturate(1.5)}to{clip-path:inset(0);filter:none}}
.ghost{border:1px dashed color-mix(in srgb,var(--accent) 60%,transparent);border-radius:10px;min-height:88px;max-width:820px;margin:0 auto 22px;padding:16px;overflow:hidden;color:var(--text2);font-size:12.5px;position:relative}
.ghost i{display:block;height:9px;border-radius:5px;background:var(--border);margin-top:10px}
.sheen{position:absolute;inset:0;background:linear-gradient(100deg,transparent 35%,var(--soft) 50%,transparent 65%) 0/240% 100%;animation:sheen 1.6s linear infinite}
@keyframes sheen{from{background-position:130% 0}to{background-position:-110% 0}}
.stage{flex:1;min-height:0;display:grid;place-items:center;padding:4px 22px 14px;container-type:size}
.stage .sheet{margin:0;width:min(100cqw,calc(100cqh*var(--ratio,1.7778)));max-width:none;border-radius:4px}
.strip{display:flex;gap:8px;overflow-x:auto;padding:8px 14px 12px;border-top:1px solid var(--border);background:var(--rail);scrollbar-width:thin;scrollbar-color:var(--border) transparent}
.strip button{flex:none;width:104px;border-radius:6px;overflow:hidden;border:2px solid transparent;position:relative;background:var(--surface)}
.strip img{display:block;width:100%}
.strip button[aria-current=true]{border-color:var(--accent)}
.strip em{position:absolute;left:4px;bottom:3px;background:#000a;color:#fff;font:600 10px/15px system-ui;padding:0 5px;border-radius:4px}
.strip .wait{width:104px;aspect-ratio:16/9;border:1px dashed var(--accent);border-radius:6px;flex:none;position:relative;overflow:hidden}
.book{background:#fff}
.book .sheet{margin:0;max-width:none;box-shadow:none;width:max-content;min-width:min(100%,900px)}
.book .sheet img{width:auto;max-width:none;zoom:.8}
.names{display:flex;overflow-x:auto;background:var(--rail);border-top:1px solid var(--border);scrollbar-width:none}
.names button{padding:0 15px;height:36px;font-size:12.5px;color:var(--text2);border-top:2px solid transparent;white-space:nowrap}
.names button[aria-selected=true]{color:var(--text);border-color:#23a566;background:var(--surface)}
.page-frame{flex:1;width:100%;border:0;background:#fff}
.art{flex:1;min-height:0;padding:4px 22px 22px;display:grid;place-items:center}
.art img{max-width:100%;max-height:100%;min-height:0;box-shadow:0 3px 18px var(--shade);background:#fff}
.art .in{height:100%;width:100%;object-fit:contain;background:none;box-shadow:none}
.code{margin:4px 22px 22px;flex:1;min-height:0;overflow:hidden;background:var(--rail);border:1px solid var(--border);border-radius:12px;padding:14px 16px;font:12px/1.55 Consolas,monospace;color:var(--text2);white-space:pre-wrap;overflow-wrap:anywhere;display:flex;flex-direction:column;justify-content:flex-end}
.grid{display:grid;grid-template-columns:repeat(3,1fr);gap:6px;max-width:1000px;margin:0 auto 18px}
.grid figure{margin:0;position:relative;overflow:hidden;border-radius:5px;background:#000}
.shot{max-width:1000px;margin:0 auto 6px;font-size:12.5px;color:var(--text2);display:flex;justify-content:space-between}
video{width:100%;height:100%;min-height:0;object-fit:contain;background:#000;border-radius:8px}
.flip{display:flex;gap:4px;margin-left:8px}.flip button{display:inline-flex;align-items:center;gap:6px;min-height:28px;white-space:nowrap;padding:3px 10px;border-radius:99px;color:var(--text2)}.flip button[aria-pressed=true]{background:var(--soft);color:var(--text)}.flip svg,.go svg{width:12px;height:12px;fill:currentColor}
.go{position:absolute;inset:0;display:grid;place-items:center;color:#fff;z-index:1}.go svg{box-sizing:content-box;padding:10px 9px 10px 11px;border-radius:50%;background:#000a;opacity:0;transition:opacity .15s}.go:hover svg,.go:focus-visible svg{opacity:1}@media (hover:none){.go svg{opacity:.8}}

@media (max-width:820px){
 body{grid-template:auto minmax(0,1fr)/minmax(0,1fr)}
 #chat,#files{grid-area:2/1}
 body:not(.show-files) #files,body.show-files #log{visibility:hidden}
 body.show-files #chat{pointer-events:none;background:none;border:0;z-index:2}
 body.show-files #player{pointer-events:auto}
 body.show-files #files{padding-bottom:124px}body.show-files #usage{display:none}
 .switch{display:inline-flex}
 header .pill:not(.switch):not(.model){display:none}
 #player{margin:0 10px 10px;padding:10px 12px 8px}#log{padding:16px 14px 8px}
 .skip span{display:none}.skip{padding:0 9px}
}
@media (prefers-reduced-motion:reduce){*,*::after{animation:none!important;transition:none!important}}

/* the picture in the list */
#poster{display:none}
.banner body>*{display:none}
.banner #poster{display:block;position:fixed;inset:0;overflow:hidden;background:radial-gradient(90% 90% at 12% 8%,#2d5f9a,transparent 62%),radial-gradient(80% 90% at 96% 92%,#ff5a3699,transparent 58%),linear-gradient(135deg,#0b1d3a,#17304f 55%,#2b1f3f)}
.banner.sd #poster{background:radial-gradient(90% 100% at 6% 6%,#4d93ff,transparent 62%),radial-gradient(80% 90% at 98% 94%,#17a2a2aa,transparent 58%),linear-gradient(135deg,#123a9c,#0b1d3a 70%)}
#poster img{position:absolute;box-shadow:0 22px 60px #000a,0 2px 8px #0006;border-radius:7px;background:#fff}
</style></head><body>
<header>
 <svg width="22" height="22" viewBox="0 0 24 24" aria-hidden="true"><path d="M20 14.6A8.6 8.6 0 0 1 9.4 4a8.6 8.6 0 1 0 10.6 10.6z" fill="var(--accent)"/></svg>
 <h1>Longitude launch package</h1>
 <span class="pill model" id="model"></span>
 <span class="pill sd" id="sd" hidden></span>
 <span class="grow"></span>
 <button class="pill switch" id="switch" type="button">Show files</button>
</header>
<section id="chat" aria-label="Conversation">
 <div id="log" tabindex="0"></div>
 <div id="usage" aria-label="Tokens used" hidden></div>
 <div id="player" role="group" aria-label="Replay">
  <div id="bar" role="slider" tabindex="0" aria-label="Position in the run" aria-valuemin="0"><canvas></canvas><div id="head"></div></div>
  <div class="controls">
   <button id="play" type="button" aria-label="Pause"></button>
   <span id="time" class="num"></span>
   <span class="grow"></span>
   <div class="speeds" role="group" aria-label="Speed"></div>
   <button class="skip" id="next" type="button" title="Jump to the next change in a file"><svg class="ico" viewBox="0 0 24 24"><path d="M5 5l9 7-9 7zM18 5v14"/></svg><span>Next change</span></button>
   <button class="skip" id="end" type="button" title="Show the finished files"><svg class="ico" viewBox="0 0 24 24"><path d="M4 5l7 7-7 7zM12 5l7 7-7 7z"/></svg><span>Skip to end</span></button>
  </div>
 </div>
</section>
<section id="files" aria-label="Files">
 <div id="tabs" role="tablist"></div>
 <div id="tool"><div id="now"></div><button id="follow" type="button" aria-pressed="true" title="Switch to whichever file the model is working on"><i></i>Follow along</button></div>
 <div id="view"></div>
</section>
<div id="poster" aria-hidden="true"></div>
<!--FILES-->
<!--DATA-->
<script>
(() => {
'use strict';
const D = JSON.parse(document.getElementById('luma-replay').textContent);
const $ = (id) => document.getElementById(id);
const el = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text != null) e.textContent = text; return e; };
const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
const pic = (i) => 'data:image/jpeg;base64,' + D.images[i];
const icon = (d) => `<svg class="ico" viewBox="0 0 24 24" aria-hidden="true">${d}</svg>`;
const I = {
  read: '<path d="M6 3h8l4 4v14H6zM14 3v4h4M9 12h6M9 16h6"/>', create: '<path d="M6 3h8l4 4v14H6zM14 3v4h4M12 11v6M9 14h6"/>',
  edit: '<path d="M4 20l1-4L16 5l3 3L8 19zM14 7l3 3"/>', film: '<path d="M4 5h16v14H4zM8 5v14M16 5v14M4 10h4M4 14h4M16 10h4M16 14h4"/>',
  done: '<path d="M5 12.5l4.5 4.5L19 7"/>', bad: '<path d="M7 7l10 10M17 7L7 17"/>', chev: '<path d="M9 6l6 6-6 6"/>', clip: '<path d="M8 12l6-6a3 3 0 0 1 4 4l-8 8a5 5 0 0 1-7-7l7-7"/>',
  sd: '<path fill="currentColor" stroke="none" d="M12 1.500c1.300 5.600 3.200 8 10.500 10.500C15.200 14.500 13.300 16.900 12 22.500 10.700 16.900 8.800 14.500 1.500 12 8.800 9.500 10.700 7.100 12 1.500z"/>',
};
const DOTS = '<svg class="dots" viewBox="0 0 18 18" aria-hidden="true"><circle r="2.300" cx="5.400" cy="4"/><circle r="2.300" cx="13.300" cy="7.200"/><circle r="2.300" cx="11.200" cy="14.400"/><circle r="2.300" cx="4" cy="11.900"/></svg>';
const KIND = { docx: ['W', '#3570d4', 'Word document'], xlsx: ['X', '#1d8a55', 'Excel workbook'], pptx: ['P', '#d0562f', 'PowerPoint deck'], svg: ['✦', '#8a5cf0', 'Picture'], html: ['✦', '#8a5cf0', 'Web page'], png: ['▣', '#17a2a2', 'PNG map'], glb: ['◆', '#d9a441', '3D model'], mp4: ['▶', '#c23a78', 'Film'] };
const badge = (ext) => `<span class="kind" style="--c:${KIND[ext][1]}">${KIND[ext][0]}</span>`;
const fileOf = (name) => D.files.find((f) => f.name === name);
const clock = (ms) => { const s = Math.floor(ms / 1000); return (s >= 3600 ? Math.floor(s / 3600) + ':' + String(Math.floor(s / 60) % 60).padStart(2, '0') : Math.floor(s / 60)) + ':' + String(s % 60).padStart(2, '0'); };
const span = (ms) => ms < 10000 ? (ms / 1000).toFixed(1) + ' s' : ms < 60000 ? Math.round(ms / 1000) + ' s' : Math.floor(ms / 60000) + ' min ' + Math.round(ms % 60000 / 1000) + ' s';
const count = (n) => n >= 1e6 ? (n / 1e6).toFixed(1) + 'M' : n >= 10000 ? Math.round(n / 1000) + 'k' : n.toLocaleString('en');
const still = matchMedia('(prefers-reduced-motion:reduce)').matches;

/* ---- what happened when ---- */
const E = D.events, TOTAL = Math.max(1, D.total);
const startOf = {}, endOf = {}, lastSize = {};
for (const e of E) {
  if (e[0] === 'c') startOf[e[2]] = e[1];
  if (e[0] === 'e') endOf[e[2]] = e[1];
  if (e[0] === 'a') lastSize[e[2]] = e[3];
}
// The time before an event belongs to what it brought: thinking, a message,
// or a call's arguments.
const segments = [];
let spent = { r: 0, x: 0, a: 0, s: 0 };
{
  let from = 0;
  const kindOf = (e) => e[0] === 'a' || e[0] === 'c' ? (D.calls[e[2]].by ? 's' : 'a') : e[0] === 'x' ? 'x' : 'r';
  for (const e of E) {
    if (e[0] === 't' || e[0] === 'e' || e[1] <= from) continue;
    const kind = kindOf(e), last = segments.at(-1);
    spent[kind] += e[1] - from;
    if (last && last.kind === kind) last.to = e[1]; else segments.push({ kind, from, to: e[1] });
    from = e[1];
  }
}
const changes = E.filter((e) => e[0] === 'e' && D.calls[e[2]].version != null && D.calls[e[2]].ok).map((e) => e[1]);

/* ---- the chat ---- */
const log = $('log');
let at = 0, cursor = 0, tail = [], group = null, dirty = new Set();
const fileState = {};

function inline(text) {
  return esc(text).replace(/\*\*([^*\n]+)\*\*/g, '<b>$1</b>').replace(/`([^`\n]+)`/g, '<code>$1</code>');
}
function prose(text) {
  return text.split(/\n{2,}/).filter((p) => p.trim()).map((p) => {
    const lines = p.split('\n');
    if (lines.every((l) => /^\s*[-*\d]/.test(l) && /^\s*([-*]|\d+\.)\s/.test(l))) return '<ul>' + lines.map((l) => '<li>' + inline(l.replace(/^\s*([-*]|\d+\.)\s+/, '')) + '</li>').join('') + '</ul>';
    return '<p>' + lines.map((l) => inline(l.replace(/^#+\s*/, ''))).join('<br>') + '</p>';
  }).join('');
}
// A model working through ScaleDown writes steps: its sentences stay, the
// content it attaches becomes a chip that counts up.
function steps(text) {
  const parts = text.split(/^#{2,4}[ \t]*step\b[^\n]*(?:\n|$)/im);
  return prose(parts[0]) + parts.slice(1).map((p) => {
    const open = p.search(/^[ \t]*(```|~~~)/m);
    const said = open < 0 ? p : p.slice(0, open);
    return '<div class="step">' + prose(said) + (open < 0 ? '' : `<span class="attach">${icon(I.clip)}<span class="num">${(p.length - open).toLocaleString('en')} characters attached</span></span>`) + '</div>';
  }).join('');
}

class Thinking {
  constructor(t) {
    this.from = t; this.text = '';
    this.node = el('div', 'think live');
    this.node.innerHTML = `<button type="button" class="row">${DOTS}<span class="what">Thinking</span><span class="num side"></span></button><div class="thoughts"></div>`;
    this.head = this.node.firstChild; this.body = this.node.lastChild;
    this.head.onclick = () => this.node.classList.toggle('open');
  }
  add(text) { this.text += text; }
  draw() {
    const live = this.to == null;
    this.node.classList.toggle('live', live);
    // While it streams only the end shows; the whole of it waits for a click.
    const shown = live && !this.node.classList.contains('open') ? this.text.slice(-1500) : this.text;
    if (this.body.textContent !== shown) this.body.textContent = shown;
    if (live) { this.body.scrollTop = this.body.scrollHeight; this.head.querySelector('.side').textContent = span(Math.max(0, at - this.from)); }
    else if (!this.closed) { this.closed = true; this.head.innerHTML = `<span class="what">Thought for ${span(this.to - this.from)}</span><span class="chev">${icon(I.chev)}</span>`; this.head.hidden = this.to - this.from < 400 && !this.text; }
  }
}
class Saying {
  constructor(t) { this.from = t; this.text = ''; this.node = el('div', 'say'); }
  add(text) { this.text += text; }
  draw() {
    this.node.innerHTML = D.scaleDown ? steps(this.text) : prose(this.text);
    this.node.hidden = !this.text.trim();
    const last = this.node.querySelector(':scope>:last-child');
    if (this.to == null && last) last.classList.add('caret');
  }
}
const RUNNING = { list_sources: 'Looking for sources', read_source: 'Reading a source', create_file: 'Creating a file', set_theme: 'Setting the theme', edit_document: 'Writing the document', edit_slides: 'Drawing slides', edit_sheet: 'Filling a sheet', write_file: 'Writing a file', replace_in_file: 'Touching up a file', draw_image: 'Drawing a PNG map', build_model: 'Building a 3D model', edit_film: 'Animating a scene', look_at_file: 'Looking at a file', finish: 'Finishing' };
const iconOf = (name) => name === 'edit_film' ? I.film : /read|list|look|review/.test(name) ? I.read : name === 'create_file' ? I.create : name === 'finish' ? I.done : I.edit;
class Call {
  constructor(id, t) {
    this.id = id; this.c = D.calls[id]; this.from = t; this.size = 0;
    this.node = el('div', 'call');
    this.node.innerHTML = '<button type="button" class="row"></button><div class="more-in"></div>';
    this.head = this.node.firstChild;
    this.head.onclick = () => {
      if (this.to == null) return;
      const box = this.node.lastChild;
      if (!box.firstChild) {
        const part = (title, text) => { if (!text) return; box.append(el('h4', '', title), el('pre', '', text)); };
        part('Step for ScaleDown', this.c.step);
        part(this.c.review ? (this.c.args ? 'Sent back' : '') : this.c.name, this.c.args);
        part('Answer', this.c.answer);
      }
      this.node.classList.toggle('open');
    };
  }
  draw() {
    const c = this.c, running = this.to == null;
    const via = c.by ? `<span class="via" title="ScaleDown ${c.by}">${icon(I.sd)}${c.by}</span>` : '';
    if (running) {
      const what = c.review ? `Reviewing ${esc(c.file || 'the files')}` : c.by ? 'Turning the step into a tool call' : (RUNNING[c.name] || 'Using a tool');
      this.head.innerHTML = `${DOTS}<span class="what">${what}</span><span class="side num">${via}${this.size > 200 ? count(this.size) + ' characters' : span(Math.max(0, at - this.from))}</span>`;
    } else if (!this.closed) {
      this.closed = true;
      this.node.classList.toggle('bad', !c.ok);
      this.head.innerHTML = `<span class="mark">${icon(c.ok ? iconOf(c.name) : I.bad)}</span><span class="what">${esc(c.label || c.name)}</span><span class="side num">${via}${span(this.to - this.from)}<span class="chev">${icon(I.chev)}</span></span>`;
    }
  }
}

function close(t) { for (const s of tail) if (s.to == null && !(s instanceof Call)) { s.to = t; dirty.add(s); } }
function put(segment) {
  if (segment instanceof Call) {
    if (!group) { group = el('div', 'calls'); log.append(group); }
    group.append(segment.node);
  } else { group = null; log.append(segment.node); }
  tail.push(segment); dirty.add(segment);
}
const openCalls = {};
function apply(e) {
  const [kind, t] = e;
  if (kind === 't') { close(t); put(new Thinking(t)); }
  else if (kind === 'r' || kind === 'x') {
    const type = kind === 'r' ? Thinking : Saying;
    let last = tail.at(-1);
    if (!(last instanceof type) || last.to != null) {
      // An answer of only white space before a call is nothing to show.
      if (kind === 'x' && !e[2].trim()) return;
      close(t); last = new type(t); put(last);
    }
    last.add(e[2]); dirty.add(last);
  } else if (kind === 'c') { close(t); const call = new Call(e[2], t); openCalls[e[2]] = call; put(call); }
  else if (kind === 'a') { const call = openCalls[e[2]]; if (call) { call.size = e[3]; dirty.add(call); } }
  else if (kind === 'e') {
    const call = openCalls[e[2]], c = D.calls[e[2]];
    if (call) { call.to = t; dirty.add(call); delete openCalls[e[2]]; }
    if (c.ok && c.version != null && c.file) { fileState[c.file] = { version: c.version, at: t }; freshFile = c.file; }
  }
}

function reset() {
  for (const n of [...log.children]) if (!n.classList.contains('me')) n.remove();
  for (const o of [fileState, openCalls]) for (const k in o) delete o[k];
  cursor = 0; tail = []; group = null; dirty = new Set(); freshFile = null; ended = false;
}

/* ---- the files ---- */
let active = null, follow = true, freshFile = null, ended = false, shownKey = '', chosen = {}, filmView = null, filmFrom = 0;
const blobs = {};
function working() {
  // The file the running call is about. The recording knows its name; a
  // person watching sees the same thing a moment later.
  const ids = Object.keys(openCalls);
  return ids.length ? D.calls[ids[0]] : null;
}
function filesNow() { return ended ? D.files.filter((f) => D.finals[f.name] || fileState[f.name]) : D.files.filter((f) => fileState[f.name]); }
function stateOf(name) {
  const list = D.versions[name] || [], s = fileState[name];
  const v = list[s ? s.version : list.length - 1] || { pages: [], changed: [] };
  const last = D.finals[name];
  return ended && last ? { ...v, ...(last.pages ? { pages: last.pages } : {}), changed: [] } : v;
}
function drawTabs() {
  const list = filesNow(), bar = $('tabs'), busy = working()?.file;
  const key = list.map((f) => f.name + (f.name === busy)).join('|') + active;
  if (bar.dataset.key === key) return;
  bar.dataset.key = key;
  const known = new Map([...bar.children].map((b) => [b.dataset.name, b]));
  for (const f of list) {
    let b = known.get(f.name);
    if (!b) {
      b = el('button'); b.type = 'button'; b.dataset.name = f.name; b.title = f.name; b.setAttribute('role', 'tab');
      b.onclick = () => { setFollow(false); open(f.name); };
      bar.append(b);
    }
    known.delete(f.name);
    const html = badge(f.ext) + '<span>' + esc(f.name) + '</span>' + (f.name === busy && !ended ? '<span class="busy" title="Being written"></span>' : '');
    if (b.dataset.html !== html) { b.dataset.html = html; b.innerHTML = html; }
    b.setAttribute('aria-selected', f.name === active);
  }
  known.forEach((b) => b.remove());
}
function open(name) {
  if (active !== name) { active = name; shownKey = ''; }
  drawTabs(); drawFile();
  document.querySelector('#tabs [aria-selected=true]')?.scrollIntoView({ block: 'nearest', inline: 'nearest' });
}
// The finished film can be watched at any moment of the replay; until the end
// its tab opens on the scenes as the model was making them.
const hasFilm = (name) => !!D.finals[name]?.film;
const filmShown = (name) => hasFilm(name) && (filmView || (ended ? 'film' : 'scenes')) === 'film';
function watchFilm(from) {
  filmView = 'film'; filmFrom = from; setFollow(false);
  if (!ended) setPlaying(false);
  shownKey = ''; $('now').dataset.text = ''; $('view').querySelector('video')?.remove(); drawFile();
}
function setFollow(on) { follow = on; $('follow').setAttribute('aria-pressed', on); }

function pageImg(page, fresh) {
  const box = el('div', 'sheet' + (fresh && !still ? ' new' : ''));
  const img = new Image(); img.alt = page.n; img.src = pic(page.i); box.append(img);
  return box;
}
function ghost(text) {
  const g = el('div', 'ghost'); g.innerHTML = `<span></span><i style="width:72%"></i><i style="width:88%"></i><i style="width:54%"></i><div class="sheen"></div>`;
  g.firstChild.textContent = text; return g;
}
function drawFile() {
  const view = $('view'), now = $('now'), call = working();
  const busy = call && call.file === active && !ended;
  const f = active && fileOf(active);
  if (!f) {
    if (shownKey !== 'none') {
      shownKey = 'none';
      view.innerHTML = '<div class="empty"><svg width="54" height="54" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.1"><path d="M6 3h8l4 4v14H6zM14 3v4h4"/></svg><div>The files appear here<br>as soon as the model makes them</div></div>';
      now.textContent = '';
    }
    return;
  }
  const s = stateOf(active), pages = s.pages || [], film = filmShown(active);
  const key = film ? active + '|film' : [active, fileState[active]?.version, ended, busy, chosen[active], filmView].join('|');
  if (busy && call && f.ext !== 'docx') { /* text below keeps counting */ }
  const size = busy ? openCalls[Object.keys(openCalls)[0]].size : 0;
  const what = film ? describe(f, D.versions[active].at(-1), pages) : busy ? (RUNNING[call.name] || 'Working') + (size > 200 ? ' · ' + count(size) + ' characters' : '') : describe(f, s, pages);
  if (now.dataset.text !== what + ended + active) {
    now.dataset.text = what + ended + active;
    now.innerHTML = (busy && !film ? DOTS : '') + `<span class="num">${esc(what)}</span>` + (hasFilm(active) ? `<div class="flip"><button type="button" aria-pressed="${film}">${PLAY}Play film</button><button type="button" aria-pressed="${!film}">Scenes</button></div>` : '');
    now.querySelectorAll('.flip button').forEach((b, i) => { b.onclick = () => { if (!i) { watchFilm(0); return; } filmView = 'scenes'; now.dataset.text = ''; drawFile(); }; });
  }
  // Source code types itself out while its call streams.
  if (busy && (f.ext === 'svg' || f.ext === 'html') && call.name === 'write_file' && call.ok) {
    const src = D.versions[active][call.version].src, full = lastSize[D.calls.indexOf(call)] || 1;
    if (!shownKey.startsWith('code')) { shownKey = 'code'; view.innerHTML = '<div class="pane"><div class="code"><div></div></div></div>'; }
    view.querySelector('.code div').textContent = src.slice(0, Math.floor(src.length * Math.min(1, size / full))).slice(-5000);
    return;
  }
  if (shownKey === key) return;
  if (film && view.querySelector('video')?.dataset.name === active) { shownKey = key; return; }
  const fresh = new Set(!ended && freshFile === active ? s.changed : []);
  freshFile = freshFile === active ? null : freshFile;
  const before = view.querySelector('.scroll'), keep = shownKey.split('|')[0] === active && before ? before.scrollTop : 0;
  shownKey = key;
  const pane = el('div', 'pane');
  if (!film && !pages.length && !s.src) {
    pane.innerHTML = `<div class="empty">${badge(f.ext)}<div><b>${esc(f.title || f.name)}</b><br>${busy ? 'The first part is on its way' : 'Still an empty ' + KIND[f.ext][2].toLowerCase()}</div></div>`;
    view.replaceChildren(pane); return;
  }
  if (f.ext === 'docx') {
    const scroll = el('div', 'scroll'), list = el('div', 'pages'); scroll.append(list); pane.append(scroll);
    pages.forEach((p, i) => list.append(pageImg(p, fresh.has(i))));
    if (busy) list.append(ghost(RUNNING[call.name] + '…'));
    view.replaceChildren(pane); scroll.scrollTop = keep;
    const target = busy && follow ? list.lastChild : fresh.size ? list.children[Math.min(...fresh)] : null;
    if (target) settle(list, () => scroll.scrollTo({ top: target.offsetTop - 12, behavior: still ? 'auto' : 'smooth' }));
  } else if (f.ext === 'pptx') {
    if (fresh.size) chosen[active] = Math.max(...fresh);
    const i = Math.min(chosen[active] ?? 0, pages.length - 1);
    const stage = el('div', 'stage'), strip = el('div', 'strip');
    const big = pageImg(pages[i], fresh.has(i)); big.firstChild.onload = () => { const m = big.firstChild; stage.style.setProperty('--ratio', m.naturalWidth / m.naturalHeight); };
    stage.append(big);
    pages.forEach((p, n) => {
      const b = el('button'); b.type = 'button'; b.setAttribute('aria-current', n === i); b.setAttribute('aria-label', p.n);
      const img = new Image(); img.src = pic(p.i); img.alt = ''; b.append(img, el('em', '', n + 1));
      if (fresh.has(n) && !still) b.classList.add('new');
      b.onclick = () => { chosen[active] = n; drawFile(); };
      strip.append(b);
    });
    if (busy) { const w = el('div', 'wait'); w.innerHTML = '<div class="sheen"></div>'; strip.append(w); }
    pane.append(stage, strip); view.replaceChildren(pane);
    settle(strip, () => { const b = busy && follow ? strip.lastChild : strip.children[i]; strip.scrollTo({ left: b.offsetLeft - strip.clientWidth / 2 + 50 }); });
  } else if (f.ext === 'xlsx') {
    if (fresh.size) chosen[active] = Math.max(...fresh);
    const i = Math.min(chosen[active] ?? 0, pages.length - 1);
    const scroll = el('div', 'scroll book'), names = el('div', 'names');
    scroll.append(pageImg(pages[i], fresh.has(i)));
    pages.forEach((p, n) => {
      const b = el('button', '', p.n); b.type = 'button'; b.setAttribute('aria-selected', n === i);
      b.onclick = () => { chosen[active] = n; drawFile(); };
      names.append(b);
    });
    pane.append(scroll, names); view.replaceChildren(pane);
  } else if (f.ext === 'svg') {
    pane.innerHTML = '<div class="art"><img class="in" alt=""></div>';
    const img = pane.querySelector('img'); img.alt = f.title; img.src = 'data:image/svg+xml;charset=utf-8,' + encodeURIComponent(s.src);
    view.replaceChildren(pane);
  } else if (f.ext === 'png') {
    pane.innerHTML = '<div class="art"><img class="in" alt=""></div>';
    const img = pane.querySelector('img'); img.alt = f.title || f.name; img.src = pic(pages[0].i);
    view.replaceChildren(pane);
  } else if (f.ext === 'glb') {
    const kb = Math.round((s.bytes || D.finals[active]?.bytes || 0) / 1024);
    pane.innerHTML = `<div class="empty">${badge('glb')}<div><b>${esc(f.title || f.name)}</b><br>3D Blender .glb model (${kb.toLocaleString('en')} KB)<br>Open the attached .glb file to inspect in 3D.</div></div>`;
    view.replaceChildren(pane);
  } else if (f.ext === 'html') {
    const frame = el('iframe', 'page-frame'); frame.setAttribute('sandbox', 'allow-scripts'); frame.title = f.title; frame.srcdoc = s.src;
    pane.append(frame); view.replaceChildren(pane);
  } else if (film) {
    const art = el('div', 'art'), video = el('video'); video.dataset.name = active; video.controls = true; video.loop = true; video.playsInline = true; video.muted = true; video.src = filmUrl(active); video.currentTime = filmFrom;
    video.onerror = () => { art.innerHTML = '<div class="empty"><div>This film can\'t be played here.<br>Open the file itself to watch it.</div></div>'; };
    art.append(video); pane.append(art); view.replaceChildren(pane);
    if (!document.documentElement.classList.contains('banner')) video.play().catch(() => {});
  } else {
    const scroll = el('div', 'scroll'), list = el('div', 'pages'); scroll.append(list); pane.append(scroll);
    (s.scenes || []).forEach((scene, n) => {
      const line = el('div', 'shot'); line.append(el('b', '', `${n + 1}. ${scene.n}`), el('span', 'num', scene.s + ' s'));
      const grid = el('div', 'grid');
      for (let k = n * 3; k < n * 3 + 3 && k < pages.length; k++) { const fig = el('figure', fresh.has(k) && !still ? 'new' : ''); if (hasFilm(active)) { const go = el('button', 'go'); go.type = 'button'; go.innerHTML = PLAY; go.setAttribute('aria-label', `Play the film from scene ${n + 1}`); go.onclick = () => watchFilm(filmStart(active, n)); fig.append(go); } const img = new Image(); img.alt = ''; img.src = pic(pages[k].i); fig.append(img); grid.append(fig); }
      list.append(line, grid);
    });
    if (busy) list.append(ghost('Animating the next scene…'));
    view.replaceChildren(pane);
    if (fresh.size || busy) settle(list, () => scroll.scrollTo({ top: scroll.scrollHeight, behavior: still ? 'auto' : 'smooth' })); else scroll.scrollTop = keep;
  }
}
function settle(box, then) { Promise.all([...box.querySelectorAll('img')].map((i) => i.decode().catch(() => {}))).then(then); }
function describe(f, s, pages) {
  const n = pages.length, many = (w) => `${n} ${w}${n === 1 ? '' : 's'}`;
  const text = f.ext === 'docx' ? many('page') : f.ext === 'pptx' ? many('slide') : f.ext === 'xlsx' ? many('sheet') : f.ext === 'png' ? (s.w && s.h ? `${s.w}×${s.h} PNG` : 'PNG map') : f.ext === 'glb' ? (s.bytes ? `${Math.round(s.bytes / 1024).toLocaleString('en')} KB .glb` : '3D model') : f.ext === 'mp4' ? (s.scenes ? `${s.scenes.length} scene${s.scenes.length === 1 ? '' : 's'} · ${s.scenes.reduce((a, b) => a + b.s, 0).toFixed(0)} seconds` : '') : KIND[f.ext][2];
  return (f.title && f.title !== f.name ? f.title + ' · ' : '') + text;
}
// Where scene [n] starts in the finished film.
function filmStart(name, n) { return (D.versions[name].at(-1).scenes || []).slice(0, n).reduce((sum, s) => sum + s.s, 0); }
function filmUrl(name) {
  if (!blobs[name]) {
    const holder = [...document.querySelectorAll('.luma-file')].find((x) => x.dataset.name === name);
    const raw = atob(holder.textContent.trim()), bytes = new Uint8Array(raw.length);
    for (let i = 0; i < raw.length; i++) bytes[i] = raw.charCodeAt(i);
    blobs[name] = URL.createObjectURL(new Blob([bytes], { type: 'video/mp4' }));
  }
  return blobs[name];
}

/* ---- the end ---- */
// Whether ScaleDown's review made the files any better, also when it didn't.
function reviewed() {
  const r = D.review; if (!r) return '';
  const list = (word, labels) => labels.length ? ` ${word}: ${labels.map(esc).join(', ')}.` : '';
  return `<p>ScaleDown's review: ${r.before} of ${r.all} file checks before it, ${r.after} after.${list('Fixed', r.fixed)}${list('Lost', r.broken)}</p>`;
}
function results() {
  if (D.summary) { const say = el('div', 'say'); say.innerHTML = prose(D.summary); log.append(say); }
  const chips = el('div', 'chips');
  for (const f of filesNow()) { const b = el('button', 'chip'); b.type = 'button'; b.innerHTML = badge(f.ext) + esc(f.name); b.onclick = () => { setFollow(false); open(f.name); document.body.classList.add('show-files'); label(); }; chips.append(b); }
  log.append(chips);
  const pass = D.checks.filter((c) => c.pass).length, all = D.checks.length, C = 2 * Math.PI * 30;
  const box = el('div', 'result');
  const made = D.calls.filter((c) => !c.review && !c.interrupted), worked = made.filter((c) => c.ok).length;
  const nums = [[span(TOTAL), 'model time'], [span(spent.r), 'thinking'], [span(spent.a + spent.x), D.scaleDown ? 'writing' : 'writing and calls'], ...(D.scaleDown ? [[span(spent.s), 'ScaleDown']] : []), [`${worked} of ${made.length}`, 'calls worked'], ...(D.scaleDown ? [[String(D.sentBack || 0), 'sent back']] : [])];
  box.innerHTML = `<div class="top"><div class="ring"><svg viewBox="0 0 70 70"><circle cx="35" cy="35" r="30"/><circle cx="35" cy="35" r="30" stroke-dasharray="${C * pass / all} ${C}"/></svg><b class="num">${pass}/${all}</b></div><div><h2>${pass} of ${all} checks passed</h2><p>What can be measured. How good it looks is yours to judge.</p>${reviewed()}</div></div>`
    + `<div class="nums num">${nums.map(([a, b]) => `<div><b>${a}</b><span>${b}</span></div>`).join('')}</div>`
    + [...new Set(D.checks.map((c) => c.group))].map((g) => `<div class="group">${esc(g)}</div>` + D.checks.filter((c) => c.group === g).map((c) => `<div class="check${c.pass ? '' : ' no'}">${icon(c.pass ? I.done : I.bad)}<span>${esc(c.label)}</span><span>${esc(c.detail)}</span></div>`).join('')).join('');
  log.append(box);
}

function usage() {
  const line = (cls, mark, who, t) => {
    if (!t) return '';
    const about = t.total
      ? `<span title="${t.input.toLocaleString('en')} read${t.cached ? ' (' + t.cached.toLocaleString('en') + ' from cache)' : ''}, ${t.output.toLocaleString('en')} written"><b>${count(t.total)}</b> tokens</span><span><b>${count(t.output)}</b> written</span><span><b>${t.tps || '–'}</b> tokens/s on average</span>`
      : '<span>token use not reported</span>';
    return `<div class="${cls}"><span class="who">${mark}${esc(who)}</span>${about}</div>`;
  };
  $('usage').innerHTML = line('main num', '<svg width="15" height="15" viewBox="0 0 24 24"><path d="M20 14.6A8.6 8.6 0 0 1 9.400 4a8.600 8.600 0 1 0 10.600 10.600z" fill="var(--accent)"/></svg>', D.model, D.mainTokens)
    + (D.scaleDown ? line('helper num', icon(I.sd), 'ScaleDown', D.helperTokens) : '');
}

/* ---- the player ---- */
const SPEEDS = [1, 2, 5, 20];
let speed = 1, playing = false, last = 0, stick = true;
const PLAY = '<svg width="16" height="16" viewBox="0 0 16 16"><path d="M4 2.500v11l9-5.500z"/></svg>', PAUSE = '<svg width="16" height="16" viewBox="0 0 16 16"><path d="M4 3h3v10H4zM9 3h3v10H9z"/></svg>', AGAIN = '<svg width="17" height="17" viewBox="0 0 24 24" style="fill:none;stroke:currentColor;stroke-width:2.500;stroke-linecap:round;stroke-linejoin:round"><path d="M4 12a8 8 0 1 0 2.600-5.900M4 4v4.500h4.500"/></svg>';
function setPlaying(on) {
  if (on && at >= TOTAL) seek(0);
  playing = on; last = performance.now();
  document.body.classList.toggle('paused', !on);
  const b = $('play'); b.innerHTML = on ? PAUSE : at >= TOTAL ? AGAIN : PLAY; b.setAttribute('aria-label', on ? 'Pause' : at >= TOTAL ? 'Play again' : 'Play');
  if (on) requestAnimationFrame(tick);
}
log.addEventListener('scroll', () => { stick = log.scrollHeight - log.scrollTop - log.clientHeight < 60; }, { passive: true });
function render() {
  while (cursor < E.length && E[cursor][1] <= at) apply(E[cursor++]);
  const done = at >= TOTAL;
  if (done && !ended) { close(at); for (const s of tail) if (s.to == null) { s.to = at; dirty.add(s); } for (const k in openCalls) delete openCalls[k]; }
  const live = tail.at(-1); if (live && live.to == null) dirty.add(live);
  for (const s of dirty) s.draw();
  dirty.clear();
  if (done && !ended) { ended = true; shownKey = ''; results(); if (follow || !active) active = active && D.finals[active] ? active : D.files[0]?.name; }
  if (follow && !ended) { const name = working()?.file; const to = name && fileState[name] ? name : freshFile; if (to && to !== active) { active = to; shownKey = ''; } }
  if (active && !ended && !fileState[active]) { active = Object.keys(fileState).at(-1) || null; shownKey = ''; }
  if (!active) active = Object.keys(fileState)[0] || null;
  drawTabs(); drawFile();
  if (stick) log.scrollTop = log.scrollHeight;
  if (done && stick) { stick = false; log.querySelector('.result').previousElementSibling.scrollIntoView({ block: 'start' }); log.scrollTop -= 70; }
  $('head').style.left = at / TOTAL * 100 + '%';
  $('time').textContent = clock(at) + ' / ' + clock(TOTAL);
  const bar = $('bar'); bar.setAttribute('aria-valuemax', Math.round(TOTAL / 1000)); bar.setAttribute('aria-valuenow', Math.round(at / 1000)); bar.setAttribute('aria-valuetext', clock(at) + ' of ' + clock(TOTAL));
  $('usage').hidden = !ended; $('follow').hidden = ended;
  $('next').disabled = !changes.some((c) => c > at); $('end').disabled = done;
}
function tick(now) {
  if (!playing) return;
  at = Math.min(TOTAL, at + Math.min(250, now - last) * speed); last = now;
  render();
  if (at >= TOTAL) setPlaying(false); else requestAnimationFrame(tick);
}
function seek(to) {
  to = Math.min(TOTAL, Math.max(0, to));
  if (to < at || ended) { reset(); shownKey = ''; }
  at = to; stick = true; render();
  if (at >= TOTAL && playing) setPlaying(false); else if (!playing) setPlaying(false);
}
const bar = $('bar');
function paintBar() {
  const c = bar.querySelector('canvas'), w = c.clientWidth, dpr = devicePixelRatio || 1;
  c.width = w * dpr; c.height = 8 * dpr;
  const g = c.getContext('2d'); g.scale(dpr, dpr);
  const css = getComputedStyle(document.documentElement), v = (n) => css.getPropertyValue(n).trim();
  const color = { r: v('--border'), x: v('--text2'), a: v('--accent'), s: v('--sd') };
  for (const s of segments) { g.fillStyle = color[s.kind]; const x = s.from / TOTAL * w; g.fillRect(x, 0, Math.max(1, s.to / TOTAL * w - x), 8); }
}
let dragging = false;
const toTime = (e) => { const r = bar.getBoundingClientRect(); return (e.clientX - r.left) / r.width * TOTAL; };
bar.addEventListener('pointerdown', (e) => { dragging = true; bar.setPointerCapture(e.pointerId); seek(toTime(e)); });
bar.addEventListener('pointermove', (e) => { if (dragging) seek(toTime(e)); });
bar.addEventListener('pointerup', () => { dragging = false; last = performance.now(); });
$('play').onclick = () => setPlaying(!playing);
$('next').onclick = () => { const to = changes.find((c) => c > at); if (to != null) seek(to + 1); };
$('end').onclick = () => seek(TOTAL);
$('follow').onclick = () => { setFollow(!follow); if (follow) render(); };
for (const s of SPEEDS) { const b = el('button', 'num', s + '×'); b.type = 'button'; b.setAttribute('aria-pressed', s === speed); b.onclick = () => { speed = s; document.querySelectorAll('.speeds button').forEach((x) => x.setAttribute('aria-pressed', x === b)); }; document.querySelector('.speeds').append(b); }
addEventListener('keydown', (e) => {
  if (e.target.closest('button,video,iframe') && (e.key === ' ' || e.key === 'Enter')) return;
  if (e.key === ' ') { e.preventDefault(); setPlaying(!playing); }
  else if (e.key === 'ArrowRight') { e.preventDefault(); seek(at + 5000); }
  else if (e.key === 'ArrowLeft') { e.preventDefault(); seek(at - 5000); }
  else if (e.key === 'End' && e.target === bar) seek(TOTAL);
  else if (e.key === 'Home' && e.target === bar) seek(0);
});
function label() { $('switch').textContent = document.body.classList.contains('show-files') ? 'Show chat' : 'Show files'; }
$('switch').onclick = () => { document.body.classList.toggle('show-files'); label(); };
addEventListener('resize', paintBar);
matchMedia('(prefers-color-scheme:light)').addEventListener('change', paintBar);

/* ---- start ---- */
$('model').textContent = D.model + (D.effort ? ' · ' + D.effort : '');
if (D.scaleDown) { $('sd').hidden = false; $('sd').innerHTML = icon(I.sd) + 'Calls by ScaleDown'; }
{
  const me = el('div', 'me'), body = el('div', 'body'), more = el('button', 'more', 'Show all'); more.type = 'button';
  body.innerHTML = prose(D.prompt.replace(/([^\n])\n(?!\n|\s*([-*]|\d+\.)\s)\s*/g, '$1 '));
  more.onclick = () => { more.textContent = me.classList.toggle('open') ? 'Show less' : 'Show all'; };
  me.append(body, more); log.append(me);
}
usage(); paintBar(); render(); setPlaying(true);

// The renderer asks for this before it takes the picture for the list.
window.lumaDocumentBanner = () => {
  setPlaying(false); seek(TOTAL);
  const root = document.documentElement; root.classList.add('banner'); if (D.scaleDown) root.classList.add('sd');
  const of = (ext) => { const f = D.files.find((x) => x.ext === ext && (D.finals[x.name] || D.versions[x.name]?.length)); return f ? { f, pages: D.finals[f.name]?.pages || D.versions[f.name].at(-1).pages } : null; };
  const deck = of('pptx')?.pages || [], doc = of('docx')?.pages || [], film = of('mp4')?.pages || [], sheet = of('xlsx')?.pages || [];
  const add = (page, style) => { if (!page) return; const img = new Image(); img.src = pic(page.i); Object.assign(img.style, style); $('poster').append(img); };
  add(film[Math.floor(film.length / 2)], { width: '46%', right: '-5%', top: '-3%', transform: 'rotate(5deg)' });
  add(sheet[0], { width: '40%', left: '-6%', bottom: '-12%', transform: 'rotate(5deg)' });
  add(deck[Math.min(2, deck.length - 1)], { width: '44%', right: '-4%', bottom: '-4%', transform: 'rotate(-5deg)' });
  add(deck[0], { width: '62%', left: '24%', top: '25%', transform: 'rotate(1.500deg)' });
  add(doc[0], { width: '27%', left: '7%', top: '10%', transform: 'rotate(-6deg)' });
};
document.documentElement.dataset.ready = 'true';
})();
</script>
</body></html>
''';
