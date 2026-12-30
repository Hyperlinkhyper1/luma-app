import 'dart:math' as math;
import 'dart:typed_data';

/// Turns a stream of mono samples from one rate into another with a windowed
/// sinc filter. State carries over between blocks, so a stream can be fed in
/// pieces of any size without clicks.
class Resampler {
  Resampler(int from, int to)
    : _step = from / to,
      _table = _kernel(math.min(1, to / from) * 0.94);

  static const _half = 16;
  static const _taps = _half * 2;
  static const _phases = 256;

  final double _step;

  /// `_phases + 1` filters of [_taps] weights; the last is the first shifted
  /// by one sample, so neighbours can always be interpolated.
  final Float64List _table;

  /// Reads the input this much faster (above 1) or slower, to keep in step
  /// with a device whose clock runs a little differently.
  double speed = 1;

  Float32List _pending = Float32List(_half - 1);
  double _position = 0;

  static Float64List _kernel(double cutoff) {
    final table = Float64List((_phases + 1) * _taps);
    for (var p = 0; p <= _phases; p++) {
      var sum = 0.0;
      for (var t = 0; t < _taps; t++) {
        final x = t - (_half - 1) - p / _phases;
        final window =
            0.42 +
            0.5 * math.cos(math.pi * x / _half) +
            0.08 * math.cos(2 * math.pi * x / _half);
        final angle = math.pi * x * cutoff;
        final sinc = angle.abs() < 1e-9 ? 1.0 : math.sin(angle) / angle;
        final weight = x.abs() >= _half ? 0.0 : sinc * window;
        table[p * _taps + t] = weight;
        sum += weight;
      }
      for (var t = 0; t < _taps; t++) {
        table[p * _taps + t] /= sum;
      }
    }
    return table;
  }

  Float32List process(Float32List block) {
    final step = _step * speed;
    final input = Float32List(_pending.length + block.length)
      ..setAll(0, _pending)
      ..setAll(_pending.length, block);
    final last = input.length - _taps;
    if (last < 0 || _position >= last + 1) {
      _pending = input;
      return Float32List(0);
    }
    final count = ((last + 1 - _position) / step).ceil();
    final out = Float32List(count);
    var produced = 0;
    var position = _position;
    while (produced < count) {
      final start = position.floor();
      if (start > last) break;
      final phase = (position - start) * _phases;
      final row = phase.floor();
      final blend = phase - row;
      final a = row * _taps;
      final b = a + _taps;
      var sum = 0.0;
      for (var t = 0; t < _taps; t++) {
        final weight = _table[a + t] + (_table[b + t] - _table[a + t]) * blend;
        sum += input[start + t] * weight;
      }
      out[produced++] = sum;
      position += step;
    }
    final used = math.min(position.floor(), input.length);
    _pending = Float32List.sublistView(input, used);
    _position = position - used;
    return produced == count ? out : Float32List.sublistView(out, 0, produced);
  }

  /// A whole clip at once, including the tail the filter still holds.
  static Float32List convert(Float32List samples, int from, int to) {
    if (from == to || samples.isEmpty) return samples;
    final resampler = Resampler(from, to);
    final padded = Float32List(samples.length + _half)..setAll(0, samples);
    return resampler.process(padded);
  }
}
