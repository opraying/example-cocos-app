///|
/// Live-server check for the host fetcher: when `COCOS_HTTP_TEST_PORT`
/// is set, fetches `http://127.0.0.1:<port>/fixture.txt` through the
/// registered hook shape and compares against the known fixture
/// bytes. Without the env var this test skips gracefully (early
/// return), so CI stays green with no server running.
///
/// Manual live run (from `cocos-app/`):
/// `python3 -m http.server <port> -d scratchpad/http-fixture`, then
/// `COCOS_HTTP_TEST_PORT=<port> moon test --target native HttpHost`,
/// where `scratchpad/http-fixture/fixture.txt` contains exactly
/// `cocos-http-fixture-0123456789\n`.
#cfg(target = "native")
test "host fetcher downloads fixture from local HTTP server" {
  let port = match @env.get_env_var("COCOS_HTTP_TEST_PORT") {
    Some(p) if p.length() > 0 => p
    _ => return
  }
  install_caps_http_fetcher()
  let url = "http://127.0.0.1:" + port + "/fixture.txt"
  let expected_text = "cocos-http-fixture-0123456789\n"
  let expected : Array[Double] = []
  for c in expected_text.iter() {
    expected.push(c.to_int().to_double())
  }
  match host_fetcher(url) {
    Some(bytes) => {
      assert_eq(bytes.length(), expected.length())
      for i in 0..<expected.length() {
        assert_eq(bytes[i], expected[i])
      }
    }
    None => assert_true(false)
  }
}

///|
/// Declining path (always runs, no server needed): an unparseable URL
/// yields `None` immediately rather than a network attempt.
#cfg(target = "native")
test "host fetcher declines invalid URL" {
  assert_true(host_fetcher("://not a url") is None)
}
