///|
pub fn draw_batch_is_hdb1(bytes : Bytes) -> Bool {
  bytes.length() >= 8 &&
  bytes[0] == DRAW_BATCH_MAGIC_0 &&
  bytes[1] == DRAW_BATCH_MAGIC_1 &&
  bytes[2] == DRAW_BATCH_MAGIC_2 &&
  bytes[3] == DRAW_BATCH_MAGIC_3
}

///|
/// Return `true` iff `bytes` is a valid `"HDB1"` stream with zero draw commands.
pub fn draw_batch_is_empty(bytes : Bytes) -> Bool {
  draw_batch_is_hdb1(bytes) &&
  bytes.length() == 8 &&
  hdb_rd_u32_le(bytes, 4) == 0U
}

///|
/// Return `true` iff `bytes` is a valid `"HDB1"` stream containing zero
/// visual drawing ops (only state/clip ops or 0 ops).
pub fn draw_batch_is_visually_empty(bytes : Bytes) -> Bool {
  if !draw_batch_is_hdb1(bytes) {
    return false
  }
  let count_u = hdb_rd_u32_le(bytes, 4)
  if count_u > 1000000U {
    return false
  }
  if count_u == 0U {
    return bytes.length() == 8
  }
  let count = count_u.reinterpret_as_int()
  let n = bytes.length()
  let mut pos = 8
  for _ in 0..<count {
    if pos >= n {
      return false
    }
    let op = bytes[pos]
    pos += 1
    if op == DRAW_BATCH_OP_SAVE || op == DRAW_BATCH_OP_RESTORE {
      continue
    } else if op == DRAW_BATCH_OP_ROTATE || op == DRAW_BATCH_OP_SET_ALPHA {
      if pos + 4 > n {
        return false
      }
      pos += 4
    } else if op == DRAW_BATCH_OP_TRANSLATE || op == DRAW_BATCH_OP_SCALE {
      if pos + 8 > n {
        return false
      }
      pos += 8
    } else if op == DRAW_BATCH_OP_CLIP_RECT {
      if pos + 16 > n {
        return false
      }
      pos += 16
    } else if op == DRAW_BATCH_OP_CLIP_ROUND_RECT {
      if pos + 24 > n {
        return false
      }
      pos += 24
    } else {
      return false
    }
  }
  pos == n
}

///|
pub fn draw_batch_decode(bytes : Bytes) -> Array[DrawBatchCmd]? {
  if !draw_batch_is_hdb1(bytes) {
    return None
  }
  let count_u = hdb_rd_u32_le(bytes, 4)
  if count_u > 1000000U {
    return None
  }
  let count = count_u.reinterpret_as_int()
  let out : Array[DrawBatchCmd] = Array(capacity=count)
  let n = bytes.length()
  let mut pos = 8
  for _ in 0..<count {
    if pos >= n {
      return None
    }
    let op = bytes[pos]
    pos += 1
    if op == DRAW_BATCH_OP_SAVE {
      out.push(Save)
    } else if op == DRAW_BATCH_OP_RESTORE {
      out.push(Restore)
    } else if op == DRAW_BATCH_OP_TRANSLATE {
      if pos + 8 > n {
        return None
      }
      out.push(
        Translate(hdb_rd_f32_le(bytes, pos), hdb_rd_f32_le(bytes, pos + 4)),
      )
      pos += 8
    } else if op == DRAW_BATCH_OP_SCALE {
      if pos + 8 > n {
        return None
      }
      out.push(Scale(hdb_rd_f32_le(bytes, pos), hdb_rd_f32_le(bytes, pos + 4)))
      pos += 8
    } else if op == DRAW_BATCH_OP_ROTATE {
      if pos + 4 > n {
        return None
      }
      out.push(Rotate(hdb_rd_f32_le(bytes, pos)))
      pos += 4
    } else if op == DRAW_BATCH_OP_SET_ALPHA {
      if pos + 4 > n {
        return None
      }
      out.push(SetAlpha(hdb_rd_f32_le(bytes, pos)))
      pos += 4
    } else if op == DRAW_BATCH_OP_CLIP_RECT {
      if pos + 16 > n {
        return None
      }
      out.push(
        ClipRect(
          hdb_rd_f32_le(bytes, pos),
          hdb_rd_f32_le(bytes, pos + 4),
          hdb_rd_f32_le(bytes, pos + 8),
          hdb_rd_f32_le(bytes, pos + 12),
        ),
      )
      pos += 16
    } else if op == DRAW_BATCH_OP_CLIP_ROUND_RECT {
      if pos + 24 > n {
        return None
      }
      out.push(
        ClipRoundRect(
          hdb_rd_f32_le(bytes, pos),
          hdb_rd_f32_le(bytes, pos + 4),
          hdb_rd_f32_le(bytes, pos + 8),
          hdb_rd_f32_le(bytes, pos + 12),
          hdb_rd_f32_le(bytes, pos + 16),
          hdb_rd_f32_le(bytes, pos + 20),
        ),
      )
      pos += 24
    } else if op == DRAW_BATCH_OP_CLEAR_RECT {
      if pos + 16 > n {
        return None
      }
      out.push(
        ClearRect(
          hdb_rd_f32_le(bytes, pos),
          hdb_rd_f32_le(bytes, pos + 4),
          hdb_rd_f32_le(bytes, pos + 8),
          hdb_rd_f32_le(bytes, pos + 12),
        ),
      )
      pos += 16
    } else if op == DRAW_BATCH_OP_FILL_RECT {
      if pos + 32 > n {
        return None
      }
      out.push(
        FillRect(
          hdb_rd_f32_le(bytes, pos),
          hdb_rd_f32_le(bytes, pos + 4),
          hdb_rd_f32_le(bytes, pos + 8),
          hdb_rd_f32_le(bytes, pos + 12),
          hdb_rd_f32_le(bytes, pos + 16),
          hdb_rd_f32_le(bytes, pos + 20),
          hdb_rd_f32_le(bytes, pos + 24),
          hdb_rd_f32_le(bytes, pos + 28),
        ),
      )
      pos += 32
    } else if op == DRAW_BATCH_OP_STROKE_RECT {
      if pos + 36 > n {
        return None
      }
      out.push(
        StrokeRect(
          hdb_rd_f32_le(bytes, pos),
          hdb_rd_f32_le(bytes, pos + 4),
          hdb_rd_f32_le(bytes, pos + 8),
          hdb_rd_f32_le(bytes, pos + 12),
          hdb_rd_f32_le(bytes, pos + 16),
          hdb_rd_f32_le(bytes, pos + 20),
          hdb_rd_f32_le(bytes, pos + 24),
          hdb_rd_f32_le(bytes, pos + 28),
          hdb_rd_f32_le(bytes, pos + 32),
        ),
      )
      pos += 36
    } else if op == DRAW_BATCH_OP_FILL_ROUND_RECT {
      if pos + 40 > n {
        return None
      }
      out.push(
        FillRoundRect(
          hdb_rd_f32_le(bytes, pos),
          hdb_rd_f32_le(bytes, pos + 4),
          hdb_rd_f32_le(bytes, pos + 8),
          hdb_rd_f32_le(bytes, pos + 12),
          hdb_rd_f32_le(bytes, pos + 16),
          hdb_rd_f32_le(bytes, pos + 20),
          hdb_rd_f32_le(bytes, pos + 24),
          hdb_rd_f32_le(bytes, pos + 28),
          hdb_rd_f32_le(bytes, pos + 32),
          hdb_rd_f32_le(bytes, pos + 36),
        ),
      )
      pos += 40
    } else if op == DRAW_BATCH_OP_STROKE_ROUND_RECT {
      if pos + 44 > n {
        return None
      }
      out.push(
        StrokeRoundRect(
          hdb_rd_f32_le(bytes, pos),
          hdb_rd_f32_le(bytes, pos + 4),
          hdb_rd_f32_le(bytes, pos + 8),
          hdb_rd_f32_le(bytes, pos + 12),
          hdb_rd_f32_le(bytes, pos + 16),
          hdb_rd_f32_le(bytes, pos + 20),
          hdb_rd_f32_le(bytes, pos + 24),
          hdb_rd_f32_le(bytes, pos + 28),
          hdb_rd_f32_le(bytes, pos + 32),
          hdb_rd_f32_le(bytes, pos + 36),
          hdb_rd_f32_le(bytes, pos + 40),
        ),
      )
      pos += 44
    } else if op == DRAW_BATCH_OP_DRAW_LINE {
      if pos + 36 > n {
        return None
      }
      out.push(
        DrawLine(
          hdb_rd_f32_le(bytes, pos),
          hdb_rd_f32_le(bytes, pos + 4),
          hdb_rd_f32_le(bytes, pos + 8),
          hdb_rd_f32_le(bytes, pos + 12),
          hdb_rd_f32_le(bytes, pos + 16),
          hdb_rd_f32_le(bytes, pos + 20),
          hdb_rd_f32_le(bytes, pos + 24),
          hdb_rd_f32_le(bytes, pos + 28),
          hdb_rd_f32_le(bytes, pos + 32),
        ),
      )
      pos += 36
    } else if op == DRAW_BATCH_OP_FILL_CIRCLE {
      if pos + 28 > n {
        return None
      }
      out.push(
        FillCircle(
          hdb_rd_f32_le(bytes, pos),
          hdb_rd_f32_le(bytes, pos + 4),
          hdb_rd_f32_le(bytes, pos + 8),
          hdb_rd_f32_le(bytes, pos + 12),
          hdb_rd_f32_le(bytes, pos + 16),
          hdb_rd_f32_le(bytes, pos + 20),
          hdb_rd_f32_le(bytes, pos + 24),
        ),
      )
      pos += 28
    } else if op == DRAW_BATCH_OP_STROKE_CIRCLE {
      if pos + 32 > n {
        return None
      }
      out.push(
        StrokeCircle(
          hdb_rd_f32_le(bytes, pos),
          hdb_rd_f32_le(bytes, pos + 4),
          hdb_rd_f32_le(bytes, pos + 8),
          hdb_rd_f32_le(bytes, pos + 12),
          hdb_rd_f32_le(bytes, pos + 16),
          hdb_rd_f32_le(bytes, pos + 20),
          hdb_rd_f32_le(bytes, pos + 24),
          hdb_rd_f32_le(bytes, pos + 28),
        ),
      )
      pos += 32
    } else if op == DRAW_BATCH_OP_DRAW_ARC {
      if pos + 41 > n {
        return None
      }
      let flags = bytes[pos + 40].to_int()
      out.push(
        DrawArc(
          hdb_rd_f32_le(bytes, pos),
          hdb_rd_f32_le(bytes, pos + 4),
          hdb_rd_f32_le(bytes, pos + 8),
          hdb_rd_f32_le(bytes, pos + 12),
          hdb_rd_f32_le(bytes, pos + 16),
          hdb_rd_f32_le(bytes, pos + 20),
          hdb_rd_f32_le(bytes, pos + 24),
          hdb_rd_f32_le(bytes, pos + 28),
          hdb_rd_f32_le(bytes, pos + 32),
          hdb_rd_f32_le(bytes, pos + 36),
          (flags & 1) != 0,
          (flags & 2) != 0,
        ),
      )
      pos += 41
    } else if op == DRAW_BATCH_OP_DRAW_TEXT {
      if pos + 35 > n {
        return None
      }
      let x = hdb_rd_f32_le(bytes, pos)
      let y = hdb_rd_f32_le(bytes, pos + 4)
      let font_size = hdb_rd_f32_le(bytes, pos + 8)
      let r = hdb_rd_f32_le(bytes, pos + 12)
      let g = hdb_rd_f32_le(bytes, pos + 16)
      let b = hdb_rd_f32_le(bytes, pos + 20)
      let a = hdb_rd_f32_le(bytes, pos + 24)
      let weight = hdb_rd_u16_le(bytes, pos + 28)
      let align = text_align_of_code(bytes[pos + 30].to_int())
      let utf8_len_u = hdb_rd_u32_le(bytes, pos + 31)
      pos += 35
      let utf8_len_64 = utf8_len_u.to_int64()
      if utf8_len_64 < 0L || pos.to_int64() + utf8_len_64 > n.to_int64() {
        return None
      }
      let utf8_len = utf8_len_u.reinterpret_as_int()
      let text = match hdb_decode_utf8(bytes, pos, utf8_len) {
        Some(s) => s
        None => return None
      }
      pos += utf8_len
      out.push(DrawText(text, x, y, font_size, weight, align, r, g, b, a))
    } else if op == DRAW_BATCH_OP_DRAW_BITMAP_RGBA {
      if pos + 33 > n {
        return None
      }
      let dx = hdb_rd_f32_le(bytes, pos)
      let dy = hdb_rd_f32_le(bytes, pos + 4)
      let dw = hdb_rd_f32_le(bytes, pos + 8)
      let dh = hdb_rd_f32_le(bytes, pos + 12)
      let alpha = hdb_rd_f32_le(bytes, pos + 16)
      let img_w = hdb_rd_u32_le(bytes, pos + 20).reinterpret_as_int()
      let img_h = hdb_rd_u32_le(bytes, pos + 24).reinterpret_as_int()
      let premul = (bytes[pos + 28].to_int() & 1) != 0
      let byte_len_u = hdb_rd_u32_le(bytes, pos + 29)
      pos += 33
      let byte_len_64 = byte_len_u.to_int64()
      if img_w <= 0 ||
        img_h <= 0 ||
        byte_len_64 > 2147483647L ||
        byte_len_64 / 4L / img_w.to_int64() < img_h.to_int64() ||
        pos.to_int64() + byte_len_64 > n.to_int64() {
        return None
      }
      let byte_len = byte_len_u.reinterpret_as_int()
      let pix = Bytes::makei(byte_len, fn(idx) { bytes[pos + idx] })
      pos += byte_len
      out.push(DrawBitmapRgba(dx, dy, dw, dh, img_w, img_h, pix, alpha, premul))
    } else if op == DRAW_BATCH_OP_FILL_PATH {
      guard hdb_decode_fill_path(bytes, pos) is Some((cmd, next)) else {
        return None
      }
      out.push(cmd)
      pos = next
    } else if op == DRAW_BATCH_OP_STROKE_PATH {
      guard hdb_decode_stroke_path(bytes, pos) is Some((cmd, next)) else {
        return None
      }
      out.push(cmd)
      pos = next
    } else if op == DRAW_BATCH_OP_FILL_BAND {
      guard hdb_decode_fill_band(bytes, pos) is Some((cmd, next)) else {
        return None
      }
      out.push(cmd)
      pos = next
    } else {
      return None
    }
  }
  if pos != n {
    return None
  }
  Some(out)
}
