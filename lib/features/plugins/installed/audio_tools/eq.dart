import 'dart:math' as math;
import 'dart:typed_data';

/// The filter shape of one equalizer band.
enum EqBandType { highPass, lowShelf, peak, highShelf, lowPass }

/// Lowest and highest frequency a band can be tuned to.
const double kEqMinHz = 20;
const double kEqMaxHz = 20000;

/// Gain range for a band and for the preamp, in dB.
const double kEqMaxGainDb = 24;
const double kEqMinQ = 0.3;
const double kEqMaxQ = 8;

/// Pitch and formant shift range, in semitones.
const double kEqMaxShiftSemitones = 12;

/// One band of the parametric equalizer. Pass filters ignore [gainDb].
class EqBand {
  const EqBand({
    required this.type,
    required this.frequency,
    this.gainDb = 0,
    this.q = 1,
    this.enabled = true,
  });

  final EqBandType type;
  final double frequency;
  final double gainDb;
  final double q;
  final bool enabled;

  bool get usesGain =>
      type != EqBandType.highPass && type != EqBandType.lowPass;

  EqBand copyWith({
    EqBandType? type,
    double? frequency,
    double? gainDb,
    double? q,
    bool? enabled,
  }) => EqBand(
    type: type ?? this.type,
    frequency: (frequency ?? this.frequency).clamp(kEqMinHz, kEqMaxHz),
    gainDb: (gainDb ?? this.gainDb).clamp(-kEqMaxGainDb, kEqMaxGainDb),
    q: (q ?? this.q).clamp(kEqMinQ, kEqMaxQ),
    enabled: enabled ?? this.enabled,
  );

  Map<String, dynamic> toJson() => {
    'type': type.name,
    'frequency': frequency,
    'gainDb': gainDb,
    'q': q,
    'enabled': enabled,
  };

  factory EqBand.fromJson(Map<String, dynamic> json) => EqBand(
    type: EqBandType.values.firstWhere(
      (t) => t.name == json['type'],
      orElse: () => EqBandType.peak,
    ),
    frequency: ((json['frequency'] as num?)?.toDouble() ?? 1000).clamp(
      kEqMinHz,
      kEqMaxHz,
    ),
    gainDb: ((json['gainDb'] as num?)?.toDouble() ?? 0).clamp(
      -kEqMaxGainDb,
      kEqMaxGainDb,
    ),
    q: ((json['q'] as num?)?.toDouble() ?? 1).clamp(kEqMinQ, kEqMaxQ),
    enabled: json['enabled'] as bool? ?? true,
  );

  @override
  bool operator ==(Object other) =>
      other is EqBand &&
      other.type == type &&
      other.frequency == frequency &&
      other.gainDb == gainDb &&
      other.q == q &&
      other.enabled == enabled;

  @override
  int get hashCode => Object.hash(type, frequency, gainDb, q, enabled);
}

/// A full equalizer curve: the bands, overall preamp, and optional voice
/// pitch/formant shifting.
class EqSettings {
  const EqSettings({
    required this.bands,
    this.preampDb = 0,
    this.pitchSemitones = 0,
    this.formantSemitones = 0,
  });

  final List<EqBand> bands;
  final double preampDb;
  final double pitchSemitones;
  final double formantSemitones;

  bool get hasVoiceShift =>
      pitchSemitones.abs() >= 1e-4 || formantSemitones.abs() >= 1e-4;

  EqSettings copyWith({
    List<EqBand>? bands,
    double? preampDb,
    double? pitchSemitones,
    double? formantSemitones,
  }) => EqSettings(
    bands: bands ?? this.bands,
    preampDb: (preampDb ?? this.preampDb).clamp(-kEqMaxGainDb, 12),
    pitchSemitones: (pitchSemitones ?? this.pitchSemitones).clamp(
      -kEqMaxShiftSemitones,
      kEqMaxShiftSemitones,
    ),
    formantSemitones: (formantSemitones ?? this.formantSemitones).clamp(
      -kEqMaxShiftSemitones,
      kEqMaxShiftSemitones,
    ),
  );

  EqSettings withBand(int index, EqBand band) =>
      copyWith(bands: [...bands]..[index] = band);

  Map<String, dynamic> toJson() => {
    'preampDb': preampDb,
    'pitchSemitones': pitchSemitones,
    'formantSemitones': formantSemitones,
    'bands': [for (final b in bands) b.toJson()],
  };

  factory EqSettings.fromJson(Map<String, dynamic> json) {
    final raw = json['bands'];
    final bands = raw is List
        ? [
            for (final b in raw)
              if (b is Map) EqBand.fromJson(b.cast<String, dynamic>()),
          ]
        : const <EqBand>[];
    return EqSettings(
      bands: bands.isEmpty ? EqPreset.flat.settings.bands : bands,
      preampDb: ((json['preampDb'] as num?)?.toDouble() ?? 0).clamp(
        -kEqMaxGainDb,
        12,
      ),
      pitchSemitones: ((json['pitchSemitones'] as num?)?.toDouble() ?? 0).clamp(
        -kEqMaxShiftSemitones,
        kEqMaxShiftSemitones,
      ),
      formantSemitones: ((json['formantSemitones'] as num?)?.toDouble() ?? 0)
          .clamp(-kEqMaxShiftSemitones, kEqMaxShiftSemitones),
    );
  }

  /// Combined response of every enabled band at [frequency], in dB,
  /// including the preamp.
  double responseDb(double frequency, double sampleRate) {
    var db = preampDb;
    for (final band in bands) {
      if (!band.enabled) continue;
      db += BiquadCoefficients.forBand(
        band,
        sampleRate,
      ).magnitudeDb(frequency, sampleRate);
    }
    return db;
  }

  @override
  bool operator ==(Object other) =>
      other is EqSettings &&
      other.preampDb == preampDb &&
      other.pitchSemitones == pitchSemitones &&
      other.formantSemitones == formantSemitones &&
      _listEquals(other.bands, bands);

  @override
  int get hashCode =>
      Object.hash(preampDb, pitchSemitones, formantSemitones, Object.hashAll(bands));
}

bool _listEquals(List<EqBand> a, List<EqBand> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Normalized biquad coefficients (a0 == 1), from the RBJ Audio EQ Cookbook.
class BiquadCoefficients {
  const BiquadCoefficients(this.b0, this.b1, this.b2, this.a1, this.a2);

  static const identity = BiquadCoefficients(1, 0, 0, 0, 0);

  final double b0;
  final double b1;
  final double b2;
  final double a1;
  final double a2;

  factory BiquadCoefficients.forBand(EqBand band, double sampleRate) {
    final f0 = band.frequency.clamp(kEqMinHz, sampleRate * 0.49);
    final w0 = 2 * math.pi * f0 / sampleRate;
    final cosW = math.cos(w0);
    final sinW = math.sin(w0);
    final alpha = sinW / (2 * band.q);
    final a = math.pow(10, band.gainDb / 40).toDouble();
    final sqrtA2Alpha = 2 * math.sqrt(a) * alpha;

    final double b0, b1, b2, a0, a1, a2;
    switch (band.type) {
      case EqBandType.peak:
        b0 = 1 + alpha * a;
        b1 = -2 * cosW;
        b2 = 1 - alpha * a;
        a0 = 1 + alpha / a;
        a1 = -2 * cosW;
        a2 = 1 - alpha / a;
      case EqBandType.lowShelf:
        b0 = a * ((a + 1) - (a - 1) * cosW + sqrtA2Alpha);
        b1 = 2 * a * ((a - 1) - (a + 1) * cosW);
        b2 = a * ((a + 1) - (a - 1) * cosW - sqrtA2Alpha);
        a0 = (a + 1) + (a - 1) * cosW + sqrtA2Alpha;
        a1 = -2 * ((a - 1) + (a + 1) * cosW);
        a2 = (a + 1) + (a - 1) * cosW - sqrtA2Alpha;
      case EqBandType.highShelf:
        b0 = a * ((a + 1) + (a - 1) * cosW + sqrtA2Alpha);
        b1 = -2 * a * ((a - 1) + (a + 1) * cosW);
        b2 = a * ((a + 1) + (a - 1) * cosW - sqrtA2Alpha);
        a0 = (a + 1) - (a - 1) * cosW + sqrtA2Alpha;
        a1 = 2 * ((a - 1) - (a + 1) * cosW);
        a2 = (a + 1) - (a - 1) * cosW - sqrtA2Alpha;
      case EqBandType.highPass:
        b0 = (1 + cosW) / 2;
        b1 = -(1 + cosW);
        b2 = (1 + cosW) / 2;
        a0 = 1 + alpha;
        a1 = -2 * cosW;
        a2 = 1 - alpha;
      case EqBandType.lowPass:
        b0 = (1 - cosW) / 2;
        b1 = 1 - cosW;
        b2 = (1 - cosW) / 2;
        a0 = 1 + alpha;
        a1 = -2 * cosW;
        a2 = 1 - alpha;
    }
    return BiquadCoefficients(b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0);
  }

  /// Magnitude of this filter's response at [frequency], in dB.
  double magnitudeDb(double frequency, double sampleRate) {
    final w = 2 * math.pi * frequency / sampleRate;
    final c1 = math.cos(w), s1 = math.sin(w);
    final c2 = math.cos(2 * w), s2 = math.sin(2 * w);
    final numRe = b0 + b1 * c1 + b2 * c2;
    final numIm = -(b1 * s1 + b2 * s2);
    final denRe = 1 + a1 * c1 + a2 * c2;
    final denIm = -(a1 * s1 + a2 * s2);
    final num = numRe * numRe + numIm * numIm;
    final den = denRe * denRe + denIm * denIm;
    if (den <= 0 || num <= 0) return -120;
    return 10 * math.log(num / den) / math.ln10;
  }
}

/// Real-time independent pitch and formant shifter using a phase-locked
/// STFT phase vocoder, True-Envelope spectral warping, and cubic resampling.
///
/// Mirrors `luma_apo::VoiceShifter` in `windows/luma_apo/eq_dsp.h` so the
/// in-app engine and the Windows system-wide APO sound identical.
class _VoiceShifter {
  _VoiceShifter({required this.sampleRate, required this.channels})
    : _fftSize = _pickFftSize(sampleRate),
      _half = _pickFftSize(sampleRate) >> 1,
      _bins = (_pickFftSize(sampleRate) >> 1) + 1,
      _baseHop = _pickFftSize(sampleRate) >> 2,
      _olaSize = _pickFftSize(sampleRate) * 4,
      _fifoSize = (_pickFftSize(sampleRate) >> 2) * 2 {
    _window = Float64List(_fftSize);
    _windowSq = Float64List(_fftSize);
    for (var i = 0; i < _fftSize; i++) {
      final w = 0.5 - 0.5 * math.cos(2 * math.pi * i / _fftSize);
      _window[i] = w;
      _windowSq[i] = w * w;
    }

    _bitRev = Int32List(_fftSize);
    var bits = 0;
    for (var n = _fftSize; n > 1; n >>= 1) {
      bits++;
    }
    for (var i = 0; i < _fftSize; i++) {
      var x = i;
      var r = 0;
      for (var b = 0; b < bits; b++) {
        r = (r << 1) | (x & 1);
        x >>= 1;
      }
      _bitRev[i] = r;
    }

    _twiddleCos = Float64List(_half);
    _twiddleSin = Float64List(_half);
    for (var i = 0; i < _half; i++) {
      final angle = -2 * math.pi * i / _fftSize;
      _twiddleCos[i] = math.cos(angle);
      _twiddleSin[i] = math.sin(angle);
    }

    _re = Float64List(_fftSize);
    _im = Float64List(_fftSize);
    _mag = Float64List(_bins);
    _phase = Float64List(_bins);
    _synthPhase = Float64List(_bins);
    _peaks = Int32List(_bins);
    _logMag = Float64List(_bins);
    _env = Float64List(_bins);
    _smoothA = Float64List(_bins);
    _smoothB = Float64List(_bins);
    _prefix = Float64List(_bins + 1);

    _channels = [
      for (var i = 0; i < channels; i++)
        _ShiftChannel(_fftSize, _bins, _olaSize, _fifoSize, _baseHop),
    ];
  }

  static int _pickFftSize(double sampleRate) {
    if (sampleRate <= 24000) return 1024;
    if (sampleRate <= 56000) return 2048;
    return 4096;
  }

  final double sampleRate;
  final int channels;
  final int _fftSize;
  final int _half;
  final int _bins;
  final int _baseHop;
  final int _olaSize;
  final int _fifoSize;

  late final Float64List _window;
  late final Float64List _windowSq;
  late final Int32List _bitRev;
  late final Float64List _twiddleCos;
  late final Float64List _twiddleSin;

  late final Float64List _re;
  late final Float64List _im;
  late final Float64List _mag;
  late final Float64List _phase;
  late final Float64List _synthPhase;
  late final Int32List _peaks;
  late final Float64List _logMag;
  late final Float64List _env;
  late final Float64List _smoothA;
  late final Float64List _smoothB;
  late final Float64List _prefix;
  late final List<_ShiftChannel> _channels;

  double _pitchSemitones = 0;
  double _formantSemitones = 0;
  double _pitchRatio = 1;
  double _formantRatio = 1;
  bool _active = false;

  bool get active => _active;

  void apply(double pitchSemitones, double formantSemitones) {
    final p = pitchSemitones.clamp(-kEqMaxShiftSemitones, kEqMaxShiftSemitones);
    final f = formantSemitones.clamp(
      -kEqMaxShiftSemitones,
      kEqMaxShiftSemitones,
    );
    final nowActive = p.abs() >= 1e-4 || f.abs() >= 1e-4;
    if (nowActive != _active) {
      reset();
      _active = nowActive;
    }
    _pitchSemitones = p;
    _formantSemitones = f;
    _pitchRatio = math.pow(2.0, _pitchSemitones / 12.0).toDouble();
    _formantRatio = math.pow(2.0, _formantSemitones / 12.0).toDouble();
  }

  void reset() {
    for (final ch in _channels) {
      ch.reset(_baseHop);
    }
  }

  void process(Float32List samples) {
    if (!_active) return;
    final frames = samples.length ~/ channels;
    final minHa = _fftSize >> 3;
    final targetHa = _pitchRatio >= 1.0
        ? math.max(minHa, (_baseHop / _pitchRatio).round())
        : _baseHop;
    final inMask = _fftSize - 1;
    final fifoMask = _fifoSize - 1;

    for (var chIdx = 0; chIdx < channels; chIdx++) {
      final ch = _channels[chIdx];
      for (var f = 0; f < frames; f++) {
        final sampleIdx = f * channels + chIdx;
        ch.inRing[ch.inWrite] = samples[sampleIdx];
        ch.inWrite = (ch.inWrite + 1) & inMask;
        ch.inSinceHop++;

        samples[sampleIdx] = ch.outFifo[ch.outRead];
        ch.outRead = (ch.outRead + 1) & fifoMask;

        if (ch.inSinceHop >= targetHa) {
          _processFrame(ch, ch.inSinceHop);
          ch.inSinceHop = 0;
        }
      }
    }
  }

  void _processFrame(_ShiftChannel ch, int actualHa) {
    final n = _fftSize;
    final half = _half;
    final inMask = n - 1;
    final olaMask = _olaSize - 1;
    final fifoMask = _fifoSize - 1;

    // 1. Window + zero-phase fftshift into scratch buffers.
    for (var i = 0; i < n; i++) {
      final s = ch.inRing[(ch.inWrite + i) & inMask] * _window[i];
      _re[(i + half) & inMask] = s;
      _im[i] = 0;
    }

    // 2. Forward FFT.
    _fft(inverse: false);

    // 3. Magnitudes, phases, peak & frame energy.
    var peakMag = 0.0;
    var energy = 0.0;
    for (var k = 0; k < _bins; k++) {
      final r = _re[k];
      final im = _im[k];
      final m = math.sqrt(r * r + im * im);
      _mag[k] = m;
      _phase[k] = math.atan2(im, r);
      if (m > peakMag) peakMag = m;
      if (k > 0) energy += m * m;
    }

    // 4. Synthesis hop advance in OLA space.
    final exactHs = actualHa * _pitchRatio;
    final oldWriteInt = ch.olaWriteInt;
    ch.olaWriteExact += exactHs;
    final newWriteInt = ch.olaWriteExact.floor();
    final actualHs = newWriteInt - oldWriteInt;

    // 5. Phase propagation (Scaled Identity Phase Locking + transient reset).
    if (!ch.hasPrevFrame || (_pitchRatio - 1.0).abs() < 1e-6) {
      for (var k = 0; k < _bins; k++) {
        _synthPhase[k] = _phase[k];
      }
    } else {
      final minFluxBin = math.max(1, (300.0 * n / sampleRate).round());
      var fluxNum = 0.0;
      var fluxDen = 0.0;
      for (var k = minFluxBin; k < _bins; k++) {
        final diff = _mag[k] - ch.prevMag[k];
        if (diff > 0) fluxNum += diff;
        fluxDen += _mag[k];
      }
      final isTransient =
          fluxDen > 1e-4 &&
          fluxNum / fluxDen > 0.55 &&
          energy > ch.prevEnergy * 2.2;

      if (isTransient) {
        for (var k = 0; k < _bins; k++) {
          _synthPhase[k] = _phase[k];
        }
      } else {
        var numPeaks = 0;
        for (var k = 1; k < half; k++) {
          final m = _mag[k];
          if (m > 0 && m >= _mag[k - 1] && m >= _mag[k + 1]) {
            _peaks[numPeaks++] = k;
          }
        }
        if (numPeaks == 0) {
          for (var k = 0; k < _bins; k++) {
            _synthPhase[k] = _phase[k];
          }
        } else {
          final binOmegaScale = 2 * math.pi / n;
          for (var idx = 0; idx < numPeaks; idx++) {
            final p = _peaks[idx];
            final expected = binOmegaScale * p * actualHa;
            final delta = _wrapPhase(
              _phase[p] - ch.prevAnalysisPhase[p] - expected,
            );
            final omega = binOmegaScale * p + delta / actualHa;
            final sp = _wrapPhase(ch.prevSynthPhase[p] + omega * actualHs);
            final rot = sp - _phase[p];

            final lo = idx == 0 ? 0 : ((_peaks[idx - 1] + p) >> 1) + 1;
            final hi = idx == numPeaks - 1
                ? half
                : ((p + _peaks[idx + 1]) >> 1);
            for (var k = lo; k <= hi; k++) {
              _synthPhase[k] = _wrapPhase(_phase[k] + rot);
            }
          }
          _synthPhase[0] = _phase[0];
          _synthPhase[half] = _phase[half];
        }
      }
    }

    for (var k = 0; k < _bins; k++) {
      ch.prevAnalysisPhase[k] = _phase[k];
      ch.prevSynthPhase[k] = _synthPhase[k];
      ch.prevMag[k] = _mag[k];
    }
    ch.prevEnergy = energy;
    ch.hasPrevFrame = true;

    // 6. True-Envelope formant warping (pre-warps the envelope by pitch/formant
    // so resampling by pitchRatio lands the formants at exactly formantRatio).
    final envRatio = _pitchRatio / _formantRatio;
    if ((envRatio - 1.0).abs() > 1e-4 && peakMag > 1e-7) {
      final floorMag = peakMag * 0.003;
      for (var k = 0; k < _bins; k++) {
        final lm = math.log(math.max(_mag[k], floorMag));
        _logMag[k] = lm;
        _env[k] = lm;
      }
      final radius = math.max(3, (140.0 * n / sampleRate).round());
      for (var iter = 0; iter < 3; iter++) {
        _triangleSmooth(_env, _smoothB, _bins, radius);
        for (var k = 0; k < _bins; k++) {
          if (_smoothB[k] > _env[k]) _env[k] = _smoothB[k];
        }
      }
      _triangleSmooth(_env, _smoothB, _bins, radius);

      final binHz = sampleRate / n;
      var inE = 0.0;
      var outE = 0.0;
      for (var k = 0; k < _bins; k++) {
        final mIn = _mag[k];
        inE += mIn * mIn;
        final src = k * envRatio;
        final double envSrc;
        if (src >= half) {
          envSrc = _smoothB[half];
        } else {
          final i0 = src.floor();
          final frac = src - i0;
          envSrc = _smoothB[i0] + (_smoothB[i0 + 1] - _smoothB[i0]) * frac;
        }
        final logGain = (envSrc - _smoothB[k]).clamp(-2.072, 2.072);
        final hz = k * binHz;
        var taper = 1.0;
        if (hz < 70.0) {
          taper = ((hz - 40.0) / 30.0).clamp(0.0, 1.0);
        } else if (hz > 10000.0) {
          taper = ((14000.0 - hz) / 4000.0).clamp(0.0, 1.0);
        }
        final mOut = mIn * math.exp(logGain * taper);
        _mag[k] = mOut;
        outE += mOut * mOut;
      }
      if (outE > 1e-12 && inE > 1e-12) {
        final norm = math.sqrt(inE / outE).clamp(0.5, 2.0);
        for (var k = 0; k < _bins; k++) {
          _mag[k] *= norm;
        }
      }
    }

    // 7. Reconstruct Hermitian spectrum & inverse FFT.
    _re[0] = _mag[0] * math.cos(_synthPhase[0]);
    _im[0] = 0;
    _re[half] = _mag[half] * math.cos(_synthPhase[half]);
    _im[half] = 0;
    for (var k = 1; k < half; k++) {
      final m = _mag[k];
      final sp = _synthPhase[k];
      final r = m * math.cos(sp);
      final im = m * math.sin(sp);
      _re[k] = r;
      _im[k] = im;
      _re[n - k] = r;
      _im[n - k] = -im;
    }
    _fft(inverse: true);

    // 8. Undo fftshift, apply synthesis window, and overlap-add into olaRing.
    for (var i = 0; i < n; i++) {
      final s = _re[(i + half) & inMask];
      final pos = (oldWriteInt + i) & olaMask;
      ch.olaRing[pos] += s * _window[i];
      ch.normRing[pos] += _windowSq[i];
    }
    ch.olaWriteInt = newWriteInt;

    // 9. Cubic Hermite resample actualHa output samples at speed pitchRatio.
    double readOla(int idx) {
      final p = idx & olaMask;
      final norm = ch.normRing[p];
      if (norm > 0.25) return ch.olaRing[p] / norm;
      return ch.olaRing[p] * 4.0;
    }

    final startPos = ch.resamplePos;
    for (var i = 0; i < actualHa; i++) {
      final pos = startPos + i * _pitchRatio;
      final idx = pos.floor();
      final frac = pos - idx;
      final y0 = readOla(idx - 1);
      final y1 = readOla(idx);
      final y2 = readOla(idx + 1);
      final y3 = readOla(idx + 2);
      final c1 = 0.5 * (y2 - y0);
      final c2 = y0 - 2.5 * y1 + 2.0 * y2 - 0.5 * y3;
      final c3 = 0.5 * (y3 - y0) + 1.5 * (y1 - y2);
      final sample = ((c3 * frac + c2) * frac + c1) * frac + y1;
      ch.outFifo[ch.outWrite] = sample;
      ch.outWrite = (ch.outWrite + 1) & fifoMask;
    }

    ch.resamplePos = ch.olaWriteExact - 4.0;
    final clearEnd = ch.resamplePos.floor() - 2;
    while (ch.olaClearedPos < clearEnd) {
      final p = ch.olaClearedPos & olaMask;
      ch.olaRing[p] = 0;
      ch.normRing[p] = 0;
      ch.olaClearedPos++;
    }
    if (ch.olaClearedPos >= _olaSize) {
      ch.olaClearedPos -= _olaSize;
      ch.olaWriteInt -= _olaSize;
      ch.olaWriteExact -= _olaSize;
      ch.resamplePos -= _olaSize;
    }
  }

  void _triangleSmooth(
    Float64List src,
    Float64List dst,
    int len,
    int radius,
  ) {
    _boxSmooth(src, _smoothA, len, radius);
    _boxSmooth(_smoothA, dst, len, radius);
  }

  void _boxSmooth(Float64List src, Float64List dst, int len, int radius) {
    _prefix[0] = 0;
    for (var i = 0; i < len; i++) {
      _prefix[i + 1] = _prefix[i] + src[i];
    }
    for (var i = 0; i < len; i++) {
      final lo = i > radius ? i - radius : 0;
      final hi = i + radius < len - 1 ? i + radius : len - 1;
      dst[i] = (_prefix[hi + 1] - _prefix[lo]) / (hi - lo + 1);
    }
  }

  void _fft({required bool inverse}) {
    final n = _fftSize;
    final re = _re;
    final im = _im;
    for (var i = 0; i < n; i++) {
      final j = _bitRev[i];
      if (i < j) {
        final tr = re[i];
        re[i] = re[j];
        re[j] = tr;
        final ti = im[i];
        im[i] = im[j];
        im[j] = ti;
      }
    }

    for (var len = 2; len <= n; len <<= 1) {
      final halfLen = len >> 1;
      final step = n ~/ len;
      for (var start = 0; start < n; start += len) {
        for (var j = 0; j < halfLen; j++) {
          final tw = j * step;
          final wr = _twiddleCos[tw];
          final wi = inverse ? -_twiddleSin[tw] : _twiddleSin[tw];
          final i1 = start + j;
          final i2 = i1 + halfLen;
          final r2 = re[i2];
          final im2 = im[i2];
          final tr = wr * r2 - wi * im2;
          final ti = wr * im2 + wi * r2;
          re[i2] = re[i1] - tr;
          im[i2] = im[i1] - ti;
          re[i1] += tr;
          im[i1] += ti;
        }
      }
    }

    if (inverse) {
      final invN = 1.0 / n;
      for (var i = 0; i < n; i++) {
        re[i] *= invN;
        im[i] *= invN;
      }
    }
  }

  static double _wrapPhase(double x) {
    const twoPi = 2 * math.pi;
    return x - twoPi * ((x + math.pi) / twoPi).floorToDouble();
  }
}

class _ShiftChannel {
  _ShiftChannel(int fftSize, int bins, int olaSize, int fifoSize, int baseHop)
    : inRing = Float64List(fftSize),
      olaRing = Float64List(olaSize),
      normRing = Float64List(olaSize),
      outFifo = Float64List(fifoSize),
      prevAnalysisPhase = Float64List(bins),
      prevSynthPhase = Float64List(bins),
      prevMag = Float64List(bins) {
    reset(baseHop);
  }

  final Float64List inRing;
  final Float64List olaRing;
  final Float64List normRing;
  final Float64List outFifo;
  final Float64List prevAnalysisPhase;
  final Float64List prevSynthPhase;
  final Float64List prevMag;

  int inWrite = 0;
  int inSinceHop = 0;
  double olaWriteExact = 8;
  int olaWriteInt = 8;
  double resamplePos = 4;
  int olaClearedPos = 0;
  int outRead = 0;
  int outWrite = 0;
  double prevEnergy = 0;
  bool hasPrevFrame = false;

  void reset(int baseHop) {
    inRing.fillRange(0, inRing.length, 0);
    olaRing.fillRange(0, olaRing.length, 0);
    normRing.fillRange(0, normRing.length, 0);
    outFifo.fillRange(0, outFifo.length, 0);
    prevAnalysisPhase.fillRange(0, prevAnalysisPhase.length, 0);
    prevSynthPhase.fillRange(0, prevSynthPhase.length, 0);
    prevMag.fillRange(0, prevMag.length, 0);
    inWrite = 0;
    inSinceHop = 0;
    olaWriteExact = 8;
    olaWriteInt = 8;
    resamplePos = 4;
    olaClearedPos = 0;
    outRead = 0;
    outWrite = baseHop;
    prevEnergy = 0;
    hasPrevFrame = false;
  }
}

/// Runs an [EqSettings] curve (plus optional pitch/formant shifting) over
/// interleaved float PCM, in place.
///
/// Filter state survives [apply], so the curve can be dragged while audio is
/// flowing without clicks. The output passes through a soft limiter so a
/// big boost saturates gently instead of hard-clipping.
class EqProcessor {
  EqProcessor({
    required this.sampleRate,
    required this.channels,
    EqSettings? settings,
  }) : _shifter = _VoiceShifter(sampleRate: sampleRate, channels: channels) {
    apply(settings ?? EqPreset.flat.settings);
  }

  final double sampleRate;
  final int channels;
  final _VoiceShifter _shifter;

  Float64List _coeffs = Float64List(0);
  Float64List _state = Float64List(0);
  int _bandCount = 0;
  double _preamp = 1;

  void apply(EqSettings settings) {
    final active = [
      for (final b in settings.bands)
        if (b.enabled) b,
    ];
    final coeffs = Float64List(active.length * 5);
    for (var i = 0; i < active.length; i++) {
      final c = BiquadCoefficients.forBand(active[i], sampleRate);
      coeffs
        ..[i * 5] = c.b0
        ..[i * 5 + 1] = c.b1
        ..[i * 5 + 2] = c.b2
        ..[i * 5 + 3] = c.a1
        ..[i * 5 + 4] = c.a2;
    }
    if (active.length != _bandCount) {
      _state = Float64List(active.length * channels * 2);
      _bandCount = active.length;
    }
    _coeffs = coeffs;
    _preamp = math.pow(10, settings.preampDb / 20).toDouble();
    _shifter.apply(settings.pitchSemitones, settings.formantSemitones);
  }

  void reset() {
    _state.fillRange(0, _state.length, 0);
    _shifter.reset();
  }

  void process(Float32List samples) {
    if (_shifter.active) {
      _shifter.process(samples);
    }
    final coeffs = _coeffs;
    final state = _state;
    final bands = _bandCount;
    final frames = samples.length ~/ channels;
    for (var f = 0; f < frames; f++) {
      for (var ch = 0; ch < channels; ch++) {
        final idx = f * channels + ch;
        var x = samples[idx] * _preamp;
        for (var b = 0; b < bands; b++) {
          final c = b * 5;
          final s = (b * channels + ch) * 2;
          final y = coeffs[c] * x + state[s];
          state[s] = coeffs[c + 1] * x - coeffs[c + 3] * y + state[s + 1];
          state[s + 1] = coeffs[c + 2] * x - coeffs[c + 4] * y;
          x = y;
        }
        samples[idx] = softClip(x);
      }
    }
  }

  /// Linear below 0.8, then eases towards ±1 so peaks never hard-clip.
  static double softClip(double x) {
    final a = x.abs();
    if (a <= 0.8) return x;
    final shaped = 0.8 + 0.2 * _tanh((a - 0.8) / 0.2);
    return x < 0 ? -shaped : shaped;
  }

  static double _tanh(double x) {
    if (x > 20) return 1;
    final e = math.exp(2 * x);
    return (e - 1) / (e + 1);
  }

  static double peak(Float32List samples) {
    var p = 0.0;
    for (final s in samples) {
      final a = s.abs();
      if (a > p) p = a;
    }
    return p;
  }
}

/// Built-in voice curves. Every preset uses the same nine-band layout, so
/// switching between them only moves the handles.
enum EqPreset {
  flat,
  clear,
  deep,
  radio,
  telephone,
  megaphone,
  muffled,
  tiny,
  youngBoy,
  boy,
  man,
  deepMan,
  woman,
  girl,
  softGirl,
  highGirl;

  /// True for voice-character presets that shift pitch and vocal-tract
  /// formants into boy/girl/man/woman variants.
  bool get isVoicePreset => switch (this) {
    EqPreset.youngBoy ||
    EqPreset.boy ||
    EqPreset.man ||
    EqPreset.deepMan ||
    EqPreset.woman ||
    EqPreset.girl ||
    EqPreset.softGirl ||
    EqPreset.highGirl => true,
    _ => false,
  };

  EqSettings get settings => switch (this) {
    EqPreset.flat => _layout(),
    EqPreset.clear => _layout(hp: 90, gains: const [-2, -3, -1, 0, 1, 4, 3]),
    EqPreset.deep => _layout(
      hp: 50,
      gains: const [6, 4, 1, -1, -3, -5, -8],
      lp: 7000,
    ),
    EqPreset.radio => _layout(
      hp: 250,
      gains: const [0, -2, 3, 6, 5, 0, -6],
      lp: 5000,
    ),
    EqPreset.telephone => _layout(
      hp: 500,
      hpQ: 1.2,
      gains: const [0, 0, 2, 4, 6, 0, 0],
      lp: 3000,
      lpQ: 1.2,
    ),
    EqPreset.megaphone => _layout(
      hp: 700,
      gains: const [0, 0, 2, 8, 10, -4, 0],
      lp: 4500,
      preamp: -6,
    ),
    EqPreset.muffled => _layout(
      gains: const [4, 3, 0, -6, -12, -18, -20],
      lp: 800,
    ),
    EqPreset.tiny => _layout(hp: 600, gains: const [-12, -8, -3, 2, 5, 6, 6]),
    EqPreset.youngBoy => _layout(
      hp: 110,
      gains: const [-4, -2, 1, 2, 3, 1, -1],
      pitch: 4.5,
      formant: 2.5,
    ),
    EqPreset.boy => _layout(
      hp: 80,
      gains: const [2, 3, 1, 0, -1, -1, -2],
      pitch: -3.0,
      formant: -2.0,
    ),
    EqPreset.man => _layout(
      hp: 65,
      gains: const [4, 3, 0, -1, -2, -2, -3],
      pitch: -5.5,
      formant: -3.0,
    ),
    EqPreset.deepMan => _layout(
      hp: 50,
      gains: const [6, 4, 1, -2, -3, -4, -5],
      lp: 9000,
      pitch: -8.5,
      formant: -4.0,
    ),
    EqPreset.woman => _layout(
      hp: 115,
      gains: const [-4, -2, 1, 1, 2, 2, 2],
      pitch: 4.0,
      formant: 2.0,
    ),
    EqPreset.girl => _layout(
      hp: 140,
      gains: const [-6, -3, 0, 2, 3, 3, 3],
      pitch: 6.5,
      formant: 3.0,
    ),
    EqPreset.softGirl => _layout(
      hp: 150,
      gains: const [-7, -4, -1, 0, -1, 2, 5],
      pitch: 5.5,
      formant: 3.5,
    ),
    EqPreset.highGirl => _layout(
      hp: 180,
      gains: const [-8, -5, -1, 2, 4, 4, 4],
      pitch: 9.0,
      formant: 4.5,
    ),
  };
}

const _layoutFrequencies = [
  120.0,
  250.0,
  500.0,
  1000.0,
  2000.0,
  4000.0,
  8000.0,
];

EqSettings _layout({
  double? hp,
  double hpQ = 0.707,
  List<double> gains = const [0, 0, 0, 0, 0, 0, 0],
  double? lp,
  double lpQ = 0.707,
  double preamp = 0,
  double pitch = 0,
  double formant = 0,
}) {
  final middle = <EqBand>[
    for (var i = 0; i < _layoutFrequencies.length; i++)
      EqBand(
        type: i == 0
            ? EqBandType.lowShelf
            : i == _layoutFrequencies.length - 1
            ? EqBandType.highShelf
            : EqBandType.peak,
        frequency: _layoutFrequencies[i],
        gainDb: gains[i],
        q: i == 0 || i == _layoutFrequencies.length - 1 ? 0.707 : 1.0,
      ),
  ];
  return EqSettings(
    preampDb: preamp,
    pitchSemitones: pitch,
    formantSemitones: formant,
    bands: [
      EqBand(
        type: EqBandType.highPass,
        frequency: hp ?? 80,
        q: hpQ,
        enabled: hp != null,
      ),
      ...middle,
      EqBand(
        type: EqBandType.lowPass,
        frequency: lp ?? 12000,
        q: lpQ,
        enabled: lp != null,
      ),
    ],
  );
}
