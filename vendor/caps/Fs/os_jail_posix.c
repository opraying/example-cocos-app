#if !defined(_WIN32)
#if defined(__APPLE__)
#define _DARWIN_C_SOURCE
#elif defined(__linux__)
#define _GNU_SOURCE
#endif
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <moonbit.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#ifndef O_CLOEXEC
#define O_CLOEXEC 0
#endif

#if defined(__APPLE__) && defined(O_SEARCH)
#define CAPS_SEARCH_FLAGS O_SEARCH
#elif defined(__linux__) && defined(O_PATH)
#define CAPS_SEARCH_FLAGS O_PATH
#else
#define CAPS_SEARCH_FLAGS O_RDONLY
#endif

static void write_i32_le(uint8_t *dst, int32_t v) {
  uint32_t u = (uint32_t)v;
  dst[0] = (uint8_t)(u & 0xFFu);
  dst[1] = (uint8_t)((u >> 8) & 0xFFu);
  dst[2] = (uint8_t)((u >> 16) & 0xFFu);
  dst[3] = (uint8_t)((u >> 24) & 0xFFu);
}

typedef struct {
  char *ptr;
  char buf[1024];
} caps_cstr_t;

static int caps_cstr_init(caps_cstr_t *cs, moonbit_bytes_t b) {
  size_t n = (size_t)Moonbit_array_length(b);
  if (n > 0 && ((const uint8_t *)b)[n - 1] == 0) {
    n--;
  }
  if (memchr(b, 0, n) != NULL) {
    cs->ptr = NULL;
    return -EINVAL;
  }
  if (n + 1 <= sizeof(cs->buf)) {
    cs->ptr = cs->buf;
  } else {
    cs->ptr = (char *)malloc(n + 1);
    if (!cs->ptr) {
      return -ENOMEM;
    }
  }
  if (n > 0) {
    memcpy(cs->ptr, b, n);
  }
  cs->ptr[n] = '\0';
  return 0;
}

static void caps_cstr_free(caps_cstr_t *cs) {
  if (cs->ptr && cs->ptr != cs->buf) {
    free(cs->ptr);
  }
}

static int caps_open_dir_at(int parent_fd, const char *name, int through) {
  int flags = (through ? CAPS_SEARCH_FLAGS : O_RDONLY) | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC;
  int fd = openat(parent_fd, name, flags);
  if (fd < 0 && through && CAPS_SEARCH_FLAGS != O_RDONLY) {
    fd = openat(parent_fd, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
  }
  if (fd < 0) {
    return -errno;
  }
  return fd;
}

static int caps_open_root_jailed(moonbit_bytes_t root_b) {
  caps_cstr_t cs;
  int init_rc = caps_cstr_init(&cs, root_b);
  if (init_rc < 0) {
    return init_rc;
  }
  char *copy = cs.ptr;
  if (copy[0] != '/') {
    caps_cstr_free(&cs);
    return -EINVAL;
  }

  /* Count segments first so we know `through` accurately. */
  int seg_count = 0;
  char *p = copy;
  while (*p) {
    while (*p == '/') p++;
    if (!*p) break;
    seg_count++;
    while (*p && *p != '/') p++;
  }

  int cur = caps_open_dir_at(AT_FDCWD, "/", seg_count > 0);
  if (cur < 0) {
    caps_cstr_free(&cs);
    return cur;
  }

  p = copy;
  int idx = 0;
  while (*p) {
    while (*p == '/') p++;
    if (!*p) break;
    char *seg = p;
    while (*p && *p != '/') p++;
    if (*p) {
      *p = '\0';
      p++;
    }
    if (strcmp(seg, ".") == 0 || strcmp(seg, "..") == 0) {
      close(cur);
      caps_cstr_free(&cs);
      return -EPERM;
    }
    idx++;
    int next = caps_open_dir_at(cur, seg, idx < seg_count);
    close(cur);
    if (next < 0) {
      caps_cstr_free(&cs);
      return next;
    }
    cur = next;
  }
  caps_cstr_free(&cs);
  return cur;
}

static int caps_walk_rel_parent(
    int root_fd,
    moonbit_bytes_t rel_b,
    int create_dirs,
    char *leaf_out,
    size_t leaf_cap) {
  caps_cstr_t cs;
  int init_rc = caps_cstr_init(&cs, rel_b);
  if (init_rc < 0) {
    return init_rc;
  }
  char *copy = cs.ptr;
  if (copy[0] == '/' || copy[0] == '\0') {
    caps_cstr_free(&cs);
    return -EINVAL;
  }

  char *segs[256];
  int nsegs = 0;
  char *p = copy;
  while (*p) {
    while (*p == '/') p++;
    if (!*p) break;
    if (nsegs >= 256) {
      caps_cstr_free(&cs);
      return -ENAMETOOLONG;
    }
    segs[nsegs++] = p;
    while (*p && *p != '/') p++;
    if (*p) {
      *p = '\0';
      p++;
    }
  }
  if (nsegs == 0) {
    caps_cstr_free(&cs);
    return -EINVAL;
  }
  for (int i = 0; i < nsegs; i++) {
    if (strcmp(segs[i], ".") == 0 || strcmp(segs[i], "..") == 0 || strchr(segs[i], '\\') != NULL) {
      caps_cstr_free(&cs);
      return -EPERM;
    }
  }
  size_t leaf_len = strlen(segs[nsegs - 1]);
  if (leaf_len + 1 > leaf_cap) {
    caps_cstr_free(&cs);
    return -ENAMETOOLONG;
  }
  memcpy(leaf_out, segs[nsegs - 1], leaf_len + 1);

  int cur = dup(root_fd);
  if (cur < 0) {
    int e = -errno;
    caps_cstr_free(&cs);
    return e;
  }
  for (int i = 0; i < nsegs - 1; i++) {
    int next = openat(cur, segs[i], O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    if (next < 0 && errno == ENOENT && create_dirs) {
      if (mkdirat(cur, segs[i], 0755) == 0 || errno == EEXIST) {
        next = openat(cur, segs[i], O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
      }
    }
    close(cur);
    if (next < 0) {
      int e = -errno;
      caps_cstr_free(&cs);
      return e;
    }
    cur = next;
  }
  caps_cstr_free(&cs);
  return cur;
}

static int caps_open_dir_rel(int root_fd, const char *rel_dir) {
  if (!rel_dir || rel_dir[0] == '\0') {
    int d = dup(root_fd);
    return d < 0 ? -errno : d;
  }
  if (rel_dir[0] == '/') {
    return -EPERM;
  }
  size_t rlen = strlen(rel_dir);
  char stack_buf[1024];
  char *copy = (rlen + 1 <= sizeof(stack_buf)) ? stack_buf : (char *)malloc(rlen + 1);
  if (!copy) return -ENOMEM;
  memcpy(copy, rel_dir, rlen + 1);

  int cur = dup(root_fd);
  if (cur < 0) {
    int e = -errno;
    if (copy != stack_buf) free(copy);
    return e;
  }
  char *p = copy;
  while (*p) {
    while (*p == '/') p++;
    if (!*p) break;
    char *seg = p;
    while (*p && *p != '/') p++;
    if (*p) {
      *p = '\0';
      p++;
    }
    if (strcmp(seg, ".") == 0) continue;
    if (strcmp(seg, "..") == 0) {
      close(cur);
      if (copy != stack_buf) free(copy);
      return -EPERM;
    }
    int next = openat(cur, seg, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    close(cur);
    if (next < 0) {
      int e = -errno;
      if (copy != stack_buf) free(copy);
      return e;
    }
    cur = next;
  }
  if (copy != stack_buf) free(copy);
  return cur;
}

moonbit_bytes_t caps_jail_read_file(
    moonbit_bytes_t root_b,
    moonbit_bytes_t rel_b,
    moonbit_bytes_t err_out) {
  uint8_t *errp = (uint8_t *)err_out;
  write_i32_le(errp, 0);

  int root_fd = caps_open_root_jailed(root_b);
  if (root_fd < 0) {
    write_i32_le(errp, root_fd);
    return moonbit_make_bytes(0, 0);
  }
  char leaf[NAME_MAX + 1];
  int parent_fd = caps_walk_rel_parent(root_fd, rel_b, 0, leaf, sizeof(leaf));
  close(root_fd);
  if (parent_fd < 0) {
    write_i32_le(errp, parent_fd);
    return moonbit_make_bytes(0, 0);
  }
  int fd = openat(parent_fd, leaf, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC);
  int saved_errno = errno;
  close(parent_fd);
  if (fd < 0) {
    write_i32_le(errp, -saved_errno);
    return moonbit_make_bytes(0, 0);
  }
  struct stat st;
  if (fstat(fd, &st) != 0) {
    int e = -errno;
    close(fd);
    write_i32_le(errp, e);
    return moonbit_make_bytes(0, 0);
  }
  if (!S_ISREG(st.st_mode)) {
    close(fd);
    write_i32_le(errp, S_ISDIR(st.st_mode) ? -EISDIR : -EINVAL);
    return moonbit_make_bytes(0, 0);
  }
  if (st.st_size < 0 || st.st_size > 64 * 1024 * 1024) {
    close(fd);
    write_i32_le(errp, -EFBIG);
    return moonbit_make_bytes(0, 0);
  }
  size_t total = (size_t)st.st_size;
  moonbit_bytes_t out = moonbit_make_bytes_raw((int32_t)total);
  uint8_t *buf = (uint8_t *)out;
  size_t off = 0;
  while (off < total) {
    ssize_t n = read(fd, buf + off, total - off);
    if (n < 0) {
      if (errno == EINTR) continue;
      int e = -errno;
      close(fd);
      moonbit_decref(out);
      write_i32_le(errp, e);
      return moonbit_make_bytes(0, 0);
    }
    if (n == 0) break;
    off += (size_t)n;
  }
  close(fd);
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
  int root_fd = caps_open_root_jailed(root_b);
  if (root_fd < 0) {
    return root_fd;
  }
  char leaf[NAME_MAX + 1];
  int parent_fd = caps_walk_rel_parent(root_fd, rel_b, 1, leaf, sizeof(leaf));
  close(root_fd);
  if (parent_fd < 0) {
    return parent_fd;
  }
  int fd = openat(parent_fd, leaf, O_WRONLY | O_CREAT | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC, 0644);
  int saved_errno = errno;
  close(parent_fd);
  if (fd < 0) {
    return -saved_errno;
  }
  struct stat st;
  if (fstat(fd, &st) != 0) {
    int e = -errno;
    close(fd);
    return e;
  }
  if (!S_ISREG(st.st_mode)) {
    close(fd);
    return S_ISDIR(st.st_mode) ? -EISDIR : -EINVAL;
  }
  if (ftruncate(fd, 0) != 0) {
    int e = -errno;
    close(fd);
    return e;
  }
  const uint8_t *ptr = (const uint8_t *)data_b;
  size_t len = (size_t)Moonbit_array_length(data_b);
  size_t off = 0;
  while (off < len) {
    ssize_t n = write(fd, ptr + off, len - off);
    if (n < 0) {
      if (errno == EINTR) continue;
      int e = -errno;
      close(fd);
      return e;
    }
    off += (size_t)n;
  }
  close(fd);
  return 0;
}

int32_t caps_jail_remove_file(moonbit_bytes_t root_b, moonbit_bytes_t rel_b) {
  int root_fd = caps_open_root_jailed(root_b);
  if (root_fd < 0) {
    return root_fd;
  }
  char leaf[NAME_MAX + 1];
  int parent_fd = caps_walk_rel_parent(root_fd, rel_b, 0, leaf, sizeof(leaf));
  close(root_fd);
  if (parent_fd < 0) {
    return parent_fd;
  }
  struct stat st;
  if (fstatat(parent_fd, leaf, &st, AT_SYMLINK_NOFOLLOW) != 0) {
    int e = -errno;
    close(parent_fd);
    return e;
  }
  if (S_ISLNK(st.st_mode)) {
    close(parent_fd);
    return -ELOOP;
  }
  int rc = unlinkat(parent_fd, leaf, 0);
  int e = rc == 0 ? 0 : -errno;
  close(parent_fd);
  return e;
}

int32_t caps_jail_exists(moonbit_bytes_t root_b, moonbit_bytes_t rel_b) {
  int root_fd = caps_open_root_jailed(root_b);
  if (root_fd < 0) return 0;
  char leaf[NAME_MAX + 1];
  int parent_fd = caps_walk_rel_parent(root_fd, rel_b, 0, leaf, sizeof(leaf));
  close(root_fd);
  if (parent_fd < 0) return 0;
  struct stat st;
  int rc = fstatat(parent_fd, leaf, &st, AT_SYMLINK_NOFOLLOW);
  close(parent_fd);
  if (rc != 0) return 0;
  return S_ISREG(st.st_mode) ? 1 : 0;
}

int64_t caps_jail_stat_bytes(moonbit_bytes_t root_b, moonbit_bytes_t rel_b) {
  int root_fd = caps_open_root_jailed(root_b);
  if (root_fd < 0) return 0;
  char leaf[NAME_MAX + 1];
  int parent_fd = caps_walk_rel_parent(root_fd, rel_b, 0, leaf, sizeof(leaf));
  close(root_fd);
  if (parent_fd < 0) return 0;
  struct stat st;
  int rc = fstatat(parent_fd, leaf, &st, AT_SYMLINK_NOFOLLOW);
  close(parent_fd);
  if (rc != 0 || !S_ISREG(st.st_mode)) return 0;
  return (int64_t)st.st_size;
}

typedef struct {
  char *buf;
  size_t len;
  size_t cap;
} StrAccum;

static int accum_append(StrAccum *a, const char *s, size_t n) {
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

static int walk_list_dir(int dir_fd, const char *prefix, StrAccum *acc, int depth) {
  if (depth > 32) return -ELOOP;
  int dup_fd = dup(dir_fd);
  if (dup_fd < 0) return -errno;
  DIR *d = fdopendir(dup_fd);
  if (!d) {
    int e = -errno;
    close(dup_fd);
    return e;
  }
  struct dirent *ent;
  while ((ent = readdir(d)) != NULL) {
    if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0) {
      continue;
    }
    struct stat st;
    if (fstatat(dir_fd, ent->d_name, &st, AT_SYMLINK_NOFOLLOW) != 0) {
      continue;
    }
    if (S_ISLNK(st.st_mode)) {
      continue;
    }
    size_t plen = prefix ? strlen(prefix) : 0;
    size_t nlen = strlen(ent->d_name);
    char *sub = (char *)malloc(plen + 1 + nlen + 1);
    if (!sub) {
      closedir(d);
      return -ENOMEM;
    }
    if (plen > 0) {
      memcpy(sub, prefix, plen);
      sub[plen] = '/';
      memcpy(sub + plen + 1, ent->d_name, nlen + 1);
    } else {
      memcpy(sub, ent->d_name, nlen + 1);
    }
    if (S_ISREG(st.st_mode)) {
      if (accum_append(acc, sub, strlen(sub)) != 0 || accum_append(acc, "\n", 1) != 0) {
        free(sub);
        closedir(d);
        return -ENOMEM;
      }
    } else if (S_ISDIR(st.st_mode)) {
      int sub_fd = openat(dir_fd, ent->d_name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
      if (sub_fd >= 0) {
        int rc = walk_list_dir(sub_fd, sub, acc, depth + 1);
        close(sub_fd);
        if (rc < 0) {
          free(sub);
          closedir(d);
          return rc;
        }
      }
    }
    free(sub);
  }
  closedir(d);
  return 0;
}

moonbit_bytes_t caps_jail_list_dir(
    moonbit_bytes_t root_b,
    moonbit_bytes_t rel_dir_b,
    moonbit_bytes_t err_out) {
  uint8_t *errp = (uint8_t *)err_out;
  write_i32_le(errp, 0);

  caps_cstr_t rel_cs;
  int rel_rc = caps_cstr_init(&rel_cs, rel_dir_b);
  if (rel_rc < 0) {
    write_i32_le(errp, rel_rc);
    return moonbit_make_bytes(0, 0);
  }
  int root_fd = caps_open_root_jailed(root_b);
  if (root_fd < 0) {
    caps_cstr_free(&rel_cs);
    write_i32_le(errp, root_fd);
    return moonbit_make_bytes(0, 0);
  }
  int dir_fd = caps_open_dir_rel(root_fd, rel_cs.ptr);
  close(root_fd);
  if (dir_fd < 0) {
    caps_cstr_free(&rel_cs);
    write_i32_le(errp, dir_fd);
    return moonbit_make_bytes(0, 0);
  }
  StrAccum acc = { NULL, 0, 0 };
  int rc = walk_list_dir(dir_fd, rel_cs.ptr, &acc, 0);
  caps_cstr_free(&rel_cs);
  close(dir_fd);
  if (rc < 0) {
    free(acc.buf);
    write_i32_le(errp, rc);
    return moonbit_make_bytes(0, 0);
  }
  moonbit_bytes_t out = moonbit_make_bytes_raw((int32_t)acc.len);
  if (acc.len > 0 && acc.buf) {
    memcpy((uint8_t *)out, acc.buf, acc.len);
  }
  free(acc.buf);
  return out;
}

static int64_t walk_total_bytes(int dir_fd, int depth) {
  if (depth > 32) return 0;
  int dup_fd = dup(dir_fd);
  if (dup_fd < 0) return 0;
  DIR *d = fdopendir(dup_fd);
  if (!d) {
    close(dup_fd);
    return 0;
  }
  int64_t total = 0;
  struct dirent *ent;
  while ((ent = readdir(d)) != NULL) {
    if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0) continue;
    struct stat st;
    if (fstatat(dir_fd, ent->d_name, &st, AT_SYMLINK_NOFOLLOW) != 0) continue;
    if (S_ISLNK(st.st_mode)) continue;
    if (S_ISREG(st.st_mode)) {
      total += (int64_t)st.st_size;
    } else if (S_ISDIR(st.st_mode)) {
      int sub_fd = openat(dir_fd, ent->d_name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
      if (sub_fd >= 0) {
        total += walk_total_bytes(sub_fd, depth + 1);
        close(sub_fd);
      }
    }
  }
  closedir(d);
  return total;
}

int64_t caps_jail_total_bytes(moonbit_bytes_t root_b) {
  int root_fd = caps_open_root_jailed(root_b);
  if (root_fd < 0) return 0;
  int64_t sum = walk_total_bytes(root_fd, 0);
  close(root_fd);
  return sum;
}

int32_t caps_test_mkdir(moonbit_bytes_t path_b) {
  caps_cstr_t cs;
  int rc = caps_cstr_init(&cs, path_b);
  if (rc < 0) return rc;
  int res = mkdir(cs.ptr, 0755) == 0 ? 0 : -errno;
  caps_cstr_free(&cs);
  return res;
}

int32_t caps_test_symlink(moonbit_bytes_t target_b, moonbit_bytes_t link_b) {
  caps_cstr_t tcs, lcs;
  if (caps_cstr_init(&tcs, target_b) < 0) return -EINVAL;
  if (caps_cstr_init(&lcs, link_b) < 0) {
    caps_cstr_free(&tcs);
    return -EINVAL;
  }
  int res = symlink(tcs.ptr, lcs.ptr) == 0 ? 0 : -errno;
  caps_cstr_free(&tcs);
  caps_cstr_free(&lcs);
  return res;
}

static void rmdir_rf_impl(const char *path) {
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
      size_t plen = strlen(path);
      size_t nlen = strlen(ent->d_name);
      char *sub = (char *)malloc(plen + 1 + nlen + 1);
      if (sub) {
        memcpy(sub, path, plen);
        sub[plen] = '/';
        memcpy(sub + plen + 1, ent->d_name, nlen + 1);
        rmdir_rf_impl(sub);
        free(sub);
      }
    }
    closedir(d);
  }
  rmdir(path);
}

int32_t caps_test_rmdir_rf(moonbit_bytes_t path_b) {
  caps_cstr_t cs;
  if (caps_cstr_init(&cs, path_b) == 0) {
    rmdir_rf_impl(cs.ptr);
    caps_cstr_free(&cs);
  }
  return 0;
}

moonbit_bytes_t caps_test_realpath(moonbit_bytes_t path_b) {
  caps_cstr_t cs;
  if (caps_cstr_init(&cs, path_b) < 0) {
    return moonbit_make_bytes(0, 0);
  }
  char resolved[PATH_MAX];
  char *ok = realpath(cs.ptr, resolved);
  caps_cstr_free(&cs);
  if (!ok) {
    return moonbit_make_bytes(0, 0);
  }
  size_t len = strlen(resolved);
  moonbit_bytes_t out = moonbit_make_bytes_raw((int32_t)len);
  memcpy((uint8_t *)out, resolved, len);
  return out;
}
#endif
