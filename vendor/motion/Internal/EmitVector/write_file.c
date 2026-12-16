#include <stdio.h>
#include <stdint.h>

void mbt_emit_write_file(const char *path, const char *data, int32_t len) {
  FILE *f = fopen(path, "wb");
  if (!f) return;
  if (len > 0) fwrite(data, 1, (size_t)len, f);
  fclose(f);
}
