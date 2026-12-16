// CoreText shaping + per-glyph coverage rasterization for the GPU canvas
// renderers' glyph atlas (CanvasTextRasterizer). Fonts match the CoreGraphics
// HDB1 replay: Helvetica Neue (Bold for weight >= 600) with CoreText's own
// fallback runs. Glyph ids are (font slot << 16) | CGGlyph; the slot table
// keeps PostScript names so a glyph can be re-created at any pixel size.
#include <moonbit.h>
#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CoreGraphics.h>
#include <CoreText/CoreText.h>
#include <math.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#define UIH_CT_MAX_FONTS 256

static CFStringRef uih_ct_names[UIH_CT_MAX_FONTS];
static int uih_ct_font_count = 0;
static uint8_t *uih_ct_mask = NULL;
static size_t uih_ct_mask_cap = 0;
static uint32_t *uih_ct_rgba = NULL;
static size_t uih_ct_rgba_cap = 0;

static int uih_ct_font_slot(CTFontRef font) {
  CFStringRef name = CTFontCopyPostScriptName(font);
  if (!name) return 0;
  for (int i = 0; i < uih_ct_font_count; i++) {
    if (CFEqual(uih_ct_names[i], name)) {
      CFRelease(name);
      return i;
    }
  }
  if (uih_ct_font_count >= UIH_CT_MAX_FONTS) {
    CFRelease(name);
    return 0;
  }
  uih_ct_names[uih_ct_font_count] = name;
  return uih_ct_font_count++;
}

static CTFontRef uih_ct_base_font(double size, int32_t weight) {
  const char *n = weight >= 600 ? "HelveticaNeue-Bold" : "HelveticaNeue";
  CFStringRef cfn = CFStringCreateWithCString(NULL, n, kCFStringEncodingUTF8);
  CTFontRef f = CTFontCreateWithName(cfn, size, NULL);
  CFRelease(cfn);
  return f;
}

// Shape UTF-8 text; writes up to cap glyphs (id, x, y in points, y down)
// and returns the glyph count.
MOONBIT_FFI_EXPORT int32_t uih_ct_shape(moonbit_bytes_t utf8, int32_t len,
                                        double size, int32_t weight,
                                        int32_t *ids, double *xs, double *ys,
                                        int32_t cap) {
  if (len <= 0 || cap <= 0) return 0;
  CFStringRef str = CFStringCreateWithBytes(NULL, (const UInt8 *)utf8, len,
                                            kCFStringEncodingUTF8, false);
  if (!str) return 0;
  CTFontRef font = uih_ct_base_font(size, weight);
  // Seed slot 0 with the regular face so "slot 0" is always valid.
  if (uih_ct_font_count == 0) {
    CTFontRef reg = uih_ct_base_font(size, 400);
    uih_ct_font_slot(reg);
    CFRelease(reg);
  }
  const void *keys[] = {kCTFontAttributeName};
  const void *vals[] = {font};
  CFDictionaryRef attrs = CFDictionaryCreate(NULL, keys, vals, 1,
                                             &kCFTypeDictionaryKeyCallBacks,
                                             &kCFTypeDictionaryValueCallBacks);
  CFAttributedStringRef as = CFAttributedStringCreate(NULL, str, attrs);
  CTLineRef line = CTLineCreateWithAttributedString(as);
  int32_t n = 0;
  if (line) {
    CFArrayRef runs = CTLineGetGlyphRuns(line);
    CFIndex run_count = runs ? CFArrayGetCount(runs) : 0;
    for (CFIndex r = 0; r < run_count && n < cap; r++) {
      CTRunRef run = (CTRunRef)CFArrayGetValueAtIndex(runs, r);
      CFDictionaryRef ra = CTRunGetAttributes(run);
      CTFontRef rf = ra ? (CTFontRef)CFDictionaryGetValue(ra, kCTFontAttributeName) : NULL;
      int slot = uih_ct_font_slot(rf ? rf : font);
      CFIndex gc = CTRunGetGlyphCount(run);
      if (gc <= 0) continue;
      CGGlyph *glyphs = (CGGlyph *)malloc(sizeof(CGGlyph) * (size_t)gc);
      CGPoint *pos = (CGPoint *)malloc(sizeof(CGPoint) * (size_t)gc);
      if (glyphs && pos) {
        CTRunGetGlyphs(run, CFRangeMake(0, 0), glyphs);
        CTRunGetPositions(run, CFRangeMake(0, 0), pos);
        for (CFIndex i = 0; i < gc && n < cap; i++) {
          ids[n] = (int32_t)(((uint32_t)slot << 16) | (uint32_t)glyphs[i]);
          xs[n] = pos[i].x;
          ys[n] = -pos[i].y;
          n++;
        }
      }
      free(glyphs);
      free(pos);
    }
    CFRelease(line);
  }
  CFRelease(as);
  CFRelease(attrs);
  CFRelease(font);
  CFRelease(str);
  return n;
}

// Rasterize one glyph at px_size pixels, shifted right by phase px, into the
// internal mask buffer. meta = {width, height, left, top}; returns the byte
// count (0 for an empty glyph, -1 for an unknown font slot).
//
// With smooth != 0 the glyph is drawn white on opaque black in an sRGB RGBA
// bitmap context and the red channel is the coverage: CoreGraphics applies
// font smoothing (the stem darkening macOS text gets in RGB contexts, which
// the CoreGraphics HDB1 replay shows) only there, never in an alpha-only
// context. smooth == 0 draws plain outline coverage into an A8 context.
MOONBIT_FFI_EXPORT int32_t uih_ct_glyph_raster(int32_t id, double px_size,
                                               double phase, int32_t smooth,
                                               int32_t *meta) {
  meta[0] = meta[1] = meta[2] = meta[3] = 0;
  uint32_t uid = (uint32_t)id;
  int slot = (int)(uid >> 16);
  CGGlyph g = (CGGlyph)(uid & 0xffffu);
  if (slot >= uih_ct_font_count || px_size <= 0.0) return -1;
  CTFontRef font = CTFontCreateWithName(uih_ct_names[slot], px_size, NULL);
  if (!font) return -1;
  CGRect bb = CTFontGetBoundingRectsForGlyphs(font, kCTFontOrientationHorizontal,
                                              &g, NULL, 1);
  if (bb.size.width <= 0.0 || bb.size.height <= 0.0) {
    CFRelease(font);
    return 0;
  }
  int left = (int)floor(bb.origin.x + phase) - 1;
  int right = (int)ceil(bb.origin.x + bb.size.width + phase) + 1;
  int bottom = (int)floor(bb.origin.y) - 1;
  int top = (int)ceil(bb.origin.y + bb.size.height) + 1;
  int w = right - left;
  int h = top - bottom;
  if (w <= 0 || h <= 0 || w > 4096 || h > 4096) {
    CFRelease(font);
    return 0;
  }
  size_t bytes = (size_t)w * (size_t)h;
  if (bytes > uih_ct_mask_cap) {
    uint8_t *nb = (uint8_t *)realloc(uih_ct_mask, bytes);
    if (!nb) {
      CFRelease(font);
      return -1;
    }
    uih_ct_mask = nb;
    uih_ct_mask_cap = bytes;
  }
  memset(uih_ct_mask, 0, bytes);
  CGContextRef ctx = NULL;
  if (smooth != 0) {
    if (bytes > uih_ct_rgba_cap) {
      uint32_t *nb = (uint32_t *)realloc(uih_ct_rgba, bytes * 4);
      if (!nb) {
        CFRelease(font);
        return -1;
      }
      uih_ct_rgba = nb;
      uih_ct_rgba_cap = bytes;
    }
    CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    ctx = CGBitmapContextCreate(uih_ct_rgba, (size_t)w, (size_t)h, 8, (size_t)w * 4, cs,
                                kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    if (ctx) {
      CGContextSetRGBFillColor(ctx, 0.0, 0.0, 0.0, 1.0);
      CGContextFillRect(ctx, CGRectMake(0.0, 0.0, (CGFloat)w, (CGFloat)h));
      CGContextSetRGBFillColor(ctx, 1.0, 1.0, 1.0, 1.0);
    }
  } else {
    ctx = CGBitmapContextCreate(uih_ct_mask, (size_t)w, (size_t)h, 8, (size_t)w, NULL,
                                kCGImageAlphaOnly);
  }
  if (!ctx) {
    CFRelease(font);
    return -1;
  }
  CGContextSetAllowsAntialiasing(ctx, true);
  CGContextSetShouldAntialias(ctx, true);
  CGContextSetAllowsFontSmoothing(ctx, smooth != 0);
  CGContextSetShouldSmoothFonts(ctx, smooth != 0);
  CGContextSetAllowsFontSubpixelPositioning(ctx, true);
  CGContextSetShouldSubpixelPositionFonts(ctx, true);
  CGContextSetAllowsFontSubpixelQuantization(ctx, false);
  CGContextSetShouldSubpixelQuantizeFonts(ctx, false);
  CGPoint p = CGPointMake(phase - (double)left, -(double)bottom);
  CTFontDrawGlyphs(font, &g, &p, 1, ctx);
  CGContextRelease(ctx);
  if (smooth != 0) {
    // Big-endian RGBA words: the first byte of each pixel is red.
    const uint8_t *src = (const uint8_t *)uih_ct_rgba;
    for (size_t i = 0; i < bytes; i++) uih_ct_mask[i] = src[i * 4];
  }
  CFRelease(font);
  meta[0] = w;
  meta[1] = h;
  meta[2] = left;
  meta[3] = top;
  return (int32_t)bytes;
}

MOONBIT_FFI_EXPORT void uih_ct_glyph_copy(uint8_t *out, int32_t n) {
  if (n > 0 && uih_ct_mask && (size_t)n <= uih_ct_mask_cap) {
    memcpy(out, uih_ct_mask, (size_t)n);
  }
}