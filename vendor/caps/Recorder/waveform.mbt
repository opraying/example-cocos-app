///|
/// Pure-MoonBit 32-bit IEEE-float WAV header builder and audio waveform peak
/// summaries (`min` / `max` / `rms` buckets) for recorder UIs
/// (`supported_targets = "native+js"`, 0 C stubs).

///|
/// Min / max / RMS summary of one waveform bucket, normalized to `[-1.0, 1.0]`
/// for PCM16 input.
#derive(Eq, Debug)
pub(all) struct WaveformBucket {
  min : Double
  max : Double
  rms : Double
}

///|
fn push_u16_le_i64(out : Array[Byte], v : Int64) -> Unit {
  out.push((v & 0xFFL).to_int().to_byte())
  out.push(((v >> 8) & 0xFFL).to_int().to_byte())
}

///|
fn push_u32_le_i64(out : Array[Byte], v : Int64) -> Unit {
  out.push((v & 0xFFL).to_int().to_byte())
  out.push(((v >> 8) & 0xFFL).to_int().to_byte())
  out.push(((v >> 16) & 0xFFL).to_int().to_byte())
  out.push(((v >> 24) & 0xFFL).to_int().to_byte())
}

///|
fn clamp_u32_i64(v : Int64) -> Int64 {
  if v < 0L {
    0L
  } else if v > 0xFFFFFFFFL {
    0xFFFFFFFFL
  } else {
    v
  }
}

///|
/// Builds a 44-byte RIFF/WAVE header for 32-bit IEEE-float PCM
/// (`WAVE_FORMAT_IEEE_FLOAT` = `3`, 32 bits per sample).
///
/// `sample_count` is the number of sample *frames* (samples per channel); the
/// `data` chunk size is `sample_count * channels * 4`. Negative counts clamp to
/// `0`, `sample_rate` / `channels` clamp to a minimum of `1`, and 32-bit chunk
/// sizes saturate at `0xFFFFFFFF`. All multi-byte fields are little-endian.
pub fn build_wav_float32_header(
  sample_rate : Int32,
  channels : Int32,
  sample_count : Int32,
) -> Bytes {
  let sr = (if sample_rate < 1 { 1 } else { sample_rate }).to_int64()
  let ch = (if channels < 1 { 1 } else { channels }).to_int64()
  let frames = (if sample_count < 0 { 0 } else { sample_count }).to_int64()
  let block_align = ch * 4L
  let data_bytes = clamp_u32_i64(frames * block_align)
  let riff_size = clamp_u32_i64(36L + data_bytes)
  let out : Array[Byte] = []
  out.push(b'R')
  out.push(b'I')
  out.push(b'F')
  out.push(b'F')
  push_u32_le_i64(out, riff_size)
  out.push(b'W')
  out.push(b'A')
  out.push(b'V')
  out.push(b'E')
  out.push(b'f')
  out.push(b'm')
  out.push(b't')
  out.push(b' ')
  push_u32_le_i64(out, 16L)
  push_u16_le_i64(out, 3L)
  push_u16_le_i64(out, ch)
  push_u32_le_i64(out, sr)
  push_u32_le_i64(out, clamp_u32_i64(sr * block_align))
  push_u16_le_i64(out, block_align & 0xFFFFL)
  push_u16_le_i64(out, 32L)
  out.push(b'd')
  out.push(b'a')
  out.push(b't')
  out.push(b'a')
  push_u32_le_i64(out, data_bytes)
  Bytes::from_array(out)
}

///|
fn zero_bucket() -> WaveformBucket {
  { min: 0.0, max: 0.0, rms: 0.0, }
}

///|
fn finite_or_zero(v : Double) -> Double {
  if v.is_nan() || v.is_inf() {
    0.0
  } else {
    v
  }
}

///|
/// Splits `n` mono values (read through `get`) into `bucket_count` buckets.
fn summarize_buckets(
  n : Int32,
  bucket_count : Int32,
  get : (Int32) -> Double,
) -> Array[WaveformBucket] {
  let out : Array[WaveformBucket] = []
  if bucket_count <= 0 {
    return out
  }
  if n <= 0 {
    for _ in 0..<bucket_count {
      out.push(zero_bucket())
    }
    return out
  }
  let n64 = n.to_int64()
  let b64 = bucket_count.to_int64()
  for i in 0..<bucket_count {
    let start = (i.to_int64() * n64 / b64).to_int()
    let mut end = ((i.to_int64() + 1L) * n64 / b64).to_int()
    if end <= start {
      end = start + 1
    }
    if end > n {
      end = n
    }
    let mut lo = get(start)
    let mut hi = lo
    let mut sum_sq = 0.0
    for k in start..<end {
      let v = get(k)
      if v < lo {
        lo = v
      }
      if v > hi {
        hi = v
      }
      sum_sq += v * v
    }
    let count = (end - start).to_double()
    out.push({ min: lo, max: hi, rms: (sum_sq / count).sqrt(), })
  }
  out
}

///|
fn read_pcm16_le(data : Bytes, offset : Int32) -> Int32 {
  let lo = data[offset].to_int()
  let hi = data[offset + 1].to_int()
  let u = lo | (hi << 8)
  if u >= 32768 {
    u - 65536
  } else {
    u
  }
}

///|
/// Summarizes little-endian interleaved signed 16-bit PCM into `bucket_count`
/// buckets of normalized (`/ 32768.0`) min / max / RMS values.
///
/// Channels are averaged into a mono signal first. Trailing partial frames are
/// ignored. `bucket_count <= 0` returns an empty array; empty input returns
/// `bucket_count` zeroed buckets. `channels < 1` is treated as `1`.
pub fn compute_waveform_peaks_pcm16(
  pcm_le_bytes : Bytes,
  channels : Int32,
  bucket_count : Int32,
) -> Array[WaveformBucket] {
  let ch = if channels < 1 { 1 } else { channels }
  let frames = pcm_le_bytes.length() / (2 * ch)
  summarize_buckets(frames, bucket_count, fn(frame) {
    let mut acc = 0
    for c in 0..<ch {
      acc += read_pcm16_le(pcm_le_bytes, (frame * ch + c) * 2)
    }
    acc.to_double() / ch.to_double() / 32768.0
  })
}

///|
/// Summarizes mono floating-point samples into `bucket_count` min / max / RMS
/// buckets. Non-finite samples are treated as `0.0`. `bucket_count <= 0`
/// returns an empty array; empty input returns `bucket_count` zeroed buckets.
pub fn compute_waveform_peaks_f32(
  samples : Array[Double],
  bucket_count : Int32,
) -> Array[WaveformBucket] {
  summarize_buckets(samples.length(), bucket_count, fn(i) {
    finite_or_zero(samples[i])
  })
}
