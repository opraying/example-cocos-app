#include <moonbit.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>

#if defined(_WIN32)
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#include <direct.h>
#include <process.h>
#include <io.h>

static wchar_t *caps_u8_to_wide(const char *s) {
  int n = MultiByteToWideChar(CP_UTF8, 0, s, -1, NULL, 0);
  if (n <= 0) return NULL;
  wchar_t *w = (wchar_t *)malloc((size_t)n * sizeof(wchar_t));
  if (!w) return NULL;
  MultiByteToWideChar(CP_UTF8, 0, s, -1, w, n);
  return w;
}

static char *caps_wide_to_u8(const wchar_t *w) {
  int n = WideCharToMultiByte(CP_UTF8, 0, w, -1, NULL, 0, NULL, NULL);
  if (n <= 0) return NULL;
  char *s = (char *)malloc((size_t)n);
  if (!s) return NULL;
  WideCharToMultiByte(CP_UTF8, 0, w, -1, s, n, NULL, NULL);
  return s;
}

static int32_t caps_win_errno(void) {
  DWORD e = GetLastError();
  switch (e) {
    case ERROR_FILE_NOT_FOUND:
    case ERROR_PATH_NOT_FOUND:
      return -ENOENT;
    case ERROR_ALREADY_EXISTS:
    case ERROR_FILE_EXISTS:
      return -EEXIST;
    case ERROR_ACCESS_DENIED:
    case ERROR_SHARING_VIOLATION:
      return -EACCES;
    default:
      return -EIO;
  }
}

int32_t caps_upd_platform_code(void) { return 2; }
int32_t caps_upd_get_pid(void) { return (int32_t)_getpid(); }

int32_t caps_upd_exists(moonbit_bytes_t path_b) {
  wchar_t *w = caps_u8_to_wide((const char *)path_b);
  if (!w) return 0;
  DWORD a = GetFileAttributesW(w);
  free(w);
  return (a != INVALID_FILE_ATTRIBUTES) ? 1 : 0;
}

int32_t caps_upd_is_dir(moonbit_bytes_t path_b) {
  wchar_t *w = caps_u8_to_wide((const char *)path_b);
  if (!w) return 0;
  DWORD a = GetFileAttributesW(w);
  free(w);
  if (a == INVALID_FILE_ATTRIBUTES) return 0;
  return ((a & FILE_ATTRIBUTE_DIRECTORY) != 0 && (a & FILE_ATTRIBUTE_REPARSE_POINT) == 0) ? 1 : 0;
}

int32_t caps_upd_is_dir_follow(moonbit_bytes_t path_b) {
  wchar_t *w = caps_u8_to_wide((const char *)path_b);
  if (!w) return 0;
  DWORD a = GetFileAttributesW(w);
  free(w);
  if (a == INVALID_FILE_ATTRIBUTES) return 0;
  return ((a & FILE_ATTRIBUTE_DIRECTORY) != 0) ? 1 : 0;
}

int32_t caps_upd_is_file(moonbit_bytes_t path_b) {
  wchar_t *w = caps_u8_to_wide((const char *)path_b);
  if (!w) return 0;
  DWORD a = GetFileAttributesW(w);
  free(w);
  if (a == INVALID_FILE_ATTRIBUTES) return 0;
  return ((a & FILE_ATTRIBUTE_DIRECTORY) == 0 && (a & FILE_ATTRIBUTE_REPARSE_POINT) == 0) ? 1 : 0;
}

int32_t caps_upd_is_symlink(moonbit_bytes_t path_b) {
  wchar_t *w = caps_u8_to_wide((const char *)path_b);
  if (!w) return 0;
  DWORD a = GetFileAttributesW(w);
  free(w);
  if (a == INVALID_FILE_ATTRIBUTES) return 0;
  return ((a & FILE_ATTRIBUTE_REPARSE_POINT) != 0) ? 1 : 0;
}

int32_t caps_upd_is_executable(moonbit_bytes_t path_b) {
  const char *s = (const char *)path_b;
  size_t len = strlen(s);
  if (len >= 4) {
    const char *ext = s + len - 4;
    if ((ext[0] == '.') &&
        (ext[1] == 'e' || ext[1] == 'E') &&
        (ext[2] == 'x' || ext[2] == 'X') &&
        (ext[3] == 'e' || ext[3] == 'E')) {
      return caps_upd_is_file(path_b);
    }
  }
  return 0;
}

int32_t caps_upd_set_executable(moonbit_bytes_t path_b, int32_t exec) {
  (void)path_b;
  (void)exec;
  return 0;
}

int32_t caps_upd_mkdir(moonbit_bytes_t path_b) {
  wchar_t *w = caps_u8_to_wide((const char *)path_b);
  if (!w) return -ENOMEM;
  BOOL ok = CreateDirectoryW(w, NULL);
  free(w);
  return ok ? 0 : caps_win_errno();
}

int32_t caps_upd_rename(moonbit_bytes_t src_b, moonbit_bytes_t dst_b) {
  wchar_t *ws = caps_u8_to_wide((const char *)src_b);
  wchar_t *wd = caps_u8_to_wide((const char *)dst_b);
  if (!ws || !wd) {
    free(ws);
    free(wd);
    return -ENOMEM;
  }
  BOOL ok = MoveFileExW(ws, wd, MOVEFILE_REPLACE_EXISTING);
  int32_t rc = ok ? 0 : caps_win_errno();
  free(ws);
  free(wd);
  return rc;
}

int32_t caps_upd_atomic_swap(moonbit_bytes_t a_b, moonbit_bytes_t b_b) {
  (void)a_b;
  (void)b_b;
  return -ENOTSUP;
}

int32_t caps_upd_remove_file(moonbit_bytes_t path_b) {
  wchar_t *w = caps_u8_to_wide((const char *)path_b);
  if (!w) return -ENOMEM;
  DWORD a = GetFileAttributesW(w);
  BOOL ok = (a != INVALID_FILE_ATTRIBUTES && (a & FILE_ATTRIBUTE_DIRECTORY) != 0)
                ? RemoveDirectoryW(w)
                : DeleteFileW(w);
  int32_t rc = ok ? 0 : caps_win_errno();
  free(w);
  return rc;
}

static int32_t caps_win_rmdir_w(const wchar_t *w) {
  DWORD a = GetFileAttributesW(w);
  if (a == INVALID_FILE_ATTRIBUTES) return 0;
  if ((a & FILE_ATTRIBUTE_DIRECTORY) == 0 || (a & FILE_ATTRIBUTE_REPARSE_POINT) != 0) {
    return DeleteFileW(w) ? 0 : caps_win_errno();
  }
  size_t wlen = wcslen(w);
  wchar_t *pat = (wchar_t *)malloc((wlen + 4) * sizeof(wchar_t));
  if (!pat) return -ENOMEM;
  swprintf(pat, wlen + 4, L"%ls\\*", w);
  WIN32_FIND_DATAW fd;
  HANDLE h = FindFirstFileW(pat, &fd);
  free(pat);
  if (h != INVALID_HANDLE_VALUE) {
    do {
      if (wcscmp(fd.cFileName, L".") == 0 || wcscmp(fd.cFileName, L"..") == 0) continue;
      size_t clen = wcslen(fd.cFileName);
      wchar_t *child = (wchar_t *)malloc((wlen + 2 + clen) * sizeof(wchar_t));
      if (!child) {
        FindClose(h);
        return -ENOMEM;
      }
      swprintf(child, wlen + 2 + clen, L"%ls\\%ls", w, fd.cFileName);
      int32_t rc = caps_win_rmdir_w(child);
      free(child);
      if (rc < 0) {
        FindClose(h);
        return rc;
      }
    } while (FindNextFileW(h, &fd));
    FindClose(h);
  }
  return RemoveDirectoryW(w) ? 0 : caps_win_errno();
}

int32_t caps_upd_rmdir_rf(moonbit_bytes_t path_b) {
  wchar_t *w = caps_u8_to_wide((const char *)path_b);
  if (!w) return -ENOMEM;
  int32_t rc = caps_win_rmdir_w(w);
  free(w);
  return rc;
}

moonbit_bytes_t caps_upd_read_file(moonbit_bytes_t path_b, uint8_t *err_out) {
  wchar_t *w = caps_u8_to_wide((const char *)path_b);
  if (!w) {
    int32_t e = -ENOMEM;
    memcpy(err_out, &e, 4);
    return moonbit_make_bytes(0, 0);
  }
  FILE *f = _wfopen(w, L"rb");
  free(w);
  if (!f) {
    int32_t e = -errno;
    memcpy(err_out, &e, 4);
    return moonbit_make_bytes(0, 0);
  }
  fseek(f, 0, SEEK_END);
  long sz = ftell(f);
  fseek(f, 0, SEEK_SET);
  if (sz < 0) {
    fclose(f);
    int32_t e = -EIO;
    memcpy(err_out, &e, 4);
    return moonbit_make_bytes(0, 0);
  }
  moonbit_bytes_t out = moonbit_make_bytes((int32_t)sz, 0);
  if (sz > 0) {
    size_t nr = fread(out, 1, (size_t)sz, f);
    if (nr != (size_t)sz) {
      fclose(f);
      int32_t e = -EIO;
      memcpy(err_out, &e, 4);
      return moonbit_make_bytes(0, 0);
    }
  }
  fclose(f);
  int32_t ok = 0;
  memcpy(err_out, &ok, 4);
  return out;
}

int32_t caps_upd_write_file(moonbit_bytes_t path_b, moonbit_bytes_t data_b, int32_t exec) {
  (void)exec;
  wchar_t *w = caps_u8_to_wide((const char *)path_b);
  if (!w) return -ENOMEM;
  FILE *f = _wfopen(w, L"wb");
  free(w);
  if (!f) return -errno;
  int32_t len = Moonbit_array_length(data_b);
  if (len > 0) {
    size_t nw = fwrite(data_b, 1, (size_t)len, f);
    if (nw != (size_t)len) {
      fclose(f);
      return -EIO;
    }
  }
  fclose(f);
  return 0;
}

int32_t caps_upd_symlink(moonbit_bytes_t target_b, moonbit_bytes_t link_b) {
  (void)target_b;
  (void)link_b;
  return -ENOTSUP;
}

moonbit_bytes_t caps_upd_readlink(moonbit_bytes_t path_b, uint8_t *err_out) {
  (void)path_b;
  int32_t e = -ENOTSUP;
  memcpy(err_out, &e, 4);
  return moonbit_make_bytes(0, 0);
}

moonbit_bytes_t caps_upd_list_dir(moonbit_bytes_t path_b, uint8_t *err_out) {
  wchar_t *w = caps_u8_to_wide((const char *)path_b);
  if (!w) {
    int32_t e = -ENOMEM;
    memcpy(err_out, &e, 4);
    return moonbit_make_bytes(0, 0);
  }
  size_t wlen = wcslen(w);
  wchar_t *pat = (wchar_t *)malloc((wlen + 4) * sizeof(wchar_t));
  if (!pat) {
    free(w);
    int32_t e = -ENOMEM;
    memcpy(err_out, &e, 4);
    return moonbit_make_bytes(0, 0);
  }
  swprintf(pat, wlen + 4, L"%ls\\*", w);
  free(w);
  WIN32_FIND_DATAW fd;
  HANDLE h = FindFirstFileW(pat, &fd);
  free(pat);
  if (h == INVALID_HANDLE_VALUE) {
    int32_t e = caps_win_errno();
    memcpy(err_out, &e, 4);
    return moonbit_make_bytes(0, 0);
  }
  size_t cap = 256, used = 0;
  char *buf = (char *)malloc(cap);
  if (!buf) {
    FindClose(h);
    int32_t e = -ENOMEM;
    memcpy(err_out, &e, 4);
    return moonbit_make_bytes(0, 0);
  }
  do {
    if (wcscmp(fd.cFileName, L".") == 0 || wcscmp(fd.cFileName, L"..") == 0) continue;
    char *u8 = caps_wide_to_u8(fd.cFileName);
    if (!u8) continue;
    size_t ulen = strlen(u8);
    while (used + ulen + 2 > cap) {
      cap *= 2;
      char *nb = (char *)realloc(buf, cap);
      if (!nb) {
        free(u8);
        free(buf);
        FindClose(h);
        int32_t e = -ENOMEM;
        memcpy(err_out, &e, 4);
        return moonbit_make_bytes(0, 0);
      }
      buf = nb;
    }
    memcpy(buf + used, u8, ulen);
    used += ulen;
    buf[used++] = '\n';
    free(u8);
  } while (FindNextFileW(h, &fd));
  FindClose(h);
  moonbit_bytes_t out = moonbit_make_bytes((int32_t)used, 0);
  if (used > 0) memcpy(out, buf, used);
  free(buf);
  int32_t ok = 0;
  memcpy(err_out, &ok, 4);
  return out;
}

moonbit_bytes_t caps_upd_temp_dir(void) {
  wchar_t w[MAX_PATH + 2];
  DWORD n = GetTempPathW(MAX_PATH + 1, w);
  if (n == 0) return moonbit_make_bytes(0, 0);
  char *u8 = caps_wide_to_u8(w);
  if (!u8) return moonbit_make_bytes(0, 0);
  size_t len = strlen(u8);
  while (len > 0 && (u8[len - 1] == '\\' || u8[len - 1] == '/')) len--;
  moonbit_bytes_t out = moonbit_make_bytes((int32_t)len, 0);
  memcpy(out, u8, len);
  free(u8);
  return out;
}

#else

#if defined(__APPLE__)
#define _DARWIN_C_SOURCE
#elif defined(__linux__)
#define _GNU_SOURCE
#endif

#include <dirent.h>
#include <fcntl.h>
#include <limits.h>
#include <sys/stat.h>
#include <unistd.h>

#if defined(__linux__) && !defined(RENAME_EXCHANGE)
#include <sys/syscall.h>
#ifndef SYS_renameat2
#define SYS_renameat2 316
#endif
#define RENAME_EXCHANGE (1 << 1)
#endif

int32_t caps_upd_platform_code(void) {
#if defined(__APPLE__)
  return 0;
#else
  return 1;
#endif
}

int32_t caps_upd_get_pid(void) {
  return (int32_t)getpid();
}

int32_t caps_upd_exists(moonbit_bytes_t path_b) {
  struct stat st;
  return (lstat((const char *)path_b, &st) == 0) ? 1 : 0;
}

int32_t caps_upd_is_dir(moonbit_bytes_t path_b) {
  struct stat st;
  if (lstat((const char *)path_b, &st) != 0) return 0;
  return S_ISDIR(st.st_mode) ? 1 : 0;
}

int32_t caps_upd_is_dir_follow(moonbit_bytes_t path_b) {
  struct stat st;
  if (stat((const char *)path_b, &st) != 0) return 0;
  return S_ISDIR(st.st_mode) ? 1 : 0;
}

int32_t caps_upd_is_file(moonbit_bytes_t path_b) {
  struct stat st;
  if (lstat((const char *)path_b, &st) != 0) return 0;
  return S_ISREG(st.st_mode) ? 1 : 0;
}

int32_t caps_upd_is_symlink(moonbit_bytes_t path_b) {
  struct stat st;
  if (lstat((const char *)path_b, &st) != 0) return 0;
  return S_ISLNK(st.st_mode) ? 1 : 0;
}

int32_t caps_upd_is_executable(moonbit_bytes_t path_b) {
  struct stat st;
  if (lstat((const char *)path_b, &st) != 0) return 0;
  if (!S_ISREG(st.st_mode)) return 0;
  return ((st.st_mode & 0111) != 0) ? 1 : 0;
}

int32_t caps_upd_set_executable(moonbit_bytes_t path_b, int32_t exec) {
  struct stat st;
  const char *p = (const char *)path_b;
  if (lstat(p, &st) != 0) return -errno;
  mode_t m = exec ? (st.st_mode | 0755) : (st.st_mode & ~0111);
  if (chmod(p, m) != 0) return -errno;
  return 0;
}

int32_t caps_upd_mkdir(moonbit_bytes_t path_b) {
  if (mkdir((const char *)path_b, 0755) != 0) return -errno;
  return 0;
}

int32_t caps_upd_rename(moonbit_bytes_t src_b, moonbit_bytes_t dst_b) {
  if (rename((const char *)src_b, (const char *)dst_b) != 0) return -errno;
  return 0;
}

int32_t caps_upd_atomic_swap(moonbit_bytes_t a_b, moonbit_bytes_t b_b) {
  const char *a = (const char *)a_b;
  const char *b = (const char *)b_b;
#if defined(__APPLE__)
  if (renameatx_np(AT_FDCWD, a, AT_FDCWD, b, RENAME_SWAP) != 0) {
    return -errno;
  }
  return 0;
#elif defined(__linux__)
#if defined(SYS_renameat2)
  if (syscall(SYS_renameat2, AT_FDCWD, a, AT_FDCWD, b, RENAME_EXCHANGE) != 0) {
    return -errno;
  }
  return 0;
#else
  (void)a;
  (void)b;
  return -ENOTSUP;
#endif
#else
  (void)a;
  (void)b;
  return -ENOTSUP;
#endif
}

int32_t caps_upd_remove_file(moonbit_bytes_t path_b) {
  const char *p = (const char *)path_b;
  struct stat st;
  if (lstat(p, &st) != 0) return -errno;
  if (S_ISDIR(st.st_mode)) {
    if (rmdir(p) != 0) return -errno;
  } else {
    if (unlink(p) != 0) return -errno;
  }
  return 0;
}

static int32_t caps_posix_rmdir_rf(const char *path) {
  struct stat st;
  if (lstat(path, &st) != 0) {
    return (errno == ENOENT) ? 0 : -errno;
  }
  if (!S_ISDIR(st.st_mode)) {
    return (unlink(path) == 0) ? 0 : -errno;
  }
  DIR *d = opendir(path);
  if (!d) return -errno;
  struct dirent *ent;
  size_t plen = strlen(path);
  while ((ent = readdir(d)) != NULL) {
    if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0) continue;
    size_t nlen = strlen(ent->d_name);
    char *child = (char *)malloc(plen + 1 + nlen + 1);
    if (!child) {
      closedir(d);
      return -ENOMEM;
    }
    memcpy(child, path, plen);
    child[plen] = '/';
    memcpy(child + plen + 1, ent->d_name, nlen + 1);
    int32_t rc = caps_posix_rmdir_rf(child);
    free(child);
    if (rc < 0) {
      closedir(d);
      return rc;
    }
  }
  closedir(d);
  return (rmdir(path) == 0) ? 0 : -errno;
}

int32_t caps_upd_rmdir_rf(moonbit_bytes_t path_b) {
  return caps_posix_rmdir_rf((const char *)path_b);
}

moonbit_bytes_t caps_upd_read_file(moonbit_bytes_t path_b, uint8_t *err_out) {
  FILE *f = fopen((const char *)path_b, "rb");
  if (!f) {
    int32_t e = -errno;
    memcpy(err_out, &e, 4);
    return moonbit_make_bytes(0, 0);
  }
  if (fseek(f, 0, SEEK_END) != 0) {
    fclose(f);
    int32_t e = -EIO;
    memcpy(err_out, &e, 4);
    return moonbit_make_bytes(0, 0);
  }
  long sz = ftell(f);
  if (sz < 0 || fseek(f, 0, SEEK_SET) != 0) {
    fclose(f);
    int32_t e = -EIO;
    memcpy(err_out, &e, 4);
    return moonbit_make_bytes(0, 0);
  }
  moonbit_bytes_t out = moonbit_make_bytes((int32_t)sz, 0);
  if (sz > 0) {
    size_t nr = fread(out, 1, (size_t)sz, f);
    if (nr != (size_t)sz) {
      fclose(f);
      int32_t e = -EIO;
      memcpy(err_out, &e, 4);
      return moonbit_make_bytes(0, 0);
    }
  }
  fclose(f);
  int32_t ok = 0;
  memcpy(err_out, &ok, 4);
  return out;
}

int32_t caps_upd_write_file(moonbit_bytes_t path_b, moonbit_bytes_t data_b, int32_t exec) {
  const char *p = (const char *)path_b;
  int fd = open(p, O_WRONLY | O_CREAT | O_TRUNC, exec ? 0755 : 0644);
  if (fd < 0) return -errno;
  int32_t len = Moonbit_array_length(data_b);
  int32_t off = 0;
  while (off < len) {
    ssize_t nw = write(fd, data_b + off, (size_t)(len - off));
    if (nw < 0) {
      int e = errno;
      close(fd);
      return -e;
    }
    off += (int32_t)nw;
  }
  close(fd);
  if (chmod(p, exec ? 0755 : 0644) != 0) return -errno;
  return 0;
}

int32_t caps_upd_symlink(moonbit_bytes_t target_b, moonbit_bytes_t link_b) {
  if (symlink((const char *)target_b, (const char *)link_b) != 0) return -errno;
  return 0;
}

moonbit_bytes_t caps_upd_readlink(moonbit_bytes_t path_b, uint8_t *err_out) {
  char buf[PATH_MAX + 1];
  ssize_t n = readlink((const char *)path_b, buf, PATH_MAX);
  if (n < 0) {
    int32_t e = -errno;
    memcpy(err_out, &e, 4);
    return moonbit_make_bytes(0, 0);
  }
  moonbit_bytes_t out = moonbit_make_bytes((int32_t)n, 0);
  if (n > 0) memcpy(out, buf, (size_t)n);
  int32_t ok = 0;
  memcpy(err_out, &ok, 4);
  return out;
}

moonbit_bytes_t caps_upd_list_dir(moonbit_bytes_t path_b, uint8_t *err_out) {
  DIR *d = opendir((const char *)path_b);
  if (!d) {
    int32_t e = -errno;
    memcpy(err_out, &e, 4);
    return moonbit_make_bytes(0, 0);
  }
  size_t cap = 256, used = 0;
  char *buf = (char *)malloc(cap);
  if (!buf) {
    closedir(d);
    int32_t e = -ENOMEM;
    memcpy(err_out, &e, 4);
    return moonbit_make_bytes(0, 0);
  }
  struct dirent *ent;
  while ((ent = readdir(d)) != NULL) {
    if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0) continue;
    size_t nlen = strlen(ent->d_name);
    while (used + nlen + 2 > cap) {
      cap *= 2;
      char *nb = (char *)realloc(buf, cap);
      if (!nb) {
        free(buf);
        closedir(d);
        int32_t e = -ENOMEM;
        memcpy(err_out, &e, 4);
        return moonbit_make_bytes(0, 0);
      }
      buf = nb;
    }
    memcpy(buf + used, ent->d_name, nlen);
    used += nlen;
    buf[used++] = '\n';
  }
  closedir(d);
  moonbit_bytes_t out = moonbit_make_bytes((int32_t)used, 0);
  if (used > 0) memcpy(out, buf, used);
  free(buf);
  int32_t ok = 0;
  memcpy(err_out, &ok, 4);
  return out;
}

moonbit_bytes_t caps_upd_temp_dir(void) {
  const char *tmp = getenv("TMPDIR");
  if (!tmp || tmp[0] == '\0') tmp = "/tmp";
  size_t len = strlen(tmp);
  while (len > 1 && tmp[len - 1] == '/') len--;
  moonbit_bytes_t out = moonbit_make_bytes((int32_t)len, 0);
  memcpy(out, tmp, len);
  return out;
}

#endif
