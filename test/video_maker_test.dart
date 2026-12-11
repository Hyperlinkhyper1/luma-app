import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/converter/media/ffmpeg_service.dart';
import 'package:luma/features/converter/video_maker/export/audio_mix.dart';
import 'package:luma/features/converter/video_maker/export/video_exporter.dart';
import 'package:luma/features/converter/video_maker/model/video_editor_controller.dart';
import 'package:luma/features/converter/video_maker/model/video_project.dart';
import 'package:luma/features/converter/video_maker/model/video_project_store.dart';
import 'package:luma/features/converter/video_maker/modules/video_module.dart';
import 'package:luma/features/converter/video_maker/modules/wrapped_preset.dart';
import 'package:luma/features/converter/video_maker/render/frame_renderer.dart';
import 'package:luma/features/converter/video_maker/render/scene_kit.dart';
import 'package:luma/features/converter/video_maker/ui/video_maker_view.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/l10n/app_localizations_en.dart';
import 'package:luma/theme/luma_theme.dart';

ImageClip _still(String id, double seconds,
        [ClipTransition transition = ClipTransition.none]) =>
    ImageClip(
        id: id, duration: seconds, path: '$id.png', transition: transition);

VideoProject _project(List<TrackClip> clips) => VideoProject.create(
    name: 'Test', aspect: VideoAspect.portrait, clips: clips);

class _MemoryStore extends VideoProjectStore {
  final Map<String, VideoProject> saved = {};

  @override
  Future<List<VideoProject>> list() async => saved.values.toList();

  @override
  Future<void> save(VideoProject project) async => saved[project.id] = project;

  @override
  Future<void> delete(String id) async => saved.remove(id);
}

void main() {
  group('project', () {
    test('survives a round trip through JSON', () {
      final project = VideoProject(
        id: 'v1',
        name: 'Mine',
        aspect: VideoAspect.social,
        updatedAt: DateTime(2026, 12, 11),
        clips: const [
          ModuleClip(
            id: 'm',
            duration: 3.5,
            moduleId: 'wrapped.intro',
            paletteId: 'night',
            values: {'year': '2027'},
            offset: 1.25,
          ),
          ImageClip(
            id: 'i',
            duration: 2,
            path: 'a.png',
            fill: false,
            motion: ImageMotion.panLeft,
            transition: ClipTransition.circle,
          ),
          VideoClip(
            id: 'v',
            duration: 2,
            path: 'a.mp4',
            sourceDuration: 9,
            trimStart: 1.5,
            hasAudio: true,
            volume: 0.4,
          ),
        ],
        overlays: const [
          OverlayItem(
            id: 'o',
            start: 1,
            duration: 2,
            text: 'Hi',
            look: TextLook.outline,
            animation: OverlayAnimation.typewriter,
          ),
        ],
        audio: const [
          AudioItem(
            id: 'a',
            path: 'a.mp3',
            name: 'a.mp3',
            start: 0.5,
            duration: 4,
            sourceDuration: 100,
            trimStart: 12,
          ),
        ],
        media: const [
          MediaFile(path: 'a.mp4', kind: MediaKind.video, duration: 9),
        ],
      );
      final back = VideoProject.fromJson(project.toJson())!;
      expect(back.toJson(), project.toJson());
    });

    test('skips what it cannot read instead of failing', () {
      final back = VideoProject.fromJson({
        'id': 'v',
        'clips': [
          {'kind': 'hologram', 'id': 'x'},
          'nonsense',
          {'kind': 'image', 'id': 'i', 'path': 'a.png', 'duration': 'long'},
        ],
        'overlays': 7,
      })!;
      expect(back.clips.single.id, 'i');
      expect(back.overlays, isEmpty);
    });

    test('finds the clip on screen, the last moment included', () {
      final p = _project([_still('a', 2), _still('b', 3)]);
      expect(p.positionAt(0)!.index, 0);
      expect(p.positionAt(2)!.index, 1);
      expect(p.positionAt(2)!.local, 0);
      expect(p.positionAt(5)!.index, 1);
      expect(p.positionAt(5.1), isNull);
    });

    test('music never makes the video longer', () {
      const song = AudioItem(
        id: 's',
        path: 's.mp3',
        name: 's',
        start: 0,
        duration: 180,
        sourceDuration: 180,
      );
      expect(_project([_still('a', 4)]).copyWith(audio: [song]).duration, 4);
      expect(_project([]).copyWith(audio: [song]).duration, 180);
    });

    test('every shape comes out with even sides', () {
      for (final a in VideoAspect.values) {
        for (final side in [720, 1080, 1440]) {
          final size = a.pixels(side);
          expect(size.width % 2, 0);
          expect(size.height % 2, 0);
          expect(size.shortestSide, side);
        }
      }
    });

    test('overlapping items land in separate rows', () {
      expect(packLanes([(0, 2), (1, 3), (2, 4), (0, 1)]), [0, 1, 0, 1]);
    });
  });

  group('editing', () {
    test('split cuts a video where the playhead stands', () {
      final c = VideoEditorController(_project([
        const VideoClip(
          id: 'v',
          duration: 6,
          path: 'a.mp4',
          sourceDuration: 10,
          trimStart: 2,
        ),
      ]));
      addTearDown(c.dispose);
      c.seek(2.5);
      expect(c.canSplit, isTrue);
      c.split();
      final [left, right] = c.project.clips.cast<VideoClip>();
      expect((left.trimStart, left.duration), (2, 2.5));
      expect((right.trimStart, right.duration), (4.5, 3.5));
      expect(c.duration, 6);
      c.undo();
      expect(c.project.clips, hasLength(1));
    });

    test('the back half of a split module carries on where it was', () {
      final module = wrappedPreset.modules.first.toClip(LEn());
      final c = VideoEditorController(_project([module]));
      addTearDown(c.dispose);
      c.seek(1.5);
      c.split();
      expect((c.project.clips.last as ModuleClip).offset, 1.5);
    });

    test('too close to an edge there is nothing to split', () {
      final c = VideoEditorController(_project([_still('a', 2)]));
      addTearDown(c.dispose);
      c.seek(0.1);
      expect(c.canSplit, isFalse);
      c.split();
      expect(c.project.clips, hasLength(1));
    });

    test('a video cannot be stretched past its file', () {
      final c = VideoEditorController(_project([
        const VideoClip(
          id: 'v',
          duration: 3,
          path: 'a.mp4',
          sourceDuration: 5,
          trimStart: 1,
        ),
      ]));
      addTearDown(c.dispose);
      c.setClipDuration('v', 60);
      expect(c.project.clips.single.duration, 4);
      c.trimClipStart(c.project.clips.single, -60);
      final v = c.project.clips.single as VideoClip;
      expect(v.trimStart, 0);
      expect(v.duration, 5);
    });

    test('moving a clip lands it in the right gap', () {
      final c = VideoEditorController(
          _project([_still('a', 1), _still('b', 1), _still('c', 1)]));
      addTearDown(c.dispose);
      c.moveClip('a', 2);
      expect(c.project.clips.map((e) => e.id), ['b', 'c', 'a']);
      c.moveClip('a', 0);
      expect(c.project.clips.map((e) => e.id), ['a', 'b', 'c']);
    });

    test('typing is one undo step, separate fields are two', () {
      final module = wrappedPreset.modules.first.toClip(LEn());
      final c = VideoEditorController(_project([module]));
      addTearDown(c.dispose);
      for (final s in ['2', '20', '203', '2030']) {
        c.setModuleValue(module.id, 'year', s);
      }
      c.setModuleValue(module.id, 'name', 'Ada');
      c.undo();
      expect((c.project.clips.single as ModuleClip).values['year'], '2030');
      c.undo();
      expect((c.project.clips.single as ModuleClip).values['year'], '2026');
      expect(c.canUndo, isFalse);
    });

    test('deleting what is selected clears the selection', () {
      final c =
          VideoEditorController(_project([_still('a', 1), _still('b', 2)]));
      addTearDown(c.dispose);
      c.seek(3);
      c.select('b');
      c.removeSelected();
      expect(c.selectedId, isNull);
      expect(c.playhead.value, 1);
    });

    test('a song is cut off where the picture ends', () {
      final c = VideoEditorController(_project([_still('a', 8)]));
      addTearDown(c.dispose);
      c.addAudio(
        const MediaFile(path: 's.mp3', kind: MediaKind.audio, duration: 200),
        at: 3,
      );
      expect(c.project.audio.single.duration, 5);
      expect(c.project.audio.single.sourceDuration, 200);
    });

    test('text added at the very end moves back over the last clip', () {
      final c = VideoEditorController(_project([_still('a', 8)]));
      addTearDown(c.dispose);
      c.addOverlay(const OverlayItem(id: 't', start: 8, duration: 3));
      expect(c.project.overlays.single.start, 5);
      expect(c.duration, 8);
    });

    test('selecting a clip elsewhere brings it on screen', () {
      final c =
          VideoEditorController(_project([_still('a', 4), _still('b', 4)]));
      addTearDown(c.dispose);
      c.show('b');
      expect(c.project.positionAt(c.playhead.value)!.index, 1);
      final at = c.playhead.value;
      c.show('b');
      expect(c.playhead.value, at);
    });
  });

  group('sound', () {
    test('a silent project has no mix', () {
      expect(AudioMix.of(_project([_still('a', 4)])), isNull);
    });

    test('places, trims and fades every sound', () {
      final mix = AudioMix.of(_project([
        _still('a', 2),
        const VideoClip(
          id: 'v',
          duration: 3,
          path: 'clip.mp4',
          sourceDuration: 9,
          trimStart: 1,
          hasAudio: true,
          volume: 0.5,
        ),
      ]).copyWith(audio: const [
        AudioItem(
          id: 'a',
          path: 'song.mp3',
          name: 'song',
          start: 1,
          duration: 60,
          sourceDuration: 60,
          trimStart: 10,
          volume: 1,
          fadeOut: 2,
        ),
      ]))!;
      final filter = mix.args[mix.args.indexOf('-filter_complex') + 1];
      expect(mix.args.take(4), ['-i', 'clip.mp4', '-i', 'song.mp3']);
      expect(filter, contains('[0:a]atrim=start=1.000:duration=3.000'));
      expect(filter, contains('volume=0.500'));
      expect(filter, contains('adelay=2000:all=1[a0]'));
      expect(filter, contains('[1:a]atrim=start=10.000:duration=4.000'));
      expect(filter, contains('afade=t=out:st=2.000:d=2.000'));
      expect(filter, contains('amix=inputs=2'));
      expect(filter, contains('atrim=end=5.000[out]'));
    });

    test('muted sounds are left out', () {
      expect(
        AudioMix.of(_project([
          const VideoClip(
            id: 'v',
            duration: 3,
            path: 'clip.mp4',
            sourceDuration: 3,
            hasAudio: true,
            volume: 0,
          ),
        ])),
        isNull,
      );
    });
  });

  group('numbers', () {
    test('are read however they were grouped', () {
      double? read(String s) => SceneNumber.parse(s)?.value;
      expect(read('48213'), 48213);
      expect(read('48,213'), 48213);
      expect(read('48.213'), 48213);
      expect(read('1.234.567'), 1234567);
      expect(read('48 213'), 48213);
      expect(read('0.5'), 0.5);
      expect(read('0,5'), 0.5);
      expect(read('1,234.5'), 1234.5);
      expect(read('1.234,5'), 1234.5);
      expect(read('a lot'), isNull);
      expect(read(''), isNull);
    });

    test('keep their decimals when written out', () {
      expect(SceneNumber.parse('0.5')!.format('en'), '0.5');
      expect(SceneNumber.parse('48213')!.format('en'), '48,213');
    });
  });

  group('wrapped', () {
    test('every module id is unique and the starter uses real ones', () {
      final ids = [
        for (final p in kVideoPresets)
          for (final m in p.modules) m.id,
      ];
      expect(ids.toSet(), hasLength(ids.length));
      for (final p in kVideoPresets) {
        expect(p.starterClips(LEn()), hasLength(p.starter.length));
      }
      for (final id in ids) {
        final fields = moduleById(id)!.fields.map((f) => f.id);
        expect(fields.toSet(), hasLength(fields.length), reason: id);
      }
    });

    test('every field on a module can be found on screen', () {
      const renderer = FrameRenderer(source: NoPictures());
      for (final m in wrappedPreset.modules) {
        final spots = <String, Rect>{};
        final recorder = ui.PictureRecorder();
        renderer.paintModule(
          Canvas(recorder),
          const Size(270, 480),
          m,
          paletteId: m.palette,
          values: m.initialValues(LEn()),
          t: m.poster,
          duration: m.seconds,
          hotspots: spots,
        );
        recorder.endRecording().dispose();
        for (final r in spots.values) {
          expect(r.isFinite, isTrue, reason: m.id);
        }
        // The unit is written on the same spot as its number.
        final expected =
            m.fields.map((f) => f.id).where((id) => id != 'unit');
        expect(spots.keys.toSet().containsAll(expected), isTrue,
            reason: '${m.id}: ${expected.toSet().difference(spots.keys.toSet())}');
      }
    });

    test('paints with nothing, or far too much, filled in', () {
      const renderer = FrameRenderer(source: NoPictures());
      for (final m in wrappedPreset.modules) {
        for (final text in ['', 'W' * 400, '-1', '999999999999999', '∞']) {
          for (final size in const [Size(90, 160), Size(160, 90)]) {
            for (var t = 0.0; t < m.seconds + 1; t += 0.4) {
              final recorder = ui.PictureRecorder();
              renderer.paintModule(
                Canvas(recorder),
                size,
                m,
                paletteId: 'nope',
                values: {for (final f in m.fields) f.id: text},
                t: t,
                duration: m.seconds,
              );
              recorder.endRecording().dispose();
            }
          }
        }
      }
    });

    test('every transition paints from start to end', () {
      const renderer = FrameRenderer(source: NoPictures());
      for (final tr in ClipTransition.values) {
        final p = _project([_still('a', 1), _still('b', 2, tr)]);
        for (var t = 0.9; t <= 3; t += 0.05) {
          final recorder = ui.PictureRecorder();
          renderer.paint(Canvas(recorder), const Size(90, 160), p, t);
          recorder.endRecording().dispose();
        }
      }
    });
  });

  test('the store keeps, lists and deletes videos', () async {
    final dir = await Directory.systemTemp.createTemp('luma_vm_test_');
    addTearDown(() => dir.delete(recursive: true));
    final store = VideoProjectStore(folder: () async => dir);
    expect(await store.list(), isEmpty);
    final older = _project([_still('a', 1)])
        .copyWith(updatedAt: DateTime(2026, 1, 1), name: 'Older');
    final newer = _project([_still('b', 1)])
        .copyWith(updatedAt: DateTime(2026, 6, 1), name: 'Newer');
    await store.save(older);
    await store.save(newer);
    await File('${dir.path}/broken.json').writeAsString('{');
    expect((await store.list()).map((p) => p.name), ['Newer', 'Older']);
    await store.delete(newer.id);
    expect((await store.list()).map((p) => p.name), ['Older']);
  });

  group('editor', () {
    Future<_MemoryStore> open(WidgetTester tester, Size size) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final store = _MemoryStore();
      await tester.pumpWidget(MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        theme: LumaTheme.dark,
        home: Scaffold(body: VideoMakerView(onBack: () {}, store: store)),
      ));
      await tester.pump();
      return store;
    }

    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    }

    testWidgets('starts a Wrapped video, edits it and saves it',
        (tester) async {
      final store = await open(tester, const Size(1400, 900));
      await tester.tap(find.text('Wrapped'));
      await tester.pump();
      expect(find.text('Export'), findsOneWidget);

      await tester.tap(find.text('Listening age').last);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.enterText(find.widgetWithText(TextField, '47'), '19');
      await tester.pump(const Duration(seconds: 1));
      final saved = store.saved.values.single;
      final age = saved.clips
          .whereType<ModuleClip>()
          .firstWhere((c) => c.moduleId == 'wrapped.age');
      expect(age.values['number'], '19');
      expect(saved.clips, hasLength(wrappedPreset.starter.length));

      await tester.tap(find.byTooltip('Undo'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.widgetWithText(TextField, '47'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await close(tester);
    });

    testWidgets('adds modules to an empty video', (tester) async {
      final store = await open(tester, const Size(1400, 900));
      await tester.tap(find.text('Empty video'));
      await tester.pump();
      await tester.tap(find.text('Modules'));
      await tester.pump();
      await tester.tap(find.text('Opening'));
      await tester.pump(const Duration(seconds: 1));
      expect(
        (store.saved.values.single.clips.single as ModuleClip).moduleId,
        'wrapped.intro',
      );
      await close(tester);
    });

    testWidgets('plays with the space bar, but not while typing',
        (tester) async {
      await open(tester, const Size(1400, 900));
      await tester.tap(find.text('Wrapped'));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);

      await tester.tap(find.byType(TextField).first);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
      expect(tester.takeException(), isNull);
      await close(tester);
    });

    testWidgets('dragging a clip reorders the video', (tester) async {
      final store = await open(tester, const Size(1400, 900));
      await tester.tap(find.text('Wrapped'));
      await tester.pump();
      await tester.drag(find.text('Opening').last, const Offset(260, 0));
      await tester.pump(const Duration(seconds: 1));
      final order = store.saved.values.single.clips
          .cast<ModuleClip>()
          .map((c) => c.moduleId)
          .toList();
      expect(order.first, 'wrapped.number');
      expect(order.indexOf('wrapped.intro'), greaterThan(0));
      await close(tester);
    });

    for (final size in const [Size(1920, 1000), Size(900, 620), Size(700, 520)]) {
      testWidgets('lays out at ${size.width.round()} wide', (tester) async {
        await open(tester, size);
        await tester.tap(find.text('Wrapped'));
        await tester.pump();
        expect(tester.takeException(), isNull);
        for (final tab in [
          Icons.perm_media_outlined,
          Icons.title_rounded,
          Icons.auto_awesome_rounded,
        ]) {
          await tester.tap(find.byIcon(tab).first);
          await tester.pump();
          expect(tester.takeException(), isNull);
        }
        await close(tester);
      });
    }
  });

  // Needs a real ffmpeg: set LUMA_FFMPEG to its path.
  final ffmpeg = Platform.environment['LUMA_FFMPEG'];
  testWidgets('exports pictures, video and music to an MP4', (tester) async {
    await tester.runAsync(() async {
      Ffmpeg.useBinary(ffmpeg!);
      final dir = await Directory.systemTemp.createTemp('luma_vm_export_');
      final keep = Platform.environment['LUMA_KEEP_EXPORT'];
      Future<void> make(List<String> args) async {
        final r = await Process.run(
            ffmpeg, ['-y', '-hide_banner', '-loglevel', 'error', ...args]);
        expect(r.exitCode, 0, reason: '${r.stderr}');
      }

      final clip = '${dir.path}/clip.mp4';
      final song = '${dir.path}/song.wav';
      final pic = '${dir.path}/pic.png';
      await make([
        '-f', 'lavfi', '-i', 'testsrc2=s=640x360:r=25:d=3', //
        '-f', 'lavfi', '-i', 'sine=f=440:d=3',
        '-c:v', 'libx264', '-c:a', 'aac', '-shortest', clip,
      ]);
      await make(['-f', 'lavfi', '-i', 'sine=f=220:d=20', song]);
      await make([
        '-f', 'lavfi', '-i', 'color=c=red:s=300x200', '-frames:v', '1', pic, //
      ]);

      final intro = wrappedPreset.modules.first.toClip(LEn());
      final project = _project([
        intro.rebase(duration: 1.5),
        VideoClip(
          id: 'v',
          duration: 1.5,
          path: clip,
          sourceDuration: 3,
          trimStart: 1,
          hasAudio: true,
          fill: false,
          transition: ClipTransition.push,
        ),
        ImageClip(
          id: 'p',
          duration: 1,
          path: pic,
          transition: ClipTransition.circle,
        ),
      ]).copyWith(
        overlays: const [
          OverlayItem(id: 't', start: 1.6, duration: 1.2, text: 'Hello'),
        ],
        audio: [
          AudioItem(
            id: 's',
            path: song,
            name: 'song',
            start: 0,
            duration: 20,
            sourceDuration: 20,
          ),
        ],
      );
      final out = keep ?? '${dir.path}/out.mp4';
      final seen = <double>[];
      await VideoExporter(locale: 'en').export(
        project,
        outputPath: out,
        settings: const ExportSettings(shortSide: 360),
        token: ExportCancelToken(),
        onProgress: seen.add,
      );
      final info = await Ffmpeg.probeVideo(out);
      expect((info.width, info.height), (360, 640));
      expect(info.durationSec, closeTo(4, 0.1));
      expect(info.fps, 30);
      expect(info.hasAudio, isTrue);
      expect(seen.last, 1);

      final stopped = ExportCancelToken();
      await expectLater(
        VideoExporter(locale: 'en').export(
          project,
          outputPath: '${dir.path}/stopped.mp4',
          settings: const ExportSettings(shortSide: 360),
          token: stopped,
          onProgress: (p) {
            if (p > 0.3) stopped.cancel();
          },
        ),
        throwsA(isA<ExportCancelled>()),
      );
      expect(File('${dir.path}/stopped.mp4').existsSync(), isFalse);
      await dir.delete(recursive: true);
    });
  }, skip: ffmpeg == null, timeout: const Timeout(Duration(minutes: 3)));
}
