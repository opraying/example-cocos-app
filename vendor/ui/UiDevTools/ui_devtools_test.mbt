///|
#derive(Eq, Debug, ToJson, @json.FromJson)
struct DevModel {
  count : Int32
  title : String
}

///|
test "diff_json detects added, removed, and changed paths deterministically" {
  let a = Json::object({
    "count": Json::number(1.0),
    "items": Json::array([Json::string("a"), Json::string("b")]),
    "gone": Json::boolean(true),
  })
  let b = Json::object({
    "count": Json::number(2.0),
    "items": Json::array([
      Json::string("a"),
      Json::string("c"),
      Json::string("d"),
    ]),
    "added": Json::string("ok"),
  })
  let diffs = @UiDevTools.diff_json(a, b)
  assert_eq(diffs.length(), 5)
  assert_eq(diffs[0].path(), "added")
  assert_eq(diffs[1].path(), "count")
  assert_eq(diffs[2].path(), "gone")
  assert_eq(diffs[3].path(), "items[1]")
  assert_eq(diffs[4].path(), "items[2]")
}

///|
test "Inspector tracks snapshots, diffs, and MessageLog entries on native and js" {
  let comp : @Ui.UiComp[Unit, DevModel, String, @Ui.NoEnv] = @UiHtml.component(
    "DevApp",
    model_codec=@Ui.Codec::json(),
    init=fn(ctx) { ctx.set({ count: 0, title: "init", }) },
    update=fn(ctx, msg) {
      let m = ctx.model()
      ctx.set({ count: m.count + 1, title: msg, })
    },
    view=fn(h, m) { @UiHtml.p(h).text_child("\{m.title}:\{m.count}") },
  )
  let tree = @Ui.MountedTree::mount(comp, (), @Ui.RuntimeContext::new())
  let insp = @UiDevTools.Inspector::attach(tree)
  let snap0 = insp.snapshot_json()
  tree.send("updated")
  let diffs = insp.diff_since(snap0)
  assert_eq(diffs.length(), 2)
  assert_eq(diffs[0].path(), "models.root.count")
  assert_eq(diffs[1].path(), "models.root.title")
  assert_eq(insp.log_count(), 1)
  assert_eq(insp.log_entries()[0].detail, "DevApp")
  tree.dispose()
}
