#include <moonbit.h>
#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>

static int caps_utf8_to_wide(const char *src, wchar_t *dst, int cap) {
  int n = MultiByteToWideChar(CP_UTF8, 0, src, -1, dst, cap);
  return n > 0;
}

static int caps_win_canonical(const wchar_t *path, wchar_t *out, DWORD cap) {
  HANDLE h = CreateFileW(
    path,
    0,
    FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
    NULL,
    OPEN_EXISTING,
    FILE_FLAG_BACKUP_SEMANTICS,
    NULL
  );
  if (h == INVALID_HANDLE_VALUE) {
    return 0;
  }
  DWORD len = GetFinalPathNameByHandleW(h, out, cap, FILE_NAME_NORMALIZED);
  CloseHandle(h);
  return len > 0 && len < cap;
}

static int caps_win_prefix_inside(const wchar_t *resolved, const wchar_t *root) {
  size_t rlen = wcslen(root);
  if (wcscmp(resolved, root) == 0) return 1;
  return wcsncmp(resolved, root, rlen) == 0 && (resolved[rlen] == L'\\' || resolved[rlen] == L'/');
}

int32_t caps_session_fs_verify_jail(moonbit_bytes_t root_b, moonbit_bytes_t rel_b) {
  const char *root = (const char *)root_b;
  const char *rel = (const char *)rel_b;
  wchar_t wroot[MAX_PATH];
  wchar_t canon_root[MAX_PATH];
  if (!caps_utf8_to_wide(root, wroot, MAX_PATH)) return -1;
  DWORD rattrs = GetFileAttributesW(wroot);
  if (rattrs == INVALID_FILE_ATTRIBUTES) {
    DWORD err = GetLastError();
    if (err == ERROR_FILE_NOT_FOUND || err == ERROR_PATH_NOT_FOUND) return 0;
    return -1;
  }
  if (!caps_win_canonical(wroot, canon_root, MAX_PATH)) return -1;
  if (rel[0] == '\0') return 0;

  char cur[4096];
  size_t root_len = strlen(root);
  if (root_len >= sizeof(cur) - 2) return -1;
  memcpy(cur, root, root_len);
  size_t pos = root_len;
  cur[pos] = '\0';

  const char *p = rel;
  while (*p != '\0') {
    while (*p == '/') p++;
    if (*p == '\0') break;
    const char *slash = strchr(p, '/');
    size_t slen = slash ? (size_t)(slash - p) : strlen(p);
    if (pos + 1 + slen + 1 >= sizeof(cur)) return -1;
    if (pos == 0 || cur[pos - 1] != '/') cur[pos++] = '/';
    memcpy(cur + pos, p, slen);
    pos += slen;
    cur[pos] = '\0';

    wchar_t wcur[MAX_PATH];
    if (!caps_utf8_to_wide(cur, wcur, MAX_PATH)) return -1;
    DWORD attrs = GetFileAttributesW(wcur);
    if (attrs == INVALID_FILE_ATTRIBUTES) {
      DWORD err = GetLastError();
      if (err == ERROR_FILE_NOT_FOUND || err == ERROR_PATH_NOT_FOUND) return 0;
      return -1;
    }
    if ((attrs & FILE_ATTRIBUTE_REPARSE_POINT) != 0) {
      wchar_t resolved[MAX_PATH];
      if (!caps_win_canonical(wcur, resolved, MAX_PATH)) return -2;
      if (!caps_win_prefix_inside(resolved, canon_root)) return -2;
    }
    p += slen;
  }
  return 0;
}

int32_t caps_session_test_mkdir(moonbit_bytes_t path_b) {
  wchar_t wpath[MAX_PATH];
  if (!caps_utf8_to_wide((const char *)path_b, wpath, MAX_PATH)) return -1;
  return CreateDirectoryW(wpath, NULL) ? 0 : -1;
}

int32_t caps_session_test_symlink(moonbit_bytes_t target_b, moonbit_bytes_t link_b) {
  (void)target_b;
  (void)link_b;
  return -1;
}

int32_t caps_session_test_write_file(moonbit_bytes_t path_b, moonbit_bytes_t data_b, int32_t len) {
  if (len < 0 || len > Moonbit_array_length(data_b)) return -1;
  FILE *f = fopen((const char *)path_b, "wb");
  if (!f) return -1;
  size_t w = fwrite((const void *)data_b, 1, (size_t)len, f);
  fclose(f);
  return (int32_t)w == len ? 0 : -1;
}

moonbit_bytes_t caps_session_test_read_file(moonbit_bytes_t path_b) {
  FILE *f = fopen((const char *)path_b, "rb");
  if (!f) return moonbit_make_bytes(0, 0);
  fseek(f, 0, SEEK_END);
  long sz = ftell(f);
  fseek(f, 0, SEEK_SET);
  if (sz <= 0) { fclose(f); return moonbit_make_bytes(0, 0); }
  moonbit_bytes_t out = moonbit_make_bytes((int32_t)sz, 0);
  size_t n = fread((void *)out, 1, (size_t)sz, f);
  fclose(f);
  if ((long)n != sz) {
    moonbit_decref(out);
    return moonbit_make_bytes(0, 0);
  }
  return out;
}

int32_t caps_session_test_rmdir_rf(moonbit_bytes_t path_b) {
  (void)path_b;
  return 0;
}

#else
#include <dirent.h>
#include <errno.h>
#include <limits.h>
#include <stdio.h>
#include <sys/stat.h>
#include <unistd.h>

static int caps_posix_prefix_inside(const char *resolved, const char *canon_root) {
  size_t rlen = strlen(canon_root);
  if (rlen == 1 && canon_root[0] == '/') return 1;
  if (strcmp(resolved, canon_root) == 0) return 1;
  return strncmp(resolved, canon_root, rlen) == 0 && resolved[rlen] == '/';
}

int32_t caps_session_fs_verify_jail(moonbit_bytes_t root_b, moonbit_bytes_t rel_b) {
  const char *root = (const char *)root_b;
  const char *rel = (const char *)rel_b;
  struct stat root_st;
  if (lstat(root, &root_st) != 0) {
    if (errno == ENOENT) return 0;
    return -1;
  }
  char canon_root[PATH_MAX];
  if (!realpath(root, canon_root)) {
    return -1;
  }
  size_t cr_len = strlen(canon_root);
  while (cr_len > 1 && canon_root[cr_len - 1] == '/') {
    canon_root[--cr_len] = '\0';
  }
  if (rel[0] == '\0') {
    return 0;
  }

  char cur[PATH_MAX];
  size_t root_len = strlen(root);
  if (root_len >= sizeof(cur) - 2) return -1;
  memcpy(cur, root, root_len);
  size_t pos = root_len;
  cur[pos] = '\0';

  const char *p = rel;
  while (*p != '\0') {
    while (*p == '/') p++;
    if (*p == '\0') break;
    const char *slash = strchr(p, '/');
    size_t slen = slash ? (size_t)(slash - p) : strlen(p);
    if (pos + 1 + slen + 1 >= sizeof(cur)) return -1;
    if (pos == 0 || cur[pos - 1] != '/') cur[pos++] = '/';
    memcpy(cur + pos, p, slen);
    pos += slen;
    cur[pos] = '\0';

    struct stat st;
    if (lstat(cur, &st) != 0) {
      if (errno == ENOENT) return 0;
      return -1;
    }
    if (S_ISLNK(st.st_mode)) {
      char resolved[PATH_MAX];
      if (!realpath(cur, resolved)) {
        return -2;
      }
      if (!caps_posix_prefix_inside(resolved, canon_root)) {
        return -2;
      }
    }
    p += slen;
  }
  return 0;
}

int32_t caps_session_test_mkdir(moonbit_bytes_t path_b) {
  return mkdir((const char *)path_b, 0755);
}

int32_t caps_session_test_symlink(moonbit_bytes_t target_b, moonbit_bytes_t link_b) {
  return symlink((const char *)target_b, (const char *)link_b);
}

int32_t caps_session_test_write_file(moonbit_bytes_t path_b, moonbit_bytes_t data_b, int32_t len) {
  if (len < 0 || len > Moonbit_array_length(data_b)) return -1;
  FILE *f = fopen((const char *)path_b, "wb");
  if (!f) return -1;
  size_t w = fwrite((const void *)data_b, 1, (size_t)len, f);
  fclose(f);
  return (int32_t)w == len ? 0 : -1;
}

moonbit_bytes_t caps_session_test_read_file(moonbit_bytes_t path_b) {
  FILE *f = fopen((const char *)path_b, "rb");
  if (!f) return moonbit_make_bytes(0, 0);
  fseek(f, 0, SEEK_END);
  long sz = ftell(f);
  fseek(f, 0, SEEK_SET);
  if (sz <= 0) { fclose(f); return moonbit_make_bytes(0, 0); }
  moonbit_bytes_t out = moonbit_make_bytes((int32_t)sz, 0);
  size_t n = fread((void *)out, 1, (size_t)sz, f);
  fclose(f);
  if ((long)n != sz) {
    moonbit_decref(out);
    return moonbit_make_bytes(0, 0);
  }
  return out;
}

static void caps_session_rmdir_rf_impl(const char *path) {
  struct stat st;
  if (lstat(path, &st) != 0) return;
  if (S_ISLNK(st.st_mode) || !S_ISDIR(st.st_mode)) {
    unlink(path);
    return;
  }
  DIR *d = opendir(path);
  if (d) {
    struct dirent *ent;
    while ((ent = readdir(d)) != NULL) {
      if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0) continue;
      size_t plen = strlen(path), nlen = strlen(ent->d_name);
      char *sub = (char *)malloc(plen + 1 + nlen + 1);
      if (sub) {
        memcpy(sub, path, plen);
        sub[plen] = '/';
        memcpy(sub + plen + 1, ent->d_name, nlen + 1);
        caps_session_rmdir_rf_impl(sub);
        free(sub);
      }
    }
    closedir(d);
  }
  rmdir(path);
}

int32_t caps_session_test_rmdir_rf(moonbit_bytes_t path_b) {
  caps_session_rmdir_rf_impl((const char *)path_b);
  return 0;
}
#endif
