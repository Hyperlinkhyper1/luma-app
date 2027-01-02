#pragma once

// A C++ port of EqProcessor (including _VoiceShifter) in
// lib/features/plugins/installed/audio_tools/eq.dart: real-time phase-locked
// STFT pitch/formant shifter, then RBJ cookbook biquads in transposed direct
// form II and the same soft limiter, so the system-wide EQ sounds exactly
// like the in-app one.
//
// Buffers are sized once in Configure() (called from LockForProcess, off the
// real-time thread). Apply() and Process() run on audiodg's real-time thread:
// no allocation, no locks, no system calls.

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <vector>

#include "eq_config.h"

namespace luma_apo {

constexpr uint32_t kMaxChannels = 32;
constexpr double kPi = 3.14159265358979323846;

struct Coefficients {
  double b0 = 1, b1 = 0, b2 = 0, a1 = 0, a2 = 0;
};

inline Coefficients CoefficientsFor(const Band& band, double sample_rate) {
  const double f0 = Clamp(band.frequency, 20, sample_rate * 0.49);
  const double w0 = 2 * kPi * f0 / sample_rate;
  const double cos_w = std::cos(w0);
  const double sin_w = std::sin(w0);
  const double alpha = sin_w / (2 * band.q);
  const double a = std::pow(10.0, band.gain_db / 40);
  const double sqrt_a2_alpha = 2 * std::sqrt(a) * alpha;

  double b0, b1, b2, a0, a1, a2;
  switch (band.type) {
    case BandType::kLowShelf:
      b0 = a * ((a + 1) - (a - 1) * cos_w + sqrt_a2_alpha);
      b1 = 2 * a * ((a - 1) - (a + 1) * cos_w);
      b2 = a * ((a + 1) - (a - 1) * cos_w - sqrt_a2_alpha);
      a0 = (a + 1) + (a - 1) * cos_w + sqrt_a2_alpha;
      a1 = -2 * ((a - 1) + (a + 1) * cos_w);
      a2 = (a + 1) + (a - 1) * cos_w - sqrt_a2_alpha;
      break;
    case BandType::kHighShelf:
      b0 = a * ((a + 1) + (a - 1) * cos_w + sqrt_a2_alpha);
      b1 = -2 * a * ((a - 1) + (a + 1) * cos_w);
      b2 = a * ((a + 1) + (a - 1) * cos_w - sqrt_a2_alpha);
      a0 = (a + 1) - (a - 1) * cos_w + sqrt_a2_alpha;
      a1 = 2 * ((a - 1) - (a + 1) * cos_w);
      a2 = (a + 1) - (a - 1) * cos_w - sqrt_a2_alpha;
      break;
    case BandType::kHighPass:
      b0 = (1 + cos_w) / 2;
      b1 = -(1 + cos_w);
      b2 = (1 + cos_w) / 2;
      a0 = 1 + alpha;
      a1 = -2 * cos_w;
      a2 = 1 - alpha;
      break;
    case BandType::kLowPass:
      b0 = (1 - cos_w) / 2;
      b1 = 1 - cos_w;
      b2 = (1 - cos_w) / 2;
      a0 = 1 + alpha;
      a1 = -2 * cos_w;
      a2 = 1 - alpha;
      break;
    case BandType::kPeak:
    default:
      b0 = 1 + alpha * a;
      b1 = -2 * cos_w;
      b2 = 1 - alpha * a;
      a0 = 1 + alpha / a;
      a1 = -2 * cos_w;
      a2 = 1 - alpha / a;
      break;
  }
  Coefficients c;
  c.b0 = b0 / a0;
  c.b1 = b1 / a0;
  c.b2 = b2 / a0;
  c.a1 = a1 / a0;
  c.a2 = a2 / a0;
  return c;
}

// Linear below 0.8, then eases towards +-1 so peaks never hard-clip.
inline double SoftClip(double x) {
  const double a = std::fabs(x);
  if (a <= 0.8) return x;
  const double shaped = 0.8 + 0.2 * std::tanh((a - 0.8) / 0.2);
  return x < 0 ? -shaped : shaped;
}

inline double WrapPhase(double x) {
  constexpr double kTwoPi = 2.0 * kPi;
  return x - kTwoPi * std::floor((x + kPi) / kTwoPi);
}

class VoiceShifter {
 public:
  void Configure(double sample_rate, uint32_t channels) {
    sample_rate_ = sample_rate > 0 ? sample_rate : 48000.0;
    channels_ = channels < kMaxChannels ? channels : kMaxChannels;
    fft_size_ = PickFftSize(sample_rate_);
    half_ = fft_size_ >> 1;
    bins_ = half_ + 1;
    base_hop_ = fft_size_ >> 2;
    ola_size_ = fft_size_ * 4;
    fifo_size_ = base_hop_ * 2;

    window_.resize(fft_size_);
    window_sq_.resize(fft_size_);
    for (int i = 0; i < fft_size_; i++) {
      const double w = 0.5 - 0.5 * std::cos(2.0 * kPi * i / fft_size_);
      window_[i] = w;
      window_sq_[i] = w * w;
    }

    bit_rev_.resize(fft_size_);
    int bits = 0;
    for (int n = fft_size_; n > 1; n >>= 1) bits++;
    for (int i = 0; i < fft_size_; i++) {
      int x = i;
      int r = 0;
      for (int b = 0; b < bits; b++) {
        r = (r << 1) | (x & 1);
        x >>= 1;
      }
      bit_rev_[i] = r;
    }

    twiddle_cos_.resize(half_);
    twiddle_sin_.resize(half_);
    for (int i = 0; i < half_; i++) {
      const double angle = -2.0 * kPi * i / fft_size_;
      twiddle_cos_[i] = std::cos(angle);
      twiddle_sin_[i] = std::sin(angle);
    }

    re_.assign(fft_size_, 0.0);
    im_.assign(fft_size_, 0.0);
    mag_.assign(bins_, 0.0);
    phase_.assign(bins_, 0.0);
    synth_phase_.assign(bins_, 0.0);
    peaks_.assign(bins_, 0);
    log_mag_.assign(bins_, 0.0);
    env_.assign(bins_, 0.0);
    smooth_a_.assign(bins_, 0.0);
    smooth_b_.assign(bins_, 0.0);
    prefix_.assign(bins_ + 1, 0.0);

    ch_state_.resize(channels_);
    for (auto& ch : ch_state_) {
      ch.in_ring.assign(fft_size_, 0.0);
      ch.ola_ring.assign(ola_size_, 0.0);
      ch.norm_ring.assign(ola_size_, 0.0);
      ch.out_fifo.assign(fifo_size_, 0.0);
      ch.prev_analysis_phase.assign(bins_, 0.0);
      ch.prev_synth_phase.assign(bins_, 0.0);
      ch.prev_mag.assign(bins_, 0.0);
    }
    Reset();
  }

  void Reset() {
    for (auto& ch : ch_state_) {
      std::fill(ch.in_ring.begin(), ch.in_ring.end(), 0.0);
      std::fill(ch.ola_ring.begin(), ch.ola_ring.end(), 0.0);
      std::fill(ch.norm_ring.begin(), ch.norm_ring.end(), 0.0);
      std::fill(ch.out_fifo.begin(), ch.out_fifo.end(), 0.0);
      std::fill(ch.prev_analysis_phase.begin(), ch.prev_analysis_phase.end(),
                0.0);
      std::fill(ch.prev_synth_phase.begin(), ch.prev_synth_phase.end(), 0.0);
      std::fill(ch.prev_mag.begin(), ch.prev_mag.end(), 0.0);
      ch.in_write = 0;
      ch.in_since_hop = 0;
      ch.ola_write_exact = 8.0;
      ch.ola_write_int = 8;
      ch.resample_pos = 4.0;
      ch.ola_cleared_pos = 0;
      ch.out_read = 0;
      ch.out_write = base_hop_;
      ch.prev_energy = 0.0;
      ch.has_prev_frame = false;
    }
  }

  void Apply(double pitch_semitones, double formant_semitones) {
    const double p =
        Clamp(pitch_semitones, -kMaxShiftSemitones, kMaxShiftSemitones);
    const double f =
        Clamp(formant_semitones, -kMaxShiftSemitones, kMaxShiftSemitones);
    const bool now_active = std::fabs(p) >= 1e-4 || std::fabs(f) >= 1e-4;
    if (now_active != active_) {
      Reset();
      active_ = now_active;
    }
    pitch_semitones_ = p;
    formant_semitones_ = f;
    pitch_ratio_ = std::pow(2.0, pitch_semitones_ / 12.0);
    formant_ratio_ = std::pow(2.0, formant_semitones_ / 12.0);
  }

  bool active() const { return active_; }

  void Process(float* samples, uint32_t frames, uint32_t stride) {
    if (!active_ || fft_size_ == 0 || ch_state_.empty()) return;
    const int min_ha = fft_size_ >> 3;
    const int target_ha =
        pitch_ratio_ >= 1.0
            ? std::max(min_ha, int(std::lround(base_hop_ / pitch_ratio_)))
            : base_hop_;
    const int in_mask = fft_size_ - 1;
    const int fifo_mask = fifo_size_ - 1;

    for (uint32_t ch_idx = 0; ch_idx < channels_; ch_idx++) {
      Channel& ch = ch_state_[ch_idx];
      for (uint32_t f = 0; f < frames; f++) {
        float& sample = samples[size_t(f) * stride + ch_idx];
        ch.in_ring[ch.in_write] = double(sample);
        ch.in_write = (ch.in_write + 1) & in_mask;
        ch.in_since_hop++;

        sample = float(ch.out_fifo[ch.out_read]);
        ch.out_read = (ch.out_read + 1) & fifo_mask;

        if (ch.in_since_hop >= target_ha) {
          ProcessFrame(ch, ch.in_since_hop);
          ch.in_since_hop = 0;
        }
      }
    }
  }

 private:
  struct Channel {
    std::vector<double> in_ring;
    std::vector<double> ola_ring;
    std::vector<double> norm_ring;
    std::vector<double> out_fifo;
    std::vector<double> prev_analysis_phase;
    std::vector<double> prev_synth_phase;
    std::vector<double> prev_mag;
    int in_write = 0;
    int in_since_hop = 0;
    double ola_write_exact = 8.0;
    int ola_write_int = 8;
    double resample_pos = 4.0;
    int ola_cleared_pos = 0;
    int out_read = 0;
    int out_write = 0;
    double prev_energy = 0.0;
    bool has_prev_frame = false;
  };

  static int PickFftSize(double sample_rate) {
    if (sample_rate <= 24000.0) return 1024;
    if (sample_rate <= 56000.0) return 2048;
    return 4096;
  }

  void ProcessFrame(Channel& ch, int actual_ha) {
    const int n = fft_size_;
    const int half = half_;
    const int in_mask = n - 1;
    const int ola_mask = ola_size_ - 1;
    const int fifo_mask = fifo_size_ - 1;

    // 1. Window + zero-phase fftshift.
    for (int i = 0; i < n; i++) {
      const double s = ch.in_ring[(ch.in_write + i) & in_mask] * window_[i];
      re_[(i + half) & in_mask] = s;
      im_[i] = 0.0;
    }

    // 2. Forward FFT.
    Fft(false);

    // 3. Magnitudes, phases, peak & energy.
    double peak_mag = 0.0;
    double energy = 0.0;
    for (int k = 0; k < bins_; k++) {
      const double r = re_[k];
      const double im = im_[k];
      const double m = std::sqrt(r * r + im * im);
      mag_[k] = m;
      phase_[k] = std::atan2(im, r);
      if (m > peak_mag) peak_mag = m;
      if (k > 0) energy += m * m;
    }

    // 4. Synthesis hop advance in OLA space.
    const double exact_hs = double(actual_ha) * pitch_ratio_;
    const int old_write_int = ch.ola_write_int;
    ch.ola_write_exact += exact_hs;
    const int new_write_int = int(std::floor(ch.ola_write_exact));
    const int actual_hs = new_write_int - old_write_int;

    // 5. Phase propagation (Scaled Identity Phase Locking + transient reset).
    if (!ch.has_prev_frame || std::fabs(pitch_ratio_ - 1.0) < 1e-6) {
      for (int k = 0; k < bins_; k++) synth_phase_[k] = phase_[k];
    } else {
      const int min_flux_bin =
          std::max(1, int(std::lround(300.0 * n / sample_rate_)));
      double flux_num = 0.0;
      double flux_den = 0.0;
      for (int k = min_flux_bin; k < bins_; k++) {
        const double diff = mag_[k] - ch.prev_mag[k];
        if (diff > 0.0) flux_num += diff;
        flux_den += mag_[k];
      }
      const bool is_transient = flux_den > 1e-4 &&
                                (flux_num / flux_den) > 0.55 &&
                                energy > ch.prev_energy * 2.2;

      if (is_transient) {
        for (int k = 0; k < bins_; k++) synth_phase_[k] = phase_[k];
      } else {
        int num_peaks = 0;
        for (int k = 1; k < half; k++) {
          const double m = mag_[k];
          if (m > 0.0 && m >= mag_[k - 1] && m >= mag_[k + 1]) {
            peaks_[num_peaks++] = k;
          }
        }
        if (num_peaks == 0) {
          for (int k = 0; k < bins_; k++) synth_phase_[k] = phase_[k];
        } else {
          const double bin_omega_scale = 2.0 * kPi / n;
          for (int idx = 0; idx < num_peaks; idx++) {
            const int p = peaks_[idx];
            const double expected = bin_omega_scale * p * actual_ha;
            const double delta =
                WrapPhase(phase_[p] - ch.prev_analysis_phase[p] - expected);
            const double omega =
                bin_omega_scale * p + delta / double(actual_ha);
            const double sp =
                WrapPhase(ch.prev_synth_phase[p] + omega * actual_hs);
            const double rot = sp - phase_[p];

            const int lo =
                idx == 0 ? 0 : ((peaks_[idx - 1] + p) >> 1) + 1;
            const int hi =
                idx == num_peaks - 1 ? half : ((p + peaks_[idx + 1]) >> 1);
            for (int k = lo; k <= hi; k++) {
              synth_phase_[k] = WrapPhase(phase_[k] + rot);
            }
          }
          synth_phase_[0] = phase_[0];
          synth_phase_[half] = phase_[half];
        }
      }
    }

    for (int k = 0; k < bins_; k++) {
      ch.prev_analysis_phase[k] = phase_[k];
      ch.prev_synth_phase[k] = synth_phase_[k];
      ch.prev_mag[k] = mag_[k];
    }
    ch.prev_energy = energy;
    ch.has_prev_frame = true;

    // 6. True-Envelope formant warping.
    const double env_ratio = pitch_ratio_ / formant_ratio_;
    if (std::fabs(env_ratio - 1.0) > 1e-4 && peak_mag > 1e-7) {
      const double floor_mag = peak_mag * 0.003;
      for (int k = 0; k < bins_; k++) {
        const double lm = std::log(std::max(mag_[k], floor_mag));
        log_mag_[k] = lm;
        env_[k] = lm;
      }
      const int radius =
          std::max(3, int(std::lround(140.0 * n / sample_rate_)));
      for (int iter = 0; iter < 3; iter++) {
        TriangleSmooth(env_, smooth_b_, bins_, radius);
        for (int k = 0; k < bins_; k++) {
          if (smooth_b_[k] > env_[k]) env_[k] = smooth_b_[k];
        }
      }
      TriangleSmooth(env_, smooth_b_, bins_, radius);

      const double bin_hz = sample_rate_ / n;
      double in_e = 0.0;
      double out_e = 0.0;
      for (int k = 0; k < bins_; k++) {
        const double m_in = mag_[k];
        in_e += m_in * m_in;
        const double src = double(k) * env_ratio;
        double env_src;
        if (src >= double(half)) {
          env_src = smooth_b_[half];
        } else {
          const int i0 = int(std::floor(src));
          const double frac = src - double(i0);
          env_src = smooth_b_[i0] + (smooth_b_[i0 + 1] - smooth_b_[i0]) * frac;
        }
        const double log_gain = Clamp(env_src - smooth_b_[k], -2.072, 2.072);
        const double hz = double(k) * bin_hz;
        double taper = 1.0;
        if (hz < 70.0) {
          taper = Clamp((hz - 40.0) / 30.0, 0.0, 1.0);
        } else if (hz > 10000.0) {
          taper = Clamp((14000.0 - hz) / 4000.0, 0.0, 1.0);
        }
        const double m_out = m_in * std::exp(log_gain * taper);
        mag_[k] = m_out;
        out_e += m_out * m_out;
      }
      if (out_e > 1e-12 && in_e > 1e-12) {
        const double norm = Clamp(std::sqrt(in_e / out_e), 0.5, 2.0);
        for (int k = 0; k < bins_; k++) mag_[k] *= norm;
      }
    }

    // 7. Reconstruct Hermitian spectrum & inverse FFT.
    re_[0] = mag_[0] * std::cos(synth_phase_[0]);
    im_[0] = 0.0;
    re_[half] = mag_[half] * std::cos(synth_phase_[half]);
    im_[half] = 0.0;
    for (int k = 1; k < half; k++) {
      const double m = mag_[k];
      const double sp = synth_phase_[k];
      const double r = m * std::cos(sp);
      const double im = m * std::sin(sp);
      re_[k] = r;
      im_[k] = im;
      re_[n - k] = r;
      im_[n - k] = -im;
    }
    Fft(true);

    // 8. Undo fftshift, apply synthesis window, and overlap-add into ola_ring.
    for (int i = 0; i < n; i++) {
      const double s = re_[(i + half) & in_mask];
      const int pos = (old_write_int + i) & ola_mask;
      ch.ola_ring[pos] += s * window_[i];
      ch.norm_ring[pos] += window_sq_[i];
    }
    ch.ola_write_int = new_write_int;

    // 9. Cubic Hermite resample actual_ha output samples at speed pitch_ratio_.
    auto read_ola = [&](int idx) -> double {
      const int p = idx & ola_mask;
      const double norm = ch.norm_ring[p];
      return norm > 0.25 ? (ch.ola_ring[p] / norm) : (ch.ola_ring[p] * 4.0);
    };

    const double start_pos = ch.resample_pos;
    for (int i = 0; i < actual_ha; i++) {
      const double pos = start_pos + double(i) * pitch_ratio_;
      const int idx = int(std::floor(pos));
      const double frac = pos - double(idx);
      const double y0 = read_ola(idx - 1);
      const double y1 = read_ola(idx);
      const double y2 = read_ola(idx + 1);
      const double y3 = read_ola(idx + 2);
      const double c1 = 0.5 * (y2 - y0);
      const double c2 = y0 - 2.5 * y1 + 2.0 * y2 - 0.5 * y3;
      const double c3 = 0.5 * (y3 - y0) + 1.5 * (y1 - y2);
      const double sample = ((c3 * frac + c2) * frac + c1) * frac + y1;
      ch.out_fifo[ch.out_write] = sample;
      ch.out_write = (ch.out_write + 1) & fifo_mask;
    }

    ch.resample_pos = ch.ola_write_exact - 4.0;
    const int clear_end = int(std::floor(ch.resample_pos)) - 2;
    while (ch.ola_cleared_pos < clear_end) {
      const int p = ch.ola_cleared_pos & ola_mask;
      ch.ola_ring[p] = 0.0;
      ch.norm_ring[p] = 0.0;
      ch.ola_cleared_pos++;
    }
    if (ch.ola_cleared_pos >= ola_size_) {
      ch.ola_cleared_pos -= ola_size_;
      ch.ola_write_int -= ola_size_;
      ch.ola_write_exact -= double(ola_size_);
      ch.resample_pos -= double(ola_size_);
    }
  }

  void TriangleSmooth(const std::vector<double>& src, std::vector<double>& dst,
                      int len, int radius) {
    BoxSmooth(src, smooth_a_, len, radius);
    BoxSmooth(smooth_a_, dst, len, radius);
  }

  void BoxSmooth(const std::vector<double>& src, std::vector<double>& dst,
                 int len, int radius) {
    prefix_[0] = 0.0;
    for (int i = 0; i < len; i++) {
      prefix_[i + 1] = prefix_[i] + src[i];
    }
    for (int i = 0; i < len; i++) {
      const int lo = i > radius ? i - radius : 0;
      const int hi = i + radius < len - 1 ? i + radius : len - 1;
      dst[i] = (prefix_[hi + 1] - prefix_[lo]) / double(hi - lo + 1);
    }
  }

  void Fft(bool inverse) {
    const int n = fft_size_;
    for (int i = 0; i < n; i++) {
      const int j = bit_rev_[i];
      if (i < j) {
        std::swap(re_[i], re_[j]);
        std::swap(im_[i], im_[j]);
      }
    }

    for (int len = 2; len <= n; len <<= 1) {
      const int half_len = len >> 1;
      const int step = n / len;
      for (int start = 0; start < n; start += len) {
        for (int j = 0; j < half_len; j++) {
          const int tw = j * step;
          const double wr = twiddle_cos_[tw];
          const double wi = inverse ? -twiddle_sin_[tw] : twiddle_sin_[tw];
          const int i1 = start + j;
          const int i2 = i1 + half_len;
          const double r2 = re_[i2];
          const double im2 = im_[i2];
          const double tr = wr * r2 - wi * im2;
          const double ti = wr * im2 + wi * r2;
          re_[i2] = re_[i1] - tr;
          im_[i2] = im_[i1] - ti;
          re_[i1] += tr;
          im_[i1] += ti;
        }
      }
    }

    if (inverse) {
      const double inv_n = 1.0 / double(n);
      for (int i = 0; i < n; i++) {
        re_[i] *= inv_n;
        im_[i] *= inv_n;
      }
    }
  }

  double sample_rate_ = 48000.0;
  uint32_t channels_ = 0;
  int fft_size_ = 0;
  int half_ = 0;
  int bins_ = 0;
  int base_hop_ = 0;
  int ola_size_ = 0;
  int fifo_size_ = 0;

  std::vector<double> window_;
  std::vector<double> window_sq_;
  std::vector<int> bit_rev_;
  std::vector<double> twiddle_cos_;
  std::vector<double> twiddle_sin_;

  std::vector<double> re_;
  std::vector<double> im_;
  std::vector<double> mag_;
  std::vector<double> phase_;
  std::vector<double> synth_phase_;
  std::vector<int> peaks_;
  std::vector<double> log_mag_;
  std::vector<double> env_;
  std::vector<double> smooth_a_;
  std::vector<double> smooth_b_;
  std::vector<double> prefix_;
  std::vector<Channel> ch_state_;

  double pitch_semitones_ = 0.0;
  double formant_semitones_ = 0.0;
  double pitch_ratio_ = 1.0;
  double formant_ratio_ = 1.0;
  bool active_ = false;
};

class Processor {
 public:
  // Channels beyond kMaxChannels pass through untouched.
  void Configure(double sample_rate, uint32_t channels) {
    sample_rate_ = sample_rate;
    channels_ = channels < kMaxChannels ? channels : kMaxChannels;
    shifter_.Configure(sample_rate_, channels_);
    Reset();
  }

  void Reset() {
    for (auto& band : state_) {
      for (auto& ch : band) {
        ch[0] = 0;
        ch[1] = 0;
      }
    }
    shifter_.Reset();
  }

  // Filter state survives Apply, so the curve can move while audio flows
  // without clicks; it is only cleared when the set of bands changes.
  void Apply(const Config& config) {
    uint32_t active = 0;
    for (uint32_t i = 0; i < config.band_count && i < kMaxBands; i++) {
      if (!config.bands[i].enabled) continue;
      coeffs_[active++] = CoefficientsFor(config.bands[i], sample_rate_);
    }
    if (active != band_count_) {
      band_count_ = active;
      for (auto& band : state_) {
        for (auto& ch : band) {
          ch[0] = 0;
          ch[1] = 0;
        }
      }
    }
    preamp_ = std::pow(10.0, config.preamp_db / 20);
    enabled_ = config.enabled;
    shifter_.Apply(config.pitch_semitones, config.formant_semitones);
  }

  bool enabled() const { return enabled_; }

  // Interleaved float frames, in place.
  void Process(float* samples, uint32_t frames, uint32_t stride) {
    if (!enabled_) return;
    if (shifter_.active()) {
      shifter_.Process(samples, frames, stride);
    }
    for (uint32_t f = 0; f < frames; f++) {
      float* frame = samples + size_t(f) * stride;
      for (uint32_t ch = 0; ch < channels_; ch++) {
        double x = frame[ch] * preamp_;
        for (uint32_t b = 0; b < band_count_; b++) {
          const Coefficients& c = coeffs_[b];
          double* s = state_[b][ch];
          const double y = c.b0 * x + s[0];
          s[0] = c.b1 * x - c.a1 * y + s[1];
          s[1] = c.b2 * x - c.a2 * y;
          // Silence would otherwise decay into denormals, which are slow
          // enough to glitch the whole audio engine.
          if (std::fabs(s[0]) < 1e-30) s[0] = 0;
          if (std::fabs(s[1]) < 1e-30) s[1] = 0;
          x = y;
        }
        frame[ch] = float(SoftClip(x));
      }
    }
  }

 private:
  double sample_rate_ = 48000;
  uint32_t channels_ = 0;
  uint32_t band_count_ = 0;
  double preamp_ = 1;
  bool enabled_ = false;
  Coefficients coeffs_[kMaxBands];
  double state_[kMaxBands][kMaxChannels][2] = {};
  VoiceShifter shifter_;
};

}  // namespace luma_apo
