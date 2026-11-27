// Validate CRLF pairs in a contiguous byte buffer. The boxed input is owned.
static bool kk_http_has_bare_eol(kk_box_t boxed, kk_context_t* ctx) {
  kk_bytes_t bytes = kk_bytes_unbox(boxed);
  kk_ssize_t len = 0;
  const uint8_t* data = kk_bytes_buf_borrow(bytes, &len, ctx);
  bool bare = false;
  for (kk_ssize_t i = 0; i < len; i++) {
    if (data[i] == '\r' && i + 1 < len && data[i + 1] == '\n') {
      i++;
    } else if (data[i] == '\r' || data[i] == '\n') {
      bare = true;
      break;
    }
  }
  kk_bytes_drop(bytes, ctx);
  return bare;
}
