///|
fn[Msg] dump_vnode(
  vn : @Ui.ViewNode[Msg, @Ui.NoEnv],
  sb : StringBuilder,
) -> Unit {
  fn walk(n : @Ui.VNode[Msg]) -> Unit {
    match n {
      Empty => ()
      Text(t) => sb.write_string("text:" + t + "\n")
      DynText(f) => sb.write_string("text:" + f() + "\n")
      Element(tag~, dyn_attrs~, props~, children~, ..) => {
        sb.write_string("tag:" + tag + "\n")
        for p in props {
          match p.1 {
            Str(s) => sb.write_string("prop:" + p.0 + "=" + s + "\n")
            Bool(b) =>
              sb.write_string("prop:" + p.0 + "=" + b.to_string() + "\n")
            Num(v) =>
              sb.write_string("prop:" + p.0 + "=" + v.to_string() + "\n")
            Bytes(bs) =>
              sb.write_string(
                "prop:" + p.0 + "=bytes(" + bs.length().to_string() + ")\n",
              )
          }
        }
        for da in dyn_attrs {
          sb.write_string("dyn:" + da.0 + "\n")
        }
        for c in children {
          walk(c)
        }
      }
      Fragment(children) =>
        for c in children {
          walk(c)
        }
      Child(cm) => sb.write_string("child:" + cm.comp_name + "\n")
      BoundPlace(fallback~, ..) =>
        match fallback {
          Some(f) => walk(f)
          None => ()
        }
      ClientOnly(fallback~, ..) => walk(fallback)
    }
  }
  walk(vn.to_vnode())
}

///|
fn render_tree_snap(view : @Ui.ViewNode[Unit, @Ui.NoEnv]) -> String {
  let sb = StringBuilder()
  dump_vnode(view, sb)
  sb.to_string()
}

///|
test "UiKitWidgets icon_view and charts render HDB1" {
  let snap_icon = render_tree_snap(
    @widgets.icon_by_name("search", size=20.0, prefer_native_symbol=true),
  )
  assert_true(snap_icon.contains("ui:custom:canvas"))
  assert_true(snap_icon.contains("prop:batch=bytes("))
  assert_true(snap_icon.contains("iconName=search"))

  let _ : @Ui.ViewNode[Unit, @Ui.NoEnv] = @widgets.icon_view(
    @icons.IconId::Check,
    size=16.0,
  )
  let snap_mc = render_tree_snap(@widgets.metric_card("FPS", fn() { "60" }))
  assert_true(snap_mc.contains("FPS"))
  let snap_bc = render_tree_snap(
    @widgets.bar_chart([Some(10.0), Some(20.0), None]),
  )
  assert_true(snap_bc.contains("tag:ui:hstack"))
  let snap_sb = render_tree_snap(
    @widgets.stacked_bar([
      @widgets.StackedSegment::new("Code", 40.0, SeriesAccent),
      @widgets.StackedSegment::new("Idle", 60.0, SeriesMuted),
    ]),
  )
  assert_true(snap_sb.contains("Code"))
  let snap_ft = render_tree_snap(
    @widgets.frame_timeline(
      [{ stages: [4.0, 2.0], }],
      [SeriesAccent, SeriesSuccess],
      { start: 0, count: 1, },
    ),
  )
  assert_true(snap_ft.contains("tag:ui:vstack"))
}
