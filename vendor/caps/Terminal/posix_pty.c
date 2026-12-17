#if !defined(_WIN32)
#define _XOPEN_SOURCE 600
#if defined(__APPLE__)
#define _DARWIN_C_SOURCE
#endif
#include <errno.h>
#include <fcntl.h>
#include <moonbit.h>
#include <signal.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/wait.h>
#include <termios.h>
#include <unistd.h>

static void write_i32_le(uint8_t *dst, int32_t v) {
  uint32_t u = (uint32_t)v;
  dst[0] = (uint8_t)(u & 0xFFu);
  dst[1] = (uint8_t)((u >> 8) & 0xFFu);
  dst[2] = (uint8_t)((u >> 16) & 0xFFu);
  dst[3] = (uint8_t)((u >> 24) & 0xFFu);
}

int32_t caps_posix_pty_supported(void) {
  return 1;
}

int32_t caps_posix_pty_spawn(
    moonbit_bytes_t prog_b,
    moonbit_bytes_t argv_nul_b,
    int32_t argc,
    moonbit_bytes_t cwd_b,
    int32_t cols,
    int32_t rows,
    moonbit_bytes_t out_meta) {
  const char *prog = (const char *)prog_b;
  const char *cwd = (const char *)cwd_b;
  if (!prog || prog[0] == '\0') return -EINVAL;

  int master_fd = posix_openpt(O_RDWR | O_NOCTTY);
  if (master_fd < 0) return -errno;
  if (grantpt(master_fd) != 0 || unlockpt(master_fd) != 0) {
    int e = -errno;
    close(master_fd);
    return e;
  }
  char slave_name[256];
#if defined(__linux__) || defined(__APPLE__)
  char *pts = ptsname(master_fd);
  if (!pts || strlen(pts) >= sizeof(slave_name)) {
    close(master_fd);
    return -ENOTTY;
  }
  memcpy(slave_name, pts, strlen(pts) + 1);
#else
  close(master_fd);
  return -ENOSYS;
#endif

  struct winsize ws;
  memset(&ws, 0, sizeof(ws));
  ws.ws_col = (unsigned short)(cols > 0 ? cols : 80);
  ws.ws_row = (unsigned short)(rows > 0 ? rows : 24);
  (void)ioctl(master_fd, TIOCSWINSZ, &ws);

  int n_args = argc > 0 ? argc : 1;
  char **argv = (char **)calloc((size_t)n_args + 1, sizeof(char *));
  if (!argv) {
    close(master_fd);
    return -ENOMEM;
  }
  const char *cursor = (const char *)argv_nul_b;
  int total_bytes = Moonbit_array_length(argv_nul_b);
  int off = 0;
  for (int i = 0; i < n_args; i++) {
    if (off >= total_bytes) {
      argv[i] = (char *)(i == 0 ? prog : "");
    } else {
      argv[i] = (char *)(cursor + off);
      off += (int)strlen(cursor + off) + 1;
    }
  }
  argv[n_args] = NULL;

  int sync_pipe[2] = { -1, -1 };
  if (pipe(sync_pipe) != 0) {
    int e = -errno;
    free(argv);
    close(master_fd);
    return e;
  }
  (void)fcntl(sync_pipe[0], F_SETFD, FD_CLOEXEC);
  (void)fcntl(sync_pipe[1], F_SETFD, FD_CLOEXEC);

  pid_t pid = fork();
  if (pid < 0) {
    int e = -errno;
    close(sync_pipe[0]);
    close(sync_pipe[1]);
    free(argv);
    close(master_fd);
    return e;
  }
  if (pid == 0) {
    close(sync_pipe[0]);
    close(master_fd);
    setsid();
    int slave_fd = open(slave_name, O_RDWR);
    if (slave_fd < 0) {
      int32_t err = errno ? errno : EIO;
      (void)write(sync_pipe[1], &err, sizeof(err));
      _exit(127);
    }
#ifdef TIOCSCTTY
    (void)ioctl(slave_fd, TIOCSCTTY, 0);
#endif
    (void)ioctl(slave_fd, TIOCSWINSZ, &ws);
    dup2(slave_fd, STDIN_FILENO);
    dup2(slave_fd, STDOUT_FILENO);
    dup2(slave_fd, STDERR_FILENO);
    if (slave_fd > STDERR_FILENO) close(slave_fd);
    if (cwd && cwd[0] != '\0') {
      if (chdir(cwd) != 0) {
        int32_t err = errno ? errno : ENOENT;
        (void)write(sync_pipe[1], &err, sizeof(err));
        _exit(126);
      }
    }
    setenv("TERM", "xterm-256color", 0);
    execvp(prog, argv);
    {
      int32_t err = errno ? errno : ENOENT;
      (void)write(sync_pipe[1], &err, sizeof(err));
    }
    _exit(127);
  }
  free(argv);
  close(sync_pipe[1]);

  // Wait for child's slave open + exec (FD_CLOEXEC closes sync_pipe[1] on exec).
  int32_t child_err = 0;
  ssize_t sync_n = 0;
  for (;;) {
    sync_n = read(sync_pipe[0], &child_err, sizeof(child_err));
    if (sync_n < 0 && errno == EINTR) continue;
    break;
  }
  close(sync_pipe[0]);
  if (sync_n == (ssize_t)sizeof(child_err) && child_err > 0) {
    int st = 0;
    (void)waitpid(pid, &st, 0);
    close(master_fd);
    return -child_err;
  }

  int fl = fcntl(master_fd, F_GETFL, 0);
  if (fl >= 0) {
    (void)fcntl(master_fd, F_SETFL, fl | O_NONBLOCK);
  }
  (void)fcntl(master_fd, F_SETFD, FD_CLOEXEC);

  uint8_t *meta = (uint8_t *)out_meta;
  write_i32_le(meta, (int32_t)master_fd);
  write_i32_le(meta + 4, (int32_t)pid);
  return 0;
}

int32_t caps_posix_pty_write(int32_t master_fd, moonbit_bytes_t data_b) {
  if (master_fd < 0) return -EBADF;
  size_t len = (size_t)Moonbit_array_length(data_b);
  if (len == 0) return 0;
  ssize_t n = write(master_fd, (const uint8_t *)data_b, len);
  if (n < 0) {
    if (errno == EAGAIN || errno == EWOULDBLOCK) return 0;
    return -errno;
  }
  return (int32_t)n;
}

moonbit_bytes_t caps_posix_pty_read(int32_t master_fd, int32_t max_bytes) {
  if (master_fd < 0 || max_bytes <= 0) return moonbit_make_bytes(0, 0);
  int cap = max_bytes > 65536 ? 65536 : max_bytes;
  uint8_t *tmp = (uint8_t *)malloc((size_t)cap);
  if (!tmp) return moonbit_make_bytes(0, 0);
  ssize_t n = read(master_fd, tmp, (size_t)cap);
  if (n <= 0) {
    free(tmp);
    return moonbit_make_bytes(0, 0);
  }
  moonbit_bytes_t out = moonbit_make_bytes((int32_t)n, 0);
  memcpy((uint8_t *)out, tmp, (size_t)n);
  free(tmp);
  return out;
}

int32_t caps_posix_pty_resize(int32_t master_fd, int32_t cols, int32_t rows) {
  if (master_fd < 0) return -EBADF;
  struct winsize ws;
  memset(&ws, 0, sizeof(ws));
  ws.ws_col = (unsigned short)(cols > 0 ? cols : 80);
  ws.ws_row = (unsigned short)(rows > 0 ? rows : 24);
  return ioctl(master_fd, TIOCSWINSZ, &ws) == 0 ? 0 : -errno;
}

int32_t caps_posix_pty_try_wait(int32_t pid, moonbit_bytes_t out_code) {
  if (pid <= 0) return 0;
  int st = 0;
  pid_t r = waitpid((pid_t)pid, &st, WNOHANG);
  if (r <= 0) return 0;
  int32_t code = WIFEXITED(st) ? WEXITSTATUS(st) : (WIFSIGNALED(st) ? (128 + WTERMSIG(st)) : -1);
  write_i32_le((uint8_t *)out_code, code);
  return 1;
}

void caps_posix_pty_close(int32_t master_fd, int32_t pid) {
  if (master_fd >= 0) close(master_fd);
  if (pid > 0) {
    int st = 0;
    if (waitpid((pid_t)pid, &st, WNOHANG) == 0) {
      kill((pid_t)pid, SIGHUP);
      (void)waitpid((pid_t)pid, &st, WNOHANG);
    }
  }
}

#else
#include <moonbit.h>
#include <stdint.h>

int32_t caps_posix_pty_supported(void) { return 0; }
int32_t caps_posix_pty_spawn(
    moonbit_bytes_t prog_b, moonbit_bytes_t argv_nul_b, int32_t argc,
    moonbit_bytes_t cwd_b, int32_t cols, int32_t rows, moonbit_bytes_t out_meta) {
  (void)prog_b; (void)argv_nul_b; (void)argc; (void)cwd_b; (void)cols; (void)rows; (void)out_meta;
  return -1;
}
int32_t caps_posix_pty_write(int32_t master_fd, moonbit_bytes_t data_b) {
  (void)master_fd; (void)data_b;
  return -1;
}
moonbit_bytes_t caps_posix_pty_read(int32_t master_fd, int32_t max_bytes) {
  (void)master_fd; (void)max_bytes;
  return moonbit_make_bytes(0, 0);
}
int32_t caps_posix_pty_resize(int32_t master_fd, int32_t cols, int32_t rows) {
  (void)master_fd; (void)cols; (void)rows;
  return -1;
}
int32_t caps_posix_pty_try_wait(int32_t pid, moonbit_bytes_t out_code) {
  (void)pid; (void)out_code;
  return 0;
}
void caps_posix_pty_close(int32_t master_fd, int32_t pid) {
  (void)master_fd; (void)pid;
}
#endif
