import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/audio_tools/audio_types.dart';
import 'package:luma/features/plugins/installed/audio_tools/eq.dart';

const _rate = 48000.0;

Float32List _sine(double freq, {double amp = 0.25, int frames = 48000}) =>
    Float32List.fromList([
      for (var i = 0; i < frames; i++)
        amp * math.sin(2 * math.pi * freq * i / _rate),
    ]);

/// Peak of the second half, once the filters have settled.
double _settledPeak(Float32List s) =>
    EqProcessor.peak(Float32List.sublistView(s, s.length ~/ 2));

double _db(double ratio) => 20 * math.log(ratio) / math.ln10;

/// Dominant frequency in [minHz, maxHz] via a windowed DFT scan on the settled
/// tail of [samples].
double _dominantFrequency(
  Float32List samples, {
  double minHz = 70,
  double maxHz = 1200,
  double stepHz = 1.0,
}) {
  final start = samples.length ~/ 2;
  final n = math.min(8192, samples.length - start);
  var bestHz = minHz;
  var bestMag = -1.0;
  for (var hz = minHz; hz <= maxHz; hz += stepHz) {
    final w = 2 * math.pi * hz / _rate;
    var re = 0.0;
    var im = 0.0;
    for (var i = 0; i < n; i++) {
      final win = 0.5 - 0.5 * math.cos(2 * math.pi * i / n);
      final s = samples[start + i] * win;
      re += s * math.cos(w * i);
      im -= s * math.sin(w * i);
    }
    final mag = re * re + im * im;
    if (mag > bestMag) {
      bestMag = mag;
      bestHz = hz;
    }
  }
  return bestHz;
}

/// Synthetic voiced vowel: a harmonic source at [f0] shaped by a resonator
/// peak at [formantHz].
Float32List _syntheticVoice({
  required double f0,
  required double formantHz,
  double bandwidthHz = 140,
  int frames = 48000,
}) {
  final out = Float32List(frames);
  final maxHarmonic = (6000 / f0).floor();
  for (var h = 1; h <= maxHarmonic; h++) {
    final freq = f0 * h;
    final d = (freq - formantHz) / bandwidthHz;
    // Broad formant bell + gentle vocal spectral tilt.
    final env = (0.15 + 1.0 / (1.0 + d * d)) / math.pow(h, 0.75);
    final phase = h * 0.73;
    for (var i = 0; i < frames; i++) {
      out[i] += (env * math.sin(2 * math.pi * freq * i / _rate + phase));
    }
  }
  final p = EqProcessor.peak(out);
  if (p > 0) {
    for (var i = 0; i < frames; i++) {
      out[i] = out[i] / p * 0.35;
    }
  }
  return out;
}

/// Energy-weighted spectral centroid in [loHz, hiHz] on the settled tail.
double _spectralCentroid(
  Float32List samples, {
  required double loHz,
  required double hiHz,
  double stepHz = 15,
}) {
  final start = samples.length ~/ 2;
  final n = math.min(8192, samples.length - start);
  var num = 0.0;
  var den = 0.0;
  for (var hz = loHz; hz <= hiHz; hz += stepHz) {
    final w = 2 * math.pi * hz / _rate;
    var re = 0.0;
    var im = 0.0;
    for (var i = 0; i < n; i++) {
      final win = 0.5 - 0.5 * math.cos(2 * math.pi * i / n);
      final s = samples[start + i] * win;
      re += s * math.cos(w * i);
      im -= s * math.sin(w * i);
    }
    final power = re * re + im * im;
    num += hz * power;
    den += power;
  }
  return den > 0 ? num / den : 0;
}

void main() {
  test('flat curve leaves the signal untouched', () {
    final eq = EqProcessor(sampleRate: _rate, channels: 1);
    final input = _sine(440);
    final output = Float32List.fromList(input);
    eq.process(output);
    for (var i = 0; i < input.length; i++) {
      expect(output[i], closeTo(input[i], 1e-5));
    }
  });

  test('a peaking band boosts its centre frequency by its gain', () {
    const band = EqBand(type: EqBandType.peak, frequency: 1000, gainDb: 6);
    final c = BiquadCoefficients.forBand(band, _rate);
    expect(c.magnitudeDb(1000, _rate), closeTo(6, 0.01));
    expect(c.magnitudeDb(50, _rate), closeTo(0, 0.2));

    final eq = EqProcessor(
      sampleRate: _rate,
      channels: 1,
      settings: const EqSettings(bands: [band]),
    );
    final s = _sine(1000, amp: 0.1);
    eq.process(s);
    expect(_db(_settledPeak(s) / 0.1), closeTo(6, 0.1));
  });

  test('shelves and pass filters shape the right end of the spectrum', () {
    double at(EqBand b, double f) =>
        BiquadCoefficients.forBand(b, _rate).magnitudeDb(f, _rate);

    const low = EqBand(
      type: EqBandType.lowShelf,
      frequency: 200,
      gainDb: 9,
      q: 0.707,
    );
    expect(at(low, 30), closeTo(9, 0.3));
    expect(at(low, 8000), closeTo(0, 0.3));

    const high = EqBand(
      type: EqBandType.highShelf,
      frequency: 4000,
      gainDb: -9,
      q: 0.707,
    );
    expect(at(high, 18000), closeTo(-9, 0.5));
    expect(at(high, 100), closeTo(0, 0.3));

    const hp = EqBand(type: EqBandType.highPass, frequency: 500, q: 0.707);
    expect(at(hp, 500), closeTo(-3, 0.1));
    expect(at(hp, 50), lessThan(-35));

    const lp = EqBand(type: EqBandType.lowPass, frequency: 3000, q: 0.707);
    expect(at(lp, 3000), closeTo(-3, 0.1));
    expect(at(lp, 100), closeTo(0, 0.1));
  });

  test('disabled bands and the preamp are respected', () {
    final settings = EqSettings(
      preampDb: -6,
      bands: const [
        EqBand(
          type: EqBandType.peak,
          frequency: 1000,
          gainDb: 12,
          enabled: false,
        ),
      ],
    );
    expect(settings.responseDb(1000, _rate), closeTo(-6, 1e-9));
  });

  test('soft clip is linear when quiet and never exceeds full scale', () {
    expect(EqProcessor.softClip(0.5), 0.5);
    expect(EqProcessor.softClip(-0.8), -0.8);
    for (final x in [0.9, 1.5, 4.0, 100.0]) {
      expect(EqProcessor.softClip(x), lessThanOrEqualTo(1));
      expect(EqProcessor.softClip(-x), greaterThanOrEqualTo(-1));
      expect(EqProcessor.softClip(x), greaterThan(0.8));
    }
  });

  test('stereo channels keep independent filter state', () {
    final eq = EqProcessor(
      sampleRate: _rate,
      channels: 2,
      settings: const EqSettings(
        bands: [EqBand(type: EqBandType.peak, frequency: 1000, gainDb: 6)],
      ),
    );
    final mono = _sine(1000, amp: 0.1);
    final stereo = Float32List(mono.length * 2);
    for (var i = 0; i < mono.length; i++) {
      stereo[i * 2] = mono[i];
    }
    eq.process(stereo);
    var rightPeak = 0.0;
    for (var i = 0; i < mono.length; i++) {
      rightPeak = math.max(rightPeak, stereo[i * 2 + 1].abs());
    }
    expect(rightPeak, 0);
  });

  test('settings survive a JSON round trip and presets are distinct', () {
    for (final p in EqPreset.values) {
      final back = EqSettings.fromJson(p.settings.toJson());
      expect(back, p.settings);
    }
    final curves = EqPreset.values.map((p) => p.settings).toSet();
    expect(curves.length, EqPreset.values.length);
  });

  test('broken saved settings fall back to the flat layout', () {
    final s = EqSettings.fromJson({
      'bands': 'nope',
      'preampDb': 99,
      'pitchSemitones': 99,
      'formantSemitones': -99,
    });
    expect(s.bands, EqPreset.flat.settings.bands);
    expect(s.preampDb, 12);
    expect(s.pitchSemitones, 12);
    expect(s.formantSemitones, -12);
  });

  test('legacy JSON without pitch/formant defaults both to zero', () {
    final legacy = EqPreset.clear.settings.toJson()
      ..remove('pitchSemitones')
      ..remove('formantSemitones');
    final parsed = EqSettings.fromJson(legacy);
    expect(parsed.pitchSemitones, 0);
    expect(parsed.formantSemitones, 0);
    expect(parsed, EqPreset.clear.settings);
  });

  test('pitch shifting moves tone frequency up and down accurately', () {
    final upEq = EqProcessor(
      sampleRate: _rate,
      channels: 1,
      settings: const EqSettings(
        bands: [],
        pitchSemitones: 7,
        formantSemitones: 7,
      ),
    );
    final up = _sine(200, amp: 0.25, frames: 48000);
    // Process in realistic 10 ms blocks (480 frames).
    for (var i = 0; i < up.length; i += 480) {
      upEq.process(Float32List.sublistView(up, i, i + 480));
    }
    final expectedUp = 200 * math.pow(2.0, 7 / 12);
    expect(
      _dominantFrequency(up, minHz: 150, maxHz: 500),
      closeTo(expectedUp, expectedUp * 0.02),
    );

    final downEq = EqProcessor(
      sampleRate: _rate,
      channels: 1,
      settings: const EqSettings(
        bands: [],
        pitchSemitones: -5,
        formantSemitones: -5,
      ),
    );
    final down = _sine(260, amp: 0.25, frames: 48000);
    for (var i = 0; i < down.length; i += 480) {
      downEq.process(Float32List.sublistView(down, i, i + 480));
    }
    final expectedDown = 260 * math.pow(2.0, -5 / 12);
    expect(
      _dominantFrequency(down, minHz: 100, maxHz: 400),
      closeTo(expectedDown, expectedDown * 0.02),
    );
  });

  test('formant shifting moves vocal resonance independently of pitch', () {
    final dry = _syntheticVoice(f0: 140, formantHz: 700, frames: 48000);

    // Pure formant shift up (+4 st) with pitch untouched (0 st):
    // fundamental stays at 140 Hz, spectral centroid moves up.
    final formantUp = Float32List.fromList(dry);
    final formantUpProc = EqProcessor(
      sampleRate: _rate,
      channels: 1,
      settings: const EqSettings(
        bands: [],
        pitchSemitones: 0,
        formantSemitones: 4,
      ),
    );
    for (var i = 0; i < formantUp.length; i += 480) {
      formantUpProc.process(Float32List.sublistView(formantUp, i, i + 480));
    }
    expect(
      _dominantFrequency(formantUp, minHz: 100, maxHz: 220),
      closeTo(140, 4),
    );
    final dryCentroid = _spectralCentroid(dry, loHz: 350, hiHz: 1500);
    final upCentroid = _spectralCentroid(formantUp, loHz: 350, hiHz: 1500);
    expect(upCentroid, greaterThan(dryCentroid + 90));

    // Male-to-girl shift (+6.5 st pitch, +3.0 st formant) keeps centroid
    // lower than naive chipmunk (+6.5 st pitch, +6.5 st formant).
    final girlLike = Float32List.fromList(dry);
    final chipmunk = Float32List.fromList(dry);
    final girlProc = EqProcessor(
      sampleRate: _rate,
      channels: 1,
      settings: const EqSettings(
        bands: [],
        pitchSemitones: 6.5,
        formantSemitones: 3.0,
      ),
    );
    final chipProc = EqProcessor(
      sampleRate: _rate,
      channels: 1,
      settings: const EqSettings(
        bands: [],
        pitchSemitones: 6.5,
        formantSemitones: 6.5,
      ),
    );
    for (var i = 0; i < dry.length; i += 480) {
      girlProc.process(Float32List.sublistView(girlLike, i, i + 480));
      chipProc.process(Float32List.sublistView(chipmunk, i, i + 480));
    }
    final expectedF0 = 140 * math.pow(2.0, 6.5 / 12);
    expect(
      _dominantFrequency(girlLike, minHz: 150, maxHz: 320),
      closeTo(expectedF0, expectedF0 * 0.03),
    );
    final girlCentroid = _spectralCentroid(girlLike, loHz: 400, hiHz: 1800);
    final chipCentroid = _spectralCentroid(chipmunk, loHz: 400, hiHz: 1800);
    expect(girlCentroid, lessThan(chipCentroid - 60));
  });

  test('all voice presets stream cleanly and survive live preset switching', () {
    final voicePresets = EqPreset.values.where((p) => p.isVoicePreset).toList();
    expect(voicePresets.length, 8);
    final proc = EqProcessor(sampleRate: _rate, channels: 1);
    final source = _syntheticVoice(f0: 145, formantHz: 750, frames: 9600);
    for (final preset in [
      EqPreset.flat,
      ...voicePresets,
      EqPreset.flat,
    ]) {
      proc.apply(preset.settings);
      final buf = Float32List.fromList(source);
      for (var i = 0; i < buf.length; i += 480) {
        proc.process(Float32List.sublistView(buf, i, i + 480));
      }
      for (final s in buf) {
        expect(s.isFinite, isTrue);
        expect(s.abs(), lessThanOrEqualTo(1.0));
      }
      expect(_settledPeak(buf), greaterThan(0.05));
    }
  });

  test('virtual cables are recognised by name', () {
    const cable = AudioDevice(
      id: 'a',
      name: 'CABLE Input (VB-Audio Virtual Cable)',
    );
    const speakers = AudioDevice(id: 'b', name: 'Speakers (Realtek(R) Audio)');
    expect(cable.isVirtualCable, isTrue);
    expect(speakers.isVirtualCable, isFalse);
    expect(
      const AudioDevices(outputs: [speakers, cable]).virtualCableOutput?.id,
      'a',
    );
  });
}
