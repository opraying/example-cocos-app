/* Thin WinUI 3 helpers for:
 *   - Windows.UI.Color { A, R, G, B } for ISolidColorBrush::put_Color (slot 7)
 *   - Windows.UI.Text.FontWeight { Weight } for ITextBlock::put_FontWeight (slot 11)
 *   - Universal WinRT event delegate subscription (Click/Checked/Unchecked/Toggled/TextChanged/ValueChanged)
 *     with an optional event-args getter (Int32 / Windows.Foundation.Size) latched before dispatch
 *   - Win32 SetWindowPos helper for sizing a WinUI 3 HWND
 *   - Frame clock: Microsoft.UI.Xaml.Media.CompositionTarget.Rendering (display
 *     rate, subscribed only while frames are requested; 16 ms SetTimer before
 *     XAML is up)
 *   - Window environment hook: a comctl32 subclass on the WinUI HWND forwards
 *     WM_SETTINGCHANGE / WM_THEMECHANGED / WM_SYSCOLORCHANGE / WM_DPICHANGED
 *   - GetDpiForWindow, SPI_GETHIGHCONTRAST and local-date FILETIME helpers
 *   - Image: BitmapImage.SetSource from PNG/JPEG bytes or a file stream, Stretch
 *   - Motion presentation: UIElement.TransformMatrix (Matrix4x4) facade
 */
#include <moonbit.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

typedef void (*winui3_event_dispatch_fn)(int32_t cb_id);
typedef void (*winui3_frame_dispatch_fn)(double now_ms);
static winui3_event_dispatch_fn g_event_dispatch = NULL;
static winui3_frame_dispatch_fn g_frame_dispatch = NULL;

void uin_winui3_set_event_dispatch(winui3_event_dispatch_fn fn) {
  g_event_dispatch = fn;
}

/* Dispatch a callback id from other native stubs (`winui3_input.c`). */
void uin_winui3_dispatch_event(int32_t cb_id) {
  if (g_event_dispatch) g_event_dispatch(cb_id);
}

void uin_winui3_set_frame_dispatch(winui3_frame_dispatch_fn fn) {
  g_frame_dispatch = fn;
}

/* Event-args values latched by the last dispatched delegate that asked for them
 * (read synchronously from the MoonBit callback; UI-thread only). */
static int32_t g_last_event_i32 = 0;
static double g_last_event_w = 0.0;
static double g_last_event_h = 0.0;

int32_t uin_winui3_last_event_i32(void) { return g_last_event_i32; }
double uin_winui3_last_event_width(void) { return g_last_event_w; }
double uin_winui3_last_event_height(void) { return g_last_event_h; }

#ifdef _WIN32
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#include <commctrl.h>
#ifdef _MSC_VER
#pragma comment(lib, "comctl32.lib")
#endif

typedef struct { uint8_t A, R, G, B; } WinUiColor;
typedef struct { uint16_t Weight; } WinUiFontWeight;

void uin_winui3_scb_set_color(uint64_t scb_raw, uint8_t a, uint8_t r, uint8_t g, uint8_t b) {
  void *scb = (void *)(uintptr_t)scb_raw;
  if (!scb) return;
  /* ISolidColorBrush::put_Color is WinMD-verified vtable slot 7 */
  WinUiColor col = { a, r, g, b };
  typedef HRESULT (STDMETHODCALLTYPE *pfn_put_color)(void *, WinUiColor);
  ((pfn_put_color)(*(void ***)scb)[7])(scb, col);
}

void uin_winui3_textblock_set_font_weight(uint64_t tb_raw, uint16_t weight) {
  void *tb = (void *)(uintptr_t)tb_raw;
  if (!tb) return;
  /* ITextBlock::put_FontWeight is WinMD-verified vtable slot 11 */
  WinUiFontWeight fw = { weight };
  typedef HRESULT (STDMETHODCALLTYPE *pfn_put_fw)(void *, WinUiFontWeight);
  ((pfn_put_fw)(*(void ***)tb)[11])(tb, fw);
}

void uin_winui3_window_resize(uint64_t hwnd_u64, int32_t w, int32_t h) {
  HWND hwnd = (HWND)(uintptr_t)hwnd_u64;
  if (!hwnd) return;
  SetWindowPos(hwnd, NULL, 0, 0, w, h, SWP_NOMOVE | SWP_NOZORDER);
}

/* ---- Universal WinRT Event Delegate (IUnknown + IAgileObject + Invoke(sender, args)) ---- */
static const GUID kIidIUnknown    = {0x00000000, 0x0000, 0x0000, {0xC0,0x00,0x00,0x00,0x00,0x00,0x00,0x46}};
static const GUID kIidIAgileObject = {0x94EA2B94, 0xE9CC, 0x49E0, {0xC0,0xFF,0xEE,0x64,0xCA,0x8F,0x5B,0x90}};

typedef struct WinUiEventHandler {
  void **vtbl;
  volatile LONG ref;
  int32_t cb_id;
  int32_t arg_kind; /* 0 = none, 1 = Int32/enum/Boolean getter, 2 = Windows.Foundation.Size getter */
  int32_t arg_slot; /* args interface vtable slot of that getter */
  int32_t has_iid;  /* answer QueryInterface for `iid` (the delegate's own IID) */
  GUID iid;
} WinUiEventHandler;

typedef struct { float Width, Height; } WinUiSize;

static void eh_read_args(WinUiEventHandler *h, void *args) {
  if (!args || h->arg_slot < 6) return;
  if (h->arg_kind == 1) {
    int32_t v = 0;
    typedef HRESULT (STDMETHODCALLTYPE *pfn_get_i32)(void *, int32_t *);
    if (SUCCEEDED(((pfn_get_i32)(*(void ***)args)[h->arg_slot])(args, &v))) g_last_event_i32 = v;
  } else if (h->arg_kind == 2) {
    WinUiSize s = { 0.0f, 0.0f };
    typedef HRESULT (STDMETHODCALLTYPE *pfn_get_size)(void *, WinUiSize *);
    if (SUCCEEDED(((pfn_get_size)(*(void ***)args)[h->arg_slot])(args, &s))) {
      g_last_event_w = (double)s.Width;
      g_last_event_h = (double)s.Height;
    }
  }
}

static HRESULT STDMETHODCALLTYPE eh_qi(void *self, const GUID *riid, void **ppv) {
  if (!ppv) return E_POINTER;
  WinUiEventHandler *h = (WinUiEventHandler *)self;
  if (memcmp(riid, &kIidIUnknown, sizeof(GUID)) == 0 ||
      memcmp(riid, &kIidIAgileObject, sizeof(GUID)) == 0 ||
      (h->has_iid && memcmp(riid, &h->iid, sizeof(GUID)) == 0)) {
    InterlockedIncrement(&h->ref);
    *ppv = self;
    return S_OK;
  }
  *ppv = NULL;
  return E_NOINTERFACE;
}

static ULONG STDMETHODCALLTYPE eh_addref(void *self) {
  WinUiEventHandler *h = (WinUiEventHandler *)self;
  return (ULONG)InterlockedIncrement(&h->ref);
}

static ULONG STDMETHODCALLTYPE eh_release(void *self) {
  WinUiEventHandler *h = (WinUiEventHandler *)self;
  ULONG r = (ULONG)InterlockedDecrement(&h->ref);
  if (r == 0) free(h);
  return r;
}

static HRESULT STDMETHODCALLTYPE eh_invoke(void *self, void *sender, void *args) {
  (void)sender;
  WinUiEventHandler *h = (WinUiEventHandler *)self;
  eh_read_args(h, args);
  if (g_event_dispatch) g_event_dispatch(h->cb_id);
  return S_OK;
}

static void *kEhVtbl[4] = {
  (void *)eh_qi,
  (void *)eh_addref,
  (void *)eh_release,
  (void *)eh_invoke
};

int64_t uin_winui3_subscribe_event_args(uint64_t iface_raw, int32_t add_slot, int32_t cb_id,
                                        int32_t arg_kind, int32_t arg_slot) {
  void *iface = (void *)(uintptr_t)iface_raw;
  if (!iface || add_slot < 6) return 0;
  WinUiEventHandler *h = (WinUiEventHandler *)calloc(1, sizeof(WinUiEventHandler));
  if (!h) return 0;
  h->vtbl = kEhVtbl;
  h->ref = 1;
  h->cb_id = cb_id;
  h->arg_kind = arg_kind;
  h->arg_slot = arg_slot;
  int64_t token = 0;
  typedef HRESULT (STDMETHODCALLTYPE *pfn_add)(void *, void *, int64_t *);
  HRESULT hr = ((pfn_add)(*(void ***)iface)[add_slot])(iface, (void *)h, &token);
  eh_release(h);
  return SUCCEEDED(hr) ? token : 0;
}

int64_t uin_winui3_subscribe_event(uint64_t iface_raw, int32_t add_slot, int32_t cb_id) {
  return uin_winui3_subscribe_event_args(iface_raw, add_slot, cb_id, 0, 0);
}

/* Like uin_winui3_subscribe_event, for event sources that QueryInterface the
 * handler for its delegate IID before invoking it (Window.Closed does: without
 * it the event fails and the window never closes). `iid16` is the GUID in
 * memory layout (Guid::to_bytes). */
int64_t uin_winui3_subscribe_event_iid(uint64_t iface_raw, int32_t add_slot, int32_t cb_id,
                                       const uint8_t *iid16) {
  void *iface = (void *)(uintptr_t)iface_raw;
  if (!iface || add_slot < 6 || !iid16) return 0;
  WinUiEventHandler *h = (WinUiEventHandler *)calloc(1, sizeof(WinUiEventHandler));
  if (!h) return 0;
  h->vtbl = kEhVtbl;
  h->ref = 1;
  h->cb_id = cb_id;
  h->has_iid = 1;
  memcpy(&h->iid, iid16, sizeof(GUID));
  int64_t token = 0;
  typedef HRESULT (STDMETHODCALLTYPE *pfn_add)(void *, void *, int64_t *);
  HRESULT hr = ((pfn_add)(*(void ***)iface)[add_slot])(iface, (void *)h, &token);
  eh_release(h);
  return SUCCEEDED(hr) ? token : 0;
}

/* ---- Frame clock ---- */
static int g_frame_pending = 0;
static UINT_PTR g_frame_timer_id = 0;
static void *g_ct_statics = NULL;   /* ICompositionTargetStatics (owned) */
static int g_ct_subscribed = 0;
static int64_t g_ct_token = 0;

static double frame_now_ms(void) {
  static LARGE_INTEGER freq = {0};
  LARGE_INTEGER now;
  if (freq.QuadPart == 0) QueryPerformanceFrequency(&freq);
  QueryPerformanceCounter(&now);
  return (double)now.QuadPart * 1000.0 / (double)freq.QuadPart;
}

static void frame_fire(void) {
  g_frame_pending = 0;
  if (g_frame_dispatch) g_frame_dispatch(frame_now_ms());
}

static VOID CALLBACK frame_timer_cb(HWND h, UINT m, UINT_PTR id, DWORD t) {
  (void)h; (void)m; (void)t;
  KillTimer(NULL, id);
  if (g_frame_timer_id == id) g_frame_timer_id = 0;
  if (g_frame_pending) frame_fire();
}

static void ct_unsubscribe(void) {
  if (!g_ct_statics || !g_ct_subscribed) return;
  /* ICompositionTargetStatics::remove_Rendering (slot 7) */
  typedef HRESULT (STDMETHODCALLTYPE *pfn_remove)(void *, int64_t);
  ((pfn_remove)(*(void ***)g_ct_statics)[7])(g_ct_statics, g_ct_token);
  g_ct_subscribed = 0;
  g_ct_token = 0;
}

/* Rendering delegate (EventHandler<IInspectable>): one tick per composed
 * frame. A tick with no pending request unsubscribes, so an idle surface
 * does not keep the XAML render loop awake. */
static HRESULT STDMETHODCALLTYPE ct_invoke(void *self, void *sender, void *args) {
  (void)self; (void)sender; (void)args;
  if (g_frame_pending) {
    frame_fire();
  } else {
    ct_unsubscribe();
  }
  return S_OK;
}

static void *kCtVtbl[4] = {
  (void *)eh_qi,
  (void *)eh_addref,
  (void *)eh_release,
  (void *)ct_invoke
};

static void ct_subscribe(void) {
  if (!g_ct_statics || g_ct_subscribed) return;
  WinUiEventHandler *h = (WinUiEventHandler *)calloc(1, sizeof(WinUiEventHandler));
  if (!h) return;
  h->vtbl = kCtVtbl;
  h->ref = 1;
  int64_t token = 0;
  /* ICompositionTargetStatics::add_Rendering (slot 6) */
  typedef HRESULT (STDMETHODCALLTYPE *pfn_add)(void *, void *, int64_t *);
  HRESULT hr = ((pfn_add)(*(void ***)g_ct_statics)[6])(g_ct_statics, (void *)h, &token);
  eh_release(h);
  if (SUCCEEDED(hr)) {
    g_ct_subscribed = 1;
    g_ct_token = token;
  }
}

/* Adopt (AddRef) ICompositionTargetStatics so frames follow the display. */
void uin_winui3_frame_clock_attach(uint64_t statics_raw) {
  void *p = (void *)(uintptr_t)statics_raw;
  if (!p || g_ct_statics) return;
  typedef ULONG (STDMETHODCALLTYPE *pfn_addref)(void *);
  ((pfn_addref)(*(void ***)p)[1])(p);
  g_ct_statics = p;
}

/* 1 = CompositionTarget.Rendering, 0 = 16 ms SetTimer fallback. */
int32_t uin_winui3_frame_clock_kind(void) { return g_ct_statics ? 1 : 0; }

double uin_winui3_now_ms(void) { return frame_now_ms(); }

void uin_winui3_request_frame(void) {
  g_frame_pending = 1;
  if (g_ct_statics) {
    ct_subscribe();
    if (g_ct_subscribed) return;
  }
  if (g_frame_timer_id == 0) {
    g_frame_timer_id = SetTimer(NULL, 0, 16, frame_timer_cb);
  }
}

/* ---- Window environment hook (comctl32 subclass) ---- */
#define UIN_WINUI3_SUBCLASS_ID ((UINT_PTR)0x55493357u)

static LRESULT CALLBACK winui3_env_subclass(HWND h, UINT msg, WPARAM wp, LPARAM lp,
                                            UINT_PTR id, DWORD_PTR ref) {
  if (msg == WM_NCDESTROY) {
    RemoveWindowSubclass(h, winui3_env_subclass, id);
    return DefSubclassProc(h, msg, wp, lp);
  }
  LRESULT r = DefSubclassProc(h, msg, wp, lp);
  if (msg == WM_SETTINGCHANGE || msg == WM_THEMECHANGED ||
      msg == WM_SYSCOLORCHANGE || msg == WM_DPICHANGED) {
    g_last_event_i32 = (int32_t)msg;
    if (g_event_dispatch) g_event_dispatch((int32_t)ref);
  }
  return r;
}

int32_t uin_winui3_hook_window(uint64_t hwnd_u64, int32_t cb_id) {
  HWND hwnd = (HWND)(uintptr_t)hwnd_u64;
  if (!hwnd) return 0;
  return SetWindowSubclass(hwnd, winui3_env_subclass, UIN_WINUI3_SUBCLASS_ID,
                           (DWORD_PTR)(uint32_t)cb_id) ? 1 : 0;
}

void uin_winui3_unhook_window(uint64_t hwnd_u64) {
  HWND hwnd = (HWND)(uintptr_t)hwnd_u64;
  if (!hwnd) return;
  RemoveWindowSubclass(hwnd, winui3_env_subclass, UIN_WINUI3_SUBCLASS_ID);
}

uint32_t uin_winui3_window_dpi(uint64_t hwnd_u64) {
  HWND hwnd = (HWND)(uintptr_t)hwnd_u64;
  if (!hwnd) return 0;
  return (uint32_t)GetDpiForWindow(hwnd);
}

int32_t uin_winui3_high_contrast(void) {
  HIGHCONTRASTW hc;
  memset(&hc, 0, sizeof(hc));
  hc.cbSize = sizeof(hc);
  if (!SystemParametersInfoW(SPI_GETHIGHCONTRAST, sizeof(hc), &hc, 0)) return 0;
  return (hc.dwFlags & HCF_HIGHCONTRASTON) ? 1 : 0;
}

/* FILETIME ticks of local noon on y-m-d (CalendarDatePicker shows the local
 * date of its DateTime; noon keeps that date for every UTC offset). */
int64_t uin_winui3_local_noon_ticks(int32_t y, int32_t m, int32_t d) {
  SYSTEMTIME lt, ut;
  FILETIME ft;
  memset(&lt, 0, sizeof(lt));
  lt.wYear = (WORD)y; lt.wMonth = (WORD)m; lt.wDay = (WORD)d; lt.wHour = 12;
  if (!TzSpecificLocalTimeToSystemTime(NULL, &lt, &ut)) ut = lt;
  if (!SystemTimeToFileTime(&ut, &ft)) return 0;
  return (int64_t)(((uint64_t)ft.dwHighDateTime << 32) | ft.dwLowDateTime);
}

/* Local calendar date of FILETIME ticks as y * 10000 + m * 100 + d. */
int32_t uin_winui3_ticks_local_ymd(int64_t ticks) {
  FILETIME ft;
  SYSTEMTIME ut, lt;
  ft.dwLowDateTime = (DWORD)((uint64_t)ticks & 0xFFFFFFFFu);
  ft.dwHighDateTime = (DWORD)((uint64_t)ticks >> 32);
  if (!FileTimeToSystemTime(&ft, &ut)) return 0;
  if (!SystemTimeToTzSpecificLocalTime(NULL, &ut, &lt)) lt = ut;
  return (int32_t)lt.wYear * 10000 + (int32_t)lt.wMonth * 100 + (int32_t)lt.wDay;
}

/* ---- Image: Microsoft.UI.Xaml.Controls.Image + Media.Imaging.BitmapImage ----
 * PNG/JPEG bytes (SHCreateMemStream) or a file (SHCreateStreamOnFileEx) are
 * wrapped as a Windows.Storage.Streams.IRandomAccessStream
 * (CreateRandomAccessStreamOverStream) and decoded by
 * IBitmapSource::SetSource, then assigned through IImage::put_Source.
 * IIDs / vtable slots are WinMD-verified (Microsoft.UI.Xaml.winmd). */
#include <objbase.h>
#include <shlwapi.h>
#include <shcore.h>
#ifdef _MSC_VER
#pragma comment(lib, "shlwapi.lib")
#pragma comment(lib, "shcore.lib")
#endif

static const GUID kIidWinUiIImage = {0x220D3D8D, 0x66DE, 0x53A1, {0xA2,0x15,0xBA,0x9C,0x16,0x55,0x65,0xAB}};
static const GUID kIidWinUiIBitmapSource = {0x8424269D, 0x9B82, 0x534F, {0x8F,0xEA,0xAF,0x5B,0x5E,0xF9,0x6B,0xF2}};
static const GUID kIidWinUiIImageSource = {0x6C2038F6, 0xD6D5, 0x55E9, {0x9B,0x9E,0x08,0x2F,0x12,0xDB,0xFF,0x60}};
static const GUID kIidIRandomAccessStream = {0x905A0FE1, 0xBC53, 0x11DF, {0x8C,0x49,0x00,0x1E,0x4F,0xC6,0x86,0xDA}};

typedef HRESULT (STDMETHODCALLTYPE *winui3_pfn_qi)(void *, const GUID *, void **);
typedef ULONG (STDMETHODCALLTYPE *winui3_pfn_release)(void *);
typedef HRESULT (STDMETHODCALLTYPE *winui3_pfn_ptr_arg)(void *, void *);
typedef HRESULT (STDMETHODCALLTYPE *winui3_pfn_i32_arg)(void *, int32_t);

static HRESULT winui3_com_qi(void *obj, const GUID *iid, void **out) {
  *out = NULL;
  if (!obj) return E_POINTER;
  return ((winui3_pfn_qi)(*(void ***)obj)[0])(obj, iid, out);
}

static void winui3_com_release(void *obj) {
  if (obj) ((winui3_pfn_release)(*(void ***)obj)[2])(obj);
}

/* IImage::put_Source (slot 7) with `source` (an IImageSource or NULL). */
static HRESULT winui3_image_put_source(void *image, void *source) {
  void *img = NULL;
  HRESULT hr = winui3_com_qi(image, &kIidWinUiIImage, &img);
  if (SUCCEEDED(hr)) hr = ((winui3_pfn_ptr_arg)(*(void ***)img)[7])(img, source);
  winui3_com_release(img);
  return hr;
}

static HRESULT winui3_image_set_from_istream(void *image, void *bitmap, IStream *stm) {
  void *ras = NULL, *bs = NULL, *isrc = NULL;
  HRESULT hr = CreateRandomAccessStreamOverStream(stm, BSOS_DEFAULT, &kIidIRandomAccessStream, &ras);
  if (SUCCEEDED(hr)) hr = winui3_com_qi(bitmap, &kIidWinUiIBitmapSource, &bs);
  /* IBitmapSource::SetSource(IRandomAccessStream) is slot 8. */
  if (SUCCEEDED(hr)) hr = ((winui3_pfn_ptr_arg)(*(void ***)bs)[8])(bs, ras);
  if (SUCCEEDED(hr)) hr = winui3_com_qi(bitmap, &kIidWinUiIImageSource, &isrc);
  if (SUCCEEDED(hr)) hr = winui3_image_put_source(image, isrc);
  winui3_com_release(isrc);
  winui3_com_release(bs);
  winui3_com_release(ras);
  return hr;
}

int32_t uin_winui3_image_set_bytes(uint64_t image_raw, uint64_t bitmap_raw,
                                   moonbit_bytes_t data, int32_t len) {
  void *image = (void *)(uintptr_t)image_raw;
  void *bitmap = (void *)(uintptr_t)bitmap_raw;
  if (!image || !bitmap || !data || len <= 0) return (int32_t)E_INVALIDARG;
  IStream *stm = SHCreateMemStream((const BYTE *)data, (UINT)len);
  if (!stm) return (int32_t)E_OUTOFMEMORY;
  HRESULT hr = winui3_image_set_from_istream(image, bitmap, stm);
  stm->lpVtbl->Release(stm);
  return (int32_t)hr;
}

int32_t uin_winui3_image_set_file(uint64_t image_raw, uint64_t bitmap_raw,
                                  moonbit_string_t path, int32_t len) {
  void *image = (void *)(uintptr_t)image_raw;
  void *bitmap = (void *)(uintptr_t)bitmap_raw;
  if (!image || !bitmap || !path || len <= 0 || len > 32767) return (int32_t)E_INVALIDARG;
  wchar_t *wpath = (wchar_t *)malloc(((size_t)len + 1) * sizeof(wchar_t));
  if (!wpath) return (int32_t)E_OUTOFMEMORY;
  memcpy(wpath, path, (size_t)len * sizeof(wchar_t));
  wpath[len] = 0;
  IStream *stm = NULL;
  HRESULT hr = SHCreateStreamOnFileEx(wpath, STGM_READ | STGM_SHARE_DENY_WRITE,
                                      FILE_ATTRIBUTE_NORMAL, FALSE, NULL, &stm);
  free(wpath);
  if (FAILED(hr)) return (int32_t)hr;
  hr = winui3_image_set_from_istream(image, bitmap, stm);
  stm->lpVtbl->Release(stm);
  return (int32_t)hr;
}

int32_t uin_winui3_image_clear(uint64_t image_raw) {
  return (int32_t)winui3_image_put_source((void *)(uintptr_t)image_raw, NULL);
}

/* IImage::put_Stretch (slot 9): None 0, Fill 1, Uniform 2, UniformToFill 3. */
int32_t uin_winui3_image_set_stretch(uint64_t image_raw, int32_t stretch) {
  void *img = NULL;
  HRESULT hr = winui3_com_qi((void *)(uintptr_t)image_raw, &kIidWinUiIImage, &img);
  if (SUCCEEDED(hr)) hr = ((winui3_pfn_i32_arg)(*(void ***)img)[9])(img, stretch);
  winui3_com_release(img);
  return (int32_t)hr;
}

/* ---- Motion presentation: UIElement.TransformMatrix facade ----
 * IUIElement::put_TransformMatrix is WinMD-verified vtable slot 102
 * (Windows.Foundation.Numerics.Matrix4x4, row-vector convention). The 2D
 * affine x' = a x + c y + e, y' = b x + d y + f maps to M11 = a, M12 = b,
 * M21 = c, M22 = d, M41 = e, M42 = f. Composition-backed: no layout pass. */
typedef struct { float m[16]; } WinUiMatrix4x4;

int32_t uin_winui3_set_transform_matrix(uint64_t el_raw, double a, double b, double c,
                                        double d, double e, double f) {
  void *el = (void *)(uintptr_t)el_raw;
  if (!el) return (int32_t)E_POINTER;
  WinUiMatrix4x4 mx;
  memset(&mx, 0, sizeof(mx));
  mx.m[0] = (float)a;  mx.m[1] = (float)b;
  mx.m[4] = (float)c;  mx.m[5] = (float)d;
  mx.m[10] = 1.0f;
  mx.m[12] = (float)e; mx.m[13] = (float)f;
  mx.m[15] = 1.0f;
  typedef HRESULT (STDMETHODCALLTYPE *pfn_put_matrix)(void *, WinUiMatrix4x4);
  return (int32_t)((pfn_put_matrix)(*(void ***)el)[102])(el, mx);
}

#else
void uin_winui3_scb_set_color(uint64_t scb_raw, uint8_t a, uint8_t r, uint8_t g, uint8_t b) {
  (void)scb_raw; (void)a; (void)r; (void)g; (void)b;
}
void uin_winui3_textblock_set_font_weight(uint64_t tb_raw, uint16_t weight) {
  (void)tb_raw; (void)weight;
}
void uin_winui3_window_resize(uint64_t hwnd_u64, int32_t w, int32_t h) {
  (void)hwnd_u64; (void)w; (void)h;
}
int64_t uin_winui3_subscribe_event_args(uint64_t iface_raw, int32_t add_slot, int32_t cb_id,
                                        int32_t arg_kind, int32_t arg_slot) {
  (void)iface_raw; (void)add_slot; (void)cb_id; (void)arg_kind; (void)arg_slot; return 0;
}
int64_t uin_winui3_subscribe_event(uint64_t iface_raw, int32_t add_slot, int32_t cb_id) {
  (void)iface_raw; (void)add_slot; (void)cb_id; return 0;
}

int64_t uin_winui3_subscribe_event_iid(uint64_t iface_raw, int32_t add_slot, int32_t cb_id,
                                       const uint8_t *iid16) {
  (void)iface_raw; (void)add_slot; (void)cb_id; (void)iid16;
  return 0;
}
void uin_winui3_request_frame(void) {}
void uin_winui3_frame_clock_attach(uint64_t statics_raw) { (void)statics_raw; }
int32_t uin_winui3_frame_clock_kind(void) { return 0; }
double uin_winui3_now_ms(void) { return 0.0; }
int32_t uin_winui3_hook_window(uint64_t hwnd_u64, int32_t cb_id) {
  (void)hwnd_u64; (void)cb_id; return 0;
}
void uin_winui3_unhook_window(uint64_t hwnd_u64) { (void)hwnd_u64; }
uint32_t uin_winui3_window_dpi(uint64_t hwnd_u64) { (void)hwnd_u64; return 0; }
int32_t uin_winui3_high_contrast(void) { return 0; }
int64_t uin_winui3_local_noon_ticks(int32_t y, int32_t m, int32_t d) {
  (void)y; (void)m; (void)d; return 0;
}
int32_t uin_winui3_ticks_local_ymd(int64_t ticks) { (void)ticks; return 0; }
/* Image: no XAML off Windows (E_NOTIMPL). */
int32_t uin_winui3_image_set_bytes(uint64_t image_raw, uint64_t bitmap_raw,
                                   moonbit_bytes_t data, int32_t len) {
  (void)image_raw; (void)bitmap_raw; (void)data; (void)len;
  return (int32_t)0x80004001;
}
int32_t uin_winui3_image_set_file(uint64_t image_raw, uint64_t bitmap_raw,
                                  moonbit_string_t path, int32_t len) {
  (void)image_raw; (void)bitmap_raw; (void)path; (void)len;
  return (int32_t)0x80004001;
}
int32_t uin_winui3_image_clear(uint64_t image_raw) { (void)image_raw; return (int32_t)0x80004001; }
int32_t uin_winui3_set_transform_matrix(uint64_t el_raw, double a, double b, double c,
                                        double d, double e, double f) {
  (void)el_raw; (void)a; (void)b; (void)c; (void)d; (void)e; (void)f;
  return (int32_t)0x80004001;
}
int32_t uin_winui3_image_set_stretch(uint64_t image_raw, int32_t stretch) {
  (void)image_raw; (void)stretch;
  return (int32_t)0x80004001;
}

#endif