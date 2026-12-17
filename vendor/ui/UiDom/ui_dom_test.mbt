///|
test "UiDom decode_hydration_json parses valid SSR payload and rejects malformed JSON" {
  let ok = @UiDom.decode_hydration_json(
    Some("{\"models\":{\"root\":1},\"~query\":{\"tasks/list:null\":[]}}"),
  ) catch {
    _ => abort("expected valid hydration JSON")
  }
  assert_true(ok is Some(_))
  let empty = @UiDom.decode_hydration_json(None) catch {
    _ => abort("expected None")
  }
  assert_true(empty is None)
  let failed = try {
    ignore(@UiDom.decode_hydration_json(Some("{broken")))
    false
  } catch {
    @UiDom.InvalidHydrationJson(_) => true
    _ => false
  }
  assert_true(failed)
}

///|
test "UiDom current_browser_url falls back safely to root on Node" {
  assert_eq(@UiDom.current_browser_url(), "/")
}
