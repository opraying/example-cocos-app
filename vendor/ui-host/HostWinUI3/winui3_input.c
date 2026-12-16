/* XAML routed pointer / key events for `input_enabled` nodes
 * (`winui3_input.mbt`). A handler is a WinRT delegate (IUnknown +
 * IAgileObject + the delegate IID) whose Invoke reads the event args through
 * their WinMD vtable slots into globals, dispatches the node's callback id
 * through the shared event dispatcher, and marks the event handled when the
 * callback took it. */
#include <moonbit.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#ifdef _WIN32
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>

extern void uin_winui3_dispatch_event(int32_t cb_id);

static const GUID kInIidIUnknown = {0x00000000, 0x0000, 0x0000, {0xC0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x46}};
static const GUID kInIidIAgileObject = {0x94EA2B94, 0xE9CC, 0x49E0, {0xC0, 0xFF, 0xEE, 0x64, 0xCA, 0x8F, 0x5B, 0x90}};
/* Microsoft.UI.Xaml.Input.PointerEventHandler / KeyEventHandler */
static const GUID kIidPointerEventHandler = {0xA48A71E1, 0x8BB4, 0x5597, {0x9E, 0x31, 0x90, 0x3A, 0x3F, 0x6A, 0x04, 0xFB}};
static const GUID kIidKeyEventHandler = {0xDB68E7CC, 0x9A2B, 0x527D, {0x99, 0x89, 0x25, 0x28, 0x4D, 0xAC, 0xCC, 0x03}};
/* Microsoft.UI.Xaml.RoutedEventHandler (GotFocus / LostFocus) */
static const GUID kIidRoutedEventHandler = {0xDAE23D85, 0x69CA, 0x5BDF, {0x80, 0x5B, 0x61, 0x61, 0xA3, 0xA2, 0x15, 0xCC}};

/* WinMD vtable slots. */
enum {
  SLOT_PRA_GET_POINTER = 6,       /* IPointerRoutedEventArgs */
  SLOT_PRA_GET_KEY_MODIFIERS = 7,
  SLOT_RA_PUT_HANDLED = 9,        /* IPointerRoutedEventArgs / IKeyRoutedEventArgs */
  SLOT_PRA_GET_CURRENT_POINT = 11,
  SLOT_PP_GET_POINTER_DEVICE_TYPE = 8, /* IPointerPoint */
  SLOT_PP_GET_POSITION = 10,
  SLOT_PP_GET_PROPERTIES = 11,
  SLOT_PP_GET_TIMESTAMP = 12,
  SLOT_PPP_IS_HORIZONTAL_WHEEL = 10, /* IPointerPointProperties */
  SLOT_PPP_IS_LEFT = 13,
  SLOT_PPP_IS_MIDDLE = 14,
  SLOT_PPP_IS_RIGHT = 16,
  SLOT_PPP_WHEEL_DELTA = 19,
  SLOT_KRA_GET_KEY = 6,           /* IKeyRoutedEventArgs */
  SLOT_KRA_GET_KEY_STATUS = 7,
  SLOT_UIE_CAPTURE_POINTER = 212, /* IUIElement */
};

typedef struct { float X, Y; } UinInPoint;
typedef struct {
  uint32_t RepeatCount;
  uint32_t ScanCode;
  uint8_t IsExtendedKey, IsMenuKeyDown, WasKeyDown, IsKeyReleased;
} UinInKeyStatus;

typedef HRESULT(STDMETHODCALLTYPE *pfn_get_ptr)(void *, void **);
typedef HRESULT(STDMETHODCALLTYPE *pfn_get_u32)(void *, uint32_t *);
typedef HRESULT(STDMETHODCALLTYPE *pfn_get_i32)(void *, int32_t *);
typedef HRESULT(STDMETHODCALLTYPE *pfn_get_u64)(void *, uint64_t *);
typedef HRESULT(STDMETHODCALLTYPE *pfn_get_bool)(void *, uint8_t *);
typedef HRESULT(STDMETHODCALLTYPE *pfn_get_point)(void *, UinInPoint *);
typedef HRESULT(STDMETHODCALLTYPE *pfn_put_bool)(void *, uint8_t);
typedef HRESULT(STDMETHODCALLTYPE *pfn_current_point)(void *, void *, void **);
typedef HRESULT(STDMETHODCALLTYPE *pfn_key_status)(void *, UinInKeyStatus *);
typedef HRESULT(STDMETHODCALLTYPE *pfn_capture)(void *, void *, uint8_t *);
typedef ULONG(STDMETHODCALLTYPE *pfn_release)(void *);

#define VT(o, s) ((*(void ***)(o))[s])

static void in_release(void *o) {
  if (o) ((pfn_release)VT(o, 2))(o);
}

static double g_in_x, g_in_y, g_in_time_ms;
static int32_t g_in_mods, g_in_buttons, g_in_wheel, g_in_hwheel, g_in_device;
static int32_t g_key_vk, g_key_char, g_key_repeat;
static void *g_in_pointer; /* IPointer of the event being dispatched */
static int g_in_handled;

typedef struct UinInputHandler {
  void **vtbl;
  volatile LONG ref;
  int32_t cb_id;
  int32_t kind; /* 1 = pointer, 2 = key, 3 = routed (no args) */
  void *elem;   /* IUIElement the positions are relative to (not owned) */
} UinInputHandler;

static HRESULT STDMETHODCALLTYPE ih_qi(void *self, const GUID *riid, void **ppv) {
  UinInputHandler *h = (UinInputHandler *)self;
  if (!ppv) return E_POINTER;
  const GUID *own = h->kind == 1 ? &kIidPointerEventHandler
                  : h->kind == 2 ? &kIidKeyEventHandler
                                 : &kIidRoutedEventHandler;
  if (memcmp(riid, &kInIidIUnknown, sizeof(GUID)) == 0 ||
      memcmp(riid, &kInIidIAgileObject, sizeof(GUID)) == 0 ||
      memcmp(riid, own, sizeof(GUID)) == 0) {
    InterlockedIncrement(&h->ref);
    *ppv = self;
    return S_OK;
  }
  *ppv = NULL;
  return E_NOINTERFACE;
}

static ULONG STDMETHODCALLTYPE ih_addref(void *self) {
  return (ULONG)InterlockedIncrement(&((UinInputHandler *)self)->ref);
}

static ULONG STDMETHODCALLTYPE ih_release(void *self) {
  UinInputHandler *h = (UinInputHandler *)self;
  ULONG r = (ULONG)InterlockedDecrement(&h->ref);
  if (r == 0) free(h);
  return r;
}

static int32_t in_mods_from_keys(void) {
  int32_t m = 0;
  if (GetKeyState(VK_SHIFT) < 0) m |= 1;
  if (GetKeyState(VK_CONTROL) < 0) m |= 2;
  if (GetKeyState(VK_MENU) < 0) m |= 4;
  if (GetKeyState(VK_LWIN) < 0 || GetKeyState(VK_RWIN) < 0) m |= 8;
  return m;
}

static void read_pointer(UinInputHandler *h, void *args) {
  uint32_t vmods = 0;
  g_in_x = g_in_y = 0.0;
  g_in_buttons = g_in_wheel = g_in_hwheel = 0;
  g_in_device = 2;
  g_in_time_ms = 0.0;
  if (SUCCEEDED(((pfn_get_u32)VT(args, SLOT_PRA_GET_KEY_MODIFIERS))(args, &vmods))) {
    /* VirtualKeyModifiers: Control 1, Menu 2, Shift 4, Windows 8. */
    g_in_mods = ((vmods & 4) ? 1 : 0) | ((vmods & 1) ? 2 : 0) | ((vmods & 2) ? 4 : 0) | ((vmods & 8) ? 8 : 0);
  } else {
    g_in_mods = in_mods_from_keys();
  }
  void *pt = NULL;
  if (SUCCEEDED(((pfn_current_point)VT(args, SLOT_PRA_GET_CURRENT_POINT))(args, h->elem, &pt)) && pt) {
    UinInPoint pos = {0.0f, 0.0f};
    uint64_t ts = 0;
    int32_t dev = 2;
    if (SUCCEEDED(((pfn_get_point)VT(pt, SLOT_PP_GET_POSITION))(pt, &pos))) {
      g_in_x = pos.X;
      g_in_y = pos.Y;
    }
    if (SUCCEEDED(((pfn_get_u64)VT(pt, SLOT_PP_GET_TIMESTAMP))(pt, &ts))) g_in_time_ms = (double)ts / 1000.0;
    if (SUCCEEDED(((pfn_get_i32)VT(pt, SLOT_PP_GET_POINTER_DEVICE_TYPE))(pt, &dev))) g_in_device = dev;
    void *props = NULL;
    if (SUCCEEDED(((pfn_get_ptr)VT(pt, SLOT_PP_GET_PROPERTIES))(pt, &props)) && props) {
      uint8_t b = 0;
      if (SUCCEEDED(((pfn_get_bool)VT(props, SLOT_PPP_IS_LEFT))(props, &b)) && b) g_in_buttons |= 1;
      b = 0;
      if (SUCCEEDED(((pfn_get_bool)VT(props, SLOT_PPP_IS_RIGHT))(props, &b)) && b) g_in_buttons |= 2;
      b = 0;
      if (SUCCEEDED(((pfn_get_bool)VT(props, SLOT_PPP_IS_MIDDLE))(props, &b)) && b) g_in_buttons |= 4;
      int32_t delta = 0;
      if (SUCCEEDED(((pfn_get_i32)VT(props, SLOT_PPP_WHEEL_DELTA))(props, &delta))) g_in_wheel = delta;
      b = 0;
      if (SUCCEEDED(((pfn_get_bool)VT(props, SLOT_PPP_IS_HORIZONTAL_WHEEL))(props, &b))) g_in_hwheel = b ? 1 : 0;
      in_release(props);
    }
    in_release(pt);
  }
  g_in_pointer = NULL;
  ((pfn_get_ptr)VT(args, SLOT_PRA_GET_POINTER))(args, &g_in_pointer);
}

static void read_key(void *args) {
  int32_t vk = 0;
  UinInKeyStatus st;
  memset(&st, 0, sizeof(st));
  ((pfn_get_i32)VT(args, SLOT_KRA_GET_KEY))(args, &vk);
  ((pfn_key_status)VT(args, SLOT_KRA_GET_KEY_STATUS))(args, &st);
  g_key_vk = vk;
  g_key_repeat = st.WasKeyDown ? 1 : 0;
  g_in_mods = in_mods_from_keys();
  g_key_char = 0;
  BYTE ks[256];
  if (GetKeyboardState(ks)) {
    /* The character without Ctrl / Alt (so Ctrl+= still reads "="). */
    ks[VK_CONTROL] = ks[VK_LCONTROL] = ks[VK_RCONTROL] = 0;
    ks[VK_MENU] = ks[VK_LMENU] = ks[VK_RMENU] = 0;
    WCHAR buf[4];
    int n = ToUnicode((UINT)vk, st.ScanCode, ks, buf, 4, 4 /* keep keyboard state */);
    if (n == 1 && buf[0] >= 0x20 && buf[0] != 0x7F) g_key_char = buf[0];
  }
}

static HRESULT STDMETHODCALLTYPE ih_invoke(void *self, void *sender, void *args) {
  (void)sender;
  UinInputHandler *h = (UinInputHandler *)self;
  if (!args) return S_OK;
  InterlockedIncrement(&h->ref);
  if (h->kind == 1) read_pointer(h, args);
  else if (h->kind == 2) read_key(args);
  g_in_handled = 0;
  uin_winui3_dispatch_event(h->cb_id);
  if (g_in_handled && h->kind != 3) ((pfn_put_bool)VT(args, SLOT_RA_PUT_HANDLED))(args, 1);
  if (h->kind == 1) {
    in_release(g_in_pointer);
    g_in_pointer = NULL;
  }
  ih_release(h);
  return S_OK;
}

static void *kIhVtbl[4] = {(void *)ih_qi, (void *)ih_addref, (void *)ih_release, (void *)ih_invoke};

/* Subscribe a pointer (`kind` 1), key (2) or focus (3) handler at `add_slot` of the
 * element's IUIElement; returns the registration token (0 = failed). */
MOONBIT_FFI_EXPORT int64_t uin_winui3_subscribe_input(uint64_t elem_raw, int32_t add_slot,
                                                      int32_t cb_id, int32_t kind) {
  void *elem = (void *)(uintptr_t)elem_raw;
  if (!elem) return 0;
  UinInputHandler *h = (UinInputHandler *)calloc(1, sizeof(UinInputHandler));
  if (!h) return 0;
  h->vtbl = kIhVtbl;
  h->ref = 1;
  h->cb_id = cb_id;
  h->kind = kind;
  h->elem = elem;
  int64_t token = 0;
  typedef HRESULT(STDMETHODCALLTYPE * pfn_add)(void *, void *, int64_t *);
  HRESULT hr = ((pfn_add)VT(elem, add_slot))(elem, (void *)h, &token);
  ih_release(h);
  return SUCCEEDED(hr) ? token : 0;
}

MOONBIT_FFI_EXPORT void uin_winui3_unsubscribe_input(uint64_t elem_raw, int32_t remove_slot, int64_t token) {
  void *elem = (void *)(uintptr_t)elem_raw;
  if (!elem || !token) return;
  typedef HRESULT(STDMETHODCALLTYPE * pfn_remove)(void *, int64_t);
  ((pfn_remove)VT(elem, remove_slot))(elem, token);
}

/* Capture the pointer of the event being dispatched to `elem`. */
MOONBIT_FFI_EXPORT int32_t uin_winui3_capture_input_pointer(uint64_t elem_raw) {
  void *elem = (void *)(uintptr_t)elem_raw;
  uint8_t ok = 0;
  if (!elem || !g_in_pointer) return 0;
  ((pfn_capture)VT(elem, SLOT_UIE_CAPTURE_POINTER))(elem, g_in_pointer, &ok);
  return ok;
}

MOONBIT_FFI_EXPORT void uin_winui3_input_set_handled(void) { g_in_handled = 1; }
MOONBIT_FFI_EXPORT double uin_winui3_input_x(void) { return g_in_x; }
MOONBIT_FFI_EXPORT double uin_winui3_input_y(void) { return g_in_y; }
MOONBIT_FFI_EXPORT double uin_winui3_input_time_ms(void) { return g_in_time_ms; }
MOONBIT_FFI_EXPORT int32_t uin_winui3_input_mods(void) { return g_in_mods; }
MOONBIT_FFI_EXPORT int32_t uin_winui3_input_buttons(void) { return g_in_buttons; }
MOONBIT_FFI_EXPORT int32_t uin_winui3_input_wheel(void) { return g_in_wheel; }
MOONBIT_FFI_EXPORT int32_t uin_winui3_input_hwheel(void) { return g_in_hwheel; }
MOONBIT_FFI_EXPORT int32_t uin_winui3_input_device(void) { return g_in_device; }
MOONBIT_FFI_EXPORT int32_t uin_winui3_key_vk(void) { return g_key_vk; }
MOONBIT_FFI_EXPORT int32_t uin_winui3_key_char(void) { return g_key_char; }
MOONBIT_FFI_EXPORT int32_t uin_winui3_key_repeat(void) { return g_key_repeat; }
#else
MOONBIT_FFI_EXPORT int64_t uin_winui3_subscribe_input(uint64_t e, int32_t s, int32_t c, int32_t k) { (void)e; (void)s; (void)c; (void)k; return 0; }
MOONBIT_FFI_EXPORT void uin_winui3_unsubscribe_input(uint64_t e, int32_t s, int64_t t) { (void)e; (void)s; (void)t; }
MOONBIT_FFI_EXPORT int32_t uin_winui3_capture_input_pointer(uint64_t e) { (void)e; return 0; }
MOONBIT_FFI_EXPORT void uin_winui3_input_set_handled(void) {}
MOONBIT_FFI_EXPORT double uin_winui3_input_x(void) { return 0.0; }
MOONBIT_FFI_EXPORT double uin_winui3_input_y(void) { return 0.0; }
MOONBIT_FFI_EXPORT double uin_winui3_input_time_ms(void) { return 0.0; }
MOONBIT_FFI_EXPORT int32_t uin_winui3_input_mods(void) { return 0; }
MOONBIT_FFI_EXPORT int32_t uin_winui3_input_buttons(void) { return 0; }
MOONBIT_FFI_EXPORT int32_t uin_winui3_input_wheel(void) { return 0; }
MOONBIT_FFI_EXPORT int32_t uin_winui3_input_hwheel(void) { return 0; }
MOONBIT_FFI_EXPORT int32_t uin_winui3_input_device(void) { return 0; }
MOONBIT_FFI_EXPORT int32_t uin_winui3_key_vk(void) { return 0; }
MOONBIT_FFI_EXPORT int32_t uin_winui3_key_char(void) { return 0; }
MOONBIT_FFI_EXPORT int32_t uin_winui3_key_repeat(void) { return 0; }
#endif