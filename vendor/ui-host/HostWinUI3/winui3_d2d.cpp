/* WinUI 3 GPU canvas backend: Direct3D 11 + DXGI composition swap chain
 * bound to a Microsoft.UI.Xaml.Controls.SwapChainPanel (ISwapChainPanelNative),
 * drawn with a Direct2D 1.1 device context and DirectWrite text.
 *
 * One D3D11 device / D2D device context / DWrite factory is shared by every
 * panel on the (single) UI thread. A panel owns a flip-model swap chain sized
 * in physical pixels with an inverse-DPI matrix transform, so 1 swap chain
 * pixel = 1 physical pixel and the D2D context draws in DIPs (dpi = 96 *
 * scale). The MoonBit side (winui3_d2d.mbt) decodes "HDB1" batches, folds
 * save/restore, alpha and transforms into a flat op list (winui3_d2d_plan.mbt)
 * and replays it here between begin/end.
 *
 * The same swap chain is what a future WebGPU (wgpu / Dawn D3D12) backend
 * would present into through the SwapChainPanel.
 *
 * C++ (not C): d2d1_1.h / dwrite.h only declare COM interfaces for C++.
 * Exports are extern "C"; no exceptions, RTTI or C++ runtime objects. */
#include <moonbit.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#ifdef _WIN32
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#include <d3d11.h>
#include <dxgi1_3.h>
#include <d2d1_1.h>
#include <dwrite.h>
#include <dwrite_2.h>
#include <math.h>
#include <new>
#ifdef _MSC_VER
#pragma comment(lib, "d3d11.lib")
#pragma comment(lib, "dxgi.lib")
#pragma comment(lib, "d2d1.lib")
#pragma comment(lib, "dwrite.lib")
#endif

/* Microsoft.UI.Xaml.Media.DXInterop ISwapChainPanelNative (WinUI 3) and the
 * UWP Windows.UI.Xaml one, tried in that order. */
static const GUID kIidSwapChainPanelNativeWinUI = {
    0x63aad0b8, 0x7c24, 0x40ff, {0x85, 0xa8, 0x64, 0x0d, 0x94, 0x4c, 0xc3, 0x25}};
static const GUID kIidSwapChainPanelNativeUwp = {
    0xf92f19d2, 0x3ade, 0x45a6, {0xa2, 0x0c, 0xf6, 0xf1, 0xea, 0x90, 0x55, 0x4b}};

struct UinSwapChainPanelNative : public IUnknown {
  virtual HRESULT STDMETHODCALLTYPE SetSwapChain(IDXGISwapChain *swapChain) = 0;
};

template <class T> static void uin_release(T *&p) {
  if (p) {
    p->Release();
    p = NULL;
  }
}

/* ISwapChainPanelNative proxy handed to WebGPU (wgpu-native D3D12): forwards
 * SetSwapChain to the real panel after giving wgpu's swap chain the same
 * inverse-DPI matrix transform as the Direct2D one, so one swap chain pixel
 * is one physical pixel at any XAML rasterization scale. */
struct UinPanelProxy : public UinSwapChainPanelNative {
  LONG refs;
  UinSwapChainPanelNative *real;
  IDXGISwapChain *sc;
  float inv;

  void apply(void) {
    if (!sc) return;
    IDXGISwapChain2 *sc2 = NULL;
    if (SUCCEEDED(sc->QueryInterface(__uuidof(IDXGISwapChain2), (void **)&sc2)) && sc2) {
      DXGI_MATRIX_3X2_F m;
      m._11 = inv;
      m._12 = 0.0f;
      m._21 = 0.0f;
      m._22 = inv;
      m._31 = 0.0f;
      m._32 = 0.0f;
      sc2->SetMatrixTransform(&m);
      sc2->Release();
    }
  }
  HRESULT STDMETHODCALLTYPE QueryInterface(REFIID riid, void **out) override {
    if (!out) return E_POINTER;
    if (IsEqualGUID(riid, __uuidof(IUnknown)) ||
        IsEqualGUID(riid, kIidSwapChainPanelNativeWinUI) ||
        IsEqualGUID(riid, kIidSwapChainPanelNativeUwp)) {
      *out = static_cast<UinSwapChainPanelNative *>(this);
      AddRef();
      return S_OK;
    }
    *out = NULL;
    return E_NOINTERFACE;
  }
  ULONG STDMETHODCALLTYPE AddRef(void) override { return (ULONG)InterlockedIncrement(&refs); }
  ULONG STDMETHODCALLTYPE Release(void) override {
    LONG n = InterlockedDecrement(&refs);
    if (n == 0) {
      if (sc) sc->Release();
      if (real) real->Release();
      this->~UinPanelProxy();
      free(this);
    }
    return (ULONG)n;
  }
  HRESULT STDMETHODCALLTYPE SetSwapChain(IDXGISwapChain *swap_chain) override {
    if (swap_chain) swap_chain->AddRef();
    if (sc) sc->Release();
    sc = swap_chain;
    apply();
    return real->SetSwapChain(swap_chain);
  }
};

static double uin_qpc_ms(void) {
  static LARGE_INTEGER freq = {0};
  LARGE_INTEGER now;
  if (freq.QuadPart == 0) QueryPerformanceFrequency(&freq);
  QueryPerformanceCounter(&now);
  return (double)now.QuadPart * 1000.0 / (double)freq.QuadPart;
}

#define UIN_FMT_CACHE 48
#define UIN_MAX_GEOMS 64

typedef struct {
  float size;
  int32_t weight;
  IDWriteTextFormat *fmt;
} UinFmtEntry;

static struct {
  ID3D11Device *d3d;
  ID3D11DeviceContext *d3dctx;
  IDXGIFactory2 *dxgi;
  ID2D1Factory1 *d2df;
  ID2D1Device *d2dd;
  ID2D1DeviceContext *ctx;
  IDWriteFactory *dw;
  ID2D1SolidColorBrush *brush;
  int32_t generation;
  int32_t warp;
  HRESULT init_hr;
  int32_t tried;
  wchar_t adapter[128];
  UinFmtEntry fmts[UIN_FMT_CACHE];
  int32_t nfmts;
  ID2D1Geometry *geoms[UIN_MAX_GEOMS]; /* layer masks alive until EndDraw */
  int32_t ngeoms;
} G;

typedef struct {
  UinSwapChainPanelNative *native;
  IDXGISwapChain1 *sc;
  ID2D1Bitmap1 *target;
  int32_t pw, ph;
  double scale;
  DXGI_FORMAT fmt;
  int32_t gen;
  int32_t layers;
  int32_t drawing;
  double t0;
  int64_t presents;
  double last_ms;
  double total_ms;
  HRESULT last_hr;
  UinPanelProxy *proxy;
  /* Frame clear colour, premultiplied. WinUI 3 composites a SwapChainPanel
   * opaquely (its transparent pixels show black, not the XAML behind it),
   * so the host clears with the colour the canvas sits on. */
  D2D1_COLOR_F backdrop;
} UinPanel;

static UinPanel *g_cur = NULL;

static void uin_clear_fmts(void) {
  for (int32_t i = 0; i < G.nfmts; i++) uin_release(G.fmts[i].fmt);
  G.nfmts = 0;
}

static void uin_release_geoms(void) {
  for (int32_t i = 0; i < G.ngeoms; i++) uin_release(G.geoms[i]);
  G.ngeoms = 0;
}

static void uin_device_release(void) {
  uin_release_geoms();
  uin_clear_fmts();
  uin_release(G.brush);
  uin_release(G.ctx);
  uin_release(G.d2dd);
  uin_release(G.d2df);
  uin_release(G.dxgi);
  uin_release(G.d3dctx);
  uin_release(G.d3d);
  uin_release(G.dw);
  G.generation++;
  G.tried = 0;
}

static HRESULT uin_device_init(void) {
  if (G.ctx) return S_OK;
  if (G.tried) return G.init_hr;
  G.tried = 1;
  D3D_FEATURE_LEVEL levels[] = {D3D_FEATURE_LEVEL_11_1, D3D_FEATURE_LEVEL_11_0,
                                D3D_FEATURE_LEVEL_10_1, D3D_FEATURE_LEVEL_10_0,
                                D3D_FEATURE_LEVEL_9_3};
  UINT flags = D3D11_CREATE_DEVICE_BGRA_SUPPORT;
  HRESULT hr = D3D11CreateDevice(NULL, D3D_DRIVER_TYPE_HARDWARE, NULL, flags, levels,
                                 ARRAYSIZE(levels), D3D11_SDK_VERSION, &G.d3d, NULL,
                                 &G.d3dctx);
  if (hr == E_INVALIDARG) {
    /* Pre-11.1 runtimes reject D3D_FEATURE_LEVEL_11_1. */
    hr = D3D11CreateDevice(NULL, D3D_DRIVER_TYPE_HARDWARE, NULL, flags, levels + 1,
                           ARRAYSIZE(levels) - 1, D3D11_SDK_VERSION, &G.d3d, NULL,
                           &G.d3dctx);
  }
  G.warp = 0;
  if (FAILED(hr)) {
    hr = D3D11CreateDevice(NULL, D3D_DRIVER_TYPE_WARP, NULL, flags, levels + 1,
                           ARRAYSIZE(levels) - 1, D3D11_SDK_VERSION, &G.d3d, NULL,
                           &G.d3dctx);
    G.warp = 1;
  }
  IDXGIDevice *dxdev = NULL;
  IDXGIAdapter *adapter = NULL;
  if (SUCCEEDED(hr)) hr = G.d3d->QueryInterface(__uuidof(IDXGIDevice), (void **)&dxdev);
  if (SUCCEEDED(hr)) hr = dxdev->GetAdapter(&adapter);
  if (SUCCEEDED(hr)) {
    DXGI_ADAPTER_DESC desc;
    if (SUCCEEDED(adapter->GetDesc(&desc))) {
      memcpy(G.adapter, desc.Description, sizeof(G.adapter));
      G.adapter[127] = 0;
    }
    hr = adapter->GetParent(__uuidof(IDXGIFactory2), (void **)&G.dxgi);
  }
  if (SUCCEEDED(hr)) {
    D2D1_FACTORY_OPTIONS opts;
    opts.debugLevel = D2D1_DEBUG_LEVEL_NONE;
    hr = D2D1CreateFactory(D2D1_FACTORY_TYPE_SINGLE_THREADED, __uuidof(ID2D1Factory1), &opts,
                           (void **)&G.d2df);
  }
  if (SUCCEEDED(hr)) hr = G.d2df->CreateDevice(dxdev, &G.d2dd);
  if (SUCCEEDED(hr)) hr = G.d2dd->CreateDeviceContext(D2D1_DEVICE_CONTEXT_OPTIONS_NONE, &G.ctx);
  if (SUCCEEDED(hr)) {
    G.ctx->SetTextAntialiasMode(D2D1_TEXT_ANTIALIAS_MODE_GRAYSCALE);
    D2D1_COLOR_F black = {0.0f, 0.0f, 0.0f, 1.0f};
    hr = G.ctx->CreateSolidColorBrush(black, &G.brush);
  }
  if (SUCCEEDED(hr)) {
    hr = DWriteCreateFactory(DWRITE_FACTORY_TYPE_SHARED, __uuidof(IDWriteFactory),
                             (IUnknown **)&G.dw);
  }
  uin_release(adapter);
  uin_release(dxdev);
  G.init_hr = hr;
  if (FAILED(hr)) {
    int32_t gen = G.generation;
    uin_device_release();
    G.generation = gen;
    G.tried = 1;
    G.init_hr = hr;
  }
  return hr;
}

static int uin_device_lost(HRESULT hr) {
  return hr == D2DERR_RECREATE_TARGET || hr == DXGI_ERROR_DEVICE_REMOVED ||
         hr == DXGI_ERROR_DEVICE_RESET;
}

static void uin_panel_drop_chain(UinPanel *p) {
  uin_release(p->target);
  if (p->sc && p->native) p->native->SetSwapChain(NULL);
  uin_release(p->sc);
  p->pw = 0;
  p->ph = 0;
}

static HRESULT uin_panel_make_target(UinPanel *p) {
  uin_release(p->target);
  IDXGISurface *surf = NULL;
  HRESULT hr = p->sc->GetBuffer(0, __uuidof(IDXGISurface), (void **)&surf);
  if (SUCCEEDED(hr)) {
    D2D1_BITMAP_PROPERTIES1 props;
    memset(&props, 0, sizeof(props));
    props.pixelFormat.format = p->fmt;
    props.pixelFormat.alphaMode = D2D1_ALPHA_MODE_PREMULTIPLIED;
    props.dpiX = (FLOAT)(96.0 * p->scale);
    props.dpiY = (FLOAT)(96.0 * p->scale);
    props.bitmapOptions = D2D1_BITMAP_OPTIONS_TARGET | D2D1_BITMAP_OPTIONS_CANNOT_DRAW;
    hr = G.ctx->CreateBitmapFromDxgiSurface(surf, &props, &p->target);
  }
  uin_release(surf);
  return hr;
}

static HRESULT uin_panel_set_matrix(UinPanel *p) {
  IDXGISwapChain2 *sc2 = NULL;
  HRESULT hr = p->sc->QueryInterface(__uuidof(IDXGISwapChain2), (void **)&sc2);
  if (SUCCEEDED(hr)) {
    DXGI_MATRIX_3X2_F m;
    float inv = (float)(1.0 / (p->scale > 0.0 ? p->scale : 1.0));
    m._11 = inv;
    m._12 = 0.0f;
    m._21 = 0.0f;
    m._22 = inv;
    m._31 = 0.0f;
    m._32 = 0.0f;
    hr = sc2->SetMatrixTransform(&m);
  }
  uin_release(sc2);
  return hr;
}

extern "C" {

MOONBIT_FFI_EXPORT int32_t uin_winui3_d2d_device_ok(void) {
  return SUCCEEDED(uin_device_init()) ? 1 : 0;
}

MOONBIT_FFI_EXPORT int32_t uin_winui3_d2d_device_hr(void) { return (int32_t)G.init_hr; }

MOONBIT_FFI_EXPORT int32_t uin_winui3_d2d_is_warp(void) { return G.warp; }

MOONBIT_FFI_EXPORT moonbit_string_t uin_winui3_d2d_adapter_name(void) {
  int32_t n = 0;
  while (n < 127 && G.adapter[n]) n++;
  moonbit_string_t s = moonbit_make_string(n, 0);
  for (int32_t i = 0; i < n; i++) s[i] = (uint16_t)G.adapter[i];
  return s;
}

/* Wrap a SwapChainPanel (any interface of it); 0 when it is not one. */
MOONBIT_FFI_EXPORT uint64_t uin_winui3_d2d_panel_new(uint64_t panel_raw) {
  IUnknown *unk = (IUnknown *)(uintptr_t)panel_raw;
  if (!unk) return 0;
  UinSwapChainPanelNative *native = NULL;
  HRESULT hr = unk->QueryInterface(kIidSwapChainPanelNativeWinUI, (void **)&native);
  if (FAILED(hr)) hr = unk->QueryInterface(kIidSwapChainPanelNativeUwp, (void **)&native);
  if (FAILED(hr) || !native) return 0;
  UinPanel *p = (UinPanel *)calloc(1, sizeof(UinPanel));
  if (!p) {
    native->Release();
    return 0;
  }
  p->native = native;
  p->scale = 1.0;
  p->fmt = DXGI_FORMAT_B8G8R8A8_UNORM;
  p->gen = -1;
  return (uint64_t)(uintptr_t)p;
}

MOONBIT_FFI_EXPORT void uin_winui3_d2d_panel_free(uint64_t h) {
  UinPanel *p = (UinPanel *)(uintptr_t)h;
  if (!p) return;
  if (g_cur == p) g_cur = NULL;
  uin_panel_drop_chain(p);
  if (p->proxy) {
    p->proxy->real->SetSwapChain(NULL);
    p->proxy->Release();
    p->proxy = NULL;
  }
  uin_release(p->native);
  free(p);
}

/* Give the panel up (drop the Direct2D swap chain) so another renderer
 * (WebGPU) can bind its own; the next panel_resize takes it back. */
MOONBIT_FFI_EXPORT void uin_winui3_d2d_panel_detach(uint64_t h) {
  UinPanel *p = (UinPanel *)(uintptr_t)h;
  if (!p || g_cur == p) return;
  uin_panel_drop_chain(p);
}

/* ISwapChainPanelNative* for WebGPU (SurfaceSourceSwapChainPanel): a proxy
 * that applies the 1/scale matrix to whatever swap chain is set on it. */
MOONBIT_FFI_EXPORT uint64_t uin_winui3_d2d_panel_native(uint64_t h, double scale) {
  UinPanel *p = (UinPanel *)(uintptr_t)h;
  if (!p || !p->native) return 0;
  if (!p->proxy) {
    void *mem = calloc(1, sizeof(UinPanelProxy));
    if (!mem) return 0;
    UinPanelProxy *px = new (mem) UinPanelProxy();
    px->refs = 1;
    px->real = p->native;
    px->real->AddRef();
    px->sc = NULL;
    px->inv = 1.0f;
    p->proxy = px;
  }
  float inv = (float)(1.0 / (scale > 0.0 ? scale : 1.0));
  if (p->proxy->inv != inv) {
    p->proxy->inv = inv;
    p->proxy->apply();
  }
  return (uint64_t)(uintptr_t)static_cast<UinSwapChainPanelNative *>(p->proxy);
}

/* ---- DirectWrite glyph source for the WebGPU glyph atlas ----------------
 * Shaping: per code point cmap lookup in Segoe UI (the Direct2D text face)
 * at the requested weight, falling back to Segoe UI Symbol / Emoji / YaHei;
 * advances from design metrics. Glyph ids are (face slot << 16) | index.
 * Rasterization: IDWriteFactory2 grayscale glyph-run analysis
 * (DWRITE_TEXTURE_ALIASED_1x1 = 8-bit coverage), ClearType 3x1 averaged
 * when only IDWriteFactory is available. */

#define UIN_GLYPH_FACES 64
static IDWriteFactory *g_gdw = NULL;
static IDWriteFactory2 *g_gdw2 = NULL;
static IDWriteFontFace *g_gfaces[UIN_GLYPH_FACES];
static int32_t g_gnfaces = 0;
static struct {
  int32_t weight;
  int32_t family;
  int32_t slot;
} g_gface_keys[UIN_GLYPH_FACES];
static int32_t g_gnkeys = 0;
static uint8_t *g_gmask = NULL;
static size_t g_gmask_cap = 0;
static const wchar_t *const kUinGlyphFamilies[] = {L"Segoe UI", L"Segoe UI Symbol",
                                                   L"Segoe UI Emoji", L"Microsoft YaHei"};

static int uin_glyph_factory(void) {
  if (g_gdw) return 1;
  if (FAILED(DWriteCreateFactory(DWRITE_FACTORY_TYPE_SHARED, __uuidof(IDWriteFactory),
                                 (IUnknown **)&g_gdw)) ||
      !g_gdw)
    return 0;
  if (FAILED(g_gdw->QueryInterface(__uuidof(IDWriteFactory2), (void **)&g_gdw2))) g_gdw2 = NULL;
  return 1;
}

/* Face slot of family index fam at weight; -1 when unavailable. */
static int32_t uin_glyph_face(int32_t fam, int32_t weight) {
  for (int32_t i = 0; i < g_gnkeys; i++)
    if (g_gface_keys[i].family == fam && g_gface_keys[i].weight == weight)
      return g_gface_keys[i].slot;
  if (g_gnkeys >= UIN_GLYPH_FACES || g_gnfaces >= UIN_GLYPH_FACES) return -1;
  int32_t slot = -1;
  IDWriteFontCollection *coll = NULL;
  if (SUCCEEDED(g_gdw->GetSystemFontCollection(&coll, FALSE)) && coll) {
    UINT32 idx = 0;
    BOOL exists = FALSE;
    if (SUCCEEDED(coll->FindFamilyName(kUinGlyphFamilies[fam], &idx, &exists)) && exists) {
      IDWriteFontFamily *family = NULL;
      if (SUCCEEDED(coll->GetFontFamily(idx, &family)) && family) {
        IDWriteFont *font = NULL;
        if (SUCCEEDED(family->GetFirstMatchingFont((DWRITE_FONT_WEIGHT)weight,
                                                   DWRITE_FONT_STRETCH_NORMAL,
                                                   DWRITE_FONT_STYLE_NORMAL, &font)) &&
            font) {
          IDWriteFontFace *face = NULL;
          if (SUCCEEDED(font->CreateFontFace(&face)) && face) {
            slot = g_gnfaces;
            g_gfaces[g_gnfaces++] = face;
          }
          font->Release();
        }
        family->Release();
      }
    }
    coll->Release();
  }
  g_gface_keys[g_gnkeys].family = fam;
  g_gface_keys[g_gnkeys].weight = weight;
  g_gface_keys[g_gnkeys].slot = slot;
  g_gnkeys++;
  return slot;
}

MOONBIT_FFI_EXPORT int32_t uin_dw_shape(moonbit_string_t text, int32_t len, double size,
                                        int32_t weight, int32_t *ids, double *xs, double *ys,
                                        int32_t cap) {
  if (!text || len <= 0 || cap <= 0 || !uin_glyph_factory()) return 0;
  if (weight <= 0) weight = 400;
  if (size <= 0.0) size = 14.0;
  int32_t base = uin_glyph_face(0, weight);
  if (base < 0) return 0;
  int32_t n = 0;
  double pen = 0.0;
  for (int32_t i = 0; i < len && n < cap; i++) {
    UINT32 cp = (UINT32)text[i];
    if (cp >= 0xD800 && cp <= 0xDBFF && i + 1 < len && text[i + 1] >= 0xDC00 &&
        text[i + 1] <= 0xDFFF) {
      cp = 0x10000 + ((cp - 0xD800) << 10) + ((UINT32)text[i + 1] - 0xDC00);
      i++;
    }
    if (cp == 0xFE0F || cp == 0x200D) continue;
    int32_t slot = base;
    UINT16 gi = 0;
    g_gfaces[base]->GetGlyphIndices(&cp, 1, &gi);
    for (int32_t f = 1; gi == 0 && f < 4; f++) {
      int32_t s = uin_glyph_face(f, weight);
      if (s < 0) continue;
      UINT16 g2 = 0;
      g_gfaces[s]->GetGlyphIndices(&cp, 1, &g2);
      if (g2 != 0) {
        gi = g2;
        slot = s;
      }
    }
    IDWriteFontFace *face = g_gfaces[slot];
    DWRITE_FONT_METRICS fm;
    face->GetMetrics(&fm);
    DWRITE_GLYPH_METRICS gm;
    memset(&gm, 0, sizeof(gm));
    face->GetDesignGlyphMetrics(&gi, 1, &gm, FALSE);
    ids[n] = (int32_t)(((uint32_t)slot << 16) | (uint32_t)gi);
    xs[n] = pen;
    ys[n] = 0.0;
    n++;
    pen += (double)gm.advanceWidth * size / (double)(fm.designUnitsPerEm ? fm.designUnitsPerEm : 2048);
  }
  return n;
}

MOONBIT_FFI_EXPORT int32_t uin_dw_glyph_raster(int32_t id, double px_size, double phase,
                                               int32_t *meta) {
  meta[0] = meta[1] = meta[2] = meta[3] = 0;
  uint32_t uid = (uint32_t)id;
  int32_t slot = (int32_t)(uid >> 16);
  UINT16 gi = (UINT16)(uid & 0xffffu);
  if (!g_gdw || slot < 0 || slot >= g_gnfaces || px_size <= 0.0) return -1;
  FLOAT adv = 0.0f;
  DWRITE_GLYPH_OFFSET off = {0.0f, 0.0f};
  DWRITE_GLYPH_RUN run;
  memset(&run, 0, sizeof(run));
  run.fontFace = g_gfaces[slot];
  run.fontEmSize = (FLOAT)px_size;
  run.glyphCount = 1;
  run.glyphIndices = &gi;
  run.glyphAdvances = &adv;
  run.glyphOffsets = &off;
  IDWriteGlyphRunAnalysis *ana = NULL;
  DWRITE_TEXTURE_TYPE tex = DWRITE_TEXTURE_ALIASED_1x1;
  HRESULT hr = E_FAIL;
  if (g_gdw2) {
    hr = g_gdw2->CreateGlyphRunAnalysis(&run, NULL, DWRITE_RENDERING_MODE_NATURAL_SYMMETRIC,
                                        DWRITE_MEASURING_MODE_NATURAL,
                                        DWRITE_GRID_FIT_MODE_DISABLED,
                                        DWRITE_TEXT_ANTIALIAS_MODE_GRAYSCALE, (FLOAT)phase,
                                        0.0f, &ana);
  }
  if (FAILED(hr) || !ana) {
    tex = DWRITE_TEXTURE_CLEARTYPE_3x1;
    hr = g_gdw->CreateGlyphRunAnalysis(&run, 1.0f, NULL, DWRITE_RENDERING_MODE_NATURAL_SYMMETRIC,
                                       DWRITE_MEASURING_MODE_NATURAL, (FLOAT)phase, 0.0f, &ana);
  }
  if (FAILED(hr) || !ana) return -1;
  RECT rc;
  hr = ana->GetAlphaTextureBounds(tex, &rc);
  int32_t w = (int32_t)(rc.right - rc.left);
  int32_t h = (int32_t)(rc.bottom - rc.top);
  if (FAILED(hr) || w <= 0 || h <= 0 || w > 4096 || h > 4096) {
    ana->Release();
    return 0;
  }
  size_t px = (size_t)w * (size_t)h;
  size_t need = tex == DWRITE_TEXTURE_CLEARTYPE_3x1 ? px * 3 : px;
  if (need > g_gmask_cap) {
    uint8_t *nb = (uint8_t *)realloc(g_gmask, need);
    if (!nb) {
      ana->Release();
      return -1;
    }
    g_gmask = nb;
    g_gmask_cap = need;
  }
  hr = ana->CreateAlphaTexture(tex, &rc, g_gmask, (UINT32)need);
  ana->Release();
  if (FAILED(hr)) return -1;
  if (tex == DWRITE_TEXTURE_CLEARTYPE_3x1) {
    for (size_t i = 0; i < px; i++)
      g_gmask[i] = (uint8_t)(((uint32_t)g_gmask[i * 3] + g_gmask[i * 3 + 1] + g_gmask[i * 3 + 2]) / 3);
  }
  meta[0] = w;
  meta[1] = h;
  meta[2] = (int32_t)rc.left;
  meta[3] = (int32_t)(-rc.top);
  return (int32_t)px;
}

MOONBIT_FFI_EXPORT void uin_dw_glyph_copy(uint8_t *out, int32_t n) {
  if (n > 0 && g_gmask && (size_t)n <= g_gmask_cap) memcpy(out, g_gmask, (size_t)n);
}

/* (Re)size the panel's swap chain to pw x ph physical pixels at 'scale'
 * (DIP = px / scale). fmt: 0 = B8G8R8A8, 1 = R8G8B8A8. Returns the HRESULT. */
MOONBIT_FFI_EXPORT int32_t uin_winui3_d2d_panel_resize(uint64_t h, int32_t pw, int32_t ph,
                                                       double scale, int32_t fmt_code) {
  UinPanel *p = (UinPanel *)(uintptr_t)h;
  if (!p || pw <= 0 || ph <= 0) return (int32_t)E_INVALIDARG;
  if (pw > 16384) pw = 16384;
  if (ph > 16384) ph = 16384;
  HRESULT hr = uin_device_init();
  if (FAILED(hr)) return (int32_t)hr;
  DXGI_FORMAT fmt = fmt_code == 1 ? DXGI_FORMAT_R8G8B8A8_UNORM : DXGI_FORMAT_B8G8R8A8_UNORM;
  if (scale <= 0.0) scale = 1.0;
  if (p->sc && (p->gen != G.generation || p->fmt != fmt)) uin_panel_drop_chain(p);
  if (p->sc && p->pw == pw && p->ph == ph && p->scale == scale && p->target) return S_OK;
  p->fmt = fmt;
  p->scale = scale;
  if (p->sc) {
    uin_release(p->target);
    hr = p->sc->ResizeBuffers(2, (UINT)pw, (UINT)ph, DXGI_FORMAT_UNKNOWN, 0);
    if (FAILED(hr)) uin_panel_drop_chain(p);
  }
  if (!p->sc) {
    DXGI_SWAP_CHAIN_DESC1 desc;
    memset(&desc, 0, sizeof(desc));
    desc.Width = (UINT)pw;
    desc.Height = (UINT)ph;
    desc.Format = fmt;
    desc.SampleDesc.Count = 1;
    desc.BufferUsage = DXGI_USAGE_RENDER_TARGET_OUTPUT;
    desc.BufferCount = 2;
    desc.Scaling = DXGI_SCALING_STRETCH;
    desc.SwapEffect = DXGI_SWAP_EFFECT_FLIP_SEQUENTIAL;
    desc.AlphaMode = DXGI_ALPHA_MODE_PREMULTIPLIED;
    hr = G.dxgi->CreateSwapChainForComposition(G.d3d, &desc, NULL, &p->sc);
    if (FAILED(hr)) {
      p->last_hr = hr;
      return (int32_t)hr;
    }
    hr = p->native->SetSwapChain(p->sc);
    if (FAILED(hr)) {
      uin_release(p->sc);
      p->last_hr = hr;
      return (int32_t)hr;
    }
    p->gen = G.generation;
  }
  p->pw = pw;
  p->ph = ph;
  uin_panel_set_matrix(p);
  hr = uin_panel_make_target(p);
  p->last_hr = hr;
  return (int32_t)hr;
}

/* Frame clear colour of panel h, 0xAARRGGBB (straight alpha). */
MOONBIT_FFI_EXPORT void uin_winui3_d2d_set_backdrop(uint64_t h, uint32_t argb) {
  UinPanel *p = (UinPanel *)(uintptr_t)h;
  if (!p) return;
  float a = (float)((argb >> 24) & 0xFF) / 255.0f;
  p->backdrop.r = (float)((argb >> 16) & 0xFF) / 255.0f * a;
  p->backdrop.g = (float)((argb >> 8) & 0xFF) / 255.0f * a;
  p->backdrop.b = (float)(argb & 0xFF) / 255.0f * a;
  p->backdrop.a = a;
}

/* Start a frame on panel h: target its back buffer, clear to the backdrop. */
MOONBIT_FFI_EXPORT int32_t uin_winui3_d2d_begin(uint64_t h) {
  UinPanel *p = (UinPanel *)(uintptr_t)h;
  if (!p || !p->target || !G.ctx || p->gen != G.generation) return (int32_t)E_FAIL;
  if (g_cur) return (int32_t)E_UNEXPECTED;
  p->t0 = uin_qpc_ms();
  G.ctx->SetTarget(p->target);
  G.ctx->SetDpi((FLOAT)(96.0 * p->scale), (FLOAT)(96.0 * p->scale));
  G.ctx->BeginDraw();
  G.ctx->Clear(&p->backdrop);
  D2D1_MATRIX_3X2_F ident = {1.0f, 0.0f, 0.0f, 1.0f, 0.0f, 0.0f};
  G.ctx->SetTransform(&ident);
  G.ctx->SetPrimitiveBlend(D2D1_PRIMITIVE_BLEND_SOURCE_OVER);
  p->layers = 0;
  p->drawing = 1;
  g_cur = p;
  return S_OK;
}

/* Finish the frame and present it. Returns the HRESULT; a lost device is
 * released (the next resize recreates it and every swap chain). */
MOONBIT_FFI_EXPORT int32_t uin_winui3_d2d_end(uint64_t h) {
  UinPanel *p = (UinPanel *)(uintptr_t)h;
  if (!p || g_cur != p) return (int32_t)E_UNEXPECTED;
  while (p->layers > 0) {
    G.ctx->PopLayer();
    p->layers--;
  }
  HRESULT hr = G.ctx->EndDraw();
  G.ctx->SetTarget(NULL);
  uin_release_geoms();
  p->drawing = 0;
  g_cur = NULL;
  if (SUCCEEDED(hr)) hr = p->sc->Present(0, 0);
  double ms = uin_qpc_ms() - p->t0;
  p->last_hr = hr;
  if (SUCCEEDED(hr)) {
    p->presents++;
    p->last_ms = ms;
    p->total_ms += ms;
  } else if (uin_device_lost(hr)) {
    uin_device_release();
  }
  return (int32_t)hr;
}

static void uin_set_color(double r, double g, double b, double a) {
  D2D1_COLOR_F c = {(FLOAT)r, (FLOAT)g, (FLOAT)b, (FLOAT)a};
  G.brush->SetColor(&c);
}

static D2D1_RECT_F uin_rect(double x, double y, double w, double h) {
  D2D1_RECT_F r = {(FLOAT)x, (FLOAT)y, (FLOAT)(x + w), (FLOAT)(y + h)};
  return r;
}

MOONBIT_FFI_EXPORT void uin_winui3_d2d_set_transform(double a, double b, double c, double d,
                                                     double e, double f) {
  if (!g_cur) return;
  D2D1_MATRIX_3X2_F m = {(FLOAT)a, (FLOAT)b, (FLOAT)c, (FLOAT)d, (FLOAT)e, (FLOAT)f};
  G.ctx->SetTransform(&m);
}

/* Clip to a rectangle (rounded when rx / ry > 0) in the current transform. */
MOONBIT_FFI_EXPORT void uin_winui3_d2d_push_clip(double x, double y, double w, double h,
                                                 double rx, double ry) {
  if (!g_cur) return;
  ID2D1Geometry *geom = NULL;
  D2D1_RECT_F rect = uin_rect(x, y, w, h);
  HRESULT hr;
  if (rx > 0.0 || ry > 0.0) {
    D2D1_ROUNDED_RECT rr = {rect, (FLOAT)rx, (FLOAT)ry};
    ID2D1RoundedRectangleGeometry *g = NULL;
    hr = G.d2df->CreateRoundedRectangleGeometry(&rr, &g);
    geom = g;
  } else {
    ID2D1RectangleGeometry *g = NULL;
    hr = G.d2df->CreateRectangleGeometry(&rect, &g);
    geom = g;
  }
  if (FAILED(hr) || !geom) {
    /* Keep push / pop balanced: an empty clip hides everything. */
    D2D1_RECT_F none = {0.0f, 0.0f, 0.0f, 0.0f};
    ID2D1RectangleGeometry *g = NULL;
    if (FAILED(G.d2df->CreateRectangleGeometry(&none, &g))) return;
    geom = g;
  }
  D2D1_LAYER_PARAMETERS1 lp;
  memset(&lp, 0, sizeof(lp));
  lp.contentBounds = D2D1::InfiniteRect();
  lp.geometricMask = geom;
  lp.maskAntialiasMode = D2D1_ANTIALIAS_MODE_PER_PRIMITIVE;
  lp.maskTransform = D2D1::IdentityMatrix();
  lp.opacity = 1.0f;
  lp.opacityBrush = NULL;
  lp.layerOptions = D2D1_LAYER_OPTIONS1_NONE;
  G.ctx->PushLayer(&lp, NULL);
  g_cur->layers++;
  if (G.ngeoms < UIN_MAX_GEOMS) {
    G.geoms[G.ngeoms++] = geom;
  } else {
    geom->Release();
  }
}

MOONBIT_FFI_EXPORT void uin_winui3_d2d_pop_clip(void) {
  if (!g_cur || g_cur->layers <= 0) return;
  G.ctx->PopLayer();
  g_cur->layers--;
}

MOONBIT_FFI_EXPORT void uin_winui3_d2d_clear_rect(double x, double y, double w, double h) {
  if (!g_cur) return;
  D2D1_RECT_F rect = uin_rect(x, y, w, h);
  G.ctx->SetPrimitiveBlend(D2D1_PRIMITIVE_BLEND_COPY);
  uin_set_color(0.0, 0.0, 0.0, 0.0);
  G.ctx->FillRectangle(&rect, G.brush);
  G.ctx->SetPrimitiveBlend(D2D1_PRIMITIVE_BLEND_SOURCE_OVER);
}

MOONBIT_FFI_EXPORT void uin_winui3_d2d_fill_rect(double x, double y, double w, double h,
                                                 double r, double g, double b, double a) {
  if (!g_cur) return;
  D2D1_RECT_F rect = uin_rect(x, y, w, h);
  uin_set_color(r, g, b, a);
  G.ctx->FillRectangle(&rect, G.brush);
}

MOONBIT_FFI_EXPORT void uin_winui3_d2d_stroke_rect(double x, double y, double w, double h,
                                                   double lw, double r, double g, double b,
                                                   double a) {
  if (!g_cur) return;
  D2D1_RECT_F rect = uin_rect(x, y, w, h);
  uin_set_color(r, g, b, a);
  G.ctx->DrawRectangle(&rect, G.brush, (FLOAT)lw, NULL);
}

MOONBIT_FFI_EXPORT void uin_winui3_d2d_round_rect(double x, double y, double w, double h,
                                                  double rad, double lw, double r, double g,
                                                  double b, double a, int32_t stroke) {
  if (!g_cur) return;
  D2D1_ROUNDED_RECT rr = {uin_rect(x, y, w, h), (FLOAT)rad, (FLOAT)rad};
  uin_set_color(r, g, b, a);
  if (stroke) {
    G.ctx->DrawRoundedRectangle(&rr, G.brush, (FLOAT)lw, NULL);
  } else {
    G.ctx->FillRoundedRectangle(&rr, G.brush);
  }
}

MOONBIT_FFI_EXPORT void uin_winui3_d2d_line(double x1, double y1, double x2, double y2,
                                            double lw, double r, double g, double b,
                                            double a) {
  if (!g_cur) return;
  D2D1_POINT_2F p0 = {(FLOAT)x1, (FLOAT)y1};
  D2D1_POINT_2F p1 = {(FLOAT)x2, (FLOAT)y2};
  uin_set_color(r, g, b, a);
  G.ctx->DrawLine(p0, p1, G.brush, (FLOAT)lw, NULL);
}

MOONBIT_FFI_EXPORT void uin_winui3_d2d_ellipse(double cx, double cy, double rad, double lw,
                                               double r, double g, double b, double a,
                                               int32_t stroke) {
  if (!g_cur) return;
  D2D1_ELLIPSE el = {{(FLOAT)cx, (FLOAT)cy}, (FLOAT)rad, (FLOAT)rad};
  uin_set_color(r, g, b, a);
  if (stroke) {
    G.ctx->DrawEllipse(&el, G.brush, (FLOAT)lw, NULL);
  } else {
    G.ctx->FillEllipse(&el, G.brush);
  }
}

/* Circular arc from angle a0 sweeping 'sweep' radians (positive = clockwise
 * on screen, y down). Stroked open, or filled as the closed chord. */
MOONBIT_FFI_EXPORT void uin_winui3_d2d_arc(double cx, double cy, double rad, double a0,
                                           double sweep, double lw, double r, double g,
                                           double b, double a, int32_t stroke) {
  if (!g_cur || rad <= 0.0 || sweep == 0.0) return;
  ID2D1PathGeometry *path = NULL;
  ID2D1GeometrySink *sink = NULL;
  if (FAILED(G.d2df->CreatePathGeometry(&path))) return;
  if (FAILED(path->Open(&sink))) {
    path->Release();
    return;
  }
  D2D1_POINT_2F start = {(FLOAT)(cx + rad * cos(a0)), (FLOAT)(cy + rad * sin(a0))};
  sink->BeginFigure(start, stroke ? D2D1_FIGURE_BEGIN_HOLLOW : D2D1_FIGURE_BEGIN_FILLED);
  double mag = fabs(sweep);
  int n = (int)ceil(mag / (3.141592653589793 * 0.5) - 1e-9);
  if (n < 1) n = 1;
  double step = sweep / (double)n;
  for (int i = 1; i <= n; i++) {
    double t = a0 + step * (double)i;
    D2D1_ARC_SEGMENT seg;
    seg.point.x = (FLOAT)(cx + rad * cos(t));
    seg.point.y = (FLOAT)(cy + rad * sin(t));
    seg.size.width = (FLOAT)rad;
    seg.size.height = (FLOAT)rad;
    seg.rotationAngle = 0.0f;
    seg.sweepDirection =
        sweep > 0.0 ? D2D1_SWEEP_DIRECTION_CLOCKWISE : D2D1_SWEEP_DIRECTION_COUNTER_CLOCKWISE;
    seg.arcSize = D2D1_ARC_SIZE_SMALL;
    sink->AddArc(&seg);
  }
  sink->EndFigure(stroke ? D2D1_FIGURE_END_OPEN : D2D1_FIGURE_END_CLOSED);
  sink->Close();
  uin_set_color(r, g, b, a);
  if (stroke) {
    G.ctx->DrawGeometry(path, G.brush, (FLOAT)lw, NULL);
  } else {
    G.ctx->FillGeometry(path, G.brush, NULL);
  }
  sink->Release();
  path->Release();
}

static IDWriteTextFormat *uin_text_format(float size, int32_t weight) {
  for (int32_t i = 0; i < G.nfmts; i++) {
    if (G.fmts[i].size == size && G.fmts[i].weight == weight) return G.fmts[i].fmt;
  }
  if (!G.dw) return NULL;
  if (G.nfmts >= UIN_FMT_CACHE) uin_clear_fmts();
  IDWriteTextFormat *fmt = NULL;
  HRESULT hr = G.dw->CreateTextFormat(L"Segoe UI", NULL, (DWRITE_FONT_WEIGHT)weight,
                                      DWRITE_FONT_STYLE_NORMAL, DWRITE_FONT_STRETCH_NORMAL,
                                      size, L"en-us", &fmt);
  if (FAILED(hr) || !fmt) return NULL;
  fmt->SetWordWrapping(DWRITE_WORD_WRAPPING_NO_WRAP);
  /* Uniform line box: the baseline sits exactly size * 1.08 below the top
   * of the layout box (Segoe UI ascent), so the caller can place the
   * alphabetic baseline like Canvas 2D / CoreGraphics / Pango. */
  fmt->SetLineSpacing(DWRITE_LINE_SPACING_METHOD_UNIFORM, size * 1.4f, size * 1.08f);
  G.fmts[G.nfmts].size = size;
  G.fmts[G.nfmts].weight = weight;
  G.fmts[G.nfmts].fmt = fmt;
  G.nfmts++;
  return fmt;
}

/* Draw UTF-16 text with its alphabetic baseline at (x, y). */
MOONBIT_FFI_EXPORT void uin_winui3_d2d_text(moonbit_string_t text, int32_t len, double x,
                                            double y, double size, int32_t weight, double r,
                                            double g, double b, double a) {
  if (!g_cur || !text || len <= 0) return;
  float fs = (float)(size > 0.0 ? size : 14.0);
  IDWriteTextFormat *fmt = uin_text_format(fs, weight);
  if (!fmt) return;
  D2D1_RECT_F rect = {(FLOAT)x, (FLOAT)(y - fs * 1.08f), (FLOAT)(x + 100000.0),
                      (FLOAT)(y - fs * 1.08f + fs * 4.0f)};
  uin_set_color(r, g, b, a);
  G.ctx->DrawText((const WCHAR *)text, (UINT32)len, fmt, &rect, G.brush,
                  D2D1_DRAW_TEXT_OPTIONS_ENABLE_COLOR_FONT, DWRITE_MEASURING_MODE_NATURAL);
}

/* Draw an RGBA8 image (premultiplied or straight) into dest. */
MOONBIT_FFI_EXPORT void uin_winui3_d2d_bitmap(moonbit_bytes_t pix, int32_t iw, int32_t ih,
                                              int32_t premul, double dx, double dy, double dw,
                                              double dh, double opacity) {
  if (!g_cur || !pix || iw <= 0 || ih <= 0) return;
  size_t n = (size_t)iw * (size_t)ih;
  uint8_t *bgra = (uint8_t *)malloc(n * 4);
  if (!bgra) return;
  const uint8_t *src = (const uint8_t *)pix;
  for (size_t i = 0; i < n; i++) {
    uint32_t r = src[i * 4], g = src[i * 4 + 1], b = src[i * 4 + 2], al = src[i * 4 + 3];
    if (!premul) {
      r = (r * al + 127) / 255;
      g = (g * al + 127) / 255;
      b = (b * al + 127) / 255;
    }
    bgra[i * 4] = (uint8_t)b;
    bgra[i * 4 + 1] = (uint8_t)g;
    bgra[i * 4 + 2] = (uint8_t)r;
    bgra[i * 4 + 3] = (uint8_t)al;
  }
  D2D1_BITMAP_PROPERTIES1 props;
  memset(&props, 0, sizeof(props));
  props.pixelFormat.format = DXGI_FORMAT_B8G8R8A8_UNORM;
  props.pixelFormat.alphaMode = D2D1_ALPHA_MODE_PREMULTIPLIED;
  props.dpiX = 96.0f;
  props.dpiY = 96.0f;
  props.bitmapOptions = D2D1_BITMAP_OPTIONS_NONE;
  ID2D1Bitmap1 *bmp = NULL;
  D2D1_SIZE_U sz = {(UINT32)iw, (UINT32)ih};
  HRESULT hr = G.ctx->CreateBitmap(sz, bgra, (UINT32)(iw * 4), &props, &bmp);
  free(bgra);
  if (FAILED(hr) || !bmp) return;
  D2D1_RECT_F dest = uin_rect(dx, dy, dw, dh);
  G.ctx->DrawBitmap(bmp, &dest, (FLOAT)opacity, D2D1_INTERPOLATION_MODE_LINEAR, NULL, NULL);
  bmp->Release();
}

/* Upload premultiplied RGBA8 pixels (exactly the swap chain size) straight
 * into the back buffer and present: the GPU-view present_rgba path. */
MOONBIT_FFI_EXPORT int32_t uin_winui3_d2d_present_rgba(uint64_t h, moonbit_bytes_t pix,
                                                       int32_t len, int32_t pw, int32_t ph) {
  UinPanel *p = (UinPanel *)(uintptr_t)h;
  if (!p || !p->sc || !pix || g_cur) return (int32_t)E_UNEXPECTED;
  if (p->gen != G.generation || !G.d3dctx) return (int32_t)DXGI_ERROR_DEVICE_REMOVED;
  if (pw != p->pw || ph != p->ph || len < pw * ph * 4) return (int32_t)E_INVALIDARG;
  double t0 = uin_qpc_ms();
  ID3D11Texture2D *tex = NULL;
  HRESULT hr = p->sc->GetBuffer(0, __uuidof(ID3D11Texture2D), (void **)&tex);
  if (FAILED(hr)) return (int32_t)hr;
  const uint8_t *data = (const uint8_t *)pix;
  uint8_t *tmp = NULL;
  if (p->fmt == DXGI_FORMAT_B8G8R8A8_UNORM) {
    size_t n = (size_t)pw * (size_t)ph;
    tmp = (uint8_t *)malloc(n * 4);
    if (!tmp) {
      tex->Release();
      return (int32_t)E_OUTOFMEMORY;
    }
    for (size_t i = 0; i < n; i++) {
      tmp[i * 4] = data[i * 4 + 2];
      tmp[i * 4 + 1] = data[i * 4 + 1];
      tmp[i * 4 + 2] = data[i * 4];
      tmp[i * 4 + 3] = data[i * 4 + 3];
    }
    data = tmp;
  }
  G.d3dctx->UpdateSubresource(tex, 0, NULL, data, (UINT)(pw * 4), 0);
  tex->Release();
  if (tmp) free(tmp);
  hr = p->sc->Present(0, 0);
  double ms = uin_qpc_ms() - t0;
  p->last_hr = hr;
  if (SUCCEEDED(hr)) {
    p->presents++;
    p->last_ms = ms;
    p->total_ms += ms;
  } else if (uin_device_lost(hr)) {
    uin_device_release();
  }
  return (int32_t)hr;
}

/* Clear the panel to transparent and present. */
MOONBIT_FFI_EXPORT int32_t uin_winui3_d2d_clear(uint64_t h) {
  int32_t hr = uin_winui3_d2d_begin(h);
  if (hr < 0) return hr;
  return uin_winui3_d2d_end(h);
}

MOONBIT_FFI_EXPORT int64_t uin_winui3_d2d_presents(uint64_t h) {
  UinPanel *p = (UinPanel *)(uintptr_t)h;
  return p ? p->presents : 0;
}

MOONBIT_FFI_EXPORT double uin_winui3_d2d_last_ms(uint64_t h) {
  UinPanel *p = (UinPanel *)(uintptr_t)h;
  return p ? p->last_ms : 0.0;
}

MOONBIT_FFI_EXPORT double uin_winui3_d2d_total_ms(uint64_t h) {
  UinPanel *p = (UinPanel *)(uintptr_t)h;
  return p ? p->total_ms : 0.0;
}

MOONBIT_FFI_EXPORT int32_t uin_winui3_d2d_last_hr(uint64_t h) {
  UinPanel *p = (UinPanel *)(uintptr_t)h;
  return p ? (int32_t)p->last_hr : (int32_t)E_POINTER;
}

} /* extern "C" */

#else /* !_WIN32: no Direct3D / Direct2D off Windows (moon check, wbtests). */

extern "C" {
MOONBIT_FFI_EXPORT int32_t uin_winui3_d2d_device_ok(void) { return 0; }
MOONBIT_FFI_EXPORT int32_t uin_winui3_d2d_device_hr(void) { return (int32_t)0x80004001; }
MOONBIT_FFI_EXPORT int32_t uin_winui3_d2d_is_warp(void) { return 0; }
MOONBIT_FFI_EXPORT moonbit_string_t uin_winui3_d2d_adapter_name(void) {
  return moonbit_make_string(0, 0);
}
MOONBIT_FFI_EXPORT uint64_t uin_winui3_d2d_panel_new(uint64_t panel_raw) {
  (void)panel_raw;
  return 0;
}
MOONBIT_FFI_EXPORT void uin_winui3_d2d_panel_free(uint64_t h) { (void)h; }
MOONBIT_FFI_EXPORT void uin_winui3_d2d_panel_detach(uint64_t h) { (void)h; }
MOONBIT_FFI_EXPORT uint64_t uin_winui3_d2d_panel_native(uint64_t h, double scale) {
  (void)h; (void)scale;
  return 0;
}
MOONBIT_FFI_EXPORT int32_t uin_dw_shape(moonbit_string_t text, int32_t len, double size,
                                        int32_t weight, int32_t *ids, double *xs, double *ys,
                                        int32_t cap) {
  (void)text; (void)len; (void)size; (void)weight; (void)ids; (void)xs; (void)ys; (void)cap;
  return 0;
}
MOONBIT_FFI_EXPORT int32_t uin_dw_glyph_raster(int32_t id, double px_size, double phase,
                                               int32_t *meta) {
  (void)id; (void)px_size; (void)phase; (void)meta;
  return -1;
}
MOONBIT_FFI_EXPORT void uin_dw_glyph_copy(uint8_t *out, int32_t n) { (void)out; (void)n; }
MOONBIT_FFI_EXPORT int32_t uin_winui3_d2d_panel_resize(uint64_t h, int32_t pw, int32_t ph,
                                                       double scale, int32_t fmt_code) {
  (void)h; (void)pw; (void)ph; (void)scale; (void)fmt_code;
  return (int32_t)0x80004001;
}
MOONBIT_FFI_EXPORT int32_t uin_winui3_d2d_begin(uint64_t h) {
  (void)h;
  return (int32_t)0x80004001;
}
MOONBIT_FFI_EXPORT int32_t uin_winui3_d2d_end(uint64_t h) {
  (void)h;
  return (int32_t)0x80004001;
}
MOONBIT_FFI_EXPORT void uin_winui3_d2d_set_transform(double a, double b, double c, double d,
                                                     double e, double f) {
  (void)a; (void)b; (void)c; (void)d; (void)e; (void)f;
}
MOONBIT_FFI_EXPORT void uin_winui3_d2d_push_clip(double x, double y, double w, double h,
                                                 double rx, double ry) {
  (void)x; (void)y; (void)w; (void)h; (void)rx; (void)ry;
}
MOONBIT_FFI_EXPORT void uin_winui3_d2d_pop_clip(void) {}
MOONBIT_FFI_EXPORT void uin_winui3_d2d_clear_rect(double x, double y, double w, double h) {
  (void)x; (void)y; (void)w; (void)h;
}
MOONBIT_FFI_EXPORT void uin_winui3_d2d_fill_rect(double x, double y, double w, double h,
                                                 double r, double g, double b, double a) {
  (void)x; (void)y; (void)w; (void)h; (void)r; (void)g; (void)b; (void)a;
}
MOONBIT_FFI_EXPORT void uin_winui3_d2d_stroke_rect(double x, double y, double w, double h,
                                                   double lw, double r, double g, double b,
                                                   double a) {
  (void)x; (void)y; (void)w; (void)h; (void)lw; (void)r; (void)g; (void)b; (void)a;
}
MOONBIT_FFI_EXPORT void uin_winui3_d2d_round_rect(double x, double y, double w, double h,
                                                  double rad, double lw, double r, double g,
                                                  double b, double a, int32_t stroke) {
  (void)x; (void)y; (void)w; (void)h; (void)rad; (void)lw; (void)r; (void)g; (void)b;
  (void)a; (void)stroke;
}
MOONBIT_FFI_EXPORT void uin_winui3_d2d_line(double x1, double y1, double x2, double y2,
                                            double lw, double r, double g, double b,
                                            double a) {
  (void)x1; (void)y1; (void)x2; (void)y2; (void)lw; (void)r; (void)g; (void)b; (void)a;
}
MOONBIT_FFI_EXPORT void uin_winui3_d2d_ellipse(double cx, double cy, double rad, double lw,
                                               double r, double g, double b, double a,
                                               int32_t stroke) {
  (void)cx; (void)cy; (void)rad; (void)lw; (void)r; (void)g; (void)b; (void)a; (void)stroke;
}
MOONBIT_FFI_EXPORT void uin_winui3_d2d_arc(double cx, double cy, double rad, double a0,
                                           double sweep, double lw, double r, double g,
                                           double b, double a, int32_t stroke) {
  (void)cx; (void)cy; (void)rad; (void)a0; (void)sweep; (void)lw; (void)r; (void)g; (void)b;
  (void)a; (void)stroke;
}
MOONBIT_FFI_EXPORT void uin_winui3_d2d_text(moonbit_string_t text, int32_t len, double x,
                                            double y, double size, int32_t weight, double r,
                                            double g, double b, double a) {
  (void)text; (void)len; (void)x; (void)y; (void)size; (void)weight; (void)r; (void)g;
  (void)b; (void)a;
}
MOONBIT_FFI_EXPORT void uin_winui3_d2d_bitmap(moonbit_bytes_t pix, int32_t iw, int32_t ih,
                                              int32_t premul, double dx, double dy, double dw,
                                              double dh, double opacity) {
  (void)pix; (void)iw; (void)ih; (void)premul; (void)dx; (void)dy; (void)dw; (void)dh;
  (void)opacity;
}
MOONBIT_FFI_EXPORT int32_t uin_winui3_d2d_present_rgba(uint64_t h, moonbit_bytes_t pix,
                                                       int32_t len, int32_t pw, int32_t ph) {
  (void)h; (void)pix; (void)len; (void)pw; (void)ph;
  return (int32_t)0x80004001;
}
MOONBIT_FFI_EXPORT void uin_winui3_d2d_set_backdrop(uint64_t h, uint32_t argb) {
  (void)h;
  (void)argb;
}
MOONBIT_FFI_EXPORT int32_t uin_winui3_d2d_clear(uint64_t h) {
  (void)h;
  return (int32_t)0x80004001;
}
MOONBIT_FFI_EXPORT int64_t uin_winui3_d2d_presents(uint64_t h) {
  (void)h;
  return 0;
}
MOONBIT_FFI_EXPORT double uin_winui3_d2d_last_ms(uint64_t h) {
  (void)h;
  return 0.0;
}
MOONBIT_FFI_EXPORT double uin_winui3_d2d_total_ms(uint64_t h) {
  (void)h;
  return 0.0;
}
MOONBIT_FFI_EXPORT int32_t uin_winui3_d2d_last_hr(uint64_t h) {
  (void)h;
  return (int32_t)0x80004001;
}
} /* extern "C" */

#endif