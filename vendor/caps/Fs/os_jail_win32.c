#if defined(_WIN32)
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#include <errno.h>
#include <moonbit.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#ifndef ELOOP
#define ELOOP 40
#endif
#ifndef EISDIR
#define EISDIR 21
#endif

static void write_i32_le(uint8_t *dst, int32_t v) {
  uint32_t u = (uint32_t)v;
  dst[0] = (uint8_t)(u & 0xFFu);
  dst[1] = (uint8_t)((u >> 8) & 0xFFu);
  dst[2] = (uint8_t)((u >> 16) & 0xFFu);
  dst[3] = (uint8_t)((u >> 24) & 0xFFu);
}

static size_t bytes_trimmed_len(moonbit_bytes_t b) {
  size_t n = (size_t)Moonbit_array_length(b);
  if (n > 0 && ((const uint8_t *)b)[n - 1] == 0) n--;
  return n;
}

typedef struct {
  wchar_t *ptr;
  wchar_t buf[MAX_PATH * 2];
} caps_wstr_t;

static void caps_wstr_free(caps_wstr_t *ws) {
  if (ws->ptr && ws->ptr != ws->buf) {
    free(ws->ptr);
  }
  ws->ptr = NULL;
}

static int caps_wstr_from_utf8(caps_wstr_t *ws, const char *s, size_t len) {
  ws->ptr = NULL;
  if (len > 0 && memchr(s, 0, len) != NULL) {
    return -EINVAL;
  }
  if (len == 0) {
    ws->buf[0] = L'\0';
    ws->ptr = ws->buf;
    return 0;
  }
  int n = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, s, (int)len, NULL, 0);
  if (n <= 0) {
    return -EINVAL;
  }
  size_t cap = sizeof(ws->buf) / sizeof(ws->buf[0]);
  wchar_t *dst = ((size_t)n + 1 <= cap)
                     ? ws->buf
                     : (wchar_t *)malloc(((size_t)n + 1) * sizeof(wchar_t));
  if (!dst) {
    return -ENOMEM;
  }
  MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, s, (int)len, dst, n);
  dst[n] = L'\0';
  ws->ptr = dst;
  return 0;
}

static int caps_wstr_from_bytes(caps_wstr_t *ws, moonbit_bytes_t b) {
  size_t len = bytes_trimmed_len(b);
  return caps_wstr_from_utf8(ws, (const char *)b, len);
}

static int validate_rel_segments_utf8(const char *rel, size_t len, int allow_empty) {
  if (len == 0) {
    return allow_empty ? 0 : -EINVAL;
  }
  if (rel[0] == '/' || rel[0] == '\\') {
    return -EPERM;
  }
  for (size_t i = 0; i < len; i++) {
    if (rel[i] == ':') {
      return -EPERM;
    }
  }
  size_t i = 0;
  int has_seg = 0;
  while (i < len) {
    while (i < len && (rel[i] == '/' || rel[i] == '\\')) i++;
    if (i >= len) break;
    size_t start = i;
    while (i < len && rel[i] != '/' && rel[i] != '\\') i++;
    size_t slen = i - start;
    if ((slen == 1 && rel[start] == '.') ||
        (slen == 2 && rel[start] == '.' && rel[start + 1] == '.')) {
      return -EPERM;
    }
    has_seg = 1;
  }
  if (!has_seg && !allow_empty) {
    return -EINVAL;
  }
  return 0;
}

static int join_win_path_wstr(
    caps_wstr_t *ws,
    moonbit_bytes_t root_b,
    moonbit_bytes_t rel_b,
    int allow_empty_rel) {
  ws->ptr = NULL;
  size_t rlen = bytes_trimmed_len(root_b);
  size_t llen = bytes_trimmed_len(rel_b);
  if ((rlen > 0 && memchr(root_b, 0, rlen) != NULL) ||
      (llen > 0 && memchr(rel_b, 0, llen) != NULL)) {
    return -EINVAL;
  }
  if (rlen == 0) {
    return -EINVAL;
  }
  int vrc = validate_rel_segments_utf8((const char *)rel_b, llen, allow_empty_rel);
  if (vrc < 0) {
    return vrc;
  }
  char stack_buf[1024];
  size_t need = rlen + 1 + llen + 1;
  char *buf = (need <= sizeof(stack_buf)) ? stack_buf : (char *)malloc(need);
  if (!buf) {
    return -ENOMEM;
  }
  memcpy(buf, root_b, rlen);
  size_t pos = rlen;
  while (pos > 3 && (buf[pos - 1] == '\\' || buf[pos - 1] == '/')) {
    pos--;
  }
  const char *rel_u8 = (const char *)rel_b;
  size_t i = 0;
  while (i < llen) {
    while (i < llen && (rel_u8[i] == '/' || rel_u8[i] == '\\')) i++;
    if (i >= llen) break;
    buf[pos++] = '\\';
    while (i < llen && rel_u8[i] != '/' && rel_u8[i] != '\\') {
      buf[pos++] = rel_u8[i++];
    }
  }
  buf[pos] = '\0';
  int rc = caps_wstr_from_utf8(ws, buf, pos);
  if (buf != stack_buf) {
    free(buf);
  }
  return rc;
}

static int win32_err_to_neg_errno(DWORD err) {
  switch (err) {
    case ERROR_FILE_NOT_FOUND:
    case ERROR_PATH_NOT_FOUND:
      return -ENOENT;
    case ERROR_ACCESS_DENIED:
    case ERROR_SHARING_VIOLATION:
      return -EACCES;
    case ERROR_CANT_ACCESS_FILE:
    case ERROR_REPARSE_TAG_INVALID:
    case ERROR_REPARSE_TAG_MISMATCH:
      return -ELOOP;
    case ERROR_INVALID_NAME:
    case ERROR_BAD_PATHNAME:
      return -EINVAL;
    default:
      return -EIO;
  }
}

static int get_final_path_wstr(HANDLE h, caps_wstr_t *ws, DWORD *out_len) {
  ws->ptr = NULL;
  DWORD cap = (DWORD)(sizeof(ws->buf) / sizeof(ws->buf[0]));
  DWORD n = GetFinalPathNameByHandleW(h, ws->buf, cap, FILE_NAME_NORMALIZED);
  if (n == 0) {
    return win32_err_to_neg_errno(GetLastError());
  }
  if (n < cap) {
    ws->ptr = ws->buf;
    *out_len = n;
    return 0;
  }
  wchar_t *dyn = (wchar_t *)malloc(((size_t)n + 1) * sizeof(wchar_t));
  if (!dyn) {
    return -ENOMEM;
  }
  DWORD n2 = GetFinalPathNameByHandleW(h, dyn, n + 1, FILE_NAME_NORMALIZED);
  if (n2 == 0 || n2 > n) {
    free(dyn);
    return -EINVAL;
  }
  ws->ptr = dyn;
  *out_len = n2;
  return 0;
}

static int check_no_reparse_and_under_root(
    const wchar_t *root_w,
    const wchar_t *full_w,
    int must_exist) {
  HANDLE hroot = CreateFileW(
      root_w,
      0,
      FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
      NULL,
      OPEN_EXISTING,
      FILE_FLAG_BACKUP_SEMANTICS | FILE_FLAG_OPEN_REPARSE_POINT,
      NULL);
  if (hroot == INVALID_HANDLE_VALUE) {
    return win32_err_to_neg_errno(GetLastError());
  }
  BY_HANDLE_FILE_INFORMATION info;
  if (!GetFileInformationByHandle(hroot, &info) ||
      (info.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT) != 0 ||
      (info.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) == 0) {
    CloseHandle(hroot);
    return -ELOOP;
  }
  caps_wstr_t root_canon;
  DWORD rlen = 0;
  int rrc = get_final_path_wstr(hroot, &root_canon, &rlen);
  CloseHandle(hroot);
  if (rrc < 0) {
    return rrc;
  }

  /* Also walk every existing prefix segment between root_w and full_w so an
   * intermediate directory symlink/junction cannot escape! */
  size_t rw_len = wcslen(root_w);
  while (rw_len > 3 && (root_w[rw_len - 1] == L'\\' || root_w[rw_len - 1] == L'/')) {
    rw_len--;
  }
  size_t fw_len = wcslen(full_w);
  if (fw_len > rw_len) {
    caps_wstr_t tmp_ws;
    tmp_ws.ptr = NULL;
    size_t cap = sizeof(tmp_ws.buf) / sizeof(tmp_ws.buf[0]);
    wchar_t *tmp = (fw_len + 1 <= cap)
                       ? tmp_ws.buf
                       : (wchar_t *)malloc((fw_len + 1) * sizeof(wchar_t));
    if (!tmp) {
      caps_wstr_free(&root_canon);
      return -ENOMEM;
    }
    tmp_ws.ptr = tmp;
    memcpy(tmp, full_w, (fw_len + 1) * sizeof(wchar_t));
    for (size_t k = rw_len + 1; k <= fw_len; k++) {
      if (tmp[k] == L'\\' || tmp[k] == L'\0') {
        wchar_t saved = tmp[k];
        tmp[k] = L'\0';
        DWORD seg_attrs = GetFileAttributesW(tmp);
        tmp[k] = saved;
        if (seg_attrs == INVALID_FILE_ATTRIBUTES) {
          if (saved == L'\0' && must_exist) {
            DWORD e = GetLastError();
            caps_wstr_free(&tmp_ws);
            caps_wstr_free(&root_canon);
            return win32_err_to_neg_errno(e);
          }
          break;
        }
        if ((seg_attrs & FILE_ATTRIBUTE_REPARSE_POINT) != 0) {
          caps_wstr_free(&tmp_ws);
          caps_wstr_free(&root_canon);
          return -ELOOP;
        }
      }
    }
    caps_wstr_free(&tmp_ws);
  }

  DWORD attrs = GetFileAttributesW(full_w);
  if (attrs == INVALID_FILE_ATTRIBUTES) {
    DWORD e = GetLastError();
    caps_wstr_free(&root_canon);
    if (must_exist) return win32_err_to_neg_errno(e);
    return 0;
  }
  if ((attrs & FILE_ATTRIBUTE_REPARSE_POINT) != 0) {
    caps_wstr_free(&root_canon);
    return -ELOOP;
  }
  HANDLE hf = CreateFileW(
      full_w,
      0,
      FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
      NULL,
      OPEN_EXISTING,
      FILE_FLAG_BACKUP_SEMANTICS | FILE_FLAG_OPEN_REPARSE_POINT,
      NULL);
  if (hf == INVALID_HANDLE_VALUE) {
    DWORD e = GetLastError();
    caps_wstr_free(&root_canon);
    return win32_err_to_neg_errno(e);
  }
  caps_wstr_t file_canon;
  DWORD flen = 0;
  int frc = get_final_path_wstr(hf, &file_canon, &flen);
  CloseHandle(hf);
  if (frc < 0) {
    caps_wstr_free(&root_canon);
    return frc;
  }
  int ok = (_wcsnicmp(file_canon.ptr, root_canon.ptr, rlen) == 0 &&
            (file_canon.ptr[rlen] == L'\0' || file_canon.ptr[rlen] == L'\\'));
  caps_wstr_free(&file_canon);
  caps_wstr_free(&root_canon);
  return ok ? 0 : -EPERM;
}

static int ensure_parent_dirs_win(const wchar_t *root_w, const wchar_t *full_w) {
  size_t rlen = wcslen(root_w);
  while (rlen > 3 && (root_w[rlen - 1] == L'\\' || root_w[rlen - 1] == L'/')) {
    rlen--;
  }
  size_t len = wcslen(full_w);
  caps_wstr_t tmp_ws;
  tmp_ws.ptr = NULL;
  size_t cap = sizeof(tmp_ws.buf) / sizeof(tmp_ws.buf[0]);
  wchar_t *tmp = (len + 1 <= cap)
                     ? tmp_ws.buf
                     : (wchar_t *)malloc((len + 1) * sizeof(wchar_t));
  if (!tmp) return -ENOMEM;
  tmp_ws.ptr = tmp;
  memcpy(tmp, full_w, (len + 1) * sizeof(wchar_t));
  for (size_t i = rlen + 1; i < len; i++) {
    if (tmp[i] == L'\\') {
      tmp[i] = L'\0';
      DWORD attrs = GetFileAttributesW(tmp);
      if (attrs != INVALID_FILE_ATTRIBUTES) {
        if ((attrs & FILE_ATTRIBUTE_REPARSE_POINT) != 0) {
          caps_wstr_free(&tmp_ws);
          return -ELOOP;
        }
      } else {
        CreateDirectoryW(tmp, NULL);
      }
      tmp[i] = L'\\';
    }
  }
  caps_wstr_free(&tmp_ws);
  return 0;
}

moonbit_bytes_t caps_jail_read_file(
    moonbit_bytes_t root_b,
    moonbit_bytes_t rel_b,
    moonbit_bytes_t err_out) {
  uint8_t *errp = (uint8_t *)err_out;
  write_i32_le(errp, 0);
  caps_wstr_t root_ws, full_ws;
  int rrc = caps_wstr_from_bytes(&root_ws, root_b);
  if (rrc < 0) {
    write_i32_le(errp, rrc);
    return moonbit_make_bytes(0, 0);
  }
  int frc = join_win_path_wstr(&full_ws, root_b, rel_b, 0);
  if (frc < 0) {
    caps_wstr_free(&root_ws);
    write_i32_le(errp, frc);
    return moonbit_make_bytes(0, 0);
  }
  int chk = check_no_reparse_and_under_root(root_ws.ptr, full_ws.ptr, 1);
  caps_wstr_free(&root_ws);
  if (chk < 0) {
    caps_wstr_free(&full_ws);
    write_i32_le(errp, chk);
    return moonbit_make_bytes(0, 0);
  }
  DWORD attrs = GetFileAttributesW(full_ws.ptr);
  if (attrs != INVALID_FILE_ATTRIBUTES && (attrs & FILE_ATTRIBUTE_DIRECTORY) != 0) {
    caps_wstr_free(&full_ws);
    write_i32_le(errp, -EISDIR);
    return moonbit_make_bytes(0, 0);
  }
  HANDLE hf = CreateFileW(
      full_ws.ptr,
      GENERIC_READ,
      FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
      NULL,
      OPEN_EXISTING,
      FILE_ATTRIBUTE_NORMAL | FILE_FLAG_OPEN_REPARSE_POINT,
      NULL);
  caps_wstr_free(&full_ws);
  if (hf == INVALID_HANDLE_VALUE) {
    write_i32_le(errp, win32_err_to_neg_errno(GetLastError()));
    return moonbit_make_bytes(0, 0);
  }
  if (GetFileType(hf) != FILE_TYPE_DISK) {
    CloseHandle(hf);
    write_i32_le(errp, -EINVAL);
    return moonbit_make_bytes(0, 0);
  }
  BY_HANDLE_FILE_INFORMATION finfo;
  if (!GetFileInformationByHandle(hf, &finfo) ||
      (finfo.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT) != 0) {
    CloseHandle(hf);
    write_i32_le(errp, -ELOOP);
    return moonbit_make_bytes(0, 0);
  }
  LARGE_INTEGER sz;
  if (!GetFileSizeEx(hf, &sz) || sz.QuadPart < 0 || sz.QuadPart > 64 * 1024 * 1024) {
    CloseHandle(hf);
    write_i32_le(errp, -EFBIG);
    return moonbit_make_bytes(0, 0);
  }
  DWORD total = (DWORD)sz.QuadPart;
  moonbit_bytes_t out = moonbit_make_bytes_raw((int32_t)total);
  uint8_t *buf = (uint8_t *)out;
  DWORD off = 0;
  while (off < total) {
    DWORD got = 0;
    if (!ReadFile(hf, buf + off, total - off, &got, NULL)) {
      DWORD e = GetLastError();
      CloseHandle(hf);
      moonbit_decref(out);
      write_i32_le(errp, win32_err_to_neg_errno(e));
      return moonbit_make_bytes(0, 0);
    }
    if (got == 0) break;
    off += got;
  }
  CloseHandle(hf);
  if (off < total) {
    moonbit_bytes_t shrunk = moonbit_make_bytes_raw((int32_t)off);
    if (off > 0) {
      memcpy((uint8_t *)shrunk, buf, off);
    }
    moonbit_decref(out);
    return shrunk;
  }
  return out;
}

int32_t caps_jail_write_file(
    moonbit_bytes_t root_b,
    moonbit_bytes_t rel_b,
    moonbit_bytes_t data_b) {
  caps_wstr_t root_ws, full_ws;
  int rrc = caps_wstr_from_bytes(&root_ws, root_b);
  if (rrc < 0) return rrc;
  int frc = join_win_path_wstr(&full_ws, root_b, rel_b, 0);
  if (frc < 0) {
    caps_wstr_free(&root_ws);
    return frc;
  }
  int chk0 = check_no_reparse_and_under_root(root_ws.ptr, full_ws.ptr, 0);
  if (chk0 < 0) {
    caps_wstr_free(&root_ws);
    caps_wstr_free(&full_ws);
    return chk0;
  }
  int drc = ensure_parent_dirs_win(root_ws.ptr, full_ws.ptr);
  if (drc < 0) {
    caps_wstr_free(&root_ws);
    caps_wstr_free(&full_ws);
    return drc;
  }
  int chk = check_no_reparse_and_under_root(root_ws.ptr, full_ws.ptr, 0);
  caps_wstr_free(&root_ws);
  if (chk < 0) {
    caps_wstr_free(&full_ws);
    return chk;
  }
  HANDLE hf = CreateFileW(
      full_ws.ptr,
      GENERIC_WRITE,
      0,
      NULL,
      CREATE_ALWAYS,
      FILE_ATTRIBUTE_NORMAL | FILE_FLAG_OPEN_REPARSE_POINT,
      NULL);
  caps_wstr_free(&full_ws);
  if (hf == INVALID_HANDLE_VALUE) {
    return win32_err_to_neg_errno(GetLastError());
  }
  const uint8_t *ptr = (const uint8_t *)data_b;
  DWORD len = (DWORD)Moonbit_array_length(data_b);
  DWORD off = 0;
  while (off < len) {
    DWORD wrote = 0;
    if (!WriteFile(hf, ptr + off, len - off, &wrote, NULL)) {
      CloseHandle(hf);
      return -EIO;
    }
    off += wrote;
  }
  CloseHandle(hf);
  return 0;
}

int32_t caps_jail_remove_file(moonbit_bytes_t root_b, moonbit_bytes_t rel_b) {
  caps_wstr_t root_ws, full_ws;
  int rrc = caps_wstr_from_bytes(&root_ws, root_b);
  if (rrc < 0) return rrc;
  int frc = join_win_path_wstr(&full_ws, root_b, rel_b, 0);
  if (frc < 0) {
    caps_wstr_free(&root_ws);
    return frc;
  }
  int chk = check_no_reparse_and_under_root(root_ws.ptr, full_ws.ptr, 1);
  caps_wstr_free(&root_ws);
  if (chk < 0) {
    caps_wstr_free(&full_ws);
    return chk;
  }
  BOOL ok = DeleteFileW(full_ws.ptr);
  int e = ok ? 0 : win32_err_to_neg_errno(GetLastError());
  caps_wstr_free(&full_ws);
  return e;
}

int32_t caps_jail_exists(moonbit_bytes_t root_b, moonbit_bytes_t rel_b) {
  caps_wstr_t root_ws, full_ws;
  if (caps_wstr_from_bytes(&root_ws, root_b) < 0) return 0;
  if (join_win_path_wstr(&full_ws, root_b, rel_b, 0) < 0) {
    caps_wstr_free(&root_ws);
    return 0;
  }
  int chk = check_no_reparse_and_under_root(root_ws.ptr, full_ws.ptr, 1);
  caps_wstr_free(&root_ws);
  DWORD attrs = (chk == 0) ? GetFileAttributesW(full_ws.ptr) : INVALID_FILE_ATTRIBUTES;
  caps_wstr_free(&full_ws);
  if (attrs == INVALID_FILE_ATTRIBUTES) return 0;
  return (attrs & (FILE_ATTRIBUTE_DIRECTORY | FILE_ATTRIBUTE_REPARSE_POINT)) == 0 ? 1 : 0;
}

int64_t caps_jail_stat_bytes(moonbit_bytes_t root_b, moonbit_bytes_t rel_b) {
  caps_wstr_t root_ws, full_ws;
  if (caps_wstr_from_bytes(&root_ws, root_b) < 0) return 0;
  if (join_win_path_wstr(&full_ws, root_b, rel_b, 0) < 0) {
    caps_wstr_free(&root_ws);
    return 0;
  }
  int chk = check_no_reparse_and_under_root(root_ws.ptr, full_ws.ptr, 1);
  caps_wstr_free(&root_ws);
  if (chk < 0) {
    caps_wstr_free(&full_ws);
    return 0;
  }
  WIN32_FILE_ATTRIBUTE_DATA fad;
  BOOL ok = GetFileAttributesExW(full_ws.ptr, GetFileExInfoStandard, &fad);
  caps_wstr_free(&full_ws);
  if (!ok || (fad.dwFileAttributes & (FILE_ATTRIBUTE_DIRECTORY | FILE_ATTRIBUTE_REPARSE_POINT)) != 0) {
    return 0;
  }
  return (int64_t)(((uint64_t)fad.nFileSizeHigh << 32) | (uint64_t)fad.nFileSizeLow);
}

typedef struct {
  char *buf;
  size_t len;
  size_t cap;
} WinStrAccum;

static int win_accum_append(WinStrAccum *a, const char *s, size_t n) {
  if (a->len + n + 2 > a->cap) {
    size_t ncap = a->cap ? a->cap * 2 : 1024;
    while (ncap < a->len + n + 2) ncap *= 2;
    char *nb = (char *)realloc(a->buf, ncap);
    if (!nb) return -ENOMEM;
    a->buf = nb;
    a->cap = ncap;
  }
  memcpy(a->buf + a->len, s, n);
  a->len += n;
  return 0;
}

static int win_walk_list_dir(
    const wchar_t *dir_w,
    const char *prefix_u8,
    WinStrAccum *acc,
    int depth) {
  if (depth > 32) return -ELOOP;
  size_t dlen = wcslen(dir_w);
  wchar_t *pat = (wchar_t *)malloc((dlen + 3) * sizeof(wchar_t));
  if (!pat) return -ENOMEM;
  memcpy(pat, dir_w, dlen * sizeof(wchar_t));
  pat[dlen] = L'\\';
  pat[dlen + 1] = L'*';
  pat[dlen + 2] = L'\0';
  WIN32_FIND_DATAW fd;
  HANDLE h = FindFirstFileW(pat, &fd);
  free(pat);
  if (h == INVALID_HANDLE_VALUE) {
    DWORD err = GetLastError();
    return (err == ERROR_FILE_NOT_FOUND) ? 0 : win32_err_to_neg_errno(err);
  }
  do {
    if (wcscmp(fd.cFileName, L".") == 0 || wcscmp(fd.cFileName, L"..") == 0) {
      continue;
    }
    if ((fd.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT) != 0) {
      continue;
    }
    int n_u8 = WideCharToMultiByte(CP_UTF8, 0, fd.cFileName, -1, NULL, 0, NULL, NULL);
    if (n_u8 <= 1) continue;
    size_t plen = prefix_u8 ? strlen(prefix_u8) : 0;
    size_t sub_cap = plen + 1 + (size_t)n_u8;
    char *sub_u8 = (char *)malloc(sub_cap);
    size_t n_w = wcslen(fd.cFileName);
    wchar_t *sub_w = (wchar_t *)malloc((dlen + 1 + n_w + 1) * sizeof(wchar_t));
    if (!sub_u8 || !sub_w) {
      free(sub_u8);
      free(sub_w);
      FindClose(h);
      return -ENOMEM;
    }
    size_t off = 0;
    if (plen > 0) {
      memcpy(sub_u8, prefix_u8, plen);
      sub_u8[plen] = '/';
      off = plen + 1;
    }
    WideCharToMultiByte(CP_UTF8, 0, fd.cFileName, -1, sub_u8 + off, n_u8, NULL, NULL);
    for (size_t k = 0; sub_u8[k]; k++) {
      if (sub_u8[k] == '\\') sub_u8[k] = '/';
    }
    memcpy(sub_w, dir_w, dlen * sizeof(wchar_t));
    sub_w[dlen] = L'\\';
    memcpy(sub_w + dlen + 1, fd.cFileName, (n_w + 1) * sizeof(wchar_t));

    if ((fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) != 0) {
      int rc = win_walk_list_dir(sub_w, sub_u8, acc, depth + 1);
      if (rc < 0) {
        free(sub_u8);
        free(sub_w);
        FindClose(h);
        return rc;
      }
    } else {
      if (win_accum_append(acc, sub_u8, strlen(sub_u8)) < 0 ||
          win_accum_append(acc, "\n", 1) < 0) {
        free(sub_u8);
        free(sub_w);
        FindClose(h);
        return -ENOMEM;
      }
    }
    free(sub_u8);
    free(sub_w);
  } while (FindNextFileW(h, &fd));
  FindClose(h);
  return 0;
}

moonbit_bytes_t caps_jail_list_dir(
    moonbit_bytes_t root_b,
    moonbit_bytes_t rel_dir_b,
    moonbit_bytes_t err_out) {
  uint8_t *errp = (uint8_t *)err_out;
  write_i32_le(errp, 0);
  caps_wstr_t root_ws, dir_ws;
  int rrc = caps_wstr_from_bytes(&root_ws, root_b);
  if (rrc < 0) {
    write_i32_le(errp, rrc);
    return moonbit_make_bytes(0, 0);
  }
  int frc = join_win_path_wstr(&dir_ws, root_b, rel_dir_b, 1);
  if (frc < 0) {
    caps_wstr_free(&root_ws);
    write_i32_le(errp, frc);
    return moonbit_make_bytes(0, 0);
  }
  int chk = check_no_reparse_and_under_root(root_ws.ptr, dir_ws.ptr, 1);
  caps_wstr_free(&root_ws);
  if (chk < 0) {
    caps_wstr_free(&dir_ws);
    write_i32_le(errp, chk);
    return moonbit_make_bytes(0, 0);
  }
  size_t llen = bytes_trimmed_len(rel_dir_b);
  char pref_stack[512];
  char *pref = (llen + 1 <= sizeof(pref_stack)) ? pref_stack : (char *)malloc(llen + 1);
  if (!pref) {
    caps_wstr_free(&dir_ws);
    write_i32_le(errp, -ENOMEM);
    return moonbit_make_bytes(0, 0);
  }
  size_t ppos = 0;
  const char *ru8 = (const char *)rel_dir_b;
  size_t idx = 0;
  while (idx < llen) {
    while (idx < llen && (ru8[idx] == '/' || ru8[idx] == '\\')) idx++;
    if (idx >= llen) break;
    if (ppos > 0) pref[ppos++] = '/';
    while (idx < llen && ru8[idx] != '/' && ru8[idx] != '\\') {
      pref[ppos++] = ru8[idx++];
    }
  }
  pref[ppos] = '\0';

  WinStrAccum acc = { NULL, 0, 0 };
  int wrc = win_walk_list_dir(dir_ws.ptr, ppos > 0 ? pref : NULL, &acc, 0);
  if (pref != pref_stack) free(pref);
  caps_wstr_free(&dir_ws);
  if (wrc < 0) {
    free(acc.buf);
    write_i32_le(errp, wrc);
    return moonbit_make_bytes(0, 0);
  }
  moonbit_bytes_t out = moonbit_make_bytes_raw((int32_t)acc.len);
  if (acc.len > 0 && acc.buf) {
    memcpy((uint8_t *)out, acc.buf, acc.len);
  }
  free(acc.buf);
  return out;
}

static int64_t win_walk_total_bytes(const wchar_t *dir_w, int depth) {
  if (depth > 32) return 0;
  size_t dlen = wcslen(dir_w);
  wchar_t *pat = (wchar_t *)malloc((dlen + 3) * sizeof(wchar_t));
  if (!pat) return 0;
  memcpy(pat, dir_w, dlen * sizeof(wchar_t));
  pat[dlen] = L'\\';
  pat[dlen + 1] = L'*';
  pat[dlen + 2] = L'\0';
  WIN32_FIND_DATAW fd;
  HANDLE h = FindFirstFileW(pat, &fd);
  free(pat);
  if (h == INVALID_HANDLE_VALUE) return 0;
  int64_t sum = 0;
  do {
    if (wcscmp(fd.cFileName, L".") == 0 || wcscmp(fd.cFileName, L"..") == 0) continue;
    if ((fd.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT) != 0) continue;
    if ((fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) != 0) {
      size_t n_w = wcslen(fd.cFileName);
      wchar_t *sub_w = (wchar_t *)malloc((dlen + 1 + n_w + 1) * sizeof(wchar_t));
      if (sub_w) {
        memcpy(sub_w, dir_w, dlen * sizeof(wchar_t));
        sub_w[dlen] = L'\\';
        memcpy(sub_w + dlen + 1, fd.cFileName, (n_w + 1) * sizeof(wchar_t));
        sum += win_walk_total_bytes(sub_w, depth + 1);
        free(sub_w);
      }
    } else {
      sum += (int64_t)(((uint64_t)fd.nFileSizeHigh << 32) | (uint64_t)fd.nFileSizeLow);
    }
  } while (FindNextFileW(h, &fd));
  FindClose(h);
  return sum;
}

int64_t caps_jail_total_bytes(moonbit_bytes_t root_b) {
  caps_wstr_t root_ws;
  if (caps_wstr_from_bytes(&root_ws, root_b) < 0) return 0;
  if (check_no_reparse_and_under_root(root_ws.ptr, root_ws.ptr, 1) < 0) {
    caps_wstr_free(&root_ws);
    return 0;
  }
  int64_t sum = win_walk_total_bytes(root_ws.ptr, 0);
  caps_wstr_free(&root_ws);
  return sum;
}

int32_t caps_test_mkdir(moonbit_bytes_t path_b) {
  caps_wstr_t ws;
  int rc = caps_wstr_from_bytes(&ws, path_b);
  if (rc < 0) return rc;
  BOOL ok = CreateDirectoryW(ws.ptr, NULL);
  DWORD err = ok ? 0 : GetLastError();
  caps_wstr_free(&ws);
  return (ok || err == ERROR_ALREADY_EXISTS) ? 0 : -EIO;
}

int32_t caps_test_symlink(moonbit_bytes_t target_b, moonbit_bytes_t link_b) {
  caps_wstr_t tws, lws;
  if (caps_wstr_from_bytes(&tws, target_b) < 0) return -EINVAL;
  if (caps_wstr_from_bytes(&lws, link_b) < 0) {
    caps_wstr_free(&tws);
    return -EINVAL;
  }
  DWORD attrs = GetFileAttributesW(tws.ptr);
  DWORD flags = SYMBOLIC_LINK_FLAG_ALLOW_UNPRIVILEGED_CREATE;
  if (attrs != INVALID_FILE_ATTRIBUTES && (attrs & FILE_ATTRIBUTE_DIRECTORY) != 0) {
    flags |= SYMBOLIC_LINK_FLAG_DIRECTORY;
  }
  BOOL ok = CreateSymbolicLinkW(lws.ptr, tws.ptr, flags);
  caps_wstr_free(&tws);
  caps_wstr_free(&lws);
  return ok ? 0 : -ENOSYS;
}

static void win_rmdir_rf_impl(const wchar_t *path_w) {
  DWORD attrs = GetFileAttributesW(path_w);
  if (attrs == INVALID_FILE_ATTRIBUTES) return;
  if ((attrs & FILE_ATTRIBUTE_REPARSE_POINT) != 0) {
    if ((attrs & FILE_ATTRIBUTE_DIRECTORY) != 0) RemoveDirectoryW(path_w);
    else DeleteFileW(path_w);
    return;
  }
  if ((attrs & FILE_ATTRIBUTE_DIRECTORY) == 0) {
    SetFileAttributesW(path_w, FILE_ATTRIBUTE_NORMAL);
    DeleteFileW(path_w);
    return;
  }
  size_t plen = wcslen(path_w);
  wchar_t *pat = (wchar_t *)malloc((plen + 3) * sizeof(wchar_t));
  if (pat) {
    memcpy(pat, path_w, plen * sizeof(wchar_t));
    pat[plen] = L'\\';
    pat[plen + 1] = L'*';
    pat[plen + 2] = L'\0';
    WIN32_FIND_DATAW fd;
    HANDLE h = FindFirstFileW(pat, &fd);
    free(pat);
    if (h != INVALID_HANDLE_VALUE) {
      do {
        if (wcscmp(fd.cFileName, L".") == 0 || wcscmp(fd.cFileName, L"..") == 0) continue;
        size_t nlen = wcslen(fd.cFileName);
        wchar_t *sub = (wchar_t *)malloc((plen + 1 + nlen + 1) * sizeof(wchar_t));
        if (sub) {
          memcpy(sub, path_w, plen * sizeof(wchar_t));
          sub[plen] = L'\\';
          memcpy(sub + plen + 1, fd.cFileName, (nlen + 1) * sizeof(wchar_t));
          win_rmdir_rf_impl(sub);
          free(sub);
        }
      } while (FindNextFileW(h, &fd));
      FindClose(h);
    }
  }
  RemoveDirectoryW(path_w);
}

int32_t caps_test_rmdir_rf(moonbit_bytes_t path_b) {
  caps_wstr_t ws;
  if (caps_wstr_from_bytes(&ws, path_b) == 0) {
    win_rmdir_rf_impl(ws.ptr);
    caps_wstr_free(&ws);
  }
  return 0;
}

moonbit_bytes_t caps_test_realpath(moonbit_bytes_t path_b) {
  caps_wstr_t ws;
  if (caps_wstr_from_bytes(&ws, path_b) < 0) {
    return moonbit_make_bytes(0, 0);
  }
  wchar_t full_w[MAX_PATH * 2];
  DWORD n = GetFullPathNameW(
      ws.ptr, (DWORD)(sizeof(full_w) / sizeof(full_w[0])), full_w, NULL);
  caps_wstr_free(&ws);
  if (n == 0 || n >= (DWORD)(sizeof(full_w) / sizeof(full_w[0]))) {
    return moonbit_make_bytes(0, 0);
  }
  int u8_len = WideCharToMultiByte(CP_UTF8, 0, full_w, (int)n, NULL, 0, NULL, NULL);
  if (u8_len <= 0) {
    return moonbit_make_bytes(0, 0);
  }
  moonbit_bytes_t out = moonbit_make_bytes_raw(u8_len);
  WideCharToMultiByte(CP_UTF8, 0, full_w, (int)n, (char *)out, u8_len, NULL, NULL);
  return out;
}
#endif
